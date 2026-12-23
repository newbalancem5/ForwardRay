import 'dart:async';
import 'dart:io';

import 'package:l/l.dart';
import 'package:path/path.dart' as p;

import '../../../../core/storage/app_paths.dart';
import '../../../../core/utils/file_logger.dart';
import 'kill_switch_manager.dart';

/// Manages the lifecycle of the bundled/installed `sing-box` core process,
/// supporting both unprivileged (System Proxy) and elevated (TUN) execution.
class SingBoxProcess {
  SingBoxProcess(this._paths);

  final AppPaths _paths;
  Process? _process;
  int? _privilegedPid;
  bool _privilegedMode = false;
  bool _stopping = false;
  Timer? _privilegedWatcher;
  int _lastLogOffset = 0;

  final _logController = StreamController<String>.broadcast();
  final _unexpectedExitController = StreamController<int>.broadcast();

  bool get isRunning => _process != null || _privilegedPid != null;
  bool get isPrivileged => _privilegedMode;
  Stream<String> get logs => _logController.stream;

  /// Emits the exit code whenever the core terminates without [stop] /
  /// [stopSync] being called.
  Stream<int> get unexpectedExits => _unexpectedExitController.stream;

  String get _supervisorPidPath => '${_paths.corePidPath}.supervisor';

  /// Finds a usable sing-box binary, in order:
  /// 1) bundled with the app (shipped next to the executable / in the .app),
  /// 2) a copy downloaded into the app data dir,
  /// 3) `sing-box` on PATH (handy during development).
  Future<String?> resolveBinary() async {
    final bundled = _bundledBinary();
    if (bundled != null) return bundled;

    final installed = File(_paths.installedBinaryPath);
    if (installed.existsSync()) return installed.path;

    try {
      final which = Platform.isWindows ? 'where' : 'which';
      final res = await Process.run(which, ['sing-box']);
      if (res.exitCode == 0) {
        final path = (res.stdout as String).trim().split('\n').first.trim();
        if (path.isNotEmpty) return path;
      }
    } catch (_) {}
    return null;
  }

  /// Looks for a core shipped inside the release build.
  String? _bundledBinary() {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final name = _paths.coreBinaryName;
    final candidates = [
      p.join(exeDir, name), // Windows: next to .exe · macOS: Contents/MacOS
      p.join(exeDir, '..', 'Resources', name), // macOS .app bundle Resources
    ];
    for (final c in candidates) {
      final f = File(c);
      if (f.existsSync()) return f.absolute.path;
    }
    return null;
  }

