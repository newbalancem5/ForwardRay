import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:l/l.dart';
import 'package:win32_registry/win32_registry.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/storage/app_paths.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

typedef ProcessRunnerSync = ProcessResult Function(
  String executable,
  List<String> arguments,
);

/// Saved state of a single macOS proxy slot (HTTP, HTTPS or SOCKS).
class ProxyEndpointState {
  const ProxyEndpointState({
    required this.enabled,
    required this.server,
    required this.port,
  });

  final bool enabled;
  final String server;
  final int port;

  bool matchesForwardRay(int targetPort) =>
      enabled &&
      (server == '127.0.0.1' || server == 'localhost') &&
      port == targetPort;

  // A stale snapshot may itself point to the core that is about to stop.
  // Never re-enable that endpoint, including during watchdog recovery.
  ProxyEndpointState forRestore(int targetPort) => matchesForwardRay(targetPort)
      ? ProxyEndpointState(enabled: false, server: server, port: port)
      : this;

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'server': server,
        'port': port,
      };

  static ProxyEndpointState fromJson(Map<String, dynamic> j) =>
      ProxyEndpointState(
        enabled: j['enabled'] as bool? ?? false,
        server: j['server'] as String? ?? '',
        port: (j['port'] as num?)?.toInt() ?? 0,
      );
}

/// Saved proxy settings for one macOS network service (e.g. "Wi-Fi").
class MacServiceProxyBackup {
  const MacServiceProxyBackup({
    required this.web,
    required this.secureWeb,
    required this.socks,
    required this.bypassDomains,
  });

  final ProxyEndpointState web;
  final ProxyEndpointState secureWeb;
  final ProxyEndpointState socks;
  final List<String> bypassDomains;

  Map<String, dynamic> toJson() => {
        'web': web.toJson(),
        'secureWeb': secureWeb.toJson(),
        'socks': socks.toJson(),
        'bypassDomains': bypassDomains,
      };

  static MacServiceProxyBackup fromJson(Map<String, dynamic> j) =>
      MacServiceProxyBackup(
        web: ProxyEndpointState.fromJson(
            (j['web'] as Map?)?.cast<String, dynamic>() ?? const {}),
        secureWeb: ProxyEndpointState.fromJson(
            (j['secureWeb'] as Map?)?.cast<String, dynamic>() ?? const {}),
        socks: ProxyEndpointState.fromJson(
            (j['socks'] as Map?)?.cast<String, dynamic>() ?? const {}),
        bypassDomains: ((j['bypassDomains'] as List?) ?? const [])
            .map((e) => '$e')
            .toList(),
      );
}

/// Saved WinINET proxy settings on Windows.
class WindowsProxyBackup {
  const WindowsProxyBackup({
    required this.enabled,
    required this.server,
    required this.override,
  });

  final int enabled;
  final String? server;
  final String? override;

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'server': server,
        'override': override,
      };

  static WindowsProxyBackup fromJson(Map<String, dynamic> j) =>
      WindowsProxyBackup(
        enabled: (j['enabled'] as num?)?.toInt() ?? 0,
        server: j['server'] as String?,
        override: j['override'] as String?,
      );
}

/// Persisted snapshot of OS proxy settings captured right before ForwardRay
/// modifies them. Ensures we restore *only* what we changed and preserve any
/// pre-existing corporate or local proxy.
class SystemProxySnapshot {
  const SystemProxySnapshot({
    required this.port,
    this.macServices = const {},
    this.windows,
  });

  final int port;
  final Map<String, MacServiceProxyBackup> macServices;
  final WindowsProxyBackup? windows;

  Map<String, dynamic> toJson() => {
        'version': 1,
        'port': port,
        'macServices': {
          for (final e in macServices.entries) e.key: e.value.toJson(),
        },
        if (windows != null) 'windows': windows!.toJson(),
      };

  static SystemProxySnapshot? fromJson(Map<String, dynamic> j) {
    final port = (j['port'] as num?)?.toInt();
    if (port == null || port <= 0) return null;
    final rawServices =
        (j['macServices'] as Map?)?.cast<String, dynamic>() ?? const {};
    final macServices = <String, MacServiceProxyBackup>{};
    for (final e in rawServices.entries) {
      if (e.value is Map) {
        macServices[e.key] = MacServiceProxyBackup.fromJson(
          (e.value as Map).cast<String, dynamic>(),
        );
      }
    }
    final rawWin = j['windows'];
    final windows = rawWin is Map
        ? WindowsProxyBackup.fromJson(rawWin.cast<String, dynamic>())
        : null;
    return SystemProxySnapshot(
      port: port,
      macServices: macServices,
      windows: windows,
    );
  }
}

