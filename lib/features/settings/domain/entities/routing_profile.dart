import 'package:equatable/equatable.dart';

import 'app_settings.dart';
import 'routing_rule.dart';

/// Built-in routing profile IDs.
abstract final class BuiltInProfileIds {
  static const all = 'builtin_all';
  static const work = 'builtin_work';
  static const browser = 'builtin_browser';
  static const games = 'builtin_games';
}

/// Named routing configuration preset (mode, per-app selection, LAN/ads,
/// optional custom rules) that users can switch between in one click.
class RoutingProfile extends Equatable {
  const RoutingProfile({
    required this.id,
    required this.name,
    this.isBuiltIn = false,
    this.routingMode = RoutingMode.rule,
    this.perAppMode = PerAppMode.off,
    this.perAppApps = const [],
    this.bypassLan = true,
    this.blockAds = false,
    this.customRules = const [],
  });

  final String id;
  final String name;
  final bool isBuiltIn;
  final RoutingMode routingMode;
  final PerAppMode perAppMode;
  final List<String> perAppApps;
  final bool bypassLan;
  final bool blockAds;
  final List<RoutingRule> customRules;

  /// Candidate app names (matched case-insensitively against installed macOS
  /// bundles or Windows exe names) used to populate built-in profiles.
  static const workAppHints = [
    'Antigravity',
    'Cursor',
    'Visual Studio Code',
    'Code',
    'Slack',
    'Telegram',
    'Discord',
    'Terminal',
    'iTerm',
    'Warp',
    'IntelliJ IDEA',
    'Android Studio',
    'Xcode',
    'Postman',
    'Insomnia',
    'Figma',
    'Notion',
  ];

  static const browserAppHints = [
    'Google Chrome',
    'Arc',
    'Safari',
    'Firefox',
    'Brave Browser',
    'Microsoft Edge',
    'Opera',
    'Vivaldi',
    'Zen',
    'Dia',
    'Comet',
    'chrome.exe',
    'firefox.exe',
    'msedge.exe',
    'brave.exe',
    'opera.exe',
  ];

  static const gamesAppHints = [
    'Steam',
    'Discord',
    'Epic Games Launcher',
    'Battle.net',
    'Riot Client',
    'Heroic',
    'steam.exe',
    'discord.exe',
    'epicgameslauncher.exe',
  ];

  static const builtInProfiles = [
    RoutingProfile(
      id: BuiltInProfileIds.all,
      name: 'All apps',
      isBuiltIn: true,
      routingMode: RoutingMode.rule,
      perAppMode: PerAppMode.off,
      bypassLan: true,
    ),
    RoutingProfile(
      id: BuiltInProfileIds.work,
      name: 'Work',
      isBuiltIn: true,
      routingMode: RoutingMode.rule,
      perAppMode: PerAppMode.include,
      bypassLan: true,
    ),
    RoutingProfile(
      id: BuiltInProfileIds.browser,
      name: 'Browser',
      isBuiltIn: true,
      routingMode: RoutingMode.rule,
      perAppMode: PerAppMode.include,
      bypassLan: true,
    ),
    RoutingProfile(
      id: BuiltInProfileIds.games,
      name: 'Games',
      isBuiltIn: true,
      routingMode: RoutingMode.rule,
      perAppMode: PerAppMode.include,
      bypassLan: true,
    ),
  ];

  /// Picks matching apps from [availableApps] for a built-in profile.
  static List<String> matchAppsForBuiltIn(
    String profileId,
    Iterable<String> availableApps,
  ) {
    final hints = switch (profileId) {
      BuiltInProfileIds.work => workAppHints,
      BuiltInProfileIds.browser => browserAppHints,
      BuiltInProfileIds.games => gamesAppHints,
      _ => const <String>[],
    };
    if (hints.isEmpty) return const [];
    final lowerHints = hints.map((h) => h.toLowerCase()).toSet();
    final matched = <String>[];
    for (final entry in availableApps) {
      final base = entry.contains('/')
          ? entry.substring(entry.lastIndexOf('/') + 1)
          : entry;
      final clean = base.toLowerCase().endsWith('.app')
          ? base.substring(0, base.length - 4).toLowerCase()
          : base.toLowerCase();
      if (lowerHints.contains(clean) ||
          lowerHints.contains(base.toLowerCase())) {
        matched.add(entry);
      }
    }
    return matched;
  }

  RoutingProfile copyWith({
    String? id,
    String? name,
    bool? isBuiltIn,
    RoutingMode? routingMode,
    PerAppMode? perAppMode,
    List<String>? perAppApps,
    bool? bypassLan,
    bool? blockAds,
    List<RoutingRule>? customRules,
  }) =>
      RoutingProfile(
        id: id ?? this.id,
        name: name ?? this.name,
        isBuiltIn: isBuiltIn ?? this.isBuiltIn,
        routingMode: routingMode ?? this.routingMode,
        perAppMode: perAppMode ?? this.perAppMode,
        perAppApps: perAppApps ?? this.perAppApps,
        bypassLan: bypassLan ?? this.bypassLan,
        blockAds: blockAds ?? this.blockAds,
        customRules: customRules ?? this.customRules,
      );

  @override
  List<Object?> get props => [
        id,
        name,
        isBuiltIn,
        routingMode,
        perAppMode,
        perAppApps,
        bypassLan,
        blockAds,
        customRules,
      ];
}
