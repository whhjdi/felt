import Foundation

enum ShortcutAction: String, Codable, CaseIterable {
  case toggle, hold, paste
  var title: String {
    switch self {
    case .toggle: "轻按听写"
    case .hold: "按住说话"
    case .paste: "粘贴上一句"
    }
  }
  var instruction: String { self == .toggle ? "轻按" : "按住" }
}

struct Shortcut: Codable, Hashable {
  // Physical key codes keep left and right modifiers distinct, independent of the input method.
  let codes: [UInt16]
  static let modifiers: [UInt16] = [63, 59, 62, 58, 61, 56, 60, 55, 54]
  static let functions: [UInt16] = [
    122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90,
  ]
  private static let labels: [UInt16: String] = [
    63: "Fn", 59: "左 ⌃", 62: "右 ⌃", 58: "左 ⌥", 61: "右 ⌥", 56: "左 ⇧", 60: "右 ⇧", 55: "左 ⌘",
    54: "右 ⌘",
    0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B",
    12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4",
    22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O",
    32: "U", 33: "[", 34: "I", 35: "P", 36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";",
    42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "空格", 50: "`", 51: "⌫",
    123: "←", 124: "→", 125: "↓", 126: "↑",
  ]
  init(_ pressed: Set<UInt16>) {
    codes = Self.modifiers.filter(pressed.contains) + pressed.subtracting(Self.modifiers).sorted()
  }
  var parts: [String] {
    codes.map { code in
      if let index = Self.functions.firstIndex(of: code) { return "F" + String(index + 1) }
      return Self.labels[code] ?? "?"
    }
  }
  var label: String { parts.joined(separator: " ") }
  var isStandaloneModifier: Bool { codes.count == 1 && Self.modifiers.contains(codes[0]) }
  var isValid: Bool {
    guard !codes.isEmpty, codes.count <= 4, !parts.contains("?") else { return false }
    let ordinary = codes.filter { !Self.modifiers.contains($0) }
    guard let key = ordinary.first else { return true }
    guard ordinary.count == 1 else { return false }
    return Self.functions.contains(key)
      || codes.contains { [63, 59, 62, 58, 61, 55, 54].contains($0) }
  }
}

struct ShortcutSettings: Codable, Equatable {
  private(set) var toggle: [Shortcut]
  private(set) var hold: [Shortcut]
  private(set) var paste: [Shortcut]
  static let defaultKey = Shortcut([61])
  static let defaultPaste = Shortcut([61, 9])
  static let sharedDelay: TimeInterval = 0.28

  init(from decoder: Decoder) throws {
    let data = try decoder.container(keyedBy: CodingKeys.self)
    toggle = try data.decode([Shortcut].self, forKey: .toggle)
    hold = try data.decode([Shortcut].self, forKey: .hold)
    // Never steal an existing binding when upgrading from the two-action schema.
    paste =
      try data.decodeIfPresent([Shortcut].self, forKey: .paste)
      ?? ((toggle + hold).contains(Self.defaultPaste) ? [] : [Self.defaultPaste])
  }
  var primary: Shortcut { toggle.first ?? hold.first ?? Self.defaultKey }
  var primaryAction: ShortcutAction { toggle.isEmpty ? .hold : .toggle }
  var count: Int { toggle.count + hold.count }
  var usesStandaloneFn: Bool {
    let fn = Shortcut([63])
    return toggle.contains(fn) || hold.contains(fn)
  }

  init(legacy: String? = nil) {
    toggle = [legacy == nil ? Self.defaultKey : Shortcut([63])]
    paste = [Self.defaultPaste]
    let code: UInt16 = legacy == "F6" ? 97 : legacy == "右 ⌘" ? 54 : 61
    hold = [Shortcut([code])]
  }
  static func load(_ defaults: UserDefaults) -> Self {
    if let data = defaults.data(forKey: "shortcuts"),
      let saved = try? JSONDecoder().decode(Self.self, from: data)
    {
      let keys = saved.toggle + saved.hold + saved.paste
      if saved.valid && keys.allSatisfy(\.isValid) {
        return saved
      }
    }
    return Self(legacy: defaults.string(forKey: "trigger"))
  }
  // Only a single modifier can distinguish a tap from a hold on the same key.
  private var valid: Bool {
    let shared = Set(toggle).intersection(hold)
    return count > 0 && shared.allSatisfy(\.isStandaloneModifier)
      && Set(toggle + hold + paste).count == count + paste.count - shared.count
  }

  func holdDelay(for key: Shortcut) -> TimeInterval? {
    guard hold.contains(key) else { return nil }
    return toggle.contains(key) ? Self.sharedDelay : 0.12
  }

  func isTap(_ key: Shortcut, duration: TimeInterval) -> Bool {
    guard toggle.contains(key) else { return false }
    if hold.contains(key) { return (0..<Self.sharedDelay).contains(duration) }
    return !key.isStandaloneModifier || (0...0.65).contains(duration)
  }

  func action(for key: Shortcut) -> ShortcutAction? {
    if toggle.contains(key) { return .toggle }
    if hold.contains(key) { return .hold }
    return paste.contains(key) ? .paste : nil
  }
  subscript(_ action: ShortcutAction) -> [Shortcut] {
    get {
      switch action {
      case .toggle: toggle
      case .hold: hold
      case .paste: paste
      }
    }
    set {
      switch action {
      case .toggle: toggle = newValue
      case .hold: hold = newValue
      case .paste: paste = newValue
      }
    }
  }
  mutating func update(_ action: ShortcutAction, old: Shortcut?, new: Shortcut?) -> String? {
    if let new {
      guard new.isValid else { return "请用修饰键、F1 至 F20，或带修饰键的组合键。" }
      if (action == .paste && new.isStandaloneModifier) || new == Shortcut([55, 9])
        || new == Shortcut([54, 9])
      {
        return "请使用组合键或功能键，保留系统粘贴快捷键。"
      }
      if old != new, let used = ShortcutAction.allCases.first(where: {
        self[$0].contains(new) && ($0 == action || action == .paste || $0 == .paste || !new.isStandaloneModifier)
      }) {
        return "这个快捷键已用于「" + used.title + "」。"
      }
    } else if action != .paste && count <= 1 {
      return "请至少保留一个听写快捷键。"
    }
    if let old, let i = self[action].firstIndex(of: old) {
      if let new { self[action][i] = new } else { self[action].remove(at: i) }
    } else if let new {
      self[action].append(new)
    }
    return nil
  }
}

/// Resolve a modifier-only shortcut on first release. A longer chord supersedes its prefix.
struct ShortcutGesture {
  enum Change: Equatable {
    case pending(Shortcut)
    case released(Shortcut, duration: TimeInterval)
    case ignored
  }
  private var pressed: Set<UInt16> = []
  private var pending: Shortcut?
  private var start: TimeInterval = 0

  mutating func reset() { self = Self() }
  mutating func update(_ code: UInt16, down: Bool, time: TimeInterval) -> Change {
    if down {
      guard pressed.insert(code).inserted else { return .ignored }
      let shortcut = Shortcut(pressed)
      pending = shortcut
      start = time
      return .pending(shortcut)
    }
    guard pressed.remove(code) != nil, let pending else { return .ignored }
    self.pending = nil
    return .released(pending, duration: time - start)
  }
}
