import 'dart:io';

import 'package:l/l.dart';

/// Mirrors every `l` message into `app.log` next to the other app data, so
/// problems can be inspected after the console session is gone.
class FileLogger {
  FileLogger._();

  static IOSink? _sink;

  static void attach(String path) {
    if (_sink != null) return;
    final file = File(path);
    // Start fresh once the log passes ~2 MB — it's diagnostics, not history.
    if (file.existsSync() && file.lengthSync() > 2 * 1024 * 1024) {
      file.writeAsStringSync('');
    }
    _sink = file.openWrite(mode: FileMode.append);
    l.listen(
      (log) => _sink?.writeln(
        '${log.timestamp.toIso8601String()} [${log.level}] ${log.message}',
      ),
      onError: (_) {},
    );
  }
}