/// Sets and restores the OS-level HTTP/HTTPS/SOCKS proxy while preserving any
/// pre-existing system proxy settings.
class SystemProxyManager {
  SystemProxyManager(
    this._paths, {
    ProcessRunner? runProcess,
    ProcessRunnerSync? runProcessSync,
    bool? isMacOSOverride,
    bool? isWindowsOverride,
    bool spawnWatchdog = true,
  })  : _runProcess = runProcess ?? Process.run,
        _runProcessSync = runProcessSync ?? Process.runSync,
        _isMacOS = isMacOSOverride ?? Platform.isMacOS,
        _isWindows = isWindowsOverride ?? Platform.isWindows,
        _spawnWatchdog = spawnWatchdog;

  final AppPaths _paths;
  final ProcessRunner _runProcess;
  final ProcessRunnerSync _runProcessSync;
  final bool _isMacOS;
  final bool _isWindows;
  final bool _spawnWatchdog;

  static const _bypass = [
    '127.0.0.1',
    'localhost',
    '*.local',
    '10.*',
    '172.16.*',
    '192.168.*',
    '<local>',
  ];

  bool _enabled = false;
  bool get isEnabled => _enabled;

  SystemProxySnapshot? _snapshot;

  /// Detached guardian process that reverts our proxy if this app dies
  /// without a clean [disable] (crash, SIGKILL, force-quit).
  Process? _watchdog;

  Future<void> enable(int port) async {
    if (_isMacOS) {
      // The kill switch deliberately leaves the proxy set between attempts.
      // Capture the original OS configuration only once, even across retries.
      if (_snapshot != null && _snapshot!.port != port) await disable();
      await _macEnable(port);
    } else if (_isWindows) {
      await _windowsEnable(port);
    }
    _enabled = true;
  }

  /// Ensures newly connected macOS network services (e.g. Ethernet adapter
  /// plugged in after connect) also receive our proxy without clobbering the
  /// original snapshot for already-configured services.
  Future<void> reapplyIfEnabled() async {
    if (!_enabled || _snapshot == null) return;
    if (_isMacOS) {
      await _macEnable(_snapshot!.port);
    }
  }

  Future<void> disable() async {
    final snapshot = _snapshot ?? await _loadSnapshot();
    // Keep the watchdog and backup alive through the last networksetup call.
    if (snapshot != null) {
      if (_isMacOS) {
        await _macRestoreSnapshot(snapshot);
      } else if (_isWindows) {
        _windowsRestoreSnapshot(snapshot);
      }
    }
    _killWatchdog();
    _snapshot = null;
    _enabled = false;
    await _deleteSnapshot();
  }

  /// Startup recovery only touches slots recorded before we changed them.
  Future<void> restore() async {
    final snapshot = await _loadSnapshot();
    if (snapshot == null) return;
    _snapshot = snapshot;
    try {
      await disable();
    } on SystemProxyFailure catch (error) {
      // A temporarily unavailable service must not prevent application startup.
      l.w('system_proxy: keeping backup for retry: $error');
    }
  }

  /// Synchronous best-effort revert for process-termination signal handlers.
  void disableSync() {
    if (!_enabled && _snapshot == null) return;
    final snapshot = _snapshot ?? _loadSnapshotSync();
    try {
      if (snapshot != null) {
        if (_isMacOS) {
          _macRestoreSnapshotSync(snapshot);
        } else if (_isWindows) {
          _windowsRestoreSnapshot(snapshot);
        }
      }
    } catch (_) {
      // Leave the watchdog and persistent snapshot available for recovery.
      return;
    }
    _killWatchdog();
    _snapshot = null;
    _enabled = false;
    _deleteSnapshotSync();
  }

  // --- macOS: networksetup ---

