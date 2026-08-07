import 'routing_rule.dart';

/// Curated rule sets the user can apply in one click. Every geosite/geoip
/// reference here resolves to an existing .srs file in the SagerNet
/// sing-geosite / sing-geoip rule-set branches.
class RoutingPresets {
  const RoutingPresets._();

  /// Russia: keep local and Russian destinations off the proxy, drop QUIC
  /// (udp/443) so blocked-by-DPI QUIC falls back to TCP, torrent goes direct.
  static const russia = <RoutingRule>[
    RoutingRule(
      outboundTag: 'direct',
      protocol: ['bittorrent'],
      remarks: 'Bypass bittorrent',
    ),
    RoutingRule(
      outboundTag: 'block',
      network: 'udp',
      port: '443',
      remarks: 'Block QUIC (udp/443)',
    ),
    RoutingRule(
      outboundTag: 'direct',
      ip: ['geoip:private'],
      remarks: 'Direct LAN IP',
    ),
    RoutingRule(
      outboundTag: 'direct',
      domain: ['geosite:private'],
      remarks: 'Direct LAN domains',
    ),
    RoutingRule(
      outboundTag: 'direct',
      domain: ['geosite:category-ru'],
      remarks: 'Bypass Russia domains',
    ),
    RoutingRule(
      outboundTag: 'direct',
      ip: ['geoip:ru'],
      remarks: 'Bypass Russia IP',
    ),
  ];

  /// China: same shape as [russia] with the CN lists.
  static const china = <RoutingRule>[
    RoutingRule(
      outboundTag: 'direct',
      protocol: ['bittorrent'],
      remarks: 'Bypass bittorrent',
    ),
    RoutingRule(
      outboundTag: 'block',
      network: 'udp',
      port: '443',
      remarks: 'Block QUIC (udp/443)',
    ),
    RoutingRule(
      outboundTag: 'direct',
      ip: ['geoip:private'],
      remarks: 'Direct LAN IP',
    ),
    RoutingRule(
      outboundTag: 'direct',
      domain: ['geosite:private'],
      remarks: 'Direct LAN domains',
    ),
    RoutingRule(
      outboundTag: 'direct',
      domain: ['geosite:cn'],
      remarks: 'Bypass China domains',
    ),
    RoutingRule(
      outboundTag: 'direct',
      ip: ['geoip:cn'],
      remarks: 'Bypass China IP',
    ),
  ];
}
