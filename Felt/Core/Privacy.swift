import Foundation

struct AppRule: Identifiable, Codable, Equatable {
  enum Policy: String, Codable, CaseIterable {
    case noHistory = "不留记录"
    case blocked = "禁用听写"
  }
  let id: String
  let name: String
  var policy: Policy
}

enum Retention: Int, CaseIterable {
  case forever = 0
  case day = 1
  case week = 7
  case month = 30
  case quarter = 90

  var title: String { self == .forever ? "手动清理" : "保留 \(rawValue) 天" }
  func cutoff(at date: Date) -> Date? {
    guard self != .forever else { return nil }
    return Calendar.current.date(byAdding: .day, value: -rawValue, to: date)
  }
}

struct PrivacySettings {
  var rules: [AppRule]
  var retention: Retention

  init(defaults: UserDefaults) {
    retention = Retention(rawValue: defaults.integer(forKey: "retentionDays")) ?? .forever
    rules =
      (defaults.data(forKey: "appRules").flatMap {
        try? JSONDecoder().decode([AppRule].self, from: $0)
      }) ?? []
  }

  func save(to defaults: UserDefaults) {
    defaults.set(retention.rawValue, forKey: "retentionDays")
    defaults.set(try? JSONEncoder().encode(rules), forKey: "appRules")
  }

  func policy(for identifier: String?) -> AppRule.Policy? {
    guard let identifier else { return nil }
    return rules.first { $0.id == identifier.lowercased() }?.policy
  }

  mutating func setRule(id: String, name: String, policy: AppRule.Policy?) {
    let key = id.lowercased()
    rules.removeAll { $0.id == key }
    if let policy {
      rules.append(AppRule(id: key, name: name, policy: policy))
      rules.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
  }
}
