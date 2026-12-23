import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/core/storage/app_paths.dart';
import 'package:forwardray/features/connection/data/datasources/config_builder.dart';
import 'package:forwardray/features/connection/data/datasources/kill_switch_manager.dart';
import 'package:forwardray/features/connection/data/datasources/network_diagnostics_service.dart';
import 'package:forwardray/features/connection/domain/entities/active_connection.dart';
import 'package:forwardray/features/proxy/domain/entities/proxy_node.dart';
import 'package:forwardray/features/settings/data/datasources/app_process_diagnostics.dart';
import 'package:forwardray/features/settings/data/datasources/running_apps_lister.dart';
import 'package:forwardray/features/settings/data/models/app_settings_model.dart';
import 'package:forwardray/features/settings/domain/entities/app_settings.dart';
import 'package:forwardray/features/settings/domain/entities/routing_profile.dart';
import 'package:forwardray/features/settings/domain/repositories/settings_repository.dart';
import 'package:forwardray/features/settings/domain/usecases/get_settings.dart';
import 'package:forwardray/features/settings/domain/usecases/save_settings.dart';
import 'package:forwardray/features/settings/presentation/cubit/settings_cubit.dart';

const _testNode = ProxyNode(
  id: 'n1',
  name: 'EU',
  protocol: ProxyProtocol.vless,
  server: '203.0.113.10',
  port: 443,
  uuid: '11111111-2222-3333-4444-555555555555',
);

class _MemorySettingsRepo implements SettingsRepository {
  AppSettings stored = const AppSettings();

  @override
  Future<AppSettings> load() async => stored;

  @override
  Future<void> save(AppSettings settings) async => stored = settings;
}

class _FakeAppsLister extends RunningAppsLister {
  const _FakeAppsLister(this.apps);
  final List<String> apps;

  @override
  Future<List<String>> list() async => apps;

  @override
  Future<List<String>> resolveSelections(List<String> entries) async => entries;
}

