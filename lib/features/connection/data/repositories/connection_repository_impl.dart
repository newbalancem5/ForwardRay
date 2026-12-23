import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:l/l.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/security/file_permissions.dart';
import '../../../../core/storage/app_paths.dart';
import '../../../proxy/domain/entities/proxy_node.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../domain/entities/active_connection.dart';
import '../../domain/entities/traffic.dart';
import '../../domain/repositories/connection_repository.dart';
import '../datasources/clash_api_client.dart';
import '../datasources/config_builder.dart';
import '../datasources/core_downloader.dart';
import '../datasources/kill_switch_manager.dart';
import '../datasources/ruleset_manager.dart';
import '../datasources/singbox_process.dart';
import '../datasources/system_proxy_manager.dart';

class ConnectionRepositoryImpl implements ConnectionRepository {
  ConnectionRepositoryImpl({
    required AppPaths paths,
    required SingBoxProcess process,
    required ConfigBuilder configBuilder,
    required SystemProxyManager systemProxy,
    required KillSwitchManager killSwitch,
    required CoreDownloader coreDownloader,
    required RuleSetManager ruleSets,
  })  : _paths = paths,
        _process = process,
        _configBuilder = configBuilder,
        _systemProxy = systemProxy,
        _killSwitch = killSwitch,
        _coreDownloader = coreDownloader,
        _ruleSets = ruleSets;

  final AppPaths _paths;
  final SingBoxProcess _process;
  final ConfigBuilder _configBuilder;
  final SystemProxyManager _systemProxy;
  final KillSwitchManager _killSwitch;
  final CoreDownloader _coreDownloader;
  final RuleSetManager _ruleSets;

  ClashApiClient? _clash;
  AppSettings? _activeSettings;

  @override
  bool get isKillSwitchActive => _killSwitch.isArmed;

  @override
  Future<void> connect(ProxyNode node, AppSettings settings) async {
    final isTun = settings.connectionMode == ConnectionMode.tun;
    l.i('connect: node=${node.name} (${node.protocol.name}) '
        'connMode=${settings.connectionMode.name} killSwitch=${settings.killSwitch} '
        'mode=${settings.routingMode.name} perApp=${settings.perAppMode.name} '
        'rules=${settings.customRules.length} blockAds=${settings.blockAds}');

    final config = _configBuilder.build(
      node: node,
      settings: settings,
      cacheDir: _paths.cacheDir,
    );

    // Fetch any geo rule-sets the config references, then drop rules whose
    // databases are still unavailable — degraded routing beats a dead core.
    final route = config['route'] as Map<String, dynamic>;
    final tags = ((route['rule_set'] as List?) ?? const [])
        .map((s) => (s as Map)['tag'] as String)
        .toSet();
    if (tags.isNotEmpty) {
      final missing = await _ruleSets.ensure(tags);
      if (missing.isNotEmpty) {
        l.w('connect: rule-sets unavailable, their rules are skipped: '
            '${missing.join(', ')}');
      }
      RuleSetManager.pruneMissing(config, missing);
    }

    const encoder = JsonEncoder.withIndent('  ');
    await File(_paths.configPath).writeAsString(encoder.convert(config));
    await FilePermissions.restrictToOwner(_paths.configPath);

    // Prepare Kill Switch rules if enabled; otherwise ensure stale rules are cleared.
    String? pfConfPath;
    var ksServerIps = const <String>[];
    if (settings.killSwitch) {
      pfConfPath = await _killSwitch.prepare(
        mode: settings.connectionMode,
        serverHost: node.server,
        serverPort: node.port,
        bypassLan: settings.bypassLan,
      );
      ksServerIps = await _killSwitch.resolveServerIps(node.server);
    } else {
      await _killSwitch.markDisarmed();
    }

    // If switching from System Proxy to TUN, clear any leftover OS proxy first.
    if (isTun && _systemProxy.isEnabled) {
      await _systemProxy.disable();
    }

    final err = await _process.start(
      privileged: isTun,
      killSwitchPfConfPath: pfConfPath,
      killSwitchServerIps: ksServerIps,
      killSwitchServerPort: settings.killSwitch ? node.port : null,
      killSwitchBypassLan: settings.bypassLan,
    );
    if (err != null) {
      l.e('connect: core start failed: $err');
      await _killSwitch.markDisarmed();
      if (err == 'CORE_NOT_FOUND') throw const CoreNotFoundFailure();
      if (err == 'ELEVATION_CANCELLED') {
        throw const ElevationCancelledFailure();
      }
      if (err.startsWith('CONFIG_INVALID:')) {
        throw ConfigFailure(err.substring('CONFIG_INVALID:'.length));
      }
      throw CoreStartFailure(err.replaceFirst('START_FAILED:', ''));
    }

    _clash = ClashApiClient(
      port: settings.clashApiPort,
      secret: settings.clashApiSecret,
    );
    _activeSettings = settings;

    if (!await _waitForCore()) {
      await _process.stop();
      await _killSwitch.markDisarmed();
      _clash = null;
      _activeSettings = null;
      final reason =
          await _coreFailureReason() ?? 'Clash API did not respond';
      l.e('connect: core died on startup: $reason');
      throw CoreStartFailure(reason);
    }

    // Verify real internet access through the selected server before taking
    // over the OS system proxy. (Skipped only in explicit Direct mode.)
    if (settings.routingMode != RoutingMode.direct) {
      final delayMs = await _clash!.testOutboundDelay(
        AppConstants.proxyTag,
        fallbackLocalProxyPort: settings.perAppMode == PerAppMode.include
            ? null
            : settings.localPort,
      );
      if (delayMs == null) {
        l.e('connect: selected server failed internet reachability check');
        await _process.stop();
        await _killSwitch.markDisarmed();
        _clash = null;
        _activeSettings = null;
        throw const ProxyUnreachableFailure();
      }
      l.i('connect: server internet check OK (${delayMs}ms)');
    }

    if (!isTun) {
      try {
        await _systemProxy.enable(settings.localPort);
      } catch (e) {
        await _process.stop();
        await _killSwitch.markDisarmed();
        _clash = null;
        _activeSettings = null;
        rethrow;
      }
      l.i('connect: up, system proxy on 127.0.0.1:${settings.localPort}');
    } else {
      l.i('connect: up, TUN mode active (killSwitch=${settings.killSwitch})');
    }

    // Now that the tunnel is up, fetch rule-sets that failed the direct
    // download and refresh stale ones — ready for the next (re)connect.
    if (tags.isNotEmpty) {
      unawaited(_ruleSets.syncViaProxy(tags, proxyPort: settings.localPort));
    }
  }

