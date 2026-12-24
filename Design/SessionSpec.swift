// Felt · 设计阶段的可执行契约。仅使用模拟事件，不连接麦克风、网络或其他应用。
// swift -swift-version 6 Design/SessionSpec.swift
import Foundation

struct Segment: Decodable, Equatable {
    let text: String
    let final: Bool?
}

struct Session {
    enum Presentation: CaseIterable { case dot, inline, proof }
    enum Phase: Equatable {
        case idle, capturing, draining, finalizing, processing, reviewing
        case checkingTarget, writing, recovery, completed, cancelled
    }
    enum Event {
        case press
        case release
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
        case start, stopCapture, sendFinish, process(String), checkTarget
        case writeOnce(String), presentRecovery(String), tearDown
    }
    let id: UUID
    let presentation: Presentation
    private(set) var phase = Phase.idle
    private(set) var text = ""

    init(_ presentation: Presentation) {
        self.id = UUID()
        self.presentation = presentation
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
            guard !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return recover() }
            text = output
            if presentation == .proof {
                phase = .reviewing
                return []
            }
            phase = .checkingTarget
            return [.checkTarget]
        case (.reviewing, .approve):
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

func verify() throws {
    let data = Data(#"[{"text":"明天 "},{"text":"3 点","final":true}]"#.utf8)
    let parts = try JSONDecoder().decode([Segment].self, from: data)
    precondition(parts.first?.final == nil)
    for mode in Session.Presentation.allCases {
        var session = Session(mode)
        let token = session.id
        func send(_ event: Session.Event) -> [Session.Effect] { session.handle(event, for: token) }
        precondition(send(.press) == [.start])
        precondition(send(.press).isEmpty)
        precondition(send(.result([Segment(text: "明天 2 点", final: true)])).isEmpty)
        precondition(send(.release) == [.stopCapture])
        precondition(send(.release).isEmpty)
        precondition(send(.audioDrained) == [.sendFinish])
        precondition(send(.audioDrained).isEmpty)
        precondition(send(.result(parts)).isEmpty)
        precondition(session.handle(.done, for: UUID()).isEmpty)
        precondition(send(.done) == [.process("明天 3 点")])
        precondition(send(.done).isEmpty)
        precondition(send(.result([])).isEmpty)
        let checks = send(.processed("明天三点"))
        if mode == .proof {
            precondition(checks.isEmpty && session.phase == .reviewing)
            precondition(send(.approve) == [.checkTarget])
            precondition(send(.approve).isEmpty)
        } else {
            precondition(checks == [.checkTarget])
        }
        var stale = session
        precondition(stale.handle(.targetValidated(false), for: token) == [.tearDown, .presentRecovery("明天三点")])
        precondition(stale.handle(.targetValidated(true), for: token).isEmpty)
        precondition(send(.targetValidated(true)) == [.writeOnce("明天三点")])
        precondition(send(.targetValidated(true)).isEmpty)
        var unknown = session
        precondition(unknown.handle(.writeAcknowledged(false), for: token).contains(.presentRecovery("明天三点")))
        precondition(unknown.handle(.approve, for: token).isEmpty)
        precondition(send(.writeAcknowledged(true)) == [.tearDown])
        precondition(send(.done).isEmpty && session.phase == .completed)

        let path: [Session.Event] = [.press, .result(parts), .release, .audioDrained, .done, .processed("明天三点")]
        for length in 1...path.count {
            var cancelled = Session(mode)
            let id = cancelled.id
            for event in path.prefix(length) { _ = cancelled.handle(event, for: id) }
            precondition(cancelled.handle(.escape, for: id) == [.tearDown])
            for event in path + [.approve, .targetValidated(true), .writeAcknowledged(true)] {
                precondition(cancelled.handle(event, for: id).isEmpty)
            }
            precondition(cancelled.phase == .cancelled && cancelled.text.isEmpty)
        }
        var empty = Session(mode)
        for event in [Session.Event.press, .release, .audioDrained, .done] {
            _ = empty.handle(event, for: empty.id)
        }
        precondition(empty.phase == .completed && empty.text.isEmpty)
        var failed = Session(mode)
        let id = failed.id
        _ = failed.handle(.press, for: id)
        _ = failed.handle(.result(parts), for: id)
        precondition(failed.handle(.disconnected, for: id) == [.tearDown, .presentRecovery("明天 3 点")])
        precondition(failed.handle(.done, for: id).isEmpty)
    }
}

try verify()
print("Felt session specification passed · 3 presentations")
