import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:l/l.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/utils/system_notifier.dart';
import '../../../proxy/domain/entities/proxy_node.dart';
import '../../../proxy/presentation/cubit/nodes_cubit.dart';
import '../../../settings/presentation/cubit/settings_cubit.dart';
import '../../data/datasources/system_events_service.dart';
import '../../domain/entities/active_connection.dart';
import '../../domain/entities/connection_status.dart';
import '../../domain/entities/traffic.dart';
import '../../domain/usecases/connect.dart';
import '../../domain/usecases/connection_health.dart';
import '../../domain/usecases/core_status.dart';
import '../../domain/usecases/disconnect.dart';
import '../../domain/usecases/get_totals.dart';
import '../../domain/usecases/watch_traffic.dart';
import 'auto_reconnect_controller.dart';
import 'traffic_monitor.dart';

part 'connection_state.dart';

class ConnectionCubit extends Cubit<ConnectionUiState> {
  ConnectionCubit({
    required Connect connect,
    required Disconnect disconnect,
    required WatchTraffic watchTraffic,
    required GetTotals getTotals,
    required IsCoreInstalled isCoreInstalled,
    required InstallCore installCore,
    required DownloadCore downloadCore,
    required SettingsCubit settingsCubit,
    required NodesCubit nodesCubit,
    WatchUnexpectedExit? watchUnexpectedExit,
    CheckConnectivity? checkConnectivity,
    ReapplySystemProxy? reapplySystemProxy,
    GetActiveConnections? getActiveConnections,
    SystemEventsService? systemEvents,
    SystemNotifier? notifier,
    TrafficMonitor? trafficMonitor,
    AutoReconnectController? reconnectController,
    List<Duration>? reconnectDelays,
    Duration wakeDelay = const Duration(seconds: 2),
    Duration networkChangeDebounce = const Duration(milliseconds: 1500),
  })  : _connect = connect,
        _disconnect = disconnect,
        _isCoreInstalled = isCoreInstalled,
        _installCore = installCore,
        _downloadCore = downloadCore,
        _watchUnexpectedExit = watchUnexpectedExit,
        _checkConnectivity = checkConnectivity,
        _reapplySystemProxy = reapplySystemProxy,
        _getActiveConnections = getActiveConnections,
        _systemEvents = systemEvents,
        _notifier = notifier,
        _trafficMonitor = trafficMonitor ??
            TrafficMonitor(
              watchTraffic: watchTraffic,
              getTotals: getTotals,
              getActiveConnections: getActiveConnections,
            ),
        _reconnect = reconnectController ??
            AutoReconnectController(delays: reconnectDelays),
        _settings = settingsCubit,
        _nodes = nodesCubit,
        _wakeDelay = wakeDelay,
        _networkChangeDebounce = networkChangeDebounce,
        super(const ConnectionUiState()) {
    _unexpectedExitSub = _watchUnexpectedExit?.call().listen(
      _onUnexpectedCoreExit,
    );
    _systemEventsSub = _systemEvents?.events.listen(_onSystemEvent);
  }

  static const defaultReconnectDelays = AutoReconnectController.defaultDelays;

  final Connect _connect;
  final Disconnect _disconnect;
  final IsCoreInstalled _isCoreInstalled;
  final InstallCore _installCore;
  final DownloadCore _downloadCore;
  final WatchUnexpectedExit? _watchUnexpectedExit;
  final CheckConnectivity? _checkConnectivity;
  final ReapplySystemProxy? _reapplySystemProxy;
  final GetActiveConnections? _getActiveConnections;
  final SystemEventsService? _systemEvents;
  final SystemNotifier? _notifier;
  final TrafficMonitor _trafficMonitor;
  final AutoReconnectController _reconnect;
  final SettingsCubit _settings;
  final NodesCubit _nodes;

  final Duration _wakeDelay;
  final Duration _networkChangeDebounce;

  StreamSubscription<int>? _unexpectedExitSub;
  StreamSubscription<SystemEventType>? _systemEventsSub;
  Timer? _systemEventTimer;

  /// Serializes all connect/disconnect/reconnect operations so rapid UI clicks,
  /// tray actions, setting toggles, crashes and OS wake events never race.
  Future<void> _opChain = Future.value();

  /// Incremented whenever the user explicitly cancels or disconnects, letting
  /// in-flight reconnects and timers abort cleanly.
  int _sessionGen = 0;

