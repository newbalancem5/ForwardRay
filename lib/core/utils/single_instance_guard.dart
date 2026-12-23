import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:l/l.dart';

import '../storage/app_paths.dart';

/// Ensures only a single ForwardRay process runs per user data directory.
///
/// Combines a live loopback IPC check (`instance.port`) with an OS-level
/// exclusive file lock (`app.lock`, released automatically by the kernel on
/// crash/SIGKILL). When a second instance launches, it signals the primary
/// instance to show and focus its window, then exits cleanly.
class SingleInstanceGuard {
  SingleInstanceGuard(this._paths);

  final AppPaths _paths;

  RandomAccessFile? _lockFile;
  ServerSocket? _server;
  String? _token;
  final _focusController = StreamController<void>.broadcast();

  /// Fires whenever a second instance tries to start and asks us to focus.
  Stream<void> get onFocusRequested => _focusController.stream;

  /// Attempts to become the primary instance.
  ///
  /// Returns `true` if this instance became primary. Returns `false` if another
  /// instance is already running (after signalling it to focus).
  Future<bool> acquire() async {
    // 1) If a live instance is already listening on the focus socket, signal
    // it and bow out without touching the lock file.
    if (await _notifyExistingInstance()) {
      return false;
    }

    // 2) Acquire OS-level exclusive lock to prevent two instances starting at
    // the exact same instant from racing past step 1.
    final file = File(_paths.instanceLockPath);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }

    RandomAccessFile? raf;
    try {
      raf = file.openSync(mode: FileMode.write);
      raf.lockSync(FileLock.exclusive);
      raf.truncateSync(0);
      raf.writeStringSync('$pid\n');
      raf.flushSync();
      _lockFile = raf;
    } on FileSystemException {
      try {
        raf?.closeSync();
      } catch (_) {}
      await _notifyExistingInstance();
      return false;
    }

    await _startFocusServer();
    return true;
  }

  Future<void> _startFocusServer() async {
    try {
      final rnd = Random.secure();
      _token = List.generate(
        16,
        (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      await File(_paths.instancePortPath)
          .writeAsString('${server.port}\n$_token', flush: true);

      server.listen((socket) {
        final buf = StringBuffer();
        socket.listen(
          (chunk) async {
            buf.write(utf8.decode(chunk, allowMalformed: true));
            if (buf.toString().contains('\n')) {
              final line = buf.toString().trim();
              if (line == 'FOCUS $_token') {
                if (!_focusController.isClosed) {
                  _focusController.add(null);
                }
                socket.write('OK\n');
                await socket.flush();
              }
              await socket.close();
            }
          },
          onError: (_) => socket.destroy(),
          cancelOnError: true,
        );
      });
    } catch (e) {
      l.w('single_instance: failed to start focus IPC server: $e');
    }
  }

  /// Contacts an already-running primary instance and asks it to focus.
  /// Returns `true` if a live primary acknowledged the request.
  Future<bool> _notifyExistingInstance() async {
    try {
      final portFile = File(_paths.instancePortPath);
      if (!portFile.existsSync()) return false;
      final lines = (await portFile.readAsString()).split('\n');
      if (lines.length < 2) return false;
      final port = int.tryParse(lines[0].trim());
      final token = lines[1].trim();
      if (port == null || port <= 0 || token.isEmpty) return false;

      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(milliseconds: 800),
      );
      try {
        socket.write('FOCUS $token\n');
        await socket.flush();
        final reply = await utf8.decoder
            .bind(socket)
            .join()
            .timeout(const Duration(milliseconds: 800));
        return reply.trim() == 'OK';
      } finally {
        socket.destroy();
      }
    } catch (_) {
      return false;
    }
  }

  Future<void> release() async {
    try {
      await _server?.close();
    } catch (_) {}
    _server = null;

    try {
      final portFile = File(_paths.instancePortPath);
      if (portFile.existsSync()) portFile.deleteSync();
    } catch (_) {}

    try {
      _lockFile?.unlockSync();
      _lockFile?.closeSync();
    } catch (_) {}
    _lockFile = null;

    if (!_focusController.isClosed) {
      await _focusController.close();
    }
  }
}
