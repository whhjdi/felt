import Foundation

struct DictationStats {
  enum Period: String, CaseIterable {
    case today = "今天"
    case lastSevenDays = "近 7 天"
    case all = "全部"
  }

  private(set) var characters = 0
  private(set) var hourly = Array(repeating: 0, count: 24)
  private(set) var seconds = 0
  // At a typing baseline of 60 characters/minute, each character takes one second.
  var estimatedSecondsSaved: Int { max(0, characters - seconds) }
  var charactersPerMinute: Int? {
    guard seconds > 0 else { return nil }
    return Int((Double(characters) * 60 / Double(seconds)).rounded())
  }

  init(_ entries: [Entry], period: Period, today: Date, calendar: Calendar = .current) {
    let start = calendar.startOfDay(for: today)
    let since: Date
    switch period {
    case .today: since = start
    case .lastSevenDays: since = calendar.date(byAdding: .day, value: -6, to: start) ?? start
    case .all: since = .distantPast
    }
    let until = calendar.date(byAdding: .day, value: 1, to: start) ?? .distantFuture
    for entry in entries where entry.date >= since && entry.date < until {
      let count = entry.text.count { $0.isLetter || $0.isNumber }
      characters += count
      hourly[calendar.component(.hour, from: entry.date)] += count
      seconds += max(0, entry.seconds)
    }
  }
}
