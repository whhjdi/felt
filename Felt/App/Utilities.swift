import AVFoundation
import AppKit
import Observation

enum SettingsTab: String, CaseIterable {
  case voice = "听写"
  case interaction = "快捷键与浮窗"
  case models = "模型服务"
  case privacy = "隐私与记录"
  case general = "通用"
  case system = "诊断"

  var icon: String {
    switch self {
    case .voice: "mic"
    case .interaction: "keyboard"
    case .models: "cpu"
    case .privacy: "hand.raised"
    case .general: "gearshape"
    case .system: "stethoscope"
    }
  }

  var keywords: [String] {
    switch self {
    case .voice: ["麦克风检测", "语音识别渠道", "插件", "添加识别引擎", "豆包", "微信", "本地识别", "文字处理", "润色方式", "辅助功能权限", "跨应用写入"]
    case .interaction: ["轻按听写", "按住说话", "粘贴上一句", "Option", "⌥", "Fn", "键盘", "声波", "随行", "审阅"]
    case .models: ["文字润色", "语音大模型", "本地识别", "语言", "API Key", "提示词", "连接", "Whisper", "SenseVoice", "Qwen3-ASR"]
    case .privacy: ["保存记录", "自动清理", "清空", "草稿", "按应用设置", "隐私例外", "禁用听写"]
    case .general: ["登录时启动", "开机启动", "提示音", "浅色外观", "深色模式", "初次使用引导"]
    case .system: ["麦克风", "辅助功能", "全局快捷键", "识别插件", "模型加载", "测试渠道", "检查连接"]
    }
  }

  func matches(_ query: String) -> Bool {
    let key = query.trimmingCharacters(in: .whitespacesAndNewlines)
    return key.isEmpty || ([rawValue] + keywords).contains { $0.localizedCaseInsensitiveContains(key) }
  }
}

/// One volatile result. A new attempt invalidates the old result, even if it fails.
@MainActor @Observable final class RecentText {
  private(set) var entry: Entry?
  private var expiry: Task<Void, Never>?

  func update(_ entry: Entry?) {
    expiry?.cancel()
    self.entry = entry
    guard entry != nil else { return }
    expiry = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(300)) } catch { return }
      self?.entry = nil
    }
  }
}