  Future<void> installBinary(String sourcePath) async {
    final dir = Directory(_paths.binDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final dest = await File(sourcePath).copy(_paths.installedBinaryPath);
    if (!Platform.isWindows) {
      await Process.run('chmod', ['755', dest.path]);
    }
  }

  /// Validates the written config. Returns null on success, else the error text.
  Future<String?> checkConfig(String binary) async {
    final res = await Process.run(
      binary,
      ['check', '-c', _paths.configPath],
      workingDirectory: _paths.cacheDir,
    );
    if (res.exitCode == 0) return null;
    final err = res.stderr as String;
    return err.isNotEmpty ? err : res.stdout as String;
  }

  /// Starts the core. Returns null on success, or an error code/message.
  ///
  /// When [privileged] is true (TUN mode), starts via an elevated supervisor
  /// script on macOS (`osascript`) or Windows (UAC `RunAs`) so subsequent
  /// reloads and clean disconnect do not re-prompt for administrator
  /// credentials.
  Future<String?> start({
    bool privileged = false,
    String? killSwitchPfConfPath,
    List<String> killSwitchServerIps = const [],
    int? killSwitchServerPort,
    bool killSwitchBypassLan = true,
  }) async {
    if (isRunning) return null;

    final binary = await resolveBinary();
    if (binary == null) return 'CORE_NOT_FOUND';

    final checkErr = await checkConfig(binary);
    if (checkErr != null) return 'CONFIG_INVALID:$checkErr';

    if (privileged) {
      return _startPrivileged(
        binary,
        killSwitchPfConfPath: killSwitchPfConfPath,
        killSwitchServerIps: killSwitchServerIps,
        killSwitchServerPort: killSwitchServerPort,
        killSwitchBypassLan: killSwitchBypassLan,
      );
    }

    return _startDirect(binary);
  }

  Future<String?> _startDirect(String binary) async {
    _stopping = false;
    _privilegedMode = false;
    final Process proc;
    try {
      proc = await Process.start(
        binary,
        ['run', '-c', _paths.configPath],
        workingDirectory: _paths.cacheDir,
      );
    } catch (e) {
      return 'START_FAILED:$e';
    }
    _process = proc;
    _writePidFile(proc.pid);

    l.i('core: started (pid ${proc.pid}, $binary)');
    FileLogger.rotateIfNeeded(_paths.logPath);
    final log = File(_paths.logPath).openWrite(mode: FileMode.write);
    void pipe(Stream<List<int>> s) =>
        s.transform(const SystemEncoding().decoder).listen((data) {
          log.write(data);
          if (!_logController.isClosed) _logController.add(data);
          for (final line in data.split('\n')) {
            if (line.contains('FATAL') || line.contains('ERROR')) {
              l.e('core: ${line.replaceAll(RegExp('\x1B\\[[0-9;]*m'), '').trim()}');
            }
          }
        }, onError: (_) {});
    pipe(proc.stdout);
    pipe(proc.stderr);
    proc.exitCode.then((code) async {
      try {
        await log.flush();
        await log.close();
      } catch (_) {}
      final isCurrent = identical(_process, proc);
      if (isCurrent) {
        _process = null;
        _deletePidFile();
      }
      final wasStopping = _stopping;
      l.i('core: exited with code $code (expected=$wasStopping)');
      if (!_logController.isClosed) {
        _logController.add('\n[core exited: $code]\n');
      }
      if (isCurrent && !wasStopping && !_unexpectedExitController.isClosed) {
        _unexpectedExitController.add(code);
      }
    });
    return null;
  }

  // --- Privileged TUN supervisor (macOS / Windows) ---

  Future<bool> _isSupervisorAlive() async {
    final f = File(_supervisorPidPath);
    if (!f.existsSync()) return false;
    final supPid = int.tryParse(f.readAsStringSync().trim());
    if (supPid == null || supPid <= 0) return false;
    return _isPidAlive(supPid);
  }

  Future<bool> _isPidAlive(int targetPid) async {
    try {
      if (Platform.isWindows) {
        final res = await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          'if (Get-Process -Id $targetPid -ErrorAction SilentlyContinue) { exit 0 } else { exit 1 }',
        ]);
        return res.exitCode == 0;
      }
      final res = await Process.run('ps', ['-p', '$targetPid', '-o', 'pid=']);
      return res.exitCode == 0 && (res.stdout as String).trim().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<String?> _startPrivileged(
    String binary, {
    String? killSwitchPfConfPath,
    List<String> killSwitchServerIps = const [],
    int? killSwitchServerPort,
    bool killSwitchBypassLan = true,
  }) async {
    _stopping = false;
    _privilegedMode = true;
    _deleteFileSafe(_paths.tunStopFlagPath);

    // If our elevated supervisor is already alive (e.g. during server/rule
    // reconnect or auto-reconnect), reload sing-box without re-prompting!
    if (await _isSupervisorAlive()) {
      l.i('core: reloading privileged sing-box via active TUN supervisor');
      _deletePidFile();
      _lastLogOffset = _currentLogLength();
      File(_paths.tunReloadFlagPath).writeAsStringSync('1', flush: true);
      final newPid = await _waitForPidFile();
      if (newPid != null) {
        _privilegedPid = newPid;
        _startPrivilegedWatcher(newPid);
        l.i('core: privileged TUN reloaded (pid $newPid)');
        return null;
      }
      // Fall through to fresh launch if supervisor did not respond.
      await _stopPrivilegedSupervisor();
    }

    _deletePidFile();
    _deleteFileSafe(_paths.tunReloadFlagPath);
    try {
      File(_paths.logPath).writeAsStringSync('', flush: true);
    } catch (_) {}
    _lastLogOffset = 0;

    if (Platform.isMacOS) {
      final err = await _launchMacSupervisor(
        binary,
        killSwitchPfConfPath: killSwitchPfConfPath,
      );
      if (err != null) {
        _privilegedMode = false;
        return err;
      }
    } else if (Platform.isWindows) {
      final err = await _launchWindowsSupervisor(
        binary,
        killSwitchServerIps: killSwitchServerIps,
        killSwitchServerPort: killSwitchServerPort,
        killSwitchBypassLan: killSwitchBypassLan,
      );
      if (err != null) {
        _privilegedMode = false;
        return err;
      }
    } else {
      _privilegedMode = false;
      return 'START_FAILED:TUN mode is only supported on macOS and Windows';
    }

    final startedPid = await _waitForPidFile();
    if (startedPid == null) {
      _privilegedMode = false;
      await _stopPrivilegedSupervisor();
      return 'START_FAILED:Privileged sing-box failed to start';
    }

    _privilegedPid = startedPid;
    _startPrivilegedWatcher(startedPid);
    l.i('core: started privileged TUN (pid $startedPid, $binary)');
    return null;
  }

  Future<String?> _launchMacSupervisor(
    String binary, {
    String? killSwitchPfConfPath,
  }) async {
    final script = _buildMacSupervisorScript(
      binary: binary,
      configPath: _paths.configPath,
      logPath: _paths.logPath,
      cacheDir: _paths.cacheDir,
      pidPath: _paths.corePidPath,
      supervisorPidPath: _supervisorPidPath,
      stopFlagPath: _paths.tunStopFlagPath,
      reloadFlagPath: _paths.tunReloadFlagPath,
      appPid: pid,
      pfAnchor: KillSwitchManager.macPfAnchor,
      pfConfPath: killSwitchPfConfPath ?? '',
    );
    final scriptFile = File(_paths.tunSupervisorScriptPath);
    await scriptFile.writeAsString(script, flush: true);
    await Process.run('chmod', ['700', scriptFile.path]);

    // Launch supervisor detached inside the elevated shell so osascript
    // returns immediately after administrator authentication succeeds.
    final cmd =
        'nohup /bin/sh ${_shQuote(scriptFile.path)} >/dev/null 2>&1 &';
    final escapedApple = cmd.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    final res = await Process.run('osascript', [
      '-e',
      'do shell script "$escapedApple" with administrator privileges',
    ]);
    if (res.exitCode != 0) {
      final stderr = (res.stderr as String).trim();
      if (stderr.contains('-128') ||
          stderr.toLowerCase().contains('user canceled') ||
          stderr.toLowerCase().contains('cancelled')) {
        return 'ELEVATION_CANCELLED';
      }
      return 'START_FAILED:$stderr';
    }
    return null;
  }

  static String _buildMacSupervisorScript({
    required String binary,
    required String configPath,
    required String logPath,
    required String cacheDir,
    required String pidPath,
    required String supervisorPidPath,
    required String stopFlagPath,
    required String reloadFlagPath,
    required int appPid,
    required String pfAnchor,
    required String pfConfPath,
  }) {
    final qBin = _shQuote(binary);
    final qCfg = _shQuote(configPath);
    final qLog = _shQuote(logPath);
    final qCache = _shQuote(cacheDir);
    final qPid = _shQuote(pidPath);
    final qSup = _shQuote(supervisorPidPath);
    final qStop = _shQuote(stopFlagPath);
    final qReload = _shQuote(reloadFlagPath);
    final qAnchor = _shQuote(pfAnchor);
    final qPf = _shQuote(pfConfPath);

    return '''
#!/bin/sh
echo \$\$ > $qSup
CORE_PID=""

apply_killswitch() {
  if [ -n $qPf ] && [ -f $qPf ]; then
    pfctl -E >/dev/null 2>&1 || true
    pfctl -a $qAnchor -f $qPf >/dev/null 2>&1 || true
  else
    pfctl -a $qAnchor -F all >/dev/null 2>&1 || true
  fi
}

disarm_killswitch() {
  pfctl -a $qAnchor -F all >/dev/null 2>&1 || true
}

stop_core() {
  if [ -n "\$CORE_PID" ] && kill -0 "\$CORE_PID" 2>/dev/null; then
    kill -TERM "\$CORE_PID" 2>/dev/null || true
    i=0
    while [ \$i -lt 30 ] && kill -0 "\$CORE_PID" 2>/dev/null; do
      sleep 0.1
      i=\$((i + 1))
    done
    if kill -0 "\$CORE_PID" 2>/dev/null; then
      kill -KILL "\$CORE_PID" 2>/dev/null || true
    fi
  fi
  CORE_PID=""
  rm -f $qPid
}

start_core() {
  cd $qCache || exit 1
  $qBin run -c $qCfg >> $qLog 2>&1 &
  CORE_PID=\$!
  echo "\$CORE_PID" > $qPid
}

apply_killswitch
start_core

while true; do
  if [ -f $qStop ]; then
    rm -f $qStop
    stop_core
    disarm_killswitch
    rm -f $qSup
    exit 0
  fi

  if ! kill -0 $appPid 2>/dev/null; then
    stop_core
    disarm_killswitch
    rm -f $qSup
    exit 0
  fi

  if [ -f $qReload ]; then
    rm -f $qReload
    stop_core
    apply_killswitch
    start_core
  fi

  if [ -n "\$CORE_PID" ] && ! kill -0 "\$CORE_PID" 2>/dev/null; then
    CORE_PID=""
    rm -f $qPid
    # If Kill Switch is armed, keep supervisor alive with firewall active
    # while ForwardRay auto-reconnects (via reload) or disconnects (via stop).
    if [ ! -f $qPf ]; then
      rm -f $qSup
      exit 0
    fi
  fi

  sleep 0.3
done
''';
  }

  Future<String?> _launchWindowsSupervisor(
    String binary, {
    List<String> killSwitchServerIps = const [],
    int? killSwitchServerPort,
    bool killSwitchBypassLan = true,
  }) async {
    final ipsArray = killSwitchServerIps.map((ip) => "'$ip'").join(',');
    final ksEnabled = killSwitchServerPort != null && killSwitchServerIps.isNotEmpty;
    final script = '''
\$ErrorActionPreference = 'SilentlyContinue'
\$PID | Set-Content -Path '${_psQuote(_supervisorPidPath)}'
\$core = \$null
\$ksGroup = '${KillSwitchManager.windowsFirewallGroup}'

function Apply-KillSwitch {
  Remove-NetFirewallRule -Group \$ksGroup -ErrorAction SilentlyContinue
  if (${ksEnabled ? r'$true' : r'$false'}) {
    New-NetFirewallRule -DisplayName 'ForwardRay KS Loopback' -Group \$ksGroup -Direction Outbound -Action Allow -RemoteAddress 127.0.0.0/8,::1 | Out-Null
    ${killSwitchBypassLan ? "New-NetFirewallRule -DisplayName 'ForwardRay KS LAN' -Group \$ksGroup -Direction Outbound -Action Allow -RemoteAddress 10.0.0.0/8,172.16.0.0/12,192.168.0.0/16 | Out-Null" : ''}
    foreach (\$ip in @($ipsArray)) {
      New-NetFirewallRule -DisplayName "ForwardRay KS Server \$ip" -Group \$ksGroup -Direction Outbound -Action Allow -Protocol TCP -RemoteAddress \$ip -RemotePort ${killSwitchServerPort ?? 443} | Out-Null
      New-NetFirewallRule -DisplayName "ForwardRay KS Server UDP \$ip" -Group \$ksGroup -Direction Outbound -Action Allow -Protocol UDP -RemoteAddress \$ip -RemotePort ${killSwitchServerPort ?? 443} | Out-Null
    }
    New-NetFirewallRule -DisplayName 'ForwardRay KS Block' -Group \$ksGroup -Direction Outbound -Action Block | Out-Null
  }
}

function Disarm-KillSwitch {
  Remove-NetFirewallRule -Group \$ksGroup -ErrorAction SilentlyContinue
}

function Start-Core {
  \$script:core = Start-Process -FilePath '${_psQuote(binary)}' -ArgumentList @('run','-c','${_psQuote(_paths.configPath)}') -WorkingDirectory '${_psQuote(_paths.cacheDir)}' -RedirectStandardOutput '${_psQuote(_paths.logPath)}' -RedirectStandardError '${_psQuote('${_paths.logPath}.err')}' -WindowStyle Hidden -PassThru
  \$script:core.Id | Set-Content -Path '${_psQuote(_paths.corePidPath)}'
}

function Stop-Core {
  if (\$script:core -and -not \$script:core.HasExited) {
    Stop-Process -Id \$script:core.Id -Force -ErrorAction SilentlyContinue
  }
  \$script:core = \$null
  Remove-Item -Force -ErrorAction SilentlyContinue '${_psQuote(_paths.corePidPath)}'
}

Apply-KillSwitch
Start-Core

while (\$true) {
  if (Test-Path '${_psQuote(_paths.tunStopFlagPath)}') {
    Remove-Item -Force -ErrorAction SilentlyContinue '${_psQuote(_paths.tunStopFlagPath)}'
    Stop-Core
    Disarm-KillSwitch
    Remove-Item -Force -ErrorAction SilentlyContinue '${_psQuote(_supervisorPidPath)}'
    exit 0
  }
  if (-not (Get-Process -Id $pid -ErrorAction SilentlyContinue)) {
    Stop-Core
    Disarm-KillSwitch
    Remove-Item -Force -ErrorAction SilentlyContinue '${_psQuote(_supervisorPidPath)}'
    exit 0
  }
  if (Test-Path '${_psQuote(_paths.tunReloadFlagPath)}') {
    Remove-Item -Force -ErrorAction SilentlyContinue '${_psQuote(_paths.tunReloadFlagPath)}'
    Stop-Core
    Apply-KillSwitch
    Start-Core
  }
  if (\$script:core -and \$script:core.HasExited) {
    Stop-Core
    if (-not ${ksEnabled ? r'$true' : r'$false'}) {
      Remove-Item -Force -ErrorAction SilentlyContinue '${_psQuote(_supervisorPidPath)}'
      exit 0
    }
  }
  Start-Sleep -Milliseconds 300
}
''';
    final scriptFile = File(_paths.tunSupervisorScriptPath);
    await scriptFile.writeAsString(script, flush: true);

    final res = await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      "Start-Process powershell -Verb RunAs -WindowStyle Hidden -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','${_psQuote(scriptFile.path)}'",
    ]);
    if (res.exitCode != 0) {
      final err = (res.stderr as String).trim();
      if (err.toLowerCase().contains('canceled') ||
          err.toLowerCase().contains('cancelled')) {
        return 'ELEVATION_CANCELLED';
      }
      return 'START_FAILED:$err';
    }
    return null;
  }

