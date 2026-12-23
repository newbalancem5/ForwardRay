import '../../domain/entities/app_settings.dart';
import '../../domain/entities/routing_profile.dart';
import 'routing_rule_model.dart';

extension RoutingProfileMapper on RoutingProfile {
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'isBuiltIn': isBuiltIn,
        'routingMode': routingMode.name,
        'perAppMode': perAppMode.name,
        'perAppApps': perAppApps,
        'bypassLan': bypassLan,
        'blockAds': blockAds,
        'customRules': customRules.map((r) => r.toJson()).toList(),
      };
}

RoutingProfile routingProfileFromJson(Map<String, dynamic> j) => RoutingProfile(
      id: j['id'] as String? ?? '',
      name: j['name'] as String? ?? '',
      isBuiltIn: j['isBuiltIn'] as bool? ?? false,
      routingMode: RoutingMode.values.firstWhere(
        (m) => m.name == j['routingMode'],
        orElse: () => RoutingMode.rule,
      ),
      perAppMode: PerAppMode.values.firstWhere(
        (m) => m.name == j['perAppMode'],
        orElse: () => PerAppMode.off,
      ),
      perAppApps: stringList(j['perAppApps']),
      bypassLan: j['bypassLan'] as bool? ?? true,
      blockAds: j['blockAds'] as bool? ?? false,
      customRules: (j['customRules'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .map(routingRuleFromJson)
              .toList() ??
          const [],
    );
