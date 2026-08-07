import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

import '../../data/datasources/app_icon_loader.dart';
import '../../data/datasources/routing_import_parser.dart';
import '../../data/datasources/running_apps_lister.dart';
import '../../domain/entities/app_settings.dart';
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
  })  : _getSettings = getSettings,
        _saveSettings = saveSettings,
        _rulesParser = rulesParser,
        _appsLister = appsLister,
        _iconLoader = iconLoader,
        super(const SettingsState(AppSettings()));

  final GetSettings _getSettings;
  final SaveSettings _saveSettings;
  final RoutingImportParser _rulesParser;
  final RunningAppsLister _appsLister;
  final AppIconLoader? _iconLoader;

  Future<void> load() async {
    emit(SettingsState(await _getSettings()));
  }

  /// Persists and emits the new settings.
  Future<void> save(AppSettings next) async {
    await _saveSettings(next);
    emit(SettingsState(next));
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

  /// Running applications for the per-app picker.
  Future<List<String>> listRunningApps() => _appsLister.list();

  /// PNG path of an app's icon, or null when unavailable.
  Future<String?> appIcon(String entry) =>
      _iconLoader?.pngFor(entry) ?? Future.value(null);
}
