import '../../domain/entities/subscription.dart';

extension SubscriptionMapper on Subscription {
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'url': url,
        'lastUpdated': lastUpdated?.toIso8601String(),
        'nodeCount': nodeCount,
        if (uploadBytes != null) 'uploadBytes': uploadBytes,
        if (downloadBytes != null) 'downloadBytes': downloadBytes,
        if (totalBytes != null) 'totalBytes': totalBytes,
        if (expireAt != null) 'expireAt': expireAt!.toIso8601String(),
        if (updateIntervalHours != null)
          'updateIntervalHours': updateIntervalHours,
      };
}

Subscription subscriptionFromJson(Map<String, dynamic> j) => Subscription(
      id: j['id'] as String,
      name: j['name'] as String? ?? 'Subscription',
      url: j['url'] as String? ?? '',
      lastUpdated: j['lastUpdated'] != null
          ? DateTime.tryParse(j['lastUpdated'] as String)
          : null,
      nodeCount: (j['nodeCount'] as num?)?.toInt() ?? 0,
      uploadBytes: (j['uploadBytes'] as num?)?.toInt(),
      downloadBytes: (j['downloadBytes'] as num?)?.toInt(),
      totalBytes: (j['totalBytes'] as num?)?.toInt(),
      expireAt: j['expireAt'] != null
          ? DateTime.tryParse(j['expireAt'] as String)
          : null,
      updateIntervalHours: (j['updateIntervalHours'] as num?)?.toInt(),
    );