  /// Last FATAL/ERROR line from core.log — the actual reason the core died,
  /// which the generic "API did not respond" message hides.
  Future<String?> _coreFailureReason() async {
    try {
      final lines = await File(_paths.logPath).readAsLines();
      final bad = lines.lastWhere(
        (ln) => ln.contains('FATAL') || ln.contains('ERROR'),
        orElse: () => '',
      );
      final clean = bad.replaceAll(RegExp('\x1B\\[[0-9;]*m'), '').trim();
      return clean.isEmpty ? null : clean;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _waitForCore() async {
    for (var i = 0; i < 35; i++) {
      if (!_process.isRunning) return false;
      if (await _clash!.ping()) return true;
      await Future.delayed(const Duration(milliseconds: 200));
    }
    return false;
  }

  @override
  Future<void> disconnect({bool preserveKillSwitch = false}) async {
    l.i('disconnect (preserveKillSwitch=$preserveKillSwitch)');
    _clash?.closeTraffic();

    if (preserveKillSwitch && _killSwitch.isArmed) {
      // Fail-closed: keep system proxy pointing at the closed local port
      // (in System Proxy mode) or keep the elevated TUN supervisor + pf/FW
      // rules alive (in TUN mode) while auto-reconnect runs.
      await _process.stop(keepSupervisorAlive: _process.isPrivileged);
      _clash = null;
      return;
    }

    try {
      if (_systemProxy.isEnabled) {
        await _systemProxy.disable();
      }
    } catch (e) {
      l.w('disconnect: failed to restore system proxy: $e');
    }
    await _process.stop(keepSupervisorAlive: false);
    await _killSwitch.markDisarmed();
    _clash = null;
    _activeSettings = null;
  }

  @override
  Stream<TrafficSample> watchTraffic() {
    final clash = _clash;
    if (clash == null) return const Stream.empty();
    return clash.trafficStream();
  }

  @override
  Future<TrafficTotals> getTotals() async =>
      await _clash?.totals() ?? TrafficTotals.zero;

  @override
  Future<List<ActiveConnection>> getActiveConnections() async =>
      await _clash?.connections() ?? const [];

  @override
  Stream<int> watchUnexpectedExit() => _process.unexpectedExits;

  @override
  Future<bool> checkConnectivity() async {
    if (!_process.isRunning || _clash == null) return false;
    final settings = _activeSettings;
    if (settings != null && settings.routingMode == RoutingMode.direct) {
      return _clash!.ping();
    }
    final delay = await _clash!.testOutboundDelay(
      AppConstants.proxyTag,
      fallbackLocalProxyPort: settings?.perAppMode == PerAppMode.include
          ? null
          : settings?.localPort,
    );
    return delay != null;
  }

  @override
  Future<void> reapplySystemProxy() async {
    if (_activeSettings?.connectionMode == ConnectionMode.tun) return;
    await _systemProxy.reapplyIfEnabled();
  }

  @override
  Future<bool> isCoreInstalled() async =>
      (await _process.resolveBinary()) != null;

  @override
  Future<void> installCore(String sourcePath) =>
      _process.installBinary(sourcePath);

  @override
  Future<void> downloadCore({void Function(double progress)? onProgress}) =>
      _coreDownloader.download(AppConstants.singBoxVersion,
          onProgress: onProgress);
}
