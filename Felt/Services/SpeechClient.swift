import Foundation

struct Packet: Sendable {
  let pcm: Data
  let level: Double
}

typealias AudioFeed = AsyncThrowingStream<Packet, Error>

struct Reply: Decodable {
  let type: String
  let segments: [Segment]?
  func event() throws -> Session.Event {
    switch type {
    case "result":
      guard let segments else { throw URLError(.cannotParseResponse) }
      return .result(segments)
    case "done": return .done
    case "error": throw InputFailure.cloud
    default: throw InputFailure.local
    }
  }
}

@MainActor final class SpeechClient {
  private var task: URLSessionWebSocketTask?
  private var receive: Task<Void, Never>?
  private var send: Task<Void, Never>?

  func open(
    _ endpoint: Endpoint, engine: Engine, id: UUID, feed: AudioFeed,
    level: @escaping @MainActor (Double) -> Void,
    failure: @escaping @MainActor (InputFailure) -> Void,
    event: @escaping @MainActor (Session.Event) -> Void
  ) throws {
    let request = try endpoint.request("v1/ws/" + engine.rawValue, socket: true)
    let socket = URLSession.shared.webSocketTask(with: request)
    task = socket
    socket.resume()
    receive = Task {
      do {
        while !Task.isCancelled {
          guard case .string(let line) = try await socket.receive() else {
            throw URLError(.cannotParseResponse)
          }
          let frame = try JSONDecoder().decode(Reply.self, from: Data(line.utf8))
          try Task.checkCancellation()
          event(try frame.event())
          if frame.type == "done" { return }
        }
      } catch {
        if !Task.isCancelled { failure(error as? InputFailure ?? .local) }
      }
    }
    send = Task {
      do {
        try await socket.send(
          .string(#"{"type":"start","session":"\#(id.uuidString)","options":{}}"#))
        for try await packet in feed {
          try Task.checkCancellation()
          level(packet.level)
          try await socket.send(.data(packet.pcm))
        }
        try Task.checkCancellation()
        event(.audioDrained)
        try await socket.send(.string(#"{"type":"finish"}"#))
      } catch {
        if !Task.isCancelled { failure(error is AudioProblem ? .microphone : .local) }
      }
    }
  }

  func close() {
    receive?.cancel()
    send?.cancel()
    task?.cancel(with: .goingAway, reason: nil)
    task = nil
    receive = nil
    send = nil
  }
}

extension Endpoint {
  /// Only called by the explicit channel test. Use generated silence, never a capture feed.
  func testChannel(_ engine: Engine) async throws {
    var request = try request("v1/ws/" + engine.rawValue, socket: true)
    request.timeoutInterval = 16
    let socket = URLSession.shared.webSocketTask(with: request)
    socket.resume()
    let timeout = Task {
      do { try await Task.sleep(for: .seconds(16)) } catch { return }
      socket.cancel(with: .goingAway, reason: nil)
    }
    defer {
      timeout.cancel()
      socket.cancel(with: .normalClosure, reason: nil)
    }
    try await withTaskCancellationHandler {
      try await socket.send(.string(#"{"type":"start","session":"\#(UUID().uuidString)","options":{}}"#))
      for _ in 0..<10 {
        try Task.checkCancellation()
        try await socket.send(.data(Data(count: 1280)))
      }
      try await socket.send(.string(#"{"type":"finish"}"#))
      while case .string(let line) = try await socket.receive() {
        let frame = try JSONDecoder().decode(Reply.self, from: Data(line.utf8))
        if case .done = try frame.event() { return }
      }
      throw InputFailure.cloud
    } onCancel: {
      socket.cancel(with: .goingAway, reason: nil)
    }
  }
}
