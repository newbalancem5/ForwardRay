import 'dart:async';

import 'package:flutter/services.dart';
import 'package:l/l.dart';

/// OS-level power, network and global-hotkey events relevant to VPN stability.
enum SystemEventType {
  sleep,
  wake,
  networkChanged,
  networkLost,
  toggleHotkey,
}

/// Bridges native macOS/Windows sleep, wake and network-change notifications
/// into a Dart broadcast stream.
class SystemEventsService {
  SystemEventsService({Stream<SystemEventType>? overrideStream})
      : _overrideStream = overrideStream;

  static const _eventChannel = EventChannel('forwardray/system_events');
  static const _lifecycleChannel = MethodChannel('forwardray/system_lifecycle');
  static const _nativeToolsChannel = MethodChannel('forwardray/native_tools');

  /// Enables or disables the OS global connect/disconnect hotkey (Cmd+Shift+V
  /// on macOS). Silently no-ops on unsupported platforms/tests.
  Future<void> setGlobalHotkeyEnabled(bool enabled) async {
    try {
      await _nativeToolsChannel.invokeMethod<void>(
        'registerGlobalHotkey',
        {'enabled': enabled},
      );
    } on MissingPluginException {
      // Unsupported platform or test harness.
    } catch (e) {
      l.w('system_events: setGlobalHotkeyEnabled($enabled) failed: $e');
    }
  }

  final Stream<SystemEventType>? _overrideStream;
  Stream<SystemEventType>? _events;

  Stream<SystemEventType> get events {
    if (_overrideStream != null) return _overrideStream;
    return _events ??= _createNativeStream();
  }

  /// Registers a callback invoked by native macOS `applicationShouldTerminate`
  /// (Cmd+Q / logout / shutdown) so the app can cleanly disconnect and restore
  /// the system proxy before the OS terminates the process.
  void registerTerminateHandler(Future<void> Function() onTerminate) {
    _lifecycleChannel.setMethodCallHandler((call) async {
      if (call.method == 'willTerminate') {
        await onTerminate();
      }
    });
  }

  Stream<SystemEventType> _createNativeStream() {
    final controller = StreamController<SystemEventType>.broadcast();
    StreamSubscription<dynamic>? sub;

    controller.onListen = () {
      try {
        sub = _eventChannel.receiveBroadcastStream().listen(
          (raw) {
            final parsed = parseEvent(raw);
            if (parsed != null && !controller.isClosed) {
              l.i('system_events: $parsed');
              controller.add(parsed);
            }
          },
          onError: (Object err) {
            if (err is MissingPluginException) return;
            l.w('system_events: stream error: $err');
          },
        );
      } on MissingPluginException {
        // Running on a platform or test harness without the native channel.
      }
    };

    controller.onCancel = () {
      sub?.cancel();
      sub = null;
    };

    return controller.stream;
  }

  static SystemEventType? parseEvent(dynamic raw) => switch (raw) {
        'sleep' => SystemEventType.sleep,
        'wake' => SystemEventType.wake,
        'network_changed' => SystemEventType.networkChanged,
        'network_lost' => SystemEventType.networkLost,
        'toggle_hotkey' => SystemEventType.toggleHotkey,
        _ => null,
      };
}
