import 'package:equatable/equatable.dart';

/// A single user-defined routing rule, kept in the v2ray/v2rayNG vocabulary
/// (geosite:/geoip: references, `domain:`/`full:`/`regexp:` prefixes) so rules
/// can be imported from and exported to the common share formats verbatim.
/// Translation to sing-box route rules happens in the config builder.
class RoutingRule extends Equatable {
  const RoutingRule({
    this.enabled = true,
    this.outboundTag = 'proxy', // proxy | direct | block
    this.remarks = '',
    this.domain = const [],
    this.ip = const [],
    this.port = '', // "443", "80,443", "1000-2000"
    this.network = '', // '' | tcp | udp
    this.protocol = const [], // sniffed: bittorrent, tls, http, quic, dns
    this.processName = const [],
  });

  final bool enabled;
  final String outboundTag;
  final String remarks;
  final List<String> domain;
  final List<String> ip;
  final String port;
  final String network;
  final List<String> protocol;
  final List<String> processName;

  /// A rule with no match conditions would match everything — never emit it.
  bool get hasMatchers =>
      domain.isNotEmpty ||
      ip.isNotEmpty ||
      port.isNotEmpty ||
      network.isNotEmpty ||
      protocol.isNotEmpty ||
      processName.isNotEmpty;

  /// True when both rules match the same traffic to the same outbound
  /// (remarks and enabled flag ignored) — used to dedupe on import.
  bool matchesSameTraffic(RoutingRule other) =>
      _signature == other._signature;

  String get _signature => [
        outboundTag,
        domain.join(','),
        ip.join(','),
        port,
        network,
        protocol.join(','),
        processName.join(','),
      ].join('|');

  RoutingRule copyWith({
    bool? enabled,
    String? outboundTag,
    String? remarks,
    List<String>? domain,
    List<String>? ip,
    String? port,
    String? network,
    List<String>? protocol,
    List<String>? processName,
  }) {
    return RoutingRule(
      enabled: enabled ?? this.enabled,
      outboundTag: outboundTag ?? this.outboundTag,
      remarks: remarks ?? this.remarks,
      domain: domain ?? this.domain,
      ip: ip ?? this.ip,
      port: port ?? this.port,
      network: network ?? this.network,
      protocol: protocol ?? this.protocol,
      processName: processName ?? this.processName,
    );
  }

  @override
  List<Object?> get props => [
        enabled,
        outboundTag,
        remarks,
        domain,
        ip,
        port,
        network,
        protocol,
        processName,
      ];
}
