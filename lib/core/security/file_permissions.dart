import 'dart:io';

import 'package:l/l.dart';

/// Restricts sensitive on-disk files (like `config.json`, `settings.json`,
/// `nodes.json`) so only the current OS user can read/write them.
class FilePermissions {
  FilePermissions._();

  static Future<void> restrictToOwner(String path) async {
    try {
      final file = File(path);
      if (!file.existsSync()) return;
      if (Platform.isWindows) {
        final user = Platform.environment['USERNAME'];
        if (user == null || user.isEmpty) return;
        await Process.run('icacls', [
          path,
          '/inheritance:r',
          '/grant:r',
          '$user:(R,W)',
        ]);
      } else {
        await Process.run('chmod', ['600', path]);
      }
    } catch (e) {
      l.w('permissions: failed restricting $path: $e');
    }
  }
}
