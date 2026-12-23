import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:l/l.dart';

import '../../../proxy/presentation/cubit/nodes_cubit.dart';
import '../../../settings/presentation/cubit/settings_cubit.dart';
import '../../domain/entities/subscription.dart';
import '../../domain/usecases/add_subscription.dart';
import '../../domain/usecases/delete_subscription.dart';
import '../../domain/usecases/get_subscriptions.dart';
import '../../domain/usecases/update_subscription.dart';

part 'subscriptions_state.dart';

class SubscriptionsCubit extends Cubit<SubscriptionsState> {
  SubscriptionsCubit({
    required GetSubscriptions getSubscriptions,
    required AddSubscription addSubscription,
    required UpdateSubscription updateSubscription,
    required DeleteSubscription deleteSubscription,
    required NodesCubit nodesCubit,
    SettingsCubit? settingsCubit,
    Duration checkPeriod = const Duration(minutes: 15),
    DateTime Function()? now,
  })  : _getSubscriptions = getSubscriptions,
        _addSubscription = addSubscription,
        _updateSubscription = updateSubscription,
        _deleteSubscription = deleteSubscription,
        _nodes = nodesCubit,
        _settings = settingsCubit,
        _checkPeriod = checkPeriod,
        _now = now ?? DateTime.now,
        super(const SubscriptionsState());

  final GetSubscriptions _getSubscriptions;
  final AddSubscription _addSubscription;
  final UpdateSubscription _updateSubscription;
  final DeleteSubscription _deleteSubscription;
  final NodesCubit _nodes;
  final SettingsCubit? _settings;
  final Duration _checkPeriod;
  final DateTime Function() _now;

  Timer? _autoUpdateTimer;

  Future<void> load() async {
    emit(state.copyWith(subscriptions: await _getSubscriptions()));
    startScheduler();
    // Run an immediate due check without blocking startup.
    unawaited(updateDueSubscriptions());
  }

  /// Starts periodic scheduled subscription refresh checks (5.8).
  void startScheduler() {
    _autoUpdateTimer?.cancel();
    _autoUpdateTimer = Timer.periodic(
      _checkPeriod,
      (_) => unawaited(updateDueSubscriptions()),
    );
  }

  /// Updates every subscription whose age exceeds its configured or global
  /// `subscriptionAutoUpdateHours` interval.
  Future<int> updateDueSubscriptions() async {
    final defaultHours = _settings?.settings.subscriptionAutoUpdateHours ?? 24;
    if (defaultHours <= 0) return 0;

    final currentTime = _now();
    var updatedCount = 0;
    for (final sub in [...state.subscriptions]) {
      if (state.updating.contains(sub.id)) continue;
      final intervalHours = sub.updateIntervalHours ?? defaultHours;
      if (intervalHours <= 0) continue;
      final last = sub.lastUpdated;
      final isDue = last == null ||
          currentTime.difference(last) >= Duration(hours: intervalHours);
      if (isDue) {
        l.i('subscriptions: scheduled auto-update for "${sub.name}"');
        await update(sub.id);
        updatedCount++;
      }
    }
    return updatedCount;
  }

  Future<void> add(String name, String url) async {
    final sub = await _addSubscription(name, url);
    emit(state.copyWith(subscriptions: [...state.subscriptions, sub]));
    await update(sub.id);
  }

  Future<void> update(String id) async {
    if (isClosed) return;
    emit(state.copyWith(updating: {...state.updating, id}, clearError: true));
    try {
      final result = await _updateSubscription(id);
      await _nodes.replaceAll(result.nodes);
      if (!isClosed) {
        emit(state.copyWith(
          subscriptions: result.subs,
          updating: {...state.updating}..remove(id),
        ));
      }
    } catch (e) {
      if (!isClosed) {
        emit(state.copyWith(
          error: '$e',
          updating: {...state.updating}..remove(id),
        ));
      }
    }
  }

  Future<void> updateAll() async {
    for (final s in [...state.subscriptions]) {
      await update(s.id);
    }
  }

  Future<void> delete(String id, {bool keepNodes = false}) async {
    final result = await _deleteSubscription(id, keepNodes: keepNodes);
    await _nodes.replaceAll(result.nodes);
    if (!isClosed) {
      emit(state.copyWith(subscriptions: result.subs));
    }
  }

  @override
  Future<void> close() {
    _autoUpdateTimer?.cancel();
    _autoUpdateTimer = null;
    return super.close();
  }
}
