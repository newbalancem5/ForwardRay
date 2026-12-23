import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../settings/presentation/cubit/settings_cubit.dart';
import '../../domain/entities/proxy_node.dart';
import '../../domain/repositories/node_repository.dart';
import '../../domain/usecases/add_nodes_from_text.dart';
import '../../domain/usecases/delete_node.dart';
import '../../domain/usecases/get_nodes.dart';
import '../../domain/usecases/measure_latency.dart';
import '../../domain/usecases/rename_node.dart';

part 'nodes_state.dart';

class NodesCubit extends Cubit<NodesState> {
  NodesCubit({
    required GetNodes getNodes,
    required AddNodesFromText addNodesFromText,
    required DeleteNode deleteNode,
    required RenameNode renameNode,
    required MeasureLatency measureLatency,
    required SettingsCubit settingsCubit,
    NodeRepository? nodeRepository,
  })  : _getNodes = getNodes,
        _addNodesFromText = addNodesFromText,
        _deleteNode = deleteNode,
        _renameNode = renameNode,
        _measureLatency = measureLatency,
        _settings = settingsCubit,
        _nodeRepo = nodeRepository,
        super(const NodesState());

  final GetNodes _getNodes;
  final AddNodesFromText _addNodesFromText;
  final DeleteNode _deleteNode;
  final RenameNode _renameNode;
  final MeasureLatency _measureLatency;
  final SettingsCubit _settings;
  final NodeRepository? _nodeRepo;

  ProxyNode? get selectedNode {
    final id = _settings.settings.selectedNodeId;
    if (state.nodes.isEmpty) return null;
    for (final n in state.nodes) {
      if (n.id == id) return n;
    }
    return state.nodes.first;
  }

  ProxyNode? get fallbackNode {
    final id = _settings.settings.fallbackNodeId;
    if (id == null || state.nodes.isEmpty) return null;
    for (final n in state.nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  Future<void> load() async {
    final nodes = await _getNodes();
    emit(state.copyWith(nodes: nodes));
    await _ensureSelection(nodes);
  }

  /// Pushes an externally-updated node list into state (e.g. after a
  /// subscription refresh) and fixes selection.
  Future<void> replaceAll(List<ProxyNode> nodes) async {
    emit(state.copyWith(nodes: nodes));
    await _ensureSelection(nodes);
  }

  /// Imports links from [text], skipping duplicates. Returns added count.
  Future<int> addFromText(String text) async {
    final res = await addFromTextDetailed(text);
    return res.added;
  }

  /// Imports links from [text] and reports both added and skipped duplicate counts.
  Future<({int added, int duplicates})> addFromTextDetailed(String text) async {
    final result = await _addNodesFromText(text);
    emit(state.copyWith(nodes: result.nodes));
    await _ensureSelection(result.nodes);
    return (added: result.added, duplicates: result.duplicates);
  }

  Future<void> delete(String id) async {
    final nodes = await _deleteNode(id);
    emit(state.copyWith(nodes: nodes));
    if (_settings.settings.selectedNodeId == id) {
      await _settings.selectNode(nodes.isNotEmpty ? nodes.first.id : null);
    }
    if (_settings.settings.fallbackNodeId == id) {
      await _settings.save(_settings.settings.copyWith(clearFallbackNode: true));
    }
  }

  Future<void> rename(String id, String name) async {
    emit(state.copyWith(nodes: await _renameNode(id, name)));
  }

  /// Toggles favorite status for server [id] and persists it (5.2).
  Future<void> toggleFavorite(String id) async {
    final next = [
      for (final n in state.nodes)
        if (n.id == id) n.copyWith(isFavorite: !n.isFavorite) else n,
    ];
    emit(state.copyWith(nodes: next));
    await _nodeRepo?.saveNodes(next);
  }

  /// Sets or clears the backup/failover server (5.7).
  Future<void> setFallbackNode(String? id) async {
    await _settings.save(
      _settings.settings.copyWith(
        fallbackNodeId: id,
        clearFallbackNode: id == null,
      ),
    );
  }

  void setSearchQuery(String query) => emit(state.copyWith(searchQuery: query));
  void setFavoritesOnly(bool value) =>
      emit(state.copyWith(favoritesOnly: value));
  void setSortBy(NodeSortBy sortBy) => emit(state.copyWith(sortBy: sortBy));

  Future<void> ping(String id) async {
    final node = state.nodes.firstWhere((n) => n.id == id);
    final ms = await _measureLatency(node);
    if (!isClosed) {
      emit(state.copyWith(latencies: {...state.latencies, id: ms}));
    }
  }

  /// Bounded-concurrency parallel ping across all servers (5.4 & 5.5).
  Future<void> pingAll({int concurrency = 6}) async {
    if (state.pinging || state.nodes.isEmpty) return;
    emit(state.copyWith(pinging: true));
    try {
      await _measureLatency.batch(
        state.nodes,
        concurrency: concurrency,
        onResult: (id, ms) {
          if (!isClosed) {
            emit(state.copyWith(latencies: {...state.latencies, id: ms}));
          }
        },
      );
    } finally {
      if (!isClosed) emit(state.copyWith(pinging: false));
    }
  }

  /// Tests all servers (when [forcePing] or no latencies yet) and selects the
  /// lowest-latency reachable server (5.6).
  Future<ProxyNode?> selectBestServer({bool forcePing = true}) async {
    if (state.nodes.isEmpty) return null;
    if (forcePing || state.latencies.isEmpty) {
      await pingAll();
    }
    ProxyNode? best;
    int? bestMs;
    for (final n in state.nodes) {
      final ms = state.latencies[n.id];
      if (ms == null || ms < 0) continue;
      if (bestMs == null ||
          ms < bestMs ||
          (ms == bestMs && n.isFavorite && !(best?.isFavorite ?? false))) {
        best = n;
        bestMs = ms;
      }
    }
    if (best != null) {
      await _settings.selectNode(best.id);
    }
    return best;
  }

  /// Picks a failover server different from [excludeNodeId] (5.7):
  /// 1) Explicit user-chosen `fallbackNodeId` if present and different.
  /// 2) Lowest-latency reachable server different from [excludeNodeId].
  /// 3) First other server if none have been measured yet.
  ProxyNode? pickFailoverNode({required String excludeNodeId}) {
    final fb = fallbackNode;
    if (fb != null && fb.id != excludeNodeId) return fb;

    ProxyNode? bestMeasured;
    int? bestMs;
    ProxyNode? firstOther;
    for (final n in state.nodes) {
      if (n.id == excludeNodeId) continue;
      firstOther ??= n;
      final ms = state.latencies[n.id];
      if (ms != null && ms >= 0 && (bestMs == null || ms < bestMs)) {
        bestMs = ms;
        bestMeasured = n;
      }
    }
    return bestMeasured ?? firstOther;
  }

  Future<void> _ensureSelection(List<ProxyNode> nodes) async {
    final selected = _settings.settings.selectedNodeId;
    final exists = nodes.any((n) => n.id == selected);
    if (!exists) {
      await _settings.selectNode(nodes.isNotEmpty ? nodes.first.id : null);
    }
  }
}
