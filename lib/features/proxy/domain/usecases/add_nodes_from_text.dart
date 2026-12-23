import '../entities/proxy_node.dart';
import '../repositories/node_repository.dart';

/// Parses links from text, deduplicates against existing servers (and within
/// the imported batch), appends new nodes and persists them.
class AddNodesFromText {
  const AddNodesFromText(this._repo);
  final NodeRepository _repo;

  Future<({List<ProxyNode> nodes, int added, int duplicates})> call(
    String text,
  ) async {
    final parsed = _repo.parse(text);
    final current = await _repo.getNodes();
    final seen = current.map((n) => n.dedupeKey).toSet();

    final fresh = <ProxyNode>[];
    var duplicates = 0;
    for (final node in parsed) {
      if (seen.add(node.dedupeKey)) {
        fresh.add(node);
      } else {
        duplicates++;
      }
    }

    final next = [...current, ...fresh];
    if (fresh.isNotEmpty) {
      await _repo.saveNodes(next);
    }
    return (nodes: next, added: fresh.length, duplicates: duplicates);
  }
}
