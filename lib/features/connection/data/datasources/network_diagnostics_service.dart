import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:l/l.dart';

import '../../../settings/domain/entities/app_settings.dart';

/// Snapshot of egress IPv4, IPv6, DNS resolver and exit country diagnostics.
class NetworkDiagnosticsResult extends Equatable {
  const NetworkDiagnosticsResult({
    this.ipv4,
    this.ipv6,
    this.country,
    this.countryCode,
    this.city,
    this.isp,
    this.dnsIp,
    this.dnsGeo,
    required this.connectionMode,
    required this.viaProxy,
    required this.checkedAt,
    this.errors = const [],
  });

  final String? ipv4;
  final String? ipv6;
  final String? country;
  final String? countryCode;
  final String? city;
  final String? isp;
  final String? dnsIp;
  final String? dnsGeo;
  final ConnectionMode connectionMode;
  final bool viaProxy;
  final DateTime checkedAt;
  final List<String> errors;

  String? get locationSummary {
    final parts = [
      if (country != null && country!.isNotEmpty) country!,
      if (countryCode != null && countryCode!.isNotEmpty) '($countryCode)',
      if (city != null && city!.isNotEmpty) '· $city',
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }

  @override
  List<Object?> get props => [
        ipv4,
        ipv6,
        country,
        countryCode,
        city,
        isp,
        dnsIp,
        dnsGeo,
        connectionMode,
        viaProxy,
        checkedAt,
        errors,
      ];
}

typedef HttpTextFetcher = Future<String?> Function(
  Uri uri, {
  int? proxyPort,
  Duration timeout,
});

/// Performs independent IPv4, IPv6, DNS resolver and exit-country probes
/// (routing through the active VPN proxy or TUN).
class NetworkDiagnosticsService {
  const NetworkDiagnosticsService({HttpTextFetcher? fetcher})
      : _fetcher = fetcher;

  final HttpTextFetcher? _fetcher;

  static const _timeout = Duration(seconds: 7);

  Future<NetworkDiagnosticsResult> run({
    required bool isConnected,
    required AppSettings settings,
  }) async {
    final useLocalProxy =
        isConnected && settings.connectionMode == ConnectionMode.systemProxy;
    final proxyPort = useLocalProxy ? settings.localPort : null;
    final errors = <String>[];

    final results = await Future.wait([
      _probeIpv4AndGeo(proxyPort, errors),
      _probeIpv6(proxyPort),
      _probeDns(proxyPort, errors),
    ]);

    final geo = results[0] as _GeoInfo;
    final ipv6 = results[1] as String?;
    final dns = results[2] as _DnsInfo;

    return NetworkDiagnosticsResult(
      ipv4: geo.ip,
      ipv6: ipv6,
      country: geo.country,
      countryCode: geo.countryCode,
      city: geo.city,
      isp: geo.isp,
      dnsIp: dns.ip,
      dnsGeo: dns.geo,
      connectionMode: settings.connectionMode,
      viaProxy: isConnected,
      checkedAt: DateTime.now(),
      errors: errors,
    );
  }

  Future<_GeoInfo> _probeIpv4AndGeo(int? proxyPort, List<String> errors) async {
    // 1) ip-api.com (fast, IPv4 + country + city + ISP)
    final ipApiBody = await _get(
      Uri.parse(
        'http://ip-api.com/json/?fields=status,country,countryCode,city,isp,query',
      ),
      proxyPort: proxyPort,
    );
    if (ipApiBody != null) {
      final parsed = _parseIpApiGeo(ipApiBody);
      if (parsed != null) return parsed;
    }

    // 2) Fallback: ipwho.is (HTTPS)
    final whoBody = await _get(
      Uri.parse('https://ipwho.is/'),
      proxyPort: proxyPort,
    );
    if (whoBody != null) {
      final parsed = _parseIpWhoIs(whoBody);
      if (parsed != null) return parsed;
    }

    // 3) Fallback: ipify IPv4 only
    final ipifyBody = await _get(
      Uri.parse('https://api4.ipify.org?format=json'),
      proxyPort: proxyPort,
    );
    if (ipifyBody != null) {
      final ip = parseIpify(ipifyBody);
      if (ip != null) return _GeoInfo(ip: ip);
    }

    errors.add('IPv4/Geo probe failed');
    return const _GeoInfo();
  }

