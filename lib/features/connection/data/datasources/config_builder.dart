import '../../../../core/constants/app_constants.dart';
import '../../../proxy/domain/entities/proxy_node.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/domain/entities/routing_rule.dart';

/// Builds a sing-box `config.json` (targeting the stable 1.11.x schema) from the
/// selected node, settings and routing mode.
///
/// Supports both System-Proxy mode (local `mixed` inbound) and full TUN mode
/// (`tun` + `mixed` inbound with `auto_route`, `strict_route`, IPv4+IPv6, and
/// DNS hijacking).
class ConfigBuilder {
  const ConfigBuilder();

  static const tunAddressIpv4 = '172.19.0.1/30';
  static const tunAddressIpv6 = 'fdfe:dcba:9876::1/126';

  Map<String, dynamic> build({
    required ProxyNode node,
    required AppSettings settings,
    required String cacheDir,
  }) {
    final isTun = settings.connectionMode == ConnectionMode.tun;
    return {
      'log': {'level': settings.logLevel, 'timestamp': true},
      'experimental': {
        'clash_api': {
          'external_controller': '127.0.0.1:${settings.clashApiPort}',
          'secret': settings.clashApiSecret,
        },
        'cache_file': {'enabled': true, 'path': '$cacheDir/cache.db'},
      },
      'dns': _dns(settings),
      'inbounds': [
        if (isTun)
          {
            'type': 'tun',
            'tag': 'tun-in',
            'address': [tunAddressIpv4, tunAddressIpv6],
            'mtu': 1500,
            'auto_route': true,
            'strict_route': true,
            'stack': 'mixed',
            'sniff': true,
            'sniff_override_destination': false,
          },
        {
          'type': 'mixed',
          'tag': 'mixed-in',
          'listen': '127.0.0.1',
          'listen_port': settings.localPort,
          'sniff': true,
          'sniff_override_destination': false,
        },
      ],
      // sing-box 1.11+ : `block`/`dns` outbounds are replaced by rule actions
      // (reject / hijack-dns) in the route section below.
      'outbounds': [
        outbound(node, AppConstants.proxyTag),
        {
          'type': 'direct',
          'tag': AppConstants.directTag,
          // v4 first here too: a v6 default route without real connectivity
          // makes every AAAA-preferring direct dial fail with
          // "no route to host".
          'domain_strategy': 'prefer_ipv4',
        },
      ],
      'route': _route(settings, cacheDir),
    };
  }

  // --- Outbound for a node ---
  Map<String, dynamic> outbound(ProxyNode node, String tag) {
    final out = <String, dynamic>{
      'type': node.protocol.singBoxType,
      'tag': tag,
      'server': node.server,
      'server_port': node.port,
      // Dial the server over IPv4 first: the system resolver returns AAAA
      // records too, and a v6 default route often exists without working v6
      // connectivity ("no route to host" on every proxied connection).
      'domain_strategy': 'prefer_ipv4',
    };

    switch (node.protocol) {
      case ProxyProtocol.vless:
        out['uuid'] = node.uuid;
        if (node.flow.isNotEmpty) out['flow'] = node.flow;
        out['packet_encoding'] = 'xudp';
      case ProxyProtocol.vmess:
        out['uuid'] = node.uuid;
        out['alter_id'] = node.alterId;
        out['security'] = node.encryption.isEmpty ? 'auto' : node.encryption;
      case ProxyProtocol.trojan:
        out['password'] = node.password;
      case ProxyProtocol.shadowsocks:
        out['method'] = node.method;
        out['password'] = node.password;
    }

    final tls = _tls(node);
    if (tls != null) out['tls'] = tls;
    final transport = _transport(node);
    if (transport != null) out['transport'] = transport;
    return out;
  }

  Map<String, dynamic>? _tls(ProxyNode node) {
    if (!node.isTls) return null;
    final tls = <String, dynamic>{
      'enabled': true,
      if (node.sni.isNotEmpty) 'server_name': node.sni,
      if (node.allowInsecure) 'insecure': true,
      if (node.alpn.isNotEmpty) 'alpn': node.alpn,
    };
    if (node.fingerprint.isNotEmpty) {
      tls['utls'] = {'enabled': true, 'fingerprint': node.fingerprint};
    }
    if (node.security == 'reality') {
      tls['reality'] = {
        'enabled': true,
        if (node.realityPublicKey.isNotEmpty)
          'public_key': node.realityPublicKey,
        if (node.realityShortId.isNotEmpty) 'short_id': node.realityShortId,
      };
    }
    return tls;
  }

