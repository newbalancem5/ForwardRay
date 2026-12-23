import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../settings/domain/entities/app_settings.dart';
import '../connection_labels.dart';
import '../widgets/animated_power_button.dart';
import '../widgets/network_diagnostics_dialog.dart';
import '../widgets/session_address.dart';
import '../widgets/session_traffic.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/common.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../proxy/domain/entities/proxy_node.dart';
import '../../../proxy/presentation/cubit/nodes_cubit.dart';
import '../../../settings/presentation/cubit/settings_cubit.dart';
import '../../domain/entities/connection_status.dart';
import '../cubit/connection_cubit.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    this.compact = false,
    this.onCompact,
    this.onRoutes,
  });
  final bool compact;
  final VoidCallback? onCompact, onRoutes;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 16 : 28,
              compact ? 6 : 14,
              compact ? 8 : 20,
              0,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    compact ? 'ForwardRay' : l.navHome,
                    style:
                        (compact
                                ? Theme.of(context).textTheme.titleMedium
                                : Theme.of(context).textTheme.headlineSmall)
                            ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: l.networkDiagnostics,
                  onPressed: () => NetworkDiagnosticsDialog.show(context),
                  icon: const Icon(Icons.network_check, size: 20),
                ),
                IconButton(
                  tooltip: compact ? l.fullWindow : l.compactWindow,
                  onPressed: onCompact,
                  icon: Icon(
                    compact ? Icons.open_in_full : Icons.close_fullscreen,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 24,
                0,
                compact ? 12 : 24,
                16,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: BlocBuilder<ConnectionCubit, ConnectionUiState>(
                    buildWhen: (a, b) =>
                        a.status != b.status ||
                        a.reconnectAttempt != b.reconnectAttempt ||
                        a.reconnectTotalAttempts != b.reconnectTotalAttempts ||
                        a.reconnectCountdown != b.reconnectCountdown ||
                        a.connectedAt != b.connectedAt ||
                        a.error != b.error ||
                        a.coreInstalled != b.coreInstalled ||
                        a.coreDownloading != b.coreDownloading ||
                        a.coreDownloadProgress != b.coreDownloadProgress ||
                        a.killSwitchActive != b.killSwitchActive,
                    builder: (context, state) {
                      final status = state.status;
                      final quiet = MediaQuery.disableAnimationsOf(context);
                      final small =
                          compact || MediaQuery.sizeOf(context).height < 630;
                      final scheme = Theme.of(context).colorScheme;
                      final hint = switch (status) {
                        ConnectionStatus.connected => l.tapToDisconnect,
                        ConnectionStatus.disconnecting => l.stopProxy,
                        ConnectionStatus.connecting => l.startProxy,
                        ConnectionStatus.reconnecting => l.tapToCancelReconnect,
                        ConnectionStatus.error => l.retryConnection,
                        ConnectionStatus.disconnected => l.tapToConnect,
                      };
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: AnimatedPowerButton(
                              size: compact
                                  ? 150
                                  : small
                                  ? 158
                                  : 194,
                              status: status,
                              onTap: () =>
                                  context.read<ConnectionCubit>().toggle(),
                            ),
                          ),
                          Semantics(
                            liveRegion: true,
                            child: AnimatedSwitcher(
                              duration: quiet
                                  ? Duration.zero
                                  : const Duration(milliseconds: 200),
                              child: Text(
                                status.label(l),
                                key: ValueKey(status),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: status == ConnectionStatus.error
                                          ? statusColor(status)
                                          : null,
                                    ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          DefaultTextStyle.merge(
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 13,
                              height: 1.4,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 9,
                              children: [
                                if (state.connectedAt != null)
                                  _Uptime(state.connectedAt!),
                                if (state.connectedAt == null || !compact)
                                  Text(hint),
                              ],
                            ),
                          ),
                          if (state.activePort != null)
                            Center(
                              child: SessionAddress(
                                key: ValueKey(state.connectedAt),
                                port: state.activePort!,
                              ),
                            )
                          else
                            const SizedBox(height: 44),
                          if (!state.coreInstalled) ...[
                            _CoreSetupCard(state: state),
                            const SizedBox(height: 12),
                          ],
                          if (state.killSwitchActive && !state.isConnected)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 12),
                              child: _KillSwitchBanner(),
                            ),
                          if (status == ConnectionStatus.reconnecting &&
                              state.reconnectAttempt > 0)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _AutoReconnectBanner(state: state),
                            ),
                          if (status == ConnectionStatus.error &&
                              state.error != null &&
                              state.error != 'CORE_NOT_FOUND')
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _ErrorBanner(
                                message: _mapError(l, state.error!),
                              ),
                            ),
                          SectionCard(
                            padding: EdgeInsets.zero,
                            child: Column(
                              children: [
                                _SelectedServerCard(compact: compact),
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                ),
                                _RouteSummary(
                                  onTap: onRoutes,
                                  compact: compact,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          SessionTraffic(
                            compact: compact,
                            started: state.connectedAt,
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _mapError(AppLocalizations l, String error) {
    if (error.startsWith('CORE_EXITED:')) {
      final code = int.tryParse(error.substring('CORE_EXITED:'.length)) ?? -1;
      return l.coreExitedUnexpectedly(code);
    }
    return switch (error) {
      'NO_NODE' => l.noServerSelected,
      'CORE_NOT_FOUND' => l.coreNotInstalled,
      'PROXY_UNREACHABLE' => l.serverUnreachable,
      'ELEVATION_CANCELLED' => l.elevationCancelled,
      _ => error,
    };
  }
}

class _KillSwitchBanner extends StatelessWidget {
  const _KillSwitchBanner();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.shield_outlined, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l.killSwitchActiveBanner,
              style: TextStyle(
                color: scheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () => context.read<ConnectionCubit>().disconnect(),
            child: Text(l.disableKillSwitch),
          ),
        ],
      ),
    );
  }
}

