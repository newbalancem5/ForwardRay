import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injector.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../connection/presentation/cubit/connection_cubit.dart';
import '../../../settings/presentation/cubit/settings_cubit.dart';
import '../../data/datasources/config_file_importer.dart';
import '../../domain/entities/proxy_node.dart';
import '../cubit/nodes_cubit.dart';

class ServersPage extends StatefulWidget {
  const ServersPage({super.key});

  @override
  State<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends State<ServersPage> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _importText(BuildContext context, String text) async {
    final l = AppLocalizations.of(context);
    final res = await context.read<NodesCubit>().addFromTextDetailed(text);
    if (!context.mounted) return;
    if (res.duplicates > 0) {
      showSnack(context, l.serversAddedWithDupes(res.added, res.duplicates));
    } else if (res.added > 0) {
      showSnack(context, l.serversAdded(res.added));
    } else {
      showSnack(context, l.nothingParsed);
    }
  }

  Future<void> _importFromClipboard(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final data = await Clipboard.getData('text/plain');
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      if (context.mounted) showSnack(context, l.nothingParsed);
      return;
    }
    if (!context.mounted) return;
    await _importText(context, text);
  }

  Future<void> _importFromFile(BuildContext context) async {
    final importer = getIt.isRegistered<ConfigFileImporter>()
        ? getIt<ConfigFileImporter>()
        : const ConfigFileImporter();
    final content = await importer.pickAndReadTextFile();
    if (content == null || !context.mounted) return;
    await _importText(context, content);
  }

  Future<void> _importFromQr(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final importer = getIt.isRegistered<ConfigFileImporter>()
        ? getIt<ConfigFileImporter>()
        : const ConfigFileImporter();
    final decoded = await importer.pickAndDecodeQrImage();
    if (!context.mounted) return;
    if (decoded == null) {
      showSnack(context, l.qrDecodeFailed);
      return;
    }
    await _importText(context, decoded);
  }

  Future<void> _showAddDialog(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final text = await showDialog<String>(
      context: context,
      builder: (_) => TextPromptDialog(
        title: l.addFromLink,
        confirmLabel: l.add,
        hint: l.pasteLinkHint,
        minLines: 4,
        maxLines: 10,
        width: 460,
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    if (!context.mounted) return;
    await _importText(context, text);
  }

  Future<void> _selectBest(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final nodes = context.read<NodesCubit>();
    final connection = context.read<ConnectionCubit>();
    final best = await nodes.selectBestServer();
    if (!context.mounted) return;
    if (best == null) {
      showSnack(context, l.noReachableServer);
      return;
    }
    final ms = nodes.state.latencies[best.id] ?? 0;
    showSnack(context, l.bestServerSelected(best.name, ms));
    await connection.reconnectIfActive();
  }

  Future<void> _selectNode(BuildContext context, ProxyNode node) async {
    await context.read<SettingsCubit>().selectNode(node.id);
    if (!context.mounted) return;
    await context.read<ConnectionCubit>().reconnectIfActive();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PageScaffold(
      title: l.navServers,
      scrollable: false,
      actions: [
        BlocBuilder<NodesCubit, NodesState>(
          buildWhen: (a, b) => a.pinging != b.pinging || a.nodes.isEmpty != b.nodes.isEmpty,
          builder: (context, state) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: state.pinging || state.nodes.isEmpty
                    ? null
                    : () => _selectBest(context),
                icon: const Icon(Icons.auto_awesome, size: 17),
                label: Text(l.selectBestServer),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: state.pinging || state.nodes.isEmpty
                    ? null
                    : () => context.read<NodesCubit>().pingAll(),
                icon: state.pinging
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.speed, size: 18),
                label: Text(l.pingAll),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        MenuAnchor(
          builder: (context, controller, _) => OutlinedButton.icon(
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            icon: const Icon(Icons.download_outlined, size: 18),
            label: Text(l.importFromClipboard),
          ),
          menuChildren: [
            MenuItemButton(
              leadingIcon: const Icon(Icons.content_paste, size: 18),
              onPressed: () => _importFromClipboard(context),
              child: Text(l.importFromClipboard),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.insert_drive_file_outlined, size: 18),
              onPressed: () => _importFromFile(context),
              child: Text(l.importFromFile),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.qr_code_scanner, size: 18),
              onPressed: () => _importFromQr(context),
              child: Text(l.importFromQr),
            ),
          ],
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: () => _showAddDialog(context),
          icon: const Icon(Icons.add, size: 18),
          label: Text(l.addServer),
        ),
      ],
      child: BlocBuilder<SettingsCubit, SettingsState>(
        buildWhen: (a, b) =>
            a.settings.selectedNodeId != b.settings.selectedNodeId ||
            a.settings.fallbackNodeId != b.settings.fallbackNodeId,
        builder: (context, settingsState) {
          final selectedId = settingsState.settings.selectedNodeId;
          final fallbackId = settingsState.settings.fallbackNodeId;
          return BlocBuilder<NodesCubit, NodesState>(
            builder: (context, state) {
              if (state.nodes.isEmpty) {
                return _EmptyState(message: l.noServers);
              }
              final shown = state.visibleNodes;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _FilterBar(
                    controller: _searchController,
                    state: state,
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: shown.isEmpty
                        ? _EmptyState(message: l.noServers)
                        : ListView.separated(
                            itemCount: shown.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              final node = shown[i];
                              return _NodeCard(
                                node: node,
                                latency: state.latencies[node.id],
                                selected: node.id == selectedId,
                                isBackup: node.id == fallbackId,
                                onSelect: () => _selectNode(context, node),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.controller, required this.state});

  final TextEditingController controller;
  final NodesState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cubit = context.read<NodesCubit>();

    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: cubit.setSearchQuery,
            decoration: InputDecoration(
              hintText: l.searchServers,
              prefixIcon: const Icon(Icons.search, size: 19),
              isDense: true,
              suffixIcon: state.searchQuery.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        controller.clear();
                        cubit.setSearchQuery('');
                      },
                    ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        FilterChip(
          selected: state.favoritesOnly,
          onSelected: cubit.setFavoritesOnly,
          avatar: Icon(
            state.favoritesOnly ? Icons.star : Icons.star_border,
            size: 16,
          ),
          label: Text(l.favoritesOnly),
        ),
        const SizedBox(width: 10),
        DropdownButton<NodeSortBy>(
          value: state.sortBy,
          underline: const SizedBox.shrink(),
          onChanged: (v) {
            if (v != null) cubit.setSortBy(v);
          },
          items: [
            DropdownMenuItem(value: NodeSortBy.manual, child: Text(l.sortManual)),
            DropdownMenuItem(value: NodeSortBy.latency, child: Text(l.sortLatency)),
            DropdownMenuItem(value: NodeSortBy.name, child: Text(l.sortName)),
            DropdownMenuItem(value: NodeSortBy.country, child: Text(l.sortCountry)),
          ],
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.dns_outlined, size: 64, color: scheme.outline),
          const SizedBox(height: 16),
          SizedBox(
            width: 360,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

class _NodeCard extends StatelessWidget {
  const _NodeCard({
    required this.node,
    required this.latency,
    required this.selected,
    required this.isBackup,
    required this.onSelect,
  });

  final ProxyNode node;
  final int? latency;
  final bool selected;
  final bool isBackup;
  final VoidCallback onSelect;

  Future<void> _rename(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => TextPromptDialog(
        title: l.renameServer,
        confirmLabel: l.save,
        hint: node.displayServer,
        initialValue: node.name,
        width: 360,
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    if (!context.mounted) return;
    await context.read<NodesCubit>().rename(node.id, name.trim());
  }

  Future<void> _delete(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.confirmDeleteTitle),
        content: Text(l.confirmDeleteNode(node.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;
    final wasSelected = selected;
    final connection = context.read<ConnectionCubit>();
    await context.read<NodesCubit>().delete(node.id);
    if (wasSelected) {
      await connection.onSelectedNodeChangedAfterDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final country = node.effectiveCountry;

    return SectionCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? scheme.primary : Colors.transparent,
              width: 1.6,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_circle : Icons.radio_button_unchecked,
                color: selected ? scheme.primary : scheme.outline,
                size: 22,
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: node.isFavorite
                    ? l.removeFromFavorites
                    : l.addToFavorites,
                onPressed: () =>
                    context.read<NodesCubit>().toggleFavorite(node.id),
                icon: Icon(
                  node.isFavorite ? Icons.star : Icons.star_border,
                  color: node.isFavorite
                      ? const Color(0xFFE0A100)
                      : scheme.outline,
                  size: 20,
                ),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 6),
              _ProtocolBadge(label: node.protocol.label),
              if (country.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    country,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            node.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isBackup) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              l.backupServerBadge,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: scheme.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      node.displayServer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _LatencyIndicator(latency: latency),
              PopupMenuButton<String>(
                tooltip: '',
                icon: const Icon(Icons.more_vert),
                onSelected: (value) {
                  switch (value) {
                    case 'ping':
                      context.read<NodesCubit>().ping(node.id);
                    case 'backup':
                      context
                          .read<NodesCubit>()
                          .setFallbackNode(isBackup ? null : node.id);
                    case 'rename':
                      _rename(context);
                    case 'delete':
                      _delete(context);
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'ping',
                    child: Row(
                      children: [
                        const Icon(Icons.speed, size: 18),
                        const SizedBox(width: 10),
                        Text(l.testLatency),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'backup',
                    child: Row(
                      children: [
                        const Icon(Icons.shield_outlined, size: 18),
                        const SizedBox(width: 10),
                        Text(isBackup ? l.clearBackup : l.setAsBackup),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: [
                        const Icon(Icons.edit_outlined, size: 18),
                        const SizedBox(width: 10),
                        Text(l.renameServer),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline,
                            size: 18, color: scheme.error),
                        const SizedBox(width: 10),
                        Text(l.deleteServer,
                            style: TextStyle(color: scheme.error)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProtocolBadge extends StatelessWidget {
  const _ProtocolBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _LatencyIndicator extends StatelessWidget {
  const _LatencyIndicator({required this.latency});
  final int? latency;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = latencyColor(latency, scheme);
    final String text;
    if (latency == null) {
      text = l.untested;
    } else if (latency! < 0) {
      text = l.timeout;
    } else {
      text = l.ms(latency!);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}