  Map<String, dynamic>? _transport(ProxyNode node) {
    switch (node.network) {
      case 'ws':
        return {
          'type': 'ws',
          'path': node.wsPath.isEmpty ? '/' : node.wsPath,
          if (node.wsHost.isNotEmpty) 'headers': {'Host': node.wsHost},
        };
      case 'grpc':
        return {'type': 'grpc', 'service_name': node.grpcServiceName};
      case 'http':
      case 'h2':
        return {
          'type': 'http',
          if (node.wsHost.isNotEmpty) 'host': [node.wsHost],
          'path': node.wsPath.isEmpty ? '/' : node.wsPath,
        };
      case 'httpupgrade':
        return {
          'type': 'httpupgrade',
          if (node.wsHost.isNotEmpty) 'host': node.wsHost,
          'path': node.wsPath.isEmpty ? '/' : node.wsPath,
        };
      default:
        return null;
    }
  }

  // --- DNS ---
  Map<String, dynamic> _dns(AppSettings settings) => {
        'servers': [
          {
            'tag': 'remote',
            'address': 'https://1.1.1.1/dns-query',
            'detour': AppConstants.proxyTag,
          },
          // System resolver. Used for direct-routed destinations — a fixed
          // public DoH endpoint is exactly what regional DPI likes to break,
          // which turns every "bypass" rule into a dead connection.
          {'tag': 'local', 'address': 'local'},
          {'tag': 'block-dns', 'address': 'rcode://success'},
        ],
        'rules': [
          {'outbound': 'any', 'server': 'local'},
          // Answer ad domains with an empty response so they die at the
          // DNS level too, not just at connect time.
          if (settings.routingMode == RoutingMode.rule && settings.blockAds)
            {
              'rule_set': [_adsRuleSet],
              'server': 'block-dns',
              'disable_cache': true,
            },
        ],
        'final': 'remote',
        'strategy': 'prefer_ipv4',
        'disable_cache': false,
        if (settings.connectionMode == ConnectionMode.tun)
          'independent_cache': true,
      };

  // --- Route ---
  static const _adsRuleSet = 'geosite-category-ads-all';

  Map<String, dynamic> _route(AppSettings settings, String cacheDir) {
    final rules = <Map<String, dynamic>>[
      // Hijack DNS queries into the dns engine (rule action, 1.11+).
      {'protocol': 'dns', 'action': 'hijack-dns'},
    ];

    // Per-app filter. Matches by the process that opened the connection;
    // scope is inherently system-proxy — apps that ignore the OS proxy never
    // reach the inbound.
    if (settings.routingMode != RoutingMode.direct &&
        settings.perAppMode != PerAppMode.off) {
      final perApp = _perAppRule(settings);
      if (perApp != null) rules.add(perApp);
    }

    // Local .srs rule-sets referenced by the rules below.
    final ruleSets = <String>{};

    switch (settings.routingMode) {
      case RoutingMode.global:
        if (settings.bypassLan) rules.addAll(_lanRules());
      case RoutingMode.direct:
        break;
      case RoutingMode.rule:
        if (settings.bypassLan) rules.addAll(_lanRules());
        if (settings.blockAds) {
          ruleSets.add(_adsRuleSet);
          rules.add({
            'rule_set': [_adsRuleSet],
            'action': 'reject',
          });
        }
        for (final rule in settings.customRules) {
          if (!rule.enabled || !rule.hasMatchers) continue;
          rules.addAll(_customRule(rule, ruleSets));
        }
    }

    final finalOut = settings.routingMode == RoutingMode.direct
        ? AppConstants.directTag
        : AppConstants.proxyTag;

    return {
      'rules': rules,
      if (ruleSets.isNotEmpty)
        'rule_set': [
          for (final tag in ruleSets.toList()..sort()) _ruleSet(tag, cacheDir),
        ],
      'final': finalOut,
      'auto_detect_interface': true,
    };
  }

