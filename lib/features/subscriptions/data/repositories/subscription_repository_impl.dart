import '../../../proxy/data/datasources/link_parser.dart';
import '../../domain/entities/subscription.dart';
import '../../domain/repositories/subscription_repository.dart';
import '../datasources/subscription_local_datasource.dart';
import '../datasources/subscription_remote_datasource.dart';

class SubscriptionRepositoryImpl implements SubscriptionRepository {
  SubscriptionRepositoryImpl({
    required SubscriptionLocalDataSource local,
    required SubscriptionRemoteDataSource remote,
    required LinkParser parser,
  })  : _local = local,
        _remote = remote,
        _parser = parser;

  final SubscriptionLocalDataSource _local;
  final SubscriptionRemoteDataSource _remote;
  final LinkParser _parser;

  @override
  Future<List<Subscription>> getSubscriptions() => _local.read();

  @override
  Future<void> saveSubscriptions(List<Subscription> subs) => _local.write(subs);

  @override
  Future<SubscriptionFetchOutput> fetch(Subscription sub) async {
    final res = await _remote.downloadWithMeta(sub.url);
    final nodes = _parser
        .parseMany(res.body)
        .map((n) => n.copyWith(subscriptionId: sub.id))
        .toList();
    return SubscriptionFetchOutput(
      nodes: nodes,
      uploadBytes: res.uploadBytes,
      downloadBytes: res.downloadBytes,
      totalBytes: res.totalBytes,
      expireAt: res.expireAt,
      updateIntervalHours: res.updateIntervalHours,
    );
  }
}
