import 'dart:io';

/// Lists running applications and installed macOS bundles for the per-app picker.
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

  // The picker used to require the app to be running. Include installed
  // bundles so that users can select an app before opening its first socket.
  Future<Set<String>> _installedBundles() async {
    final home = Platform.environment['HOME'];
    final bundles = <String>{};
    for (final root in ['/Applications', if (home != null) '$home/Applications']) {
      try {
        await for (final entry in Directory(root).list(followLinks: false)) {
          if (entry is Directory && entry.path.endsWith('.app')) {
            bundles.add(entry.path);
          }
        }
      } on FileSystemException {
        // A missing user Applications directory is normal.
      }
    }
    return bundles;
  }

  /// Resolve manually entered names (including old saved selections) to a
  /// single installed bundle. Never guess between two copies of the same app.
  Future<List<String>> resolveSelections(List<String> entries) async {
    if (!Platform.isMacOS || entries.every((e) => e.contains('/'))) {
      return entries;
    }
    return resolveMacNames(entries, await _installedBundles());
  }

  static List<String> resolveMacNames(
    Iterable<String> entries,
    Iterable<String> bundles,
  ) {
    final byName = <String, Set<String>>{};
    for (final bundle in bundles) {
      final name = label(bundle).toLowerCase();
      (byName[name] ??= <String>{}).add(bundle);
    }
    final result = <String>{};
    for (final raw in entries) {
      final entry = raw.trim();
      if (entry.isEmpty) continue;
      final name = entry.toLowerCase();
      final matches = byName[name.endsWith('.app')
          ? name.substring(0, name.length - 4)
          : name];
      result.add(matches?.length == 1 ? matches!.single : entry);
    }
    return result.toList();
  }

  Future<List<String>> _mac() async {
    final bundles = await _installedBundles();
    try {
      final result = await Process.run('ps', ['-axo', 'comm=']);
      for (final line in (result.stdout as String).split('\n')) {
        final path = line.trim();
        final i = path.indexOf('.app/');
        if (!path.startsWith('/') || i < 0) continue;
        if (path.startsWith('/System/Library/')) continue;
        bundles.add(path.substring(0, i + 4));
      }
    } on ProcessException {
      // The installed apps are still selectable if ps is unavailable.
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
