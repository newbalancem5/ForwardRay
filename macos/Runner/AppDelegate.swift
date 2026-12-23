import Carbon
import Cocoa
import CoreImage
import FlutterMacOS
import Network
import Security

@main
class AppDelegate: FlutterAppDelegate {
  private var eventsStreamHandler: SystemEventsStreamHandler?
  private var lifecycleChannel: FlutterMethodChannel?
  private var nativeToolsChannel: FlutterMethodChannel?
  private var hotKeyRef: EventHotKeyRef?
  private var hotKeyHandlerRef: EventHandlerRef?
  private var isTerminating = false

  func configureChannels(messenger: FlutterBinaryMessenger) {
    let eventChannel = FlutterEventChannel(
      name: "forwardray/system_events",
      binaryMessenger: messenger
    )
    let handler = SystemEventsStreamHandler()
    eventChannel.setStreamHandler(handler)
    self.eventsStreamHandler = handler

    self.lifecycleChannel = FlutterMethodChannel(
      name: "forwardray/system_lifecycle",
      binaryMessenger: messenger
    )

    let tools = FlutterMethodChannel(
      name: "forwardray/native_tools",
      binaryMessenger: messenger
    )
    tools.setMethodCallHandler { [weak self] call, result in
      self?.handleNativeToolCall(call, result: result)
    }
    self.nativeToolsChannel = tools
  }

