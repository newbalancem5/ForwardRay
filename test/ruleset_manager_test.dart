import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/features/connection/data/datasources/ruleset_manager.dart';

Map<String, dynamic> _config() => {
      'dns': {
        'rules': [
          {'outbound': 'any', 'server': 'local'},
          {
            'rule_set': ['geosite-category-ads-all'],
            'server': 'block-dns',
          },
        ],
      },
      'route': {
        'rules': [
          {'protocol': 'dns', 'action': 'hijack-dns'},
          {
            'rule_set': ['geosite-category-ads-all'],
            'action': 'reject',
          },
          {
            'rule_set': ['geosite-category-ru'],
            'outbound': 'direct',
          },
          {'ip_is_private': true, 'outbound': 'direct'},
        ],
        'rule_set': [
          {'type': 'local', 'tag': 'geosite-category-ads-all'},
          {'type': 'local', 'tag': 'geosite-category-ru'},
        ],
        'final': 'proxy',
      },
    };

void main() {
  test('pruneMissing drops rules and set entries for unavailable tags', () {
    final config = _config();
    RuleSetManager.pruneMissing(config, {'geosite-category-ads-all'});

    final route = config['route'] as Map<String, dynamic>;
    expect(route['rules'], [
      {'protocol': 'dns', 'action': 'hijack-dns'},
      {
        'rule_set': ['geosite-category-ru'],
        'outbound': 'direct',
      },
      {'ip_is_private': true, 'outbound': 'direct'},
    ]);
    expect(route['rule_set'], [
      {'type': 'local', 'tag': 'geosite-category-ru'},
    ]);
    expect((config['dns'] as Map)['rules'], [
      {'outbound': 'any', 'server': 'local'},
    ]);
  });

  test('pruneMissing removes the rule_set key when nothing is left', () {
    final config = _config();
    RuleSetManager.pruneMissing(
      config,
      {'geosite-category-ads-all', 'geosite-category-ru'},
    );
    final route = config['route'] as Map<String, dynamic>;
    expect(route.containsKey('rule_set'), isFalse);
    expect(route['rules'], [
      {'protocol': 'dns', 'action': 'hijack-dns'},
      {'ip_is_private': true, 'outbound': 'direct'},
    ]);
  });

  test('pruneMissing with nothing missing leaves the config untouched', () {
    final config = _config();
    RuleSetManager.pruneMissing(config, {});
    expect(config, _config());
  });
}
