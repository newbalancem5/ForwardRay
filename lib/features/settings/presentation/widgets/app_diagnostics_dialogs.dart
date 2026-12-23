import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injector.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../connection/domain/entities/active_connection.dart';
import '../../../connection/presentation/cubit/connection_cubit.dart';
import '../../data/datasources/app_process_diagnostics.dart';
import '../../data/datasources/running_apps_lister.dart';
import '../cubit/settings_cubit.dart';

/// Displays child/helper processes for a selected app (e.g. Antigravity,
/// Antigravity Helper, language_server), whether each matches the per-app rule,
/// and its actual observed route from sing-box.
class AppProcessDiagnosticsDialog extends StatefulWidget {
  const AppProcessDiagnosticsDialog({super.key, required this.appEntry});

  final String appEntry;

  static Future<void> show(BuildContext context, String appEntry) {
    return showDialog<void>(
      context: context,
      builder: (_) => AppProcessDiagnosticsDialog(appEntry: appEntry),
    );
  }

  @override
  State<AppProcessDiagnosticsDialog> createState() =>
      _AppProcessDiagnosticsDialogState();
}

class _AppProcessDiagnosticsDialogState
    extends State<AppProcessDiagnosticsDialog> {
  AppDiagnosticsReport? _report;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final diag = getIt.isRegistered<AppProcessDiagnostics>()
          ? getIt<AppProcessDiagnostics>()
          : AppProcessDiagnostics();
      final connection = context.read<ConnectionCubit>();
      final settings = context.read<SettingsCubit>().settings;
      final conns = await connection.fetchActiveConnections();
      final report = await diag.inspect(
        appEntry: widget.appEntry,
        settings: settings,
        activeConnections: conns,
        isVpnConnected: connection.isConnected,
      );
      if (mounted) setState(() => _report = report);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final label = RunningAppsLister.label(widget.appEntry);
    final report = _report;

    return AlertDialog(
      title: Text(l.appDiagnosticsTitle(label)),
      content: SizedBox(
        width: 560,
        height: 400,
        child: _loading && report == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    widget.appEntry,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (report?.hasSystemProxyBypassRisk == true) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 18,
                            color: scheme.onTertiaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l.appDiagnosticsProxyWarning,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Expanded(
                    child: report == null || report.processes.isEmpty
                        ? Center(
                            child: Text(
                              l.appDiagnosticsEmpty,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: scheme.onSurfaceVariant),
                            ),
                          )
                        : ListView.separated(
                            itemCount: report.processes.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, i) {
                              final p = report.processes[i];
                              return ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${p.name}  (PID ${p.pid})',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    _RouteBadge(route: p.effectiveRoute),
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.executablePath,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      p.matchesPerAppRule
                                          ? '✓ ${l.ruleMatched}'
                                          : '✗ ${l.ruleNotMatched}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: p.matchesPerAppRule
                                            ? const Color(0xFF2BBF6A)
                                            : scheme.error,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.close),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _refresh,
          icon: const Icon(Icons.refresh, size: 18),
          label: Text(l.refresh),
        ),
      ],
    );
  }
}

/// Shows live active connections reported by sing-box's Clash API with each
/// process's actual outbound route (`proxy` vs `direct`).
class LiveAppRoutesDialog extends StatefulWidget {
  const LiveAppRoutesDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const LiveAppRoutesDialog(),
    );
  }

  @override
  State<LiveAppRoutesDialog> createState() => _LiveAppRoutesDialogState();
}

class _LiveAppRoutesDialogState extends State<LiveAppRoutesDialog> {
  List<ActiveConnection>? _conns;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final list =
          await context.read<ConnectionCubit>().fetchActiveConnections();
      if (mounted) setState(() => _conns = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final conns = _conns;

    return AlertDialog(
      title: Text(l.activeConnectionsTitle),
      content: SizedBox(
        width: 580,
        height: 420,
        child: _loading && conns == null
            ? const Center(child: CircularProgressIndicator())
            : conns == null || conns.isEmpty
                ? Center(
                    child: Text(
                      l.noActiveConnections,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    itemCount: conns.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final c = conns[i];
                      final route = c.isProxied
                          ? AppEffectiveRoute.proxy
                          : c.isDirect
                              ? AppEffectiveRoute.direct
                              : AppEffectiveRoute.unknown;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.processName.isEmpty
                                    ? c.target
                                    : '${c.processName}  →  ${c.target}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _RouteBadge(route: route),
                          ],
                        ),
                        subtitle: Text(
                          '${c.network.toUpperCase()}  ·  ↑${formatBytes(c.upload)} ↓${formatBytes(c.download)}'
                          '${c.rule.isNotEmpty ? '  ·  ${c.rule}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.close),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _refresh,
          icon: const Icon(Icons.refresh, size: 18),
          label: Text(l.refresh),
        ),
      ],
    );
  }
}

class _RouteBadge extends StatelessWidget {
  const _RouteBadge({required this.route});

  final AppEffectiveRoute route;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final (label, color) = switch (route) {
      AppEffectiveRoute.proxy => (
          l.routeEffectiveProxy,
          const Color(0xFF2BBF6A),
        ),
      AppEffectiveRoute.direct => (
          l.routeEffectiveDirect,
          Theme.of(context).colorScheme.outline,
        ),
      AppEffectiveRoute.mixed => (
          l.routeEffectiveMixed,
          const Color(0xFFE08A1E),
        ),
      AppEffectiveRoute.unknown => (
          l.routeEffectiveUnknown,
          Theme.of(context).colorScheme.outline,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
