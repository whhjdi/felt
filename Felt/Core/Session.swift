import Foundation

struct Segment: Decodable, Equatable {
  let text: String
  let final: Bool?
}

struct Session {
  enum Presentation: String, CaseIterable {
    case dot = "声波"
    case inline = "随行"
    case proof = "审阅"

    init(saved: String?) {
      switch saved {
      case "脉冲": self = .dot
      case "行间": self = .inline
      case "校样": self = .proof
      default: self = Self(rawValue: saved ?? "") ?? .inline
      }
    }
    var detail: String {
      switch self {
      case .dot: "只显示声波和时长，结束后直接写入。"
      case .inline: "文字跟随光标实时显示，结束后直接写入。"
      case .proof: "说完先预览全文，确认后再写入。"
      }
    }
  }
  enum Phase: Equatable {
    case idle, capturing, draining, finalizing, processing, reviewing
    case checkingTarget, writing, recovery, completed, cancelled
  }
  enum Event {
    case press
    case release, requireCopy
    case audioDrained
    case result([Segment])
    case done
    case processed(String)
    case approve
    case targetValidated(Bool)
    case writeAcknowledged(Bool)
    case disconnected
    case escape
  }
  enum Effect: Equatable {
    case start, stopCapture, sendFinish
    case process(String)
    case copyResult
    case checkTarget
    case writeOnce(String)
    case presentRecovery(String)
    case tearDown
  }
  let id: UUID
  let presentation: Presentation
  private(set) var copyOnly: Bool
  private(set) var phase = Phase.idle
  private(set) var text = ""

  init(_ presentation: Presentation, copyOnly: Bool = false) {
    self.copyOnly = copyOnly
    self.id = UUID()
    self.presentation = presentation
  }

  mutating func clearCompletedText() {
    if phase == .completed { text = "" }
  }

  private mutating func recover() -> [Effect] {
    phase = .recovery
    return text.isEmpty ? [.tearDown] : [.tearDown, .presentRecovery(text)]
  }

  // The effects are intents. The platform adapter rechecks the target at the write boundary.
  mutating func handle(_ event: Event, for token: UUID) -> [Effect] {
    guard token == id else { return [] }
    switch (phase, event) {
    case (.idle, .press):
      phase = .capturing
      return [.start]
    case (.capturing, .requireCopy), (.draining, .requireCopy), (.finalizing, .requireCopy),
      (.processing, .requireCopy), (.reviewing, .requireCopy):
      copyOnly = true
      return []
    case (.capturing, .release):
      phase = .draining
      return [.stopCapture]
    case (.draining, .audioDrained):
      phase = .finalizing
      return [.sendFinish]
    case (.capturing, .result(let parts)), (.draining, .result(let parts)),
      (.finalizing, .result(let parts)):
      text = parts.map(\.text).joined()
      return []
    case (.finalizing, .done):
      guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        phase = .completed
        return [.tearDown]
      }
      phase = .processing
      return [.process(text)]
    case (.processing, .processed(let output)):
      guard !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return recover()
      }
      text = output
      if copyOnly || presentation == .proof {
        phase = .reviewing
        return []
      }
      phase = .checkingTarget
      return [.checkTarget]
    case (.reviewing, .approve):
      if copyOnly { return [.copyResult] }
      phase = .checkingTarget
      return [.checkTarget]
    case (.checkingTarget, .targetValidated(true)):
      phase = .writing
      return [.writeOnce(text)]
    case (.checkingTarget, .targetValidated(false)), (.writing, .writeAcknowledged(false)):
      return recover()
    case (.writing, .writeAcknowledged(true)):
      phase = .completed
      return [.tearDown]
    case (.capturing, .disconnected), (.draining, .disconnected), (.finalizing, .disconnected),
      (.capturing, .done), (.draining, .done):
      return recover()
    case (.writing, .escape), (.completed, _), (.cancelled, _):
      return []
    case (_, .escape):
      phase = .cancelled
      text = ""
      return [.tearDown]
    default:
      return []
    }
  }
}
