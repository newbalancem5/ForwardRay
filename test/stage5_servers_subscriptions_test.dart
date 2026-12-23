import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/core/error/failure.dart';
import 'package:forwardray/core/utils/system_notifier.dart';
import 'package:forwardray/features/connection/domain/entities/active_connection.dart';
import 'package:forwardray/features/connection/domain/entities/connection_status.dart';
import 'package:forwardray/features/connection/domain/entities/traffic.dart';
import 'package:forwardray/features/connection/domain/repositories/connection_repository.dart';
import 'package:forwardray/features/connection/domain/usecases/connect.dart';
import 'package:forwardray/features/connection/domain/usecases/connection_health.dart';
import 'package:forwardray/features/connection/domain/usecases/core_status.dart';
import 'package:forwardray/features/connection/domain/usecases/disconnect.dart';
import 'package:forwardray/features/connection/domain/usecases/get_totals.dart';
import 'package:forwardray/features/connection/domain/usecases/watch_traffic.dart';
import 'package:forwardray/features/connection/presentation/cubit/connection_cubit.dart';
import 'package:forwardray/features/proxy/data/datasources/link_parser.dart';
import 'package:forwardray/features/proxy/data/datasources/protocol_pinger.dart';
import 'package:forwardray/features/proxy/domain/entities/proxy_node.dart';
import 'package:forwardray/features/proxy/domain/repositories/node_repository.dart';
import 'package:forwardray/features/proxy/domain/usecases/add_nodes_from_text.dart';
import 'package:forwardray/features/proxy/domain/usecases/delete_node.dart';
import 'package:forwardray/features/proxy/domain/usecases/get_nodes.dart';
import 'package:forwardray/features/proxy/domain/usecases/measure_latency.dart';
import 'package:forwardray/features/proxy/domain/usecases/rename_node.dart';
import 'package:forwardray/features/proxy/presentation/cubit/nodes_cubit.dart';
import 'package:forwardray/features/settings/domain/entities/app_settings.dart';
import 'package:forwardray/features/settings/domain/repositories/settings_repository.dart';
import 'package:forwardray/features/settings/domain/usecases/get_settings.dart';
import 'package:forwardray/features/settings/domain/usecases/save_settings.dart';
import 'package:forwardray/features/settings/presentation/cubit/settings_cubit.dart';
import 'package:forwardray/features/subscriptions/data/datasources/subscription_remote_datasource.dart';
import 'package:forwardray/features/subscriptions/domain/entities/subscription.dart';
import 'package:forwardray/features/subscriptions/domain/repositories/subscription_repository.dart';
import 'package:forwardray/features/subscriptions/domain/usecases/add_subscription.dart';
import 'package:forwardray/features/subscriptions/domain/usecases/delete_subscription.dart';
import 'package:forwardray/features/subscriptions/domain/usecases/get_subscriptions.dart';
import 'package:forwardray/features/subscriptions/domain/usecases/update_subscription.dart';
import 'package:forwardray/features/subscriptions/presentation/cubit/subscriptions_cubit.dart';

class _MemSettings implements SettingsRepository {
  _MemSettings([this.stored = const AppSettings()]);
  AppSettings stored;

  @override
  Future<AppSettings> load() async => stored;

  @override
  Future<void> save(AppSettings settings) async => stored = settings;
}

class _MemNodeRepo extends NodeRepository {
  _MemNodeRepo(this.nodes, {this.latencyMap = const {}});
  List<ProxyNode> nodes;
  final Map<String, int> latencyMap;
  final _parser = const LinkParser();

  @override
  Future<List<ProxyNode>> getNodes() async => [...nodes];

  @override
  Future<void> saveNodes(List<ProxyNode> next) async => nodes = [...next];

  @override
  List<ProxyNode> parse(String text) => _parser.parseMany(text);

  @override
  Future<int> measureLatency(ProxyNode node) async => latencyMap[node.id] ?? 50;
}

class _MemSubRepo implements SubscriptionRepository {
  _MemSubRepo(this.subs, this.fetchOutput);
  List<Subscription> subs;
  SubscriptionFetchOutput fetchOutput;
  int fetchCalls = 0;

