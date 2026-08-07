import 'dart:convert';

import '../../domain/entities/routing_rule.dart';
import '../models/routing_rule_model.dart';

/// Parses routing rules from the two common share formats:
///
///  * a v2rayNG-style JSON array of rule objects
///    (`[{"outboundTag":"direct","protocol":["bittorrent"],...}]`),
///  * a Happ routing profile — either a `happ://routing/onadd/<base64>` link
///    or its decoded JSON object (`{"Name":...,"DirectSites":[...],...}`).
///
/// Returns an empty list when nothing could be understood.
class RoutingImportParser {
  const RoutingImportParser();

  List<RoutingRule> parse(String input) {
    final text = input.trim();
    if (text.isEmpty) return const [];
    if (text.toLowerCase().startsWith('happ://')) return _parseHappLink(text);

    try {
      final decoded = jsonDecode(text);
      if (decoded is List) return _rulesFromList(decoded);
      if (decoded is Map<String, dynamic>) {
        if (decoded['rules'] is List) {
          return _rulesFromList(decoded['rules'] as List);
        }
        return _rulesFromHappProfile(decoded);
      }
    } catch (_) {
      // fall through — not JSON
    }
    return const [];
  }

  /// Serializes [rules] back to the v2rayNG JSON array format.
  String encode(List<RoutingRule> rules) =>
      const JsonEncoder.withIndent('  ')
          .convert(rules.map((r) => r.toJson()).toList());

  List<RoutingRule> _rulesFromList(List raw) => raw
      .whereType<Map<String, dynamic>>()
      .map(routingRuleFromJson)
      .where((r) => r.hasMatchers)
      .toList();

  List<RoutingRule> _parseHappLink(String link) {
    // happ://routing/onadd/<base64 of a routing profile JSON>
    // The payload itself may contain '/' (standard base64), so cut after the
    // last known path marker instead of splitting on slashes.
    const markers = ['/onadd/', '/add/', 'routing/'];
    var raw = link.substring('happ://'.length);
    for (final m in markers) {
      final i = link.toLowerCase().indexOf(m);
      if (i >= 0) {
        raw = link.substring(i + m.length);
        break;
      }
    }
    try {
      final payload = Uri.decodeComponent(raw).trim();
      final decoded = utf8.decode(
        base64Decode(base64.normalize(payload.replaceAll('\n', ''))),
      );
      final json = jsonDecode(decoded);
      if (json is Map<String, dynamic>) return _rulesFromHappProfile(json);
    } catch (_) {
      // malformed base64 / JSON
    }
    return const [];
  }

  List<RoutingRule> _rulesFromHappProfile(Map<String, dynamic> j) {
    final name = (j['Name'] ?? '').toString();
    String label(String kind) => name.isEmpty ? kind : '$name · $kind';

    // First match wins, so: block lists first, then direct exceptions,
    // then explicit proxy lists; the mode's final outbound covers the rest.
    final entries = <(String tag, String kind, List<String> sites, bool isIp)>[
      ('block', 'block', stringList(j['BlockSites']), false),
      ('block', 'block IP', stringList(j['BlockIp']), true),
      ('direct', 'direct', stringList(j['DirectSites']), false),
      ('direct', 'direct IP', stringList(j['DirectIp']), true),
      ('proxy', 'proxy', stringList(j['ProxySites']), false),
      ('proxy', 'proxy IP', stringList(j['ProxyIp']), true),
    ];

    return [
      for (final (tag, kind, values, isIp) in entries)
        if (values.isNotEmpty)
          RoutingRule(
            outboundTag: tag,
            remarks: label(kind),
            domain: isIp ? const [] : values,
            ip: isIp ? values : const [],
          ),
    ];
  }
}
