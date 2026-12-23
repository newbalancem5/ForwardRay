import 'dart:async';

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forwardray/app/app_shell.dart';
import 'package:forwardray/features/subscriptions/presentation/cubit/subscriptions_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/core/theme/app_theme.dart';
import 'package:forwardray/features/connection/data/datasources/external_address.dart';
import 'package:forwardray/features/connection/domain/entities/connection_status.dart';
import 'package:forwardray/features/connection/domain/entities/traffic.dart';
import 'package:forwardray/features/connection/domain/repositories/connection_repository.dart';
import 'package:forwardray/features/connection/domain/usecases/connect.dart';
import 'package:forwardray/features/connection/domain/usecases/connection_health.dart';
import 'package:forwardray/features/connection/domain/usecases/core_status.dart';
import 'package:forwardray/features/connection/domain/usecases/disconnect.dart';
import 'package:forwardray/features/connection/domain/usecases/get_totals.dart';
import 'package:forwardray/features/connection/domain/usecases/watch_traffic.dart';
import 'package:forwardray/features/connection/presentation/cubit/connection_cubit.dart';
import 'package:forwardray/features/connection/presentation/pages/home_page.dart';
import 'package:forwardray/features/connection/presentation/widgets/animated_power_button.dart';
import 'package:forwardray/features/connection/presentation/widgets/session_address.dart';
import 'package:forwardray/features/proxy/domain/entities/proxy_node.dart';
import 'package:forwardray/features/proxy/presentation/cubit/nodes_cubit.dart';
import 'package:forwardray/features/settings/domain/entities/app_settings.dart';
import 'package:forwardray/features/settings/presentation/cubit/settings_cubit.dart';
import 'package:forwardray/l10n/app_localizations.dart';

