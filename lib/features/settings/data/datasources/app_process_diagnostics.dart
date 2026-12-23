import 'dart:convert';
import 'dart:io';

import 'package:equatable/equatable.dart';

import '../../../connection/data/datasources/config_builder.dart';
import '../../../connection/domain/entities/active_connection.dart';
import '../../domain/entities/app_settings.dart';
import 'running_apps_lister.dart';

typedef DiagnosticsProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Diagnostic info for one running process belonging to a selected app
/// (e.g. `Antigravity`, `Antigravity Helper`, `language_server`).
class HelperProcessInfo extends Equatable {
  const HelperProcessInfo({
    required this.pid,
    required this.ppid,
    required this.executablePath,
    required this.name,
    required this.matchesPerAppRule,
    required this.effectiveRoute,
    required this.activeConnectionCount,
  });

  final int pid;
  final int ppid;
  final String executablePath;
  final String name;
  final bool matchesPerAppRule;
  final AppEffectiveRoute effectiveRoute;
  final int activeConnectionCount;

  @override
  List<Object?> get props => [
        pid,
        ppid,
        executablePath,
        name,
        matchesPerAppRule,
        effectiveRoute,
        activeConnectionCount,
      ];
}

/// Aggregated helper-process diagnostics for an application entry.
class AppDiagnosticsReport extends Equatable {
  const AppDiagnosticsReport({
    required this.appEntry,
    required this.displayName,
    required this.processes,
    required this.connectionMode,
    required this.isVpnConnected,
  });

  final String appEntry;
  final String displayName;
  final List<HelperProcessInfo> processes;
  final ConnectionMode connectionMode;
  final bool isVpnConnected;

  /// True when helper processes are running while connected in System Proxy
  /// mode yet sing-box has observed zero connections from them — a classic
  /// indicator of processes (like `language_server`) bypassing OS proxy.
  bool get hasSystemProxyBypassRisk =>
      isVpnConnected &&
      connectionMode == ConnectionMode.systemProxy &&
      processes.isNotEmpty &&
      processes.every((p) => p.activeConnectionCount == 0);

  @override
  List<Object?> get props => [
        appEntry,
        displayName,
        processes,
        connectionMode,
        isVpnConnected,
      ];
}

/// Inspects running main + child/helper processes for a configured app entry
/// and cross-references them against sing-box per-app rules and live
/// `/connections` routing data.
class AppProcessDiagnostics {
  AppProcessDiagnostics({
    DiagnosticsProcessRunner? runProcess,
    bool? isMacOSOverride,
    bool? isWindowsOverride,
  })  : _runProcess = runProcess ?? Process.run,
        _isMacOS = isMacOSOverride ?? Platform.isMacOS,
        _isWindows = isWindowsOverride ?? Platform.isWindows;

  final DiagnosticsProcessRunner _runProcess;
  final bool _isMacOS;
  final bool _isWindows;

  Future<AppDiagnosticsReport> inspect({
    required String appEntry,
    required AppSettings settings,
    required List<ActiveConnection> activeConnections,
    required bool isVpnConnected,
  }) async {
    final allProcs = await _listAllProcesses();
    final matched = _findAppAndChildren(appEntry, allProcs);

    final infos = matched.map((proc) {
      final matchesRule = ConfigBuilder.matchesPerAppSelection(
        proc.executablePath,
        [appEntry],
      );
      final procConns = activeConnections.where((c) {
        if (c.processPath.isEmpty) return false;
        if (c.processPath == proc.executablePath) return true;
        return c.processName.toLowerCase() == proc.name.toLowerCase();
      }).toList();

      final hasProxy = procConns.any((c) => c.isProxied);
      final hasDirect = procConns.any((c) => c.isDirect);
      final route = hasProxy && hasDirect
          ? AppEffectiveRoute.mixed
          : hasProxy
              ? AppEffectiveRoute.proxy
              : hasDirect
                  ? AppEffectiveRoute.direct
                  : AppEffectiveRoute.unknown;

      return HelperProcessInfo(
        pid: proc.pid,
        ppid: proc.ppid,
        executablePath: proc.executablePath,
        name: proc.name,
        matchesPerAppRule: matchesRule,
        effectiveRoute: route,
        activeConnectionCount: procConns.length,
      );
    }).toList()
      ..sort((a, b) => a.pid.compareTo(b.pid));

    return AppDiagnosticsReport(
      appEntry: appEntry,
      displayName: RunningAppsLister.label(appEntry),
      processes: infos,
      connectionMode: settings.connectionMode,
      isVpnConnected: isVpnConnected,
    );
  }

