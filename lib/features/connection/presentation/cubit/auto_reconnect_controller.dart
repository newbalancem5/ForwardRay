import 'dart:async';

/// Manages exponential backoff timers and 1-second UI countdown ticks for
/// automatic reconnection, separated from [ConnectionCubit] (7.1).
class AutoReconnectController {
  AutoReconnectController({List<Duration>? delays})
      : delays = delays ?? defaultDelays;

  static const defaultDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 30),
  ];

  final List<Duration> delays;

  Timer? _attemptTimer;
  Timer? _countdownTimer;
  int? _pendingAttemptIndex;

  int? get pendingAttemptIndex => _pendingAttemptIndex;
  int get totalAttempts => delays.length;

  /// Schedules attempt [attemptIndex] (0-based). Returns the initial countdown
  /// seconds, or null if [attemptIndex] exceeds [delays].
  int? schedule({
    required int attemptIndex,
    required void Function(int remainingSeconds) onTick,
    required void Function() onFire,
  }) {
    cancel();
    if (attemptIndex < 0 || attemptIndex >= delays.length) return null;

    _pendingAttemptIndex = attemptIndex;
    final delay = delays[attemptIndex];
    var remaining = delay.inSeconds;
    if (delay.inMilliseconds > 0 && remaining == 0) {
      remaining = 1;
    }

    if (remaining > 1) {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        remaining--;
        if (remaining <= 0) {
          timer.cancel();
          return;
        }
        onTick(remaining);
      });
    }

    _attemptTimer = Timer(delay, () {
      cancel();
      onFire();
    });

    return remaining;
  }

  void cancel() {
    _attemptTimer?.cancel();
    _attemptTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _pendingAttemptIndex = null;
  }
}
