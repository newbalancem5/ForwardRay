import '../entities/proxy_node.dart';

/// Persistence + parsing + latency for proxy nodes.
abstract class NodeRepository {
  Future<List<ProxyNode>> getNodes();
  Future<void> saveNodes(List<ProxyNode> nodes);

  /// Parses share links / base64 subscription text into nodes.
  List<ProxyNode> parse(String text);

  /// Real protocol (or TCP fallback) latency in ms, or -1 on failure.
  Future<int> measureLatency(ProxyNode node);

  /// Bounded-concurrency batch latency probe across [nodes].
  Future<Map<String, int>> measureLatenciesBatch(
    List<ProxyNode> nodes, {
    int concurrency = 6,
    void Function(String nodeId, int latencyMs)? onResult,
  }) async {
    final results = <String, int>{};
    for (final n in nodes) {
      final ms = await measureLatency(n);
      results[n.id] = ms;
      onResult?.call(n.id, ms);
    }
    return results;
  }
}
