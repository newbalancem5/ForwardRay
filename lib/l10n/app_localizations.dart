import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'ForwardRay'**
  String get appTitle;

  /// No description provided for @navHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// No description provided for @navServers.
  ///
  /// In en, this message translates to:
  /// **'Servers'**
  String get navServers;

  /// No description provided for @navSubscriptions.
  ///
  /// In en, this message translates to:
  /// **'Subscriptions'**
  String get navSubscriptions;

  /// No description provided for @navRouting.
  ///
  /// In en, this message translates to:
  /// **'Routing'**
  String get navRouting;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @connect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// No description provided for @disconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// No description provided for @connecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get connecting;

  /// No description provided for @disconnecting.
  ///
  /// In en, this message translates to:
  /// **'Disconnecting…'**
  String get disconnecting;

  /// No description provided for @reconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get reconnecting;

  /// No description provided for @compactWindow.
  ///
  /// In en, this message translates to:
  /// **'Compact window'**
  String get compactWindow;

  /// No description provided for @fullWindow.
  ///
  /// In en, this message translates to:
  /// **'Full window'**
  String get fullWindow;

  /// No description provided for @hideAddress.
  ///
  /// In en, this message translates to:
  /// **'Hide IP'**
  String get hideAddress;

  /// No description provided for @showAddress.
  ///
  /// In en, this message translates to:
  /// **'Show IP'**
  String get showAddress;

  /// No description provided for @checkAddress.
  ///
  /// In en, this message translates to:
  /// **'Check IP'**
  String get checkAddress;

  /// No description provided for @checkAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Check the external IP and country of ForwardRay via ipwho.is. Other apps may use different routes.'**
  String get checkAddressHint;

  /// No description provided for @addressFailed.
  ///
  /// In en, this message translates to:
  /// **'IP unavailable'**
  String get addressFailed;

  /// No description provided for @checkingAddress.
  ///
  /// In en, this message translates to:
  /// **'Checking IP…'**
  String get checkingAddress;

  /// No description provided for @lastMinute.
  ///
  /// In en, this message translates to:
  /// **'Last 60 seconds'**
  String get lastMinute;

  /// No description provided for @sessionTime.
  ///
  /// In en, this message translates to:
  /// **'Session duration'**
  String get sessionTime;

  /// No description provided for @previousTotals.
  ///
  /// In en, this message translates to:
  /// **'Last session'**
  String get previousTotals;

  /// No description provided for @startProxy.
  ///
  /// In en, this message translates to:
  /// **'Starting proxy'**
  String get startProxy;

  /// No description provided for @stopProxy.
  ///
  /// In en, this message translates to:
  /// **'Stopping proxy'**
  String get stopProxy;

  /// No description provided for @retryConnection.
  ///
  /// In en, this message translates to:
  /// **'Retry connection'**
  String get retryConnection;

  /// No description provided for @directMode.
  ///
  /// In en, this message translates to:
  /// **'Direct connection'**
  String get directMode;

  /// No description provided for @statusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get statusConnected;

  /// No description provided for @statusDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get statusDisconnected;

  /// No description provided for @statusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get statusError;

  /// No description provided for @tapToConnect.
  ///
  /// In en, this message translates to:
  /// **'Tap to connect'**
  String get tapToConnect;

  /// No description provided for @tapToDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Tap to disconnect'**
  String get tapToDisconnect;

  /// No description provided for @tapToCancelReconnect.
  ///
  /// In en, this message translates to:
  /// **'Tap to cancel reconnect'**
  String get tapToCancelReconnect;

  /// No description provided for @cancelReconnect.
  ///
  /// In en, this message translates to:
  /// **'Cancel reconnect'**
  String get cancelReconnect;

  /// No description provided for @reconnectingIn.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting (attempt {attempt}/{total}) in {seconds}s…'**
  String reconnectingIn(int attempt, int total, int seconds);

  /// No description provided for @reconnectingAttempt.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting (attempt {attempt}/{total})…'**
  String reconnectingAttempt(int attempt, int total);

  /// No description provided for @serverUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Server is unreachable or cannot access the internet'**
  String get serverUnreachable;

  /// No description provided for @coreExitedUnexpectedly.
  ///
  /// In en, this message translates to:
  /// **'sing-box exited unexpectedly (code {code})'**
  String coreExitedUnexpectedly(int code);

  /// No description provided for @selectedServer.
  ///
  /// In en, this message translates to:
  /// **'Selected server'**
  String get selectedServer;

  /// No description provided for @noServerSelected.
  ///
  /// In en, this message translates to:
  /// **'No server selected'**
  String get noServerSelected;

  /// No description provided for @selectServer.
  ///
  /// In en, this message translates to:
  /// **'Select server'**
  String get selectServer;

  /// No description provided for @tapToChangeServer.
  ///
  /// In en, this message translates to:
  /// **'Tap to change'**
  String get tapToChangeServer;

  /// No description provided for @uploadSpeed.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get uploadSpeed;

  /// No description provided for @downloadSpeed.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get downloadSpeed;

  /// No description provided for @totalUp.
  ///
  /// In en, this message translates to:
  /// **'Total up'**
  String get totalUp;

  /// No description provided for @totalDown.
  ///
  /// In en, this message translates to:
  /// **'Total down'**
  String get totalDown;

  /// No description provided for @addServer.
  ///
  /// In en, this message translates to:
  /// **'Add server'**
  String get addServer;

  /// No description provided for @importFromClipboard.
  ///
  /// In en, this message translates to:
  /// **'Import from clipboard'**
  String get importFromClipboard;

  /// No description provided for @pingAll.
  ///
  /// In en, this message translates to:
  /// **'Test all'**
  String get pingAll;

  /// No description provided for @noServers.
  ///
  /// In en, this message translates to:
  /// **'No servers yet. Add one from a share link or a subscription.'**
  String get noServers;

  /// No description provided for @deleteServer.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteServer;

  /// No description provided for @renameServer.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get renameServer;

  /// No description provided for @testLatency.
  ///
  /// In en, this message translates to:
  /// **'Test latency'**
  String get testLatency;

  /// No description provided for @addFromLink.
  ///
  /// In en, this message translates to:
  /// **'Add from link'**
  String get addFromLink;

  /// No description provided for @pasteLinkHint.
  ///
  /// In en, this message translates to:
  /// **'Paste vless:// vmess:// trojan:// ss:// links (one per line)'**
  String get pasteLinkHint;

  /// No description provided for @serversAdded.
  ///
  /// In en, this message translates to:
  /// **'{count} server(s) added'**
  String serversAdded(int count);

  /// No description provided for @nothingParsed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t parse any servers'**
  String get nothingParsed;

  /// No description provided for @ms.
  ///
  /// In en, this message translates to:
  /// **'{value} ms'**
  String ms(int value);

  /// No description provided for @untested.
  ///
  /// In en, this message translates to:
  /// **'untested'**
  String get untested;

  /// No description provided for @timeout.
  ///
  /// In en, this message translates to:
  /// **'timeout'**
  String get timeout;

  /// No description provided for @addSubscription.
  ///
  /// In en, this message translates to:
  /// **'Add subscription'**
  String get addSubscription;

  /// No description provided for @subscriptionName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get subscriptionName;

  /// No description provided for @subscriptionUrl.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get subscriptionUrl;

  /// No description provided for @updateAll.
  ///
  /// In en, this message translates to:
  /// **'Update all'**
  String get updateAll;

  /// No description provided for @update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @lastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated: {date}'**
  String lastUpdated(String date);

  /// No description provided for @never.
  ///
  /// In en, this message translates to:
  /// **'never'**
  String get never;

  /// No description provided for @nodesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} servers'**
  String nodesCount(int count);

  /// No description provided for @noSubscriptions.
  ///
  /// In en, this message translates to:
  /// **'No subscriptions. Add a subscription URL to fetch servers.'**
  String get noSubscriptions;

  /// No description provided for @updating.
  ///
  /// In en, this message translates to:
  /// **'Updating…'**
  String get updating;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Update failed: {error}'**
  String updateFailed(String error);

  /// No description provided for @routingMode.
  ///
  /// In en, this message translates to:
  /// **'Routing mode'**
  String get routingMode;

  /// No description provided for @routingModeDesc.
  ///
  /// In en, this message translates to:
  /// **'How traffic is routed through the core'**
  String get routingModeDesc;

  /// No description provided for @modeGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global'**
  String get modeGlobal;

  /// No description provided for @modeRule.
  ///
  /// In en, this message translates to:
  /// **'Rule based'**
  String get modeRule;

  /// No description provided for @modeDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get modeDirect;

  /// No description provided for @bypassLan.
  ///
  /// In en, this message translates to:
  /// **'Bypass LAN'**
  String get bypassLan;

  /// No description provided for @bypassLanDesc.
  ///
  /// In en, this message translates to:
  /// **'Keep local / private addresses off the proxy'**
  String get bypassLanDesc;

  /// No description provided for @blockAds.
  ///
  /// In en, this message translates to:
  /// **'Block ads'**
  String get blockAds;

  /// No description provided for @blockAdsDesc.
  ///
  /// In en, this message translates to:
  /// **'Drop known ad/tracker domains (rule list is fetched through the proxy on connect)'**
  String get blockAdsDesc;

  /// No description provided for @routingRules.
  ///
  /// In en, this message translates to:
  /// **'Custom rules'**
  String get routingRules;

  /// No description provided for @routingRulesDesc.
  ///
  /// In en, this message translates to:
  /// **'Applied top to bottom in Rule based mode'**
  String get routingRulesDesc;

  /// No description provided for @rulesPresets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get rulesPresets;

  /// No description provided for @presetRussia.
  ///
  /// In en, this message translates to:
  /// **'Russia — RU sites bypass the proxy'**
  String get presetRussia;

  /// No description provided for @presetChina.
  ///
  /// In en, this message translates to:
  /// **'China — CN sites bypass the proxy'**
  String get presetChina;

  /// No description provided for @importRules.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get importRules;

  /// No description provided for @importRulesTitle.
  ///
  /// In en, this message translates to:
  /// **'Import rules'**
  String get importRulesTitle;

  /// No description provided for @importRulesHint.
  ///
  /// In en, this message translates to:
  /// **'Paste a JSON rules array or a happ://routing/… link'**
  String get importRulesHint;

  /// No description provided for @rulesAdded.
  ///
  /// In en, this message translates to:
  /// **'{count} rule(s) added'**
  String rulesAdded(int count);

  /// No description provided for @rulesImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t parse any rules'**
  String get rulesImportFailed;

  /// No description provided for @copyRulesJson.
  ///
  /// In en, this message translates to:
  /// **'Copy as JSON'**
  String get copyRulesJson;

  /// No description provided for @rulesCopied.
  ///
  /// In en, this message translates to:
  /// **'Rules copied to clipboard'**
  String get rulesCopied;

  /// No description provided for @noRules.
  ///
  /// In en, this message translates to:
  /// **'No custom rules yet. Import rules or apply a preset.'**
  String get noRules;

  /// No description provided for @rulesInactiveHint.
  ///
  /// In en, this message translates to:
  /// **'Rules apply only in \"Rule based\" mode — select it above'**
  String get rulesInactiveHint;

  /// No description provided for @deleteRule.
  ///
  /// In en, this message translates to:
  /// **'Delete rule'**
  String get deleteRule;

  /// No description provided for @perAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Per-app VPN'**
  String get perAppTitle;

  /// No description provided for @perAppDesc.
  ///
  /// In en, this message translates to:
  /// **'Which applications go through the VPN'**
  String get perAppDesc;

  /// No description provided for @perAppModeOff.
  ///
  /// In en, this message translates to:
  /// **'All apps'**
  String get perAppModeOff;

  /// No description provided for @perAppModeInclude.
  ///
  /// In en, this message translates to:
  /// **'Only selected'**
  String get perAppModeInclude;

  /// No description provided for @perAppModeExclude.
  ///
  /// In en, this message translates to:
  /// **'All except selected'**
  String get perAppModeExclude;

  /// No description provided for @perAppNote.
  ///
  /// In en, this message translates to:
  /// **'Applies to apps that use the system proxy. Command-line tools that ignore proxy settings bypass the VPN either way.'**
  String get perAppNote;

  /// No description provided for @addApp.
  ///
  /// In en, this message translates to:
  /// **'Add app'**
  String get addApp;

  /// No description provided for @selectApps.
  ///
  /// In en, this message translates to:
  /// **'Select apps'**
  String get selectApps;

  /// No description provided for @searchApps.
  ///
  /// In en, this message translates to:
  /// **'Search apps…'**
  String get searchApps;

  /// No description provided for @runningAppsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t list running apps — enter a process name below'**
  String get runningAppsEmpty;

  /// No description provided for @processNameHint.
  ///
  /// In en, this message translates to:
  /// **'Process name, e.g. Telegram or chrome.exe'**
  String get processNameHint;

  /// No description provided for @noAppsAdded.
  ///
  /// In en, this message translates to:
  /// **'No apps added yet'**
  String get noAppsAdded;

  /// No description provided for @outboundProxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get outboundProxy;

  /// No description provided for @outboundDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get outboundDirect;

  /// No description provided for @outboundBlock.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get outboundBlock;

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneral;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @minimizeToDock.
  ///
  /// In en, this message translates to:
  /// **'Minimize to Dock on close'**
  String get minimizeToDock;

  /// No description provided for @minimizeToDockDesc.
  ///
  /// In en, this message translates to:
  /// **'Reopen the window from the Dock. The connection stays active.'**
  String get minimizeToDockDesc;

  /// No description provided for @antigravityFallback.
  ///
  /// In en, this message translates to:
  /// **'If macOS cannot identify the app, requests to three Antigravity API hosts may use the VPN even from other apps.'**
  String get antigravityFallback;

  /// No description provided for @perAppStartHint.
  ///
  /// In en, this message translates to:
  /// **'After connecting, quit and reopen the selected apps. Click an app in the list to inspect its route. If some requests still go directly, use TUN mode.'**
  String get perAppStartHint;

  /// No description provided for @minimizeToTray.
  ///
  /// In en, this message translates to:
  /// **'Minimize to tray on close'**
  String get minimizeToTray;

  /// No description provided for @minimizeToTrayDesc.
  ///
  /// In en, this message translates to:
  /// **'Keep running in the tray instead of quitting'**
  String get minimizeToTrayDesc;

  /// No description provided for @launchAtStartup.
  ///
  /// In en, this message translates to:
  /// **'Launch at startup'**
  String get launchAtStartup;

  /// No description provided for @autoConnect.
  ///
  /// In en, this message translates to:
  /// **'Auto-connect on launch'**
  String get autoConnect;

  /// No description provided for @autoReconnect.
  ///
  /// In en, this message translates to:
  /// **'Auto-reconnect'**
  String get autoReconnect;

  /// No description provided for @autoReconnectDesc.
  ///
  /// In en, this message translates to:
  /// **'Automatically reconnect if the core exits or the network changes'**
  String get autoReconnectDesc;

  /// No description provided for @settingsNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get settingsNetwork;

  /// No description provided for @localPort.
  ///
  /// In en, this message translates to:
  /// **'Local proxy port'**
  String get localPort;

  /// No description provided for @clashApiPort.
  ///
  /// In en, this message translates to:
  /// **'Clash API port'**
  String get clashApiPort;

  /// No description provided for @settingsCore.
  ///
  /// In en, this message translates to:
  /// **'Core'**
  String get settingsCore;

  /// No description provided for @coreInstalled.
  ///
  /// In en, this message translates to:
  /// **'sing-box installed'**
  String get coreInstalled;

  /// No description provided for @coreNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'sing-box not found'**
  String get coreNotInstalled;

  /// No description provided for @installCore.
  ///
  /// In en, this message translates to:
  /// **'Install core…'**
  String get installCore;

  /// No description provided for @downloadCore.
  ///
  /// In en, this message translates to:
  /// **'Download core'**
  String get downloadCore;

  /// No description provided for @downloadingCore.
  ///
  /// In en, this message translates to:
  /// **'Downloading sing-box…'**
  String get downloadingCore;

  /// No description provided for @coreInstalledOk.
  ///
  /// In en, this message translates to:
  /// **'Core installed'**
  String get coreInstalledOk;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @confirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete?'**
  String get confirmDeleteTitle;

  /// No description provided for @confirmDeleteNode.
  ///
  /// In en, this message translates to:
  /// **'Delete server \"{name}\"?'**
  String confirmDeleteNode(String name);

  /// No description provided for @confirmDeleteSub.
  ///
  /// In en, this message translates to:
  /// **'Delete subscription \"{name}\"? Its servers will be removed too.'**
  String confirmDeleteSub(String name);

  /// No description provided for @connectionModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection mode'**
  String get connectionModeTitle;

  /// No description provided for @connectionModeDesc.
  ///
  /// In en, this message translates to:
  /// **'How ForwardRay intercepts system traffic'**
  String get connectionModeDesc;

  /// No description provided for @connModeProxy.
  ///
  /// In en, this message translates to:
  /// **'System proxy'**
  String get connModeProxy;

  /// No description provided for @connModeTun.
  ///
  /// In en, this message translates to:
  /// **'TUN (all apps)'**
  String get connModeTun;

  /// No description provided for @connModeTunNote.
  ///
  /// In en, this message translates to:
  /// **'TUN captures apps and helper processes that ignore the OS proxy (requests administrator permission once per session).'**
  String get connModeTunNote;

  /// No description provided for @elevationCancelled.
  ///
  /// In en, this message translates to:
  /// **'Administrator permission is required for TUN mode'**
  String get elevationCancelled;

  /// No description provided for @killSwitchTitle.
  ///
  /// In en, this message translates to:
  /// **'Kill Switch'**
  String get killSwitchTitle;

  /// No description provided for @killSwitchDesc.
  ///
  /// In en, this message translates to:
  /// **'Keep non-VPN traffic blocked if sing-box crashes or the network drops while reconnecting'**
  String get killSwitchDesc;

  /// No description provided for @killSwitchActiveBanner.
  ///
  /// In en, this message translates to:
  /// **'Kill Switch is active — non-VPN traffic is blocked'**
  String get killSwitchActiveBanner;

  /// No description provided for @disableKillSwitch.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get disableKillSwitch;

  /// No description provided for @routingProfilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Routing profiles'**
  String get routingProfilesTitle;

  /// No description provided for @routingProfilesDesc.
  ///
  /// In en, this message translates to:
  /// **'One-click presets for work, browser, games or all apps'**
  String get routingProfilesDesc;

  /// No description provided for @profileAll.
  ///
  /// In en, this message translates to:
  /// **'All apps'**
  String get profileAll;

  /// No description provided for @profileWork.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get profileWork;

  /// No description provided for @profileBrowser.
  ///
  /// In en, this message translates to:
  /// **'Browser'**
  String get profileBrowser;

  /// No description provided for @profileGames.
  ///
  /// In en, this message translates to:
  /// **'Games'**
  String get profileGames;

  /// No description provided for @saveProfile.
  ///
  /// In en, this message translates to:
  /// **'Save current'**
  String get saveProfile;

  /// No description provided for @profileNameHint.
  ///
  /// In en, this message translates to:
  /// **'Profile name'**
  String get profileNameHint;

  /// No description provided for @profileApplied.
  ///
  /// In en, this message translates to:
  /// **'Profile \"{name}\" applied'**
  String profileApplied(String name);

  /// No description provided for @perAppTunNote.
  ///
  /// In en, this message translates to:
  /// **'In TUN mode, all sockets of selected apps — including child helpers such as language_server — are intercepted at the network level.'**
  String get perAppTunNote;

  /// No description provided for @appDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Process diagnostics'**
  String get appDiagnostics;

  /// No description provided for @appDiagnosticsTitle.
  ///
  /// In en, this message translates to:
  /// **'Helper processes: {app}'**
  String appDiagnosticsTitle(String app);

  /// No description provided for @appDiagnosticsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No running processes found for this app. Launch the app and refresh.'**
  String get appDiagnosticsEmpty;

  /// No description provided for @appDiagnosticsProxyWarning.
  ///
  /// In en, this message translates to:
  /// **'Running in System Proxy mode with no traffic seen by sing-box. Child helpers may be bypassing the proxy — switch to TUN mode.'**
  String get appDiagnosticsProxyWarning;

  /// No description provided for @routeEffectiveProxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get routeEffectiveProxy;

  /// No description provided for @routeEffectiveDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get routeEffectiveDirect;

  /// No description provided for @routeEffectiveMixed.
  ///
  /// In en, this message translates to:
  /// **'Mixed'**
  String get routeEffectiveMixed;

  /// No description provided for @routeEffectiveUnknown.
  ///
  /// In en, this message translates to:
  /// **'No traffic'**
  String get routeEffectiveUnknown;

  /// No description provided for @ruleMatched.
  ///
  /// In en, this message translates to:
  /// **'Rule matched'**
  String get ruleMatched;

  /// No description provided for @ruleNotMatched.
  ///
  /// In en, this message translates to:
  /// **'Not matched'**
  String get ruleNotMatched;

  /// No description provided for @networkDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Network check'**
  String get networkDiagnostics;

  /// No description provided for @networkDiagnosticsTitle.
  ///
  /// In en, this message translates to:
  /// **'IPv4 / IPv6 / DNS / Exit Country'**
  String get networkDiagnosticsTitle;

  /// No description provided for @runCheck.
  ///
  /// In en, this message translates to:
  /// **'Run check'**
  String get runCheck;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checking;

  /// No description provided for @ipv4Address.
  ///
  /// In en, this message translates to:
  /// **'IPv4'**
  String get ipv4Address;

  /// No description provided for @ipv6Address.
  ///
  /// In en, this message translates to:
  /// **'IPv6'**
  String get ipv6Address;

  /// No description provided for @ipv6NotDetected.
  ///
  /// In en, this message translates to:
  /// **'Not reachable (no IPv6 leak)'**
  String get ipv6NotDetected;

  /// No description provided for @exitCountry.
  ///
  /// In en, this message translates to:
  /// **'Exit country'**
  String get exitCountry;

  /// No description provided for @dnsResolver.
  ///
  /// In en, this message translates to:
  /// **'DNS resolver'**
  String get dnsResolver;

  /// No description provided for @ispLabel.
  ///
  /// In en, this message translates to:
  /// **'ISP'**
  String get ispLabel;

  /// No description provided for @notAvailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get notAvailable;

  /// No description provided for @activeConnectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Live app routes'**
  String get activeConnectionsTitle;

  /// No description provided for @noActiveConnections.
  ///
  /// In en, this message translates to:
  /// **'No active connections yet'**
  String get noActiveConnections;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @searchServers.
  ///
  /// In en, this message translates to:
  /// **'Search servers…'**
  String get searchServers;

  /// No description provided for @favoritesOnly.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favoritesOnly;

  /// No description provided for @sortManual.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get sortManual;

  /// No description provided for @sortLatency.
  ///
  /// In en, this message translates to:
  /// **'Latency'**
  String get sortLatency;

  /// No description provided for @sortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortName;

  /// No description provided for @sortCountry.
  ///
  /// In en, this message translates to:
  /// **'Country'**
  String get sortCountry;

  /// No description provided for @selectBestServer.
  ///
  /// In en, this message translates to:
  /// **'Best server'**
  String get selectBestServer;

  /// No description provided for @bestServerSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected fastest server: {name} ({ms} ms)'**
  String bestServerSelected(String name, int ms);

  /// No description provided for @noReachableServer.
  ///
  /// In en, this message translates to:
  /// **'No reachable servers found'**
  String get noReachableServer;

  /// No description provided for @setAsBackup.
  ///
  /// In en, this message translates to:
  /// **'Set as backup server'**
  String get setAsBackup;

  /// No description provided for @clearBackup.
  ///
  /// In en, this message translates to:
  /// **'Remove backup role'**
  String get clearBackup;

  /// No description provided for @backupServerBadge.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backupServerBadge;

  /// No description provided for @importFromFile.
  ///
  /// In en, this message translates to:
  /// **'Import from file…'**
  String get importFromFile;

  /// No description provided for @importFromQr.
  ///
  /// In en, this message translates to:
  /// **'Import from QR image…'**
  String get importFromQr;

  /// No description provided for @qrDecodeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not decode a QR code from this image'**
  String get qrDecodeFailed;

  /// No description provided for @serversAddedWithDupes.
  ///
  /// In en, this message translates to:
  /// **'{added} added, {duplicates} duplicate(s) skipped'**
  String serversAddedWithDupes(int added, int duplicates);

  /// No description provided for @addToFavorites.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get addToFavorites;

  /// No description provided for @removeFromFavorites.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get removeFromFavorites;

  /// No description provided for @trafficUsed.
  ///
  /// In en, this message translates to:
  /// **'Used {used} of {total}'**
  String trafficUsed(String used, String total);

  /// No description provided for @trafficRemaining.
  ///
  /// In en, this message translates to:
  /// **'Remaining: {remaining}'**
  String trafficRemaining(String remaining);

  /// No description provided for @expiresOn.
  ///
  /// In en, this message translates to:
  /// **'Expires: {date}'**
  String expiresOn(String date);

  /// No description provided for @subscriptionExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired ({date})'**
  String subscriptionExpired(String date);

  /// No description provided for @autoUpdateInterval.
  ///
  /// In en, this message translates to:
  /// **'Auto-update'**
  String get autoUpdateInterval;

  /// No description provided for @autoUpdateOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get autoUpdateOff;

  /// No description provided for @everyHours.
  ///
  /// In en, this message translates to:
  /// **'Every {hours}h'**
  String everyHours(int hours);

  /// No description provided for @autoFailover.
  ///
  /// In en, this message translates to:
  /// **'Backup server failover'**
  String get autoFailover;

  /// No description provided for @autoFailoverDesc.
  ///
  /// In en, this message translates to:
  /// **'Switch to a backup server if auto-reconnect fails'**
  String get autoFailoverDesc;

  /// No description provided for @notifyOnDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect notifications'**
  String get notifyOnDisconnect;

  /// No description provided for @notifyOnDisconnectDesc.
  ///
  /// In en, this message translates to:
  /// **'Show a system notification if the VPN drops unexpectedly'**
  String get notifyOnDisconnectDesc;

  /// No description provided for @globalHotkey.
  ///
  /// In en, this message translates to:
  /// **'Global connect hotkey (⌘⇧V)'**
  String get globalHotkey;

  /// No description provided for @globalHotkeyDesc.
  ///
  /// In en, this message translates to:
  /// **'Toggle VPN from any application'**
  String get globalHotkeyDesc;

  /// No description provided for @settingsBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings backup'**
  String get settingsBackupTitle;

  /// No description provided for @settingsBackupDesc.
  ///
  /// In en, this message translates to:
  /// **'Export or import preferences, routing rules and profiles without any secrets'**
  String get settingsBackupDesc;

  /// No description provided for @exportBackup.
  ///
  /// In en, this message translates to:
  /// **'Copy backup JSON'**
  String get exportBackup;

  /// No description provided for @importBackup.
  ///
  /// In en, this message translates to:
  /// **'Import backup…'**
  String get importBackup;

  /// No description provided for @backupCopied.
  ///
  /// In en, this message translates to:
  /// **'Secret-free backup copied to clipboard'**
  String get backupCopied;

  /// No description provided for @backupImported.
  ///
  /// In en, this message translates to:
  /// **'Settings backup imported'**
  String get backupImported;

  /// No description provided for @backupImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Invalid backup JSON'**
  String get backupImportFailed;

  /// No description provided for @importBackupHint.
  ///
  /// In en, this message translates to:
  /// **'Paste ForwardRay backup JSON here'**
  String get importBackupHint;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
