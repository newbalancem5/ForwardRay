import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:l/l.dart';

import '../../../../core/storage/app_paths.dart';
import '../../../settings/domain/entities/app_settings.dart';

/// Manages Kill Switch rules and crash-safe state across macOS (`pf` anchor)
/// and Windows (Windows Firewall rule group), plus System Proxy fail-closed
/// state tracking.
class KillSwitchManager {
  KillSwitchManager(
    this._paths, {
    bool? isMacOSOverride,
    bool? isWindowsOverride,
  })  : _isMacOS = isMacOSOverride ?? Platform.isMacOS,
        _isWindows = isWindowsOverride ?? Platform.isWindows;

  final AppPaths _paths;
  final bool _isMacOS;
  final bool _isWindows;

  static const macPfAnchor = 'com.apple/forwardray.killswitch';
  static const windowsFirewallGroup = 'ForwardRayKillSwitch';

  bool _armed = false;
  bool get isArmed => _armed;

  /// Resolves the active proxy server hostname into IP addresses so the OS
  /// firewall can allow outbound connections strictly to the VPN server.
  Future<List<String>> resolveServerIps(String server) async {
    final parsed = InternetAddress.tryParse(server);
    if (parsed != null) return [parsed.address];
    try {
      final addrs = await InternetAddress.lookup(server)
          .timeout(const Duration(seconds: 4));
      return addrs.map((a) => a.address).toSet().toList();
    } catch (e) {
      l.w('killswitch: failed resolving server "$server": $e');
      return const [];
    }
  }

  /// Generates the macOS `pf` anchor rule file restricting all outbound traffic
  /// to loopback, `utun*`, DHCP, optional LAN ranges, and the VPN server IP.
  String buildMacPfRules({
    required List<String> serverIps,
    required int serverPort,
    required bool bypassLan,
  }) {
    final buf = StringBuffer()
      ..writeln('# ForwardRay Kill Switch anchor ($macPfAnchor)')
      ..writeln('set block-policy drop')
      ..writeln('pass quick on lo0 all')
      ..writeln('pass quick on utun all')
      ..writeln('pass quick proto udp from any port 68 to any port 67')
      ..writeln('pass quick proto udp from any port 67 to any port 68');

    if (bypassLan) {
      buf
        ..writeln(
            'pass quick inet to { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16 }')
        ..writeln('pass quick inet6 to { fe80::/10, fc00::/7 }');
    }

    for (final ip in serverIps) {
      final family = ip.contains(':') ? 'inet6' : 'inet';
      buf.writeln(
          'pass quick $family proto { tcp, udp } to $ip port $serverPort');
    }

    buf.writeln('block drop out quick all');
    return buf.toString();
  }

  /// Prepares the Kill Switch config/state before launching TUN or System Proxy.
  Future<String?> prepare({
    required ConnectionMode mode,
    required String serverHost,
    required int serverPort,
    required bool bypassLan,
  }) async {
    final ips = await resolveServerIps(serverHost);
    String? pfPath;
    if (mode == ConnectionMode.tun && _isMacOS) {
      final rules = buildMacPfRules(
        serverIps: ips,
        serverPort: serverPort,
        bypassLan: bypassLan,
      );
      final file = File(_paths.killSwitchPfConfPath);
      await file.writeAsString(rules, flush: true);
      pfPath = file.path;
    }

    await _saveState({
      'armed': true,
      'mode': mode.name,
      'serverHost': serverHost,
      'serverIps': ips,
      'serverPort': serverPort,
      'bypassLan': bypassLan,
    });
    _armed = true;
    return pfPath;
  }

  /// Marks Kill Switch disarmed and cleans up persisted files.
  /// (Actual OS firewall teardown for TUN is executed by the elevated
  /// supervisor on `tun.stop` without an extra password prompt.)
  Future<void> markDisarmed() async {
    _armed = false;
    await _deleteState();
    try {
      final pf = File(_paths.killSwitchPfConfPath);
      if (pf.existsSync()) await pf.delete();
    } catch (_) {}
  }

  /// Returns true if a leftover Kill Switch state file exists from a previous
  /// unclean exit.
  bool hasLeftoverState() => File(_paths.killSwitchStatePath).existsSync();

  /// Best-effort cleanup of leftover Kill Switch state on startup.
  Future<void> restoreOnStartup() async {
    if (!hasLeftoverState()) return;
    l.w('killswitch: leftover state detected on startup, clearing');
    try {
      if (_isMacOS) {
        // Only flush if rules are actually still loaded in the anchor.
        final check = await Process.run('pfctl', ['-a', macPfAnchor, '-sr']);
        if ((check.stdout as String).trim().isNotEmpty) {
          await Process.run('osascript', [
            '-e',
            'do shell script "pfctl -a $macPfAnchor -F all" with administrator privileges',
          ]);
        }
      } else if (_isWindows) {
        await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          "Remove-NetFirewallRule -Group '$windowsFirewallGroup' -ErrorAction SilentlyContinue",
        ]);
      }
    } catch (e) {
      l.w('killswitch: startup cleanup failed: $e');
    } finally {
      await markDisarmed();
    }
  }

  Future<void> _saveState(Map<String, dynamic> data) async {
    final tmp = File('${_paths.killSwitchStatePath}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(_paths.killSwitchStatePath);
  }

  Future<void> _deleteState() async {
    try {
      final f = File(_paths.killSwitchStatePath);
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }
}
