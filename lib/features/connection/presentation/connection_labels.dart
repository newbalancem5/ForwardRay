import '../../../l10n/app_localizations.dart';
import '../domain/entities/connection_status.dart';

extension ConnectionLabels on ConnectionStatus {
  bool get tapLocked =>
      this == ConnectionStatus.connecting ||
      this == ConnectionStatus.disconnecting;

  bool get busy => tapLocked || this == ConnectionStatus.reconnecting;

  String action(AppLocalizations l) => switch (this) {
    ConnectionStatus.connected => l.disconnect,
    ConnectionStatus.reconnecting => l.cancelReconnect,
    ConnectionStatus.connecting || ConnectionStatus.disconnecting => label(l),
    ConnectionStatus.error => l.retryConnection,
    ConnectionStatus.disconnected => l.connect,
  };

  String label(AppLocalizations l) => switch (this) {
    ConnectionStatus.connecting => l.connecting,
    ConnectionStatus.connected => l.statusConnected,
    ConnectionStatus.disconnected => l.statusDisconnected,
    ConnectionStatus.disconnecting => l.disconnecting,
    ConnectionStatus.reconnecting => l.reconnecting,
    ConnectionStatus.error => l.statusError,
  };
}
