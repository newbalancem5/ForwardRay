import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:l/l.dart';

import '../storage/app_paths.dart';
import 'file_permissions.dart';

/// Cryptographically secure random token generator (e.g. for Clash API secret).
class SecretGenerator {
  SecretGenerator._();

  static String generateApiSecret({int byteLength = 16}) {
    final rnd = Random.secure();
    return List.generate(
      byteLength,
      (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

/// Abstract OS-backed secret storage (macOS Keychain / Windows Credential
/// Manager / DPAPI) used to keep server credentials out of plaintext JSON.
abstract class SecretStorage {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);

  /// Convenience helpers for JSON-encoded secret maps.
  Future<void> writeJson(String key, Map<String, dynamic> map) =>
      write(key, jsonEncode(map));

  Future<Map<String, dynamic>?> readJson(String key) async {
    final raw = await read(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}

/// In-memory [SecretStorage] for deterministic unit tests.
class MemorySecretStorage extends SecretStorage {
  final Map<String, String> _store = {};

  @override
  Future<void> write(String key, String value) async => _store[key] = value;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> delete(String key) async => _store.remove(key);
}

/// Production OS secret storage:
/// - **macOS**: Keychain via native `Security.framework` channel
///   (`forwardray/native_tools`), falling back to `security` CLI if called
///   outside the Flutter engine.
/// - **Windows**: DPAPI `CurrentUser`-scoped encrypted store via PowerShell
///   (`ProtectedData::Protect`) with owner-only ACL.
class OsSecretStorage extends SecretStorage {
  OsSecretStorage(this._paths);

  final AppPaths _paths;
  static const _channel = MethodChannel('forwardray/native_tools');
  static const _service = 'com.forwardray.secrets';

  @override
  Future<void> write(String key, String value) async {
    if (Platform.isMacOS) {
      if (await _macChannelWrite(key, value)) return;
      await _macCliWrite(key, value);
    } else if (Platform.isWindows) {
      await _windowsDpapiWrite(key, value);
    }
  }

  @override
  Future<String?> read(String key) async {
    if (Platform.isMacOS) {
      final ch = await _macChannelRead(key);
      if (ch.handled) return ch.value;
      return _macCliRead(key);
    } else if (Platform.isWindows) {
      return _windowsDpapiRead(key);
    }
    return null;
  }

  @override
  Future<void> delete(String key) async {
    if (Platform.isMacOS) {
      if (await _macChannelDelete(key)) return;
      await _macCliDelete(key);
    } else if (Platform.isWindows) {
      await _windowsDpapiDelete(key);
    }
  }

  // --- macOS Keychain via native Security.framework MethodChannel ---

  Future<bool> _macChannelWrite(String key, String value) async {
    try {
      await _channel.invokeMethod<void>('keychainSet', {
        'service': _service,
        'account': key,
        'value': value,
      });
      return true;
    } on MissingPluginException {
      return false;
    } catch (e) {
      l.w('secrets: keychain channel write failed: $e');
      return false;
    }
  }

  Future<({bool handled, String? value})> _macChannelRead(String key) async {
    try {
      final val = await _channel.invokeMethod<String>('keychainGet', {
        'service': _service,
        'account': key,
      });
      return (handled: true, value: val);
    } on MissingPluginException {
      return (handled: false, value: null);
    } catch (e) {
      l.w('secrets: keychain channel read failed: $e');
      return (handled: false, value: null);
    }
  }

  Future<bool> _macChannelDelete(String key) async {
    try {
      await _channel.invokeMethod<void>('keychainDelete', {
        'service': _service,
        'account': key,
      });
      return true;
    } on MissingPluginException {
      return false;
    } catch (e) {
      l.w('secrets: keychain channel delete failed: $e');
      return false;
    }
  }

  // --- macOS Keychain CLI fallback ---

  Future<void> _macCliWrite(String key, String value) async {
    final hex = utf8.encode(value).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await Process.run('security', [
      'add-generic-password',
      '-U',
      '-s', _service,
      '-a', key,
      '-X', hex,
    ]);
  }

  Future<String?> _macCliRead(String key) async {
    final res = await Process.run('security', [
      'find-generic-password',
      '-s', _service,
      '-a', key,
      '-w',
    ]);
    if (res.exitCode != 0) return null;
    final out = (res.stdout as String).trim();
    if (out.isEmpty) return null;
    // `security -w` returns hex if stored with -X and non-ASCII, or raw string.
    if (RegExp(r'^[0-9a-fA-F]+$').hasMatch(out) && out.length.isEven) {
      try {
        final bytes = [
          for (var i = 0; i < out.length; i += 2)
            int.parse(out.substring(i, i + 2), radix: 16),
        ];
        return utf8.decode(bytes);
      } catch (_) {}
    }
    return out;
  }

  Future<void> _macCliDelete(String key) async {
    await Process.run('security', [
      'delete-generic-password',
      '-s', _service,
      '-a', key,
    ]);
  }

  // --- Windows DPAPI CurrentUser encrypted file ---

  String _winSecretPath(String key) {
    final safe = key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return _paths.file('vault_$safe.dpapi').path;
  }

  Future<void> _windowsDpapiWrite(String key, String value) async {
    final path = _winSecretPath(key);
    final b64 = base64Encode(utf8.encode(value));
    final escapedPath = path.replaceAll("'", "''");
    await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      'Add-Type -AssemblyName System.Security; '
          "\$bytes = [Convert]::FromBase64String('$b64'); "
          '\$enc = [Security.Cryptography.ProtectedData]::Protect(\$bytes, \$null, [Security.Cryptography.DataProtectionScope]::CurrentUser); '
          "[IO.File]::WriteAllBytes('$escapedPath', \$enc)",
    ]);
    await FilePermissions.restrictToOwner(path);
  }

  Future<String?> _windowsDpapiRead(String key) async {
    final path = _winSecretPath(key);
    if (!File(path).existsSync()) return null;
    final escapedPath = path.replaceAll("'", "''");
    final res = await Process.run('powershell', [
      '-NoProfile',
      '-Command',
      'Add-Type -AssemblyName System.Security; '
          "\$enc = [IO.File]::ReadAllBytes('$escapedPath'); "
          '\$dec = [Security.Cryptography.ProtectedData]::Unprotect(\$enc, \$null, [Security.Cryptography.DataProtectionScope]::CurrentUser); '
          '[Convert]::ToBase64String(\$dec)',
    ]);
    if (res.exitCode != 0) return null;
    final b64 = (res.stdout as String).trim();
    if (b64.isEmpty) return null;
    try {
      return utf8.decode(base64Decode(b64));
    } catch (_) {
      return null;
    }
  }

  Future<void> _windowsDpapiDelete(String key) async {
    final f = File(_winSecretPath(key));
    if (f.existsSync()) await f.delete();
  }
}
