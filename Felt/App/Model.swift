import AVFoundation
import AppKit
import Observation

@MainActor @Observable final class Model {
  enum Page { case home, history, dictionary, settings, trial, welcome }
  enum Route {
    case demo, trial, floating, external

    var isTrial: Bool { self == .demo || self == .trial }

    func makeSession(_ presentation: Session.Presentation) -> Session {
      Session(presentation, copyOnly: self == .floating)
    }
  }
  let library: Library

  init(
    library: Library = Library(
      directory: URL.applicationSupportDirectory.appendingPathComponent("Felt"))
  ) {
    self.library = library
    if pluginVersion == nil && engine.usesPlugin {
      engine = audio.valid ? .audio : .offline
    }
    pruneHistory()
  }

  let offline = OfflineLibrary()
  let offlineRuntime = OfflineRuntime()
  private var activeWorker: OfflineWorker?
  var localConfiguration: OfflineASR? {
    guard enabled, engine == .offline, let selected = offline.selected else { return nil }
    return OfflineASR(model: selected, language: offline.language)
  }

  func prepareOffline() {
    guard activeWorker == nil, !probing else { return }
    offlineRuntime.prepare(localConfiguration)
  }
  var offlineStatus: String?
  var audio = PolishSettings.load(.standard, service: .audio)
  private var sessionAudio = PolishSettings(mode: .natural, timeout: 30)
  var directAudio: Bool { !sessionEngine.usesPlugin && route != .demo }
  var polish = PolishSettings.load(.standard)
  private var sessionPolish = PolishSettings()
  private var original: String?

  let backend = Backend()
  let microphone = Microphone()
  private let client = SpeechClient()
  private let defaults = UserDefaults.standard
  static func initialPage(_ defaults: UserDefaults = .standard) -> Page {
    guard !defaults.bool(forKey: "hasSeenWelcome") else { return .home }
    defaults.set(true, forKey: "hasSeenWelcome")
    return .welcome
  }

  var settingsOrigin: Page = .home
  var page: Page = .home {
    didSet {
      if page == .settings && oldValue != .settings && oldValue != .welcome {
        settingsOrigin = oldValue
      }
    }
  }
  var search: String?
  var trialText = ""
  var notice = ""
  let login = LoginItem()
  let recent = RecentText()
  let micCheck = MicCheck()
  var settingsTab = SettingsTab.voice
  var localService = ServiceState.unknown
  var cloud: [Engine: CloudResult] = [:]
  var interceptsKeys = false
  var refreshKeys: () -> Void = {}
  var probing = false
  var probe: Task<Void, Never>?
  private(set) var pasting = false
  var sounds = UserDefaults.standard.bool(forKey: "sounds") {
    didSet { defaults.set(sounds, forKey: "sounds") }
  }
  var privacy = PrivacySettings(defaults: .standard) {
    didSet {
      privacy.save(to: defaults)
      if oldValue.rules != privacy.rules { recent.update(nil) }
      pruneHistory()
    }
  }
  private var allowReuse = false
  private var sourceName = "Felt"
  var canSaveDraft: Bool { phase == .recovery && allowReuse && !session.text.isEmpty }
  private var sessionEngine = Engine.doubao
  var hasAccess = AXIsProcessTrusted()
  var hasMic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
  var defaultInput: String?
  var currentInput: String { device.isEmpty ? defaultInput ?? "无可用设备" : inputName }
  var inputs: [AVCaptureDevice] = []
  var shortcuts = ShortcutSettings.load(.standard) {
    didSet {
      if let data = try? JSONEncoder().encode(shortcuts) { defaults.set(data, forKey: "shortcuts") }
    }
  }
  struct ShortcutEdit: Equatable {
    let action: ShortcutAction
    let old: Shortcut?
    var pending: Shortcut?
  }
  var shortcutEdit: ShortcutEdit?
  private(set) var activation: ShortcutAction = .toggle

