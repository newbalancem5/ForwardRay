import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/core/constants/app_constants.dart';
import 'package:forwardray/core/error/failure.dart';
import 'package:forwardray/core/security/file_permissions.dart';
import 'package:forwardray/core/security/log_sanitizer.dart';
import 'package:forwardray/core/security/secret_storage.dart';
import 'package:forwardray/core/storage/app_paths.dart';
import 'package:forwardray/core/utils/file_logger.dart';
import 'package:forwardray/features/connection/data/datasources/core_downloader.dart';
import 'package:forwardray/features/connection/data/datasources/kill_switch_manager.dart';
import 'package:forwardray/features/connection/data/datasources/system_events_service.dart';
import 'package:forwardray/features/connection/data/datasources/system_proxy_manager.dart';
import 'package:forwardray/features/connection/domain/entities/active_connection.dart';
import 'package:forwardray/features/connection/domain/entities/connection_status.dart';
import 'package:forwardray/features/connection/domain/entities/traffic.dart';
import 'package:forwardray/features/connection/domain/repositories/connection_repository.dart';
import 'package:forwardray/features/connection/domain/usecases/connect.dart';
import 'package:forwardray/features/connection/domain/usecases/core_status.dart';
import 'package:forwardray/features/connection/domain/usecases/disconnect.dart';
import 'package:forwardray/features/connection/domain/usecases/get_totals.dart';
import 'package:forwardray/features/connection/domain/usecases/watch_traffic.dart';
import 'package:forwardray/features/connection/presentation/cubit/connection_cubit.dart';
import 'package:forwardray/features/proxy/data/datasources/node_local_datasource.dart';
import 'package:forwardray/features/proxy/domain/entities/proxy_node.dart';
import 'package:forwardray/features/proxy/domain/repositories/node_repository.dart';
import 'package:forwardray/features/proxy/domain/usecases/add_nodes_from_text.dart';
import 'package:forwardray/features/proxy/domain/usecases/delete_node.dart';
import 'package:forwardray/features/proxy/domain/usecases/get_nodes.dart';
import 'package:forwardray/features/proxy/domain/usecases/measure_latency.dart';
import 'package:forwardray/features/proxy/domain/usecases/rename_node.dart';
import 'package:forwardray/features/proxy/presentation/cubit/nodes_cubit.dart';
import 'package:forwardray/features/settings/data/datasources/settings_backup_service.dart';
import 'package:forwardray/features/settings/domain/entities/app_settings.dart';
import 'package:forwardray/features/settings/domain/entities/routing_rule.dart';
import 'package:forwardray/features/settings/domain/repositories/settings_repository.dart';
import 'package:forwardray/features/settings/domain/usecases/get_settings.dart';
import 'package:forwardray/features/settings/domain/usecases/save_settings.dart';
import 'package:forwardray/features/settings/presentation/cubit/settings_cubit.dart';

class _MemSettings implements SettingsRepository {
  _MemSettings([this.stored = const AppSettings()]);
  AppSettings stored;

  @override
  Future<AppSettings> load() async => stored;

  @override
  Future<void> save(AppSettings settings) async => stored = settings;
}

class _MemNodeRepo extends NodeRepository {
  _MemNodeRepo(this.nodes);
  List<ProxyNode> nodes;
  @override
  Future<List<ProxyNode>> getNodes() async => [...nodes];
  @override
  Future<void> saveNodes(List<ProxyNode> next) async => nodes = [...next];
  @override
  List<ProxyNode> parse(String text) => const [];
  @override
  Future<int> measureLatency(ProxyNode node) async => 20;
}

class _SimpleConnRepo implements ConnectionRepository {
  int connects = 0;
  int disconnects = 0;
  @override
  bool get isKillSwitchActive => false;
  @override
  Future<void> connect(ProxyNode node, AppSettings settings) async => connects++;
  @override
  Future<void> disconnect({bool preserveKillSwitch = false}) async =>
      disconnects++;
  @override
  Stream<TrafficSample> watchTraffic() => const Stream.empty();
  @override
  Future<TrafficTotals> getTotals() async => TrafficTotals.zero;
  @override
  Future<List<ActiveConnection>> getActiveConnections() async => const [];
  @override
  Stream<int> watchUnexpectedExit() => const Stream.empty();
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
}

