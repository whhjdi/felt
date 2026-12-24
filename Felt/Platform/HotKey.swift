import AppKit

@MainActor final class HotKey {
  let model: Model
  private var local: Any?
  private var monitor: CFMachPort?
  private var source: CFRunLoopSource?
  private var fallback: Any?
  private var gesture = ShortcutGesture()
  private var held: Shortcut?
  private var press: Task<Void, Never>?
  private var consumed: Set<UInt16> = []
  private var recordingKeys = false
  var reviewVisible: () -> Bool = { false }
  var canInterceptReturn: Bool { monitor != nil }
  private let events: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp]

  init(_ model: Model) {
    self.model = model
    local = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
      let handled = MainActor.assumeIsolated {
        guard let self, self.monitor == nil else { return false }
        return self.handle(event, external: false)
      }
      return handled ? nil : event
    }
  }

  func retry() {
    if let fallback { NSEvent.removeMonitor(fallback); self.fallback = nil }
    if let monitor {
      CGEvent.tapEnable(tap: monitor, enable: true)
      model.interceptsKeys = CGEvent.tapIsEnabled(tap: monitor)
    }
    refresh()
  }
  func refresh() {
    guard model.globalInput else {
      if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
      if let monitor { CFMachPortInvalidate(monitor) }
      if let fallback { NSEvent.removeMonitor(fallback) }
      source = nil
      monitor = nil
      fallback = nil
      model.interceptsKeys = false
      reset()
      return
    }
    guard monitor == nil && fallback == nil else { return }

    // Prefer HID-level tap so standalone Fn can be swallowed before macOS
    // WindowServer/HIToolbox triggers input source switching or the emoji panel.
    let mask =
      (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
      | (1 << CGEventType.keyUp.rawValue)
    let callback: CGEventTapCallBack = { _, type, event, context in
      guard let context else { return Unmanaged.passUnretained(event) }
      let handled = MainActor.assumeIsolated {
        let keys = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
          keys.reset()
          if let tap = keys.monitor { CGEvent.tapEnable(tap: tap, enable: true) }
          return false
        }
        guard let native = NSEvent(cgEvent: event) else { return false }
        return keys.handle(native, external: !NSApp.isActive)
      }
      return handled ? nil : Unmanaged.passUnretained(event)
    }
    let userInfo = Unmanaged.passUnretained(self).toOpaque()
    monitor =
      CGEvent.tapCreate(
        tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
        eventsOfInterest: CGEventMask(mask), callback: callback, userInfo: userInfo)
      ?? CGEvent.tapCreate(
        tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
        eventsOfInterest: CGEventMask(mask), callback: callback, userInfo: userInfo)
    if let monitor, let loopSource = CFMachPortCreateRunLoopSource(nil, monitor, 0) {
      source = loopSource
      CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
      CGEvent.tapEnable(tap: monitor, enable: true)
      model.interceptsKeys = true
    } else {
      if let monitor { CFMachPortInvalidate(monitor) }
      monitor = nil
      model.interceptsKeys = false
      fallback = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
        MainActor.assumeIsolated { _ = self?.handle(event, external: true) }
      }
    }
  }
  func reset() {
    press?.cancel()
    held = nil
    gesture.reset()
    consumed.removeAll()
    model.shortcutEdit = nil
    recordingKeys = false
  }
  private func start(external: Bool, via action: ShortcutAction) {
    if !external && model.page != .trial { model.show(.trial) }
    model.start(external ? .external : (model.enabled ? .trial : .demo), via: action)
  }
  private func releaseDictation() {
    guard model.seekingEditor else { model.release(); return }
    // Do not run a new accessibility lookup on the keyboard event tap.
    let id = model.session.id
    let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
    Task { [weak self] in
      guard let self, model.session.id == id else { return }
      model.release(expectedPID: pid)
    }
  }

  private func modifier(_ code: UInt16) -> NSEvent.ModifierFlags? {
    switch code {
    case 63: .function
    case 54, 55: .command
    case 56, 60: .shift
    case 58, 61: .option
    case 59, 62: .control
    default: nil
    }
  }

  @discardableResult private func handle(_ event: NSEvent, external: Bool) -> Bool {
    let code = event.keyCode
    let editing = !external && model.page == .settings && model.shortcutEdit != nil
    // A passive global monitor cannot prevent Return from reaching the target app.
    if code == 36 || code == 76 {
      if event.type == .keyUp, consumed.remove(code) != nil { return true }
      if event.type == .keyDown, event.isARepeat, consumed.contains(code) { return true }
      let phase = model.phase
      if event.type == .keyDown, !event.isARepeat, !editing,
        event.modifierFlags.intersection([.command, .shift, .option, .control, .function]).isEmpty,
        phase == .reviewing || phase == .recovery,
        external == (model.route == .external), !external || canInterceptReturn, reviewVisible()
      {
        consumed.insert(code)
        gesture.reset()
        // Keep AX validation and pasteboard work out of the event tap.
        let id = model.session.id
        Task { [weak self] in
          guard let self, model.session.id == id, model.phase == phase, reviewVisible() else { return }
          if phase == .reviewing { model.approve() } else { model.rescue() }
        }
        return true
      }
    }
    if editing != recordingKeys {
      gesture.reset()
      recordingKeys = editing
    }
    if event.type == .keyDown && code == 53 && (editing || model.busy || held != nil) {
      reset()
      if model.busy { model.cancel() }
      return true
    }
    let swallowFn =
      event.type == .flagsChanged && code == 63 && model.globalInput && model.shortcuts.usesStandaloneFn
    let swallowing = (event.type == .keyUp && consumed.remove(code) != nil) || swallowFn
    guard editing || model.seekingEditor || (external ? model.globalInput : model.acceptsKey) else {
      gesture.reset()
      return swallowing
    }
    if !editing && (model.micCheck.active || model.probing) {
      gesture.reset()
      return swallowing
    }
    if event.type == .keyDown && event.isARepeat { return editing || consumed.contains(code) }
    let down: Bool
    if event.type == .flagsChanged {
      guard let flag = modifier(code) else {
        gesture.reset()
        return false
      }
      down = event.modifierFlags.contains(flag)
    } else {
      down = event.type == .keyDown
    }
    let update = gesture.update(code, down: down, time: event.timestamp)
    if let edit = model.shortcutEdit, editing {
      switch update {
      case .pending(let chord): model.shortcutEdit?.pending = chord
      case .released(let chord, _):
        gesture.reset()
        model.saveShortcut(edit.action, old: edit.old, new: chord)
      case .ignored: break
      }
      return true
    }
    switch update {
    case .pending(let chord):
      if held != nil {
        press?.cancel()
        held = nil
        if model.phase == .capturing && model.activation == .hold { model.cancel(silent: true) }
      }
      guard let action = model.shortcuts.action(for: chord) else { return false }
      if action == .paste && (!external || monitor == nil) {
        gesture.reset()
        return false
      }
      if let delay = model.shortcuts.holdDelay(for: chord), !model.busy {
        held = chord
        let originalPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        press = Task { [weak self] in
          do { try await Task.sleep(for: .seconds(delay)) } catch { return }
          guard let self, held == chord, !model.busy,
            originalPID == NSWorkspace.shared.frontmostApplication?.processIdentifier
          else { return }
          start(external: external, via: .hold)
        }
      }
      if event.type == .keyDown {
        consumed.insert(code)
        return true
      }
      if swallowFn { return true }
    case .released(let chord, let duration):
      if held == chord {
        press?.cancel()
        held = nil
        if model.phase == .capturing && model.activation == .hold {
          releaseDictation()
          return swallowing
        }
      }
      if model.shortcuts.action(for: chord) == .paste, external, monitor != nil {
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        press = Task { [weak self] in
          guard let self, !Task.isCancelled, let pid,
            pid == NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
          await model.pasteLast()
        }
      } else if model.shortcuts.isTap(chord, duration: duration) {
        if model.phase == .capturing {
          releaseDictation()
        } else if !model.busy {
          if external {
            // Resolve the target outside the event tap so slow AX lookups cannot stall typing.
            let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
            press = Task { [weak self] in
              guard let self, !Task.isCancelled, model.enabled, !model.busy,
                pid == NSWorkspace.shared.frontmostApplication?.processIdentifier
              else { return }
              start(external: true, via: .toggle)
            }
          } else {
            start(external: false, via: .toggle)
          }
        }
      }
    case .ignored: break
    }
    return swallowing
  }
}