  func saveShortcut(_ action: ShortcutAction, old: Shortcut?, new: Shortcut?) {
    shortcutEdit = nil
    if let error = shortcuts.update(action, old: old, new: new) { message(error) }
  }
  var presentation = Session.Presentation(
    saved: UserDefaults.standard.string(forKey: "presentation"))
  {
    didSet { defaults.set(presentation.rawValue, forKey: "presentation") }
  }
  var engine = Engine(rawValue: UserDefaults.standard.string(forKey: "engine") ?? "") ?? .doubao {
    didSet {
      guard engine != oldValue else { return }
      defaults.set(engine.rawValue, forKey: "engine")
      recent.update(nil)
      if !channelConfigured && page != .welcome { settings(.voice) }
    }
  }
  var enabled = UserDefaults.standard.bool(forKey: "enabled") {
    didSet {
      defaults.set(enabled, forKey: "enabled")
      if !enabled {
        recent.update(nil)
        probe?.cancel()
        if route != .demo { cancel() }
      }
    }
  }
  var device = UserDefaults.standard.string(forKey: "device") ?? "" {
    didSet {
      if device != oldValue { micCheck.stop() }
      defaults.set(device, forKey: "device")
    }
  }
  var keep = UserDefaults.standard.bool(forKey: "keep") {
    didSet {
      defaults.set(keep, forKey: "keep")
      if !keep {
        retainCurrent = false
        recent.update(nil)
      }
    }
  }
  var inputName: String {
    device.isEmpty ? "系统默认麦克风" : inputs.first { $0.uniqueID == device }?.localizedName ?? "设备未连接"
  }
  var show: (Page) -> Void = { _ in }
  var showHUD: () -> Void = {}
  var hideHUD: (Bool) -> Void = { _ in }
  private(set) var session = Session(.dot)
  private(set) var route = Route.demo
  private(set) var headline = ""
  private(set) var started = Date.now
  private(set) var level = 0.0
  private(set) var target: Target?
  private(set) var inlineAnchor: CGRect?
  private var frozenTerms = [Term]()
  private var retainCurrent = false
  private var invalidated = false
  private var targetWatch: Task<Void, Never>?
  private var duration = 0
  private var pending: Task<Void, Never>?
  private var deadline: Task<Void, Never>?
  private var toast: Task<Void, Never>?
  private var watchdog: Task<Void, Never>?
  private var lastPacket = Date.now
  private var peakLevel: Double?
  var phase: Session.Phase { session.phase }
  var busy: Bool { ![.idle, .completed, .cancelled].contains(phase) }
  var localShortcutRoute: Route {
    page == .trial ? (enabled ? .trial : .demo) : .floating
  }
  var undoEntry: Entry?