  /// Tests whether [processPath] (full executable path or process name)
  /// matches any entry in [perAppApps] using the exact same rules as
  /// [_perAppRule]. Used by helper-process diagnostics.
  static bool matchesPerAppSelection(
    String processPath,
    Iterable<String> perAppApps,
  ) {
    final baseName = processPath.contains('/')
        ? processPath.substring(processPath.lastIndexOf('/') + 1)
        : (processPath.contains('\\')
            ? processPath.substring(processPath.lastIndexOf('\\') + 1)
            : processPath);
    for (final raw in perAppApps) {
      final entry = raw.trim();
      if (entry.isEmpty) continue;
      if (entry.contains('/')) {
        final re = RegExp('^${RegExp.escape(entry)}/');
        if (re.hasMatch(processPath)) return true;
      } else {
        if (baseName.toLowerCase() == entry.toLowerCase() ||
            processPath.toLowerCase() == entry.toLowerCase()) {
          return true;
        }
      }
    }
    return false;
  }

  /// Builds the per-app route rule, or null when no apps are set.
  ///
  /// macOS entries are `.app` bundle paths matched by path prefix — GUI apps
  /// open connections from helper binaries inside the bundle ("Browser
  /// Helper", "Google Chrome Helper"), so matching the main executable's name
  /// would miss all their traffic. Plain entries (Windows exe names, manual
  /// input) match by executable name.
  Map<String, dynamic>? _perAppRule(AppSettings settings) {
    final names = <String>[];
    final pathRegexes = <String>[];
    for (final raw in settings.perAppApps) {
      final app = raw.trim();
      if (app.isEmpty) continue;
      if (app.contains('/')) {
        pathRegexes.add('^${RegExp.escape(app)}/');
      } else {
        names.add(app);
      }
    }
    if (names.isEmpty && pathRegexes.isEmpty) return null;

    // include: everything NOT from the chosen apps goes direct.
    final invert = settings.perAppMode == PerAppMode.include;
    final sink = {'outbound': AppConstants.directTag};

    // Keep the exception inside the selection filter so that custom rules,
    // LAN bypass and ad blocking still run. Never match a known foreign app.
    final selected = <Map<String, dynamic>>[
      if (names.isNotEmpty) {'process_name': names},
      if (pathRegexes.isNotEmpty) {'process_path_regex': pathRegexes},
      if (settings.useAntigravityFallback)
        {
          'type': 'logical',
          'mode': 'and',
          'rules': [
            {
              'process_path_regex': ['.+'],
              'invert': true,
            },
            {
              'network': 'tcp',
              'port': [443],
              'domain': [
                'daily-cloudcode-pa.googleapis.com',
                'aicode.googleapis.com',
                'jetski-webchannel.googleapis.com',
              ],
            },
          ],
        },
    ];
    return {
      if (selected.length == 1)
        ...selected.single
      else ...{
        'type': 'logical',
        'mode': 'or',
        'rules': selected,
      },
      if (invert) 'invert': true,
      ...sink,
    };
  }

  /// Local rule-set entry for a `geosite-*` / `geoip-*` tag. The files are
  /// downloaded and refreshed by RuleSetManager on the Dart side — a remote
  /// rule-set the core can't fetch at startup is fatal, so the core itself
  /// never downloads anything.
  Map<String, dynamic> _ruleSet(String tag, String cacheDir) => {
        'type': 'local',
        'tag': tag,
        'format': 'binary',
        'path': '$cacheDir/rulesets/$tag.srs',
      };

