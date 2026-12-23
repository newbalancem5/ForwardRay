import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/core/error/failure.dart';
import 'package:forwardray/features/connection/data/datasources/system_events_service.dart';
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

const _nodeA = ProxyNode(
  id: 'a',
  name: 'Server A',
  protocol: ProxyProtocol.vless,
  server: 'a.example.com',
  port: 443,
);

const _nodeB = ProxyNode(
  id: 'b',
  name: 'Server B',
  protocol: ProxyProtocol.trojan,
  server: 'b.example.com',
  port: 443,
);

class _FakeSettingsRepo implements SettingsRepository {
  _FakeSettingsRepo([this.stored = const AppSettings(selectedNodeId: 'a')]);
  AppSettings stored;

  @override
  Future<AppSettings> load() async => stored;

  @override
  Future<void> save(AppSettings settings) async => stored = settings;
}

class _FakeNodeRepo extends NodeRepository {
  _FakeNodeRepo(this.nodes);
  List<ProxyNode> nodes;

  @override
  Future<List<ProxyNode>> getNodes() async => [...nodes];

  @override
  Future<void> saveNodes(List<ProxyNode> next) async {
    nodes = [...next];
  }

  @override
  List<ProxyNode> parse(String text) => const [];

  @override
  Future<int> measureLatency(ProxyNode node) async => 42;
}

class _FakeConnectionRepo implements ConnectionRepository {
  final unexpectedExitController = StreamController<int>.broadcast();
  final List<String> connectedNodeIds = [];
  int connectCalls = 0;
  int disconnectCalls = 0;
  int preserveKillSwitchDisconnects = 0;
  int fullDisconnects = 0;
  int reapplyCalls = 0;
  int activeOps = 0;
  int maxConcurrentOps = 0;

  bool healthy = true;
  bool killSwitchArmed = false;
  List<ActiveConnection> activeConns = const [];
  Future<void> Function(ProxyNode node, AppSettings settings)? onConnect;
  Future<void> Function()? onDisconnect;

  @override
  bool get isKillSwitchActive => killSwitchArmed;

  void _enterOp() {
    activeOps++;
    if (activeOps > maxConcurrentOps) maxConcurrentOps = activeOps;
  }

  void _exitOp() {
    activeOps--;
  }

  @override
  Future<void> connect(ProxyNode node, AppSettings settings) async {
    _enterOp();
    connectCalls++;
    connectedNodeIds.add(node.id);
    try {
      if (onConnect != null) {
        await onConnect!(node, settings);
      }
    } finally {
      _exitOp();
    }
  }

  @override
  Future<void> disconnect({bool preserveKillSwitch = false}) async {
    _enterOp();
    disconnectCalls++;
    if (preserveKillSwitch) {
      preserveKillSwitchDisconnects++;
    } else {
      fullDisconnects++;
      killSwitchArmed = false;
    }
    try {
      if (onDisconnect != null) {
        await onDisconnect!();
      }
    } finally {
      _exitOp();
    }
  }

  @override
  Stream<TrafficSample> watchTraffic() => const Stream.empty();

  @override
  Future<TrafficTotals> getTotals() async => TrafficTotals.zero;

  @override
  Future<List<ActiveConnection>> getActiveConnections() async => activeConns;

  @override
  Stream<int> watchUnexpectedExit() => unexpectedExitController.stream;

  @override
  Future<bool> checkConnectivity() async => healthy;

  @override
  Future<void> reapplySystemProxy() async {
    reapplyCalls++;
  }

  @override
  Future<bool> isCoreInstalled() async => true;

  @override
  Future<void> installCore(String sourcePath) async {}

  @override
  Future<void> downloadCore({void Function(double progress)? onProgress}) async {}

  Future<void> dispose() => unexpectedExitController.close();
}