  Future<int?> _waitForPidFile() async {
    final f = File(_paths.corePidPath);
    for (var i = 0; i < 30; i++) {
      if (f.existsSync()) {
        final raw = f.readAsStringSync().trim();
        final parsed = int.tryParse(raw);
        if (parsed != null && parsed > 0) return parsed;
      }
      await Future.delayed(const Duration(milliseconds: 150));
    }
    return null;
  }

  void _startPrivilegedWatcher(int targetPid) {
    _privilegedWatcher?.cancel();
    _privilegedWatcher = Timer.periodic(const Duration(seconds: 1), (_) async {
      _tailCoreLog();
      if (_stopping || _privilegedPid != targetPid) return;
      final alive = await _isPidAlive(targetPid);
      if (!alive && _privilegedPid == targetPid && !_stopping) {
        _privilegedWatcher?.cancel();
        _privilegedWatcher = null;
        _privilegedPid = null;
        l.e('core: privileged sing-box (pid $targetPid) exited unexpectedly');
        if (!_unexpectedExitController.isClosed) {
          _unexpectedExitController.add(-1);
        }
      }
    });
  }

  int _currentLogLength() {
    final f = File(_paths.logPath);
    return f.existsSync() ? f.lengthSync() : 0;
  }

  void _tailCoreLog() {
    try {
      final f = File(_paths.logPath);
      if (!f.existsSync()) return;
      final len = f.lengthSync();
      if (len <= _lastLogOffset) return;
      final raf = f.openSync();
      try {
        raf.setPositionSync(_lastLogOffset);
        final bytes = raf.readSync(len - _lastLogOffset);
        _lastLogOffset = len;
        final chunk = const SystemEncoding().decode(bytes);
        if (!_logController.isClosed) _logController.add(chunk);
      } finally {
        raf.closeSync();
      }
    } catch (_) {}
  }

