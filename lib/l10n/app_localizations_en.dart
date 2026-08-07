// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'ForwardRay';

  @override
  String get navHome => 'Home';

  @override
  String get navServers => 'Servers';

  @override
  String get navSubscriptions => 'Subscriptions';

  @override
  String get navRouting => 'Routing';

  @override
  String get navSettings => 'Settings';

  @override
  String get connect => 'Connect';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get connecting => 'Connecting…';

  @override
  String get statusConnected => 'Connected';

  @override
  String get statusDisconnected => 'Disconnected';

  @override
  String get statusError => 'Error';

  @override
  String get tapToConnect => 'Tap to connect';

  @override
  String get tapToDisconnect => 'Tap to disconnect';

  @override
  String get selectedServer => 'Selected server';

  @override
  String get noServerSelected => 'No server selected';

  @override
  String get selectServer => 'Select server';

  @override
  String get tapToChangeServer => 'Tap to change';

  @override
  String get uploadSpeed => 'Upload';

  @override
  String get downloadSpeed => 'Download';

  @override
  String get totalUp => 'Total up';

  @override
  String get totalDown => 'Total down';

  @override
  String get addServer => 'Add server';

  @override
  String get importFromClipboard => 'Import from clipboard';

  @override
  String get pingAll => 'Test all';

  @override
  String get noServers =>
      'No servers yet. Add one from a share link or a subscription.';

  @override
  String get deleteServer => 'Delete';

  @override
  String get renameServer => 'Rename';

  @override
  String get testLatency => 'Test latency';

  @override
  String get addFromLink => 'Add from link';

  @override
  String get pasteLinkHint =>
      'Paste vless:// vmess:// trojan:// ss:// links (one per line)';

  @override
  String serversAdded(int count) {
    return '$count server(s) added';
  }

  @override
  String get nothingParsed => 'Couldn\'t parse any servers';

  @override
  String ms(int value) {
    return '$value ms';
  }

  @override
  String get untested => 'untested';

  @override
  String get timeout => 'timeout';

  @override
  String get addSubscription => 'Add subscription';

  @override
  String get subscriptionName => 'Name';

  @override
  String get subscriptionUrl => 'URL';

  @override
  String get updateAll => 'Update all';

  @override
  String get update => 'Update';

  @override
  String get delete => 'Delete';

  @override
  String lastUpdated(String date) {
    return 'Updated: $date';
  }

  @override
  String get never => 'never';

  @override
  String nodesCount(int count) {
    return '$count servers';
  }

  @override
  String get noSubscriptions =>
      'No subscriptions. Add a subscription URL to fetch servers.';

  @override
  String get updating => 'Updating…';

  @override
  String updateFailed(String error) {
    return 'Update failed: $error';
  }

  @override
  String get routingMode => 'Routing mode';

  @override
  String get routingModeDesc => 'How traffic is routed through the core';

  @override
  String get modeGlobal => 'Global';

  @override
  String get modeRule => 'Rule based';

  @override
  String get modeDirect => 'Direct';

  @override
  String get bypassLan => 'Bypass LAN';

  @override
  String get bypassLanDesc => 'Keep local / private addresses off the proxy';

  @override
  String get blockAds => 'Block ads';

  @override
  String get blockAdsDesc =>
      'Drop known ad/tracker domains (rule list is fetched through the proxy on connect)';

  @override
  String get routingRules => 'Custom rules';

  @override
  String get routingRulesDesc => 'Applied top to bottom in Rule based mode';

  @override
  String get rulesPresets => 'Presets';

  @override
  String get presetRussia => 'Russia — RU sites bypass the proxy';

  @override
  String get presetChina => 'China — CN sites bypass the proxy';

  @override
  String get importRules => 'Import';

  @override
  String get importRulesTitle => 'Import rules';

  @override
  String get importRulesHint =>
      'Paste a JSON rules array or a happ://routing/… link';

  @override
  String rulesAdded(int count) {
    return '$count rule(s) added';
  }

  @override
  String get rulesImportFailed => 'Couldn\'t parse any rules';

  @override
  String get copyRulesJson => 'Copy as JSON';

  @override
  String get rulesCopied => 'Rules copied to clipboard';

  @override
  String get noRules => 'No custom rules yet. Import rules or apply a preset.';

  @override
  String get rulesInactiveHint =>
      'Rules apply only in \"Rule based\" mode — select it above';

  @override
  String get deleteRule => 'Delete rule';

  @override
  String get perAppTitle => 'Per-app VPN';

  @override
  String get perAppDesc => 'Which applications go through the VPN';

  @override
  String get perAppModeOff => 'All apps';

  @override
  String get perAppModeInclude => 'Only selected';

  @override
  String get perAppModeExclude => 'All except selected';

  @override
  String get perAppNote =>
      'Applies to apps that use the system proxy. Command-line tools that ignore proxy settings bypass the VPN either way.';

  @override
  String get addApp => 'Add app';

  @override
  String get selectApps => 'Select apps';

  @override
  String get searchApps => 'Search apps…';

  @override
  String get runningAppsEmpty =>
      'Couldn\'t list running apps — enter a process name below';

  @override
  String get processNameHint => 'Process name, e.g. Telegram or chrome.exe';

  @override
  String get noAppsAdded => 'No apps added yet';

  @override
  String get outboundProxy => 'Proxy';

  @override
  String get outboundDirect => 'Direct';

  @override
  String get outboundBlock => 'Block';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get minimizeToTray => 'Minimize to tray on close';

  @override
  String get minimizeToTrayDesc =>
      'Keep running in the tray instead of quitting';

  @override
  String get launchAtStartup => 'Launch at startup';

  @override
  String get autoConnect => 'Auto-connect on launch';

  @override
  String get settingsNetwork => 'Network';

  @override
  String get localPort => 'Local proxy port';

  @override
  String get clashApiPort => 'Clash API port';

  @override
  String get settingsCore => 'Core';

  @override
  String get coreInstalled => 'sing-box installed';

  @override
  String get coreNotInstalled => 'sing-box not found';

  @override
  String get installCore => 'Install core…';

  @override
  String get downloadCore => 'Download core';

  @override
  String get downloadingCore => 'Downloading sing-box…';

  @override
  String get coreInstalledOk => 'Core installed';

  @override
  String get about => 'About';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get add => 'Add';

  @override
  String get close => 'Close';

  @override
  String get confirmDeleteTitle => 'Delete?';

  @override
  String confirmDeleteNode(String name) {
    return 'Delete server \"$name\"?';
  }

  @override
  String confirmDeleteSub(String name) {
    return 'Delete subscription \"$name\"? Its servers will be removed too.';
  }
}
