import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:l/l.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/security/file_permissions.dart';
import '../../../../core/security/secret_storage.dart';
import '../../../../core/storage/app_paths.dart';
import '../../../connection/data/datasources/clash_api_client.dart';
import '../../../connection/data/datasources/config_builder.dart';
import '../../../connection/data/datasources/singbox_process.dart';
import '../../domain/entities/proxy_node.dart';
import 'tcp_pinger.dart';

/// Measures server reachability and latency using real proxy protocol handshakes
/// via a temporary local `sing-box` probe instance (Clash API delay test),
/// bounded to [concurrency] parallel checks.
///
/// Automatically falls back to bounded TCP pings if the `sing-box` binary is
/// unavailable.
class ProtocolPinger {
  ProtocolPinger({
    required AppPaths paths,
    required SingBoxProcess coreProcess,
    ConfigBuilder configBuilder = const ConfigBuilder(),
    TcpPinger tcpPinger = const TcpPinger(),
  })  : _paths = paths,
        _coreProcess = coreProcess,
        _configBuilder = configBuilder,
        _tcpPinger = tcpPinger;

  final AppPaths _paths;
  final SingBoxProcess _coreProcess;
  final ConfigBuilder _configBuilder;
  final TcpPinger _tcpPinger;

  static const defaultConcurrency = 6;

  /// Measures a single node via real protocol handshake (with TCP fallback).
  Future<int> measureOne(
    ProxyNode node, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final map = await measureBatch([node], concurrency: 1, timeout: timeout);
    return map[node.id] ?? -1;
  }

  /// Measures [nodes] with at most [concurrency] simultaneous probes, invoking
  /// [onResult] as each server finishes.
  Future<Map<String, int>> measureBatch(
    List<ProxyNode> nodes, {
    int concurrency = defaultConcurrency,
    Duration timeout = const Duration(seconds: 5),
    void Function(String nodeId, int latencyMs)? onResult,
  }) async {
    if (nodes.isEmpty) return const {};

    final binary = await _coreProcess.resolveBinary();
    if (binary != null) {
      final real = await _measureViaSingBox(
        binary,
        nodes,
        concurrency: concurrency,
        timeout: timeout,
        onResult: onResult,
      );
      if (real != null) return real;
    }

    // Fallback: bounded TCP ping pool.
    return runBoundedPool<ProxyNode, int>(
      items: nodes,
      concurrency: concurrency,
      worker: (node) => _tcpPinger.measure(node.server, node.port, timeout: timeout),
      onItemDone: (node, ms) => onResult?.call(node.id, ms),
      keyOf: (node) => node.id,
    );
  }

  Future<Map<String, int>?> _measureViaSingBox(
    String binary,
    List<ProxyNode> nodes, {
    required int concurrency,
    required Duration timeout,
    void Function(String nodeId, int latencyMs)? onResult,
  }) async {
    final port = await _findFreePort();
    if (port == null) return null;

    final secret = SecretGenerator.generateApiSecret(byteLength: 12);
    final probeConfigPath =
        _paths.file('probe_${DateTime.now().microsecondsSinceEpoch}.json').path;

    final outbounds = <Map<String, dynamic>>[
      {'type': 'direct', 'tag': AppConstants.directTag, 'domain_strategy': 'prefer_ipv4'},
    ];
    final tagById = <String, String>{};
    for (var i = 0; i < nodes.length; i++) {
      final tag = 'probe-$i';
      tagById[nodes[i].id] = tag;
      outbounds.add(_configBuilder.outbound(nodes[i], tag));
    }

    final config = {
      'log': {'level': 'error'},
      'experimental': {
        'clash_api': {
          'external_controller': '127.0.0.1:$port',
          'secret': secret,
        },
      },
      'dns': {
        'servers': [
          {'tag': 'local', 'address': 'local'},
        ],
        'strategy': 'prefer_ipv4',
      },
      'inbounds': const [],
      'outbounds': outbounds,
      'route': {
        'final': AppConstants.directTag,
        'auto_detect_interface': true,
      },
    };

    Process? proc;
    try {
      await File(probeConfigPath).writeAsString(jsonEncode(config), flush: true);
      await FilePermissions.restrictToOwner(probeConfigPath);

      proc = await Process.start(
        binary,
        ['run', '-c', probeConfigPath],
        workingDirectory: _paths.cacheDir,
      );
      // Drain streams so buffers never block.
      unawaited(proc.stdout.drain<void>());
      unawaited(proc.stderr.drain<void>());

      final api = ClashApiClient(port: port, secret: secret);
      var ready = false;
      for (var i = 0; i < 20; i++) {
        if (await api.ping()) {
          ready = true;
          break;
        }
        await Future.delayed(const Duration(milliseconds: 120));
      }
      if (!ready) return null;

      return await runBoundedPool<ProxyNode, int>(
        items: nodes,
        concurrency: concurrency,
        keyOf: (n) => n.id,
        worker: (node) async {
          final tag = tagById[node.id]!;
          final ms = await api.testOutboundDelay(tag, timeout: timeout);
          return ms ?? -1;
        },
        onItemDone: (node, ms) => onResult?.call(node.id, ms),
      );
    } catch (e) {
      l.w('protocol_pinger: real-protocol batch probe failed, falling back to TCP: $e');
      return null;
    } finally {
      proc?.kill(ProcessSignal.sigterm);
      if (proc != null) {
        await Future.any([
          proc.exitCode,
          Future.delayed(const Duration(milliseconds: 800)),
        ]);
        proc.kill(ProcessSignal.sigkill);
      }
      try {
        final f = File(probeConfigPath);
        if (f.existsSync()) await f.delete();
      } catch (_) {}
    }
  }

  Future<int?> _findFreePort() async {
    try {
      final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final p = s.port;
      await s.close();
      return p;
    } catch (_) {
      return null;
    }
  }

  /// Generic bounded-concurrency worker pool (exported for unit tests).
  static Future<Map<String, R>> runBoundedPool<T, R>({
    required List<T> items,
    required int concurrency,
    required Future<R> Function(T item) worker,
    required String Function(T item) keyOf,
    void Function(T item, R result)? onItemDone,
  }) async {
    final results = <String, R>{};
    if (items.isEmpty) return results;

    final limit = concurrency < 1 ? 1 : (concurrency > items.length ? items.length : concurrency);
    var nextIndex = 0;

    Future<void> runWorker() async {
      while (true) {
        final idx = nextIndex++;
        if (idx >= items.length) return;
        final item = items[idx];
        final res = await worker(item);
        results[keyOf(item)] = res;
        onItemDone?.call(item, res);
      }
    }

    await Future.wait(List.generate(limit, (_) => runWorker()));
    return results;
  }
}
