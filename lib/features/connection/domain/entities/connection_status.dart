/// Lifecycle state of the proxy connection.
enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
  disconnecting,
  reconnecting,
  error,
}