  Future<String?> _probeIpv6(int? proxyPort) async {
    final body = await _get(
      Uri.parse('https://api6.ipify.org?format=json'),
      proxyPort: proxyPort,
      timeout: const Duration(seconds: 5),
    );
    if (body == null) return null;
    final ip = parseIpify(body);
    return (ip != null && ip.contains(':')) ? ip : null;
  }

  Future<_DnsInfo> _probeDns(int? proxyPort, List<String> errors) async {
    // 1) edns.ip-api.com echoes the exact authoritative DNS resolver IP + geo.
    final ednsBody = await _get(
      Uri.parse('http://edns.ip-api.com/json'),
      proxyPort: proxyPort,
    );
    if (ednsBody != null) {
      final parsed = _parseEdns(ednsBody);
      if (parsed != null) return parsed;
    }

    // 2) Fallback: Cloudflare trace (shows edge colo & client loc).
    final cfBody = await _get(
      Uri.parse('https://1.1.1.1/cdn-cgi/trace'),
      proxyPort: proxyPort,
    );
    if (cfBody != null) {
      final parsed = _parseCloudflareTrace(cfBody);
      if (parsed != null) return parsed;
    }

    errors.add('DNS probe failed');
    return const _DnsInfo();
  }

  Future<String?> _get(
    Uri uri, {
    int? proxyPort,
    Duration timeout = _timeout,
  }) async {
    if (_fetcher != null) {
      return _fetcher(uri, proxyPort: proxyPort, timeout: timeout);
    }
    final client = HttpClient()..connectionTimeout = timeout;
    if (proxyPort != null) {
      client.findProxy = (_) => 'PROXY 127.0.0.1:$proxyPort';
    }
    try {
      final req = await client.getUrl(uri).timeout(timeout);
      req.headers.set('User-Agent', 'ForwardRay-Diagnostics/1.0');
      final resp = await req.close().timeout(timeout);
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      return await utf8.decoder.bind(resp).join().timeout(timeout);
    } catch (e) {
      l.d('diagnostics: probe $uri failed: $e');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static _GeoInfo? _parseIpApiGeo(String body) {
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      if (j['status'] != 'success') return null;
      return _GeoInfo(
        ip: j['query'] as String?,
        country: j['country'] as String?,
        countryCode: j['countryCode'] as String?,
        city: j['city'] as String?,
        isp: j['isp'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static _GeoInfo? _parseIpWhoIs(String body) {
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      if (j['success'] == false) return null;
      final conn = j['connection'] as Map?;
      return _GeoInfo(
        ip: j['ip'] as String?,
        country: j['country'] as String?,
        countryCode: j['country_code'] as String?,
        city: j['city'] as String?,
        isp: conn?['isp'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static String? parseIpify(String body) {
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      final ip = (j['ip'] as String?)?.trim();
      return (ip == null || ip.isEmpty) ? null : ip;
    } catch (_) {
      return null;
    }
  }

  static _DnsInfo? _parseEdns(String body) {
    try {
      final j = jsonDecode(body) as Map<String, dynamic>;
      final dns = j['dns'] as Map?;
      if (dns == null) return null;
      final ip = (dns['ip'] as String?)?.trim();
      final geo = (dns['geo'] as String?)?.trim();
      if (ip == null || ip.isEmpty) return null;
      return _DnsInfo(ip: ip, geo: geo);
    } catch (_) {
      return null;
    }
  }

  static _DnsInfo? _parseCloudflareTrace(String body) {
    final map = <String, String>{};
    for (final line in body.split('\n')) {
      final idx = line.indexOf('=');
      if (idx > 0) {
        map[line.substring(0, idx).trim()] = line.substring(idx + 1).trim();
      }
    }
    final ip = map['ip'];
    final loc = map['loc'];
    final colo = map['colo'];
    if (ip == null || ip.isEmpty) return null;
    final geo = [
      if (loc != null && loc.isNotEmpty) loc,
      if (colo != null && colo.isNotEmpty) 'CF $colo',
    ].join(' · ');
    return _DnsInfo(ip: ip, geo: geo.isEmpty ? null : geo);
  }
}

class _GeoInfo {
  const _GeoInfo({
    this.ip,
    this.country,
    this.countryCode,
    this.city,
    this.isp,
  });

  final String? ip;
  final String? country;
  final String? countryCode;
  final String? city;
  final String? isp;
}

class _DnsInfo {
  const _DnsInfo({this.ip, this.geo});
  final String? ip;
  final String? geo;
}
