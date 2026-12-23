import 'dart:io';

import 'package:l/l.dart';

typedef NotificationRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Displays native OS desktop notifications (e.g. on unexpected VPN drop).
class SystemNotifier {
  SystemNotifier({
    NotificationRunner? runProcess,
    bool? isMacOSOverride,
    bool? isWindowsOverride,
  })  : _runProcess = runProcess ?? Process.run,
        _isMacOS = isMacOSOverride ?? Platform.isMacOS,
        _isWindows = isWindowsOverride ?? Platform.isWindows;

  final NotificationRunner _runProcess;
  final bool _isMacOS;
  final bool _isWindows;

  Future<void> show({required String title, required String body}) async {
    try {
      if (_isMacOS) {
        final safeTitle = _escapeAppleScript(title);
        final safeBody = _escapeAppleScript(body);
        await _runProcess('osascript', [
          '-e',
          'display notification "$safeBody" with title "$safeTitle"',
        ]);
      } else if (_isWindows) {
        final safeTitle = title.replaceAll("'", "''");
        final safeBody = body.replaceAll("'", "''");
        await _runProcess('powershell', [
          '-NoProfile',
          '-WindowStyle',
          'Hidden',
          '-Command',
          'Add-Type -AssemblyName System.Windows.Forms; '
              '\$n = New-Object System.Windows.Forms.NotifyIcon; '
              '\$n.Icon = [System.Drawing.SystemIcons]::Warning; '
              '\$n.Visible = \$true; '
              "\$n.ShowBalloonTip(5000, '$safeTitle', '$safeBody', [System.Windows.Forms.ToolTipIcon]::Warning); "
              'Start-Sleep -Seconds 5; \$n.Dispose()',
        ]);
      }
    } catch (e) {
      l.w('notifier: failed showing notification: $e');
    }
  }

  static String _escapeAppleScript(String s) =>
      s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', ' ');
}
