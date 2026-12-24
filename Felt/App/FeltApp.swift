import AppKit
import AVFoundation
import SwiftUI

@main
struct FeltApp {
  @MainActor static func main() {
    #if FELT_LOCAL_SIGNING
    if CommandLine.arguments.dropFirst().first == "--check-key-service" {
      guard let session = KeyPeer.securitySession else { exit(1) }
      var ready = false
      // An unknown service must be rejected before accessing the keychain.
      var rejectedRead = false
      var rejectedWrite = false
      do {
        try PolishKey.connect { proxy in
          proxy.checkSession(session) { ready = $0 }
          proxy.read("invalid", base: "") { rejectedRead = $0 == nil }
          proxy.store("invalid", base: "", key: "") { rejectedWrite = !$0 }
        }
      } catch { exit(1) }
      exit(ready && rejectedRead && rejectedWrite ? 0 : 1)
    }
    // Test only synthetic, non-URL accounts. Production settings require an HTTP(S) URL.
    if CommandLine.arguments.count == 4, CommandLine.arguments[1] == "--key-service-probe",
      let id = UUID(uuidString: CommandLine.arguments[3]) {
      let account = "FeltKeyAccessTest-" + id.uuidString
      let store = PolishKey(service: .polish)
      do {
        switch CommandLine.arguments[2] {
        case "create": try store.set(id.uuidString, for: account)
        case "verify": guard try store.read(account) == id.uuidString else { exit(1) }
        case "remove": try store.set("", for: account)
        default: exit(1)
        }
        exit(0)
      } catch { exit(1) }
    }
    #endif
    let app = NSApplication.shared
    let delegate = FeltDelegate()
    app.setActivationPolicy(.regular)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
}

private final class FloatingPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  private var removal: Task<Void, Never>?

  func reveal() {
    let entering = !isVisible || removal != nil
    removal?.cancel()
    removal = nil
    orderFrontRegardless()
    if entering { animate(entering: true) }
  }

  func dismiss(animated: Bool) {
    removal?.cancel()
    guard animated, isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      contentView?.layer?.removeAnimation(forKey: "presentation")
      orderOut(nil)
      removal = nil
      return
    }
    ignoresMouseEvents = true
    animate(entering: false)
    removal = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(130))
      guard !Task.isCancelled else { return }
      self?.orderOut(nil)
      self?.removal = nil
    }
  }

  // Scale around the layer centre; the backing layer's anchor point is its corner.
  private func transform(in layer: CALayer, scale: CGFloat, rise: CGFloat) -> CATransform3D {
    let cx = layer.bounds.midX, cy = layer.bounds.midY
    var t = CATransform3DMakeTranslation(cx, cy + rise, 0)
    t = CATransform3DScale(t, scale, scale, 1)
    return CATransform3DTranslate(t, -cx, -cy, 0)
  }

  private func animate(entering: Bool) {
    guard let layer = contentView?.layer else { return }
    let current = layer.presentation()
    let interrupted = layer.animation(forKey: "presentation") != nil
    layer.removeAnimation(forKey: "presentation")
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = interrupted ? current?.opacity : (entering ? 0 : 1)
    fade.toValue = entering ? 1 : 0
    let move = CABasicAnimation(keyPath: "transform")
    let rest = transform(in: layer, scale: 1, rise: 0)
    let hidden = entering
      ? transform(in: layer, scale: 0.96, rise: -4) : transform(in: layer, scale: 0.98, rise: -2)
    move.fromValue = NSValue(
      caTransform3D: interrupted ? (current?.transform ?? rest) : (entering ? hidden : rest))
    move.toValue = NSValue(caTransform3D: entering ? rest : hidden)
    let transition = CAAnimationGroup()
    transition.animations = [fade, move]
    transition.duration = entering ? 0.18 : 0.13
    transition.timingFunction = CAMediaTimingFunction(controlPoints: 0.18, 0.82, 0.2, 1)
    transition.isRemovedOnCompletion = entering
    transition.fillMode = .forwards
    layer.add(transition, forKey: "presentation")
  }
}

