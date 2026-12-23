import '../entities/proxy_node.dart';
import '../repositories/node_repository.dart';

class MeasureLatency {
  const MeasureLatency(this._repo);
  final NodeRepository _repo;

  Future<int> call(ProxyNode node) => _repo.measureLatency(node);

  Future<Map<String, int>> batch(
    List<ProxyNode> nodes, {
    int concurrency = 6,
    void Function(String nodeId, int latencyMs)? onResult,
  }) =>
      _repo.measureLatenciesBatch(
        nodes,
        concurrency: concurrency,
        onResult: onResult,
      );
}
