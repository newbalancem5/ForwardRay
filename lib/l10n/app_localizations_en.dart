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
  String get disconnecting => 'Disconnecting…';

  @override
  String get reconnecting => 'Reconnecting…';

  @override
  String get compactWindow => 'Compact window';

  @override
  String get fullWindow => 'Full window';

  @override
  String get hideAddress => 'Hide IP';

  @override
  String get showAddress => 'Show IP';

  @override
  String get checkAddress => 'Check IP';

  @override
  String get checkAddressHint =>
      'Check the external IP and country of ForwardRay via ipwho.is. Other apps may use different routes.';

  @override
  String get addressFailed => 'IP unavailable';

  @override
  String get checkingAddress => 'Checking IP…';

  @override
  String get lastMinute => 'Last 60 seconds';

  @override
  String get sessionTime => 'Session duration';

  @override
  String get previousTotals => 'Last session';

  @override
  String get startProxy => 'Starting proxy';

  @override
  String get stopProxy => 'Stopping proxy';

  @override
  String get retryConnection => 'Retry connection';

  @override
  String get directMode => 'Direct connection';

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
  String get tapToCancelReconnect => 'Tap to cancel reconnect';

  @override
  String get cancelReconnect => 'Cancel reconnect';

  @override
  String reconnectingIn(int attempt, int total, int seconds) {
    return 'Reconnecting (attempt $attempt/$total) in ${seconds}s…';
  }

  @override
  String reconnectingAttempt(int attempt, int total) {
    return 'Reconnecting (attempt $attempt/$total)…';
  }

  @override
  String get serverUnreachable =>
      'Server is unreachable or cannot access the internet';

  @override
  String coreExitedUnexpectedly(int code) {
    return 'sing-box exited unexpectedly (code $code)';
  }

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
  String get minimizeToDock => 'Minimize to Dock on close';

  @override
  String get minimizeToDockDesc =>
      'Reopen the window from the Dock. The connection stays active.';

  @override
  String get antigravityFallback =>
      'If macOS cannot identify the app, requests to three Antigravity API hosts may use the VPN even from other apps.';

  @override
  String get perAppStartHint =>
      'After connecting, quit and reopen the selected apps. Click an app in the list to inspect its route. If some requests still go directly, use TUN mode.';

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
  String get autoReconnect => 'Auto-reconnect';

  @override
  String get autoReconnectDesc =>
      'Automatically reconnect if the core exits or the network changes';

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

  @override
  String get connectionModeTitle => 'Connection mode';

  @override
  String get connectionModeDesc => 'How ForwardRay intercepts system traffic';

  @override
  String get connModeProxy => 'System proxy';

  @override
  String get connModeTun => 'TUN (all apps)';

  @override
  String get connModeTunNote =>
      'TUN captures apps and helper processes that ignore the OS proxy (requests administrator permission once per session).';

  @override
  String get elevationCancelled =>
      'Administrator permission is required for TUN mode';

  @override
  String get killSwitchTitle => 'Kill Switch';

  @override
  String get killSwitchDesc =>
      'Keep non-VPN traffic blocked if sing-box crashes or the network drops while reconnecting';

  @override
  String get killSwitchActiveBanner =>
      'Kill Switch is active — non-VPN traffic is blocked';

  @override
  String get disableKillSwitch => 'Disable';

  @override
  String get routingProfilesTitle => 'Routing profiles';

  @override
  String get routingProfilesDesc =>
      'One-click presets for work, browser, games or all apps';

  @override
  String get profileAll => 'All apps';

  @override
  String get profileWork => 'Work';

  @override
  String get profileBrowser => 'Browser';

  @override
  String get profileGames => 'Games';

  @override
  String get saveProfile => 'Save current';

  @override
  String get profileNameHint => 'Profile name';

  @override
  String profileApplied(String name) {
    return 'Profile \"$name\" applied';
  }

  @override
  String get perAppTunNote =>
      'In TUN mode, all sockets of selected apps — including child helpers such as language_server — are intercepted at the network level.';

  @override
  String get appDiagnostics => 'Process diagnostics';

  @override
  String appDiagnosticsTitle(String app) {
    return 'Helper processes: $app';
  }

  @override
  String get appDiagnosticsEmpty =>
      'No running processes found for this app. Launch the app and refresh.';

  @override
  String get appDiagnosticsProxyWarning =>
      'Running in System Proxy mode with no traffic seen by sing-box. Child helpers may be bypassing the proxy — switch to TUN mode.';

  @override
  String get routeEffectiveProxy => 'Proxy';

  @override
  String get routeEffectiveDirect => 'Direct';

  @override
  String get routeEffectiveMixed => 'Mixed';

  @override
  String get routeEffectiveUnknown => 'No traffic';

  @override
  String get ruleMatched => 'Rule matched';

  @override
  String get ruleNotMatched => 'Not matched';

  @override
  String get networkDiagnostics => 'Network check';

  @override
  String get networkDiagnosticsTitle => 'IPv4 / IPv6 / DNS / Exit Country';

  @override
  String get runCheck => 'Run check';

  @override
  String get checking => 'Checking…';

  @override
  String get ipv4Address => 'IPv4';

  @override
  String get ipv6Address => 'IPv6';

  @override
  String get ipv6NotDetected => 'Not reachable (no IPv6 leak)';

  @override
  String get exitCountry => 'Exit country';

  @override
  String get dnsResolver => 'DNS resolver';

  @override
  String get ispLabel => 'ISP';

  @override
  String get notAvailable => 'Unavailable';

  @override
  String get activeConnectionsTitle => 'Live app routes';

  @override
  String get noActiveConnections => 'No active connections yet';

  @override
  String get refresh => 'Refresh';

  @override
  String get searchServers => 'Search servers…';

  @override
  String get favoritesOnly => 'Favorites';

  @override
  String get sortManual => 'Default';

  @override
  String get sortLatency => 'Latency';

  @override
  String get sortName => 'Name';

  @override
  String get sortCountry => 'Country';

  @override
  String get selectBestServer => 'Best server';

  @override
  String bestServerSelected(String name, int ms) {
    return 'Selected fastest server: $name ($ms ms)';
  }

  @override
  String get noReachableServer => 'No reachable servers found';

  @override
  String get setAsBackup => 'Set as backup server';

  @override
  String get clearBackup => 'Remove backup role';

  @override
  String get backupServerBadge => 'Backup';

  @override
  String get importFromFile => 'Import from file…';

  @override
  String get importFromQr => 'Import from QR image…';

  @override
  String get qrDecodeFailed => 'Could not decode a QR code from this image';

  @override
  String serversAddedWithDupes(int added, int duplicates) {
    return '$added added, $duplicates duplicate(s) skipped';
  }

  @override
  String get addToFavorites => 'Add to favorites';

  @override
  String get removeFromFavorites => 'Remove from favorites';

  @override
  String trafficUsed(String used, String total) {
    return 'Used $used of $total';
  }

  @override
  String trafficRemaining(String remaining) {
    return 'Remaining: $remaining';
  }

  @override
  String expiresOn(String date) {
    return 'Expires: $date';
  }

  @override
  String subscriptionExpired(String date) {
    return 'Expired ($date)';
  }

  @override
  String get autoUpdateInterval => 'Auto-update';

  @override
  String get autoUpdateOff => 'Off';

  @override
  String everyHours(int hours) {
    return 'Every ${hours}h';
  }

  @override
  String get autoFailover => 'Backup server failover';

  @override
  String get autoFailoverDesc =>
      'Switch to a backup server if auto-reconnect fails';

  @override
  String get notifyOnDisconnect => 'Disconnect notifications';

  @override
  String get notifyOnDisconnectDesc =>
      'Show a system notification if the VPN drops unexpectedly';

  @override
  String get globalHotkey => 'Global connect hotkey (⌘⇧V)';

  @override
  String get globalHotkeyDesc => 'Toggle VPN from any application';

  @override
  String get settingsBackupTitle => 'Settings backup';

  @override
  String get settingsBackupDesc =>
      'Export or import preferences, routing rules and profiles without any secrets';

  @override
  String get exportBackup => 'Copy backup JSON';

  @override
  String get importBackup => 'Import backup…';

  @override
  String get backupCopied => 'Secret-free backup copied to clipboard';

  @override
  String get backupImported => 'Settings backup imported';

  @override
  String get backupImportFailed => 'Invalid backup JSON';

  @override
  String get importBackupHint => 'Paste ForwardRay backup JSON here';
}
