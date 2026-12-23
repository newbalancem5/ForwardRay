import 'dart:io';

import 'package:flutter/services.dart';
import 'package:l/l.dart';

/// Imports server share links from a local file or a QR-code image using
/// native OS dialogs and macOS CoreImage QR decoding (no extra plugins).
class ConfigFileImporter {
  const ConfigFileImporter();

  static const _channel = MethodChannel('forwardray/native_tools');

  /// Opens an OS file picker and returns the selected file's text contents,
  /// or null if the user cancelled.
  Future<String?> pickAndReadTextFile() async {
    final path = await _pickPath(
      prompt: 'Select server configuration or links file',
      windowsFilter: 'Config files (*.txt;*.json;*.conf;*.uri)|*.txt;*.json;*.conf;*.uri|All files (*.*)|*.*',
    );
    if (path == null || path.isEmpty) return null;
    try {
      return await File(path).readAsString();
    } catch (e) {
      l.w('importer: failed reading $path: $e');
      return null;
    }
  }

  /// Opens an OS file picker for a QR-code image and decodes its payload.
  Future<String?> pickAndDecodeQrImage() async {
    final path = await _pickPath(
      prompt: 'Select QR code image',
      macTypes: ['public.png', 'public.jpeg', 'public.heic', 'org.webmproject.webp'],
      windowsFilter: 'Images (*.png;*.jpg;*.jpeg;*.bmp)|*.png;*.jpg;*.jpeg;*.bmp',
    );
    if (path == null || path.isEmpty) return null;
    return decodeQrImage(path);
  }

  /// Decodes a QR code from an image file at [path] (macOS CoreImage).
  Future<String?> decodeQrImage(String path) async {
    try {
      final decoded = await _channel.invokeMethod<String>(
        'decodeQrImage',
        {'path': path},
      );
      return (decoded != null && decoded.trim().isNotEmpty)
          ? decoded.trim()
          : null;
    } on MissingPluginException {
      return null;
    } catch (e) {
      l.w('importer: QR decode failed for $path: $e');
      return null;
    }
  }

  Future<String?> _pickPath({
    required String prompt,
    List<String>? macTypes,
    required String windowsFilter,
  }) async {
    try {
      if (Platform.isMacOS) {
        final typeClause = (macTypes != null && macTypes.isNotEmpty)
            ? ' of type {${macTypes.map((t) => '"$t"').join(', ')}}'
            : '';
        final safePrompt = prompt.replaceAll('"', r'\"');
        final res = await Process.run('osascript', [
          '-e',
          'POSIX path of (choose file with prompt "$safePrompt"$typeClause)',
        ]);
        if (res.exitCode != 0) return null;
        return (res.stdout as String).trim();
      }
      if (Platform.isWindows) {
        final safeFilter = windowsFilter.replaceAll("'", "''");
        final res = await Process.run('powershell', [
          '-NoProfile',
          '-STA',
          '-Command',
          'Add-Type -AssemblyName System.Windows.Forms; '
              '\$d = New-Object System.Windows.Forms.OpenFileDialog; '
              "\$d.Filter = '$safeFilter'; "
              'if (\$d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { \$d.FileName }',
        ]);
        if (res.exitCode != 0) return null;
        final out = (res.stdout as String).trim();
        return out.isEmpty ? null : out;
      }
    } catch (e) {
      l.w('importer: file picker failed: $e');
    }
    return null;
  }
}