  Future<void> _macEnable(int port) async {
    final services = await _macServices();
    if (services.isEmpty) {
      throw const SystemProxyFailure(
        'No active macOS network services found',
      );
    }

    final backups = <String, MacServiceProxyBackup>{...?_snapshot?.macServices};
    final targets = <String>[];
    for (final service in services) {
      final original = backups[service] ?? await _macReadServiceBackup(service);
      if (original == null) {
        l.w('system_proxy: skipping unconfigurable service "$service"');
        continue;
      }
      backups[service] = original;
      targets.add(service);
    }
    if (targets.isEmpty) {
      throw const SystemProxyFailure('No configurable macOS network services');
    }

    // Protect the whole transaction, including an exit midway through enable.
    final snapshot = SystemProxySnapshot(port: port, macServices: backups);
    await _saveSnapshot(snapshot);
    _snapshot = snapshot;
    if (_spawnWatchdog) await _spawnWatchdogMac(snapshot);

    var applied = false;
    try {
      for (final service in targets) {
        final err = await _macApplyService(service, port);
        if (err == null) {
          applied = true;
        } else {
          l.w('system_proxy: failed to configure "$service": $err');
          await _macRestoreService(service, backups[service]!, port);
        }
      }
      if (!applied) {
        throw const SystemProxyFailure('networksetup failed for all services');
      }
    } catch (_) {
      if (!_enabled) await disable();
      rethrow;
    }
  }

  Future<List<String>> _macServices() async {
    final res = await _runNetworksetup(['-listallnetworkservices']);
    if (res.exitCode != 0) {
      throw SystemProxyFailure(
        'networksetup -listallnetworkservices failed (exit ${res.exitCode}): '
        '${_errorText(res)}',
      );
    }
    return _parseServices(res.stdout as String);
  }

