import Foundation
import Observation

struct OfflineModel: Identifiable, Equatable, Sendable {
  enum Family: String, Sendable {
    case sense = "SenseVoice"
    case whisper = "Whisper"
    case qwen = "Qwen3-ASR"

    var argument: String {
      switch self {
      case .sense: "sense"
      case .whisper: "whisper"
      case .qwen: "qwen"
      }
    }
  }

  enum Language: String, CaseIterable {
    case auto, zh, en, ja, ko, yue
    var title: String {
      switch self {
      case .auto: "自动检测"
      case .zh: "中文"
      case .en: "英语"
      case .ja: "日语"
      case .ko: "韩语"
      case .yue: "粤语"
      }
    }
  }

  let directory: URL
  let family: Family
  let files: [String]
  var id: String { directory.path }
  var title: String {
    let name = directory.lastPathComponent
    if name.hasPrefix("sherpa-onnx-sense-voice-") {
      return "SenseVoice · " + String(name.suffix(10))
    }
    return name.replacingOccurrences(of: "sherpa-onnx-", with: "")
  }
  var languages: [Language] {
    switch family {
    case .sense: Language.allCases
    case .whisper: files[0].contains(".en-") ? [.en] : Language.allCases.filter { $0 != .yue }
    case .qwen: [.auto]
    }
  }

  init?(_ folder: URL) {
    directory = folder.standardizedFileURL
    let manager = FileManager.default
    guard let names = try? manager.contentsOfDirectory(atPath: folder.path).sorted() else {
      return nil
    }
    func file(_ name: String) -> String? {
      let path = folder.appendingPathComponent(name).path
      return manager.isReadableFile(atPath: path) ? path : nil
    }
    func graph(_ stem: String) -> String? {
      file(stem + ".int8.onnx") ?? file(stem + ".onnx")
    }
    if let frontend = graph("conv_frontend"), let encoder = graph("encoder"),
      let decoder = graph("decoder"), let tokenizer = file("tokenizer"),
      file("tokenizer/vocab.json") != nil
    {
      family = .qwen
      files = [frontend, encoder, decoder, tokenizer]
    } else if let tokens = names.first(where: { $0.hasSuffix("-tokens.txt") }),
      let encoder = graph(String(tokens.dropLast("tokens.txt".count)) + "encoder"),
      let decoder = graph(String(tokens.dropLast("tokens.txt".count)) + "decoder"),
      let vocab = file(tokens)
    {
      family = .whisper
      files = [encoder, decoder, vocab]
    } else if let model = graph("model"), let tokens = file("tokens.txt") {
      family = .sense
      files = [model, tokens]
    } else {
      return nil
    }
  }
}