  List<_RawProc> _findAppAndChildren(String appEntry, List<_RawProc> all) {
    final directPids = <int>{};
    final matched = <int, _RawProc>{};

    for (final p in all) {
      if (ConfigBuilder.matchesPerAppSelection(p.executablePath, [appEntry]) ||
          p.name.toLowerCase() ==
              RunningAppsLister.label(appEntry).toLowerCase()) {
        directPids.add(p.pid);
        matched[p.pid] = p;
      }
    }

    // Walk child process tree (e.g. language_server spawned by Antigravity).
    var added = true;
    while (added) {
      added = false;
      for (final p in all) {
        if (!matched.containsKey(p.pid) && matched.containsKey(p.ppid)) {
          matched[p.pid] = p;
          added = true;
        }
      }
    }
    return matched.values.toList();
  }

  Future<List<_RawProc>> _listAllProcesses() async {
    try {
      if (_isMacOS) return await _listMacProcesses();
      if (_isWindows) return await _listWindowsProcesses();
    } catch (_) {}
    return const [];
  }

  Future<List<_RawProc>> _listMacProcesses() async {
    final res = await _runProcess('ps', ['-axo', 'pid=,ppid=,comm=']);
    if (res.exitCode != 0) return const [];
    final out = <_RawProc>[];
    final lineRe = RegExp(r'^\s*(\d+)\s+(\d+)\s+(.+)$');
    for (final line in (res.stdout as String).split('\n')) {
      final m = lineRe.firstMatch(line);
      if (m == null) continue;
      final pid = int.tryParse(m.group(1)!);
      final ppid = int.tryParse(m.group(2)!);
      final comm = m.group(3)!.trim();
      if (pid == null || ppid == null || comm.isEmpty) continue;
      final idx = comm.lastIndexOf('/');
      final name = idx >= 0 ? comm.substring(idx + 1) : comm;
      out.add(_RawProc(pid: pid, ppid: ppid, executablePath: comm, name: name));
    }
    return out;
  }

  Future<List<_RawProc>> _listWindowsProcesses() async {
    final res = await _runProcess('powershell', [
      '-NoProfile',
      '-Command',
      'Get-CimInstance Win32_Process | '
          'Select-Object ProcessId,ParentProcessId,Name,ExecutablePath | '
          'ConvertTo-Json -Compress',
    ]);
    if (res.exitCode != 0) return const [];
    final raw = (res.stdout as String).trim();
    if (raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    final items = decoded is List ? decoded : [decoded];
    final out = <_RawProc>[];
    for (final item in items) {
      if (item is! Map) continue;
      final pid = (item['ProcessId'] as num?)?.toInt();
      final ppid = (item['ParentProcessId'] as num?)?.toInt() ?? 0;
      final name = '${item['Name'] ?? ''}'.trim();
      final exe = '${item['ExecutablePath'] ?? name}'.trim();
      if (pid == null || name.isEmpty) continue;
      out.add(_RawProc(pid: pid, ppid: ppid, executablePath: exe, name: name));
    }
    return out;
  }
}

class _RawProc {
  const _RawProc({
    required this.pid,
    required this.ppid,
    required this.executablePath,
    required this.name,
  });

  final int pid;
  final int ppid;
  final String executablePath;
  final String name;
}
