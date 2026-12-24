import AppKit
import ApplicationServices

private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
  var result: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else {
    return nil
  }
  return result
}

private func element(_ root: AXUIElement, _ name: String) -> AXUIElement? {
  guard let item = attribute(root, name), CFGetTypeID(item) == AXUIElementGetTypeID() else {
    return nil
  }
  return (item as! AXUIElement)
}
private func selection(_ field: AXUIElement) -> CFRange? {
  guard let value = attribute(field, kAXSelectedTextRangeAttribute),
    CFGetTypeID(value) == AXValueGetTypeID()
  else { return nil }
  var range = CFRange()
  guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
  return range
}

@MainActor struct Target {
  enum Rejection: Error { case password, inaccessible, blocked }
  let identifier: String
  let pid: pid_t
  let title: String
  let window: AXUIElement?
  let field: AXUIElement?
  let range: CFRange?
  let count: Int
  let directAX: Bool
  let copyOnly: Bool
  let terminal: Bool

  private static let textRoles = [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole]
  private static let weChatID = "com.tencent.xinwechat"

  private static func settable(_ field: AXUIElement, _ name: String) -> Bool {
    var writable = DarwinBoolean(false)
    return AXUIElementIsAttributeSettable(field, name as CFString, &writable) == .success
      && writable.boolValue
  }

  static func isEditor(
    role: String, editable: Bool?, enabled: Bool?, range: CFRange?, writable: Bool
  ) -> Bool {
    guard enabled != false, editable != false else { return false }
    if textRoles.contains(role) || editable == true { return true }
    // A selectable message is not necessarily an editor.
    guard ["AXGroup", "AXUnknown", "AXScrollArea"].contains(role),
      let range, range.location >= 0, range.length >= 0 else { return false }
    return writable
  }

  private static func isElectron(_ app: NSRunningApplication) -> Bool {
    guard let url = app.bundleURL else { return false }
    return FileManager.default.fileExists(atPath: url.appendingPathComponent(
      "Contents/Frameworks/Electron Framework.framework").path)
  }

