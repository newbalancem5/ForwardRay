import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/core/error/failure.dart';
import 'package:forwardray/core/storage/app_paths.dart';
import 'package:forwardray/features/connection/data/datasources/system_proxy_manager.dart';

class _Slot {
  _Slot({this.enabled = false, this.server = '', this.port = 0});
  bool enabled;
  String server;
  int port;

  String format() => [
        'Enabled: ${enabled ? 'Yes' : 'No'}',
        'Server: $server',
        'Port: $port',
        'Authenticated Proxy Enabled: 0',
      ].join('\n');
}

class _ServiceState {
  _ServiceState({
    _Slot? web,
    _Slot? secure,
    _Slot? socks,
    List<String>? bypass,
  })  : web = web ?? _Slot(),
        secure = secure ?? _Slot(),
        socks = socks ?? _Slot(),
        bypass = bypass ?? [];

  final _Slot web;
  final _Slot secure;
  final _Slot socks;
  List<String> bypass;
}

class _FakeMacNetworkSetup {
  _FakeMacNetworkSetup(this.services);

  final Map<String, _ServiceState> services;
  final Set<String> failingServices = {};
  bool failList = false;

  Future<ProcessResult> run(String exe, List<String> args) async {
    expect(exe, 'networksetup');
    final cmd = args.first;
    if (cmd == '-listallnetworkservices') {
      if (failList) {
        return ProcessResult(0, 1, '', 'permission denied');
      }
      final out = [
        'An asterisk (*) denotes that a network service is disabled.',
        ...services.keys,
      ].join('\n');
      return ProcessResult(0, 0, out, '');
    }

    final service = args[1];
    if (failingServices.contains(service)) {
      return ProcessResult(0, 1, '', 'service $service failed');
    }
    final state = services[service];
    if (state == null) {
      return ProcessResult(0, 1, '', 'unknown service $service');
    }

    switch (cmd) {
      case '-getwebproxy':
        return ProcessResult(0, 0, state.web.format(), '');
      case '-getsecurewebproxy':
        return ProcessResult(0, 0, state.secure.format(), '');
      case '-getsocksfirewallproxy':
        return ProcessResult(0, 0, state.socks.format(), '');
      case '-getproxybypassdomains':
        final out = state.bypass.isEmpty
            ? "There aren't any bypass domains set on $service."
            : state.bypass.join('\n');
        return ProcessResult(0, 0, out, '');
      case '-setwebproxy':
        state.web.server = args[2];
        state.web.port = int.parse(args[3]);
        return ProcessResult(0, 0, '', '');
      case '-setsecurewebproxy':
        state.secure.server = args[2];
        state.secure.port = int.parse(args[3]);
        return ProcessResult(0, 0, '', '');
      case '-setsocksfirewallproxy':
        state.socks.server = args[2];
        state.socks.port = int.parse(args[3]);
        return ProcessResult(0, 0, '', '');
      case '-setwebproxystate':
        state.web.enabled = args[2] == 'on';
        return ProcessResult(0, 0, '', '');
      case '-setsecurewebproxystate':
        state.secure.enabled = args[2] == 'on';
        return ProcessResult(0, 0, '', '');
      case '-setsocksfirewallproxystate':
        state.socks.enabled = args[2] == 'on';
        return ProcessResult(0, 0, '', '');
      case '-setproxybypassdomains':
        final domains = args.sublist(2);
        state.bypass =
            (domains.length == 1 && domains.first == 'Empty') ? [] : domains;
        return ProcessResult(0, 0, '', '');
      default:
        return ProcessResult(0, 1, '', 'unsupported $cmd');
    }
  }
}

