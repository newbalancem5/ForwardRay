import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../features/connection/presentation/connection_labels.dart';
import '../features/connection/presentation/widgets/animated_power_button.dart';
import '../core/di/injector.dart';
import '../core/utils/single_instance_guard.dart';
import '../core/utils/formatters.dart';
import '../features/connection/domain/entities/connection_status.dart';
import '../features/connection/presentation/cubit/connection_cubit.dart';
import '../features/connection/presentation/pages/home_page.dart';
import '../features/proxy/presentation/cubit/nodes_cubit.dart';
import '../features/proxy/presentation/pages/servers_page.dart';
import '../features/settings/presentation/cubit/settings_cubit.dart';
import '../features/settings/presentation/pages/routing_page.dart';
import '../features/settings/presentation/pages/settings_page.dart';
import '../features/subscriptions/presentation/pages/subscriptions_page.dart';
import '../l10n/app_localizations.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin, TrayListener, WindowListener {
  int _index = 0;
  // macOS keeps the app accessible in the Dock. Do not register a status
  // item or send timer-driven title changes to the menu bar.
  final _useTray = defaultTargetPlatform != TargetPlatform.macOS;

  /// Ticks once a second while connected to refresh the tray uptime + speed.
  Timer? _trayTicker;
  StreamSubscription<void>? _focusSub;

  static const _pages = [
    ServersPage(),
    SubscriptionsPage(),
    RoutingPage(),
    SettingsPage(),
  ];

  @override
  void initState() {
    super.initState();
    if (_useTray) trayManager.addListener(this);
    windowManager.addListener(this);
    if (getIt.isRegistered<SingleInstanceGuard>()) {
      _focusSub = getIt<SingleInstanceGuard>().onFocusRequested.listen(
        (_) => _showWindow(),
      );
    }
  }

  @override
  void dispose() {
    _stopTrayTicker();
    _focusSub?.cancel();
    _slide.dispose();
    if (_useTray) trayManager.removeListener(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _trayUpdate = Future.value();
  int _revision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Refresh translated menu labels when the locale changes.
    AppLocalizations.of(context);
    _onStatusChanged(context.read<ConnectionCubit>().state.status);
  }

  String _trayIconPath(ConnectionStatus status) {
    final suffix = switch (status) {
      ConnectionStatus.connected => '_online',
      ConnectionStatus.error => '_error',
      ConnectionStatus.disconnected => '',
      _ => '_busy',
    };
    return 'assets/tray$suffix.${Platform.isWindows ? 'ico' : 'png'}';
  }

  void _onStatusChanged(ConnectionStatus status) {
    if (!_useTray) return;
    _stopTrayTicker();
    final revision = ++_revision;
    _trayUpdate = _trayUpdate
        .then((_) async {
          if (!mounted || revision != _revision) return;
          final l = AppLocalizations.of(context);
          final connected = status == ConnectionStatus.connected;
          final label = status.label(l);
          await trayManager.setIcon(_trayIconPath(status));
          if (!mounted || revision != _revision) return;
          await trayManager.setContextMenu(
            Menu(
              items: [
                MenuItem(
                  key: 'status',
                  label:
                      '${connected
                          ? "●"
                          : status.busy
                          ? "◐"
                          : "○"} $label',
                  disabled: true,
                ),
                MenuItem.separator(),
                MenuItem(key: 'show', label: l.navHome),
                MenuItem(
                  key: 'toggle',
                  label: status.action(l),
                  disabled: status.tapLocked,
                ),
                MenuItem.separator(),
                MenuItem(key: 'quit', label: l.close),
              ],
            ),
          );
          if (!mounted || revision != _revision) return;
          if (connected) {
            _startTrayTicker();
          } else {
            await trayManager.setToolTip('ForwardRay · $label');
            if (!Platform.isWindows) await trayManager.setTitle('');
          }
        })
        .catchError((Object error) {
          debugPrint('Tray update failed: $error');
        });
  }

  void _startTrayTicker() {
    _trayTicker?.cancel();
    _updateTrayStats();
    _trayTicker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateTrayStats(),
    );
  }

  void _stopTrayTicker() {
    _trayTicker?.cancel();
    _trayTicker = null;
  }

  Future<void> _updateTrayStats() async {
    if (!mounted) return;
    final state = context.read<ConnectionCubit>().state;
    final startedAt = state.connectedAt;
    if (state.status != ConnectionStatus.connected || startedAt == null) return;

    final uptime = _formatUptime(DateTime.now().difference(startedAt));
    final down = state.traffic.down;
    final up = state.traffic.up;
    final node = context.read<NodesCubit>().selectedNode;

    final tip = [
      node != null ? 'ForwardRay · ${node.name}' : 'ForwardRay',
      '⏱ $uptime',
      '↓ ${formatSpeed(down)}   ↑ ${formatSpeed(up)}',
    ].join('\n');
    final revision = _revision;
    await trayManager.setToolTip(tip);
    if (!mounted || revision != _revision) return;

    // Linux shows live text next to the menu-bar icon; Windows has no such
    // slot, so the tooltip (on hover) is the only place stats appear there.
    if (!Platform.isWindows) {
      try {
        await trayManager.setTitle(
          '$uptime  ↓${_compactRate(down)} ↑${_compactRate(up)}',
        );
      } catch (_) {}
    }
  }

  String _formatUptime(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    return h > 0 ? '${two(h)}:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  /// Compact rate for the tight menu-bar slot, e.g. `1.2M`, `120K`, `0`.
  String _compactRate(int bytesPerSec) {
    if (bytesPerSec <= 0) return '0';
    const units = ['B', 'K', 'M', 'G'];
    double v = bytesPerSec.toDouble();
    int i = 0;
    while (v >= 1024 && i < units.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v >= 100 || i == 0 ? 0 : 1)}${units[i]}';
  }

  // --- Tray events ---
  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    final connection = context.read<ConnectionCubit>();
    switch (menuItem.key) {
      case 'show':
        await _showWindow();
      case 'toggle':
        await connection.toggle();
      case 'quit':
        await _quit();
    }
  }

  bool _windowVisible = true;

  Future<void> _showWindow() async {
    if (!_windowVisible && mounted) {
      setState(() => _windowVisible = true);
    }
    if (!_useTray && await windowManager.isMinimized()) {
      await windowManager.restore();
    }
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> _quit() async {
    await context.read<ConnectionCubit>().disconnect();
    ++_revision;
    _stopTrayTicker();
    await _trayUpdate;
    if (getIt.isRegistered<SingleInstanceGuard>()) {
      await getIt<SingleInstanceGuard>().release();
    }
    if (_useTray) await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  // --- Window events ---
  @override
  void onWindowMinimize() {
    if (_windowVisible && mounted) setState(() => _windowVisible = false);
  }

  @override
  void onWindowRestore() {
    if (!_windowVisible && mounted) setState(() => _windowVisible = true);
  }

  @override
  void onWindowFocus() {
    if (!_windowVisible && mounted) setState(() => _windowVisible = true);
  }

  @override
  void onWindowClose() async {
    final minimize = context.read<SettingsCubit>().settings.minimizeToTray;
    if (minimize) {
      if (_windowVisible && mounted) setState(() => _windowVisible = false);
      if (_useTray) {
        await windowManager.hide();
      } else {
        if (await windowManager.isFullScreen()) {
          await windowManager.setFullScreen(false);
        }
        await windowManager.minimize();
      }
    } else {
      await _quit();
    }
  }

  bool _compact = false;
  bool _resizing = false;
  Rect? _normalBounds;
  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  );

  void _select(int next) {
    if (next == _index) return;
    setState(() => _index = next);
    if (!MediaQuery.disableAnimationsOf(context)) _slide.forward(from: 0);
  }

  Future<void> _toggleCompact() async {
    if (_resizing) return;
    _resizing = true;
    try {
      if (!_compact) {
        if (await windowManager.isFullScreen()) {
          await windowManager.setFullScreen(false);
        }
        if (await windowManager.isMaximized()) await windowManager.unmaximize();
        _normalBounds = await windowManager.getBounds();
        await windowManager.setMinimumSize(const Size(400, 460));
        if (!mounted) return;
        setState(() => _compact = true);
        await windowManager.setSize(const Size(432, 560));
      } else {
        await windowManager.setMinimumSize(const Size(840, 580));
        await windowManager.setBounds(_normalBounds);
        if (mounted) setState(() => _compact = false);
      }
    } finally {
      _resizing = false;
    }
  }

  Future<void> _openRoutes() async {
    if (_compact) await _toggleCompact();
    if (mounted && !_compact) _select(3);
  }

  @override
  Widget build(BuildContext context) {
    final progress = _slide.drive(CurveTween(curve: Curves.easeOut));
    return BlocListener<ConnectionCubit, ConnectionUiState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: (context, state) => _onStatusChanged(state.status),
      child: TickerMode(
        enabled: _windowVisible,
        child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            // While the native window is resizing, keep the full pages out of
            // narrow constraints. Keep Home mounted to retain the session history.
            final narrow = _compact || constraints.maxWidth < 800;
            return Row(
              children: [
                if (!narrow) ...[
                  _SideNav(index: _index, onSelect: _select),
                  const VerticalDivider(width: 1),
                ],
                Expanded(
                  key: const ValueKey('content'),
                  child: FadeTransition(
                    opacity: progress,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, .012),
                        end: Offset.zero,
                      ).animate(progress),
                      child: IndexedStack(
                        index: narrow ? 0 : _index,
                        children: [
                          TickerMode(
                            enabled: narrow || _index == 0,
                            child: HomePage(
                              compact: narrow,
                              onCompact: _toggleCompact,
                              onRoutes: _openRoutes,
                            ),
                          ),
                          if (!narrow) ..._pages,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  const _SideNav({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final status = context.select<ConnectionCubit, ConnectionStatus>(
      (c) => c.state.status,
    );
    return SizedBox(
      width: 100,
      child: Column(
        children: [
          const SizedBox(height: 16),
          _BrandMark(status: status),
          const SizedBox(height: 12),
          Expanded(
            child: NavigationRail(
              backgroundColor: Colors.transparent,
              selectedIndex: index,
              onDestinationSelected: onSelect,
              destinations: [
                NavigationRailDestination(
                  icon: const Icon(Icons.dashboard_outlined),
                  selectedIcon: const Icon(Icons.dashboard),
                  label: Text(l.navHome),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.dns_outlined),
                  selectedIcon: const Icon(Icons.dns),
                  label: Text(l.navServers),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.rss_feed_outlined),
                  selectedIcon: const Icon(Icons.rss_feed),
                  label: Text(l.navSubscriptions),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.alt_route_outlined),
                  selectedIcon: const Icon(Icons.alt_route),
                  label: Text(l.navRouting),
                ),
                NavigationRailDestination(
                  icon: const Icon(Icons.settings_outlined),
                  selectedIcon: const Icon(Icons.settings),
                  label: Text(l.navSettings),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Brand icon shown at the top of the side nav, with a connection status dot.
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.status});

  final ConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Image.asset(
              'assets/app_icon.png',
              width: 46,
              height: 46,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: status == ConnectionStatus.disconnected
                    ? const Color(0xFF9AA0AE)
                    : statusColor(status),
                shape: BoxShape.circle,
                border: Border.all(color: bg, width: 2.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
