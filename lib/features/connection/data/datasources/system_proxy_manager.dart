import 'dart:ffi';
import 'dart:io';

import 'package:win32_registry/win32_registry.dart';

/// Sets and clears the OS-level HTTP/SOCKS proxy.
class SystemProxyManager {
  SystemProxyManager();

  static const _bypass = [
    '127.0.0.1',
    'localhost',
    '*.local',
    '10.*',
    '172.16.*',
    '192.168.*',
    '<local>',
  ];

  static const _loopbackHosts = {'127.0.0.1', 'localhost', '::1'};

  /// True while *we* hold the system proxy, so termination handlers know
  /// whether there is anything to revert.
  bool _enabled = false;
  bool get isEnabled => _enabled;

  /// Detached guardian process that reverts the proxy if *this* app dies
  /// without a clean [disable] (crash, SIGKILL, force-quit). It outlives us,
  /// so it heals the system even when the app is never reopened.
  Process? _watchdog;

  Future<void> enable(int port) async {
    if (Platform.isMacOS) {
      final services = await _macServices();
      await _macSet(port, services);
      await _spawnWatchdogMac(services);
    } else if (Platform.isWindows) {
      _windowsSet('127.0.0.1:$port');
      await _spawnWatchdogWindows();
    }
    _enabled = true;
  }

  Future<void> disable() async {
    _killWatchdog();
    if (Platform.isMacOS) {
      await _macClear();
    } else if (Platform.isWindows) {
      _windowsClear();
    }
    _enabled = false;
  }

  /// Reverts a *loopback* system proxy left behind by a previous run — e.g.
  /// after a crash, `kill -9`, force-quit or power loss where [disable] never
  /// got a chance to run. Only proxies pointing at 127.0.0.1 / localhost are
  /// touched, so a user's real (corporate) proxy is never clobbered.
  ///
  /// Call this on startup: without it a hard exit leaves the whole machine
  /// routing through a dead proxy (ERR_PROXY_CONNECTION_FAILED everywhere).
  Future<void> restore() async {
    if (Platform.isMacOS) {
      for (final s in await _macServices()) {
        if (await _macProxyIsLoopback(s)) await _macClearService(s);
      }
    } else if (Platform.isWindows) {
      if (_windowsProxyIsLoopback()) _windowsClear();
    }
  }

  /// Synchronous best-effort revert for process-termination signal handlers,
  /// where async work may not complete before the process dies. Only reverts
  /// when we actually hold the proxy ([_enabled]).
  void disableSync() {
    if (!_enabled) return;
    _killWatchdog();
    try {
      if (Platform.isMacOS) {
        for (final s in _macServicesSync()) {
          Process.runSync('networksetup', ['-setwebproxystate', s, 'off']);
          Process.runSync('networksetup', ['-setsecurewebproxystate', s, 'off']);
          Process.runSync(
              'networksetup', ['-setsocksfirewallproxystate', s, 'off']);
        }
      } else if (Platform.isWindows) {
        _windowsClear();
      }
    } catch (_) {}
    _enabled = false;
  }

  // --- macOS: networksetup ---
  Future<List<String>> _macServices() async {
    final res = await Process.run('networksetup', ['-listallnetworkservices']);
    return _parseServices(res.stdout as String);
  }

  List<String> _macServicesSync() {
    final res = Process.runSync('networksetup', ['-listallnetworkservices']);
    return _parseServices(res.stdout as String);
  }