void main() {
  late Directory tmpDir;
  late AppPaths paths;

  setUp(() {
    tmpDir = Directory.systemTemp.createTempSync('forwardray_proxy_test_');
    paths = AppPaths.fromDirectory(tmpDir);
  });

  tearDown(() {
    if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
  });

  SystemProxyManager manager(ProcessRunner run) => SystemProxyManager(
        paths,
        runProcess: run,
        isMacOSOverride: true,
        isWindowsOverride: false,
        spawnWatchdog: false,
      );

  test('kill switch reconnect keeps the original backup across attempts', () async {
    final wifi = _ServiceState(
      secure: _Slot(enabled: true, server: '10.0.0.1', port: 3128),
      bypass: ['internal.example'],
    );
    final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
    final mgr = manager(fake.run);
    await mgr.enable(2080);
    await mgr.enable(2080);
    await mgr.disable();
    expect(wifi.web.enabled, isFalse);
    expect(wifi.secure.enabled, isTrue);
    expect(wifi.secure.server, '10.0.0.1');
    expect(wifi.socks.enabled, isFalse);
    expect(wifi.bypass, ['internal.example']);
  });

  for (final crash in [true, false]) {
    test('stale self pointing proxy is disabled on exit (crash=$crash)', () async {
      _Slot stale() => _Slot(enabled: true, server: '127.0.0.1', port: 2080);
      final wifi = _ServiceState(web: stale(), secure: stale(), socks: stale());
      final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
      final mgr = manager(fake.run);
      await mgr.enable(2080);
      if (crash) {
        await manager(fake.run).restore();
      } else {
        await mgr.disable();
      }
      expect([wifi.web, wifi.secure, wifi.socks].any((s) => s.enabled), isFalse);
      expect(File(paths.proxyBackupPath).existsSync(), isFalse);
    });
  }

  test('a successful command with no effect is verified and retried', () async {
    final wifi = _ServiceState();
    final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
    var tries = 0;
    final mgr = manager((exe, args) async {
      if (args.first == '-setwebproxystate' && args.last == 'off' && ++tries == 1) {
        return ProcessResult(0, 0, '', '');
      }
      return fake.run(exe, args);
    });
    await mgr.enable(2080);
    await mgr.disable();
    expect(wifi.web.enabled, isFalse);
    expect(tries, 2);
  });

  test('failed service retains backup, other services still recover', () async {
    final wifi = _ServiceState();
    final usb = _ServiceState();
    final fake = _FakeMacNetworkSetup({'USB': usb, 'Wi-Fi': wifi});
    final mgr = manager(fake.run);
    await mgr.enable(2080);
    fake.failingServices.add('USB');
    await expectLater(mgr.disable(), throwsA(isA<SystemProxyFailure>()));
    expect(wifi.web.enabled, isFalse);
    expect(usb.secure.enabled, isTrue);
    expect(File(paths.proxyBackupPath).existsSync(), isTrue);
    fake.failingServices.clear();
    await manager(fake.run).restore();
    expect(usb.secure.enabled, isFalse);
    expect(File(paths.proxyBackupPath).existsSync(), isFalse);
  });

  test('saves and restores pre-existing local proxy settings on disable', () async {
    final wifi = _ServiceState(
      web: _Slot(enabled: true, server: '127.0.0.1', port: 8888),
      secure: _Slot(enabled: true, server: '127.0.0.1', port: 8888),
      socks: _Slot(enabled: false, server: '', port: 0),
      bypass: ['corp.internal', '*.local'],
    );
    final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
    final mgr = SystemProxyManager(
      paths,
      runProcess: fake.run,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
    );

    await mgr.enable(2080);
    expect(mgr.isEnabled, isTrue);
    expect(wifi.web.enabled, isTrue);
    expect(wifi.web.port, 2080);
    expect(wifi.socks.enabled, isTrue);
    expect(wifi.socks.port, 2080);
    expect(File(paths.proxyBackupPath).existsSync(), isTrue);

    await mgr.disable();
    expect(mgr.isEnabled, isFalse);
    expect(File(paths.proxyBackupPath).existsSync(), isFalse);
    // Original Charles/Proxyman proxy restored intact:
    expect(wifi.web.enabled, isTrue);
    expect(wifi.web.server, '127.0.0.1');
    expect(wifi.web.port, 8888);
    expect(wifi.secure.enabled, isTrue);
    expect(wifi.secure.port, 8888);
    expect(wifi.socks.enabled, isFalse);
    expect(wifi.bypass, ['corp.internal', '*.local']);
  });

  test('does not overwrite proxy slots changed by another app while running',
      () async {
    final wifi = _ServiceState();
    final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
    final mgr = SystemProxyManager(
      paths,
      runProcess: fake.run,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
    );

    await mgr.enable(2080);

    // Another tool takes over the HTTP proxy slot on port 9999.
    wifi.web
      ..enabled = true
      ..server = '127.0.0.1'
      ..port = 9999;

    await mgr.disable();

    // HTTP slot belongs to the other tool -> untouched!
    expect(wifi.web.enabled, isTrue);
    expect(wifi.web.port, 9999);
    // HTTPS and SOCKS slots still belonged to ForwardRay -> restored to off!
    expect(wifi.secure.enabled, isFalse);
    expect(wifi.socks.enabled, isFalse);
  });

  test('restore() ignores foreign loopback proxy when no backup exists',
      () async {
    final wifi = _ServiceState(
      web: _Slot(enabled: true, server: '127.0.0.1', port: 8888),
    );
    final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
    final mgr = SystemProxyManager(
      paths,
      runProcess: fake.run,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
    );

    await mgr.restore();
    expect(wifi.web.enabled, isTrue);
    expect(wifi.web.port, 8888);
  });

  test('restore() recovers from leftover backup after crash', () async {
    final wifi = _ServiceState(
      web: _Slot(enabled: true, server: '10.0.0.2', port: 3128),
      bypass: ['intranet.local'],
    );
    final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
    final first = SystemProxyManager(
      paths,
      runProcess: fake.run,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
    );

    await first.enable(2080);
    // Simulate crash: no disable() called; a fresh instance starts up.
    final second = SystemProxyManager(
      paths,
      runProcess: fake.run,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
    );
    await second.restore();

    expect(wifi.web.enabled, isTrue);
    expect(wifi.web.server, '10.0.0.2');
    expect(wifi.web.port, 3128);
    expect(wifi.secure.enabled, isFalse);
    expect(wifi.socks.enabled, isFalse);
    expect(wifi.bypass, ['intranet.local']);
    expect(File(paths.proxyBackupPath).existsSync(), isFalse);
  });

  test('checks networksetup exit codes and fails when all services fail',
      () async {
    final fake = _FakeMacNetworkSetup({
      'Wi-Fi': _ServiceState(),
      'Broken': _ServiceState(),
    });
    fake.failingServices.add('Broken');

    final mgr = SystemProxyManager(
      paths,
      runProcess: fake.run,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
    );

    // Succeeds on Wi-Fi while skipping Broken.
    await mgr.enable(2080);
    expect(fake.services['Wi-Fi']!.web.port, 2080);
    await mgr.disable();

    // Fails with SystemProxyFailure when every service fails.
    fake.failingServices.add('Wi-Fi');
    await expectLater(
      mgr.enable(2080),
      throwsA(isA<SystemProxyFailure>()),
    );
    expect(mgr.isEnabled, isFalse);
  });

  test('reapplyIfEnabled adds newly appeared service without clobbering backup',
      () async {
    final wifi = _ServiceState(
      web: _Slot(enabled: true, server: '127.0.0.1', port: 8888),
    );
    final fake = _FakeMacNetworkSetup({'Wi-Fi': wifi});
    final mgr = SystemProxyManager(
      paths,
      runProcess: fake.run,
      isMacOSOverride: true,
      isWindowsOverride: false,
      spawnWatchdog: false,
    );

    await mgr.enable(2080);

    // User plugs in USB Ethernet while VPN is active.
    final eth = _ServiceState();
    fake.services['USB Ethernet'] = eth;
    await mgr.reapplyIfEnabled();

    expect(eth.web.enabled, isTrue);
    expect(eth.web.port, 2080);

    // On disable, both Wi-Fi (back to 8888) and Ethernet (back to off) restore.
    await mgr.disable();
    expect(wifi.web.enabled, isTrue);
    expect(wifi.web.port, 8888);
    expect(eth.web.enabled, isFalse);
  });
}