  static List<String> _parseServices(String stdout) => stdout
      .split('\n')
      .skip(1) // informational header
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('*')) // * = disabled
      .toList();

  Future<MacServiceProxyBackup?> _macReadServiceBackup(String service) async {
    final web = await _macGetProxy(service, '-getwebproxy');
    if (web == null) return null;
    final secure = await _macGetProxy(service, '-getsecurewebproxy');
    if (secure == null) return null;
    final socks = await _macGetProxy(service, '-getsocksfirewallproxy');
    if (socks == null) return null;
    final bypass = await _macGetBypassDomains(service);
    return MacServiceProxyBackup(
      web: web,
      secureWeb: secure,
      socks: socks,
      bypassDomains: bypass,
    );
  }

  Future<ProxyEndpointState?> _macGetProxy(String service, String cmd) async {
    final res = await _runNetworksetup([cmd, service]);
    if (res.exitCode != 0) {
      l.w('system_proxy: networksetup $cmd "$service" exit ${res.exitCode}: '
          '${_errorText(res)}');
      return null;
    }
    final output = res.stdout as String;
    if (!output.contains('Enabled:')) return null;
    return parseMacProxyOutput(output);
  }

  ProxyEndpointState? _macGetProxySync(String service, String cmd) {
    final res = _runProcessSync('networksetup', [cmd, service]);
    if (res.exitCode != 0) return null;
    final output = res.stdout as String;
    if (!output.contains('Enabled:')) return null;
    return parseMacProxyOutput(output);
  }

  Future<List<String>> _macGetBypassDomains(String service) async {
    final res = await _runNetworksetup(['-getproxybypassdomains', service]);
    if (res.exitCode != 0) return const [];
    return parseBypassDomains(res.stdout as String);
  }

  static ProxyEndpointState parseMacProxyOutput(String out) {
    var enabled = false;
    var server = '';
    var port = 0;
    for (final line in out.split('\n')) {
      final t = line.trim();
      if (t.startsWith('Enabled:')) {
        enabled = t.substring('Enabled:'.length).trim().toLowerCase() == 'yes';
      } else if (t.startsWith('Server:')) {
        server = t.substring('Server:'.length).trim();
      } else if (t.startsWith('Port:')) {
        port = int.tryParse(t.substring('Port:'.length).trim()) ?? 0;
      }
    }
    return ProxyEndpointState(enabled: enabled, server: server, port: port);
  }

  static List<String> parseBypassDomains(String out) {
    final lines = out
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return const [];
    if (lines.first.toLowerCase().startsWith("there aren't any bypass domains")) {
      return const [];
    }
    return lines;
  }

  Future<String?> _macApplyService(String service, int port) async {
    final commands = [
      ['-setwebproxy', service, '127.0.0.1', '$port'],
      ['-setsecurewebproxy', service, '127.0.0.1', '$port'],
      ['-setsocksfirewallproxy', service, '127.0.0.1', '$port'],
      ['-setwebproxystate', service, 'on'],
      ['-setsecurewebproxystate', service, 'on'],
      ['-setsocksfirewallproxystate', service, 'on'],
      ['-setproxybypassdomains', service, ..._bypass],
    ];
    for (final args in commands) {
      final res = await _runNetworksetup(args);
      if (res.exitCode != 0) {
        return 'networksetup ${args.first} exited ${res.exitCode}: '
            '${_errorText(res)}';
      }
    }
    return null;
  }

  Future<void> _macRestoreSnapshot(SystemProxySnapshot snapshot) async {
    // A failed service must not block cleanup of Wi-Fi or other services.
    final failed = <String>[];
    for (final entry in snapshot.macServices.entries) {
      try {
        await _macRestoreService(entry.key, entry.value, snapshot.port);
      } on SystemProxyFailure {
        failed.add(entry.key);
      }
    }
    if (failed.isNotEmpty) {
      throw SystemProxyFailure('Failed to restore proxy: ${failed.join(", ")}');
    }
  }

  Future<void> _macRestoreService(
    String service,
    MacServiceProxyBackup backup,
    int targetPort,
  ) async {
    var touched = false;
    var failed = false;
    Future<void> restoreSlot(String kind, ProxyEndpointState original) async {
      final backup = original.forRestore(targetPort);
      final getCmd = '-get$kind';
      final stateCmd = '-set${kind}state';
      // Retry transient failures, checking ownership again before writing.
      for (var attempt = 0; attempt < 2; attempt++) {
        final current = await _macGetProxy(service, getCmd);
        if (current == null) continue;
        if (!current.matchesForwardRay(targetPort)) return;
        touched = true;
        if (backup.server.isNotEmpty && backup.port > 0 &&
            (backup.server != current.server || backup.port != current.port)) {
          final result = await _runNetworksetup(
            ['-set$kind', service, backup.server, '${backup.port}'],
          );
          if (result.exitCode != 0) continue;
        }
        final state = await _runNetworksetup(
          [stateCmd, service, backup.enabled ? 'on' : 'off'],
        );
        if (state.exitCode != 0) continue;
        final check = await _macGetProxy(service, getCmd);
        if (check != null && !check.matchesForwardRay(targetPort)) return;
      }
      failed = true;
    }

    await restoreSlot('webproxy', backup.web);
    await restoreSlot('securewebproxy', backup.secureWeb);
    await restoreSlot('socksfirewallproxy', backup.socks);
    if (failed) l.w('system_proxy: could not verify proxy cleanup for "$service"');

    if (touched) {
      final bypassArgs = backup.bypassDomains.isEmpty
          ? ['-setproxybypassdomains', service, 'Empty']
          : ['-setproxybypassdomains', service, ...backup.bypassDomains];
      final res = await _runNetworksetup(bypassArgs);
      if (res.exitCode != 0) {
        l.w('system_proxy: failed restoring bypass domains for "$service": '
            '${_errorText(res)}');
      }
    }
    if (failed) throw SystemProxyFailure('Proxy cleanup failed: $service');
  }

  void _macRestoreSnapshotSync(SystemProxySnapshot snapshot) {
    for (final entry in snapshot.macServices.entries) {
      final service = entry.key;
      final backup = entry.value;
      var touched = false;
      touched |= _macRestoreSlotSync(
        service: service,
        getCmd: '-getwebproxy',
        setCmd: '-setwebproxy',
        stateCmd: '-setwebproxystate',
        backup: backup.web,
        targetPort: snapshot.port,
      );
      touched |= _macRestoreSlotSync(
        service: service,
        getCmd: '-getsecurewebproxy',
        setCmd: '-setsecurewebproxy',
        stateCmd: '-setsecurewebproxystate',
        backup: backup.secureWeb,
        targetPort: snapshot.port,
      );
      touched |= _macRestoreSlotSync(
        service: service,
        getCmd: '-getsocksfirewallproxy',
        setCmd: '-setsocksfirewallproxy',
        stateCmd: '-setsocksfirewallproxystate',
        backup: backup.socks,
        targetPort: snapshot.port,
      );
      if (touched) {
        final bypassArgs = backup.bypassDomains.isEmpty
            ? ['-setproxybypassdomains', service, 'Empty']
            : ['-setproxybypassdomains', service, ...backup.bypassDomains];
        _runProcessSync('networksetup', bypassArgs);
      }
    }
  }

  bool _macRestoreSlotSync({
    required String service,
    required String getCmd,
    required String setCmd,
    required String stateCmd,
    required ProxyEndpointState backup,
    required int targetPort,
  }) {
    final current = _macGetProxySync(service, getCmd);
    if (current == null) throw SystemProxyFailure('Cannot read $service');
    if (!current.matchesForwardRay(targetPort)) return false;
    final original = backup.forRestore(targetPort);
    if (original.server.isNotEmpty && original.port > 0 &&
        (current.server != original.server || current.port != original.port)) {
      final set = _runProcessSync('networksetup',
          [setCmd, service, original.server, '${original.port}']);
      if (set.exitCode != 0) throw SystemProxyFailure('Cannot reset $service');
    }
    final result = _runProcessSync(
        'networksetup', [stateCmd, service, original.enabled ? 'on' : 'off']);
    final check = _macGetProxySync(service, getCmd);
    if (result.exitCode != 0 || check == null || check.matchesForwardRay(targetPort)) {
      throw SystemProxyFailure('Cannot reset $service');
    }
    return true;
  }

  Future<ProcessResult> _runNetworksetup(List<String> args) =>
      _runProcess('networksetup', args);

  static String _errorText(ProcessResult res) {
    final stderr = (res.stderr as String? ?? '').trim();
    if (stderr.isNotEmpty) return stderr;
    return (res.stdout as String? ?? '').trim();
  }

  // --- Watchdog: survives an unclean death of this app and reverts the proxy ---

  void _killWatchdog() {
    _watchdog?.kill(ProcessSignal.sigkill);
    _watchdog = null;
  }

  /// Spawns a detached shell that polls our PID and, once we're gone,
  /// selectively restores each slot that still points at ForwardRay's port.
  Future<void> _spawnWatchdogMac(SystemProxySnapshot snapshot) async {
    _killWatchdog();
    final buf = StringBuffer()
      ..writeln('while kill -0 $pid 2>/dev/null; do sleep 1; done');

    for (final entry in snapshot.macServices.entries) {
      final q = _shQuote(entry.key);
      final b = entry.value;
      buf.writeln('touched=0');
      _appendWatchdogSlot(buf, q, '-getwebproxy', '-setwebproxy',
          '-setwebproxystate', b.web, snapshot.port);
      _appendWatchdogSlot(buf, q, '-getsecurewebproxy', '-setsecurewebproxy',
          '-setsecurewebproxystate', b.secureWeb, snapshot.port);
      _appendWatchdogSlot(
          buf,
          q,
          '-getsocksfirewallproxy',
          '-setsocksfirewallproxy',
          '-setsocksfirewallproxystate',
          b.socks,
          snapshot.port);
      final bypassQuoted = b.bypassDomains.isEmpty
          ? 'Empty'
          : b.bypassDomains.map(_shQuote).join(' ');
      buf.writeln(
          '[ "\$touched" = "1" ] && networksetup -setproxybypassdomains $q $bypassQuoted');
    }
    // Leave the snapshot for verified startup recovery after an abrupt exit.

    _watchdog = await Process.start(
      '/bin/sh',
      ['-c', buf.toString()],
      mode: ProcessStartMode.detached,
    );
  }

  static void _appendWatchdogSlot(
    StringBuffer buf,
    String quotedService,
    String getCmd,
    String setCmd,
    String stateCmd,
    ProxyEndpointState backup,
    int targetPort,
  ) {
    final original = backup.forRestore(targetPort);
    final restoreCmds = <String>[
      if (original.server.isNotEmpty && original.port > 0 && !backup.matchesForwardRay(targetPort))
        'networksetup $setCmd $quotedService ${_shQuote(original.server)} ${original.port}',
      'networksetup $stateCmd $quotedService ${original.enabled ? 'on' : 'off'}',
      'touched=1',
    ].join('; ');
    buf.writeln(
      'out=\$(networksetup $getCmd $quotedService 2>/dev/null); '
      'echo "\$out" | grep -Fxq "Enabled: Yes" && '
      'echo "\$out" | grep -Fxq "Server: 127.0.0.1" && '
      'echo "\$out" | grep -Fxq "Port: $targetPort" && '
      '{ $restoreCmds; }',
    );
  }

  Future<void> _spawnWatchdogWindows(SystemProxySnapshot snapshot) async {
    _killWatchdog();
    const settings =
        r"HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings";
    final targetServer = '127.0.0.1:${snapshot.port}';
    final backup = snapshot.windows;
    final origEnable = backup?.enabled ?? 0;
    final origServer = (backup?.server ?? '').replaceAll("'", "''");
    final origOverride = (backup?.override ?? '').replaceAll("'", "''");
    final backupFile = _paths.proxyBackupPath.replaceAll("'", "''");

    final script = 'while (Get-Process -Id $pid -ErrorAction SilentlyContinue) '
        '{ Start-Sleep -Seconds 1 }; '
        "\$cur = (Get-ItemProperty -Path '$settings' -ErrorAction SilentlyContinue); "
        "if (\$cur.ProxyEnable -eq 1 -and \$cur.ProxyServer -eq '$targetServer') { "
        "Set-ItemProperty -Path '$settings' -Name ProxyEnable -Value $origEnable; "
        "Set-ItemProperty -Path '$settings' -Name ProxyServer -Value '$origServer'; "
        "Set-ItemProperty -Path '$settings' -Name ProxyOverride -Value '$origOverride'; "
        "}; Remove-Item -Force -ErrorAction SilentlyContinue '$backupFile'";
    _watchdog = await Process.start(
      'powershell',
      ['-NoProfile', '-WindowStyle', 'Hidden', '-Command', script],
      mode: ProcessStartMode.detached,
    );
  }

  static String _shQuote(String s) => "'${s.replaceAll("'", r"'\''")}'";

  // --- Windows: WinINET registry + refresh ---

  Future<void> _windowsEnable(int port) async {
    final backup = _snapshot?.windows ?? _windowsReadBackup();
    final snapshot = SystemProxySnapshot(port: port, windows: backup);
    await _saveSnapshot(snapshot);
    _windowsSet('127.0.0.1:$port');
    _snapshot = snapshot;
    if (_spawnWatchdog) {
      await _spawnWatchdogWindows(snapshot);
    }
  }

  WindowsProxyBackup _windowsReadBackup() {
    try {
      final key = Registry.openPath(
        RegistryHive.currentUser,
        path: r'Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      );
      final enabled = key.getIntValue('ProxyEnable') ?? 0;
      final server = key.getStringValue('ProxyServer');
      final override = key.getStringValue('ProxyOverride');
      key.close();
      return WindowsProxyBackup(
        enabled: enabled,
        server: server,
        override: override,
      );
    } catch (_) {
      return const WindowsProxyBackup(enabled: 0, server: null, override: null);
    }
  }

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

  void _windowsRestoreSnapshot(SystemProxySnapshot snapshot) {
    final backup = snapshot.windows;
    if (backup == null) return;
    final key = Registry.openPath(
      RegistryHive.currentUser,
      path: r'Software\Microsoft\Windows\CurrentVersion\Internet Settings',
      desiredAccessRights: AccessRights.allAccess,
    );
    try {
      final curEnable = key.getIntValue('ProxyEnable') ?? 0;
      final curServer = key.getStringValue('ProxyServer') ?? '';
      if (curEnable != 1 || curServer != '127.0.0.1:${snapshot.port}') {
        return;
      }
      key.createValue(RegistryValue.int32('ProxyEnable', backup.enabled));
      if (backup.server != null) {
        key.createValue(RegistryValue.string('ProxyServer', backup.server!));
      } else {
        try {
          key.deleteValue('ProxyServer');
        } catch (_) {}
      }
      if (backup.override != null) {
        key.createValue(
            RegistryValue.string('ProxyOverride', backup.override!));
      } else {
        try {
          key.deleteValue('ProxyOverride');
        } catch (_) {}
      }
    } finally {
      key.close();
    }
    _windowsRefresh();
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

  // --- Snapshot persistence ---

  Future<void> _saveSnapshot(SystemProxySnapshot snapshot) async {
    final file = File(_paths.proxyBackupPath);
    final tmp = File('${_paths.proxyBackupPath}.tmp');
    await tmp.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
    await tmp.rename(file.path);
  }

  Future<SystemProxySnapshot?> _loadSnapshot() async {
    final file = File(_paths.proxyBackupPath);
    if (!file.existsSync()) return null;
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is Map<String, dynamic>) {
        return SystemProxySnapshot.fromJson(raw);
      }
    } catch (e) {
      l.w('system_proxy: corrupt proxy backup ignored: $e');
    }
    return null;
  }

  SystemProxySnapshot? _loadSnapshotSync() {
    final file = File(_paths.proxyBackupPath);
    if (!file.existsSync()) return null;
    try {
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is Map<String, dynamic>) {
        return SystemProxySnapshot.fromJson(raw);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _deleteSnapshot() async {
    try {
      final file = File(_paths.proxyBackupPath);
      if (file.existsSync()) await file.delete();
    } catch (_) {}
  }

  void _deleteSnapshotSync() {
    try {
      final file = File(_paths.proxyBackupPath);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }
}