@MainActor final class FeltDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private let model = Model()
  private lazy var menuItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let popover = NSPopover()
  private let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 940, height: 660),
    styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
    backing: .buffered, defer: false)
  private let panel = FloatingPanel(
    contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered,
    defer: false)
  private lazy var keys = HotKey(model)
  private var cleanup: Task<Void, Never>?

  func applicationDidFinishLaunching(_ notification: Notification) {
    window.title = "Felt"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.minSize = NSSize(width: 740, height: 520)
    window.contentView = NSHostingView(
      rootView: MainView(model: model).modifier(FeltAppearance()).ignoresSafeArea())
    window.center()
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.level = .floating
    panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    keys.reviewVisible = { [weak self] in
      guard let self else { return false }
      if !model.route.isTrial {
        return panel.isVisible && !panel.ignoresMouseEvents && panel.isOnActiveSpace
      }
      return model.page == .trial && window.isKeyWindow && window.attachedSheet == nil
    }
    let overlay = NSHostingView(rootView: Overlay(model: model, returnEnabled: false, panelHosted: true))
    overlay.sizingOptions = []
    panel.contentView = overlay
    panel.contentView?.wantsLayer = true
    panel.isReleasedWhenClosed = false
    popover.behavior = .transient
    popover.contentViewController = NSHostingController(
      rootView: MenuView(model: model).modifier(FeltAppearance()))
    menuItem.autosaveName = "Felt"
    if let button = menuItem.button {
      button.image = .feltStatusIcon()
      button.imagePosition = .imageOnly
      button.toolTip = "Felt · 语音输入"
      button.setAccessibilityLabel("Felt")
      button.action = #selector(toggle)
      button.target = self
    }
    model.refreshKeys = { [weak self] in
      self?.refresh()
      self?.keys.retry()
    }
    model.show = { [weak self] page in self?.open(page) }
    model.showHUD = { [weak self] in self?.present() }
    model.hideHUD = { [weak self] animated in self?.panel.dismiss(animated: animated) }
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self, selector: #selector(switched), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    center.addObserver(
      self, selector: #selector(suspend), name: NSWorkspace.willSleepNotification, object: nil)
    center.addObserver(
      self, selector: #selector(suspend), name: NSWorkspace.sessionDidResignActiveNotification,
      object: nil)
    center.addObserver(
      self, selector: #selector(suspend), name: NSWorkspace.screensDidSleepNotification, object: nil
    )
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(suspend), name: NSNotification.Name("com.apple.screenIsLocked"),
      object: nil)
    let notifications = NotificationCenter.default
    for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
      notifications.addObserver(self, selector: #selector(audioDevicesChanged(_:)), name: name, object: nil)
    }
    center.addObserver(self, selector: #selector(refreshAfterWake), name: NSWorkspace.didWakeNotification, object: nil)
    cleanup = Task { [weak self] in
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(3600)) } catch { return }
        self?.model.pruneHistory()
      }
    }
    installMenu()
    refresh()
    watchSettings()
    model.prepareOffline()
    let args = CommandLine.arguments
    let login = LoginItem.launchedAtLogin(NSAppleEventManager.shared().currentAppleEvent)
    if args.contains("--settings") { open(.settings) }
    else if args.contains("--trial") { open(.trial) }
    else if !login { open(.home) }
    model.check()
  }
  private func installMenu() {
    let root = NSMenu()
    let main = NSMenu()
    main.addItem(withTitle: "设置…", action: #selector(settings), keyEquivalent: ",").target = self
    main.addItem(
      withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    main.addItem(
      withTitle: "退出 Felt", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    root.addItem(withTitle: "Felt", action: nil, keyEquivalent: "").submenu = main
    let edit = NSMenu(title: "编辑")
    for (title, key, selector) in [
      ("撤销", "z", "undo:"), ("剪切", "x", "cut:"), ("复制", "c", "copy:"), ("粘贴", "v", "paste:"),
      ("全选", "a", "selectAll:"),
    ] {
      edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
    }
    edit.addItem(withTitle: "查找", action: #selector(find), keyEquivalent: "f").target = self
    root.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = edit
    NSApp.mainMenu = root
  }
  @objc private func find() {
    if model.page == .dictionary && window.isKeyWindow {
      NotificationCenter.default.post(name: .findFeltTerm, object: nil)
      return
    }
    if model.page == .settings && window.isKeyWindow {
      NotificationCenter.default.post(name: .findFeltSetting, object: nil)
      return
    }
    open(.history)
    model.search = ""
  }
  @objc private func settings() { model.settings(.voice) }
  @objc private func switched() {
    if model.globalInput { Target.prepareFocus(privacy: model.privacy) }
    if model.seekingEditor {
      model.followApplicationChange()
      return
    }
    model.markFocusChange()
    keys.reset()
    guard model.phase == .capturing else { return }
    if !model.route.isTrial { model.release() } else { model.cancel() }
  }
  @objc nonisolated private func audioDevicesChanged(_ notification: Notification) {
    guard let device = notification.object as? AVCaptureDevice, device.hasMediaType(.audio) else { return }
    let removed = notification.name == AVCaptureDevice.wasDisconnectedNotification ? device.uniqueID : nil
    Task { @MainActor [weak self] in self?.model.devicesChanged(disconnected: removed) }
  }
  @objc private func refreshAfterWake() {
    model.pruneHistory()
    refresh()
    model.prepareOffline()
  }
  @objc private func suspend() {
    keys.reset()
    model.suspend()
    popover.performClose(nil)
  }
  @objc private func toggle() {
    if popover.isShown {
      popover.performClose(nil)
    } else if let button = menuItem.button {
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
  }
  private func refresh() {
    model.refresh()
    keys.refresh()
  }
  private func watchSettings() {
    withObservationTracking {
      _ = model.globalInput
      _ = model.localConfiguration
    } onChange: { [weak self] in
      Task { @MainActor in
        self?.keys.refresh()
        self?.model.prepareOffline()
        self?.watchSettings()
      }
    }
  }
  private func open(_ page: Model.Page) {
    popover.performClose(nil)
    if model.page == .trial && page != .trial && model.route.isTrial {
      keys.reset()
      model.cancel(silent: true)
    }
    model.search = nil
    // Login launches stay in the menu bar until a window is actually opened.
    model.page = page == .home ? Model.initialPage() : page
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func applicationDidBecomeActive(_ notification: Notification) { refresh() }
  func applicationDidResignActive(_ notification: Notification) {
    if model.micCheck.active { model.micCheck.stop("已停止检测。") }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !flag && !window.isMiniaturized { open(.home); return true }
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    return true
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func windowWillClose(_ notification: Notification) {
    model.shortcutEdit = nil
    model.micCheck.stop()
    if model.route.isTrial {
      keys.reset()
      model.cancel(silent: true)
    }
  }
  func applicationWillTerminate(_ notification: Notification) {
    cleanup?.cancel()
    model.suspend()
    model.backend.stop()
  }
  private func present() {
    if model.page == .trial && model.route.isTrial && model.busy {
      panel.dismiss(animated: false)
      return
    }
    let hud = HUDContent.live(model)
    let size = hud.size
    let caret = model.inlineAnchor
    let screen =
      NSScreen.screens.first { screen in
        if let caret { return screen.frame.intersects(caret.insetBy(dx: -1, dy: 0)) }
        return false
      } ?? NSScreen.main
    guard let area = screen?.visibleFrame else { return }
    let origin = (hud.inline ? caret : nil).flatMap {
      Target.inlineOrigin(anchor: $0, size: size, area: area)
    } ?? NSPoint(x: area.midX - size.width / 2, y: area.minY + 42)
    if hud.review, let host = panel.contentView as? NSHostingView<Overlay> {
      host.rootView = Overlay(
        model: model, returnEnabled: model.route == .floating || keys.canInterceptReturn,
        panelHosted: true)
    }
    panel.ignoresMouseEvents = !hud.review && !hud.canStop
    let frame = NSRect(origin: origin, size: size).integral
    if panel.frame != frame {
      let resize = panel.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      panel.setFrame(frame, display: true, animate: resize)
    }
    panel.reveal()
  }
}
