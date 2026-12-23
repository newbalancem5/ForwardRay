import 'dart:convert';

import '../../domain/entities/app_settings.dart';
import '../models/app_settings_model.dart';

/// Exports and imports ForwardRay settings cleanly **without** any secrets
/// (strips `clashApiSecret`, server selection IDs, and never includes server
/// credentials or subscription links).
class SettingsBackupService {
  const SettingsBackupService();

  static const formatVersion = 1;

  /// Produces a pretty-printed JSON backup containing only non-sensitive
  /// user preferences, routing rules, per-app lists and custom profiles.
  String exportWithoutSecrets(AppSettings settings) {
    final map = Map<String, dynamic>.from(settings.toJson())
      ..remove('clashApiSecret')
      ..remove('selectedNodeId')
      ..remove('fallbackNodeId');

    final payload = {
      'format': 'forwardray-settings-backup',
      'version': formatVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'settings': map,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parses a backup JSON string and merges it into [current], preserving the
  /// host's own `clashApiSecret` and selected/fallback server IDs.
  ///
  /// Throws [FormatException] if the backup is malformed.
  AppSettings importInto(String rawJson, AppSettings current) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object');
    }
    final settingsMap = decoded['settings'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(decoded['settings'] as Map<String, dynamic>)
        : Map<String, dynamic>.from(decoded);

    // Never allow a backup file to overwrite local secrets or server IDs.
    settingsMap
      ..remove('clashApiSecret')
      ..remove('selectedNodeId')
      ..remove('fallbackNodeId');

    final imported = appSettingsFromJson(settingsMap);
    return imported.copyWith(
      clashApiSecret: current.clashApiSecret,
      selectedNodeId: current.selectedNodeId,
      fallbackNodeId: current.fallbackNodeId,
    );
  }
}
