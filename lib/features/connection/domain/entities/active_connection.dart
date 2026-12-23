import 'package:equatable/equatable.dart';

/// Effective route observed by sing-box for an app or process.
enum AppEffectiveRoute { unknown, proxy, direct, mixed }

/// A single active socket reported by sing-box's Clash API (`/connections`).
class ActiveConnection extends Equatable {
  const ActiveConnection({
    required this.id,
    required this.network,
    required this.host,
    required this.destinationIp,
    required this.destinationPort,
    required this.processPath,
    required this.chains,
    required this.rule,
    required this.upload,
    required this.download,
  });

  final String id;
  final String network;
  final String host;
  final String destinationIp;
  final String destinationPort;
  final String processPath;
  final List<String> chains;
  final String rule;
  final int upload;
  final int download;

  bool get isProxied => chains.any((c) => c.toLowerCase() == 'proxy');
  bool get isDirect =>
      !isProxied && chains.any((c) => c.toLowerCase() == 'direct');

  String get routeLabel => chains.isEmpty ? 'unknown' : chains.first;

  String get target => host.isNotEmpty
      ? '$host:$destinationPort'
      : '$destinationIp:$destinationPort';

  /// Executable name from [processPath], e.g. `language_server` or `chrome.exe`.
  String get processName {
    if (processPath.isEmpty) return '';
    final normalized = processPath.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  /// macOS `.app` bundle path when [processPath] lives inside a bundle,
  /// otherwise [processName].
  String get appBundleOrName {
    final idx = processPath.indexOf('.app/');
    if (idx > 0 && processPath.startsWith('/')) {
      return processPath.substring(0, idx + 4);
    }
    return processName;
  }

  static ActiveConnection fromClashJson(Map<String, dynamic> j) {
    final meta =
        (j['metadata'] as Map?)?.cast<String, dynamic>() ?? const {};
    final chains = ((j['chains'] as List?) ?? const [])
        .map((e) => '$e')
        .where((e) => e.isNotEmpty)
        .toList();
    return ActiveConnection(
      id: '${j['id'] ?? ''}',
      network: '${meta['network'] ?? ''}',
      host: '${meta['host'] ?? ''}',
      destinationIp: '${meta['destinationIP'] ?? ''}',
      destinationPort: '${meta['destinationPort'] ?? ''}',
      processPath: '${meta['processPath'] ?? ''}',
      chains: chains,
      rule: '${j['rule'] ?? ''}',
      upload: (j['upload'] as num?)?.toInt() ?? 0,
      download: (j['download'] as num?)?.toInt() ?? 0,
    );
  }

  /// Aggregates effective routes (`proxy` / `direct` / `mixed`) per app key
  /// (lowercased macOS bundle path or executable name).
  static Map<String, AppEffectiveRoute> summarizeByApp(
    Iterable<ActiveConnection> connections,
  ) {
    final seenProxy = <String>{};
    final seenDirect = <String>{};
    for (final c in connections) {
      final key = c.appBundleOrName.trim().toLowerCase();
      if (key.isEmpty) continue;
      if (c.isProxied) seenProxy.add(key);
      if (c.isDirect) seenDirect.add(key);
    }
    final allKeys = {...seenProxy, ...seenDirect};
    return {
      for (final k in allKeys)
        k: seenProxy.contains(k) && seenDirect.contains(k)
            ? AppEffectiveRoute.mixed
            : seenProxy.contains(k)
                ? AppEffectiveRoute.proxy
                : AppEffectiveRoute.direct,
    };
  }

  @override
  List<Object?> get props => [
        id,
        network,
        host,
        destinationIp,
        destinationPort,
        processPath,
        chains,
        rule,
        upload,
        download,
      ];
}