  @override
  Future<List<Subscription>> getSubscriptions() async => [...subs];

  @override
  Future<void> saveSubscriptions(List<Subscription> next) async =>
      subs = [...next];

  @override
  Future<SubscriptionFetchOutput> fetch(Subscription sub) async {
    fetchCalls++;
    return fetchOutput;
  }
}

class _FailoverConnRepo implements ConnectionRepository {
  final exits = StreamController<int>.broadcast();
  final List<String> connectedIds = [];
  String? failingNodeId;

  @override
  bool get isKillSwitchActive => false;

  @override
  Future<void> connect(ProxyNode node, AppSettings settings) async {
    connectedIds.add(node.id);
    if (node.id == failingNodeId) {
      throw const ProxyUnreachableFailure();
    }
  }

  @override
  Future<void> disconnect({bool preserveKillSwitch = false}) async {}

  @override
  Stream<TrafficSample> watchTraffic() => const Stream.empty();

  @override
  Future<TrafficTotals> getTotals() async => TrafficTotals.zero;

  @override
  Future<List<ActiveConnection>> getActiveConnections() async => const [];

  @override
  Stream<int> watchUnexpectedExit() => exits.stream;

  @override
  Future<bool> checkConnectivity() async => true;

  @override
  Future<void> reapplySystemProxy() async {}

  @override
  Future<bool> isCoreInstalled() async => true;

  @override
  Future<void> installCore(String sourcePath) async {}

  @override
  Future<void> downloadCore({void Function(double progress)? onProgress}) async {}

  Future<void> dispose() => exits.close();
}

