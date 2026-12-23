import '../../domain/entities/app_settings.dart';
import 'routing_profile_model.dart';
import 'routing_rule_model.dart';

extension AppSettingsMapper on AppSettings {
  Map<String, dynamic> toJson() => {
        'localPort': localPort,
        'clashApiPort': clashApiPort,
        'clashApiSecret': clashApiSecret,
        'themeModeName': themeModeName,
        'languageCode': languageCode,
        'minimizeToTray': minimizeToTray,
        'launchAtStartup': launchAtStartup,
        'autoConnectOnStart': autoConnectOnStart,
        'autoReconnect': autoReconnect,
        'autoFailover': autoFailover,
        'notifyOnDisconnect': notifyOnDisconnect,
        'globalHotkeyEnabled': globalHotkeyEnabled,
        'subscriptionAutoUpdateHours': subscriptionAutoUpdateHours,
        'connectionMode': connectionMode.name,
        'killSwitch': killSwitch,
        'routingMode': routingMode.name,
        'bypassLan': bypassLan,
        'blockAds': blockAds,
        'customRules': customRules.map((r) => r.toJson()).toList(),
        'perAppMode': perAppMode.name,
        'perAppApps': perAppApps,
        'activeRoutingProfileId': activeRoutingProfileId,
        'customProfiles': customProfiles.map((p) => p.toJson()).toList(),
        'logLevel': logLevel,
        'selectedNodeId': selectedNodeId,
        'fallbackNodeId': fallbackNodeId,
      };
}

AppSettings appSettingsFromJson(Map<String, dynamic> j) => AppSettings(
      localPort: (j['localPort'] as num?)?.toInt() ?? 2080,
      clashApiPort: (j['clashApiPort'] as num?)?.toInt() ?? 9090,
      clashApiSecret: j['clashApiSecret'] as String? ?? 'forwardray',
      themeModeName: j['themeModeName'] as String? ?? 'system',
      languageCode: j['languageCode'] as String?,
      minimizeToTray: j['minimizeToTray'] as bool? ?? true,
      launchAtStartup: j['launchAtStartup'] as bool? ?? false,
      autoConnectOnStart: j['autoConnectOnStart'] as bool? ?? false,
      autoReconnect: j['autoReconnect'] as bool? ?? true,
      autoFailover: j['autoFailover'] as bool? ?? true,
      notifyOnDisconnect: j['notifyOnDisconnect'] as bool? ?? true,
      globalHotkeyEnabled: j['globalHotkeyEnabled'] as bool? ?? true,
      subscriptionAutoUpdateHours:
          (j['subscriptionAutoUpdateHours'] as num?)?.toInt() ?? 24,
      connectionMode: ConnectionMode.values.firstWhere(
        (m) => m.name == j['connectionMode'],
        orElse: () => ConnectionMode.systemProxy,
      ),
      killSwitch: j['killSwitch'] as bool? ?? false,
      routingMode: RoutingMode.values.firstWhere(
        (m) => m.name == j['routingMode'],
        orElse: () => RoutingMode.rule,
      ),
      bypassLan: j['bypassLan'] as bool? ?? true,
      blockAds: j['blockAds'] as bool? ?? false,
      customRules: (j['customRules'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .map(routingRuleFromJson)
              .toList() ??
          const [],
      perAppMode: PerAppMode.values.firstWhere(
        (m) => m.name == j['perAppMode'],
        orElse: () => PerAppMode.off,
      ),
      perAppApps: stringList(j['perAppApps']),
      activeRoutingProfileId: j['activeRoutingProfileId'] as String?,
      customProfiles: (j['customProfiles'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .map(routingProfileFromJson)
              .toList() ??
          const [],
      logLevel: j['logLevel'] as String? ?? 'info',
      selectedNodeId: j['selectedNodeId'] as String?,
      fallbackNodeId: j['fallbackNodeId'] as String?,
    );
