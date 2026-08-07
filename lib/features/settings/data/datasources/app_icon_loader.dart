import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../core/storage/app_paths.dart';

/// Extracts application icons for the per-app picker (macOS only: converts
/// the bundle's .icns to a small PNG via `sips`, cached on disk). Returns
/// null when no icon can be produced — the UI falls back to a generic glyph.
class AppIconLoader {
  AppIconLoader(this._paths);

  final AppPaths _paths;
  final _pending = <String, Future<String?>>{};

  Future<String?> pngFor(String entry) =>
      _pending.putIfAbsent(entry, () => _extract(entry));

  Future<String?> _extract(String entry) async {
    if (!Platform.isMacOS || !entry.contains('/')) return null;
    try {
      final base = p.basenameWithoutExtension(entry);
      final safe = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final out =
          File(p.join(_paths.cacheDir, 'appicons', '$safe-${entry.hashCode}.png'));
      if (out.existsSync()) return out.path;

      final icns = await _findIcns(entry);
      if (icns == null) return null;

      out.parent.createSync(recursive: true);
      final res = await Process.run('sips', [
        '-s', 'format', 'png',
        '--resampleHeightWidthMax', '64',
        icns,
        '--out', out.path,
      ]);
      return res.exitCode == 0 && out.existsSync() ? out.path : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _findIcns(String bundle) async {
    final resources = p.join(bundle, 'Contents', 'Resources');
    // Info.plist names the icon (extension optional).
    final res = await Process.run('plutil', [
      '-extract', 'CFBundleIconFile', 'raw',
      p.join(bundle, 'Contents', 'Info.plist'),
    ]);
    if (res.exitCode == 0) {
      var name = (res.stdout as String).trim();
      if (name.isNotEmpty) {
        if (!name.endsWith('.icns')) name = '$name.icns';
        final f = File(p.join(resources, name));
        if (f.existsSync()) return f.path;
      }
    }
    // Fallback: any .icns in Resources.
    final dir = Directory(resources);
    if (!dir.existsSync()) return null;
    for (final e in dir.listSync()) {
      if (e is File && e.path.endsWith('.icns')) return e.path;
    }
    return null;
  }
}