  // Chromium creates its accessibility tree asynchronously. Give it time before the first shortcut.
  static func prepareFocus(privacy: PrivacySettings) {
    guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
      privacy.policy(for: app.bundleIdentifier?.lowercased()) != .blocked, isElectron(app)
    else { return }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.18)
    AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
  }

  // The terminal's textarea is a transient input buffer, not the visible terminal contents.
  static func terminalInput(classes: [String], labels: [String]) -> Bool {
    if classes.contains("xterm-helper-textarea") { return true }
    let names: Set<String> = [
      "Terminal input", "终端输入", "終端機輸入", "ターミナル入力", "터미널 입력",
      "Terminal-Eingabe", "Saisie du terminal", "Entrada de terminal", "Entrada do terminal",
      "Terminal girişi", "Ввод в терминал",
    ]
    return labels.contains { label in
      let first = label.prefix(128).prefix { !$0.isNewline && $0 != "," && $0 != "，" }
        .trimmingCharacters(in: .whitespaces)
      if names.contains(first) { return true }
      // Numbered terminal labels may have a title and additional accessibility instructions.
      let parts = first.split(separator: " ")
      return parts.count == 2 && ["Terminal", "终端", "終端機"].contains(parts[0])
        && parts[1].allSatisfy(\.isNumber)
    }
  }

  static func safeTerminalText(_ text: String) -> Bool {
    !text.isEmpty && !text.unicodeScalars.contains { $0.value < 32 || (127...159).contains($0.value) || CharacterSet.newlines.contains($0) }
  }

  static func current(privacy: PrivacySettings? = nil) throws -> Target {
    guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else { throw Rejection.inaccessible }
    let pid = app.processIdentifier
    let title = app.localizedName ?? "当前应用"
    let identifier = app.bundleIdentifier?.lowercased() ?? ""
    if privacy?.policy(for: identifier) == .blocked { throw Rejection.blocked }
    let webEditor = isElectron(app) || identifier.contains("chrome")
      || identifier.contains("safari") || identifier.contains("firefox")
    let shell = ["terminal", "iterm", "warp", "ghostty", "alacritty", "kitty", "wezterm"].contains {
      identifier.contains($0)
    }
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root, 0.18)
    let initial = element(root, kAXFocusedUIElementAttribute)
    func rejectSecure(_ field: AXUIElement?) throws {
      if let field, attribute(field, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole {
        throw Rejection.password
      }
    }
    try rejectSecure(initial)
    var focus = initial
    if !textRoles.contains(focus.flatMap { attribute($0, kAXRoleAttribute) as? String } ?? "") {
      if webEditor || identifier == weChatID {
        AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
      }
      AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
      focus = element(root, kAXFocusedUIElementAttribute)
    }
    let window = element(root, kAXFocusedWindowAttribute)
    // Never search for an arbitrary editable sibling in a window with multiple inputs.
    var candidates: [AXUIElement] = []
    @MainActor func add(_ candidate: AXUIElement?) throws {
      guard let candidate else { return }
      for existing in candidates where CFEqual(existing, candidate) { return }
      var owner: pid_t = 0
      guard AXUIElementGetPid(candidate, &owner) == .success, owner == pid else { return }
      AXUIElementSetMessagingTimeout(candidate, 0.18)
      try rejectSecure(candidate)
      candidates.append(candidate)
    }
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.18)
    try add(element(system, kAXFocusedUIElementAttribute))
    try add(focus)
    if let window { try add(element(window, kAXFocusedUIElementAttribute)) }
    // Resolve focused descendants of wrapper nodes, even if only the system exposes the wrapper.
    for focus in candidates {
      if textRoles.contains(attribute(focus, kAXRoleAttribute) as? String ?? "") { continue }
      try add(element(focus, kAXFocusedUIElementAttribute))
      // A wrapper may expose focus on its immediate child rather than on itself.
      if let role = attribute(focus, kAXRoleAttribute) as? String,
        ["AXGroup", "AXScrollArea", "AXUnknown", "AXWebArea", "AXSplitGroup"].contains(role) {
        var count = 0
        if AXUIElementGetAttributeValueCount(focus, kAXChildrenAttribute as CFString, &count) == .success,
          (1...8).contains(count),
          let children = attribute(focus, kAXChildrenAttribute) as? [AXUIElement] {
          for child in children where attribute(child, kAXFocusedAttribute) as? Bool == true {
            try add(child)
          }
        }
      }
    }
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
      throw Rejection.inaccessible
    }
    for candidate in candidates {
      guard attribute(candidate, kAXFocusedAttribute) as? Bool != false else { continue }
      let owner = element(candidate, kAXWindowAttribute)
      if let owner, let window, !CFEqual(owner, window) { continue }
      guard let activeWindow = window ?? owner else { continue }
      let range = selection(candidate)
      let role = attribute(candidate, kAXRoleAttribute) as? String ?? ""
      let enabled = attribute(candidate, kAXEnabledAttribute) as? Bool
      let editable = attribute(candidate, "AXEditable") as? Bool
      guard enabled != false, editable != false else { continue }
      let canSet = settable(candidate, kAXSelectedTextAttribute)
      let classes = attribute(candidate, "AXDOMClassList") as? [String] ?? []
      let labels = [kAXDescriptionAttribute, kAXTitleAttribute, "AXARIAInputLabel"]
        .compactMap { attribute(candidate, $0) as? String }
      // A tab title like "Terminal 1" alone must never turn a tab into a paste target.
      let terminal = terminalInput(classes: classes, labels:
        (textRoles.contains(role) || editable == true || role == "AXUnknown" || role == "AXGroup") ? labels : [])
      guard terminal || isEditor(role: role, editable: editable, enabled: enabled, range: range,
        writable: canSet || settable(candidate, kAXValueAttribute)) else { continue }
      return Target(
        identifier: identifier, pid: pid, title: title, window: activeWindow, field: candidate,
        range: range, count: attribute(candidate, kAXNumberOfCharactersAttribute) as? Int ?? -1,
        directAX: !terminal && !webEditor && identifier != weChatID && canSet && range != nil,
        copyOnly: shell && !terminal, terminal: terminal)
    }
    // Keep the foreground app for privacy rules, but never paste into an unverified field.
    return Target(identifier: identifier, pid: pid, title: title, window: window, field: nil,
      range: nil, count: -1, directAX: false, copyOnly: true, terminal: false)
  }

  func stillMatches() -> Bool {
    guard let target = try? Target.current(), sameEditor(target), count == target.count else {
      return false
    }
    return range?.location == target.range?.location && range?.length == target.range?.length
  }

  private func sameEditor(_ other: Target) -> Bool {
    guard pid == other.pid, terminal == other.terminal, let window, let field,
      let otherWindow = other.window, let otherField = other.field else { return false }
    return CFEqual(window, otherWindow) && CFEqual(field, otherField)
  }

  static func confirmsWrite(before: String, after: String, range: CFRange?, text: String) -> Bool {
    guard before != after, !text.isEmpty else { return false }
    if let range {
      let original = before as NSString
      guard range.location >= 0, range.location <= original.length, range.length >= 0,
        range.length <= original.length - range.location else { return false }
      return original.replacingCharacters(
        in: NSRange(location: range.location, length: range.length), with: text) == after
    }
    return after.components(separatedBy: text).count > before.components(separatedBy: text).count
  }

  // Electron can expose a placeholder or no AXValue for an empty editor.
  // Require the caret to have advanced from the original insertion point.
  static func confirmsInsertion(
    from start: CFRange?, to end: CFRange?, text: String, read: (CFRange) -> String?
  ) -> Bool {
    let length = text.utf16.count
    guard length > 0, let start, let end, start.location >= 0, start.length >= 0,
      end.length == 0, end.location >= length, end.location - length == start.location
    else { return false }
    return read(CFRange(location: start.location, length: length)) == text
  }

  private func readText(_ span: CFRange) -> String? {
    guard let field else { return nil }
    var requested = span
    var result: CFTypeRef?
    if let parameter = AXValueCreate(.cfRange, &requested),
      AXUIElementCopyParameterizedAttributeValue(
        field, kAXStringForRangeParameterizedAttribute as CFString, parameter, &result
      ) == .success, let value = result as? String, !value.isEmpty {
      return value
    }
    guard let value = attribute(field, kAXValueAttribute) as? NSString,
      span.location <= value.length, span.length <= value.length - span.location
    else { return nil }
    return value.substring(with: NSRange(location: span.location, length: span.length))
  }

  func insert(_ text: String) async -> Bool {
    guard !copyOnly, let field, stillMatches() else { return false }
    if terminal {
      guard Self.safeTerminalText(text), let restore = paste(text) else { return false }
      // xterm consumes and clears its textarea. Leave time for the paste event, without
      // treating the empty buffer as failure or posting a second paste.
      defer { restore() }
      try? await Task.sleep(for: .milliseconds(300))
      return !Task.isCancelled
    }
    let before = attribute(field, kAXValueAttribute) as? String
    // Web editors may acknowledge AXSelectedText without updating their draft.
    // Choose one path before writing and never retry an ambiguous result.
    var restore: (() -> Void)?
    if directAX {
      guard AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, text as CFString)
        == .success else { return false }
    } else {
      guard let cleanup = paste(text) else { return false }
      restore = cleanup
    }
    defer { restore?() }
    for delay in [120, 180, 300, 400] {
      try? await Task.sleep(for: .milliseconds(delay))
      guard !Task.isCancelled else { return false }
      // A web editor may temporarily drop its accessibility node during a render.
      guard let current = try? Target.current() else { continue }
      guard sameEditor(current), let currentField = current.field else { return false }
      if Self.confirmsInsertion(from: range, to: current.range, text: text, read: current.readText) {
        return true
      }
      if let before, let after = attribute(currentField, kAXValueAttribute) as? String,
        Self.confirmsWrite(before: before, after: after, range: range, text: text) {
        return true
      }
    }
    return false
  }

  private func paste(_ text: String) -> (() -> Void)? {
    let pasteboard = NSPasteboard.general
    let originalChange = pasteboard.changeCount
    let saved: [[(NSPasteboard.PasteboardType, Data)]] = (pasteboard.pasteboardItems ?? []).map {
      item in
      item.types.compactMap { type in
        item.data(forType: type).map { (type, $0) }
      }
    }
    let source = CGEventSource(stateID: .hidSystemState)
    guard let down = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: true),
      let up = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: false)
    else { return nil }
    down.flags = .maskCommand
    up.flags = .maskCommand
    guard !Task.isCancelled, stillMatches(), originalChange == pasteboard.changeCount else { return nil }
    func restore() {
      pasteboard.clearContents()
      if !saved.isEmpty {
        let restored = saved.map { entries -> NSPasteboardItem in
          let item = NSPasteboardItem()
          for (type, data) in entries { item.setData(data, forType: type) }
          return item
        }
        pasteboard.writeObjects(restored)
      }
    }
    pasteboard.clearContents()
    guard pasteboard.setString(text, forType: .string) else {
      restore()
      return nil
    }
    let changeCount = pasteboard.changeCount
    guard !Task.isCancelled, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
      if pasteboard.changeCount == changeCount { restore() }
      return nil
    }
    down.postToPid(pid)
    up.postToPid(pid)
    return {
      if pasteboard.changeCount == changeCount { restore() }
    }
  }

  var inlineAnchor: CGRect? {
    if let caret, NSScreen.screens.contains(where: {
      $0.visibleFrame.intersects(caret.insetBy(dx: -1, dy: 0))
    }) { return caret }
    // Some web editors expose the input frame but no insertion point.
    guard let field, let main = NSScreen.screens.first,
      let position = attribute(field, kAXPositionAttribute),
      let size = attribute(field, kAXSizeAttribute),
      CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
    else { return nil }
    var point = CGPoint.zero
    var dimensions = CGSize.zero
    guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
      AXValueGetValue(size as! AXValue, .cgSize, &dimensions),
      dimensions.width > 0, dimensions.height > 0 else { return nil }
    return CGRect(x: point.x, y: main.frame.maxY - point.y - dimensions.height,
      width: dimensions.width, height: dimensions.height)
  }

  static func inlineOrigin(anchor: CGRect, size: CGSize, area: CGRect) -> CGPoint? {
    let visible = anchor.insetBy(dx: -1, dy: 0).intersection(area)
    guard !visible.isNull else { return nil }
    let below = visible.minY - size.height - 8
    let above = visible.maxY + 8
    guard below >= area.minY || above + size.height <= area.maxY else { return nil }
    return CGPoint(
      x: min(max(anchor.minX, area.minX + 6), area.maxX - size.width - 6),
      y: below >= area.minY ? below : above)
  }

  private var caret: CGRect? {
    guard let field, var r = range else { return nil }
    guard let param = AXValueCreate(.cfRange, &r) else { return nil }
    var result: CFTypeRef?
    guard
      AXUIElementCopyParameterizedAttributeValue(
        field, kAXBoundsForRangeParameterizedAttribute as CFString, param, &result) == .success,
      let result, CFGetTypeID(result) == AXValueGetTypeID(), let main = NSScreen.screens.first
    else { return nil }
    var rect = CGRect.zero
    guard AXValueGetValue(result as! AXValue, .cgRect, &rect), rect.height > 0 else { return nil }
    rect.origin.y = main.frame.maxY - rect.maxY
    return rect
  }
}
