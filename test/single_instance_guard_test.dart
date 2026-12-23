import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/core/storage/app_paths.dart';
import 'package:forwardray/core/utils/single_instance_guard.dart';

void main() {
  late Directory tmpDir;
  late AppPaths paths;

  setUp(() {
    tmpDir = Directory.systemTemp.createTempSync('forwardray_instance_test_');
    paths = AppPaths.fromDirectory(tmpDir);
  });

  tearDown(() {
    if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
  });

  test('prevents second instance and signals primary to focus (1.10)', () async {
    final primary = SingleInstanceGuard(paths);
    final secondary = SingleInstanceGuard(paths);
    addTearDown(primary.release);
    addTearDown(secondary.release);

    expect(await primary.acquire(), isTrue);

    final focused = Completer<void>();
    final sub = primary.onFocusRequested.listen((_) {
      if (!focused.isCompleted) focused.complete();
    });
    addTearDown(sub.cancel);

    expect(await secondary.acquire(), isFalse);
    await focused.future.timeout(const Duration(seconds: 2));

    await primary.release();

    final third = SingleInstanceGuard(paths);
    addTearDown(third.release);
    expect(await third.acquire(), isTrue);
  });
}