@MainActor @Observable final class OfflineLibrary {
  static let root = URL.applicationSupportDirectory.appendingPathComponent("Felt/Models")
  private let defaults: UserDefaults
  private(set) var models: [OfflineModel] = []
  private(set) var selected: OfflineModel?
  var language: OfflineModel.Language {
    didSet { defaults.set(language.rawValue, forKey: "offlineLanguage") }
  }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    language =
      OfflineModel.Language(rawValue: defaults.string(forKey: "offlineLanguage") ?? "") ?? .auto
    refresh()
  }

  func refresh() {
    let folders =
      (try? FileManager.default.contentsOfDirectory(
        at: Self.root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    let paths = Set(folders.map(\.path) + (defaults.stringArray(forKey: "offlineFolders") ?? []))
    models = paths.sorted().compactMap { OfflineModel(URL(fileURLWithPath: $0)) }
    let saved = defaults.string(forKey: "offlineModel")
    select(saved ?? models.first?.id ?? "")
  }

  func select(_ id: String) {
    selected = models.first { $0.id == id }
    guard let selected else { return }
    defaults.set(selected.id, forKey: "offlineModel")
    if !selected.languages.contains(language) { language = selected.languages.first ?? .auto }
  }

  func add(_ folder: URL) -> Bool {
    guard let model = OfflineModel(folder) else { return false }
    var paths = Set(defaults.stringArray(forKey: "offlineFolders") ?? [])
    paths.insert(model.id)
    defaults.set(Array(paths), forKey: "offlineFolders")
    refresh()
    select(model.id)
    return selected != nil
  }
}

struct OfflineASR: Equatable, Sendable {
  let model: OfflineModel
  let language: OfflineModel.Language
  var executable = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/felt-asr")
}

/// Serial pipe writes let recording continue while the helper decodes an earlier segment.
/// Each worker has a single owner. Cancellation discards both pipes and all pending segments.
final class OfflineWorker: Sendable {
  let configuration: OfflineASR
  private let process = Process()
  private let input = Pipe()
  private let output = Pipe()
  private let queue = DispatchQueue(label: "com.signcl.felt.asr", qos: .userInitiated)
  var running: Bool { process.isRunning }

  init(_ configuration: OfflineASR) throws {
    self.configuration = configuration
    process.executableURL = configuration.executable
    process.arguments =
      [configuration.model.family.argument, configuration.language.rawValue]
      + configuration.model.files
    process.environment = ["LC_ALL": "C"]
    process.standardInput = input
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else {
      throw InputFailure.offline
    }
    try process.run()
  }

  deinit { stop() }

  func stop() {
    if running { process.terminate() }
  }

  private func write(_ data: Data) throws {
    guard running, data.count <= 301 * 32_000, data.count.isMultiple(of: 2) else {
      throw InputFailure.offline
    }
    var count = UInt32(data.count).littleEndian
    let handle = input.fileHandleForWriting
    try handle.write(contentsOf: withUnsafeBytes(of: &count) { Data($0) })
    if !data.isEmpty { try handle.write(contentsOf: data) }
  }

  private func read(_ size: Int) throws -> Data {
    var result = Data()
    while result.count < size {
      guard let data = try output.fileHandleForReading.read(upToCount: size - result.count),
        !data.isEmpty
      else { throw InputFailure.offline }
      result.append(data)
    }
    return result
  }

  func append(_ pcm: Data) {
    guard !pcm.isEmpty else { return }
    queue.async { [self] in
      do { try write(pcm) } catch { stop() }
    }
  }

  func finish(_ tail: Data = Data()) async throws -> String {
    try await withTaskCancellationHandler {
      try Task.checkCancellation()
      return try await withCheckedThrowingContinuation { continuation in
        queue.async { [self] in
          do {
            if !tail.isEmpty { try write(tail) }
            try write(Data())
            let size = try read(4).withUnsafeBytes {
              Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)))
            }
            guard size <= 1_048_576, let text = String(data: try read(size), encoding: .utf8)
            else { throw InputFailure.offline }
            continuation.resume(returning: text.trimmingCharacters(in: .whitespacesAndNewlines))
          } catch {
            stop()
            continuation.resume(throwing: error)
          }
        }
      }
    } onCancel: {
      self.stop()
    }
  }
}

/// Keep at most one model warm. Checked-out workers cannot expire during recording.
@MainActor final class OfflineRuntime {
  private var cached: OfflineWorker?
  private var expiry: Task<Void, Never>?
  private let idle: Duration

  init(idle: Duration = .seconds(300)) { self.idle = idle }

  func prepare(_ configuration: OfflineASR?) {
    guard let configuration else {
      unload()
      return
    }
    if let worker = try? acquire(configuration) { release(worker) }
  }

  func acquire(_ configuration: OfflineASR) throws -> OfflineWorker {
    expiry?.cancel()
    if let worker = cached, worker.running, worker.configuration == configuration {
      cached = nil
      return worker
    }
    unload()
    return try OfflineWorker(configuration)
  }

  func release(_ worker: OfflineWorker) {
    unload()
    guard worker.running else { return }
    cached = worker
    expiry = Task { [weak self, idle] in
      do { try await Task.sleep(for: idle) } catch { return }
      self?.unload()
    }
  }

  func unload() {
    expiry?.cancel()
    expiry = nil
    cached?.stop()
    cached = nil
  }
}
