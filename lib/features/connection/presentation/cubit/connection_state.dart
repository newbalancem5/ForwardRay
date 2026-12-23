part of 'connection_cubit.dart';

class ConnectionUiState extends Equatable {
  const ConnectionUiState({
    this.status = ConnectionStatus.disconnected,
    this.error,
    this.traffic = TrafficSample.zero,
    this.totals = TrafficTotals.zero,
    this.coreInstalled = false,
    this.coreDownloading = false,
    this.coreDownloadProgress = 0,
    this.connectedAt,
    this.activePort,
    this.reconnectAttempt = 0,
    this.reconnectTotalAttempts = 0,
    this.reconnectCountdown,
    this.killSwitchActive = false,
    this.appRoutes = const {},
  });

  final ConnectionStatus status;
  final String? error;
  final TrafficSample traffic;
  final TrafficTotals totals;
  final bool coreInstalled;
  final bool coreDownloading;
  final double coreDownloadProgress;

  /// When the active session was established, for uptime display. Null unless
  /// [status] is connected.
  final DateTime? connectedAt;

  /// Active local proxy port for the current connected session.
  final int? activePort;

  /// 1-based auto-reconnect attempt number, or 0 when not auto-reconnecting.
  final int reconnectAttempt;

  /// Total scheduled auto-reconnect attempts (e.g. 5).
  final int reconnectTotalAttempts;

  /// Seconds remaining until the next auto-reconnect attempt, or null when
  /// not waiting on a backoff timer.
  final int? reconnectCountdown;

  /// True when Kill Switch is currently blocking non-VPN traffic (including
  /// while auto-reconnecting after a crash or network drop).
  final bool killSwitchActive;

  /// Live observed effective routes per app key (lowercased `.app` bundle path
  /// or process name) from sing-box `/connections`.
  final Map<String, AppEffectiveRoute> appRoutes;

  bool get isConnected => status == ConnectionStatus.connected;

  bool get isBusy =>
      status == ConnectionStatus.connecting ||
      status == ConnectionStatus.disconnecting ||
      status == ConnectionStatus.reconnecting;

  bool get isWaitingAutoReconnect =>
      status == ConnectionStatus.reconnecting && reconnectCountdown != null;

  ConnectionUiState copyWith({
    ConnectionStatus? status,
    String? error,
    bool clearError = false,
    TrafficSample? traffic,
    TrafficTotals? totals,
    bool? coreInstalled,
    bool? coreDownloading,
    double? coreDownloadProgress,
    DateTime? connectedAt,
    bool clearConnectedAt = false,
    int? activePort,
    bool clearActivePort = false,
    int? reconnectAttempt,
    int? reconnectTotalAttempts,
    int? reconnectCountdown,
    bool clearReconnectCountdown = false,
    bool? killSwitchActive,
    Map<String, AppEffectiveRoute>? appRoutes,
  }) =>
      ConnectionUiState(
        status: status ?? this.status,
        error: clearError ? null : (error ?? this.error),
        traffic: traffic ?? this.traffic,
        totals: totals ?? this.totals,
        coreInstalled: coreInstalled ?? this.coreInstalled,
        coreDownloading: coreDownloading ?? this.coreDownloading,
        coreDownloadProgress: coreDownloadProgress ?? this.coreDownloadProgress,
        connectedAt: clearConnectedAt ? null : (connectedAt ?? this.connectedAt),
        activePort: (clearActivePort || clearConnectedAt)
            ? null
            : (activePort ?? this.activePort),
        reconnectAttempt: reconnectAttempt ?? this.reconnectAttempt,
        reconnectTotalAttempts:
            reconnectTotalAttempts ?? this.reconnectTotalAttempts,
        reconnectCountdown: clearReconnectCountdown
            ? null
            : (reconnectCountdown ?? this.reconnectCountdown),
        killSwitchActive: killSwitchActive ?? this.killSwitchActive,
        appRoutes: appRoutes ?? this.appRoutes,
      );

  @override
  List<Object?> get props => [
        status,
        error,
        traffic,
        totals,
        coreInstalled,
        coreDownloading,
        coreDownloadProgress,
        connectedAt,
        activePort,
        reconnectAttempt,
        reconnectTotalAttempts,
        reconnectCountdown,
        killSwitchActive,
        appRoutes,
      ];
}
