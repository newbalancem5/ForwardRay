import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:l/l.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/security/secret_storage.dart';
import '../../../connection/data/datasources/system_events_service.dart';
import '../../data/datasources/app_icon_loader.dart';
import '../../data/datasources/routing_import_parser.dart';
import '../../data/datasources/running_apps_lister.dart';
import '../../data/datasources/settings_backup_service.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/routing_profile.dart';
import '../../domain/entities/routing_rule.dart';
import '../../domain/usecases/get_settings.dart';
import '../../domain/usecases/save_settings.dart';

part 'settings_state.dart';

/// Single source of truth for [AppSettings].
class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit({
    required GetSettings getSettings,
    required SaveSettings saveSettings,
    RoutingImportParser rulesParser = const RoutingImportParser(),
    RunningAppsLister appsLister = const RunningAppsLister(),
    AppIconLoader? iconLoader,
    SettingsBackupService backupService = const SettingsBackupService(),
    SystemEventsService? systemEvents,
    bool autoMigrateApiSecret = false,
  })  : _getSettings = getSettings,
        _saveSettings = saveSettings,
        _rulesParser = rulesParser,
        _appsLister = appsLister,
        _iconLoader = iconLoader,
        _backupService = backupService,
        _systemEvents = systemEvents,
        _autoMigrateApiSecret = autoMigrateApiSecret,
        super(const SettingsState(AppSettings()));

  final GetSettings _getSettings;
  final SaveSettings _saveSettings;
  final RoutingImportParser _rulesParser;
  final RunningAppsLister _appsLister;
  final AppIconLoader? _iconLoader;
  final SettingsBackupService _backupService;
  final SystemEventsService? _systemEvents;
  final bool _autoMigrateApiSecret;

  Future<void> load() async {
    var loaded = await _getSettings();
    final entries = await _appsLister.resolveSelections(loaded.perAppApps);
    loaded = loaded.copyWith(perAppApps: entries);

    // 6.2 Replace legacy static Clash API secret with a random per-install secret.
    if (_autoMigrateApiSecret &&
        (loaded.clashApiSecret.isEmpty ||
            loaded.clashApiSecret == AppConstants.defaultClashSecret)) {
      loaded = loaded.copyWith(
        clashApiSecret: SecretGenerator.generateApiSecret(),
      );
      await _saveSettings(loaded);
    }

    emit(SettingsState(loaded));
    await _systemEvents?.setGlobalHotkeyEnabled(loaded.globalHotkeyEnabled);
  }

  /// Persists and emits the new settings.
  Future<void> save(AppSettings next) async {
    final launchChanged = next.launchAtStartup != settings.launchAtStartup;
    final hotkeyChanged =
        next.globalHotkeyEnabled != settings.globalHotkeyEnabled;
    if (next.perAppApps != settings.perAppApps) {
      final entries = await _appsLister.resolveSelections(next.perAppApps);
      next = next.copyWith(perAppApps: entries);
    }
    if (launchChanged) {
      await _applyLaunchAtStartup(next.launchAtStartup);
    }
    if (hotkeyChanged) {
      await _systemEvents?.setGlobalHotkeyEnabled(next.globalHotkeyEnabled);
    }
    await _saveSettings(next);
    emit(SettingsState(next));
  }

  /// Exports settings JSON without secrets (6.10).
  String exportBackupWithoutSecrets() =>
      _backupService.exportWithoutSecrets(settings);

  /// Imports a secret-free settings backup JSON while preserving local secrets
  /// and server selections (6.10).
  Future<void> importBackupWithoutSecrets(String rawJson) async {
    final merged = _backupService.importInto(rawJson, settings);
    await save(merged);
  }

  Future<void> _applyLaunchAtStartup(bool enabled) async {
    try {
      if (enabled) {
        await launchAtStartup.enable();
      } else {
        await launchAtStartup.disable();
      }
    } catch (e) {
      l.w('settings: launchAtStartup($enabled) failed: $e');
    }
  }

  AppSettings get settings => state.settings;

  Future<void> selectNode(String? id) =>
      save(settings.copyWith(selectedNodeId: id, clearSelectedNode: id == null));

  Future<void> setThemeMode(String name) =>
      save(settings.copyWith(themeModeName: name));

  Future<void> setLanguage(String? code) =>
      save(settings.copyWith(languageCode: code, clearLanguage: code == null));

  ThemeMode get themeMode => switch (settings.themeModeName) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  Locale? get locale =>
      settings.languageCode == null ? null : Locale(settings.languageCode!);

  /// Parses a rules JSON array or a happ://routing link and appends the
  /// result, skipping rules that already exist. Returns how many were added.
  Future<int> importRoutingRules(String text) =>
      appendRoutingRules(_rulesParser.parse(text));

  /// Appends [add] to the custom rules, skipping duplicates.
  Future<int> appendRoutingRules(List<RoutingRule> add) async {
    final merged = [...settings.customRules];
    var added = 0;
    for (final rule in add) {
      if (merged.any(rule.matchesSameTraffic)) continue;
      merged.add(rule);
      added++;
    }
    if (added > 0) {
      // Rules only take effect in rule mode — switch so an import visibly
      // works instead of being silently ignored in global/direct.
      await save(settings.copyWith(
        customRules: merged,
        routingMode: RoutingMode.rule,
      ));
    }
    return added;
  }

  /// Current custom rules as a v2rayNG-compatible JSON array.
  String exportRoutingRules() => _rulesParser.encode(settings.customRules);

  /// Application candidates for the per-app picker.
  Future<List<String>> listRunningApps() => _appsLister.list();

  /// PNG path of an app's icon, or null when unavailable.
  Future<String?> appIcon(String entry) =>
      _iconLoader?.pngFor(entry) ?? Future.value(null);

  /// Applies a built-in or user-saved routing profile.
  ///
  /// For built-in per-app profiles (`work`, `browser`, `games`), matches
  /// currently installed/running apps on the host machine automatically.
  Future<void> applyRoutingProfile(RoutingProfile profile) async {
    var apps = profile.perAppApps;
    if (profile.isBuiltIn && profile.perAppMode != PerAppMode.off) {
      final available = await _appsLister.list();
      apps = RoutingProfile.matchAppsForBuiltIn(profile.id, available);
    }
    await save(settings.copyWith(
      routingMode: profile.routingMode,
      perAppMode: profile.perAppMode,
      perAppApps: apps,
      bypassLan: profile.bypassLan,
      blockAds: profile.blockAds,
      customRules: profile.isBuiltIn ? settings.customRules : profile.customRules,
      activeRoutingProfileId: profile.id,
    ));
  }

  /// Saves the current routing configuration as a reusable custom profile.
  Future<RoutingProfile> saveCurrentAsProfile(String name) async {
    final profile = RoutingProfile(
      id: const Uuid().v4(),
      name: name.trim(),
      isBuiltIn: false,
      routingMode: settings.routingMode,
      perAppMode: settings.perAppMode,
      perAppApps: [...settings.perAppApps],
      bypassLan: settings.bypassLan,
      blockAds: settings.blockAds,
      customRules: [...settings.customRules],
    );
    await save(settings.copyWith(
      customProfiles: [...settings.customProfiles, profile],
      activeRoutingProfileId: profile.id,
    ));
    return profile;
  }

  /// Removes a user-saved custom routing profile.
  Future<void> deleteCustomProfile(String id) async {
    final remaining =
        settings.customProfiles.where((p) => p.id != id).toList();
    await save(settings.copyWith(
      customProfiles: remaining,
      clearActiveRoutingProfile: settings.activeRoutingProfileId == id,
    ));
  }
}
