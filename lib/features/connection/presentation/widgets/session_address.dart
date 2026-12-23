import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/datasources/external_address.dart';

class SessionAddress extends StatefulWidget {
  const SessionAddress({super.key, required this.port, this.lookup});
  final int port;
  final AddressLookup? lookup;

  @override
  State<SessionAddress> createState() => _SessionAddressState();
}

class _SessionAddressState extends State<SessionAddress> {
  late final _lookup = widget.lookup ?? AddressLookup();
  ExternalAddress? _address;
  bool _loading = false, _failed = false, _hidden = true;

  @override
  void dispose() {
    _lookup.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
      _address = null;
      _hidden = true;
    });
    try {
      final result = await _lookup.check(
        widget.port,
        Localizations.localeOf(context).languageCode,
      );
      if (mounted) setState(() => _address = result);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final address = _address;
    if (address == null) {
      return Tooltip(
        message: l.checkAddressHint,
        child: TextButton.icon(
          onPressed: _loading ? null : _check,
          icon: const Icon(Icons.public, size: 17),
          label: Text(
            _failed
                ? l.addressFailed
                : _loading
                ? l.checkingAddress
                : l.checkAddress,
          ),
        ),
      );
    }
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${address.flag}  ${address.country}  ·  ${_hidden ? "••••••••" : address.ip}',
          style: const TextStyle(fontSize: 13),
        ),
        IconButton(
          tooltip: _hidden ? l.showAddress : l.hideAddress,
          onPressed: () => setState(() => _hidden = !_hidden),
          icon: Icon(
            _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            size: 17,
          ),
        ),
        IconButton(
          tooltip: l.checkAddressHint,
          onPressed: _check,
          icon: const Icon(Icons.refresh, size: 17),
        ),
      ],
    );
  }
}
