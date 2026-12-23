import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves and owns the on-disk locations the app uses (config, cache, data
/// files, the installed core binary).
class AppPaths {
  AppPaths._(this.baseDir);

  factory AppPaths.fromDirectory(Directory baseDir) {
    _ensure(baseDir);
    final paths = AppPaths._(baseDir);
    _ensure(Directory(paths.cacheDir));
    _ensure(Directory(paths.binDir));
    return paths;
  }

  final Directory baseDir;

  static Future<AppPaths> init() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'forwardray'));
    return AppPaths.fromDirectory(dir);
  }

  static void _ensure(Directory d) {
    if (!d.existsSync()) d.createSync(recursive: true);
  }

  String get cacheDir => p.join(baseDir.path, 'cache');
  String get binDir => p.join(baseDir.path, 'bin');
  String get configPath => p.join(baseDir.path, 'config.json');
  String get logPath => p.join(baseDir.path, 'core.log');
  String get corePidPath => p.join(baseDir.path, 'core.pid');
  String get proxyBackupPath => p.join(baseDir.path, 'proxy_backup.json');
  String get instanceLockPath => p.join(baseDir.path, 'app.lock');
  String get instancePortPath => p.join(baseDir.path, 'instance.port');
  String get tunSupervisorScriptPath =>
      p.join(baseDir.path, Platform.isWindows ? 'tun_supervisor.ps1' : 'tun_supervisor.sh');
  String get tunStopFlagPath => p.join(baseDir.path, 'tun.stop');
  String get tunReloadFlagPath => p.join(baseDir.path, 'tun.reload');
  String get killSwitchStatePath => p.join(baseDir.path, 'killswitch.json');
  String get killSwitchPfConfPath => p.join(baseDir.path, 'killswitch_pf.conf');

  File file(String name) => File(p.join(baseDir.path, name));

  String get coreBinaryName => Platform.isWindows ? 'sing-box.exe' : 'sing-box';
  String get installedBinaryPath => p.join(binDir, coreBinaryName);
}
