import Foundation

struct History {
  struct Day: Identifiable {
    let id: Date
    let entries: [Entry]
  }

  let sources: [String]
  let days: [Day]

  init(_ entries: [Entry], query: String?, source: String?, day: Date? = nil, calendar: Calendar = .current) {
    let needle = query?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    var apps = Set<String>()
    var groups = [Date: [Entry]]()
    // Library keeps entries newest first, including after undo.
    for entry in entries {
      apps.insert(entry.app)
      if let day, !calendar.isDate(entry.date, inSameDayAs: day) { continue }
      guard source == nil || source == entry.app else { continue }
      guard
        needle.isEmpty || entry.text.localizedCaseInsensitiveContains(needle)
          || entry.original?.localizedCaseInsensitiveContains(needle) == true
          || entry.app.localizedCaseInsensitiveContains(needle)
      else { continue }
      groups[calendar.startOfDay(for: entry.date), default: []].append(entry)
    }
    sources = apps.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    days = groups.map { Day(id: $0.key, entries: $0.value) }.sorted { $0.id > $1.id }
  }
}
