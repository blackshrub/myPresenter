import Cocoa
import FlutterMacOS
import ServiceManagement
import UniformTypeIdentifiers

// A passive system material only. Flutter owns all labels, commands, focus,
// hit testing and semantics, including the segmented control above this view.
@available(macOS 26.0, *)
private final class ToolbarGlass: NSGlassEffectView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func layout() {
    super.layout()
    let radius = bounds.height / 2
    if cornerRadius != radius { cornerRadius = radius }
  }
}

@available(macOS 26.0, *)
private final class ToolbarGlassFactory: NSObject, FlutterPlatformViewFactory {
  func create(withViewIdentifier viewId: Int64, arguments args: Any?) -> NSView {
    let glass = ToolbarGlass()
    glass.style = .regular
    glass.setAccessibilityElement(false)
    return glass
  }
}

class MainFlutterWindow: NSWindow {
  private var desktop: FlutterMethodChannel?
  private var preferences: FlutterMethodChannel?
  private var commands: FlutterMethodChannel?
  private let menuCommands = [912: "settings", 913: "search", 914: "help"]
  private var previews: PreviewTextures?
  private var press: NSEvent?
  private var updating = false

  // Use AppKit's persisted frame in the same profile as the booth. The
  // compact progress window must never become the next operator window.
  private var workspaceFrame: URL {
    if let test = ProcessInfo.processInfo.environment["MYPRESENTER_TEST_PROFILE"], test.hasPrefix("/") {
      return URL(filePath: test).appending(path: "operator.frame")
    }
    return URL.applicationSupportDirectory.appending(path: "myPresenter/operator.frame")
  }

