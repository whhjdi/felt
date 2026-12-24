import Foundation
import Observation

enum Engine: String, CaseIterable {
  case doubao, wetype, audio, offline
  func textProcessing(_ settings: PolishSettings) -> PolishSettings {
    self == .audio ? PolishSettings() : settings
  }

  var usesPlugin: Bool { self == .doubao || self == .wetype }
  var title: String {
    switch self {
    case .doubao: "豆包输入法"
    case .wetype: "微信输入法"
    case .audio: "语音大模型"
    case .offline: "本地识别"
    }
  }
}

struct Term: Identifiable, Codable {
  let id: UUID
  let from: String
  let to: String
  init(_ from: String, _ to: String, id: UUID = UUID()) {
    self.id = id
    self.from = from
    self.to = to
  }
}

extension Array where Element == Term {
  func replacing(in text: String) -> String {
    var map = [String: String]()
    for term in self where !term.from.isEmpty { map[term.from] = term.to }
    guard !map.isEmpty else { return text }
    let pattern = map.keys.sorted { $0.count > $1.count }
      .map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
    let output = NSMutableString(string: text)
    for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
      if let replacement = map[output.substring(with: match.range)] {
        output.replaceCharacters(in: match.range, with: replacement)
      }
    }
    return String(output)
  }
}

struct Entry: Identifiable, Codable {
  let id: UUID
  let date: Date
  let app: String
  let seconds: Int
  let text: String
  // Absent in existing archives. Drafts are visible in history but never counted as successful.
  var draftReason: String? = nil
  var original: String? = nil
}

@MainActor @Observable final class Library {
  private struct Archive: Codable {
    var entries = [Entry]()
    var terms = [Term]()
  }
  private var archive = Archive()
  var all: [Entry] { archive.entries }
  var entries: [Entry] { all.filter { $0.draftReason == nil } }
  var terms: [Term] { archive.terms }
  private let url: URL
  private var canSave = true
  var problem: String?
  init(directory: URL) {
    url = directory.appendingPathComponent("library.json")
    do {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      if FileManager.default.fileExists(atPath: url.path) {
        archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: url))
      }
    } catch {
      canSave = false
      problem = "无法读取本机资料。为保护原文件，已暂停保存。"
    }
  }

  @discardableResult private func save(_ change: (inout Archive) -> Void) -> Bool {
    guard canSave else {
      problem = "本机资料无法读取，已暂停保存。"
      return false
    }
    do {
      var updated = archive
      change(&updated)
      try JSONEncoder().encode(updated).write(to: url, options: .atomic)
      archive = updated
      return true
    } catch {
      problem = "无法保存本机资料，请检查可用空间和目录权限。"
      return false
    }
  }
  @discardableResult func record(_ entry: Entry) -> Bool {
    save { $0.entries.insert(entry, at: 0) }
  }
  func delete(_ id: UUID) -> Bool { save { $0.entries.removeAll { $0.id == id } } }
  func restore(_ entry: Entry) {
    save {
      $0.entries.append(entry)
      $0.entries.sort { $0.date > $1.date }
    }
  }
  func clear() { save { $0.entries.removeAll() } }

  func prune(_ retention: Retention, at date: Date = .now) {
    guard let cutoff = retention.cutoff(at: date), all.contains(where: { $0.date < cutoff }) else {
      return
    }
    save { $0.entries.removeAll { $0.date < cutoff } }
  }
  enum TermError: String, Error {
    case invalid = "请输入两个不同的短语"
    case tooLong = "识别词最多 48 个字符，替换词最多 60 个字符"
    case duplicate = "这个词已在词典中"
    case missing = "词条已删除"
  }

  func validatedTerm(from: String, to: String, editing id: UUID? = nil) throws(TermError) -> Term {
    let a = from.trimmingCharacters(in: .whitespacesAndNewlines)
    let b = to.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !a.isEmpty, !b.isEmpty, a != b else { throw .invalid }
    guard a.count <= 48, b.count <= 60 else { throw .tooLong }
    guard !terms.contains(where: { $0.from == a && $0.id != id }) else { throw .duplicate }
    return Term(a, b, id: id ?? UUID())
  }

  func saveTerm(from: String, to: String, editing id: UUID? = nil) throws(TermError) -> Bool {
    let term = try validatedTerm(from: from, to: to, editing: id)
    if let id {
      guard let index = terms.firstIndex(where: { $0.id == id }) else { throw .missing }
      return save { $0.terms[index] = term }
    }
    return save { $0.terms.insert(term, at: 0) }
  }
  func remove(_ term: Term) { save { $0.terms.removeAll { $0.id == term.id } } }
}
