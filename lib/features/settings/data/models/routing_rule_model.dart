import '../../domain/entities/routing_rule.dart';

/// JSON mapping for [RoutingRule], deliberately kept in the v2rayNG rule
/// vocabulary so persisted rules round-trip to the common share format.
extension RoutingRuleMapper on RoutingRule {
  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'outboundTag': outboundTag,
        if (remarks.isNotEmpty) 'remarks': remarks,
        if (domain.isNotEmpty) 'domain': domain,
        if (ip.isNotEmpty) 'ip': ip,
        if (port.isNotEmpty) 'port': port,
        if (network.isNotEmpty) 'network': network,
        if (protocol.isNotEmpty) 'protocol': protocol,
        if (processName.isNotEmpty) 'processName': processName,
      };
}

RoutingRule routingRuleFromJson(Map<String, dynamic> j) => RoutingRule(
      enabled: j['enabled'] as bool? ?? true,
      outboundTag: normalizeOutboundTag(j['outboundTag']),
      remarks: (j['remarks'] ?? '').toString(),
      domain: stringList(j['domain']),
      ip: stringList(j['ip']),
      port: (j['port'] ?? '').toString(),
      network: (j['network'] ?? '').toString().toLowerCase(),
      protocol: stringList(j['protocol']),
      processName: stringList(j['processName']),
    );

/// Accepts a JSON list or a comma-separated string (both occur in the wild).
List<String> stringList(dynamic v) {
  final Iterable<String> items = switch (v) {
    List list => list.map((e) => e.toString()),
    String s => s.split(','),
    _ => const <String>[],
  };
  return items.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
}

/// Maps arbitrary outbound tags from imported configs onto our three.
String normalizeOutboundTag(dynamic tag) {
  final t = (tag ?? '').toString().toLowerCase();
  if (t.contains('block') || t.contains('reject')) return 'block';
  if (t.contains('direct')) return 'direct';
  return 'proxy';
}
