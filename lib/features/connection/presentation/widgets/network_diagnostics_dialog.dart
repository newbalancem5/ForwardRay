import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/injector.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../settings/presentation/cubit/settings_cubit.dart';
import '../../data/datasources/network_diagnostics_service.dart';
import '../cubit/connection_cubit.dart';

/// Dialog that runs independent IPv4, IPv6, DNS resolver and exit-country
/// probes through the active VPN session (or directly when disconnected).
class NetworkDiagnosticsDialog extends StatefulWidget {
  const NetworkDiagnosticsDialog({super.key, this.service});

  final NetworkDiagnosticsService? service;

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const NetworkDiagnosticsDialog(),
    );
  }

  @override
  State<NetworkDiagnosticsDialog> createState() =>
      _NetworkDiagnosticsDialogState();
}

class _NetworkDiagnosticsDialogState extends State<NetworkDiagnosticsDialog> {
  NetworkDiagnosticsResult? _result;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final service = widget.service ??
          (getIt.isRegistered<NetworkDiagnosticsService>()
              ? getIt<NetworkDiagnosticsService>()
              : const NetworkDiagnosticsService());
      final connected = context.read<ConnectionCubit>().isConnected;
      final settings = context.read<SettingsCubit>().settings;
      final res = await service.run(isConnected: connected, settings: settings);
      if (mounted) setState(() => _result = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final res = _result;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.network_check, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(l.networkDiagnosticsTitle)),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: _loading && res == null
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    Text(l.checking),
                  ],
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DiagRow(
                    icon: Icons.public,
                    label: l.ipv4Address,
                    value: res?.ipv4 ?? l.notAvailable,
                    highlight: res?.ipv4 != null,
                  ),
                  const Divider(height: 16),
                  _DiagRow(
                    icon: Icons.lan_outlined,
                    label: l.ipv6Address,
                    value: res?.ipv6 ?? l.ipv6NotDetected,
                    highlight: res?.ipv6 == null,
                    warning: res?.ipv6 != null,
                  ),
                  const Divider(height: 16),
                  _DiagRow(
                    icon: Icons.flag_outlined,
                    label: l.exitCountry,
                    value: res?.locationSummary ?? l.notAvailable,
                    highlight: res?.country != null,
                  ),
                  if (res?.isp != null && res!.isp!.isNotEmpty) ...[
                    const Divider(height: 16),
                    _DiagRow(
                      icon: Icons.business_outlined,
                      label: l.ispLabel,
                      value: res.isp!,
                    ),
                  ],
                  const Divider(height: 16),
                  _DiagRow(
                    icon: Icons.dns_outlined,
                    label: l.dnsResolver,
                    value: res?.dnsIp == null
                        ? l.notAvailable
                        : (res!.dnsGeo != null && res.dnsGeo!.isNotEmpty
                            ? '${res.dnsIp} · ${res.dnsGeo}'
                            : res.dnsIp!),
                    highlight: res?.dnsIp != null,
                  ),
                  if (res != null && res.errors.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      res.errors.join(' · '),
                      style: TextStyle(fontSize: 12, color: scheme.error),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.close),
        ),
        FilledButton.icon(
          onPressed: _loading ? null : _run,
          icon: _loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh, size: 18),
          label: Text(l.runCheck),
        ),
      ],
    );
  }
}

class _DiagRow extends StatelessWidget {
  const _DiagRow({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
    this.warning = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final valueColor = warning
        ? const Color(0xFFE08A1E)
        : highlight
            ? const Color(0xFF2BBF6A)
            : scheme.onSurface;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 10),
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}
