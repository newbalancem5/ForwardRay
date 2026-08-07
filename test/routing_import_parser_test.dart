import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/features/settings/data/datasources/routing_import_parser.dart';

void main() {
  const parser = RoutingImportParser();

  test('parses a v2rayNG rules array', () {
    const json = '''
[{"enabled":true,"locked":false,"outboundTag":"direct","protocol":["bittorrent"],"remarks":"Bypass bittorrent"},
 {"enabled":true,"locked":false,"network":"udp","outboundTag":"block","port":"443","remarks":"Block udp443"},
 {"enabled":true,"ip":["geoip:private"],"locked":false,"outboundTag":"direct","remarks":"Direct LAN IP"},
 {"domain":["geosite:private"],"enabled":true,"locked":false,"outboundTag":"direct","remarks":"Direct LAN domains"},
 {"domain":["geosite:category-ru"],"enabled":true,"locked":false,"outboundTag":"direct","remarks":"Bypass Russia domains"},
 {"enabled":true,"ip":["geoip:ru"],"locked":false,"outboundTag":"direct","remarks":"Bypass Russia IP"}]
''';
    final rules = parser.parse(json);
    expect(rules, hasLength(6));

    expect(rules[0].outboundTag, 'direct');
    expect(rules[0].protocol, ['bittorrent']);
    expect(rules[0].remarks, 'Bypass bittorrent');

    expect(rules[1].outboundTag, 'block');
    expect(rules[1].network, 'udp');
    expect(rules[1].port, '443');

    expect(rules[2].ip, ['geoip:private']);
    expect(rules[4].domain, ['geosite:category-ru']);
    expect(rules[5].ip, ['geoip:ru']);
  });

  test('parses a happ://routing/onadd link', () {
    // {"Name":"RU Direct","GlobalProxy":true,
    //  "DirectSites":["geosite:category-ru","geosite:private"],
    //  "DirectIp":["geoip:ru","geoip:private"],"ProxySites":[],"ProxyIp":[],
    //  "BlockSites":[],"BlockIp":[],"DomainStrategy":"AsIs"}
    const link = 'happ://routing/onadd/'
        'eyJOYW1lIjoiUlUgRGlyZWN0IiwiR2xvYmFsUHJveHkiOnRydWUsIkRpcmVjdFNpdGVz'
        'IjpbImdlb3NpdGU6Y2F0ZWdvcnktcnUiLCJnZW9zaXRlOnByaXZhdGUiXSwiRGlyZWN0'
        'SXAiOlsiZ2VvaXA6cnUiLCJnZW9pcDpwcml2YXRlIl0sIlByb3h5U2l0ZXMiOltdLCJQ'
        'cm94eUlwIjpbXSwiQmxvY2tTaXRlcyI6W10sIkJsb2NrSXAiOltdLCJEb21haW5TdHJh'
        'dGVneSI6IkFzSXMifQ==';
    final rules = parser.parse(link);
    expect(rules, hasLength(2));

    expect(rules[0].outboundTag, 'direct');
    expect(rules[0].domain, ['geosite:category-ru', 'geosite:private']);
    expect(rules[0].remarks, 'RU Direct · direct');

    expect(rules[1].outboundTag, 'direct');
    expect(rules[1].ip, ['geoip:ru', 'geoip:private']);
  });

  test('accepts comma-separated domain strings and odd outbound tags', () {
    final rules = parser.parse(
      '[{"outboundTag":"REJECT","domain":"ads.example.com, track.example.com"}]',
    );
    expect(rules, hasLength(1));
    expect(rules[0].outboundTag, 'block');
    expect(rules[0].domain, ['ads.example.com', 'track.example.com']);
  });

  test('drops rules without matchers and survives garbage', () {
    expect(parser.parse('[{"outboundTag":"direct"}]'), isEmpty);
    expect(parser.parse('not json at all'), isEmpty);
    expect(parser.parse('happ://routing/onadd/%%%broken'), isEmpty);
    expect(parser.parse(''), isEmpty);
  });

  test('round-trips through encode', () {
    final rules = parser.parse(
      '[{"outboundTag":"direct","domain":["geosite:cn"],"remarks":"CN"}]',
    );
    final reparsed = parser.parse(parser.encode(rules));
    expect(reparsed, rules);
  });
}
