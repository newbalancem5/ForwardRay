import '../../domain/entities/proxy_node.dart';
import '../../domain/repositories/node_repository.dart';
import '../datasources/link_parser.dart';
import '../datasources/node_local_datasource.dart';
import '../datasources/protocol_pinger.dart';
import '../datasources/tcp_pinger.dart';

class NodeRepositoryImpl implements NodeRepository {
  NodeRepositoryImpl({
    required NodeLocalDataSource local,
    required LinkParser parser,
    required TcpPinger pinger,
    ProtocolPinger? protocolPinger,
  })  : _local = local,
        _parser = parser,
        _pinger = pinger,
        _protocolPinger = protocolPinger;

  final NodeLocalDataSource _local;
  final LinkParser _parser;
  final TcpPinger _pinger;
  final ProtocolPinger? _protocolPinger;

  @override
  Future<List<ProxyNode>> getNodes() => _local.read();

  @override
  Future<void> saveNodes(List<ProxyNode> nodes) => _local.write(nodes);

  @override
  List<ProxyNode> parse(String text) => _parser.parseMany(text);

  @override
  Future<int> measureLatency(ProxyNode node) {
    if (_protocolPinger != null) {
      return _protocolPinger.measureOne(node);
    }
    return _pinger.measure(node.server, node.port);
  }

  @override
  Future<Map<String, int>> measureLatenciesBatch(
    List<ProxyNode> nodes, {
    int concurrency = ProtocolPinger.defaultConcurrency,
    void Function(String nodeId, int latencyMs)? onResult,
  }) {
    if (_protocolPinger != null) {
      return _protocolPinger.measureBatch(
        nodes,
        concurrency: concurrency,
        onResult: onResult,
      );
    }
    return ProtocolPinger.runBoundedPool<ProxyNode, int>(
      items: nodes,
      concurrency: concurrency,
      keyOf: (n) => n.id,
      worker: (n) => _pinger.measure(n.server, n.port),
      onItemDone: (n, ms) => onResult?.call(n.id, ms),
    );
  }
}
