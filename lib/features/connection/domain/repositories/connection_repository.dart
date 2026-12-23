import '../../../proxy/domain/entities/proxy_node.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../entities/active_connection.dart';
import '../entities/traffic.dart';

/// Controls the proxy core process, system proxy and live traffic.
abstract class ConnectionRepository {
  /// Builds the config, starts the core, waits for it, verifies real internet
  /// reachability through the server, and applies the system proxy.
  /// Throws a [Failure] on any error.
  Future<void> connect(ProxyNode node, AppSettings settings);

  /// Tears down the system proxy (unless [preserveKillSwitch] is true while
  /// recovering from an unexpected core crash with Kill Switch armed) and
  /// stops the core.
  Future<void> disconnect({bool preserveKillSwitch = false});

  /// Whether Kill Switch is currently blocking non-VPN traffic.
  bool get isKillSwitchActive;

  /// Live up/down speed (bytes per second) from the Clash API.
  Stream<TrafficSample> watchTraffic();

  /// Cumulative totals since connect.
  Future<TrafficTotals> getTotals();

  /// Active connections reported by the core (for per-app route inspection).
  Future<List<ActiveConnection>> getActiveConnections();

  /// Emits the exit code when sing-box exits unexpectedly (not via disconnect).
  Stream<int> watchUnexpectedExit();

  /// Verifies real internet connectivity through the active proxy outbound.
  Future<bool> checkConnectivity();

  /// Re-applies the system proxy to any newly active OS network services.
  Future<void> reapplySystemProxy();

  /// Whether a usable sing-box binary is available.
  Future<bool> isCoreInstalled();

  /// Installs a sing-box binary from [sourcePath].
  Future<void> installCore(String sourcePath);

  /// Downloads + installs the pinned sing-box core, reporting 0..1 progress.
  Future<void> downloadCore({void Function(double progress)? onProgress});
}