void main() {
  test('search, favorites, country extraction, and sorting work cleanly (5.1–5.3)',
      () async {
    const n1 = ProxyNode(
      id: '1',
      name: '🇳🇱 Amsterdam Fast',
      protocol: ProxyProtocol.vless,
      server: 'nl.example.com',
      port: 443,
    );
    const n2 = ProxyNode(
      id: '2',
      name: '[DE] Frankfurt',
      protocol: ProxyProtocol.trojan,
      server: 'de.example.com',
      port: 443,
    );
    const n3 = ProxyNode(
      id: '3',
      name: '🇺🇸 New York',
      protocol: ProxyProtocol.vless,
      server: 'us.example.com',
      port: 443,
    );

    expect(n1.effectiveCountry, 'NL');
    expect(n2.effectiveCountry, 'DE');
    expect(n3.effectiveCountry, 'US');

    final settingsRepo = _MemSettings();
    final settings = SettingsCubit(
      getSettings: GetSettings(settingsRepo),
      saveSettings: SaveSettings(settingsRepo),
    );
    await settings.load();

    final nodeRepo = _MemNodeRepo(
      [n1, n2, n3],
      latencyMap: {'1': 90, '2': 25, '3': -1},
    );
    final cubit = NodesCubit(
      getNodes: GetNodes(nodeRepo),
      addNodesFromText: AddNodesFromText(nodeRepo),
      deleteNode: DeleteNode(nodeRepo),
      renameNode: RenameNode(nodeRepo),
      measureLatency: MeasureLatency(nodeRepo),
      settingsCubit: settings,
      nodeRepository: nodeRepo,
    );
    addTearDown(cubit.close);
    await cubit.load();

    // Favorites filter & persistence
    await cubit.toggleFavorite('3');
    expect(nodeRepo.nodes.firstWhere((n) => n.id == '3').isFavorite, isTrue);
    cubit.setFavoritesOnly(true);
    expect(cubit.state.visibleNodes.map((n) => n.id), ['3']);
    cubit.setFavoritesOnly(false);

    // Search by country / name
    cubit.setSearchQuery('DE');
    expect(cubit.state.visibleNodes.map((n) => n.id), ['2']);
    cubit.setSearchQuery('');

    // Sort by latency
    await cubit.pingAll();
    cubit.setSortBy(NodeSortBy.latency);
    expect(cubit.state.visibleNodes.map((n) => n.id), ['2', '1', '3']);

    // Sort by country
    cubit.setSortBy(NodeSortBy.country);
    expect(cubit.state.visibleNodes.map((n) => n.id), ['2', '1', '3']);

    // Auto-select best server (5.6)
    final best = await cubit.selectBestServer(forcePing: false);
    expect(best?.id, '2');
    expect(settings.settings.selectedNodeId, '2');
  });

  test('bounded concurrency pool respects max workers (5.4)', () async {
    var active = 0;
    var maxActive = 0;
    final items = List.generate(12, (i) => 'node-$i');

    final results = await ProtocolPinger.runBoundedPool<String, int>(
      items: items,
      concurrency: 3,
      keyOf: (s) => s,
      worker: (item) async {
        active++;
        if (active > maxActive) maxActive = active;
        await Future.delayed(const Duration(milliseconds: 10));
        active--;
        return item.length;
      },
    );

    expect(results.length, 12);
    expect(maxActive, lessThanOrEqualTo(3));
    expect(maxActive, greaterThanOrEqualTo(2));
  });

  test('duplicate detection skips repeated servers on import (5.11)', () async {
    const linkA =
        'vless://11111111-2222-3333-4444-555555555555@a.example.com:443?security=tls&sni=a.example.com#NodeA';
    const linkB =
        'trojan://secretpass@b.example.com:443?sni=b.example.com#NodeB';

    final repo = _MemNodeRepo([]);
    final add = AddNodesFromText(repo);

    final first = await add('$linkA\n$linkA\n$linkB');
    expect(first.added, 2);
    expect(first.duplicates, 1);

    final second = await add('$linkA\n$linkB');
    expect(second.added, 0);
    expect(second.duplicates, 2);
  });

  test('auto-failover switches to backup server when primary fails reconnect (5.7 & 6.9)',
      () async {
    const primary = ProxyNode(
      id: 'primary',
      name: 'Primary',
      protocol: ProxyProtocol.vless,
      server: 'p.example.com',
      port: 443,
    );
    const backup = ProxyNode(
      id: 'backup',
      name: 'Backup EU',
      protocol: ProxyProtocol.trojan,
      server: 'b.example.com',
      port: 443,
    );

    final settingsRepo = _MemSettings(
      const AppSettings(
        selectedNodeId: 'primary',
        fallbackNodeId: 'backup',
        autoReconnect: true,
        autoFailover: true,
        notifyOnDisconnect: true,
      ),
    );
    final settings = SettingsCubit(
      getSettings: GetSettings(settingsRepo),
      saveSettings: SaveSettings(settingsRepo),
    );
    await settings.load();

    final nodeRepo = _MemNodeRepo([primary, backup]);
    final nodes = NodesCubit(
      getNodes: GetNodes(nodeRepo),
      addNodesFromText: AddNodesFromText(nodeRepo),
      deleteNode: DeleteNode(nodeRepo),
      renameNode: RenameNode(nodeRepo),
      measureLatency: MeasureLatency(nodeRepo),
      settingsCubit: settings,
      nodeRepository: nodeRepo,
    );
    await nodes.load();

    final connRepo = _FailoverConnRepo();
    final notifications = <String>[];
    final notifier = SystemNotifier(
      runProcess: (exe, args) async {
        notifications.add(args.join(' '));
        return ProcessResult(0, 0, '', '');
      },
      isMacOSOverride: true,
      isWindowsOverride: false,
    );

    final cubit = ConnectionCubit(
      connect: Connect(connRepo),
      disconnect: Disconnect(connRepo),
      watchTraffic: WatchTraffic(connRepo),
      getTotals: GetTotals(connRepo),
      watchUnexpectedExit: WatchUnexpectedExit(connRepo),
      isCoreInstalled: IsCoreInstalled(connRepo),
      installCore: InstallCore(connRepo),
      downloadCore: DownloadCore(connRepo),
      settingsCubit: settings,
      nodesCubit: nodes,
      notifier: notifier,
      reconnectDelays: const [Duration(milliseconds: 15)],
    );
    addTearDown(() async {
      await cubit.close();
      await connRepo.dispose();
    });

    await cubit.connect();
    expect(cubit.state.status, ConnectionStatus.connected);

    // Primary dies and becomes unreachable; backup is healthy.
    connRepo.failingNodeId = 'primary';
    connRepo.exits.add(1);
    await Future.delayed(const Duration(milliseconds: 90));

    expect(cubit.state.status, ConnectionStatus.connected);
    expect(settings.settings.selectedNodeId, 'backup');
    expect(connRepo.connectedIds.last, 'backup');
    expect(notifications, isNotEmpty);
  });

  test('subscription parses userinfo quota/expiry and scheduler updates due subs (5.8 & 5.9)',
      () async {
    final parsed = SubscriptionRemoteDataSource.parseResponse(
      'vless://11111111-2222-3333-4444-555555555555@s.example.com:443#Sub1',
      {
        'Subscription-Userinfo':
            'upload=1073741824; download=2147483648; total=10737418240; expire=1900000000',
        'Profile-Update-Interval': '12',
      },
    );
    expect(parsed.uploadBytes, 1073741824);
    expect(parsed.downloadBytes, 2147483648);
    expect(parsed.totalBytes, 10737418240);
    expect(parsed.expireAt, isNotNull);
    expect(parsed.updateIntervalHours, 12);

    final now = DateTime(2026, 12, 23, 12, 0);
    final staleSub = Subscription(
      id: 'sub1',
      name: 'Main Sub',
      url: 'https://example.com/sub',
      lastUpdated: now.subtract(const Duration(hours: 30)),
    );
    final freshSub = Subscription(
      id: 'sub2',
      name: 'Fresh Sub',
      url: 'https://example.com/fresh',
      lastUpdated: now.subtract(const Duration(hours: 2)),
    );

    final nodeRepo = _MemNodeRepo([]);
    final subRepo = _MemSubRepo(
      [staleSub, freshSub],
      SubscriptionFetchOutput(
        nodes: const [
          ProxyNode(
            id: 'sn1',
            name: 'NL-1',
            protocol: ProxyProtocol.vless,
            server: 'nl.example.com',
            port: 443,
            subscriptionId: 'sub1',
          ),
        ],
        uploadBytes: 100,
        downloadBytes: 200,
        totalBytes: 1000,
        expireAt: DateTime(2030, 1, 1),
        updateIntervalHours: 12,
      ),
    );

    final settingsRepo = _MemSettings(
      const AppSettings(subscriptionAutoUpdateHours: 24),
    );
    final settings = SettingsCubit(
      getSettings: GetSettings(settingsRepo),
      saveSettings: SaveSettings(settingsRepo),
    );
    await settings.load();

    final nodes = NodesCubit(
      getNodes: GetNodes(nodeRepo),
      addNodesFromText: AddNodesFromText(nodeRepo),
      deleteNode: DeleteNode(nodeRepo),
      renameNode: RenameNode(nodeRepo),
      measureLatency: MeasureLatency(nodeRepo),
      settingsCubit: settings,
    );

    final subsCubit = SubscriptionsCubit(
      getSubscriptions: GetSubscriptions(subRepo),
      addSubscription: AddSubscription(subRepo),
      updateSubscription: UpdateSubscription(subRepo, nodeRepo, now: () => now),
      deleteSubscription: DeleteSubscription(subRepo, nodeRepo),
      nodesCubit: nodes,
      settingsCubit: settings,
      now: () => now,
    );
    addTearDown(subsCubit.close);

    await subsCubit.load();
    await Future.delayed(const Duration(milliseconds: 30));

    // Only staleSub should have been auto-updated!
    expect(subRepo.fetchCalls, 1);
    final updated = subsCubit.state.subscriptions.firstWhere((s) => s.id == 'sub1');
    expect(updated.totalBytes, 1000);
    expect(updated.usedBytes, 300);
    expect(updated.remainingBytes, 700);
    expect(updated.usageRatio, closeTo(0.3, 0.001));
  });
}
