import 'package:equatable/equatable.dart';

/// A remote subscription that yields a list of proxy nodes plus optional
/// quota / expiry metadata parsed from `subscription-userinfo`.
class Subscription extends Equatable {
  const Subscription({
    required this.id,
    required this.name,
    required this.url,
    this.lastUpdated,
    this.nodeCount = 0,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.expireAt,
    this.updateIntervalHours,
  });

  final String id;
  final String name;
  final String url;
  final DateTime? lastUpdated;
  final int nodeCount;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final DateTime? expireAt;
  final int? updateIntervalHours;

  int? get usedBytes {
    if (uploadBytes == null && downloadBytes == null) return null;
    return (uploadBytes ?? 0) + (downloadBytes ?? 0);
  }

  int? get remainingBytes {
    final total = totalBytes;
    final used = usedBytes;
    if (total == null || total <= 0 || used == null) return null;
    final rem = total - used;
    return rem < 0 ? 0 : rem;
  }

  double? get usageRatio {
    final total = totalBytes;
    final used = usedBytes;
    if (total == null || total <= 0 || used == null) return null;
    return (used / total).clamp(0.0, 1.0);
  }

  bool get isExpired =>
      expireAt != null && expireAt!.isBefore(DateTime.now());

  Subscription copyWith({
    String? name,
    String? url,
    DateTime? lastUpdated,
    int? nodeCount,
    int? uploadBytes,
    int? downloadBytes,
    int? totalBytes,
    DateTime? expireAt,
    int? updateIntervalHours,
  }) =>
      Subscription(
        id: id,
        name: name ?? this.name,
        url: url ?? this.url,
        lastUpdated: lastUpdated ?? this.lastUpdated,
        nodeCount: nodeCount ?? this.nodeCount,
        uploadBytes: uploadBytes ?? this.uploadBytes,
        downloadBytes: downloadBytes ?? this.downloadBytes,
        totalBytes: totalBytes ?? this.totalBytes,
        expireAt: expireAt ?? this.expireAt,
        updateIntervalHours: updateIntervalHours ?? this.updateIntervalHours,
      );

  @override
  List<Object?> get props => [
        id,
        name,
        url,
        lastUpdated,
        nodeCount,
        uploadBytes,
        downloadBytes,
        totalBytes,
        expireAt,
        updateIntervalHours,
      ];
}
