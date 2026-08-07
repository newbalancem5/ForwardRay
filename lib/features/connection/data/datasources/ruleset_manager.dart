import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:l/l.dart';
import 'package:path/path.dart' as p;

import '../../../../core/storage/app_paths.dart';

/// Keeps .srs rule-set files on disk so the core never downloads anything at
/// startup: a failed remote rule-set fetch is fatal for sing-box, and both
/// GitHub (from some regions) and arbitrary domains (through some proxy
/// servers) are unreliable.
class RuleSetManager {
  RuleSetManager(this._paths);

  final AppPaths _paths;

  static const _staleAfter = Duration(days: 3);
  static const _timeout = Duration(seconds: 12);

  /// Tried in order; the jsDelivr variants stay reachable in regions where
  /// raw.githubusercontent.com is blocked.
  static const _mirrors = [
    'https://raw.githubusercontent.com/SagerNet/{repo}/rule-set/{tag}.srs',
    'https://cdn.jsdelivr.net/gh/SagerNet/{repo}@rule-set/{tag}.srs',
    'https://fastly.jsdelivr.net/gh/SagerNet/{repo}@rule-set/{tag}.srs',
    'https://testingcf.jsdelivr.net/gh/SagerNet/{repo}@rule-set/{tag}.srs',
  ];

  String get dir => p.join(_paths.cacheDir, 'rulesets');

  String pathFor(String tag) => p.join(dir, '$tag.srs');

  /// Makes sure every tag has a local file, downloading missing ones over a
  /// direct connection with mirror fallback. Returns the tags that are still
  /// unavailable — the caller prunes their rules instead of failing.
  Future<Set<String>> ensure(Iterable<String> tags) async {
    final missing = <String>{};
    final client = http.Client();
    try {
      for (final tag in tags) {
        if (File(pathFor(tag)).existsSync()) continue;
        if (!await _download(tag, client)) missing.add(tag);
      }
    } finally {
      client.close();
    }
    return missing;
  }

  /// Fetches missing files and refreshes ones older than [_staleAfter],
  /// tunnelling through the local proxy — call after a connection is up.
  /// Failures are ignored; the next sync retries.
  Future<void> syncViaProxy(Iterable<String> tags,
      {required int proxyPort}) async {
    final inner = HttpClient();
    inner.findProxy = (_) => 'PROXY 127.0.0.1:$proxyPort';
    inner.connectionTimeout = _timeout;
    final client = IOClient(inner);
    try {
      for (final tag in tags) {
        final file = File(pathFor(tag));
        if (file.existsSync() &&
            DateTime.now().difference(file.lastModifiedSync()) < _staleAfter) {
          continue;
        }
        await _download(tag, client);
      }
    } finally {
      client.close();
    }
  }

  /// Strips rules referencing unavailable rule-set tags from a generated
  /// config (route.rules, dns.rules, route.rule_set) so a missing database
  /// degrades that one rule instead of killing the core at startup.
  static void pruneMissing(Map<String, dynamic> config, Set<String> missing) {
    if (missing.isEmpty) return;
    bool refersMissing(dynamic rule) {
      final sets = (rule as Map)['rule_set'];
      return sets is List && sets.any(missing.contains);
    }

    final route = config['route'] as Map<String, dynamic>?;
    if (route != null) {
      (route['rules'] as List?)?.removeWhere(refersMissing);
      final sets = route['rule_set'] as List?;
      if (sets != null) {
        sets.removeWhere((s) => missing.contains((s as Map)['tag']));
        if (sets.isEmpty) route.remove('rule_set');
      }
    }
    ((config['dns'] as Map<String, dynamic>?)?['rules'] as List?)
        ?.removeWhere(refersMissing);
  }

  Future<bool> _download(String tag, http.Client client) async {
    final repo = tag.startsWith('geoip-') ? 'sing-geoip' : 'sing-geosite';
    for (final mirror in _mirrors) {
      final url = mirror.replaceAll('{repo}', repo).replaceAll('{tag}', tag);
      try {
        final resp = await client.get(Uri.parse(url)).timeout(_timeout);
        final bytes = resp.bodyBytes;
        // Compiled rule-sets start with the magic bytes "SRS" — anything else
        // (mirror error page, truncated body) must not be written to disk.
        if (resp.statusCode != 200 ||
            bytes.length < 8 ||
            bytes[0] != 0x53 ||
            bytes[1] != 0x52 ||
            bytes[2] != 0x53) {
          l.w('ruleset: $url -> HTTP ${resp.statusCode}, '
              '${bytes.length} bytes, not a rule-set');
          continue;
        }
        Directory(dir).createSync(recursive: true);
        final tmp = File('${pathFor(tag)}.tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        await tmp.rename(pathFor(tag));
        l.i('ruleset: $tag downloaded (${bytes.length} bytes) from $url');
        return true;
      } catch (e) {
        l.w('ruleset: $url -> $e');
      }
    }
    l.e('ruleset: $tag unavailable, all mirrors failed');
    return false;
  }
}