class _Subscriptions extends Cubit<SubscriptionsState>
    implements SubscriptionsCubit {
  _Subscriptions() : super(const SubscriptionsState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Settings extends Cubit<SettingsState> implements SettingsCubit {
  _Settings()
    : super(
        const SettingsState(
          AppSettings(
            perAppMode: PerAppMode.include,
            perAppApps: [
              '/Applications/Antigravity.app',
              '/Applications/Telegram.app',
            ],
          ),
        ),
      );
  @override
  AppSettings get settings => state.settings;
  @override
  Future<String?> appIcon(String entry) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Nodes extends Cubit<NodesState> implements NodesCubit {
  _Nodes()
    : super(
        const NodesState(
          nodes: [
            ProxyNode(
              id: 'id',
              name: 'antigravity',
              protocol: ProxyProtocol.vless,
              server: 'example.org',
              port: 443,
            ),
          ],
          latencies: {'id': 38},
        ),
      );
  @override
  ProxyNode get selectedNode => state.nodes.first;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Core extends Fake implements ConnectionRepository {
  final exits = StreamController<int>(onCancel: () async {});
  @override
  Stream<int> watchUnexpectedExit() => exits.stream;
  final samples = StreamController<TrafficSample>.broadcast();
  int starts = 0, stops = 0;
  Completer<void>? starting, stopping;
  bool fail = false;
  @override
  Future<void> connect(ProxyNode node, AppSettings settings) async {
    starts++;
    await starting?.future;
    if (fail) throw Exception('offline');
  }

  @override
  Future<void> disconnect({bool preserveKillSwitch = false}) async {
    stops++;
    await stopping?.future;
  }

  @override
  bool get isKillSwitchActive => false;

  @override
  Stream<TrafficSample> watchTraffic() => samples.stream;
  @override
  Future<TrafficTotals> getTotals() async => const TrafficTotals(1024, 2048);
  @override
  Future<bool> isCoreInstalled() async => true;
}

class _Address extends AddressLookup {
  @override
  Future<ExternalAddress> check(int port, String language) async {
    expect(port, 2080);
    return const ExternalAddress('2001:db8::100', 'Sweden', 'SE');
  }
}

class _Fixture {
  final _Core core = _Core();
  final settings = _Settings();
  final subscriptions = _Subscriptions();
  final nodes = _Nodes();
  late final connection = ConnectionCubit(
    connect: Connect(core),
    watchUnexpectedExit: WatchUnexpectedExit(core),
    reconnectDelays: const [Duration(seconds: 10)],
    disconnect: Disconnect(core),
    watchTraffic: WatchTraffic(core),
    getTotals: GetTotals(core),
    isCoreInstalled: IsCoreInstalled(core),
    installCore: InstallCore(core),
    downloadCore: DownloadCore(core),
    settingsCubit: settings,
    nodesCubit: nodes,
  );

  Widget app({
    bool compact = false,
    bool dark = false,
    bool quiet = false,
    String locale = 'ru',
    Widget? content,
  }) => MultiBlocProvider(
    providers: [
      BlocProvider<SubscriptionsCubit>.value(value: subscriptions),
      BlocProvider<SettingsCubit>.value(value: settings),
      BlocProvider<NodesCubit>.value(value: nodes),
      BlocProvider<ConnectionCubit>.value(value: connection),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      locale: Locale(locale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: quiet),
            child:
                content ??
                HomePage(compact: compact, onCompact: () {}, onRoutes: () {}),
          ),
        ),
      ),
    ),
  );

  Future<void> dispose() async {
    await Future.wait([
      settings.close(),
      subscriptions.close(),
      nodes.close(),
      core.samples.close(),
      core.exits.close(),
      connection.close(),
    ]);
  }
}

void main() {
  testWidgets('reconnect countdown updates and the button can cancel it', (
    tester,
  ) async {
    final f = _Fixture();
    await f.connection.checkCore();
    await f.connection.connect();
    await tester.pumpWidget(f.app(compact: true, locale: 'en'));
    await tester.pumpAndSettle();
    f.core.exits.add(1);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('in 9s'), findsOneWidget);
    expect(find.text('Check IP'), findsNothing);
    await tester.tap(find.byType(AnimatedPowerButton));
    await tester.pumpAndSettle();
    expect(find.text('Disconnected'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    expect(f.core.starts, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await f.dispose();
  });

  testWidgets('macOS never creates or updates a menu bar item', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final messenger = tester.binding.defaultBinaryMessenger;
    const tray = MethodChannel('tray_manager');
    final calls = <String>[];
    messenger.setMockMethodCallHandler(tray, (call) async {
      calls.add(call.method);
      return true;
    });
    final f = _Fixture();
    try {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 668);
      await f.connection.checkCore();
      await tester.pumpWidget(f.app(content: const AppShell()));
      await tester.pumpAndSettle();
      await f.connection.connect();
      await tester.pump(const Duration(seconds: 3));
      await f.connection.disconnect();
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(tray, null);
      tester.view.resetDevicePixelRatio();
      tester.view.resetPhysicalSize();
      await tester.pumpWidget(const SizedBox.shrink());
      await f.dispose();
    }
  });

  testWidgets(
    'tray follows session and compact mode restores window on routing',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 668);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final messenger = tester.binding.defaultBinaryMessenger;
      const window = MethodChannel('window_manager');
      const tray = MethodChannel('tray_manager');
      const bounds = {'x': 25.0, 'y': 35.0, 'width': 1000.0, 'height': 700.0};
      final changes = <Map>[];
      final icons = <String>[];
      messenger.setMockMethodCallHandler(window, (call) async {
        if (call.method == 'getBounds') return bounds;
        if (call.method == 'setBounds') changes.add(call.arguments as Map);
        return false;
      });
      messenger.setMockMethodCallHandler(tray, (call) async {
        if (call.method == 'setIcon') {
          icons.add(call.arguments['iconPath'] as String);
        }
        return true;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(window, null);
        messenger.setMockMethodCallHandler(tray, null);
      });
      final f = _Fixture();
      await f.connection.checkCore();
      await tester.pumpWidget(f.app(content: const AppShell()));
      await tester.pumpAndSettle();
      expect(icons.last, contains('tray.'));
      f.core.starting = Completer();
      await tester.tap(find.byType(AnimatedPowerButton));
      await tester.pump();
      expect(icons.last, contains('tray_busy.'));
      f.core.starting!.complete();
      await tester.pumpAndSettle();
      expect(icons.last, contains('tray_online.'));
      await tester.tap(find.byTooltip('Компактное окно'));
      await tester.pumpAndSettle();
      expect(changes.single['width'], 432);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.text('Подключено'), findsOneWidget);
      await tester.tap(find.textContaining('· 2'));
      await tester.pumpAndSettle();
      for (final entry in bounds.entries) {
        expect(changes.last[entry.key], entry.value);
      }
      expect(
        tester
            .widget<NavigationRail>(find.byType(NavigationRail))
            .selectedIndex,
        3,
      );
      await f.connection.disconnect();
      await tester.pumpAndSettle();
      expect(icons.last, contains('tray.'));
      await tester.pumpWidget(const SizedBox.shrink());
      await f.dispose();
    },
  );

  test(
    'toggle locks, reconnects coalesce and quit during a start drains it',
    () async {
      final f = _Fixture();
      final c = f.connection;
      final statuses = <ConnectionStatus>[];
      c.stream.listen((s) => statuses.add(s.status));
      f.core.starting = Completer();
      final pending = c.toggle();
      await c.toggle();
      expect(c.state.status, ConnectionStatus.connecting);
      expect(f.core.starts, 1);
      f.core.starting!.complete();
      await pending;
      expect(c.state.status, ConnectionStatus.connected);
      f.core.stopping = Completer();
      final restart = c.reconnectIfActive();
      c.reconnectIfActive();
      await Future<void>.delayed(Duration.zero);
      expect(c.state.status, ConnectionStatus.reconnecting);
      f.core.stopping!.complete();
      await restart;
      expect(f.core.starts, 2);
      expect(f.core.stops, 1);
      await c.disconnect();
      f.core.starting = Completer();
      final last = c.connect();
      final quit = c.disconnect();
      f.core.starting!.complete();
      await Future.wait([last, quit]);
      expect(c.state.status, ConnectionStatus.disconnected);
      expect(c.state.activePort, isNull);
      expect(f.core.stops, 3);
      await f.dispose();
      expect(
        statuses.where((s) => s == ConnectionStatus.connected),
        hasLength(2),
      );
    },
  );

  test('invalid and incomplete address responses fail closed', () {
    expect(
      ExternalAddress.parse(
        '{"success":true,"ip":"192.0.2.1","country":"Sweden","country_code":"SE"}',
      ).flag,
      '🇸🇪',
    );
    for (final value in [
      '{}',
      '{"success":false}',
      '{"success":true,"ip":"abc","country":"Sweden","country_code":"SE"}',
    ]) {
      expect(() => ExternalAddress.parse(value), throwsFormatException);
    }
  });

  testWidgets('lookup is explicit and addresses start hidden', (tester) async {
    final f = _Fixture();
    await tester.pumpWidget(
      f.app(
        locale: 'en',
        content: SessionAddress(port: 2080, lookup: _Address()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check IP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sweden'), findsOneWidget);
    expect(find.textContaining('2001:db8'), findsNothing);
    await tester.tap(find.byTooltip('Show IP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2001:db8'), findsOneWidget);
    await tester.tap(find.byTooltip('Hide IP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2001:db8'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await f.dispose();
  });

  for (final compact in [false, true]) {
    testWidgets('power, stats, error and transitions (compact=$compact)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = compact
          ? const Size(400, 500)
          : const Size(740, 580);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final f = _Fixture();
      await f.connection.checkCore();
      await tester.pumpWidget(
        f.app(
          compact: compact,
          dark: compact,
          quiet: compact,
          locale: compact ? 'en' : 'ru',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('· 2'), findsOneWidget);
      final button = find.byType(AnimatedPowerButton);
      f.core.starting = Completer();
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text(compact ? 'Connecting…' : 'Подключение…'),
        findsOneWidget,
      );
      await tester.tap(button);
      expect(f.core.starts, 1);
      f.core.starting!.complete();
      await tester.pumpAndSettle();
      expect(find.text(compact ? 'Connected' : 'Подключено'), findsOneWidget);
      f.core.samples.add(const TrafficSample(4096, 8192));
      await tester.pump();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('8.0 KB/s'), findsOneWidget);
      f.core.stopping = Completer();
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text(compact ? 'Disconnecting…' : 'Отключение…'),
        findsOneWidget,
      );
      expect(f.core.stops, 1);
      f.core.stopping!.complete();
      await tester.pumpAndSettle();
      expect(find.text(compact ? 'Disconnected' : 'Отключено'), findsOneWidget);
      f.core.fail = true;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text(compact ? 'Error' : 'Ошибка'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await f.dispose();
    });
  }
}
