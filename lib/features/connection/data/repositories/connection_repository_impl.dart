import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:l/l.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/error/failure.dart';
import '../../../../core/storage/app_paths.dart';
import '../../../proxy/domain/entities/proxy_node.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../domain/entities/traffic.dart';
import '../../domain/repositories/connection_repository.dart';
import '../datasources/clash_api_client.dart';
import '../datasources/config_builder.dart';
import '../datasources/core_downloader.dart';
import '../datasources/ruleset_manager.dart';
import '../datasources/singbox_process.dart';
import '../datasources/system_proxy_manager.dart';

class ConnectionRepositoryImpl implements ConnectionRepository {
  ConnectionRepositoryImpl({
    required AppPaths paths,
    required SingBoxProcess process,
    required ConfigBuilder configBuilder,
    required SystemProxyManager systemProxy,
    required CoreDownloader coreDownloader,
    required RuleSetManager ruleSets,
  })  : _paths = paths,
        _process = process,
        _configBuilder = configBuilder,
        _systemProxy = systemProxy,
        _coreDownloader = coreDownloader,
        _ruleSets = ruleSets;

  final AppPaths _paths;
  final SingBoxProcess _process;
  final ConfigBuilder _configBuilder;
  final SystemProxyManager _systemProxy;
  final CoreDownloader _coreDownloader;
  final RuleSetManager _ruleSets;

  ClashApiClient? _clash;

  @override
  Future<void> connect(ProxyNode node, AppSettings settings) async {
    l.i('connect: node=${node.name} (${node.protocol.name}) '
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

    final err = await _process.start();
    if (err != null) {
      l.e('connect: core start failed: $err');
      if (err == 'CORE_NOT_FOUND') throw const CoreNotFoundFailure();
      if (err.startsWith('CONFIG_INVALID:')) {
        throw ConfigFailure(err.substring('CONFIG_INVALID:'.length));
      }
      throw CoreStartFailure(err.replaceFirst('START_FAILED:', ''));
    }

    _clash =
        ClashApiClient(port: settings.clashApiPort, secret: settings.clashApiSecret);

    if (!await _waitForCore()) {
      await _process.stop();
      final reason =
          await _coreFailureReason() ?? 'Clash API did not respond';
      l.e('connect: core died on startup: $reason');
      throw CoreStartFailure(reason);
    }

    await _systemProxy.enable(settings.localPort);
    l.i('connect: up, system proxy on 127.0.0.1:${settings.localPort}');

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
      // Strip ANSI color codes the core writes to its log.
      final clean = bad.replaceAll(RegExp('\x1B\\[[0-9;]*m'), '').trim();
      return clean.isEmpty ? null : clean;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _waitForCore() async {
    for (var i = 0; i < 25; i++) {
      if (!_process.isRunning) return false;
      if (await _clash!.ping()) return true;
      await Future.delayed(const Duration(milliseconds: 200));
    }
    return false;
  }

  @override
  Future<void> disconnect() async {
    l.i('disconnect');
    _clash?.closeTraffic();
    try {
      await _systemProxy.disable();
    } catch (e) {
      l.w('disconnect: failed to restore system proxy: $e');
    }
    await _process.stop();
    _clash = null;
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
