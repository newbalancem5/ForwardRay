import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:l/l.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/entities/active_connection.dart';
import '../../domain/entities/traffic.dart';

/// Talks to sing-box's Clash API for liveness, live traffic and delay tests.
class ClashApiClient {
  ClashApiClient({required this.port, required this.secret});

  final int port;
  final String secret;

  String get _base => 'http://127.0.0.1:$port';
  Map<String, String> get _headers =>
      secret.isEmpty ? {} : {'Authorization': 'Bearer $secret'};

  static const _probeUrls = [
    'http://www.gstatic.com/generate_204',
    'http://cp.cloudflare.com/generate_204',
  ];

  WebSocketChannel? _trafficChannel;

  Stream<TrafficSample> trafficStream() {
    final tokenQuery = secret.isEmpty ? '' : '?token=$secret';
    final uri = Uri.parse('ws://127.0.0.1:$port/traffic$tokenQuery');
    final channel = WebSocketChannel.connect(uri);
    _trafficChannel = channel;
    return channel.stream.map((event) {
      try {
        final j = jsonDecode(event as String) as Map<String, dynamic>;
        return TrafficSample(
          (j['up'] as num?)?.toInt() ?? 0,
          (j['down'] as num?)?.toInt() ?? 0,
        );
      } catch (_) {
        return TrafficSample.zero;
      }
    });
  }

  void closeTraffic() {
    _trafficChannel?.sink.close();
    _trafficChannel = null;
  }

  Future<TrafficTotals> totals() async {
    final snap = await connectionsSnapshot();
    return snap.totals;
  }

  Future<List<ActiveConnection>> connections() async {
    final snap = await connectionsSnapshot();
    return snap.connections;
  }

  Future<({TrafficTotals totals, List<ActiveConnection> connections})>
      connectionsSnapshot() async {
    try {
      final res = await http
          .get(Uri.parse('$_base/connections'), headers: _headers)
          .timeout(const Duration(seconds: 3));
      if (res.statusCode != 200) {
        return (totals: TrafficTotals.zero, connections: const <ActiveConnection>[]);
      }
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final totals = TrafficTotals(
        (j['uploadTotal'] as num?)?.toInt() ?? 0,
        (j['downloadTotal'] as num?)?.toInt() ?? 0,
      );
      final rawConns = (j['connections'] as List?) ?? const [];
      final conns = rawConns
          .whereType<Map>()
          .map((m) => ActiveConnection.fromClashJson(m.cast<String, dynamic>()))
          .toList();
      return (totals: totals, connections: conns);
    } catch (_) {
      return (totals: TrafficTotals.zero, connections: const <ActiveConnection>[]);
    }
  }

  /// Confirms the API is reachable (core up and listening).
  Future<bool> ping() async {
    try {
      final res = await http
          .get(Uri.parse('$_base/version'), headers: _headers)
          .timeout(const Duration(seconds: 2));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Tests real internet reachability *through* a specific sing-box outbound
  /// (e.g. `proxy`) using the Clash API delay endpoint. Unlike a local-proxy
  /// HTTP request, this always dials through the chosen outbound even when
  /// per-app include mode excludes ForwardRay itself.
  ///
  /// Returns measured latency in ms on success, or null if unreachable.
  Future<int?> testOutboundDelay(
    String outboundTag, {
    Duration timeout = const Duration(seconds: 5),
    int? fallbackLocalProxyPort,
  }) async {
    var apiUnsupported = false;
    for (final probeUrl in _probeUrls) {
      final uri = Uri.parse(
        '$_base/proxies/${Uri.encodeComponent(outboundTag)}/delay',
      ).replace(queryParameters: {
        'url': probeUrl,
        'timeout': '${timeout.inMilliseconds}',
      });
      try {
        final res = await http
            .get(uri, headers: _headers)
            .timeout(timeout + const Duration(seconds: 2));
        if (res.statusCode == 200) {
          final j = jsonDecode(res.body) as Map<String, dynamic>;
          final delay = (j['delay'] as num?)?.toInt();
          if (delay != null && delay >= 0) return delay;
        } else if (res.statusCode == 404) {
          apiUnsupported = true;
          break;
        } else {
          l.w('clash_api: delay test ($probeUrl) -> HTTP ${res.statusCode} '
              '${res.body}');
        }
      } catch (e) {
        l.w('clash_api: delay test ($probeUrl) failed: $e');
      }
    }

    if (apiUnsupported && fallbackLocalProxyPort != null) {
      return _testViaLocalProxy(fallbackLocalProxyPort, timeout: timeout);
    }
    return null;
  }

  Future<int?> _testViaLocalProxy(
    int localPort, {
    required Duration timeout,
  }) async {
    for (final probeUrl in _probeUrls) {
      final client = HttpClient()
        ..connectionTimeout = timeout
        ..findProxy = (_) => 'PROXY 127.0.0.1:$localPort';
      final sw = Stopwatch()..start();
      try {
        final req = await client.getUrl(Uri.parse(probeUrl)).timeout(timeout);
        final resp = await req.close().timeout(timeout);
        await resp.drain<void>();
        if (resp.statusCode >= 200 && resp.statusCode < 400) {
          sw.stop();
          return sw.elapsedMilliseconds;
        }
      } catch (e) {
        l.w('clash_api: proxy fallback probe ($probeUrl) failed: $e');
      } finally {
        client.close(force: true);
      }
    }
    return null;
  }
}
