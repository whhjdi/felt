import Foundation

struct Endpoint: Decodable {
  let port: UInt16
  let token: String
  func request(_ path: String, socket: Bool = false) throws -> URLRequest {
    let scheme = socket ? "ws" : "http"
    guard let url = URL(string: "\(scheme)://127.0.0.1:\(port)/\(path)"), port > 0,
      token.count == 64
    else { throw URLError(.badURL) }
    var request = URLRequest(
      url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: socket ? 315 : 2)
    request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    return request
  }
  func check() async throws {
    let (data, response) = try await URLSession.shared.data(for: request("healthz"))
    guard (response as? HTTPURLResponse)?.statusCode == 200, data == Data("ok".utf8) else {
      throw URLError(.badServerResponse)
    }
  }
}

@MainActor final class Backend {
  private var child: Process?
  private var pipe: Pipe?
  private var endpoint: Endpoint?
  private var launch: Task<Endpoint, Error>?

  func start() async throws -> Endpoint {
    if let endpoint, child?.isRunning == true { return endpoint }
    if let launch { return try await launch.value }
    endpoint = nil
    let plugin = try SpeechPlugin()
    let process = Process()
    process.executableURL = plugin.executable
    process.arguments = [plugin.config.path]
    process.environment = [
      "FELT_DEVICE_DIR": URL.applicationSupportDirectory.appendingPathComponent("Felt/Devices")
        .path,
      "HOME": NSHomeDirectory(),
    ]
    let input = Pipe()
    let output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    try process.run()
    child = process
    pipe = input
    let timeout = Task {
      try await Task.sleep(for: .seconds(4))
      if process.isRunning { process.terminate() }
    }
    defer {
      timeout.cancel()
      launch = nil
    }
    let job = Task<Endpoint, Error> {
      // The helper closes stdout immediately after the single ready frame.
      for try await line in output.fileHandleForReading.bytes.lines {
        let value = try JSONDecoder().decode(Endpoint.self, from: Data(line.utf8))
        try await value.check()
        return value
      }
      throw URLError(.cannotConnectToHost)
    }
    launch = job
    do {
      let ready = try await job.value
      endpoint = ready
      return ready
    } catch {
      stop()
      throw error
    }
  }

  func stop() {
    launch?.cancel()
    try? pipe?.fileHandleForWriting.close()
    if let child, child.isRunning { child.terminate() }
    child = nil
    endpoint = nil
    pipe = nil
  }
}