  List<String> _parseServices(String stdout) => stdout
      .split('\n')
      .skip(1) // informational header
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('*')) // * = disabled
      .toList();

  Future<void> _macSet(int port, List<String> services) async {
    for (final s in services) {
      await Process.run('networksetup', ['-setwebproxy', s, '127.0.0.1', '$port']);
      await Process.run(
          'networksetup', ['-setsecurewebproxy', s, '127.0.0.1', '$port']);
      await Process.run(
          'networksetup', ['-setsocksfirewallproxy', s, '127.0.0.1', '$port']);
      await Process.run('networksetup', ['-setwebproxystate', s, 'on']);
      await Process.run('networksetup', ['-setsecurewebproxystate', s, 'on']);
      await Process.run('networksetup', ['-setsocksfirewallproxystate', s, 'on']);
      await Process.run('networksetup', ['-setproxybypassdomains', s, ..._bypass]);
    }
  }

  Future<void> _macClear() async {
    for (final s in await _macServices()) {
      await _macClearService(s);
    }
  }

  Future<void> _macClearService(String s) async {
    await Process.run('networksetup', ['-setwebproxystate', s, 'off']);
    await Process.run('networksetup', ['-setsecurewebproxystate', s, 'off']);
    await Process.run('networksetup', ['-setsocksfirewallproxystate', s, 'off']);
  }

  // --- Watchdog: survives an unclean death of this app and reverts the proxy ---
  void _killWatchdog() {
    _watchdog?.kill(ProcessSignal.sigkill);
    _watchdog = null;
  }

  /// Spawns a detached shell that polls our PID and, once we're gone, turns the
  /// proxy back off on exactly the services we configured. Baking the PID in
  /// (not `$PPID`) is required: a detached child is reparented to launchd.
  Future<void> _spawnWatchdogMac(List<String> services) async {
    _killWatchdog();
    final off = services
        .map((s) => _shQuote(s))
        .expand((q) => [
              'networksetup -setwebproxystate $q off',
              'networksetup -setsecurewebproxystate $q off',
              'networksetup -setsocksfirewallproxystate $q off',
            ])
        .join('\n');
    final script = 'while kill -0 $pid 2>/dev/null; do sleep 1; done\n$off';
    _watchdog = await Process.start(
      '/bin/sh',
      ['-c', script],
      mode: ProcessStartMode.detached,
    );
  }

  Future<void> _spawnWatchdogWindows() async {
    _killWatchdog();
    const settings =
        r"HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings";
    // Note: without a WinINET refresh, already-running apps keep the cached
    // proxy until relaunch; new processes (and our app on next start) recover.
    final script = 'while (Get-Process -Id $pid -ErrorAction SilentlyContinue) '
        '{ Start-Sleep -Seconds 1 }; '
        "Set-ItemProperty -Path '$settings' -Name ProxyEnable -Value 0";
    _watchdog = await Process.start(
      'powershell',
      ['-NoProfile', '-WindowStyle', 'Hidden', '-Command', script],
      mode: ProcessStartMode.detached,
    );
  }

  /// Single-quotes a string for POSIX `sh` (handles spaces in service names
  /// like "Thunderbolt Bridge"; escapes any embedded single quote).
  static String _shQuote(String s) => "'${s.replaceAll("'", r"'\''")}'";

  /// Whether any of the three proxy slots of [service] is enabled and points
  /// at a loopback address (i.e. it looks like one we left behind).
  Future<bool> _macProxyIsLoopback(String service) async {
    for (final cmd in const [
      '-getwebproxy',
      '-getsecurewebproxy',
      '-getsocksfirewallproxy',
    ]) {
      final res = await Process.run('networksetup', [cmd, service]);
      if (_isEnabledLoopback(res.stdout as String)) return true;
    }
    return false;
  }

  /// Parses `networksetup -getwebproxy` output for an enabled loopback proxy.
  static bool _isEnabledLoopback(String out) {
    var enabled = false;
    var loopback = false;
    for (final line in out.split('\n')) {
      final t = line.trim();
      if (t.startsWith('Enabled:')) {
        enabled = t.substring('Enabled:'.length).trim().toLowerCase() == 'yes';
      } else if (t.startsWith('Server:')) {
        loopback = _loopbackHosts.contains(t.substring('Server:'.length).trim());
      }
    }
    return enabled && loopback;
  }

  // --- Windows: WinINET registry + refresh ---
  void _windowsSet(String server) {
    final key = Registry.openPath(
      RegistryHive.currentUser,
      path: r'Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      desiredAccessRights: AccessRights.allAccess,
    );
    key.createValue(const RegistryValue.int32('ProxyEnable', 1));
    key.createValue(RegistryValue.string('ProxyServer', server));
    key.createValue(RegistryValue.string('ProxyOverride', _bypass.join(';')));
    key.close();
    _windowsRefresh();
  }

  void _windowsClear() {
    final key = Registry.openPath(
      RegistryHive.currentUser,
      path: r'Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      desiredAccessRights: AccessRights.allAccess,
    );
    key.createValue(const RegistryValue.int32('ProxyEnable', 0));
    key.close();
    _windowsRefresh();
  }

  bool _windowsProxyIsLoopback() {
    try {
      final key = Registry.openPath(
        RegistryHive.currentUser,
        path: r'Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      );
      final enabled = key.getIntValue('ProxyEnable') ?? 0;
      final server = key.getStringValue('ProxyServer') ?? '';
      key.close();
      return enabled == 1 &&
          _loopbackHosts.any((h) => server.startsWith(h));
    } catch (_) {
      return false;
    }
  }

  void _windowsRefresh() {
    if (!Platform.isWindows) return;
    try {
      final wininet = DynamicLibrary.open('wininet.dll');
      final internetSetOption = wininet.lookupFunction<
          Int32 Function(IntPtr, Uint32, Pointer, Uint32),
          int Function(int, int, Pointer, int)>('InternetSetOptionW');
      const internetOptionSettingsChanged = 39;
      const internetOptionRefresh = 37;
      internetSetOption(0, internetOptionSettingsChanged, nullptr, 0);
      internetSetOption(0, internetOptionRefresh, nullptr, 0);
    } catch (_) {}
  }
}
