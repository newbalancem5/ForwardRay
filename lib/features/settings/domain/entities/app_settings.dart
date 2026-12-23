import 'package:equatable/equatable.dart';

import 'routing_profile.dart';
import 'routing_rule.dart';

/// How traffic is intercepted by ForwardRay.
enum ConnectionMode {
  /// Configures the OS HTTP/HTTPS/SOCKS system proxy (no elevation required).
  systemProxy,

  /// Creates a virtual TUN network interface via sing-box (captures all apps,
  /// including helpers and CLI tools that ignore OS proxy settings).
  tun,
}

/// How traffic is routed by the core.
enum RoutingMode { global, rule, direct }

/// Per-app filtering: which applications' traffic goes through the proxy.
enum PerAppMode {
  /// All apps (no per-app filtering).
  off,

  /// Only the listed apps use the proxy; everything else goes direct.
  include,

  /// The listed apps go direct; everything else uses the proxy.
  exclude,
}

/// User-tunable application settings.
class AppSettings extends Equatable {
  const AppSettings({
    this.localPort = 2080,
    this.clashApiPort = 9090,
    this.clashApiSecret = 'forwardray',
    this.themeModeName = 'system', // system | light | dark
    this.languageCode, // null = system
    this.minimizeToTray = true,
    this.launchAtStartup = false,
    this.autoConnectOnStart = false,
    this.autoReconnect = true,
    this.autoFailover = true,
    this.notifyOnDisconnect = true,
    this.globalHotkeyEnabled = true,
    this.subscriptionAutoUpdateHours = 24,
    this.connectionMode = ConnectionMode.systemProxy,
    this.killSwitch = false,
    this.routingMode = RoutingMode.rule,
    this.bypassLan = true,
    this.blockAds = false,
    this.customRules = const [],
    this.perAppMode = PerAppMode.off,
    this.perAppApps = const [],
    this.activeRoutingProfileId,
    this.customProfiles = const [],
    this.logLevel = 'info',
    this.selectedNodeId,
    this.fallbackNodeId,
  });

  final int localPort;
  final int clashApiPort;
  final String clashApiSecret;
  final String themeModeName;
  final String? languageCode;
  final bool minimizeToTray;
  final bool launchAtStartup;
  final bool autoConnectOnStart;
  final bool autoReconnect;
  final bool autoFailover;
  final bool notifyOnDisconnect;
  final bool globalHotkeyEnabled;
  final int subscriptionAutoUpdateHours;
  final ConnectionMode connectionMode;
  final bool killSwitch;
  final RoutingMode routingMode;
  final bool bypassLan;
  final bool blockAds;

  /// User-defined routing rules, applied in order in [RoutingMode.rule].
  final List<RoutingRule> customRules;

  final PerAppMode perAppMode;

  /// macOS bundle paths (including helper processes) or executable names
  /// for [perAppMode], e.g. `chrome.exe` on Windows.
  final List<String> perAppApps;

  /// System proxy requests can arrive without process metadata on macOS.
  bool get useAntigravityFallback =>
      connectionMode == ConnectionMode.systemProxy &&
      routingMode != RoutingMode.direct &&
      perAppMode == PerAppMode.include &&
      perAppApps.any((entry) =>
          entry.trim().toLowerCase().endsWith('/antigravity.app'));

  /// Active routing profile ID (built-in or user-saved), or null if custom.
  final String? activeRoutingProfileId;

  /// User-saved custom routing profiles.
  final List<RoutingProfile> customProfiles;

  final String logLevel;
  final String? selectedNodeId;
  final String? fallbackNodeId;

  AppSettings copyWith({
    int? localPort,
    int? clashApiPort,
    String? clashApiSecret,
    String? themeModeName,
    String? languageCode,
    bool clearLanguage = false,
    bool? minimizeToTray,
    bool? launchAtStartup,
    bool? autoConnectOnStart,
    bool? autoReconnect,
    bool? autoFailover,
    bool? notifyOnDisconnect,
    bool? globalHotkeyEnabled,
    int? subscriptionAutoUpdateHours,
    ConnectionMode? connectionMode,
    bool? killSwitch,
    RoutingMode? routingMode,
    bool? bypassLan,
    bool? blockAds,
    List<RoutingRule>? customRules,
    PerAppMode? perAppMode,
    List<String>? perAppApps,
    String? activeRoutingProfileId,
    bool clearActiveRoutingProfile = false,
    List<RoutingProfile>? customProfiles,
    String? logLevel,
    String? selectedNodeId,
    bool clearSelectedNode = false,
    String? fallbackNodeId,
    bool clearFallbackNode = false,
  }) {
    return AppSettings(
      localPort: localPort ?? this.localPort,
      clashApiPort: clashApiPort ?? this.clashApiPort,
      clashApiSecret: clashApiSecret ?? this.clashApiSecret,
      themeModeName: themeModeName ?? this.themeModeName,
      languageCode: clearLanguage ? null : (languageCode ?? this.languageCode),
      minimizeToTray: minimizeToTray ?? this.minimizeToTray,
      launchAtStartup: launchAtStartup ?? this.launchAtStartup,
      autoConnectOnStart: autoConnectOnStart ?? this.autoConnectOnStart,
      autoReconnect: autoReconnect ?? this.autoReconnect,
      autoFailover: autoFailover ?? this.autoFailover,
      notifyOnDisconnect: notifyOnDisconnect ?? this.notifyOnDisconnect,
      globalHotkeyEnabled: globalHotkeyEnabled ?? this.globalHotkeyEnabled,
      subscriptionAutoUpdateHours:
          subscriptionAutoUpdateHours ?? this.subscriptionAutoUpdateHours,
      connectionMode: connectionMode ?? this.connectionMode,
      killSwitch: killSwitch ?? this.killSwitch,
      routingMode: routingMode ?? this.routingMode,
      bypassLan: bypassLan ?? this.bypassLan,
      blockAds: blockAds ?? this.blockAds,
      customRules: customRules ?? this.customRules,
      perAppMode: perAppMode ?? this.perAppMode,
      perAppApps: perAppApps ?? this.perAppApps,
      activeRoutingProfileId: clearActiveRoutingProfile
          ? null
          : (activeRoutingProfileId ?? this.activeRoutingProfileId),
      customProfiles: customProfiles ?? this.customProfiles,
      logLevel: logLevel ?? this.logLevel,
      selectedNodeId:
          clearSelectedNode ? null : (selectedNodeId ?? this.selectedNodeId),
      fallbackNodeId:
          clearFallbackNode ? null : (fallbackNodeId ?? this.fallbackNodeId),
    );
  }

  @override
  List<Object?> get props => [
        localPort,
        clashApiPort,
        clashApiSecret,
        themeModeName,
        languageCode,
        minimizeToTray,
        launchAtStartup,
        autoConnectOnStart,
        autoReconnect,
        autoFailover,
        notifyOnDisconnect,
        globalHotkeyEnabled,
        subscriptionAutoUpdateHours,
        connectionMode,
        killSwitch,
        routingMode,
        bypassLan,
        blockAds,
        customRules,
        perAppMode,
        perAppApps,
        activeRoutingProfileId,
        customProfiles,
        logLevel,
        selectedNodeId,
        fallbackNodeId,
      ];
}
