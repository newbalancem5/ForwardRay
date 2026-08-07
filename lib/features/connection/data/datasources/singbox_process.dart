import 'dart:async';
import 'dart:io';

import 'package:l/l.dart';
import 'package:path/path.dart' as p;

import '../../../../core/storage/app_paths.dart';

/// Manages the lifecycle of the bundled/installed `sing-box` core process.
class SingBoxProcess {
  SingBoxProcess(this._paths);

  final AppPaths _paths;
  Process? _process;
  final _logController = StreamController<String>.broadcast();

  bool get isRunning => _process != null;
  Stream<String> get logs => _logController.stream;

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

  /// Starts the core. Returns null on success, or an error message.
  Future<String?> start() async {
    if (_process != null) return null;

    final binary = await resolveBinary();
    if (binary == null) return 'CORE_NOT_FOUND';

    final checkErr = await checkConfig(binary);
    if (checkErr != null) return 'CONFIG_INVALID:$checkErr';

    try {
      _process = await Process.start(
        binary,
        ['run', '-c', _paths.configPath],
        workingDirectory: _paths.cacheDir,
      );
    } catch (e) {
      return 'START_FAILED:$e';
    }

    l.i('core: started (pid ${_process!.pid}, $binary)');
    final log = File(_paths.logPath).openWrite(mode: FileMode.write);
    void pipe(Stream<List<int>> s) =>
        s.transform(const SystemEncoding().decoder).listen((data) {
          log.write(data);
          _logController.add(data);
          // Mirror problems into the app log so they aren't buried in
          // core.log, which nobody opens.
          for (final line in data.split('\n')) {
            if (line.contains('FATAL') || line.contains('ERROR')) {
              l.e('core: ${line.replaceAll(RegExp('\x1B\\[[0-9;]*m'), '').trim()}');
            }
          }
        });
    pipe(_process!.stdout);
    pipe(_process!.stderr);
    _process!.exitCode.then((code) {
      log.close();
      l.i('core: exited with code $code');
      _logController.add('\n[core exited: $code]\n');
      _process = null;
    });
    return null;
  }

  Future<void> stop() async {
    final proc = _process;
    _process = null;
    if (proc == null) return;
    proc.kill(ProcessSignal.sigterm);
    await Future.any([
      proc.exitCode,
      Future.delayed(const Duration(seconds: 3)),
    ]);
    proc.kill(ProcessSignal.sigkill);
  }

  /// Immediate kill for signal handlers, where awaiting is not an option.
  void stopSync() {
    _process?.kill(ProcessSignal.sigkill);
    _process = null;
  }

  /// Kills any sing-box left over from a previous run of this app — the app
  /// can die without cleanup (crash, `flutter run` quit), and an orphaned
  /// core keeps the local port busy and silently routes stale config.
  /// Matches by our config path so other sing-box instances are untouched.
  Future<void> killStray() async {
    try {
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
        await Process.run('pkill', ['-f', _paths.configPath]);
      }
    } catch (_) {
      // best effort
    }
  }

  void dispose() => _logController.close();
}
