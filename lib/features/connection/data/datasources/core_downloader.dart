import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:l/l.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/storage/app_paths.dart';

typedef BinaryVerifier = Future<bool> Function(String binaryPath);

/// Downloads the sing-box core for the current platform/arch from the official
/// SagerNet GitHub releases, verifies SHA-256 integrity, validates execution,
/// and installs atomically with automatic rollback on failure.
class CoreDownloader {
  CoreDownloader(
    this._paths, {
    Future<List<int>> Function(String url, void Function(double)? onProgress)?
        fetchBytes,
    Future<String?> Function(String version, String asset)? fetchExpectedSha256,
    BinaryVerifier? verifyBinary,
  })  : _fetchBytes = fetchBytes,
        _fetchExpectedSha256 = fetchExpectedSha256,
        _verifyBinary = verifyBinary;

  final AppPaths _paths;
  final Future<List<int>> Function(String url, void Function(double)? onProgress)?
      _fetchBytes;
  final Future<String?> Function(String version, String asset)?
      _fetchExpectedSha256;
  final BinaryVerifier? _verifyBinary;

  static const _repo = 'SagerNet/sing-box';

  /// Verifies [bytes] against [expectedHex] SHA-256 digest (case-insensitive).
  static bool verifySha256(List<int> bytes, String expectedHex) {
    final actual = sha256.convert(bytes).toString().toLowerCase();
    return actual == expectedHex.trim().toLowerCase();
  }

  /// Downloads sing-box [version] (e.g. "1.11.15"), verifies integrity and
  /// atomically replaces any existing binary with rollback on failure.
  Future<void> download(
    String version, {
    void Function(double)? onProgress,
    String? expectedSha256,
  }) async {
    final asset = await _assetName(version);
    final url = 'https://github.com/$_repo/releases/download/v$version/$asset';
    final bytes = await (_fetchBytes != null
        ? _fetchBytes(url, onProgress)
        : _fetch(url, onProgress));

    final digest = expectedSha256 ??
        await (_fetchExpectedSha256 != null
            ? _fetchExpectedSha256(version, asset)
            : _fetchReleaseAssetSha256(version, asset));
    if (digest != null && digest.isNotEmpty) {
      if (!verifySha256(bytes, digest)) {
        throw CoreStartFailure(
          'SHA-256 integrity check failed for $asset — download rejected',
        );
      }
      l.i('core_downloader: SHA-256 verified for $asset');
    } else {
      l.w('core_downloader: no trusted SHA-256 digest published for $asset');
    }

    final binary = _extractBinary(asset, bytes);
    if (binary == null || binary.isEmpty) {
      throw CoreStartFailure('sing-box binary not found in $asset');
    }

    await installWithRollback(binary);
  }

