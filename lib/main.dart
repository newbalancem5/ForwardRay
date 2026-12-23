import 'dart:io';

import 'package:flutter/material.dart';
import 'package:l/l.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:window_manager/window_manager.dart';

import 'app/app.dart';
import 'core/di/injector.dart';
import 'core/network/ca_http_overrides.dart';
import 'core/storage/app_paths.dart';
import 'core/utils/file_logger.dart';
import 'core/utils/single_instance_guard.dart';
import 'features/connection/data/datasources/kill_switch_manager.dart';
import 'features/connection/data/datasources/singbox_process.dart';
import 'features/connection/data/datasources/system_events_service.dart';
import 'features/connection/data/datasources/system_proxy_manager.dart';
import 'features/connection/presentation/cubit/connection_cubit.dart';
import 'features/proxy/presentation/cubit/nodes_cubit.dart';
import 'features/settings/presentation/cubit/settings_cubit.dart';
import 'features/subscriptions/presentation/cubit/subscriptions_cubit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Trust the bundled Mozilla CA set so HTTPS works on Windows too.
  await CaHttpOverrides.install();

  await configureDependencies();

  // Prevent multiple instances BEFORE touching system proxy or stray sing-box
  // processes — otherwise a second launch would tear down the running tunnel.
  final singleInstance = getIt<SingleInstanceGuard>();
  if (!await singleInstance.acquire()) {
    exit(0);
  }

  FileLogger.attach(getIt<AppPaths>().file('app.log').path);
  l.i('app started');

  // Configure OS launch-at-startup integration.
  try {
    final pkg = await PackageInfo.fromPlatform();
    launchAtStartup.setup(
      appName: pkg.appName.isEmpty ? 'ForwardRay' : pkg.appName,
      appPath: Platform.resolvedExecutable,
    );
  } catch (e) {
    l.w('launch_at_startup setup failed: $e');
  }

  // Heal state left over from a previous hard exit (crash/force-quit/power
  // loss) before we do anything else: only restores proxy slots saved in our
  // backup file, and kills orphaned sing-box processes for our config path.
  final systemProxy = getIt<SystemProxyManager>();
  await systemProxy.restore();
  await getIt<KillSwitchManager>().restoreOnStartup();
  await getIt<SingBoxProcess>().killStray();
  _installProxyCleanupHandlers(systemProxy);

  // Cleanly disconnect on macOS Cmd+Q / OS logout / shutdown.
  getIt<SystemEventsService>().registerTerminateHandler(() async {
    await getIt<ConnectionCubit>().disconnect();
    await singleInstance.release();
  });

  // Load persisted state before the first frame (theme/locale depend on it).
  await getIt<SettingsCubit>().load();
  await getIt<NodesCubit>().load();
  await getIt<SubscriptionsCubit>().load();

  await windowManager.ensureInitialized();
  const windowOptions = WindowOptions(
    size: Size(1000, 700),
    minimumSize: Size(840, 580),
    center: true,
    title: 'ForwardRay',
    titleBarStyle: TitleBarStyle.normal,
  );
  await windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
    await windowManager.setPreventClose(true); // close hides to tray
  });

  // Core check + optional auto-connect.
  await getIt<ConnectionCubit>().init();

  runApp(const ForwardRayApp());
}

/// Best-effort revert of the system proxy if the process is killed by a signal
/// (e.g. `kill`, terminal Ctrl-C). SIGKILL and hard power loss can't be caught
/// — those are covered by [SystemProxyManager.restore] on the next launch.
void _installProxyCleanupHandlers(SystemProxyManager systemProxy) {
  final signals = <ProcessSignal>[
    ProcessSignal.sigint,
    if (!Platform.isWindows) ProcessSignal.sigterm,
  ];
  for (final sig in signals) {
    try {
      sig.watch().listen((_) {
        systemProxy.disableSync();
        getIt<SingBoxProcess>().stopSync();
        exit(0);
      });
    } catch (_) {
      // Some signals aren't watchable on every platform; ignore.
    }
  }
}
