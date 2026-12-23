import '../../../proxy/domain/entities/proxy_node.dart';
import '../entities/subscription.dart';

/// Result of fetching a subscription: parsed nodes + updated metadata.
class SubscriptionFetchOutput {
  const SubscriptionFetchOutput({
    required this.nodes,
    this.uploadBytes,
    this.downloadBytes,
    this.totalBytes,
    this.expireAt,
    this.updateIntervalHours,
  });

  final List<ProxyNode> nodes;
  final int? uploadBytes;
  final int? downloadBytes;
  final int? totalBytes;
  final DateTime? expireAt;
  final int? updateIntervalHours;
}

/// Persistence + remote fetching of subscriptions.
abstract class SubscriptionRepository {
  Future<List<Subscription>> getSubscriptions();
  Future<void> saveSubscriptions(List<Subscription> subs);

  /// Downloads and parses a subscription into nodes tagged with its id plus
  /// optional traffic quota and expiry metadata.
  Future<SubscriptionFetchOutput> fetch(Subscription sub);
}
