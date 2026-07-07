import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../proxy/domain/entities/proxy_node.dart';
import '../../../proxy/presentation/cubit/nodes_cubit.dart';
import '../../../settings/presentation/cubit/settings_cubit.dart';
import '../../domain/entities/connection_status.dart';
import '../cubit/connection_cubit.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PageScaffold(
      title: l.navHome,
      scrollable: true,
      child: BlocBuilder<ConnectionCubit, ConnectionUiState>(
        builder: (context, state) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 12),
                  Center(child: _ConnectButton(status: state.status)),
                  const SizedBox(height: 16),
                  Center(
                    child: Text(
                      state.status == ConnectionStatus.connected
                          ? l.tapToDisconnect
                          : l.tapToConnect,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (!state.coreInstalled) ...[
                    _CoreSetupCard(state: state),
                    const SizedBox(height: 16),
                  ],
                  if (state.status == ConnectionStatus.error &&
                      state.error != null &&
                      state.error != 'CORE_NOT_FOUND')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _ErrorBanner(message: _mapError(l, state.error!)),
                    ),
                  const _SelectedServerCard(),
                  const SizedBox(height: 16),
                  _TrafficGrid(state: state),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _mapError(AppLocalizations l, String error) => switch (error) {
        'NO_NODE' => l.noServerSelected,
        'CORE_NOT_FOUND' => l.coreNotInstalled,
        _ => error,
      };
}

class _ConnectButton extends StatelessWidget {
  const _ConnectButton({required this.status});

  final ConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final isConnected = status == ConnectionStatus.connected;
    final isConnecting = status == ConnectionStatus.connecting;

    final Color color = switch (status) {
      ConnectionStatus.connected => AppTheme.connectedColor,
      ConnectionStatus.connecting => AppTheme.seed,
      _ => AppTheme.seed.withValues(alpha: 0.85),
    };

    final label = switch (status) {
      ConnectionStatus.connected => l.statusConnected,
      ConnectionStatus.connecting => l.connecting,
      _ => l.statusDisconnected,
    };

    return Semantics(
      button: true,
      label: isConnected ? l.disconnect : l.connect,
      child: GestureDetector(
        onTap: isConnecting
            ? null
            : () => context.read<ConnectionCubit>().toggle(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          width: 180,
          height: 180,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.45),
                blurRadius: 36,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isConnecting)
                const SizedBox(
                  width: 46,
                  height: 46,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    valueColor: AlwaysStoppedAnimation(Colors.white),
                  ),
                )
              else
                const Icon(Icons.power_settings_new,
                    size: 56, color: Colors.white),
              const SizedBox(height: 12),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectedServerCard extends StatelessWidget {
  const _SelectedServerCard();

  Future<void> _openPicker(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ServerPickerSheet(
        nodes: context.read<NodesCubit>(),
        settings: context.read<SettingsCubit>(),
        connection: context.read<ConnectionCubit>(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Rebuild when nodes or the selection (in settings) change.
    context.watch<NodesCubit>();
    context.watch<SettingsCubit>();
    final node = context.read<NodesCubit>().selectedNode;
    final scheme = Theme.of(context).colorScheme;

    return SectionCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => _openPicker(context),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.dns, color: scheme.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.selectedServer,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      node?.name ?? l.noServerSelected,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    if (node != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        node.displayServer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              if (node != null) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    node.protocol.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Tooltip(
                message: l.tapToChangeServer,
                child: Icon(Icons.unfold_more, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet that lists all servers for quick switching from the home page.
/// Selecting one persists the choice and reconnects if a session is active.
class _ServerPickerSheet extends StatelessWidget {
  const _ServerPickerSheet({
    required this.nodes,
    required this.settings,
    required this.connection,
  });

  final NodesCubit nodes;
  final SettingsCubit settings;
  final ConnectionCubit connection;

  Future<void> _select(BuildContext context, ProxyNode node) async {
    Navigator.of(context).pop();
    await settings.selectNode(node.id);
    await connection.reconnectIfActive();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.of(context).size.height * 0.7;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l.selectServer,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            Flexible(
              child: BlocBuilder<SettingsCubit, SettingsState>(
                bloc: settings,
                buildWhen: (a, b) =>
                    a.settings.selectedNodeId != b.settings.selectedNodeId,
                builder: (context, s) {
                  final selectedId = s.settings.selectedNodeId;
                  return BlocBuilder<NodesCubit, NodesState>(
                    bloc: nodes,
                    builder: (context, ns) {
                      if (ns.nodes.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                          child: Text(
                            l.noServerSelected,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        );
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        itemCount: ns.nodes.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final node = ns.nodes[i];
                          return _PickerTile(
                            node: node,
                            latency: ns.latencies[node.id],
                            selected: node.id == selectedId,
                            onTap: () => _select(context, node),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.node,
    required this.latency,
    required this.selected,
    required this.onTap,
  });

  final ProxyNode node;
  final int? latency;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = latencyColor(latency, scheme);
    final String latencyText = latency == null
        ? l.untested
        : latency! < 0
            ? l.timeout
            : l.ms(latency!);

    return SectionCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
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
                size: 20,
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  node.protocol.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      node.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      node.displayServer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                latencyText,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrafficGrid extends StatelessWidget {
  const _TrafficGrid({required this.state});

  final ConnectionUiState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tiles = [
      StatTile(
        icon: Icons.arrow_upward,
        label: l.uploadSpeed,
        value: formatSpeed(state.traffic.up),
        color: const Color(0xFFE0593F),
      ),
      StatTile(
        icon: Icons.arrow_downward,
        label: l.downloadSpeed,
        value: formatSpeed(state.traffic.down),
        color: const Color(0xFF2BBF6A),
      ),
      StatTile(
        icon: Icons.upload,
        label: l.totalUp,
        value: formatBytes(state.totals.up),
      ),
      StatTile(
        icon: Icons.download,
        label: l.totalDown,
        value: formatBytes(state.totals.down),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth < 560;
        final perRow = twoCols ? 2 : 4;
        const spacing = 12.0;
        const tileHeight = 84.0; // fixed so all tiles match, even with 2-line labels
        final itemWidth =
            (constraints.maxWidth - spacing * (perRow - 1)) / perRow;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final t in tiles)
              SizedBox(width: itemWidth, height: tileHeight, child: t),
          ],
        );
      },
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown when the sing-box core isn't installed: one-tap download with progress.
class _CoreSetupCard extends StatelessWidget {
  const _CoreSetupCard({required this.state});

  final ConnectionUiState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final downloading = state.coreDownloading;
    final pct = (state.coreDownloadProgress * 100).clamp(0, 100).toStringAsFixed(0);
    final err = state.error;
    final showError =
        !downloading && err != null && err != 'CORE_NOT_FOUND' && err != 'NO_NODE';

    return SectionCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.download_for_offline_outlined,
                color: scheme.onTertiaryContainer),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  downloading ? l.downloadingCore : l.coreNotInstalled,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (downloading) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: state.coreDownloadProgress == 0
                          ? null
                          : state.coreDownloadProgress,
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('$pct%',
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant)),
                ] else if (showError) ...[
                  const SizedBox(height: 4),
                  Text(
                    err,
                    style: TextStyle(fontSize: 12, color: scheme.error),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (!downloading)
            FilledButton.icon(
              onPressed: () => context.read<ConnectionCubit>().downloadCore(),
              icon: const Icon(Icons.download, size: 18),
              label: Text(l.downloadCore),
            ),
        ],
      ),
    );
  }
}