  bool _connectInFlight = false;
  bool _disconnectInFlight = false;
  bool _reconnectInFlight = false;
  bool _reconnectQueued = false;
  bool _intentionalStop = false;
  bool _wasActiveBeforeSleep = false;
  bool _failoverAttemptedForIncident = false;

  bool get isConnected => state.status == ConnectionStatus.connected;

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _opChain.then((_) async {
      if (isClosed) return;
      await task();
    });
    _opChain = next.catchError((_) {});
    return next;
  }

  Future<void> init() async {
    await checkCore();
    if (!state.coreInstalled) {
      unawaited(_autoSetup());
      return;
    }
    if (_settings.settings.autoConnectOnStart && _nodes.selectedNode != null) {
      await connect();
    }
  }

  Future<void> _autoSetup() async {
    await downloadCore();
    if (!isClosed &&
        state.coreInstalled &&
        _settings.settings.autoConnectOnStart &&
        _nodes.selectedNode != null) {
      await connect();
    }
  }

  Future<void> checkCore() async {
    if (isClosed) return;
    emit(state.copyWith(coreInstalled: await _isCoreInstalled()));
  }

  Future<void> installCore(String sourcePath) async {
    await _installCore(sourcePath);
    await checkCore();
  }

  Future<void> downloadCore() async {
    if (state.coreDownloading) return;
    emit(state.copyWith(
        coreDownloading: true, coreDownloadProgress: 0, clearError: true));
    try {
      await _downloadCore(
        onProgress: (p) {
          if (!isClosed) emit(state.copyWith(coreDownloadProgress: p));
        },
      );
      final ok = await _isCoreInstalled();
      if (!isClosed) {
        emit(state.copyWith(coreDownloading: false, coreInstalled: ok));
      }
    } catch (e) {
      if (!isClosed) {
        emit(state.copyWith(coreDownloading: false, error: '$e'));
      }
    }
  }

  Future<List<ActiveConnection>> fetchActiveConnections() async {
    if (!isConnected || _getActiveConnections == null) return const [];
    return _getActiveConnections.call();
  }

  /// Safe entry point for both the main button, tray menu and global hotkey.
  Future<void> toggle() {
    switch (state.status) {
      case ConnectionStatus.connecting:
      case ConnectionStatus.disconnecting:
        return Future.value();
      case ConnectionStatus.reconnecting:
        return cancelReconnect();
      case ConnectionStatus.connected:
        return disconnect();
      case ConnectionStatus.disconnected:
      case ConnectionStatus.error:
        return connect();
    }
  }

  Future<void> connect() {
    if (_connectInFlight ||
        _disconnectInFlight ||
        _reconnectInFlight ||
        state.status == ConnectionStatus.connecting ||
        state.status == ConnectionStatus.connected ||
        state.status == ConnectionStatus.disconnecting) {
      return Future.value();
    }

    final node = _nodes.selectedNode;
    if (node == null) {
      emit(state.copyWith(status: ConnectionStatus.error, error: 'NO_NODE'));
      return Future.value();
    }

    _reconnect.cancel();
    _cancelSystemTimers();
    _wasActiveBeforeSleep = false;
    _failoverAttemptedForIncident = false;
    final gen = ++_sessionGen;
    _connectInFlight = true;
    emit(state.copyWith(
      status: ConnectionStatus.connecting,
      clearError: true,
      reconnectAttempt: 0,
      reconnectTotalAttempts: 0,
      clearReconnectCountdown: true,
    ));

    return _enqueue(() async {
      try {
        if (gen != _sessionGen || isClosed) return;
        final currentNode = _nodes.selectedNode;
        if (currentNode == null) {
          emit(state.copyWith(
            status: ConnectionStatus.error,
            error: 'NO_NODE',
            clearConnectedAt: true,
          ));
          return;
        }
        await _connectAndMonitor(currentNode, gen);
      } finally {
        _connectInFlight = false;
      }
    });
  }

  Future<void> disconnect() {
    // Quit must wait for an already running disconnect to finish.
    if (_disconnectInFlight) return _opChain;
    if (state.status == ConnectionStatus.disconnected &&
        !_connectInFlight &&
        !_reconnectInFlight) {
      return Future.value();
    }

    _sessionGen++;
    _reconnect.cancel();
    _cancelSystemTimers();
    _wasActiveBeforeSleep = false;
    _failoverAttemptedForIncident = false;
    _reconnectQueued = false;
    _disconnectInFlight = true;

    emit(state.copyWith(
      status: ConnectionStatus.disconnecting,
      clearError: true,
      clearReconnectCountdown: true,
      reconnectAttempt: 0,
      reconnectTotalAttempts: 0,
    ));

    return _enqueue(() async {
      try {
        await _safeStop(preserveKillSwitch: false);
        if (isClosed) return;
        emit(state.copyWith(
          status: ConnectionStatus.disconnected,
          traffic: TrafficSample.zero,
          clearError: true,
          clearConnectedAt: true,
          reconnectAttempt: 0,
          reconnectTotalAttempts: 0,
          clearReconnectCountdown: true,
          killSwitchActive: false,
          appRoutes: const {},
        ));
      } finally {
        _disconnectInFlight = false;
      }
    });
  }

  Future<void> cancelReconnect() {
    if (state.status != ConnectionStatus.reconnecting &&
        _reconnect.pendingAttemptIndex == null) {
      return Future.value();
    }
    l.i('connection: reconnect cancelled by user');
    return disconnect();
  }

  Future<void> reconnectIfActive({bool allowAutoReconnectOnFailure = false}) {
    if (_disconnectInFlight) return Future.value();
    final active = state.status == ConnectionStatus.connected ||
        state.status == ConnectionStatus.connecting ||
        state.status == ConnectionStatus.reconnecting;
    if (!active) return Future.value();

    if (_reconnectInFlight) {
      _reconnectQueued = true;
      return _opChain;
    }

    _reconnect.cancel();
    _reconnectInFlight = true;
    final gen = _sessionGen;

    return _enqueue(() async {
      try {
        do {
          _reconnectQueued = false;
          if (gen != _sessionGen || isClosed) return;

          final node = _nodes.selectedNode;
          if (node == null) {
            await _safeStop(preserveKillSwitch: false);
            if (!isClosed) {
              emit(state.copyWith(
                status: ConnectionStatus.disconnected,
                traffic: TrafficSample.zero,
                clearError: true,
                clearConnectedAt: true,
                reconnectAttempt: 0,
                reconnectTotalAttempts: 0,
                clearReconnectCountdown: true,
                killSwitchActive: false,
                appRoutes: const {},
              ));
            }
            return;
          }

          emit(state.copyWith(
            status: ConnectionStatus.reconnecting,
            traffic: TrafficSample.zero,
            clearError: true,
            clearConnectedAt: true,
            reconnectAttempt: 0,
            reconnectTotalAttempts: 0,
            clearReconnectCountdown: true,
          ));

          await _safeStop(preserveKillSwitch: _settings.settings.killSwitch);
          if (gen != _sessionGen || isClosed) return;

          final targetNode = _nodes.selectedNode;
          if (targetNode == null) {
            emit(state.copyWith(
              status: ConnectionStatus.disconnected,
              traffic: TrafficSample.zero,
              clearError: true,
              clearConnectedAt: true,
            ));
            return;
          }

          final failure = await _connectAndMonitor(
            targetNode,
            gen,
            emitErrorOnTransientFailure: !allowAutoReconnectOnFailure,
          );
          if (failure != null &&
              allowAutoReconnectOnFailure &&
              _isTransientFailure(failure) &&
              _settings.settings.autoReconnect &&
              gen == _sessionGen &&
              !isClosed) {
            _scheduleAutoReconnect(0, gen, reason: failure.message);
            return;
          }
        } while (_reconnectQueued && gen == _sessionGen && !isClosed);
      } finally {
        _reconnectInFlight = false;
      }
    });
  }

  Future<void> onSelectedNodeChangedAfterDelete() {
    if (!isConnected &&
        state.status != ConnectionStatus.connecting &&
        state.status != ConnectionStatus.reconnecting) {
      return Future.value();
    }
    if (_nodes.selectedNode == null) {
      return disconnect();
    }
    return reconnectIfActive();
  }

  Future<Failure?> _connectAndMonitor(
    ProxyNode node,
    int gen, {
    bool emitErrorOnTransientFailure = true,
  }) async {
    try {
      _intentionalStop = false;
      final settings = _settings.settings;
      await _connect(node, settings);
      if (gen != _sessionGen || isClosed) {
        await _safeStop(preserveKillSwitch: false);
        return null;
      }
      final connectedAt = DateTime.now();
      _failoverAttemptedForIncident = false;
      _startMonitor(connectedAt);
      emit(state.copyWith(
        status: ConnectionStatus.connected,
        connectedAt: connectedAt,
        activePort: settings.localPort,
        totals: TrafficTotals.zero,
        traffic: TrafficSample.zero,
        clearError: true,
        reconnectAttempt: 0,
        reconnectTotalAttempts: 0,
        clearReconnectCountdown: true,
        killSwitchActive: settings.killSwitch,
      ));
      return null;
    } on CoreNotFoundFailure catch (f) {
      await _safeStop(preserveKillSwitch: false);
      if (gen == _sessionGen && !isClosed) {
        emit(state.copyWith(
          status: ConnectionStatus.error,
          error: 'CORE_NOT_FOUND',
          coreInstalled: false,
          clearConnectedAt: true,
          reconnectAttempt: 0,
          reconnectTotalAttempts: 0,
          clearReconnectCountdown: true,
          killSwitchActive: false,
          appRoutes: const {},
        ));
      }
      return f;
    } on Failure catch (f) {
      final keepKs = !emitErrorOnTransientFailure &&
          _isTransientFailure(f) &&
          _settings.settings.killSwitch;
      await _safeStop(preserveKillSwitch: keepKs);
      if (gen == _sessionGen &&
          !isClosed &&
          (emitErrorOnTransientFailure || !_isTransientFailure(f))) {
        emit(state.copyWith(
          status: ConnectionStatus.error,
          error: f.message,
          clearConnectedAt: true,
          reconnectAttempt: 0,
          reconnectTotalAttempts: 0,
          clearReconnectCountdown: true,
          killSwitchActive: keepKs,
          appRoutes: const {},
        ));
      }
      return f;
    } catch (e) {
      final f = Failure('$e');
      final keepKs =
          !emitErrorOnTransientFailure && _settings.settings.killSwitch;
      await _safeStop(preserveKillSwitch: keepKs);
      if (gen == _sessionGen && !isClosed && emitErrorOnTransientFailure) {
        emit(state.copyWith(
          status: ConnectionStatus.error,
          error: f.message,
          clearConnectedAt: true,
          reconnectAttempt: 0,
          reconnectTotalAttempts: 0,
          clearReconnectCountdown: true,
          killSwitchActive: keepKs,
          appRoutes: const {},
        ));
      }
      return f;
    }
  }

  bool _isTransientFailure(Failure f) =>
      f is! CoreNotFoundFailure &&
      f is! ConfigFailure &&
      f is! ElevationCancelledFailure;

  // --- Unexpected sing-box exit (1.5 & 6.9) ---

  void _onUnexpectedCoreExit(int exitCode) {
    if (isClosed || _intentionalStop || _disconnectInFlight || _reconnectInFlight) {
      return;
    }
    if (state.status != ConnectionStatus.connected) return;

    final gen = _sessionGen;
    l.e('connection: sing-box exited unexpectedly (code $exitCode), restoring proxy');

    if (_settings.settings.notifyOnDisconnect) {
      unawaited(
        _notifier?.show(
          title: 'ForwardRay',
          body: _settings.settings.autoReconnect
              ? 'VPN connection interrupted — reconnecting…'
              : 'VPN connection dropped unexpectedly (code $exitCode).',
        ),
      );
    }

    _enqueue(() async {
      if (gen != _sessionGen || isClosed) return;
      if (state.status != ConnectionStatus.connected) return;

      final keepKs = _settings.settings.killSwitch;
      await _safeStop(preserveKillSwitch: keepKs);
      if (gen != _sessionGen || isClosed) return;

      final reason = 'CORE_EXITED:$exitCode';
      if (_settings.settings.autoReconnect &&
          _nodes.selectedNode != null &&
          _reconnect.totalAttempts > 0) {
        if (keepKs) {
          emit(state.copyWith(killSwitchActive: true, appRoutes: const {}));
        }
        _scheduleAutoReconnect(0, gen, reason: reason);
      } else {
        emit(state.copyWith(
          status: ConnectionStatus.error,
          error: reason,
          traffic: TrafficSample.zero,
          clearConnectedAt: true,
          reconnectAttempt: 0,
          reconnectTotalAttempts: 0,
          clearReconnectCountdown: true,
          killSwitchActive: keepKs,
          appRoutes: const {},
        ));
      }
    });
  }

  // --- Auto-reconnect backoff & backup failover (1.6 & 5.7) ---

  void _scheduleAutoReconnect(int attemptIndex, int gen, {String? reason}) {
    _reconnect.cancel();
    if (gen != _sessionGen || isClosed) return;

    final initialCountdown = _reconnect.schedule(
      attemptIndex: attemptIndex,
      onTick: (remaining) {
        if (gen == _sessionGen && !isClosed) {
          emit(state.copyWith(reconnectCountdown: remaining));
        }
      },
      onFire: () => _runAutoReconnectAttempt(attemptIndex, gen, reason),
    );

    if (initialCountdown == null) {
      emit(state.copyWith(
        status: ConnectionStatus.error,
        error: reason ?? 'PROXY_UNREACHABLE',
        traffic: TrafficSample.zero,
        clearConnectedAt: true,
        reconnectAttempt: 0,
        reconnectTotalAttempts: 0,
        clearReconnectCountdown: true,
      ));
      return;
    }

    final delayMs = _reconnect.delays[attemptIndex].inMilliseconds;
    l.i('connection: scheduling auto-reconnect '
        '${attemptIndex + 1}/${_reconnect.totalAttempts} in ${delayMs}ms');

    emit(state.copyWith(
      status: ConnectionStatus.reconnecting,
      error: reason,
      clearError: reason == null,
      traffic: TrafficSample.zero,
      clearConnectedAt: true,
      reconnectAttempt: attemptIndex + 1,
      reconnectTotalAttempts: _reconnect.totalAttempts,
      reconnectCountdown: initialCountdown,
    ));
  }

  void _runAutoReconnectAttempt(int attemptIndex, int gen, String? lastReason) {
    _reconnect.cancel();
    if (gen != _sessionGen || isClosed) return;

    _enqueue(() async {
      if (gen != _sessionGen || isClosed) return;
      final node = _nodes.selectedNode;
      if (node == null) {
        emit(state.copyWith(
          status: ConnectionStatus.disconnected,
          traffic: TrafficSample.zero,
          clearError: true,
          clearConnectedAt: true,
          reconnectAttempt: 0,
          reconnectTotalAttempts: 0,
          clearReconnectCountdown: true,
        ));
        return;
      }

      emit(state.copyWith(
        status: ConnectionStatus.reconnecting,
        reconnectAttempt: attemptIndex + 1,
        reconnectTotalAttempts: _reconnect.totalAttempts,
        clearReconnectCountdown: true,
      ));

      final failure = await _connectAndMonitor(
        node,
        gen,
        emitErrorOnTransientFailure: false,
      );
      if (failure == null || gen != _sessionGen || isClosed) return;
      if (!_isTransientFailure(failure)) return;

      final nextIndex = attemptIndex + 1;
      if (nextIndex < _reconnect.totalAttempts) {
        _scheduleAutoReconnect(nextIndex, gen, reason: failure.message);
        return;
      }

      // 5.7 Failover: primary exhausted retries -> try backup server once.
      if (_settings.settings.autoFailover && !_failoverAttemptedForIncident) {
        final backup = _nodes.pickFailoverNode(excludeNodeId: node.id);
        if (backup != null) {
          _failoverAttemptedForIncident = true;
          l.w('connection: failing over from "${node.name}" to backup "${backup.name}"');
          await _settings.selectNode(backup.id);
          if (gen != _sessionGen || isClosed) return;

          final backupFailure = await _connectAndMonitor(
            backup,
            gen,
            emitErrorOnTransientFailure: true,
          );
          if (backupFailure == null && _settings.settings.notifyOnDisconnect) {
            unawaited(
              _notifier?.show(
                title: 'ForwardRay',
                body: 'Switched to backup server: ${backup.name}',
              ),
            );
          }
          return;
        }
      }

      if (_settings.settings.notifyOnDisconnect) {
        unawaited(
          _notifier?.show(
            title: 'ForwardRay',
            body: 'Unable to reconnect to VPN server.',
          ),
        );
      }

      emit(state.copyWith(
        status: ConnectionStatus.error,
        error: failure.message,
        traffic: TrafficSample.zero,
        clearConnectedAt: true,
        reconnectAttempt: 0,
        reconnectTotalAttempts: 0,
        clearReconnectCountdown: true,
      ));
    });
  }

  // --- OS sleep / wake / Wi-Fi / network change / global hotkey (1.7 & 6.8) ---

  void _onSystemEvent(SystemEventType event) {
    if (isClosed) return;
    switch (event) {
      case SystemEventType.toggleHotkey:
        if (_settings.settings.globalHotkeyEnabled) {
          l.i('connection: toggled via global hotkey');
          unawaited(toggle());
        }
      case SystemEventType.sleep:
        _wasActiveBeforeSleep = state.status == ConnectionStatus.connected ||
            state.status == ConnectionStatus.reconnecting;
        _reconnect.cancel();
        _cancelSystemTimers();
      case SystemEventType.wake:
        final shouldRecover =
            _wasActiveBeforeSleep || state.status == ConnectionStatus.connected;
        _wasActiveBeforeSleep = false;
        if (!shouldRecover) return;
        final gen = _sessionGen;
        _cancelSystemTimers();
        _systemEventTimer = Timer(_wakeDelay, () {
          _recoverAfterSystemEvent(gen, isWake: true);
        });
      case SystemEventType.networkLost:
        l.w('connection: network connectivity lost');
      case SystemEventType.networkChanged:
        final gen = _sessionGen;
        _cancelSystemTimers();
        _systemEventTimer = Timer(_networkChangeDebounce, () {
          _onNetworkChangedDebounced(gen);
        });
    }
  }

  void _onNetworkChangedDebounced(int gen) {
    if (gen != _sessionGen || isClosed) return;
    final pending = _reconnect.pendingAttemptIndex;
    if (pending != null && state.status == ConnectionStatus.reconnecting) {
      l.i('connection: network changed during backoff, retrying immediately');
      _runAutoReconnectAttempt(pending, gen, state.error);
      return;
    }
    if (state.status == ConnectionStatus.connected) {
      _recoverAfterSystemEvent(gen, isWake: false);
    }
  }

  void _recoverAfterSystemEvent(int gen, {required bool isWake}) {
    if (gen != _sessionGen || isClosed) return;
    _enqueue(() async {
      if (gen != _sessionGen || isClosed) return;
      if (!isWake && state.status != ConnectionStatus.connected) return;

      try {
        await _reapplySystemProxy?.call();
      } catch (e) {
        l.w('connection: reapplySystemProxy failed: $e');
      }

      if (gen != _sessionGen || isClosed) return;

      final healthy = _checkConnectivity != null
          ? await _checkConnectivity.call()
          : false;
      if (gen != _sessionGen || isClosed) return;

      if (healthy && state.status == ConnectionStatus.connected) {
        l.i('connection: tunnel still healthy after '
            '${isWake ? 'wake' : 'network change'}');
        return;
      }

      l.i('connection: reconnecting after '
          '${isWake ? 'wake' : 'network change'}');
      final node = _nodes.selectedNode;
      if (node == null) return;

      emit(state.copyWith(
        status: ConnectionStatus.reconnecting,
        traffic: TrafficSample.zero,
        clearError: true,
        clearConnectedAt: true,
        reconnectAttempt: 0,
        reconnectTotalAttempts: 0,
        clearReconnectCountdown: true,
      ));

      await _safeStop(preserveKillSwitch: _settings.settings.killSwitch);
      if (gen != _sessionGen || isClosed) return;

      final failure = await _connectAndMonitor(
        node,
        gen,
        emitErrorOnTransientFailure: !_settings.settings.autoReconnect,
      );
      if (failure != null &&
          _isTransientFailure(failure) &&
          _settings.settings.autoReconnect &&
          gen == _sessionGen &&
          !isClosed) {
        _scheduleAutoReconnect(0, gen, reason: failure.message);
      }
    });
  }

  void _cancelSystemTimers() {
    _systemEventTimer?.cancel();
    _systemEventTimer = null;
  }

  void _startMonitor(DateTime session) {
    _trafficMonitor.start(
      sessionToken: session,
      onTraffic: (sample) {
        if (!isClosed &&
            state.status == ConnectionStatus.connected &&
            state.connectedAt == session) {
          emit(state.copyWith(traffic: sample));
        }
      },
      onSnapshot: (totals, routes) {
        if (!isClosed &&
            state.isConnected &&
            state.connectedAt == session) {
          emit(state.copyWith(totals: totals, appRoutes: routes));
        }
      },
    );
  }

  Future<void> _safeStop({bool preserveKillSwitch = false}) async {
    _intentionalStop = true;
    _trafficMonitor.stop();
    await _disconnect(preserveKillSwitch: preserveKillSwitch);
  }

  @override
  Future<void> close() async {
    _sessionGen++;
    _reconnect.cancel();
    _cancelSystemTimers();
    await _unexpectedExitSub?.cancel();
    await _systemEventsSub?.cancel();
    await _safeStop(preserveKillSwitch: false);
    return super.close();
  }
}
