import 'dart:async';

import '../../domain/entities/active_connection.dart';
import '../../domain/entities/traffic.dart';
import '../../domain/usecases/connection_health.dart';
import '../../domain/usecases/get_totals.dart';
import '../../domain/usecases/watch_traffic.dart';

/// Dedicated traffic & active-route monitor separated from connection lifecycle
/// state management (7.1), guarded by a session token to drop stale responses.
class TrafficMonitor {
  TrafficMonitor({
    required WatchTraffic watchTraffic,
    required GetTotals getTotals,
    GetActiveConnections? getActiveConnections,
    Duration pollInterval = const Duration(seconds: 2),
  })  : _watchTraffic = watchTraffic,
        _getTotals = getTotals,
        _getActiveConnections = getActiveConnections,
        _pollInterval = pollInterval;

  final WatchTraffic _watchTraffic;
  final GetTotals _getTotals;
  final GetActiveConnections? _getActiveConnections;
  final Duration _pollInterval;

  StreamSubscription<TrafficSample>? _trafficSub;
  Timer? _totalsTimer;
  Object? _activeSession;

  void start({
    required Object sessionToken,
    required void Function(TrafficSample sample) onTraffic,
    required void Function(
      TrafficTotals totals,
      Map<String, AppEffectiveRoute>? appRoutes,
    ) onSnapshot,
  }) {
    stop();
    _activeSession = sessionToken;

    _trafficSub = _watchTraffic().listen(
      (sample) {
        if (identical(_activeSession, sessionToken)) {
          onTraffic(sample);
        }
      },
      onError: (_) {},
    );

    _totalsTimer = Timer.periodic(_pollInterval, (_) async {
      if (!identical(_activeSession, sessionToken)) return;
      final totals = await _getTotals();
      if (!identical(_activeSession, sessionToken)) return;
      Map<String, AppEffectiveRoute>? routes;
      if (_getActiveConnections != null) {
        final conns = await _getActiveConnections.call();
        if (!identical(_activeSession, sessionToken)) return;
        routes = ActiveConnection.summarizeByApp(conns);
      }
      onSnapshot(totals, routes);
    });
  }

  void stop() {
    _activeSession = null;
    _trafficSub?.cancel();
    _trafficSub = null;
    _totalsTimer?.cancel();
    _totalsTimer = null;
  }
}
