// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'ForwardRay';

  @override
  String get navHome => 'Главная';

  @override
  String get navServers => 'Серверы';

  @override
  String get navSubscriptions => 'Подписки';

  @override
  String get navRouting => 'Маршруты';

  @override
  String get navSettings => 'Настройки';

  @override
  String get connect => 'Подключить';

  @override
  String get disconnect => 'Отключить';

  @override
  String get connecting => 'Подключение…';

  @override
  String get disconnecting => 'Отключение…';

  @override
  String get reconnecting => 'Переподключение…';

  @override
  String get compactWindow => 'Компактное окно';

  @override
  String get fullWindow => 'Развернуть окно';

  @override
  String get hideAddress => 'Скрыть IP';

  @override
  String get showAddress => 'Показать IP';

  @override
  String get checkAddress => 'Проверить IP';

  @override
  String get checkAddressHint =>
      'Проверить внешний IP и страну ForwardRay через ipwho.is. Маршрут других приложений может отличаться.';

  @override
  String get addressFailed => 'IP недоступен';

  @override
  String get checkingAddress => 'Проверяем IP…';

  @override
  String get lastMinute => 'За 60 секунд';

  @override
  String get sessionTime => 'Время подключения';

  @override
  String get previousTotals => 'Прошлый сеанс';

  @override
  String get startProxy => 'Запускаем прокси';

  @override
  String get stopProxy => 'Останавливаем прокси';

  @override
  String get retryConnection => 'Повторить подключение';

  @override
  String get directMode => 'Прямое соединение';

  @override
  String get statusConnected => 'Подключено';

  @override
  String get statusDisconnected => 'Отключено';

  @override
  String get statusError => 'Ошибка';

  @override
  String get tapToConnect => 'Нажмите, чтобы подключиться';

  @override
  String get tapToDisconnect => 'Нажмите, чтобы отключиться';

  @override
  String get tapToCancelReconnect => 'Нажмите, чтобы отменить переподключение';

  @override
  String get cancelReconnect => 'Отменить переподключение';

  @override
  String reconnectingIn(int attempt, int total, int seconds) {
    return 'Переподключение (попытка $attempt/$total) через $seconds с…';
  }

  @override
  String reconnectingAttempt(int attempt, int total) {
    return 'Переподключение (попытка $attempt/$total)…';
  }

  @override
  String get serverUnreachable =>
      'Сервер недоступен или через него нет доступа в интернет';

  @override
  String coreExitedUnexpectedly(int code) {
    return 'Ядро sing-box неожиданно завершилось (код $code)';
  }

  @override
  String get selectedServer => 'Выбранный сервер';

  @override
  String get noServerSelected => 'Сервер не выбран';

  @override
  String get selectServer => 'Выберите сервер';

  @override
  String get tapToChangeServer => 'Нажмите, чтобы сменить';

  @override
  String get uploadSpeed => 'Отдача';

  @override
  String get downloadSpeed => 'Загрузка';

  @override
  String get totalUp => 'Всего отдано';

  @override
  String get totalDown => 'Всего принято';

  @override
  String get addServer => 'Добавить сервер';

  @override
  String get importFromClipboard => 'Импорт из буфера';

  @override
  String get pingAll => 'Проверить все';

  @override
  String get noServers =>
      'Серверов пока нет. Добавьте по ссылке или через подписку.';

  @override
  String get deleteServer => 'Удалить';

  @override
  String get renameServer => 'Переименовать';

  @override
  String get testLatency => 'Проверить задержку';

  @override
  String get addFromLink => 'Добавить по ссылке';

  @override
  String get pasteLinkHint =>
      'Вставьте ссылки vless:// vmess:// trojan:// ss:// (по одной на строку)';

  @override
  String serversAdded(int count) {
    return 'Добавлено серверов: $count';
  }

  @override
  String get nothingParsed => 'Не удалось распознать ни одного сервера';

  @override
  String ms(int value) {
    return '$value мс';
  }

  @override
  String get untested => 'не проверено';

  @override
  String get timeout => 'таймаут';

  @override
  String get addSubscription => 'Добавить подписку';

  @override
  String get subscriptionName => 'Название';

  @override
  String get subscriptionUrl => 'URL';

  @override
  String get updateAll => 'Обновить все';

  @override
  String get update => 'Обновить';

  @override
  String get delete => 'Удалить';

  @override
  String lastUpdated(String date) {
    return 'Обновлено: $date';
  }

  @override
  String get never => 'никогда';

  @override
  String nodesCount(int count) {
    return 'Серверов: $count';
  }

  @override
  String get noSubscriptions =>
      'Подписок нет. Добавьте URL подписки, чтобы загрузить серверы.';

  @override
  String get updating => 'Обновление…';

  @override
  String updateFailed(String error) {
    return 'Ошибка обновления: $error';
  }

  @override
  String get routingMode => 'Режим маршрутизации';

  @override
  String get routingModeDesc => 'Как ядро направляет трафик';

  @override
  String get modeGlobal => 'Глобально';

  @override
  String get modeRule => 'По правилам';

  @override
  String get modeDirect => 'Напрямую';

  @override
  String get bypassLan => 'Обход локальной сети';

  @override
  String get bypassLanDesc => 'Локальные / приватные адреса мимо прокси';

  @override
  String get blockAds => 'Блокировать рекламу';

  @override
  String get blockAdsDesc =>
      'Отбрасывать рекламные/трекерные домены (база правил скачивается через прокси при подключении)';

  @override
  String get routingRules => 'Свои правила';

  @override
  String get routingRulesDesc =>
      'Применяются сверху вниз в режиме «По правилам»';

  @override
  String get rulesPresets => 'Пресеты';

  @override
  String get presetRussia => 'Россия — RU-сайты мимо прокси';

  @override
  String get presetChina => 'Китай — CN-сайты мимо прокси';

  @override
  String get importRules => 'Импорт';

  @override
  String get importRulesTitle => 'Импорт правил';

  @override
  String get importRulesHint =>
      'Вставьте JSON-массив правил или ссылку happ://routing/…';

  @override
  String rulesAdded(int count) {
    return 'Добавлено правил: $count';
  }

  @override
  String get rulesImportFailed => 'Не удалось распознать правила';

  @override
  String get copyRulesJson => 'Скопировать как JSON';

  @override
  String get rulesCopied => 'Правила скопированы в буфер обмена';

  @override
  String get noRules => 'Правил пока нет. Импортируйте или примените пресет.';

  @override
  String get rulesInactiveHint =>
      'Правила действуют только в режиме «По правилам» — выберите его выше';

  @override
  String get deleteRule => 'Удалить правило';

  @override
  String get perAppTitle => 'VPN по приложениям';

  @override
  String get perAppDesc => 'Какие приложения работают через VPN';

  @override
  String get perAppModeOff => 'Все приложения';

  @override
  String get perAppModeInclude => 'Только выбранные';

  @override
  String get perAppModeExclude => 'Все, кроме выбранных';

  @override
  String get perAppNote =>
      'Действует на приложения, использующие системный прокси. Консольные утилиты, игнорирующие настройки прокси, в любом случае идут мимо VPN.';

  @override
  String get addApp => 'Добавить приложение';

  @override
  String get selectApps => 'Выберите приложения';

  @override
  String get searchApps => 'Поиск приложений…';

  @override
  String get runningAppsEmpty =>
      'Не удалось получить список приложений — введите имя процесса ниже';

  @override
  String get processNameHint => 'Имя процесса, напр. Telegram или chrome.exe';

  @override
  String get noAppsAdded => 'Приложения не добавлены';

  @override
  String get outboundProxy => 'Прокси';

  @override
  String get outboundDirect => 'Напрямую';

  @override
  String get outboundBlock => 'Блокировать';

  @override
  String get settingsGeneral => 'Общие';

  @override
  String get settingsAppearance => 'Оформление';

  @override
  String get theme => 'Тема';

  @override
  String get themeSystem => 'Системная';

  @override
  String get themeLight => 'Светлая';

  @override
  String get themeDark => 'Тёмная';

  @override
  String get language => 'Язык';

  @override
  String get languageSystem => 'Системный';

  @override
  String get minimizeToDock => 'Сворачивать в Dock при закрытии';

  @override
  String get minimizeToDockDesc =>
      'Окно можно открыть снова из Dock. Подключение сохранится.';

  @override
  String get antigravityFallback =>
      'Если macOS не определит приложение, запросы к трём адресам API Antigravity смогут пройти через VPN даже из других приложений.';

  @override
  String get perAppStartHint =>
      'После подключения полностью закройте и заново откройте выбранные приложения. Нажмите на приложение в списке, чтобы проверить маршрут. Если часть запросов идёт напрямую, используйте режим TUN.';

  @override
  String get minimizeToTray => 'Сворачивать в трей при закрытии';

  @override
  String get minimizeToTrayDesc => 'Оставаться в трее, а не выходить';

  @override
  String get launchAtStartup => 'Запуск при старте системы';

  @override
  String get autoConnect => 'Автоподключение при запуске';

  @override
  String get autoReconnect => 'Автопереподключение';

  @override
  String get autoReconnectDesc =>
      'Автоматически переподключаться при сбое ядра или смене сети';

  @override
  String get settingsNetwork => 'Сеть';

  @override
  String get localPort => 'Порт локального прокси';

  @override
  String get clashApiPort => 'Порт Clash API';

  @override
  String get settingsCore => 'Ядро';

  @override
  String get coreInstalled => 'sing-box установлен';

  @override
  String get coreNotInstalled => 'sing-box не найден';

  @override
  String get installCore => 'Установить ядро…';

  @override
  String get downloadCore => 'Скачать ядро';

  @override
  String get downloadingCore => 'Загрузка sing-box…';

  @override
  String get coreInstalledOk => 'Ядро установлено';

  @override
  String get about => 'О программе';

  @override
  String version(String version) {
    return 'Версия $version';
  }

  @override
  String get save => 'Сохранить';

  @override
  String get cancel => 'Отмена';

  @override
  String get add => 'Добавить';

  @override
  String get close => 'Закрыть';

  @override
  String get confirmDeleteTitle => 'Удалить?';

  @override
  String confirmDeleteNode(String name) {
    return 'Удалить сервер «$name»?';
  }

  @override
  String confirmDeleteSub(String name) {
    return 'Удалить подписку «$name»? Её серверы тоже будут удалены.';
  }

  @override
  String get connectionModeTitle => 'Режим подключения';

  @override
  String get connectionModeDesc => 'Способ перехвата сетевого трафика';

  @override
  String get connModeProxy => 'Системный прокси';

  @override
  String get connModeTun => 'TUN (все приложения)';

  @override
  String get connModeTunNote =>
      'TUN перехватывает приложения и дочерние процессы, игнорирующие системный прокси (запрашивает права администратора один раз за сессию).';

  @override
  String get elevationCancelled =>
      'Для режима TUN требуются права администратора';

  @override
  String get killSwitchTitle => 'Kill Switch';

  @override
  String get killSwitchDesc =>
      'Блокировать трафик мимо VPN при падении sing-box или обрыве сети во время переподключения';

  @override
  String get killSwitchActiveBanner =>
      'Kill Switch активен — трафик мимо VPN заблокирован';

  @override
  String get disableKillSwitch => 'Отключить';

  @override
  String get routingProfilesTitle => 'Профили маршрутизации';

  @override
  String get routingProfilesDesc =>
      'Быстрое переключение сценариев для работы, браузера, игр или всех приложений';

  @override
  String get profileAll => 'Все приложения';

  @override
  String get profileWork => 'Работа';

  @override
  String get profileBrowser => 'Браузер';

  @override
  String get profileGames => 'Игры';

  @override
  String get saveProfile => 'Сохранить текущий';

  @override
  String get profileNameHint => 'Название профиля';

  @override
  String profileApplied(String name) {
    return 'Применён профиль «$name»';
  }

  @override
  String get perAppTunNote =>
      'В режиме TUN перехватываются все сокеты выбранных приложений, включая дочерние процессы вроде language_server.';

  @override
  String get appDiagnostics => 'Диагностика процессов';

  @override
  String appDiagnosticsTitle(String app) {
    return 'Дочерние процессы: $app';
  }

  @override
  String get appDiagnosticsEmpty =>
      'Запущенные процессы этого приложения не найдены. Запустите приложение и обновите.';

  @override
  String get appDiagnosticsProxyWarning =>
      'В режиме системного прокси sing-box не видит трафик этих процессов. Дочерние процессы могут идти мимо прокси — переключитесь в режим TUN.';

  @override
  String get routeEffectiveProxy => 'Прокси';

  @override
  String get routeEffectiveDirect => 'Напрямую';

  @override
  String get routeEffectiveMixed => 'Смешанно';

  @override
  String get routeEffectiveUnknown => 'Нет трафика';

  @override
  String get ruleMatched => 'Подпадает под правило';

  @override
  String get ruleNotMatched => 'Не подпадает';

  @override
  String get networkDiagnostics => 'Проверка сети';

  @override
  String get networkDiagnosticsTitle => 'IPv4 / IPv6 / DNS / Страна выхода';

  @override
  String get runCheck => 'Проверить';

  @override
  String get checking => 'Проверка…';

  @override
  String get ipv4Address => 'IPv4';

  @override
  String get ipv6Address => 'IPv6';

  @override
  String get ipv6NotDetected => 'Недоступен (утечки IPv6 нет)';

  @override
  String get exitCountry => 'Страна выхода';

  @override
  String get dnsResolver => 'DNS-резолвер';

  @override
  String get ispLabel => 'Провайдер';

  @override
  String get notAvailable => 'Недоступно';

  @override
  String get activeConnectionsTitle => 'Активные маршруты';

  @override
  String get noActiveConnections => 'Активных соединений пока нет';

  @override
  String get refresh => 'Обновить';

  @override
  String get searchServers => 'Поиск серверов…';

  @override
  String get favoritesOnly => 'Избранные';

  @override
  String get sortManual => 'По умолчанию';

  @override
  String get sortLatency => 'По задержке';

  @override
  String get sortName => 'По названию';

  @override
  String get sortCountry => 'По стране';

  @override
  String get selectBestServer => 'Лучший сервер';

  @override
  String bestServerSelected(String name, int ms) {
    return 'Выбран самый быстрый сервер: $name ($ms мс)';
  }

  @override
  String get noReachableServer => 'Не найдено ни одного доступного сервера';

  @override
  String get setAsBackup => 'Сделать резервным';

  @override
  String get clearBackup => 'Убрать из резервных';

  @override
  String get backupServerBadge => 'Резервный';

  @override
  String get importFromFile => 'Импорт из файла…';

  @override
  String get importFromQr => 'Импорт из QR-изображения…';

  @override
  String get qrDecodeFailed => 'Не удалось распознать QR-код на изображении';

  @override
  String serversAddedWithDupes(int added, int duplicates) {
    return 'Добавлено: $added, дубликатов пропущено: $duplicates';
  }

  @override
  String get addToFavorites => 'В избранное';

  @override
  String get removeFromFavorites => 'Убрать из избранного';

  @override
  String trafficUsed(String used, String total) {
    return 'Использовано $used из $total';
  }

  @override
  String trafficRemaining(String remaining) {
    return 'Осталось: $remaining';
  }

  @override
  String expiresOn(String date) {
    return 'Истекает: $date';
  }

  @override
  String subscriptionExpired(String date) {
    return 'Истекла ($date)';
  }

  @override
  String get autoUpdateInterval => 'Автообновление';

  @override
  String get autoUpdateOff => 'Выкл';

  @override
  String everyHours(int hours) {
    return 'Каждые $hours ч';
  }

  @override
  String get autoFailover => 'Резервный сервер при обрыве';

  @override
  String get autoFailoverDesc =>
      'Переключаться на резервный сервер, если автопереподключение не удалось';

  @override
  String get notifyOnDisconnect => 'Уведомления об обрыве';

  @override
  String get notifyOnDisconnectDesc =>
      'Показывать системное уведомление при неожиданном обрыве VPN';

  @override
  String get globalHotkey => 'Горячая клавиша подключения (⌘⇧V)';

  @override
  String get globalHotkeyDesc =>
      'Включать и отключать VPN из любого приложения';

  @override
  String get settingsBackupTitle => 'Резервная копия настроек';

  @override
  String get settingsBackupDesc =>
      'Экспорт и импорт настроек, правил маршрутизации и профилей без секретов';

  @override
  String get exportBackup => 'Скопировать JSON';

  @override
  String get importBackup => 'Импорт копии…';

  @override
  String get backupCopied =>
      'Резервная копия (без секретов) скопирована в буфер';

  @override
  String get backupImported => 'Резервная копия настроек импортирована';

  @override
  String get backupImportFailed => 'Некорректный JSON резервной копии';

  @override
  String get importBackupHint => 'Вставьте JSON резервной копии ForwardRay';
}
