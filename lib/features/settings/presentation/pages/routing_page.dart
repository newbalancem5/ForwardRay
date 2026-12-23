import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/widgets/common.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../connection/domain/entities/active_connection.dart';
import '../../../connection/presentation/cubit/connection_cubit.dart';
import '../../../connection/presentation/widgets/network_diagnostics_dialog.dart';
import '../../data/datasources/running_apps_lister.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/routing_presets.dart';
import '../../domain/entities/routing_profile.dart';
import '../../domain/entities/routing_rule.dart';
import '../cubit/settings_cubit.dart';
import '../widgets/app_diagnostics_dialogs.dart';

class RoutingPage extends StatelessWidget {
  const RoutingPage({super.key});

  String _modeLabel(AppLocalizations l, RoutingMode mode) => switch (mode) {
        RoutingMode.global => l.modeGlobal,
        RoutingMode.rule => l.modeRule,
        RoutingMode.direct => l.modeDirect,
      };

  IconData _modeIcon(RoutingMode mode) => switch (mode) {
        RoutingMode.global => Icons.public,
        RoutingMode.rule => Icons.account_tree_outlined,
        RoutingMode.direct => Icons.arrow_forward,
      };

  Future<void> _save(BuildContext context, AppSettings next) async {
    final connection = context.read<ConnectionCubit>();
    await context.read<SettingsCubit>().save(next);
    await connection.reconnectIfActive();
  }

  Future<void> _importRules(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final text = await showDialog<String>(
      context: context,
      builder: (_) => TextPromptDialog(
        title: l.importRulesTitle,
        confirmLabel: l.add,
        hint: l.importRulesHint,
        minLines: 6,
        maxLines: 14,
        width: 520,
      ),
    );
    if (text == null || text.trim().isEmpty) return;
    if (!context.mounted) return;
    final connection = context.read<ConnectionCubit>();
    final added =
        await context.read<SettingsCubit>().importRoutingRules(text);
    if (added > 0) await connection.reconnectIfActive();
    if (!context.mounted) return;
    showSnack(context, added > 0 ? l.rulesAdded(added) : l.rulesImportFailed);
  }

  Future<void> _applyPreset(
    BuildContext context,
    List<RoutingRule> preset,
  ) async {
    final l = AppLocalizations.of(context);
    final connection = context.read<ConnectionCubit>();
    final added =
        await context.read<SettingsCubit>().appendRoutingRules(preset);
    if (added > 0) await connection.reconnectIfActive();
    if (!context.mounted) return;
    showSnack(context, l.rulesAdded(added));
  }