  override func awakeFromNib() {
    let controller = FlutterViewController()
    styleMask.insert(.fullSizeContentView)
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    titlebarSeparatorStyle = .none
    // The empty unified toolbar gives AppKit the system traffic-light inset.
    // All workspace controls are rendered by the shared Flutter header.
    toolbarStyle = .unified
    let bar = NSToolbar(identifier: "myPresenter")
    bar.displayMode = .iconOnly
    toolbar = bar
    autorecalculatesKeyViewLoop = true
    appearance = NSAppearance(named: .darkAqua)
    backgroundColor = .windowBackgroundColor
    isMovableByWindowBackground = false
    isRestorable = false
    contentViewController = controller
    minSize = NSSize(width: 800, height: 560)
    if let area = screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
      let width = min(area.width, 1440)
      let height = min(area.height, 940)
      setFrame(NSRect(x: area.midX - width / 2, y: area.midY - height / 2,
                      width: width, height: height), display: true)
    }
    RegisterGeneratedPlugins(registry: controller)
    let registrar = controller.registrar(forPlugin: "myPresenter")
    if #available(macOS 26.0, *) {
      registrar.register(ToolbarGlassFactory(), withId: "mypresenter/toolbarGlass")
    }
    previews = PreviewTextures(registrar)
    preferences = FlutterMethodChannel(name: "mypresenter/appearance", binaryMessenger: registrar.messenger)
    preferences?.setMethodCallHandler { [weak self] _, result in result(self?.accessibilitySettings) }
    commands = FlutterMethodChannel(name: "mypresenter/menu", binaryMessenger: registrar.messenger)
    commands?.setMethodCallHandler { [weak self] call, result in
      guard let self, let labels = call.arguments as? [String: String] else { return result(nil) }
      for menu in NSApp.mainMenu?.items ?? [] {
        for item in menu.submenu?.items ?? [] {
          guard let action = self.menuCommands[item.tag], let title = labels[action] else { continue }
          item.title = title
          item.target = self
          item.action = #selector(self.menuAction(_:))
        }
      }
      result(nil)
    }
    desktop = FlutterMethodChannel(name: "mypresenter/desktop", binaryMessenger: registrar.messenger)
    desktop?.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "website":
        result(NSWorkspace.shared.open(URL(string: call.arguments as! String)!))
      case "sync":
        DispatchQueue.global(qos: .utility).async {
          let available = Self.syncAvailable()
          DispatchQueue.main.async { result(available) }
        }
      case "loginItems":
        SMAppService.openSystemSettingsLoginItems()
        result(nil)
      case "startup":
        // Only a distributable app, at the operator's request. Never
        // register a development copy or change the independent sync job.
        guard Bundle.main.object(forInfoDictionaryKey: "MPRegisterSync") as? Bool == true,
              ProcessInfo.processInfo.environment["MYPRESENTER_TEST_PROFILE"] == nil else {
          return result(nil)
        }
        let enabled = call.arguments as? Bool
        DispatchQueue.global(qos: .userInitiated).async {
          let app = SMAppService.mainApp
          do {
            if enabled == true && app.status == .notRegistered { try app.register() }
            if enabled == false && app.status == .enabled { try app.unregister() }
            let status: String?
            switch app.status {
            case .enabled: status = "enabled"
            case .requiresApproval: status = "approval"
            case .notRegistered: status = "disabled"
            default: status = nil
            }
            DispatchQueue.main.async { result(status) }
          } catch {
            DispatchQueue.main.async { result(FlutterError(code: "startup", message: nil, details: nil)) }
          }
        }
      case "updating":
        self.compactForUpdate()
        result(nil)
      case "screen": result(self.displayID)
      case "drag":
        if let event = self.press, !self.styleMask.contains(.fullScreen) {
          if event.clickCount == 2 { self.performZoom(nil) }
          else { self.performDrag(with: event) }
        }
        result(nil)
      case "show":
        self.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        result(nil)
      case "choose":
        guard let args = call.arguments as? [String: Any] else { return result(nil) }
        let panel = NSOpenPanel()
        panel.title = args["title"] as? String ?? ""
        panel.allowsMultipleSelection = args["multiple"] as? Bool ?? false
        panel.canChooseDirectories = args["folder"] as? Bool ?? false
        panel.canChooseFiles = !panel.canChooseDirectories
        panel.canCreateDirectories = panel.canChooseDirectories
        if let extensions = args["extensions"] as? [String] {
          panel.allowedContentTypes = extensions.compactMap { UTType(filenameExtension: $0) }
        }
        panel.beginSheetModal(for: self) { response in
          result(response == .OK ? panel.urls.map(\.path) : [])
        }
      default: result(FlutterMethodNotImplemented)
      }
    }
    NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
        name: NSWindow.didChangeScreenNotification, object: self)
    NotificationCenter.default.addObserver(self, selector: #selector(restoreWorkspace),
        name: NSApplication.didFinishLaunchingNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(saveWorkspace),
        name: NSApplication.willTerminateNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(visibilityChanged),
        name: NSWindow.didChangeOcclusionStateNotification, object: self)
    NotificationCenter.default.addObserver(self, selector: #selector(preferencesChanged),
        name: NSApplication.didBecomeActiveNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(preferencesChanged),
        name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    super.awakeFromNib()
  }

  private var accessibilitySettings: [String: Any] {
    let workspace = NSWorkspace.shared
    var glass = false
    if #available(macOS 26.0, *) {
      glass = !workspace.accessibilityDisplayShouldReduceTransparency &&
              !workspace.accessibilityDisplayShouldIncreaseContrast
    }
    return [
      "glass": glass,
      "scale": NSFont.preferredFont(forTextStyle: .body).pointSize / NSFont.systemFontSize,
      "reduce": workspace.accessibilityDisplayShouldReduceMotion,
      "contrast": workspace.accessibilityDisplayShouldIncreaseContrast,
    ]
  }

  @objc private func restoreWorkspace() {
    guard let saved = try? String(contentsOf: workspaceFrame, encoding: .utf8) else { return }
    setFrame(from: saved)
    setFrame(constrainFrameRect(frame, to: screen ?? NSScreen.main), display: true)
  }

  @objc private func saveWorkspace() {
    guard !updating, !styleMask.contains(.fullScreen) else { return }
    try? frameDescriptor.write(to: workspaceFrame, atomically: true, encoding: .utf8)
  }

  private func compactForUpdate() {
    // Keep the operator's screen and Space. This window is retired as soon
    // as the replacement process connects, never saved as the workspace.
    guard !styleMask.contains(.fullScreen), let area = screen?.visibleFrame else { return }
    saveWorkspace()
    updating = true
    let previous = frame
    let scale = min(2.25, max(1, NSFont.preferredFont(forTextStyle: .body).pointSize / NSFont.systemFontSize))
    let w = min(area.width, 480 + 120 * (scale - 1))
    let h = min(area.height, 314 + 100 * (scale - 1))
    toolbar = nil
    minSize = .zero
    styleMask = .borderless
    isMovableByWindowBackground = true
    let x = min(max(area.minX, previous.midX - w / 2), area.maxX - w)
    let y = min(max(area.minY, previous.midY - h / 2), area.maxY - h)
    let target = NSRect(x: x, y: y, width: w, height: h).integral
    let content = contentView
    content?.wantsLayer = true
    content?.layer?.cornerCurve = .continuous
    content?.layer?.cornerRadius = 24
    content?.layer?.masksToBounds = true
    isOpaque = false
    backgroundColor = .clear
    setFrame(target, display: true)
  }

  @objc private func menuAction(_ item: NSMenuItem) {
    guard let name = menuCommands[item.tag], attachedSheet == nil else { return }
    makeKeyAndOrderFront(nil)
    commands?.invokeMethod(name, arguments: nil)
  }

  @objc private func visibilityChanged() {
    previews?.visible = occlusionState.contains(.visible)
  }

  @objc private func preferencesChanged() {
    preferences?.invokeMethod("changed", arguments: accessibilitySettings)
  }

  private var displayID: NSNumber? {
    screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
  }

  // Only the empty part of Flutter's header can initiate a native drag.
  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown { press = event }
    if event.type == .leftMouseUp { press = nil }
    super.sendEvent(event)
  }

  @objc private func screenChanged() {
    if let displayID { desktop?.invokeMethod("screen", arguments: displayID) }
  }

  // Login is enabled only in distribution packages. Development and test
  // builds can exercise the queue without altering a user's login items.
  private static func syncAvailable() -> Bool {
    let env = ProcessInfo.processInfo.environment
    if env["MYPRESENTER_TEST_PROFILE"] != nil { return env["MYPRESENTER_TEST_SYNC"] == "1" }
    guard Bundle.main.url(forResource: "sq", withExtension: "version") != nil else { return false }
    guard Bundle.main.object(forInfoDictionaryKey: "MPRegisterSync") as? Bool == true else { return true }
    let agent = SMAppService.agent(plistName: "org.gkbj.mypresenter.sync.plist")
    if agent.status == .notRegistered {
      do { try agent.register() } catch { NSLog("myPresenter Sync registration: %@", error.localizedDescription) }
    }
    // Respect a user who turned off background activity in System Settings.
    return agent.status == .enabled
  }

  // Closing the window keeps both processes alive. Quit goes through
  // FlutterAppDelegate, including the shared on-air confirmation.
  override func close() { orderOut(nil) }
}