extension Model {
  func saveService(_ value: PolishSettings, for service: ModelService) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    UserDefaults.standard.set(data, forKey: service.rawValue)
    switch service {
    case .audio:
      audio = value
      cloud[.audio] = nil
    case .polish: polish = value
    }
  }

  func settings(_ tab: SettingsTab) {
    settingsTab = tab
    show(.settings)
  }

  var inputAvailable: Bool {
    hasMic
      && (device.isEmpty
        ? !inputs.isEmpty : inputs.contains { $0.uniqueID == device && $0.isConnected })
  }

  var channelConfigured: Bool {
    switch engine {
    case .doubao, .wetype: pluginVersion != nil
    case .audio: audio.valid
    case .offline: offline.selected != nil
    }
  }

  var globalInput: Bool { enabled && channelConfigured && hasMic && hasAccess }

  var indicator: String {
    if micCheck.active { return "检测麦克风中" }
    if probing { return "正在测试渠道" }
    if pasting { return "正在粘贴" }
    if phase == .processing { return "正在润色" }
    if phase == .reviewing { return session.copyOnly ? "等待复制" : "等待确认" }
    if phase == .recovery { return "有文字待找回" }
    if busy { return "听写进行中" }
    if !enabled { return "听写已关闭" }
    if !channelConfigured { return engine == .audio ? "待配置语音大模型" : "请选择本地模型" }
    if !hasMic { return "需要麦克风权限" }
    if !inputAvailable { return "麦克风未连接" }
    if !hasAccess { return "仅限应用内听写" }
    if engine.usesPlugin && localService == .failed { return "本机服务异常" }
    if cloud[engine]?.failure != nil { return "上次云端识别异常" }
    if !interceptsKeys { return "快捷键受限" }
    return "全局听写已启用"
  }

  var ready: Bool {
    globalInput && inputAvailable && interceptsKeys
      && (!engine.usesPlugin || localService == .ready)
      && cloud[engine]?.failure == nil
  }

  func pruneHistory(at date: Date = .now) {
    let retention = privacy.retention
    if let cutoff = retention.cutoff(at: date), let undoEntry, undoEntry.date < cutoff {
      self.undoEntry = nil
    }
    library.prune(retention, at: date)
  }

  func play(_ cue: SoundCue) {
    if sounds && route != .demo { cue.play() }
  }

  func devicesChanged(disconnected id: String?) {
    refresh()
    guard let id else { return }
    let checking = micCheck.activeID == id
    if checking { micCheck.stop("麦克风已断开，请重新选择。") }
    if phase == .capturing && microphone.activeID == id {
      interrupt(.microphone, id: session.id)
    } else if device == id || checking {
      message("麦克风已断开，请重新选择输入设备")
      if !busy { feedback("麦克风已断开，请重新选择") }
    }
  }

  var processingSummary: String {
    if engine == .audio {
      guard audio.valid else { return "请配置支持音频输入的模型。" }
      let mode = audio.mode == .original ? "逐字转写" : audio.mode.rawValue
      return "录音发往 " + (audio.endpoint?.host ?? "模型服务") + "，一次完成" + mode + "，不再调用文字模型。"
    }
    let input = engine == .offline ? "音频留在本机。" : "音频发往" + engine.title + "云端。"
    if engine.textProcessing(polish).mode == .original { return input + "转写后只应用本机词典。" }
    return input + "转写文字经词典替换后发往 " + (polish.endpoint?.host ?? "AI 服务") + "，使用「"
      + polish.mode.rawValue + "」。"
  }

  func checkOffline() {
    guard !busy, !probing, !micCheck.active, let model = offline.selected else { return }
    let recognizer = OfflineASR(model: model, language: offline.language)
    probing = true
    offlineStatus = nil
    probe = Task {
      defer {
        probing = false
        probe = nil
      }
      do {
        let worker = try offlineRuntime.acquire(recognizer)
        try await withThrowingTaskGroup(of: Void.self) { group in
          group.addTask { _ = try await worker.finish() }
          group.addTask {
            try await Task.sleep(for: .seconds(60))
            throw InputFailure.offlineTimeout
          }
          defer { group.cancelAll() }
          _ = try await group.next()
        }
        try Task.checkCancellation()
        if localConfiguration == recognizer {
          offlineRuntime.release(worker)
        } else {
          worker.stop()
        }
        offlineStatus = "模型加载成功"
      } catch {
        if !Task.isCancelled { offlineStatus = "加载失败，请检查模型文件是否完整" }
      }
    }
  }

  func testChannel() {
    if engine == .offline {
      checkOffline()
      return
    }
    guard enabled, !busy, !probing, !micCheck.active else { return }
    let selected = engine
    probing = true
    probe = Task { [weak self] in
      guard let self else { return }
      defer {
        probing = false
        probe = nil
      }
      if selected == .audio {
        do {
          try await PolishClient(settings: audio, service: .audio).testAudio()
          if !Task.isCancelled {
            cloud[selected] = CloudResult(date: .now, failure: nil, probe: true)
          }
        } catch {
          let failure = (error as? PolishError).map(InputFailure.audio) ?? .cloud
          if !Task.isCancelled {
            cloud[selected] = CloudResult(date: .now, failure: failure, probe: true)
          }
        }
        return
      }
      let endpoint: Endpoint
      do {
        endpoint = try await backend.start()
        try Task.checkCancellation()
        try await endpoint.check()
        localService = .ready
      } catch {
        if !Task.isCancelled { localService = .failed }
        return
      }
      do {
        try await endpoint.testChannel(selected)
        if !Task.isCancelled {
          cloud[selected] = CloudResult(date: .now, failure: nil, probe: true)
        }
      } catch {
        if !Task.isCancelled {
          cloud[selected] = CloudResult(date: .now, failure: .cloud, probe: true)
          check()
        }
      }
    }
  }
}