  Future<void> stop({bool keepSupervisorAlive = false}) async {
    _stopping = true;
    _privilegedWatcher?.cancel();
    _privilegedWatcher = null;

    if (_privilegedMode) {
      _privilegedPid = null;
      if (!keepSupervisorAlive) {
        await _stopPrivilegedSupervisor();
        _privilegedMode = false;
      }
      return;
    }

    final proc = _process;
    _process = null;
    if (proc == null) {
      _deletePidFile();
      return;
    }
    proc.kill(ProcessSignal.sigterm);
    var exited = false;
    await Future.any([
      proc.exitCode.then((_) => exited = true),
      Future.delayed(const Duration(seconds: 3)),
    ]);
    if (!exited) {
      l.w('core: did not exit after SIGTERM, sending SIGKILL');
      proc.kill(ProcessSignal.sigkill);
    }
    _deletePidFile();
  }

  Future<void> _stopPrivilegedSupervisor() async {
    if (!await _isSupervisorAlive()) {
      _deletePidFile();
      _deleteFileSafe(_supervisorPidPath);
      return;
    }
    try {
      File(_paths.tunStopFlagPath).writeAsStringSync('1', flush: true);
    } catch (_) {}
    for (var i = 0; i < 40; i++) {
      if (!await _isSupervisorAlive()) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    _deletePidFile();
    _deleteFileSafe(_supervisorPidPath);
    _deleteFileSafe(_paths.tunStopFlagPath);
    _deleteFileSafe(_paths.tunReloadFlagPath);
  }

  /// Immediate kill for signal handlers, where awaiting is not an option.
  void stopSync() {
    _stopping = true;
    _privilegedWatcher?.cancel();
    _privilegedWatcher = null;
    if (_privilegedMode) {
      try {
        File(_paths.tunStopFlagPath).writeAsStringSync('1', flush: true);
      } catch (_) {}
      _privilegedPid = null;
      _privilegedMode = false;
      return;
    }
    _process?.kill(ProcessSignal.sigkill);
    _process = null;
    _deletePidFile();
  }

  /// Kills any sing-box left over from a previous run of this app.
  Future<void> killStray() async {
    try {
      // Signal any stray elevated supervisor first.
      if (File(_supervisorPidPath).existsSync()) {
        await _stopPrivilegedSupervisor();
      }

      final pidFile = File(_paths.corePidPath);
      if (pidFile.existsSync()) {
        final raw = pidFile.readAsStringSync().trim();
        final oldPid = int.tryParse(raw);
        if (oldPid != null && oldPid > 0) {
          await _killIfSingBox(oldPid);
        }
        _deletePidFile();
      }

      if (Platform.isWindows) {
        final path = _paths.configPath.replaceAll("'", "''");
        await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          "Get-CimInstance Win32_Process -Filter \"Name='sing-box.exe'\" | "
              "Where-Object { \$_.CommandLine -like '*$path*' } | "
              'ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }',
        ]);
      } else {
        final escaped = RegExp.escape(_paths.configPath);
        await Process.run('pkill', ['-f', escaped]);
      }
    } catch (_) {
      // best effort
    }
  }

  Future<void> _killIfSingBox(int targetPid) async {
    if (Platform.isWindows) {
      await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        "\$p = Get-Process -Id $targetPid -ErrorAction SilentlyContinue; "
            "if (\$p -and \$p.ProcessName -like '*sing-box*') { "
            'Stop-Process -Id $targetPid -Force }',
      ]);
    } else {
      final res = await Process.run('ps', ['-p', '$targetPid', '-o', 'args=']);
      if (res.exitCode == 0) {
        final args = (res.stdout as String).trim();
        if (args.contains('sing-box') && args.contains(_paths.configPath)) {
          Process.killPid(targetPid, ProcessSignal.sigkill);
        }
      }
    }
  }

  void _writePidFile(int procPid) {
    try {
      File(_paths.corePidPath).writeAsStringSync('$procPid', flush: true);
    } catch (_) {}
  }

  void _deletePidFile() => _deleteFileSafe(_paths.corePidPath);

  void _deleteFileSafe(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  static String _shQuote(String s) => "'${s.replaceAll("'", r"'\''")}'";
  static String _psQuote(String s) => s.replaceAll("'", "''");

  void dispose() {
    _privilegedWatcher?.cancel();
    _logController.close();
    _unexpectedExitController.close();
  }
}
