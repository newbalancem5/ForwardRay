import 'dart:io';

/// Lists user-facing running applications for the per-app picker.
///
/// macOS entries are `.app` bundle paths (`/Applications/Arc.app`) — the
/// config builder matches them by path prefix so helper processes inside the
/// bundle are covered too. Windows entries are executable names
/// (`chrome.exe`) matched via `process_name`.
class RunningAppsLister {
  const RunningAppsLister();

  Future<List<String>> list() async {
    try {
      if (Platform.isMacOS) return await _mac();
      if (Platform.isWindows) return await _windows();
    } catch (_) {
      // fall through — the picker degrades to manual entry
    }
    return const [];
  }

  /// Human label for a stored entry: `/Applications/Arc.app` → `Arc`.
  static String label(String entry) {
    if (!entry.contains('/')) return entry;
    final base = entry.substring(entry.lastIndexOf('/') + 1);
    return base.endsWith('.app')
        ? base.substring(0, base.length - 4)
        : base;
  }

  Future<List<String>> _mac() async {
    final result = await Process.run('ps', ['-axo', 'comm=']);
    final bundles = <String>{};
    for (final line in (result.stdout as String).split('\n')) {
      final path = line.trim();
      // Outermost .app bundle the binary lives in; skip system agents.
      final i = path.indexOf('.app/');
      if (!path.startsWith('/') || i < 0) continue;
      if (path.startsWith('/System/Library/')) continue;
      bundles.add(path.substring(0, i + 4));
    }
    return _sorted(bundles);
  }

  static const _windowsNoise = {
    'svchost.exe', 'conhost.exe', 'dllhost.exe', 'runtimebroker.exe',
    'taskhostw.exe', 'sihost.exe', 'ctfmon.exe', 'dwm.exe', 'csrss.exe',
    'services.exe', 'lsass.exe', 'wininit.exe', 'winlogon.exe', 'smss.exe',
    'fontdrvhost.exe', 'spoolsv.exe', 'searchindexer.exe',
    'registry', 'system', 'memory compression', 'system idle process',
  };

  Future<List<String>> _windows() async {
    final result = await Process.run('tasklist', ['/fo', 'csv', '/nh']);
    final names = <String>{};
    for (final line in (result.stdout as String).split('\n')) {
      final match = RegExp(r'^"([^"]+)"').firstMatch(line.trim());
      final name = match?.group(1);
      if (name == null || _windowsNoise.contains(name.toLowerCase())) continue;
      names.add(name);
    }
    return _sorted(names);
  }

  List<String> _sorted(Set<String> names) => names.toList()
    ..sort((a, b) =>
        label(a).toLowerCase().compareTo(label(b).toLowerCase()));
}
