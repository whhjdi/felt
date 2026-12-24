import Foundation
import Observation

/// The test runs with a separate capture and never connects to 识别插件.
@MainActor @Observable final class MicCheck {
  private let microphone = Microphone()
  private var reader: Task<Void, Never>?
  private var timer: Task<Void, Never>?
  private(set) var active = false
  private(set) var level = 0.0
  private(set) var remaining = 0
  private(set) var result: String?
  private var peak: Double?
  var activeID: String? { microphone.activeID }

  func start(device: String) {
    guard !active else { return }
    do {
      let stream = try microphone.start(uid: device)
      observe(stream)
    } catch {
      result = "麦克风不可用，请重新选择。"
    }
  }

  func observe(_ feed: AudioFeed) {
    active = true
    peak = nil
    result = nil
    remaining = 6
    reader = Task { [weak self] in
      do {
        var nextUpdate = ContinuousClock.now
        for try await packet in feed {
          guard let self, !Task.isCancelled else { return }
          peak = max(peak ?? 0, packet.level)
          if ContinuousClock.now >= nextUpdate {
            level = packet.level
            nextUpdate = .now + .milliseconds(50)
          }
        }
        if !Task.isCancelled { self?.finish() }
      } catch {
        if !Task.isCancelled { self?.stop("检测中断，请检查设备。") }
      }
    }
    timer = Task { [weak self] in
      for seconds in (0...5).reversed() {
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        self?.remaining = seconds
      }
      self?.finish()
    }
  }

  private func finish() {
    guard let peak else {
      stop("未收到音频，请检查设备。")
      return
    }
    stop(peak < 0.15 ? "输入音量过低，请靠近麦克风再试。" : "已收到声音，输入电平正常。")
  }

  func stop(_ message: String? = nil) {
    reader?.cancel()
    timer?.cancel()
    reader = nil
    timer = nil
    microphone.stop()
    active = false
    level = 0
    result = message
  }
}
