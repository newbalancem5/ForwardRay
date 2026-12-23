import 'dart:io';

import 'package:l/l.dart';

import '../security/log_sanitizer.dart';

/// Mirrors every `l` message into `app.log` with automatic log rotation
/// (`app.log` → `app.log.1` → `app.log.2` → `app.log.3`) and secret
/// sanitization so credentials and subscription URLs never hit disk.
class FileLogger {
  FileLogger._();

  static const defaultMaxBytes = 2 * 1024 * 1024; // 2 MB
  static const defaultMaxBackups = 3;

  static IOSink? _sink;
  static String? _path;
  static int _writtenBytes = 0;

  static void attach(
    String path, {
    int maxBytes = defaultMaxBytes,
    int maxBackups = defaultMaxBackups,
  }) {
    if (_sink != null) return;
    _path = path;
    rotateIfNeeded(path, maxBytes: maxBytes, maxBackups: maxBackups);
    final file = File(path);
    _writtenBytes = file.existsSync() ? file.lengthSync() : 0;
    _sink = file.openWrite(mode: FileMode.append);

    l.listen(
      (log) {
        final safeMsg = LogSanitizer.sanitize('${log.message}');
        final line = '${log.timestamp.toIso8601String()} [${log.level}] $safeMsg\n';
        _sink?.write(line);
        _writtenBytes += line.length;
        if (_writtenBytes >= maxBytes && _path != null) {
          _rotateLive(_path!, maxBytes: maxBytes, maxBackups: maxBackups);
        }
      },
      onError: (_) {},
    );
  }

  static void _rotateLive(
    String path, {
    required int maxBytes,
    required int maxBackups,
  }) {
    try {
      _sink?.close();
    } catch (_) {}
    rotateFile(path, maxBackups: maxBackups);
    _writtenBytes = 0;
    _sink = File(path).openWrite(mode: FileMode.append);
  }

  /// Rotates [path] if it already exceeds [maxBytes].
  static void rotateIfNeeded(
    String path, {
    int maxBytes = defaultMaxBytes,
    int maxBackups = defaultMaxBackups,
  }) {
    final file = File(path);
    if (!file.existsSync()) return;
    if (file.lengthSync() >= maxBytes) {
      rotateFile(path, maxBackups: maxBackups);
    }
  }

  /// Shifts `path.(N-1)` → `path.N` and `path` → `path.1`, keeping up to
  /// [maxBackups] archives.
  static void rotateFile(String path, {int maxBackups = defaultMaxBackups}) {
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() == 0) return;

    try {
      final oldest = File('$path.$maxBackups');
      if (oldest.existsSync()) oldest.deleteSync();
      for (var i = maxBackups - 1; i >= 1; i--) {
        final src = File('$path.$i');
        if (src.existsSync()) src.renameSync('$path.${i + 1}');
      }
      file.renameSync('$path.1');
    } catch (_) {
      // Best-effort rotation; fallback to truncating if locked.
      try {
        file.writeAsStringSync('');
      } catch (_) {}
    }
  }
}
