import 'package:flutter_test/flutter_test.dart';
import 'package:forwardray/features/connection/data/datasources/config_builder.dart';
import 'package:forwardray/features/proxy/domain/entities/proxy_node.dart';
import 'package:forwardray/features/settings/data/datasources/running_apps_lister.dart';
import 'package:forwardray/features/settings/data/models/app_settings_model.dart';
import 'package:forwardray/features/settings/domain/entities/app_settings.dart';
import 'package:forwardray/features/settings/domain/repositories/settings_repository.dart';
import 'package:forwardray/features/settings/domain/usecases/get_settings.dart';
import 'package:forwardray/features/settings/domain/usecases/save_settings.dart';
import 'package:forwardray/features/settings/presentation/cubit/settings_cubit.dart';

const bundle = '/Applications/Antigravity.app';

class _Apps extends RunningAppsLister {
  @override
  Future<List<String>> resolveSelections(List<String> entries) async =>
      RunningAppsLister.resolveMacNames(entries, [bundle]);
}

class _Settings implements SettingsRepository {
  AppSettings stored = appSettingsFromJson({
    'perAppMode': 'include',
    'perAppApps': ['antigravity'],
  });

  @override
  Future<AppSettings> load() async => stored;

  @override
  Future<void> save(AppSettings settings) async => stored = settings;
}

void main() {
  test('saved app name covers the bundle and only its helpers', () async {
    final repo = _Settings();
    final cubit = SettingsCubit(
      getSettings: GetSettings(repo),
      saveSettings: SaveSettings(repo),
      appsLister: _Apps(),
    );
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.settings.perAppApps, [bundle]);
    expect(repo.stored.perAppApps, ['antigravity']);
    final config = const ConfigBuilder().build(
      node: const ProxyNode(
        id: 'n',
        name: 'test',
        protocol: ProxyProtocol.vless,
        server: 'example.com',
        port: 443,
      ),
      settings: cubit.settings,
      cacheDir: '/tmp',
    );
    final route = config['route'] as Map;
    final rule = (route['rules'] as List).cast<Map>().singleWhere(
      (r) => r['mode'] == 'or',
    );
    expect(rule['invert'], isTrue);
    expect(rule['outbound'], 'direct');
    expect(route['final'], 'proxy');
    final bundleRule = (rule['rules'] as List).cast<Map>().singleWhere(
      (r) => r.containsKey('process_path_regex'),
    );
    final matches = RegExp(
      (bundleRule['process_path_regex'] as List).single as String,
    );
    for (final path in [
      '$bundle/Contents/MacOS/Antigravity',
      '$bundle/Contents/Resources/bin/language_server',
      '$bundle/Contents/Frameworks/Antigravity Helper.app/Contents/MacOS/Antigravity Helper',
    ]) {
      expect(matches.hasMatch(path), isTrue, reason: path);
    }
    expect(
      matches.hasMatch(
        '/Applications/Other.app/Contents/Resources/bin/language_server',
      ),
      isFalse,
    );
    expect(
      matches.hasMatch('$bundle.backup/Contents/MacOS/Antigravity'),
      isFalse,
    );
    await cubit.save(
      cubit.settings.copyWith(
        perAppMode: PerAppMode.exclude,
        perAppApps: ['Antigravity.app', bundle, 'custom-tool'],
      ),
    );
    expect(repo.stored.perAppApps, [bundle, 'custom-tool']);
    expect(repo.stored.perAppMode, PerAppMode.exclude);
  });

  test(
    'manual names only resolve when unambiguous and explicit paths stay exact',
    () {
      const other = '/Users/demo/Applications/Antigravity.app';
      expect(
        RunningAppsLister.resolveMacNames(
          ['antigravity', other, 'custom-tool', 'chrome.exe'],
          [bundle, other],
        ),
        ['antigravity', other, 'custom-tool', 'chrome.exe'],
      );
      expect(
        RunningAppsLister.resolveMacNames(
          [' Other APP ', 'other app.app', 'antigravity'],
          ['/Applications/Other App.app', bundle],
        ),
        ['/Applications/Other App.app', bundle],
      );
    },
  );
}