Future<
    ({
      ConnectionCubit cubit,
      _FakeConnectionRepo repo,
      SettingsCubit settings,
      NodesCubit nodes,
      StreamController<SystemEventType> sysEvents,
    })> _createHarness({
  AppSettings initialSettings = const AppSettings(selectedNodeId: 'a'),
  List<ProxyNode> initialNodes = const [_nodeA, _nodeB],
  List<Duration> reconnectDelays = const [
    Duration(milliseconds: 25),
    Duration(milliseconds: 25),
    Duration(milliseconds: 25),
  ],
}) async {
  final settingsRepo = _FakeSettingsRepo(initialSettings);
  final settings = SettingsCubit(
    getSettings: GetSettings(settingsRepo),
    saveSettings: SaveSettings(settingsRepo),
  );
  await settings.load();

  final nodeRepo = _FakeNodeRepo([...initialNodes]);
  final nodes = NodesCubit(
    getNodes: GetNodes(nodeRepo),
    addNodesFromText: AddNodesFromText(nodeRepo),
    deleteNode: DeleteNode(nodeRepo),
    renameNode: RenameNode(nodeRepo),
    measureLatency: MeasureLatency(nodeRepo),
    settingsCubit: settings,
  );
  await nodes.load();

  final repo = _FakeConnectionRepo();
  final sysEvents = StreamController<SystemEventType>.broadcast();

  final cubit = ConnectionCubit(
    connect: Connect(repo),
    disconnect: Disconnect(repo),
    watchTraffic: WatchTraffic(repo),
    getTotals: GetTotals(repo),
    watchUnexpectedExit: WatchUnexpectedExit(repo),
    checkConnectivity: CheckConnectivity(repo),
    reapplySystemProxy: ReapplySystemProxy(repo),
    systemEvents: SystemEventsService(overrideStream: sysEvents.stream),
    isCoreInstalled: IsCoreInstalled(repo),
    installCore: InstallCore(repo),
    downloadCore: DownloadCore(repo),
    settingsCubit: settings,
    nodesCubit: nodes,
    reconnectDelays: reconnectDelays,
    wakeDelay: const Duration(milliseconds: 20),
    networkChangeDebounce: const Duration(milliseconds: 20),
  );

  return (
    cubit: cubit,
    repo: repo,
    settings: settings,
    nodes: nodes,
    sysEvents: sysEvents,
  );
}