  func refresh() {
    hasAccess = AXIsProcessTrusted()
    hasMic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    defaultInput = hasMic ? AVCaptureDevice.default(for: .audio)?.localizedName : nil
    inputs = hasMic ? Microphone.devices() : []
    if !hasMic && micCheck.active { micCheck.stop("需要麦克风权限。") }
    login.refresh()
  }
  func grantMic() {
    if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
      Task {
        _ = await AVCaptureDevice.requestAccess(for: .audio)
        refresh()
      }
    } else {
      openPrivacy("Microphone")
    }
  }
  func openPrivacy(_ item: String) {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + item)
    {
      NSWorkspace.shared.open(url)
    }
  }
  private(set) var pluginVersion = (try? SpeechPlugin())?.version
  var availableEngines: [Engine] { Engine.allCases.filter { !$0.usesPlugin || pluginVersion != nil } }

  func changePlugin(_ source: URL?) {
    guard !busy, !probing, !pasting, !micCheck.active, localService != .checking else {
      message("请在听写和检测结束后再操作")
      return
    }
    do {
      if let source {
        let first = pluginVersion == nil
        pluginVersion = try SpeechPlugin.install(from: source)
        backend.stop()
        if first && !channelConfigured { engine = .doubao }
        check()
        message(first ? "已添加识别引擎" : "已更新识别引擎")
      } else {
        try FileManager.default.removeItem(at: SpeechPlugin.location)
        backend.stop()
        pluginVersion = nil
        localService = .unknown
        if engine.usesPlugin { engine = audio.valid ? .audio : .offline }
        message("已卸载识别引擎")
      }
      cloud[.doubao] = nil
      cloud[.wetype] = nil
      refreshKeys()
    } catch { message(error.localizedDescription) }
  }

  func check() {
    guard pluginVersion != nil else { return }
    guard localService != .checking else { return }
    localService = .checking
    Task {
      do {
        let endpoint = try await backend.start()
        try await endpoint.check()
        localService = .ready
      } catch { localService = .failed }
    }
  }
  func message(_ text: String, undo: Entry? = nil) {
    toast?.cancel()
    notice = text
    undoEntry = undo
    toast = Task {
      try? await Task.sleep(for: .seconds(4))
      guard !Task.isCancelled else { return }
      notice = ""
      undoEntry = nil
    }
  }
  @discardableResult func copy(_ text: String) -> Bool {
    NSPasteboard.general.clearContents()
    let success = NSPasteboard.general.setString(text, forType: .string)
    message(success ? "已复制" : "复制失败")
    return success
  }
  func markFocusChange() {
    guard busy, route == .external, !invalidated else { return }
    invalidated = true
    targetWatch?.cancel()
    inlineAnchor = nil
    dispatch(.requireCopy)
    if phase == .reviewing || phase == .capturing { showHUD() }
  }
  func start(_ kind: Route, via action: ShortcutAction = .toggle) {
    guard !busy, !pasting, !micCheck.active, !probing else { return }
    if kind == .floating && (!enabled || !hasMic || !channelConfigured) {
      feedback(indicator)
      return
    }
    if kind != .demo { recent.update(nil) }
    guard kind == .demo || (enabled && hasMic) else {
      settings(.voice)
      return
    }
    if kind != .demo && engine == .offline && localConfiguration == nil {
      settings(.voice)
      message("请先选择本地模型")
      return
    }
    if kind != .demo && engine == .audio && !audio.valid {
      settings(.voice)
      message("请先配置语音大模型")
      return
    }
    target = nil
    if kind == .external {
      guard hasAccess else {
        settings(.voice)
        return
      }
      do { target = try Target.current(privacy: privacy) } catch Target.Rejection.blocked {
        feedback("此应用已禁用听写")
        return
      } catch Target.Rejection.password {
        feedback("密码框无法听写")
        return
      } catch {
        feedback("请先将光标放入输入框")
        return
      }
    }
    invalidated = false
    activation = action
    route = kind
    session = kind.makeSession(presentation)
    inlineAnchor = presentation == .inline && target?.copyOnly == false ? target?.inlineAnchor : nil
    sessionAudio = audio
    sessionPolish = kind == .demo ? PolishSettings() : engine.textProcessing(polish)
    original = nil
    frozenTerms = library.terms
    sourceName = target?.title ?? "Felt"
    allowReuse = kind != .demo && privacy.policy(for: target?.identifier) == nil
    retainCurrent = keep && allowReuse
    sessionEngine = engine
    duration = 0
    started = .now
    lastPacket = started
    peakLevel = nil
    headline = ""
    level = 0
    dispatch(.press)
    if kind == .external && phase == .capturing { watchTarget() }
  }

  // A session that began without a field may acquire one until release. A session
  // that began in an editor must never follow the user into a different editor.
  var seekingEditor: Bool {
    route == .external && phase == .capturing && target?.field == nil
  }

  private func restrictHistory(for identifier: String?) {
    if privacy.policy(for: identifier) != nil {
      allowReuse = false
      retainCurrent = false
    }
  }

  func followApplicationChange() {
    guard seekingEditor else { return }
    inlineAnchor = nil
    let identifier = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    restrictHistory(for: identifier)
    if privacy.policy(for: identifier) == .blocked {
      releaseForCopy()
    } else {
      showHUD()
    }
  }

  private func watchTarget() {
    targetWatch?.cancel()
    let id = session.id
    targetWatch = Task { [weak self] in
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
        guard let self, session.id == id, !invalidated else { return }
        let editor: Target?
        if seekingEditor {
          do {
            let focus = try Target.current(privacy: privacy)
            restrictHistory(for: focus.identifier)
            editor = focus.copyOnly ? nil : focus
          } catch Target.Rejection.password, Target.Rejection.blocked {
            releaseForCopy()
            return
          } catch {
            editor = nil
          }
        } else {
          guard let target, !target.copyOnly else { return }
          guard target.stillMatches() else {
            markFocusChange()
            return
          }
          editor = target
        }
        if session.presentation == .inline && phase == .capturing {
          let anchor = editor?.inlineAnchor
          if anchor != inlineAnchor {
            inlineAnchor = anchor
            showHUD()
          }
        }
      }
    }
  }

  private func releaseForCopy() {
    guard phase == .capturing else { return }
    markFocusChange()
    stopCapture()
  }

  func release(expectedPID: pid_t? = nil) {
    guard phase == .capturing else { return }
    if seekingEditor && !invalidated {
      guard let focus = try? Target.current(privacy: privacy), !focus.copyOnly,
        expectedPID == nil || expectedPID == focus.pid else {
        releaseForCopy()
        return
      }
      target = focus
      sourceName = focus.title
      restrictHistory(for: focus.identifier)
      inlineAnchor = session.presentation == .inline ? focus.inlineAnchor : nil
    }
    if target?.copyOnly == true { markFocusChange() }
    stopCapture()
  }

  private func stopCapture() {
    duration = max(1, Int(Date.now.timeIntervalSince(started).rounded()))
    dispatch(.release)
  }
  func cancel(silent: Bool = false) {
    if busy { dispatch(.escape) }
    if silent {
      deadline?.cancel()
      hideHUD(false)
      headline = ""
    }
  }
  func approve() { dispatch(.approve) }
  func rescue() {
    if copy(session.text) {
      cancel(silent: true)
      feedback("已复制")
    }
  }

  func saveDraft() {
    guard canSaveDraft else { return }
    let seconds = duration > 0 ? duration : max(1, Int(Date.now.timeIntervalSince(started)))
    let entry = Entry(
      id: session.id, date: started, app: sourceName, seconds: seconds,
      text: session.text, draftReason: headline, original: original)
    guard library.record(entry) else { return }
    cancel(silent: true)
    feedback("已保存到本机草稿")
  }

  func suspend() {
    offlineRuntime.unload()
    original = nil
    allowReuse = false
    retainCurrent = false
    recent.update(nil)
    probe?.cancel()
    micCheck.stop()
    // A write may already have reached the target. Drop its late acknowledgement on lock.
    if phase == .writing {
      teardown()
      targetWatch?.cancel()
      targetWatch = nil
      target = nil
      inlineAnchor = nil
      session = Session(presentation)
    }
    cancel(silent: true)
  }

  func pasteLast() async {
    guard enabled, hasAccess, !busy, !pasting, !probing, !micCheck.active else { return }
    guard let entry = recent.entry else {
      feedback("暂无可粘贴的上一句")
      return
    }
    let destination: Target
    do {
      destination = try Target.current(privacy: privacy)
    } catch Target.Rejection.password {
      feedback("密码框无法粘贴")
      return
    } catch Target.Rejection.blocked {
      feedback("此应用已禁用听写")
      return
    } catch {
      feedback("请先将光标放入输入框")
      return
    }
    guard !destination.copyOnly else {
      feedback(destination.field == nil ? "请先将光标放入输入框" : "此应用请从菜单栏手动复制")
      return
    }
    if destination.terminal && !Target.safeTerminalText(entry.text) {
      feedback("终端仅自动粘贴单行文字，请手动复制")
      return
    }
    pasting = true
    defer { pasting = false }
    let confirmed = await destination.insert(entry.text)
    if !confirmed && recent.entry?.id == entry.id { feedback("未能确认粘贴，请检查原位置") }
  }

  func interrupt(_ failure: InputFailure, id: UUID) {
    guard session.id == id, [.capturing, .draining, .finalizing].contains(phase) else { return }
    switch failure {
    case .microphone, .silent: break
    case .offline, .offlineTimeout: offlineStatus = failure.message
    case .local: localService = .failed
    case .cloud, .timeout, .audio: cloud[sessionEngine] = CloudResult(date: .now, failure: failure)
    }
    headline = failure.message
    dispatch(.disconnected, id)
  }

  private func schedule(_ seconds: Double, action: @escaping @MainActor () -> Void) {
    deadline?.cancel()
    let id = session.id
    deadline = Task { [weak self] in
      try? await Task.sleep(for: .seconds(seconds))
      guard !Task.isCancelled, self?.session.id == id else { return }
      action()
    }
  }
  func feedback(_ text: String) {
    headline = text
    showHUD()
    schedule(text.count > 6 ? 2.3 : 0.60) { [weak self] in
      self?.hideHUD(true)
    }
  }
  private func teardown() {
    activeWorker?.stop()
    activeWorker = nil
    pending?.cancel()
    deadline?.cancel()
    watchdog?.cancel()
    client.close()
    microphone.stop()
    level = 0
  }
  private func begin() {
    let id = session.id
    showHUD()
    schedule(300) { [weak self] in self?.release() }
    if route == .demo {
      pending = Task { [self] in
        for (i, line) in [
          "明天", "明天下午两点", "明天下午两点，不对", "明天下午三点", "明天下午三点，一起过一下", "明天下午三点，一起过一下 Felt 的原型。",
        ].enumerated() {
          try? await Task.sleep(for: .milliseconds(i == 0 ? 220 : 610))
          guard !Task.isCancelled else { return }
          dispatch(.result([Segment(text: line, final: false)]), id)
        }
      }
      return
    }
    let selected = sessionEngine
    if selected == .offline {
      guard let config = localConfiguration, let worker = try? offlineRuntime.acquire(config) else {
        interrupt(.offline, id: id)
        return
      }
      activeWorker = worker
    }
    do {
      let feed = try microphone.start(uid: device)
      play(.start)
      pending = Task { [self] in
        if !selected.usesPlugin {
          await receiveAudio(feed, id: id)
          return
        }
        do {
          let endpoint = try await backend.start()
          guard !Task.isCancelled, session.id == id else { return }
          localService = .ready
          try client.open(
            endpoint, engine: selected, id: id, feed: feed,
            level: { [weak self] value in
              guard let self, self.session.id == id else { return }
              self.level = value
              self.peakLevel = max(self.peakLevel ?? 0, value)
              self.lastPacket = .now
            },
            failure: { [weak self] cause in
              self?.interrupt(cause, id: id)
            }, event: { [weak self] event in self?.dispatch(event, id) })
        } catch { if !Task.isCancelled { interrupt(.local, id: id) } }
      }
      watchdog = Task {
        while !Task.isCancelled {
          try? await Task.sleep(for: .seconds(1))
          guard !Task.isCancelled, session.id == id, phase == .capturing else { return }
          if Date.now.timeIntervalSince(lastPacket) > 3 {
            interrupt(.microphone, id: id)
            return
          }
        }
      }
    } catch {
      interrupt(.microphone, id: id)
    }
  }
  private func receiveAudio(_ feed: AudioFeed, id: UUID) async {
    var recording = DirectAudio()
    do {
      for try await packet in feed {
        guard !Task.isCancelled, session.id == id else { return }
        try recording.append(packet)
        if let activeWorker, recording.pcm.count >= 32_000 {
          activeWorker.append(recording.drain())
        }
        level = packet.level
        peakLevel = max(peakLevel ?? 0, level)
        lastPacket = .now
      }
      // Only a deliberate stop or the recording limit may initiate an upload.
      guard !Task.isCancelled, session.id == id, phase == .draining else { return }
      guard recording.byteCount > 0 else { throw AudioProblem.device }
      guard (peakLevel ?? 0) > 0 else {
        interrupt(.silent, id: id)
        return
      }
      dispatch(.audioDrained, id)
      let text: String
      if sessionEngine == .offline {
        guard let worker = activeWorker else { throw InputFailure.offline }
        text = try await worker.finish(recording.pcm)
        guard !Task.isCancelled, session.id == id, phase == .finalizing else { return }
        activeWorker = nil
        if localConfiguration == worker.configuration {
          offlineRuntime.release(worker)
        } else {
          worker.stop()
        }
      } else {
        let provider = PolishClient(settings: sessionAudio, service: .audio)
        text = try await provider.transcribe(recording.pcm)
      }
      guard !Task.isCancelled, session.id == id, phase == .finalizing else { return }
      dispatch(.result([Segment(text: text, final: true)]), id)
      dispatch(.done, id)
    } catch {
      guard !Task.isCancelled, session.id == id else { return }
      if error is AudioProblem {
        interrupt(.microphone, id: id)
      } else if sessionEngine == .offline {
        interrupt(.offline, id: id)
      } else if let error = error as? PolishError {
        interrupt(.audio(error), id: id)
      } else if (error as? URLError)?.code == .timedOut {
        interrupt(.timeout, id: id)
      } else {
        interrupt(.cloud, id: id)
      }
    }
  }

  private func process(_ text: String, id: UUID) {
    let input = frozenTerms.replacing(in: text)
    guard sessionPolish.mode != .original else {
      finishProcessing(input, id: id)
      return
    }
    showHUD()
    let client = PolishClient(settings: sessionPolish)
    // PolishClient starts its resource timeout after the keychain has replied. A first-use
    // authorization dialog must not consume the network request's time budget.
    pending = Task { [weak self] in
      do {
        let result = try await client.rewrite(input)
        guard !Task.isCancelled else { return }
        self?.finishProcessing(result, id: id, source: input)
      } catch {
        guard !Task.isCancelled else { return }
        let reason: String
        switch error {
        case PolishError.key: reason = "钥匙串访问失败"
        case PolishError.auth: reason = "润色鉴权失败"
        case PolishError.output: reason = "润色结果不完整"
        case PolishError.settings: reason = "润色配置无效"
        case let network as URLError where network.code == .timedOut: reason = "润色超时"
        default: reason = "润色请求失败"
        }
        self?.finishProcessing(input, id: id, fallback: reason)
      }
    }
  }

  private func finishProcessing(
    _ text: String, id: UUID, source: String? = nil, fallback: String? = nil
  ) {
    guard session.id == id, phase == .processing else { return }
    deadline?.cancel()
    pending?.cancel()
    original = source == text ? nil : source
    if let fallback { headline = fallback + "，已使用原文" }
    if route == .external && !invalidated && target?.stillMatches() != true {
      markFocusChange()
    }
    dispatch(.processed(text), id)
    if phase == .reviewing {
      showHUD()
      schedule(60) { [weak self] in self?.cancel() }
    } else if phase == .writing {
      showHUD()
    }
  }

  private func dispatch(_ event: Session.Event, _ token: UUID? = nil) {
    let id = token ?? session.id
    guard session.id == id else { return }
    if case .done = event, phase == .finalizing, route != .demo {
      if sessionEngine == .offline {
        offlineStatus = "上次本地识别已完成"
      } else {
        cloud[sessionEngine] = CloudResult(date: .now, failure: nil)
      }
    }
    let effects = session.handle(event, for: id)
    if !route.isTrial {
      switch event {
      case .result
      where session.presentation != .dot && [.capturing, .draining, .finalizing].contains(phase),
        .release where phase == .draining:
        showHUD()
      default: break
      }
    }
    for effect in effects {
      switch effect {
      case .start: begin()
      case .stopCapture:
        microphone.stop()
        play(.finish)
        if route == .demo {
          pending?.cancel()
          dispatch(.audioDrained)
        } else {
          let failure: InputFailure = directAudio ? .microphone : .local
          schedule(2) { [weak self] in self?.interrupt(failure, id: id) }
        }
      case .sendFinish:
        let local = directAudio && sessionEngine == .offline
        schedule(local ? 120 : (directAudio ? Double(sessionAudio.timeout) : 13)) { [weak self] in
          self?.interrupt(local ? .offlineTimeout : .timeout, id: id)
        }
        // The network writer sends finish after the audio queue drains.
        if route == .demo {
          pending = Task { [self] in
            try? await Task.sleep(for: .milliseconds(380))
            if !Task.isCancelled { dispatch(.done, id) }
          }
        }
      case .process(let text):
        teardown()
        process(text, id: id)
      case .copyResult:
        rescue()
      case .checkTarget:
        dispatch(
          .targetValidated(
            route.isTrial
              || (!invalidated && target?.copyOnly == false && target?.stillMatches() == true)))
      case .writeOnce(let text):
        if route == .external {
          if let target {
            targetWatch?.cancel()
            pending = Task { [weak self] in
              guard let self, !Task.isCancelled, session.id == id else { return }
              let confirmed = invalidated ? false : await target.insert(text)
              dispatch(.writeAcknowledged(confirmed), id)
            }
          } else {
            dispatch(.writeAcknowledged(false))
          }
        } else if route.isTrial {
          trialText += text
          dispatch(.writeAcknowledged(true))
        } else {
          dispatch(.writeAcknowledged(false))
        }
      case .tearDown:
        targetWatch?.cancel()
        targetWatch = nil
        teardown()
        if phase == .completed {
          let empty = session.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          if !empty {
            let entry = Entry(
              id: id, date: started, app: sourceName, seconds: duration, text: session.text,
              original: original)
            if keep && retainCurrent { library.record(entry) }
            if allowReuse { recent.update(entry) }
            session.clearCompletedText()
            if headline.isEmpty { hideHUD(true) } else { feedback(headline) }
          } else if route == .demo {
            feedback("请多说几秒")
          } else if let peakLevel {
            play(.failure)
            feedback(peakLevel < 0.15 ? "输入音量过低，请检查麦克风" : "已收到声音，未识别出文字")
          } else {
            play(.failure)
            feedback("未收到麦克风音频")
          }
        } else if phase == .cancelled {
          headline = ""
          hideHUD(true)
        } else if phase == .recovery {
          play(.failure)
          if session.text.isEmpty {
            let reason = headline.isEmpty ? "听写中断，请检查设备与网络" : headline
            _ = session.handle(.escape, for: id)
            feedback(reason)
          } else {
            switch event {
            case .writeAcknowledged:
              if target?.terminal == true {
                headline = Target.safeTerminalText(session.text)
                  ? "未能粘贴到终端，请手动复制" : "终端仅自动粘贴单行文字，请手动复制"
              } else {
                headline = "未能确认写入，请检查原位置"
              }
            case .targetValidated:
              headline = "输入位置已改变，未写入"
            default: headline = "识别中断，以下为临时文字"
            }
          }
        }
        if phase != .recovery { original = nil }
        target = nil
        inlineAnchor = nil
      case .presentRecovery:
        showHUD()
        schedule(60) { [weak self] in self?.cancel(silent: true) }
      }
    }
  }
}