  private func handleNativeToolCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "keychainSet":
      guard let service = args["service"] as? String,
            let account = args["account"] as? String,
            let value = args["value"] as? String,
            let data = value.data(using: .utf8) else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing keychainSet args", details: nil))
        return
      }
      let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: service,
        kSecAttrAccount as String: account,
      ]
      SecItemDelete(query as CFDictionary)
      var addQuery = query
      addQuery[kSecValueData as String] = data
      addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
      let status = SecItemAdd(addQuery as CFDictionary, nil)
      if status == errSecSuccess {
        result(nil)
      } else {
        result(FlutterError(code: "KEYCHAIN_ERROR", message: "SecItemAdd failed: \(status)", details: nil))
      }

    case "keychainGet":
      guard let service = args["service"] as? String,
            let account = args["account"] as? String else {
        result(nil)
        return
      }
      let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: service,
        kSecAttrAccount as String: account,
        kSecReturnData as String: true,
        kSecMatchLimit as String: kSecMatchLimitOne,
      ]
      var item: CFTypeRef?
      let status = SecItemCopyMatching(query as CFDictionary, &item)
      if status == errSecSuccess, let data = item as? Data,
         let str = String(data: data, encoding: .utf8) {
        result(str)
      } else {
        result(nil)
      }

    case "keychainDelete":
      guard let service = args["service"] as? String,
            let account = args["account"] as? String else {
        result(nil)
        return
      }
      let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: service,
        kSecAttrAccount as String: account,
      ]
      SecItemDelete(query as CFDictionary)
      result(nil)

    case "decodeQrImage":
      guard let path = args["path"] as? String else {
        result(nil)
        return
      }
      result(Self.decodeQrCode(fromPath: path))

    case "registerGlobalHotkey":
      let enabled = (args["enabled"] as? Bool) ?? false
      if enabled {
        registerToggleHotKey()
      } else {
        unregisterToggleHotKey()
      }
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func decodeQrCode(fromPath path: String) -> String? {
    let url = URL(fileURLWithPath: path)
    guard let ciImage = CIImage(contentsOf: url),
          let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: nil,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
          ) else {
      return nil
    }
    let features = detector.features(in: ciImage)
    for case let qr as CIQRCodeFeature in features {
      if let msg = qr.messageString, !msg.isEmpty {
        return msg
      }
    }
    return nil
  }

  // Global hotkey: Cmd + Shift + V
  private func registerToggleHotKey() {
    unregisterToggleHotKey()
    var eventType = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard),
      eventKind: UInt32(kEventHotKeyPressed)
    )
    let userData = Unmanaged.passUnretained(self).toOpaque()
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, userData -> OSStatus in
        guard let userData = userData else { return noErr }
        let delegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
        delegate.eventsStreamHandler?.emit("toggle_hotkey")
        return noErr
      },
      1,
      &eventType,
      userData,
      &hotKeyHandlerRef
    )
    let hotKeyId = EventHotKeyID(signature: OSType(0x46524159), id: 1) // 'FRAY'
    RegisterEventHotKey(
      UInt32(kVK_ANSI_V),
      UInt32(cmdKey | shiftKey),
      hotKeyId,
      GetApplicationEventTarget(),
      0,
      &hotKeyRef
    )
  }

  private func unregisterToggleHotKey() {
    if let ref = hotKeyRef {
      UnregisterEventHotKey(ref)
      hotKeyRef = nil
    }
    if let handler = hotKeyHandlerRef {
      RemoveEventHandler(handler)
      hotKeyHandlerRef = nil
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    // Window close is managed by window_manager (minimize to tray vs quit).
    return false
  }

  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if isTerminating {
      return .terminateNow
    }
    guard let channel = lifecycleChannel else {
      return .terminateNow
    }
    isTerminating = true
    var replied = false
    let finish: () -> Void = {
      guard !replied else { return }
      replied = true
      sender.reply(toApplicationShouldTerminate: true)
    }

    // Give Dart up to 3 seconds to restore the system proxy and stop sing-box.
    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
      finish()
    }
    channel.invokeMethod("willTerminate", arguments: nil) { _ in
      DispatchQueue.main.async {
        finish()
      }
    }
    return .terminateLater
  }

  override func applicationWillTerminate(_ notification: Notification) {
    unregisterToggleHotKey()
    eventsStreamHandler?.stop()
    super.applicationWillTerminate(notification)
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

/// Streams macOS sleep/wake (`NSWorkspace`), network interface changes
/// (`NWPathMonitor`) and global hotkeys to Flutter via `forwardray/system_events`.
final class SystemEventsStreamHandler: NSObject, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?
  private var pathMonitor: NWPathMonitor?
  private let monitorQueue = DispatchQueue(label: "forwardray.network.monitor")
  private var lastPathSignature: String?
  private var observers: [NSObjectProtocol] = []

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    start()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stop()
    self.eventSink = nil
    return nil
  }

  private func start() {
    stop()

    let nc = NSWorkspace.shared.notificationCenter
    let sleepObs = nc.addObserver(
      forName: NSWorkspace.willSleepNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.emit("sleep")
    }
    let wakeObs = nc.addObserver(
      forName: NSWorkspace.didWakeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.emit("wake")
    }
    observers = [sleepObs, wakeObs]

    let monitor = NWPathMonitor()
    lastPathSignature = nil
    monitor.pathUpdateHandler = { [weak self] path in
      guard let self = self else { return }
      let ifaces = path.availableInterfaces
        .map { "\($0.name):\($0.type)" }
        .sorted()
        .joined(separator: ",")
      let signature = "\(path.status)|\(ifaces)|\(path.isExpensive)|\(path.isConstrained)"

      // Skip initial baseline snapshot; emit only actual changes.
      if self.lastPathSignature == nil {
        self.lastPathSignature = signature
        return
      }
      guard signature != self.lastPathSignature else { return }
      self.lastPathSignature = signature

      let event = path.status == .satisfied ? "network_changed" : "network_lost"
      self.emit(event)
    }
    monitor.start(queue: monitorQueue)
    pathMonitor = monitor
  }

  func stop() {
    pathMonitor?.cancel()
    pathMonitor = nil
    lastPathSignature = nil

    let nc = NSWorkspace.shared.notificationCenter
    for obs in observers {
      nc.removeObserver(obs)
    }
    observers.removeAll()
  }

  func emit(_ event: String) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(event)
    }
  }
}
