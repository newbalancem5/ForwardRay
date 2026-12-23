import 'package:http/http.dart' as http;

import '../../../../core/error/failure.dart';

/// Raw subscription payload + optional quota/expiry metadata parsed from
/// standard `subscription-userinfo` and `profile-update-interval` headers.
class SubscriptionDownloadResult {
  const SubscriptionDownloadResult({
    required this.body,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.expireAt,
    this.updateIntervalHours,
  });

  final String body;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final DateTime? expireAt;
  final int? updateIntervalHours;
}

/// Downloads the raw body and headers of a subscription URL.
class SubscriptionRemoteDataSource {
  const SubscriptionRemoteDataSource();

  Future<String> download(String url) async =>
      (await downloadWithMeta(url)).body;

  Future<SubscriptionDownloadResult> downloadWithMeta(String url) async {
    try {
      final res = await http.get(
        Uri.parse(url),
        headers: {'User-Agent': 'ForwardRay/1.0 (sing-box)'},
      ).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw NetworkFailure('HTTP ${res.statusCode}');
      }
      return parseResponse(res.body, res.headers);
    } on Failure {
      rethrow;
    } catch (e) {
      throw NetworkFailure('$e');
    }
  }

  /// Parses `subscription-userinfo` (`upload=...; download=...; total=...;
  /// expire=...`) and `profile-update-interval` (hours).
  static SubscriptionDownloadResult parseResponse(
    String body,
    Map<String, String> headers,
  ) {
    final lower = {
      for (final e in headers.entries) e.key.toLowerCase(): e.value,
    };
    int? upload;
    int? download;
    int? total;
    DateTime? expire;

    final userinfo = lower['subscription-userinfo'];
    if (userinfo != null && userinfo.isNotEmpty) {
      for (final part in userinfo.split(';')) {
        final idx = part.indexOf('=');
        if (idx <= 0) continue;
        final k = part.substring(0, idx).trim().toLowerCase();
        final v = int.tryParse(part.substring(idx + 1).trim());
        if (v == null) continue;
        switch (k) {
          case 'upload':
            upload = v;
          case 'download':
            download = v;
          case 'total':
            total = v;
          case 'expire':
            if (v > 0) {
              expire = DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true)
                  .toLocal();
            }
        }
      }
    }

    final intervalRaw = lower['profile-update-interval'];
    final intervalHours =
        intervalRaw != null ? int.tryParse(intervalRaw.trim()) : null;

    return SubscriptionDownloadResult(
      body: body,
      uploadBytes: upload,
      downloadBytes: download,
      totalBytes: total,
      expireAt: expire,
      updateIntervalHours:
          (intervalHours != null && intervalHours > 0) ? intervalHours : null,
    );
  }
}