void main() {
  late Directory tmpDir;
  late AppPaths paths;

  setUp(() {
    tmpDir = Directory.systemTemp.createTempSync('forwardray_sec_test_');
    paths = AppPaths.fromDirectory(tmpDir);
  });

  tearDown(() {
    if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
  });

  test('NodeLocalDataSource stores secrets in SecretStorage and strips nodes.json (6.1)',
      () async {
    final vault = MemorySecretStorage();
    final ds = NodeLocalDataSource(paths, vault);

    const node = ProxyNode(
      id: 'n1',
      name: 'Secret Node',
      protocol: ProxyProtocol.vless,
      server: 'vpn.example.com',
      port: 443,
      uuid: 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
      password: 'top-secret-password',
      realityPublicKey: 'REALITY_PUB_KEY_123',
      realityShortId: 'abcd1234',
      rawLink: 'vless://aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee@vpn.example.com:443',
    );

    await ds.write([node]);

    // Plaintext nodes.json must NOT contain secrets!
    final rawDisk = await paths.file('nodes.json').readAsString();
    expect(rawDisk, isNot(contains('aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee')));
    expect(rawDisk, isNot(contains('top-secret-password')));
    expect(rawDisk, isNot(contains('REALITY_PUB_KEY_123')));
    expect(rawDisk, contains('secretsInVault'));

    // Reading hydrates secrets transparently from vault.
    final loaded = await ds.read();
    expect(loaded.single.uuid, node.uuid);
    expect(loaded.single.password, node.password);
    expect(loaded.single.realityPublicKey, node.realityPublicKey);
    expect(loaded.single.rawLink, node.rawLink);
  });

  test('SettingsCubit replaces static Clash API secret with random token (6.2)',
      () async {
    final repo = _MemSettings(
      const AppSettings(clashApiSecret: AppConstants.defaultClashSecret),
    );
    final cubit = SettingsCubit(
      getSettings: GetSettings(repo),
      saveSettings: SaveSettings(repo),
      autoMigrateApiSecret: true,
    );
    addTearDown(cubit.close);

    await cubit.load();
    expect(cubit.settings.clashApiSecret, isNot(AppConstants.defaultClashSecret));
    expect(cubit.settings.clashApiSecret.length, greaterThanOrEqualTo(32));
    expect(repo.stored.clashApiSecret, cubit.settings.clashApiSecret);
  });

  test('LogSanitizer redacts proxy links, UUIDs, tokens and subscription URLs (6.3)',
      () {
    const raw = 'Imported vless://11111111-2222-3333-4444-555555555555@host:443?pbk=abc '
        'from https://panel.example.com/sub/mysecretkey?token=xyz '
        'Authorization: Bearer supersecret123 password=myPass99';
    final clean = LogSanitizer.sanitize(raw);

    expect(clean, isNot(contains('11111111-2222-3333-4444-555555555555')));
    expect(clean, isNot(contains('mysecretkey')));
    expect(clean, isNot(contains('supersecret123')));
    expect(clean, isNot(contains('myPass99')));
    expect(clean, contains('vless://[REDACTED]'));
    expect(clean, contains('[REDACTED_SUBSCRIPTION_URL]'));
  });

  test('FilePermissions restricts sensitive file to owner 0600 on Unix (6.4)',
      () async {
    if (Platform.isWindows) return;
    final cfg = File(paths.configPath)..writeAsStringSync('{"secret":true}');
    await FilePermissions.restrictToOwner(cfg.path);
    final stat = cfg.statSync();
    expect(stat.mode & 0x1FF, 0x180); // 0600 octal == 0x180
  });

  test('CoreDownloader verifies SHA-256 and rolls back failed core update (6.5 & 6.6)',
      () async {
    final payload = utf8.encode('fake-archive-bytes');
    final goodHash = sha256.convert(payload).toString();
    expect(CoreDownloader.verifySha256(payload, goodHash), isTrue);
    expect(CoreDownloader.verifySha256(payload, '0' * 64), isFalse);

    // Prepare an existing working core binary.
    final installed = File(paths.installedBinaryPath);
    installed.parent.createSync(recursive: true);
    installed.writeAsStringSync('OLD_WORKING_BINARY');

    // Attempt update with a binary that fails self-check -> MUST roll back!
    final failingDownloader = CoreDownloader(
      paths,
      verifyBinary: (_) async => false,
    );
    await expectLater(
      failingDownloader.installWithRollback(utf8.encode('BROKEN_NEW_BINARY')),
      throwsA(isA<CoreStartFailure>()),
    );
    expect(installed.readAsStringSync(), 'OLD_WORKING_BINARY');

    // Attempt update with a binary that passes self-check -> installs atomically!
    final goodDownloader = CoreDownloader(
      paths,
      verifyBinary: (_) async => true,
    );
    await goodDownloader.installWithRollback(utf8.encode('NEW_VERIFIED_BINARY'));
    expect(installed.readAsStringSync(), 'NEW_VERIFIED_BINARY');
  });

  test('global hotkey toggles VPN connection (6.8)', () async {
    final settingsRepo = _MemSettings(
      const AppSettings(selectedNodeId: 'n1', globalHotkeyEnabled: true),
    );
    final settings = SettingsCubit(
      getSettings: GetSettings(settingsRepo),
      saveSettings: SaveSettings(settingsRepo),
    );
    await settings.load();

    final nodeRepo = _MemNodeRepo(const [
      ProxyNode(
        id: 'n1',
        name: 'A',
        protocol: ProxyProtocol.vless,
        server: 'a.example.com',
        port: 443,
      ),
    ]);
    final nodes = NodesCubit(
      getNodes: GetNodes(nodeRepo),
      addNodesFromText: AddNodesFromText(nodeRepo),
      deleteNode: DeleteNode(nodeRepo),
      renameNode: RenameNode(nodeRepo),
      measureLatency: MeasureLatency(nodeRepo),
      settingsCubit: settings,
    );
    await nodes.load();

    final connRepo = _SimpleConnRepo();
    final events = StreamController<SystemEventType>.broadcast();
    final cubit = ConnectionCubit(
      connect: Connect(connRepo),
      disconnect: Disconnect(connRepo),
      watchTraffic: WatchTraffic(connRepo),
      getTotals: GetTotals(connRepo),
      isCoreInstalled: IsCoreInstalled(connRepo),
      installCore: InstallCore(connRepo),
      downloadCore: DownloadCore(connRepo),
      settingsCubit: settings,
      nodesCubit: nodes,
      systemEvents: SystemEventsService(overrideStream: events.stream),
    );
    addTearDown(() async {
      await cubit.close();
      await events.close();
    });

    events.add(SystemEventType.toggleHotkey);
    await Future.delayed(const Duration(milliseconds: 30));
    expect(cubit.state.status, ConnectionStatus.connected);

    events.add(SystemEventType.toggleHotkey);
    await Future.delayed(const Duration(milliseconds: 30));
    expect(cubit.state.status, ConnectionStatus.disconnected);
  });

  test('SettingsBackupService exports without secrets and preserves local secret on import (6.10)',
      () {
    const svc = SettingsBackupService();
    const original = AppSettings(
      clashApiSecret: 'local-super-secret-xyz',
      selectedNodeId: 'node-123',
      fallbackNodeId: 'node-456',
      blockAds: true,
      killSwitch: true,
      connectionMode: ConnectionMode.tun,
      customRules: [
        RoutingRule(remarks: 'Dev', outboundTag: 'proxy', domain: ['domain:github.com']),
      ],
    );

    final exported = svc.exportWithoutSecrets(original);
    expect(exported, isNot(contains('local-super-secret-xyz')));
    expect(exported, isNot(contains('node-123')));
    expect(exported, isNot(contains('node-456')));
    expect(exported, contains('github.com'));

    const targetHost = AppSettings(
      clashApiSecret: 'target-host-secret-999',
      selectedNodeId: 'host-node-1',
      fallbackNodeId: 'host-node-2',
    );
    final merged = svc.importInto(exported, targetHost);
    expect(merged.clashApiSecret, 'target-host-secret-999');
    expect(merged.selectedNodeId, 'host-node-1');
    expect(merged.fallbackNodeId, 'host-node-2');
    expect(merged.blockAds, isTrue);
    expect(merged.killSwitch, isTrue);
    expect(merged.connectionMode, ConnectionMode.tun);
    expect(merged.customRules.single.remarks, 'Dev');
  });

  test('FileLogger rotates log archives up to maxBackups (7.7)', () {
    final logPath = paths.file('app.log').path;
    for (var i = 1; i <= 5; i++) {
      File(logPath).writeAsStringSync('batch-$i');
      FileLogger.rotateFile(logPath, maxBackups: 3);
    }
    expect(File('$logPath.1').readAsStringSync(), 'batch-5');
    expect(File('$logPath.2').readAsStringSync(), 'batch-4');
    expect(File('$logPath.3').readAsStringSync(), 'batch-3');
    expect(File('$logPath.4').existsSync(), isFalse);
  });

  test('integration: crash recovery restores saved proxy backup and clears leftover Kill Switch state (7.10)',
      () async {
    // Simulate a crashed previous session that wrote proxy_backup.json and
    // killswitch.json on disk without running disable().
    final backupJson = const SystemProxySnapshot(
      port: 2080,
      macServices: {
        'Wi-Fi': MacServiceProxyBackup(
          web: ProxyEndpointState(enabled: true, server: '10.1.1.1', port: 3128),
          secureWeb: ProxyEndpointState(enabled: false, server: '', port: 0),
          socks: ProxyEndpointState(enabled: false, server: '', port: 0),
          bypassDomains: ['corp.local'],
        ),
      },
    ).toJson();
    await File(paths.proxyBackupPath).writeAsString(jsonEncode(backupJson));
    await File(paths.killSwitchStatePath).writeAsString('{"armed":true}');

    final restoredCmds = <String>[];
    final slots = <String, String>{};
    final proxyMgr = SystemProxyManager(
      paths,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
      runProcess: (exe, args) async {
        restoredCmds.add(args.join(' '));
        if (args.first.endsWith('proxystate')) {
          final kind = args.first.substring(4, args.first.length - 5);
          slots['-get$kind'] = args.last == 'on'
              ? 'Enabled: Yes\nServer: 10.1.1.1\nPort: 3128\n'
              : 'Enabled: No\nServer: 127.0.0.1\nPort: 2080\n';
        }
        if (args.first == '-getwebproxy' ||
            args.first == '-getsecurewebproxy' ||
            args.first == '-getsocksfirewallproxy') {
          return ProcessResult(
            0,
            0,
            slots[args.first] ?? 'Enabled: Yes\nServer: 127.0.0.1\nPort: 2080\n',
            '',
          );
        }
        return ProcessResult(0, 0, '', '');
      },
    );

    final ksMgr = KillSwitchManager(
      paths,
      isMacOSOverride: false,
      isWindowsOverride: false,
    );

    await proxyMgr.restore();
    await ksMgr.restoreOnStartup();

    expect(File(paths.proxyBackupPath).existsSync(), isFalse);
    expect(File(paths.killSwitchStatePath).existsSync(), isFalse);
    expect(restoredCmds, contains('-setwebproxy Wi-Fi 10.1.1.1 3128'));
    expect(restoredCmds, contains('-setwebproxystate Wi-Fi on'));
    expect(restoredCmds, contains('-setsecurewebproxystate Wi-Fi off'));
    expect(restoredCmds, contains('-setproxybypassdomains Wi-Fi corp.local'));
  });
}