void main() {
  test('TUN mode config adds tun inbound with IPv4/IPv6, auto_route and strict_route (2.4 & 2.5)',
      () {
    const builder = ConfigBuilder();
    final cfg = builder.build(
      node: _testNode,
      settings: const AppSettings(
        connectionMode: ConnectionMode.tun,
        perAppMode: PerAppMode.include,
        perAppApps: ['/Applications/Antigravity.app'],
      ),
      cacheDir: '/tmp/cache',
    );

    final inbounds = (cfg['inbounds'] as List).cast<Map<String, dynamic>>();
    expect(inbounds.map((i) => i['type']), ['tun', 'mixed']);

    final tun = inbounds.first;
    expect(tun['address'], [
      ConfigBuilder.tunAddressIpv4,
      ConfigBuilder.tunAddressIpv6,
    ]);
    expect(tun['auto_route'], isTrue);
    expect(tun['strict_route'], isTrue);
    expect(tun['stack'], 'mixed');

    final dns = cfg['dns'] as Map<String, dynamic>;
    expect(dns['independent_cache'], isTrue);
  });

  test('ActiveConnection summarizes per-app routes as proxy, direct and mixed (2.6)',
      () {
    final c1 = ActiveConnection.fromClashJson({
      'id': '1',
      'metadata': {
        'network': 'tcp',
        'host': 'googleapis.com',
        'destinationIP': '142.250.1.1',
        'destinationPort': '443',
        'processPath':
            '/Applications/Antigravity.app/Contents/Resources/bin/language_server',
      },
      'chains': ['proxy'],
      'rule': 'final',
      'upload': 100,
      'download': 200,
    });
    final c2 = ActiveConnection.fromClashJson({
      'id': '2',
      'metadata': {
        'network': 'tcp',
        'host': 'ya.ru',
        'destinationIP': '77.88.55.242',
        'destinationPort': '443',
        'processPath':
            '/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Helper.app/Contents/MacOS/Google Chrome Helper',
      },
      'chains': ['direct'],
      'rule': 'geosite-ru',
      'upload': 50,
      'download': 50,
    });
    final c3 = ActiveConnection.fromClashJson({
      'id': '3',
      'metadata': {
        'network': 'tcp',
        'host': 'github.com',
        'destinationIP': '140.82.121.4',
        'destinationPort': '443',
        'processPath':
            '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      },
      'chains': ['proxy'],
      'rule': 'final',
      'upload': 10,
      'download': 10,
    });

    final summary = ActiveConnection.summarizeByApp([c1, c2, c3]);
    expect(
      summary['/applications/antigravity.app'],
      AppEffectiveRoute.proxy,
    );
    expect(
      summary['/applications/google chrome.app'],
      AppEffectiveRoute.mixed,
    );
  });

  test('AppProcessDiagnostics detects Antigravity helpers, child processes and proxy bypass risk (2.7)',
      () async {
    const psOutput = '''
  100     1 /Applications/Antigravity.app/Contents/MacOS/Antigravity
  101   100 /Applications/Antigravity.app/Contents/Frameworks/Antigravity Helper.app/Contents/MacOS/Antigravity Helper
  102   101 /Applications/Antigravity.app/Contents/Resources/bin/language_server
  200     1 /Applications/Safari.app/Contents/MacOS/Safari
''';
    final diag = AppProcessDiagnostics(
      runProcess: (exe, args) async => ProcessResult(0, 0, psOutput, ''),
      isMacOSOverride: true,
      isWindowsOverride: false,
    );

    // System Proxy mode with zero observed connections -> flags bypass risk.
    final proxyReport = await diag.inspect(
      appEntry: '/Applications/Antigravity.app',
      settings: const AppSettings(connectionMode: ConnectionMode.systemProxy),
      activeConnections: const [],
      isVpnConnected: true,
    );
    expect(proxyReport.processes.map((p) => p.name), [
      'Antigravity',
      'Antigravity Helper',
      'language_server',
    ]);
    expect(proxyReport.processes.every((p) => p.matchesPerAppRule), isTrue);
    expect(proxyReport.hasSystemProxyBypassRisk, isTrue);

    // TUN mode with language_server seen on proxy -> no warning, shows Proxy.
    final tunReport = await diag.inspect(
      appEntry: '/Applications/Antigravity.app',
      settings: const AppSettings(connectionMode: ConnectionMode.tun),
      activeConnections: [
        const ActiveConnection(
          id: 'c1',
          network: 'tcp',
          host: 'googleapis.com',
          destinationIp: '142.250.1.1',
          destinationPort: '443',
          processPath:
              '/Applications/Antigravity.app/Contents/Resources/bin/language_server',
          chains: ['proxy'],
          rule: 'final',
          upload: 10,
          download: 20,
        ),
      ],
      isVpnConnected: true,
    );
    expect(tunReport.hasSystemProxyBypassRisk, isFalse);
    final ls = tunReport.processes.firstWhere((p) => p.name == 'language_server');
    expect(ls.effectiveRoute, AppEffectiveRoute.proxy);
    expect(ls.activeConnectionCount, 1);
  });

  test('NetworkDiagnosticsService checks IPv4, IPv6, DNS and exit country independently (2.8)',
      () async {
    final service = NetworkDiagnosticsService(
      fetcher: (uri, {int? proxyPort, Duration timeout = const Duration(seconds: 5)}) async {
        expect(proxyPort, 2080);
        if (uri.host == 'ip-api.com') {
          return '{"status":"success","country":"Netherlands","countryCode":"NL","city":"Amsterdam","isp":"Example Hosting","query":"198.51.100.42"}';
        }
        if (uri.host == 'api6.ipify.org') {
          return null; // IPv6 blocked -> no IPv6 leak
        }
        if (uri.host == 'edns.ip-api.com') {
          return '{"dns":{"ip":"1.1.1.1","geo":"Netherlands - Cloudflare"}}';
        }
        return null;
      },
    );

    final res = await service.run(
      isConnected: true,
      settings: const AppSettings(
        connectionMode: ConnectionMode.systemProxy,
        localPort: 2080,
      ),
    );

    expect(res.ipv4, '198.51.100.42');
    expect(res.ipv6, isNull);
    expect(res.country, 'Netherlands');
    expect(res.countryCode, 'NL');
    expect(res.dnsIp, '1.1.1.1');
    expect(res.dnsGeo, 'Netherlands - Cloudflare');
    expect(res.errors, isEmpty);
  });

  test('KillSwitchManager builds strict macOS pf rules and persists state (2.9)',
      () async {
    final tmp = Directory.systemTemp.createTempSync('forwardray_ks_test_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final paths = AppPaths.fromDirectory(tmp);
    final ks = KillSwitchManager(
      paths,
      isMacOSOverride: true,
      isWindowsOverride: false,
    );

    final pfPath = await ks.prepare(
      mode: ConnectionMode.tun,
      serverHost: '203.0.113.10',
      serverPort: 443,
      bypassLan: true,
    );

    expect(ks.isArmed, isTrue);
    expect(ks.hasLeftoverState(), isTrue);
    expect(pfPath, isNotNull);
    final rules = File(pfPath!).readAsStringSync();
    expect(rules, contains('pass quick on lo0 all'));
    expect(rules, contains('pass quick on utun all'));
    expect(rules, contains('to 203.0.113.10 port 443'));
    expect(rules, contains('block drop out quick all'));

    await ks.markDisarmed();
    expect(ks.isArmed, isFalse);
    expect(ks.hasLeftoverState(), isFalse);
  });

  test('Routing profiles auto-match installed apps and persist custom profiles (2.10)',
      () async {
    final repo = _MemorySettingsRepo();
    const installed = [
      '/Applications/Antigravity.app',
      '/Applications/Google Chrome.app',
      '/Applications/Arc.app',
      '/Applications/Steam.app',
      '/Applications/Calculator.app',
    ];
    final cubit = SettingsCubit(
      getSettings: GetSettings(repo),
      saveSettings: SaveSettings(repo),
      appsLister: const _FakeAppsLister(installed),
    );
    addTearDown(cubit.close);

    // Apply Work built-in profile -> selects Antigravity.
    final work = RoutingProfile.builtInProfiles
        .firstWhere((p) => p.id == BuiltInProfileIds.work);
    await cubit.applyRoutingProfile(work);
    expect(cubit.settings.activeRoutingProfileId, BuiltInProfileIds.work);
    expect(cubit.settings.perAppMode, PerAppMode.include);
    expect(cubit.settings.perAppApps, ['/Applications/Antigravity.app']);

    // Apply Browser built-in profile -> selects Chrome & Arc.
    final browser = RoutingProfile.builtInProfiles
        .firstWhere((p) => p.id == BuiltInProfileIds.browser);
    await cubit.applyRoutingProfile(browser);
    expect(cubit.settings.perAppApps, [
      '/Applications/Google Chrome.app',
      '/Applications/Arc.app',
    ]);

    // Save custom profile and round-trip through JSON serialization.
    final custom = await cubit.saveCurrentAsProfile('My Dev Setup');
    expect(cubit.settings.customProfiles, hasLength(1));
    final json = cubit.settings.toJson();
    final restored = appSettingsFromJson(json);
    expect(restored.customProfiles.single.name, 'My Dev Setup');
    expect(restored.connectionMode, ConnectionMode.systemProxy);
    expect(restored.killSwitch, isFalse);

    await cubit.deleteCustomProfile(custom.id);
    expect(cubit.settings.customProfiles, isEmpty);
    expect(cubit.settings.activeRoutingProfileId, isNull);
  });
}