  Future<void> _addApps(BuildContext context) async {
    final settings = context.read<SettingsCubit>().settings;
    final candidates = context.read<SettingsCubit>().listRunningApps();
    final existing =
        settings.perAppApps.map((a) => a.toLowerCase()).toSet();
    final added = await showDialog<List<String>>(
      context: context,
      builder: (_) => _AppPickerDialog(candidates: candidates),
    );
    if (added == null) return;
    final fresh = added
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty && !existing.contains(a.toLowerCase()))
        .toList();
    if (fresh.isEmpty || !context.mounted) return;
    await _save(
      context,
      settings.copyWith(perAppApps: [...settings.perAppApps, ...fresh]),
    );
  }

  void _copyRules(BuildContext context) {
    final l = AppLocalizations.of(context);
    Clipboard.setData(
      ClipboardData(text: context.read<SettingsCubit>().exportRoutingRules()),
    );
    showSnack(context, l.rulesCopied);
  }

  String _profileLabel(AppLocalizations l, RoutingProfile profile) =>
      switch (profile.id) {
        BuiltInProfileIds.all => l.profileAll,
        BuiltInProfileIds.work => l.profileWork,
        BuiltInProfileIds.browser => l.profileBrowser,
        BuiltInProfileIds.games => l.profileGames,
        _ => profile.name,
      };

  IconData _profileIcon(RoutingProfile profile) => switch (profile.id) {
        BuiltInProfileIds.all => Icons.apps,
        BuiltInProfileIds.work => Icons.work_outline,
        BuiltInProfileIds.browser => Icons.language,
        BuiltInProfileIds.games => Icons.sports_esports_outlined,
        _ => Icons.tune,
      };

  Future<void> _applyProfile(
    BuildContext context,
    RoutingProfile profile,
  ) async {
    final l = AppLocalizations.of(context);
    final connection = context.read<ConnectionCubit>();
    await context.read<SettingsCubit>().applyRoutingProfile(profile);
    await connection.reconnectIfActive();
    if (!context.mounted) return;
    showSnack(context, l.profileApplied(_profileLabel(l, profile)));
  }

  Future<void> _saveCurrentProfile(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => TextPromptDialog(
        title: l.saveProfile,
        confirmLabel: l.save,
        hint: l.profileNameHint,
        width: 360,
      ),
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    await context.read<SettingsCubit>().saveCurrentAsProfile(name);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    return PageScaffold(
      title: l.navRouting,
      child: BlocBuilder<SettingsCubit, SettingsState>(
        builder: (context, state) {
          final settings = state.settings;
          final mode = settings.routingMode;
          final isDirect = mode == RoutingMode.direct;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Connection mode (System Proxy vs TUN) + Kill Switch
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: FieldLabel(l.connectionModeTitle)),
                        OutlinedButton.icon(
                          onPressed: () =>
                              NetworkDiagnosticsDialog.show(context),
                          icon: const Icon(Icons.network_check, size: 17),
                          label: Text(l.networkDiagnostics),
                        ),
                      ],
                    ),
                    Text(
                      l.connectionModeDesc,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<ConnectionMode>(
                      segments: [
                        ButtonSegment(
                          value: ConnectionMode.systemProxy,
                          label: Text(l.connModeProxy),
                          icon: const Icon(Icons.http),
                        ),
                        ButtonSegment(
                          value: ConnectionMode.tun,
                          label: Text(l.connModeTun),
                          icon: const Icon(Icons.vpn_lock),
                        ),
                      ],
                      selected: {settings.connectionMode},
                      onSelectionChanged: (s) => _save(
                        context,
                        settings.copyWith(connectionMode: s.first),
                      ),
                    ),
                    if (settings.connectionMode == ConnectionMode.tun) ...[
                      const SizedBox(height: 10),
                      Text(
                        l.connModeTunNote,
                        style: TextStyle(
                          fontSize: 12.5,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const Divider(height: 24),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: settings.killSwitch,
                      onChanged: (v) =>
                          _save(context, settings.copyWith(killSwitch: v)),
                      title: Text(l.killSwitchTitle),
                      subtitle: Text(l.killSwitchDesc),
                      secondary: const Icon(Icons.shield_outlined),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Routing Profiles (Work, Browser, Games, All apps, custom)
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: FieldLabel(l.routingProfilesTitle)),
                        OutlinedButton.icon(
                          onPressed: () => _saveCurrentProfile(context),
                          icon: const Icon(Icons.bookmark_add_outlined,
                              size: 17),
                          label: Text(l.saveProfile),
                        ),
                      ],
                    ),
                    Text(
                      l.routingProfilesDesc,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final profile in [
                          ...RoutingProfile.builtInProfiles,
                          ...settings.customProfiles,
                        ])
                          InputChip(
                            avatar: Icon(_profileIcon(profile), size: 17),
                            label: Text(_profileLabel(l, profile)),
                            selected:
                                settings.activeRoutingProfileId == profile.id,
                            onPressed: () => _applyProfile(context, profile),
                            onDeleted: profile.isBuiltIn
                                ? null
                                : () => context
                                    .read<SettingsCubit>()
                                    .deleteCustomProfile(profile.id),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FieldLabel(l.routingMode),
                    Text(
                      l.routingModeDesc,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    RadioGroup<RoutingMode>(
                      groupValue: mode,
                      onChanged: (value) {
                        if (value != null) {
                          _save(context, settings.copyWith(routingMode: value));
                        }
                      },
                      child: Column(
                        children: RoutingMode.values.map((m) {
                          return RadioListTile<RoutingMode>(
                            value: m,
                            contentPadding: EdgeInsets.zero,
                            secondary: Icon(_modeIcon(m)),
                            title: Text(_modeLabel(l, m)),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: Column(
                  children: [
                    SwitchListTile(
                      value: settings.bypassLan,
                      onChanged: isDirect
                          ? null
                          : (v) =>
                              _save(context, settings.copyWith(bypassLan: v)),
                      title: Text(l.bypassLan),
                      subtitle: Text(l.bypassLanDesc),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      value: settings.blockAds,
                      onChanged: isDirect
                          ? null
                          : (v) =>
                              _save(context, settings.copyWith(blockAds: v)),
                      title: Text(l.blockAds),
                      subtitle: Text(l.blockAdsDesc),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: FieldLabel(l.routingRules)),
                        IconButton(
                          tooltip: l.copyRulesJson,
                          icon: const Icon(Icons.copy_all, size: 20),
                          onPressed: settings.customRules.isEmpty
                              ? null
                              : () => _copyRules(context),
                        ),
                        MenuAnchor(
                          builder: (context, controller, _) =>
                              OutlinedButton.icon(
                            onPressed: () => controller.isOpen
                                ? controller.close()
                                : controller.open(),
                            icon: const Icon(Icons.tune, size: 18),
                            label: Text(l.rulesPresets),
                          ),
                          menuChildren: [
                            MenuItemButton(
                              onPressed: () =>
                                  _applyPreset(context, RoutingPresets.russia),
                              child: Text(l.presetRussia),
                            ),
                            MenuItemButton(
                              onPressed: () =>
                                  _applyPreset(context, RoutingPresets.china),
                              child: Text(l.presetChina),
                            ),
                          ],
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: () => _importRules(context),
                          icon: const Icon(Icons.download, size: 18),
                          label: Text(l.importRules),
                        ),
                      ],
                    ),
                    Text(
                      l.routingRulesDesc,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (mode != RoutingMode.rule &&
                        settings.customRules.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 16,
                              color: Theme.of(context).colorScheme.tertiary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                l.rulesInactiveHint,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color:
                                      Theme.of(context).colorScheme.tertiary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    if (settings.customRules.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          l.noRules,
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      _RulesList(
                        rules: settings.customRules,
                        onChanged: (next) => _save(
                          context,
                          settings.copyWith(customRules: next),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: FieldLabel(l.perAppTitle)),
                        OutlinedButton.icon(
                          onPressed: () => LiveAppRoutesDialog.show(context),
                          icon: const Icon(Icons.alt_route, size: 17),
                          label: Text(l.activeConnectionsTitle),
                        ),
                      ],
                    ),
                    Text(
                      l.perAppDesc,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<PerAppMode>(
                      segments: [
                        ButtonSegment(
                          value: PerAppMode.off,
                          label: Text(l.perAppModeOff),
                          icon: const Icon(Icons.apps),
                        ),
                        ButtonSegment(
                          value: PerAppMode.include,
                          label: Text(l.perAppModeInclude),
                          icon: const Icon(Icons.check_circle_outline),
                        ),
                        ButtonSegment(
                          value: PerAppMode.exclude,
                          label: Text(l.perAppModeExclude),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ],
                      selected: {settings.perAppMode},
                      onSelectionChanged: isDirect
                          ? null
                          : (s) => _save(
                                context,
                                settings.copyWith(
                                  perAppMode: s.first,
                                  clearActiveRoutingProfile: true,
                                ),
                              ),
                    ),
                    if (settings.perAppMode != PerAppMode.off) ...[
                      const SizedBox(height: 14),
                      if (settings.perAppApps.isEmpty)
                        Text(
                          l.noAppsAdded,
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        )
                      else
                        BlocSelector<ConnectionCubit, ConnectionUiState,
                            Map<String, AppEffectiveRoute>>(
                          selector: (s) => s.appRoutes,
                          builder: (context, appRoutes) => Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final app in settings.perAppApps)
                                _PerAppChip(
                                  app: app,
                                  route: appRoutes[app.toLowerCase()] ??
                                      appRoutes[RunningAppsLister.label(app)
                                          .toLowerCase()],
                                  onInspect: () =>
                                      AppProcessDiagnosticsDialog.show(
                                    context,
                                    app,
                                  ),
                                  onDelete: () => _save(
                                    context,
                                    settings.copyWith(
                                      perAppApps: [...settings.perAppApps]
                                        ..remove(app),
                                      clearActiveRoutingProfile: true,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: isDirect ? null : () => _addApps(context),
                          icon: const Icon(Icons.add, size: 18),
                          label: Text(l.addApp),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (settings.useAntigravityFallback)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(l.antigravityFallback, style: const TextStyle(fontSize: 12.5)),
                      ),
                    Text(
                      settings.connectionMode == ConnectionMode.tun
                          ? l.perAppTunNote
                          : settings.perAppMode == PerAppMode.include && !isDirect
                              ? l.perAppStartHint
                              : l.perAppNote,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// App chip showing live effective route badge and opening helper-process
/// diagnostics when tapped.
class _PerAppChip extends StatelessWidget {
  const _PerAppChip({
    required this.app,
    required this.route,
    required this.onInspect,
    required this.onDelete,
  });

  final String app;
  final AppEffectiveRoute? route;
  final VoidCallback onInspect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final routeSuffix = switch (route) {
      AppEffectiveRoute.proxy => ' · ${l.routeEffectiveProxy}',
      AppEffectiveRoute.direct => ' · ${l.routeEffectiveDirect}',
      AppEffectiveRoute.mixed => ' · ${l.routeEffectiveMixed}',
      _ => '',
    };
    final dotColor = switch (route) {
      AppEffectiveRoute.proxy => const Color(0xFF2BBF6A),
      AppEffectiveRoute.mixed => const Color(0xFFE08A1E),
      AppEffectiveRoute.direct => Theme.of(context).colorScheme.outline,
      _ => null,
    };

    return InputChip(
      avatar: _AppIcon(entry: app, size: 18),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(RunningAppsLister.label(app)),
          if (dotColor != null) ...[
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            Text(
              routeSuffix,
              style: TextStyle(
                fontSize: 11.5,
                color: dotColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      tooltip: '$app (${l.appDiagnostics})',
      onPressed: onInspect,
      onDeleted: onDelete,
    );
  }
}

/// Multi-select over available apps plus a manual process-name field.
/// Pops with the chosen names, or null on cancel.
class _AppPickerDialog extends StatefulWidget {
  const _AppPickerDialog({required this.candidates});

  final Future<List<String>> candidates;

  @override
  State<_AppPickerDialog> createState() => _AppPickerDialogState();
}

class _AppPickerDialogState extends State<_AppPickerDialog> {
  final _selected = <String>{};
  final _manual = TextEditingController();
  final _search = TextEditingController();
  List<String>? _apps;

  @override
  void initState() {
    super.initState();
    widget.candidates.then((apps) {
      if (mounted) setState(() => _apps = apps);
    });
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _manual.dispose();
    _search.dispose();
    super.dispose();
  }

  void _confirm() {
    final result = [..._selected];
    final manual = _manual.text.trim();
    if (manual.isNotEmpty) result.add(manual);
    Navigator.of(context).pop(result);
  }

  List<String> _filtered(List<String> apps) {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return apps;
    return apps
        .where((a) => RunningAppsLister.label(a).toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final apps = _apps;
    final shown = apps == null ? null : _filtered(apps);
    return AlertDialog(
      title: Text(l.selectApps),
      content: SizedBox(
        width: 420,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              decoration: InputDecoration(
                hintText: l.searchApps,
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => _search.clear(),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: switch (shown) {
                null => const Center(child: CircularProgressIndicator()),
                [] => Center(
                    child: Text(
                      l.runningAppsEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                _ => ListView.builder(
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final app = shown[i];
                      return CheckboxListTile(
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        value: _selected.contains(app),
                        onChanged: (v) => setState(() {
                          v == true
                              ? _selected.add(app)
                              : _selected.remove(app);
                        }),
                        secondary: _AppIcon(entry: app, size: 26),
                        title: Text(RunningAppsLister.label(app)),
                        subtitle: app.contains('/')
                            ? Text(app, maxLines: 1, overflow: TextOverflow.ellipsis)
                            : null,
                      );
                    },
                  ),
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _manual,
              onSubmitted: (_) => _confirm(),
              decoration: InputDecoration(hintText: l.processNameHint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _confirm, child: Text(l.add)),
      ],
    );
  }
}

/// App icon resolved through [SettingsCubit.appIcon]; falls back to a generic
/// glyph while loading and when no icon can be extracted.
class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.entry, required this.size});

  final String entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(
      Icons.apps,
      size: size,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return FutureBuilder<String?>(
      future: context.read<SettingsCubit>().appIcon(entry),
      builder: (context, snap) {
        final path = snap.data;
        if (path == null) return fallback;
        return ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.22),
          child: Image.file(
            File(path),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          ),
        );
      },
    );
  }
}

class _RulesList extends StatelessWidget {
  const _RulesList({required this.rules, required this.onChanged});

  final List<RoutingRule> rules;
  final ValueChanged<List<RoutingRule>> onChanged;

  @override
  Widget build(BuildContext context) {
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: (oldIndex, newIndex) {
        final next = [...rules];
        next.insert(newIndex, next.removeAt(oldIndex));
        onChanged(next);
      },
      children: [
        for (var i = 0; i < rules.length; i++)
          _RuleTile(
            key: ObjectKey(rules[i]),
            index: i,
            rule: rules[i],
            onToggle: (v) {
              final next = [...rules];
              next[i] = rules[i].copyWith(enabled: v);
              onChanged(next);
            },
            onDelete: () => onChanged([...rules]..removeAt(i)),
          ),
      ],
    );
  }
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({
    super.key,
    required this.index,
    required this.rule,
    required this.onToggle,
    required this.onDelete,
  });

  final int index;
  final RoutingRule rule;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  String _outboundLabel(AppLocalizations l) => switch (rule.outboundTag) {
        'direct' => l.outboundDirect,
        'block' => l.outboundBlock,
        _ => l.outboundProxy,
      };

  String _matchers() {
    final parts = <String>[
      ...rule.protocol,
      if (rule.network.isNotEmpty && rule.port.isNotEmpty)
        '${rule.network}:${rule.port}'
      else ...[
        if (rule.network.isNotEmpty) rule.network,
        if (rule.port.isNotEmpty) ':${rule.port}',
      ],
      ...rule.domain,
      ...rule.ip,
      ...rule.processName,
    ];
    return parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final summary = '${_matchers()}  →  ${_outboundLabel(l)}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: Icon(Icons.drag_indicator, color: scheme.outline),
            ),
          ),
          Switch(value: rule.enabled, onChanged: onToggle),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (rule.remarks.isNotEmpty)
                  Text(
                    rule.remarks,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: rule.enabled
                        ? scheme.onSurfaceVariant
                        : scheme.outline,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: l.deleteRule,
            icon: Icon(Icons.delete_outline, size: 20, color: scheme.error),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