void main() {
  test('emits disconnecting immediately before teardown completes (1.1)',
      () async {
    final h = await _createHarness();
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    expect(h.cubit.state.status, ConnectionStatus.connected);

    final disconnectGate = Completer<void>();
    h.repo.onDisconnect = () => disconnectGate.future;

    final statuses = <ConnectionStatus>[];
    final sub = h.cubit.stream.listen((s) => statuses.add(s.status));
    addTearDown(sub.cancel);

    final future = h.cubit.disconnect();
    // Immediately transitioning — UI no longer shows "Connected"!
    expect(h.cubit.state.status, ConnectionStatus.disconnecting);

    disconnectGate.complete();
    await future;
    await Future<void>.delayed(Duration.zero);
    expect(h.cubit.state.status, ConnectionStatus.disconnected);
    expect(statuses, [
      ConnectionStatus.disconnecting,
      ConnectionStatus.disconnected,
    ]);
  });

  test('emits reconnecting when switching server without flashing disconnected (1.2)',
      () async {
    final h = await _createHarness();
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    final statuses = <ConnectionStatus>[];
    final sub = h.cubit.stream.listen((s) => statuses.add(s.status));
    addTearDown(sub.cancel);

    await h.settings.selectNode('b');
    await h.cubit.reconnectIfActive();
    await Future<void>.delayed(Duration.zero);

    expect(h.cubit.state.status, ConnectionStatus.connected);
    expect(statuses, [
      ConnectionStatus.reconnecting,
      ConnectionStatus.connected,
    ]);
    expect(statuses, isNot(contains(ConnectionStatus.disconnected)));
    expect(h.repo.connectedNodeIds, ['a', 'b']);
  });

  test('protects against concurrent connect/disconnect/toggle clicks (1.3)',
      () async {
    final h = await _createHarness();
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    final gate = Completer<void>();
    h.repo.onConnect = (_, _) => gate.future;

    // Rapid triple tap on Connect + tray toggle while connecting.
    final f1 = h.cubit.connect();
    final f2 = h.cubit.connect();
    final f3 = h.cubit.toggle();
    gate.complete();
    await Future.wait([f1, f2, f3]);

    expect(h.repo.connectCalls, 1);
    expect(h.repo.maxConcurrentOps, 1);
    expect(h.cubit.state.status, ConnectionStatus.connected);

    // Rapid double disconnect.
    final dGate = Completer<void>();
    h.repo.onDisconnect = () => dGate.future;
    final d1 = h.cubit.disconnect();
    var quitFinished = false;
    final d2 = h.cubit.disconnect().whenComplete(() => quitFinished = true);
    await Future<void>.delayed(Duration.zero);
    expect(quitFinished, isFalse);
    final d3 = h.cubit.toggle();
    dGate.complete();
    await Future.wait([d1, d2, d3]);

    expect(h.repo.disconnectCalls, 1);
    expect(h.repo.maxConcurrentOps, 1);
    expect(h.cubit.state.status, ConnectionStatus.disconnected);
  });

  test('surfaces ProxyUnreachableFailure cleanly on connect (1.4)', () async {
    final h = await _createHarness();
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    h.repo.onConnect = (_, _) async => throw const ProxyUnreachableFailure();
    await h.cubit.connect();

    expect(h.cubit.state.status, ConnectionStatus.error);
    expect(h.cubit.state.error, 'PROXY_UNREACHABLE');
    expect(h.repo.disconnectCalls, 1);
  });

  test('detects unexpected core exit, restores proxy, and auto-reconnects (1.5 & 1.6)',
      () async {
    final h = await _createHarness();
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    expect(h.cubit.state.status, ConnectionStatus.connected);

    // Fail first retry, succeed on second retry.
    var retryCount = 0;
    h.repo.onConnect = (_, _) async {
      retryCount++;
      if (retryCount == 1) throw const ProxyUnreachableFailure();
    };

    h.repo.unexpectedExitController.add(137);

    // Wait for backoff + second attempt to succeed.
    await Future.delayed(const Duration(milliseconds: 140));

    expect(h.repo.disconnectCalls, greaterThanOrEqualTo(1));
    expect(retryCount, 2);
    expect(h.cubit.state.status, ConnectionStatus.connected);
  });

  test('auto-reconnect can be cancelled mid-backoff (1.6)', () async {
    final h = await _createHarness(
      reconnectDelays: const [Duration(seconds: 10), Duration(seconds: 20)],
    );
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    h.repo.unexpectedExitController.add(1);
    await Future.delayed(const Duration(milliseconds: 30));

    expect(h.cubit.state.status, ConnectionStatus.reconnecting);
    expect(h.cubit.state.reconnectAttempt, 1);
    expect(h.cubit.state.reconnectCountdown, 10);

    await h.cubit.cancelReconnect();
    expect(h.cubit.state.status, ConnectionStatus.disconnected);
    expect(h.cubit.state.reconnectAttempt, 0);
    expect(h.cubit.state.reconnectCountdown, isNull);
  });

  test('handles macOS sleep/wake and Wi-Fi change events (1.7)', () async {
    final h = await _createHarness();
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    expect(h.repo.connectCalls, 1);

    // Case 1: Network changes but tunnel stays healthy -> reapplies proxy only.
    h.repo.healthy = true;
    h.sysEvents.add(SystemEventType.networkChanged);
    await Future.delayed(const Duration(milliseconds: 60));
    expect(h.repo.reapplyCalls, 1);
    expect(h.repo.connectCalls, 1);
    expect(h.cubit.state.status, ConnectionStatus.connected);

    // Case 2: Sleep + Wake and tunnel is dead -> reconnects automatically.
    h.repo.healthy = false;
    h.sysEvents.add(SystemEventType.sleep);
    h.sysEvents.add(SystemEventType.wake);
    await Future.delayed(const Duration(milliseconds: 80));
    expect(h.repo.connectCalls, 2);
    expect(h.cubit.state.status, ConnectionStatus.connected);
  });

  test('network change during auto-reconnect backoff triggers immediate retry',
      () async {
    final h = await _createHarness(
      reconnectDelays: const [Duration(seconds: 30)],
    );
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    h.repo.unexpectedExitController.add(1);
    await Future.delayed(const Duration(milliseconds: 30));
    expect(h.cubit.state.status, ConnectionStatus.reconnecting);
    expect(h.cubit.state.reconnectCountdown, 30);

    // Network returns — should reconnect immediately without waiting 30s!
    h.sysEvents.add(SystemEventType.networkChanged);
    await Future.delayed(const Duration(milliseconds: 80));
    expect(h.cubit.state.status, ConnectionStatus.connected);
    expect(h.repo.connectCalls, 2);
  });

  test('Kill Switch stays armed on core crash until user explicitly disconnects (2.9)',
      () async {
    final h = await _createHarness(
      initialSettings: const AppSettings(
        selectedNodeId: 'a',
        killSwitch: true,
        autoReconnect: true,
      ),
      reconnectDelays: const [Duration(seconds: 10)],
    );
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    expect(h.cubit.state.killSwitchActive, isTrue);

    // Core crashes unexpectedly -> Kill Switch MUST stay preserved!
    h.repo.unexpectedExitController.add(9);
    await Future.delayed(const Duration(milliseconds: 30));

    expect(h.cubit.state.status, ConnectionStatus.reconnecting);
    expect(h.cubit.state.killSwitchActive, isTrue);
    expect(h.repo.preserveKillSwitchDisconnects, 1);
    expect(h.repo.fullDisconnects, 0);

    // Explicit disconnect disarms Kill Switch and restores network.
    await h.cubit.disconnect();
    expect(h.cubit.state.status, ConnectionStatus.disconnected);
    expect(h.cubit.state.killSwitchActive, isFalse);
    expect(h.repo.fullDisconnects, 1);
  });

  test('deleting active node reconnects to next node or disconnects when empty',
      () async {
    final h = await _createHarness();
    addTearDown(() async {
      await h.cubit.close();
      await h.repo.dispose();
      await h.sysEvents.close();
    });

    await h.cubit.connect();
    await h.nodes.delete('a');
    await h.cubit.onSelectedNodeChangedAfterDelete();
    expect(h.cubit.state.status, ConnectionStatus.connected);
    expect(h.repo.connectedNodeIds.last, 'b');

    await h.nodes.delete('b');
    await h.cubit.onSelectedNodeChangedAfterDelete();
    expect(h.cubit.state.status, ConnectionStatus.disconnected);
  });
}