  /// Installs [binary] atomically, verifying it runs cleanly (`sing-box version`
  /// and config check if `config.json` exists). Restores the previous binary
  /// automatically if anything fails.
  Future<void> installWithRollback(List<int> binary) async {
    final dir = Directory(_paths.binDir);
    if (!dir.existsSync()) dir.createSync(recursive: true);

    final target = File(_paths.installedBinaryPath);
    final staging = File('${_paths.installedBinaryPath}.new');
    final backup = File('${_paths.installedBinaryPath}.bak');

    var backedUp = false;
    try {
      await staging.writeAsBytes(binary, flush: true);
      if (!Platform.isWindows) {
        await Process.run('chmod', ['755', staging.path]);
      }

      // Verify the staged binary survived AV quarantine and actually executes.
      if (!staging.existsSync() ||
          (_verifyBinary == null && await staging.length() < 1000000)) {
        throw const CoreStartFailure(
          'Core file missing or truncated after extract — it may have been '
          'blocked by antivirus. Allow sing-box and try again.',
        );
      }

      final ok = await (_verifyBinary != null
          ? _verifyBinary(staging.path)
          : _defaultVerifyBinary(staging.path));
      if (!ok) {
        throw const CoreStartFailure(
          'Downloaded sing-box failed self-check; keeping previous version',
        );
      }

      if (target.existsSync()) {
        if (backup.existsSync()) await backup.delete();
        await target.copy(backup.path);
        backedUp = true;
      }

      if (Platform.isWindows && target.existsSync()) {
        await target.delete();
      }
      await staging.rename(target.path);

      if (backup.existsSync()) {
        try {
          await backup.delete();
        } catch (_) {}
      }
      l.i('core_downloader: installed verified core at ${target.path}');
    } catch (e) {
      // Clean up staged artifact and roll back to previous working core.
      try {
        if (staging.existsSync()) await staging.delete();
      } catch (_) {}
      if (backedUp && backup.existsSync()) {
        try {
          if (target.existsSync()) await target.delete();
          await backup.rename(target.path);
          l.w('core_downloader: rolled back to previous sing-box after error: $e');
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<bool> _defaultVerifyBinary(String binaryPath) async {
    try {
      final ver = await Process.run(binaryPath, ['version'])
          .timeout(const Duration(seconds: 5));
      if (ver.exitCode != 0) return false;
      final cfg = File(_paths.configPath);
      if (cfg.existsSync()) {
        final chk = await Process.run(
          binaryPath,
          ['check', '-c', cfg.path],
          workingDirectory: _paths.cacheDir,
        ).timeout(const Duration(seconds: 5));
        if (chk.exitCode != 0) {
          l.w('core_downloader: new core failed config check: ${chk.stderr}');
          return false;
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Queries GitHub's release API for the asset's official SHA-256 digest
  /// (supported on GitHub releases via `digest: "sha256:<hex>"`).
  Future<String?> _fetchReleaseAssetSha256(String version, String asset) async {
    final client = http.Client();
    try {
      final uri = Uri.parse(
        'https://api.github.com/repos/$_repo/releases/tags/v$version',
      );
      final resp = await client.get(
        uri,
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final j = jsonDecode(resp.body) as Map<String, dynamic>;
      final assets = (j['assets'] as List?) ?? const [];
      for (final item in assets) {
        if (item is! Map) continue;
        if (item['name'] != asset) continue;
        final digest = item['digest'] as String?;
        if (digest != null && digest.startsWith('sha256:')) {
          return digest.substring('sha256:'.length).trim();
        }
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  Future<List<int>> _fetch(String url, void Function(double)? onProgress) async {
    final client = http.Client();
    try {
      final resp = await client.send(http.Request('GET', Uri.parse(url)));
      if (resp.statusCode != 200) {
        throw NetworkFailure('HTTP ${resp.statusCode}');
      }
      final total = resp.contentLength ?? 0;
      final bytes = <int>[];
      var received = 0;
      await for (final chunk in resp.stream) {
        bytes.addAll(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      onProgress?.call(1);
      return bytes;
    } on Failure {
      rethrow;
    } catch (e) {
      throw NetworkFailure('$e');
    } finally {
      client.close();
    }
  }

  List<int>? _extractBinary(String asset, List<int> bytes) {
    final Archive archive;
    if (asset.endsWith('.zip')) {
      archive = ZipDecoder().decodeBytes(bytes);
    } else {
      final tar = GZipDecoder().decodeBytes(bytes);
      archive = TarDecoder().decodeBytes(tar);
    }
    ArchiveFile? largest;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final base = file.name.replaceAll('\\', '/').split('/').last.toLowerCase();
      if (base == 'sing-box' || base == 'sing-box.exe') {
        return file.readBytes();
      }
      if (largest == null || file.size > largest.size) largest = file;
    }
    return largest?.readBytes();
  }

  Future<String> _assetName(String version) async {
    if (Platform.isMacOS) {
      return 'sing-box-$version-darwin-${await _unixArch()}.tar.gz';
    }
    if (Platform.isLinux) {
      return 'sing-box-$version-linux-${await _unixArch()}.tar.gz';
    }
    if (Platform.isWindows) {
      return 'sing-box-$version-windows-${_winArch()}.zip';
    }
    throw const CoreStartFailure('unsupported platform');
  }

  Future<String> _unixArch() async {
    try {
      final res = await Process.run('uname', ['-m']);
      final m = (res.stdout as String).trim().toLowerCase();
      if (m == 'arm64' || m == 'aarch64') return 'arm64';
      if (m.contains('armv7')) return 'armv7';
      return 'amd64';
    } catch (_) {
      return 'amd64';
    }
  }

  String _winArch() {
    final a = (Platform.environment['PROCESSOR_ARCHITECTURE'] ?? 'AMD64')
        .toUpperCase();
    return a.contains('ARM') ? 'arm64' : 'amd64';
  }
}
