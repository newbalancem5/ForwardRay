part of 'nodes_cubit.dart';

enum NodeSortBy { manual, latency, name, country }

class NodesState extends Equatable {
  const NodesState({
    this.nodes = const [],
    this.latencies = const {},
    this.pinging = false,
    this.searchQuery = '',
    this.favoritesOnly = false,
    this.sortBy = NodeSortBy.manual,
  });

  final List<ProxyNode> nodes;
  final Map<String, int?> latencies;
  final bool pinging;
  final String searchQuery;
  final bool favoritesOnly;
  final NodeSortBy sortBy;

  /// Filtered and sorted view of [nodes] for the Servers page.
  List<ProxyNode> get visibleNodes {
    final q = searchQuery.trim().toLowerCase();
    var list = nodes.where((n) {
      if (favoritesOnly && !n.isFavorite) return false;
      if (q.isEmpty) return true;
      return n.name.toLowerCase().contains(q) ||
          n.server.toLowerCase().contains(q) ||
          n.effectiveCountry.toLowerCase().contains(q) ||
          n.protocol.label.toLowerCase().contains(q);
    }).toList();

    switch (sortBy) {
      case NodeSortBy.manual:
        // Favorites floated gently to top while keeping manual order within groups.
        list.sort((a, b) {
          if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
          return 0;
        });
      case NodeSortBy.latency:
        int score(ProxyNode n) {
          final ms = latencies[n.id];
          if (ms == null) return 1 << 29;
          if (ms < 0) return 1 << 30;
          return ms;
        }
        list.sort((a, b) => score(a).compareTo(score(b)));
      case NodeSortBy.name:
        list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case NodeSortBy.country:
        list.sort((a, b) {
          final ca = a.effectiveCountry;
          final cb = b.effectiveCountry;
          if (ca.isEmpty && cb.isEmpty) {
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
          if (ca.isEmpty) return 1;
          if (cb.isEmpty) return -1;
          final cmp = ca.compareTo(cb);
          return cmp != 0
              ? cmp
              : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
    }
    return list;
  }

  NodesState copyWith({
    List<ProxyNode>? nodes,
    Map<String, int?>? latencies,
    bool? pinging,
    String? searchQuery,
    bool? favoritesOnly,
    NodeSortBy? sortBy,
  }) =>
      NodesState(
        nodes: nodes ?? this.nodes,
        latencies: latencies ?? this.latencies,
        pinging: pinging ?? this.pinging,
        searchQuery: searchQuery ?? this.searchQuery,
        favoritesOnly: favoritesOnly ?? this.favoritesOnly,
        sortBy: sortBy ?? this.sortBy,
      );

  @override
  List<Object?> get props => [
        nodes,
        latencies,
        pinging,
        searchQuery,
        favoritesOnly,
        sortBy,
      ];
}