  /// Translates one v2ray-vocabulary [RoutingRule] into sing-box route rules.
  ///
  /// Conditions of different kinds are AND-ed inside a sing-box rule, while a
  /// v2ray rule's `domain` and `ip` lists each match independently — so every
  /// matcher group (rule-sets, inline domains, ip CIDRs, private IPs) becomes
  /// its own rule sharing the network/port/protocol conditions.
  List<Map<String, dynamic>> _customRule(RoutingRule rule, Set<String> ruleSets) {
    final base = <String, dynamic>{};
    if (rule.protocol.isNotEmpty) base['protocol'] = rule.protocol;
    if (rule.network == 'tcp' || rule.network == 'udp') {
      base['network'] = rule.network;
    }
    if (rule.processName.isNotEmpty) base['process_name'] = rule.processName;
    _addPorts(rule.port, base);

    final sink = rule.outboundTag == AppConstants.blockTag
        ? const {'action': 'reject'}
        : {
            'outbound': rule.outboundTag == AppConstants.directTag
                ? AppConstants.directTag
                : AppConstants.proxyTag,
          };

    // Domain matchers.
    final domainSets = <String>[];
    final domain = <String>[];
    final suffix = <String>[];
    final keyword = <String>[];
    final regex = <String>[];
    for (final raw in rule.domain) {
      final e = raw.trim();
      if (e.isEmpty) continue;
      if (e.startsWith('geosite:')) {
        domainSets.add('geosite-${e.substring(8).toLowerCase()}');
      } else if (e.startsWith('domain:')) {
        suffix.add(e.substring(7));
      } else if (e.startsWith('full:')) {
        domain.add(e.substring(5));
      } else if (e.startsWith('regexp:')) {
        regex.add(e.substring(7));
      } else if (e.startsWith('keyword:')) {
        keyword.add(e.substring(8));
      } else {
        // v2ray semantics: a bare string is a substring match.
        keyword.add(e);
      }
    }

    // IP matchers.
    final ipSets = <String>[];
    final cidrs = <String>[];
    var privateIp = false;
    for (final raw in rule.ip) {
      final e = raw.trim();
      if (e.isEmpty) continue;
      if (e == 'geoip:private') {
        privateIp = true;
      } else if (e.startsWith('geoip:')) {
        ipSets.add('geoip-${e.substring(6).toLowerCase()}');
      } else if (e.contains('/')) {
        cidrs.add(e);
      } else {
        cidrs.add(e.contains(':') ? '$e/128' : '$e/32');
      }
    }

    ruleSets.addAll(domainSets);
    ruleSets.addAll(ipSets);

    final result = <Map<String, dynamic>>[
      if (domainSets.isNotEmpty) {'rule_set': domainSets},
      if (domain.isNotEmpty ||
          suffix.isNotEmpty ||
          keyword.isNotEmpty ||
          regex.isNotEmpty)
        {
          if (domain.isNotEmpty) 'domain': domain,
          if (suffix.isNotEmpty) 'domain_suffix': suffix,
          if (keyword.isNotEmpty) 'domain_keyword': keyword,
          if (regex.isNotEmpty) 'domain_regex': regex,
        },
      if (ipSets.isNotEmpty) {'rule_set': ipSets},
      if (cidrs.isNotEmpty) {'ip_cidr': cidrs},
      if (privateIp) {'ip_is_private': true},
    ];
    // Rule with only network/port/protocol/process conditions.
    if (result.isEmpty) result.add({});

    return [
      for (final extra in result) {...base, ...extra, ...sink},
    ];
  }

  /// v2ray port syntax → sing-box `port` / `port_range`:
  /// "443", "80,443", "1000-2000" (ranges become "1000:2000").
  void _addPorts(String spec, Map<String, dynamic> base) {
    final ports = <int>[];
    final ranges = <String>[];
    for (final token in spec.split(',')) {
      final t = token.trim().replaceAll(':', '-');
      if (t.isEmpty) continue;
      if (t.contains('-')) {
        final parts = t.split('-');
        final lo = int.tryParse(parts.first.trim());
        final hi = int.tryParse(parts.last.trim());
        if (lo != null && hi != null) ranges.add('$lo:$hi');
      } else {
        final p = int.tryParse(t);
        if (p != null) ports.add(p);
      }
    }
    if (ports.isNotEmpty) base['port'] = ports;
    if (ranges.isNotEmpty) base['port_range'] = ranges;
  }

  List<Map<String, dynamic>> _lanRules() => [
        {'ip_is_private': true, 'outbound': AppConstants.directTag},
        {
          'domain_suffix': ['.local', '.lan'],
          'outbound': AppConstants.directTag,
        },
      ];
}
