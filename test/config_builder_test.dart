import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/features/connection/data/datasources/config_builder.dart';
import 'package:forwardray/features/proxy/domain/entities/proxy_node.dart';
import 'package:forwardray/features/settings/domain/entities/app_settings.dart';
import 'package:forwardray/features/settings/domain/entities/routing_presets.dart';
import 'package:forwardray/features/settings/domain/entities/routing_rule.dart';

void main() {
  const builder = ConfigBuilder();
  const node = ProxyNode(
    id: 'n1',
    name: 'test',
    protocol: ProxyProtocol.vless,
    server: 'example.com',
    port: 443,
    uuid: '11111111-2222-3333-4444-555555555555',
  );

  Map<String, dynamic> route(AppSettings settings) => builder.build(
        node: node,
        settings: settings,
        cacheDir: '/tmp/cache',
      )['route'] as Map<String, dynamic>;

  test('block ads uses rule_set instead of the removed geosite/geoip DBs', () {
    final r = route(const AppSettings(blockAds: true));

    expect(r.containsKey('geosite'), isFalse);
    expect(r.containsKey('geoip'), isFalse);

    final rules = (r['rules'] as List).cast<Map<String, dynamic>>();
    expect(
      rules,
      contains(equals({
        'rule_set': ['geosite-category-ads-all'],
        'action': 'reject',
      })),
    );

    final sets = (r['rule_set'] as List).cast<Map<String, dynamic>>();
    expect(sets, hasLength(1));
    expect(sets.first, {
      'type': 'local',
      'tag': 'geosite-category-ads-all',
      'format': 'binary',
      'path': '/tmp/cache/rulesets/geosite-category-ads-all.srs',
    });
  });

  test('translates the Russia preset', () {
    final r = route(AppSettings(
      bypassLan: false,
      customRules: RoutingPresets.russia,
    ));
    final rules = (r['rules'] as List).cast<Map<String, dynamic>>();

    expect(
      rules,
      containsAll(<Map<String, dynamic>>[
        {
          'protocol': ['bittorrent'],
          'outbound': 'direct',
        },
        {
          'network': 'udp',
          'port': [443],
          'action': 'reject',
        },
        {'ip_is_private': true, 'outbound': 'direct'},
        {
          'rule_set': ['geosite-private'],
          'outbound': 'direct',
        },
        {
          'rule_set': ['geosite-category-ru'],
          'outbound': 'direct',
        },
        {
          'rule_set': ['geoip-ru'],
          'outbound': 'direct',
        },
      ]),
    );

    final tags =
        (r['rule_set'] as List).map((s) => (s as Map)['tag']).toList();
    expect(tags, ['geoip-ru', 'geosite-category-ru', 'geosite-private']);
    final geoip = (r['rule_set'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((s) => s['tag'] == 'geoip-ru');
    expect(geoip['type'], 'local');
    expect(geoip['path'], '/tmp/cache/rulesets/geoip-ru.srs');
  });

  test('per-app include mode sends everything except chosen apps direct', () {
    final r = route(const AppSettings(
      bypassLan: false,
      perAppMode: PerAppMode.include,
      perAppApps: ['Telegram', 'firefox.exe'],
    ));
    expect(
      (r['rules'] as List),
      contains(equals({
        'process_name': ['Telegram', 'firefox.exe'],
        'invert': true,
        'outbound': 'direct',
      })),
    );
  });

  test('per-app macOS bundle paths match by escaped path prefix', () {
    final r = route(const AppSettings(
      bypassLan: false,
      perAppMode: PerAppMode.include,
      perAppApps: ['/Applications/Arc.app'],
    ));
    expect(
      (r['rules'] as List),
      contains(equals({
        'process_path_regex': [r'^/Applications/Arc\.app/'],
        'invert': true,
        'outbound': 'direct',
      })),
    );
  });

  test('Antigravity fallback only includes unknown HTTPS processes on exact hosts', () {
    const settings = AppSettings(
      perAppMode: PerAppMode.include,
      perAppApps: ['/Applications/Antigravity.app', '/Applications/Herdr.app'],
    );
    final filter = (route(settings)['rules'] as List)[1] as Map;
    expect(filter['outbound'], 'direct');
    expect(filter['mode'], 'or');
    expect(filter['invert'], isTrue);
    final choices = filter['rules'] as List;
    expect(choices.first['process_path_regex'], hasLength(2));
    expect(choices.last['mode'], 'and');
    final conditions = choices.last['rules'] as List;
    expect(conditions.first, {'process_path_regex': ['.+'], 'invert': true});
    expect(conditions.last, {
      'network': 'tcp',
      'port': [443],
      'domain': [
        'daily-cloudcode-pa.googleapis.com',
        'aicode.googleapis.com',
        'jetski-webchannel.googleapis.com',
      ],
    });
    for (final other in [
      settings.copyWith(perAppMode: PerAppMode.exclude),
      settings.copyWith(perAppMode: PerAppMode.off),
      settings.copyWith(routingMode: RoutingMode.direct),
      settings.copyWith(connectionMode: ConnectionMode.tun),
      settings.copyWith(perAppApps: ['/Applications/OtherAntigravity.app']),
    ]) {
      expect(route(other).toString(), isNot(contains('aicode.googleapis.com')));
    }
  });

  test('per-app mixed names and paths OR-ed in one logical rule', () {
    final r = route(const AppSettings(
      bypassLan: false,
      perAppMode: PerAppMode.include,
      perAppApps: ['/Applications/Arc.app', 'chrome.exe'],
    ));
    expect(
      (r['rules'] as List),
      contains(equals({
        'type': 'logical',
        'mode': 'or',
        'rules': [
          {
            'process_name': ['chrome.exe'],
          },
          {
            'process_path_regex': [r'^/Applications/Arc\.app/'],
          },
        ],
        'invert': true,
        'outbound': 'direct',
      })),
    );
  });

  test('both outbounds dial IPv4-first', () {
    final config = builder.build(
      node: node,
      settings: const AppSettings(),
      cacheDir: '/tmp/cache',
    );
    for (final o in (config['outbounds'] as List).cast<Map<String, dynamic>>()) {
      expect(o['domain_strategy'], 'prefer_ipv4', reason: 'outbound ${o['tag']}');
    }
  });

  test('direct destinations resolve via the system resolver', () {
    final config = builder.build(
      node: node,
      settings: const AppSettings(),
      cacheDir: '/tmp/cache',
    );
    final servers = ((config['dns'] as Map)['servers'] as List).cast<Map>();
    final local = servers.firstWhere((s) => s['tag'] == 'local');
    expect(local['address'], 'local');
  });

  test('per-app exclude mode sends chosen apps direct', () {
    final r = route(const AppSettings(
      bypassLan: false,
      perAppMode: PerAppMode.exclude,
      perAppApps: ['Steam'],
    ));
    expect(
      (r['rules'] as List),
      contains(equals({
        'process_name': ['Steam'],
        'outbound': 'direct',
      })),
    );
  });

  test('per-app off or empty list adds no process rule', () {
    for (final settings in const [
      AppSettings(bypassLan: false, perAppApps: ['Telegram']),
      AppSettings(bypassLan: false, perAppMode: PerAppMode.include),
    ]) {
      final r = route(settings);
      expect(
        (r['rules'] as List)
            .where((rule) => (rule as Map).containsKey('process_name')),
        isEmpty,
      );
    }
  });

  test('splits mixed domain/ip rules and maps v2ray domain prefixes', () {
    final r = route(const AppSettings(
      bypassLan: false,
      customRules: [
        RoutingRule(
          outboundTag: 'proxy',
          domain: ['domain:youtube.com', 'full:x.com', 'keyword:google'],
          ip: ['1.2.3.4', '10.0.0.0/8'],
          port: '80,1000-2000',
        ),
      ],
    ));
    final rules = (r['rules'] as List).cast<Map<String, dynamic>>();

    expect(
      rules,
      containsAll(<Map<String, dynamic>>[
        {
          'port': [80],
          'port_range': ['1000:2000'],
          'domain': ['x.com'],
          'domain_suffix': ['youtube.com'],
          'domain_keyword': ['google'],
          'outbound': 'proxy',
        },
        {
          'port': [80],
          'port_range': ['1000:2000'],
          'ip_cidr': ['1.2.3.4/32', '10.0.0.0/8'],
          'outbound': 'proxy',
        },
      ]),
    );
  });

  test('disabled and matcher-less rules are skipped', () {
    final r = route(const AppSettings(
      bypassLan: false,
      customRules: [
        RoutingRule(enabled: false, outboundTag: 'block', port: '443'),
        RoutingRule(outboundTag: 'direct'),
      ],
    ));
    final rules = (r['rules'] as List).cast<Map<String, dynamic>>();
    // Only the always-present dns hijack rule remains.
    expect(rules, hasLength(1));
    expect(r.containsKey('rule_set'), isFalse);
  });

  test('custom rules only apply in rule mode', () {
    final r = route(AppSettings(
      routingMode: RoutingMode.global,
      bypassLan: false,
      customRules: RoutingPresets.russia,
    ));
    expect((r['rules'] as List), hasLength(1));
    expect(r['final'], 'proxy');
  });
}