class _AutoReconnectBanner extends StatelessWidget {
  const _AutoReconnectBanner({required this.state});

  final ConnectionUiState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final countdown = state.reconnectCountdown;
    final message = countdown != null
        ? l.reconnectingIn(
            state.reconnectAttempt,
            state.reconnectTotalAttempts,
            countdown,
          )
        : l.reconnectingAttempt(
            state.reconnectAttempt,
            state.reconnectTotalAttempts,
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.sync, color: scheme.onTertiaryContainer, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => context.read<ConnectionCubit>().cancelReconnect(),
            child: Text(l.cancel),
          ),
        ],
      ),
    );
  }
}

class _Uptime extends StatefulWidget {
  const _Uptime(this.started);
  final DateTime started;
  @override
  State<_Uptime> createState() => _UptimeState();
}

class _UptimeState extends State<_Uptime> {
  late final Timer _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(widget.started);
    String two(int v) => v.toString().padLeft(2, '0');
    return Tooltip(
      message: AppLocalizations.of(context).sessionTime,
      child: Text(
        '${two(elapsed.inHours)}:${two(elapsed.inMinutes % 60)}:${two(elapsed.inSeconds % 60)}',
        style: const TextStyle(
          fontFeatures: [FontFeature.tabularFigures()],
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _RouteSummary extends StatelessWidget {
  const _RouteSummary({required this.onTap, required this.compact});
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = context.watch<SettingsCubit>().settings;
    final mode = switch (s.routingMode) {
      RoutingMode.global => l.modeGlobal,
      RoutingMode.direct => l.modeDirect,
      RoutingMode.rule => l.modeRule,
    };
    final count = s.perAppApps.toSet().length;
    final apps = s.perAppMode == PerAppMode.off || count == 0
        ? l.perAppModeOff
        : '${s.perAppMode == PerAppMode.include ? l.perAppModeInclude : l.perAppModeExclude} · $count';
    final summary = s.routingMode == RoutingMode.direct
        ? l.directMode
        : '$mode · $apps';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: compact ? 9 : 12,
          horizontal: 16,
        ),
        child: Row(
          children: [
            const _Symbol(Icons.alt_route_rounded),
            const SizedBox(width: 12),
            Expanded(
              child: _Detail(label: l.routingMode, value: summary),
            ),
            const Icon(Icons.chevron_right, size: 19),
          ],
        ),
      ),
    );
  }
}

class _Symbol extends StatelessWidget {
  const _Symbol(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: color, size: 19),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ],
  );
}

class _SelectedServerCard extends StatelessWidget {
  const _SelectedServerCard({required this.compact});
  final bool compact;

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
    final nodes = context.watch<NodesCubit>();
    context.select<SettingsCubit, String?>((c) => c.settings.selectedNodeId);
    final node = nodes.selectedNode;
    final latency = nodes.state.latencies[node?.id];
    return InkWell(
      onTap: () => _openPicker(context),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: compact ? 9 : 12,
          horizontal: 16,
        ),
        child: Row(
          children: [
            const _Symbol(Icons.dns_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: _Detail(
                label: node == null
                    ? l.selectedServer
                    : '${l.selectedServer} · ${node.protocol.label}',
                value: node?.name ?? l.noServerSelected,
              ),
            ),
            if (node != null && compact && latency == null)
              IconButton(
                tooltip: l.testLatency,
                onPressed: () => nodes.ping(node.id),
                icon: const Icon(Icons.network_check, size: 19),
              )
            else if (node != null)
              TextButton.icon(
                onPressed: () => nodes.ping(node.id),
                icon: const Icon(Icons.network_check, size: 17),
                label: Text(
                  latency == null
                      ? l.testLatency
                      : latency < 0
                      ? l.timeout
                      : l.ms(latency),
                  style: TextStyle(
                    fontSize: 12,
                    color: latency == null
                        ? null
                        : latencyColor(latency, Theme.of(context).colorScheme),
                  ),
                ),
              ),
            const Icon(Icons.chevron_right, size: 19),
          ],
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
    if (settings.settings.selectedNodeId == node.id) return;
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
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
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
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      node.displayServer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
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
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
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
    final pct = (state.coreDownloadProgress * 100)
        .clamp(0, 100)
        .toStringAsFixed(0);
    final err = state.error;
    final showError =
        !downloading &&
        err != null &&
        err != 'CORE_NOT_FOUND' &&
        err != 'NO_NODE';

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
            child: Icon(
              Icons.download_for_offline_outlined,
              color: scheme.onTertiaryContainer,
            ),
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
                  Text(
                    '$pct%',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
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
