import AVFoundation
import AppKit
import Foundation

@main
struct Checks {
  @MainActor static func checkSettings(_ directory: URL) {
    // Contract runs as a separate executable, never in the installed app's defaults domain.
    precondition(Bundle.main.bundleIdentifier != "com.signcl.felt")
    let domain = "WelcomeTest-" + UUID().uuidString
    let prefs = UserDefaults(suiteName: domain)!
    defer { prefs.removePersistentDomain(forName: domain) }
    precondition(Model.initialPage(prefs) == .welcome)
    precondition(Model.initialPage(prefs) == .home)
    let library = Library(directory: directory)
    let model = Model(library: library)
    model.hasMic = true
    model.hasAccess = true
    model.enabled = true
    model.audio = PolishSettings()
    model.page = .welcome
    model.show = { [weak model] page in model?.page = page }
    for engine in [Engine.doubao, .wetype, .offline, .audio] {
      model.engine = engine
      precondition(model.enabled && model.page == .welcome)
    }
    precondition(!model.globalInput && !model.ready)
    let value = PolishSettings(mode: .natural, base: "https://audio.example.com/v1", model: "fixture")
    model.saveService(value, for: .audio)
    precondition(model.globalInput && Model(library: library).enabled)
    precondition(model.page == .welcome)
    for page in [Model.Page.home, .history, .dictionary, .settings, .welcome] {
      model.show(page)
      precondition(model.localShortcutRoute == .floating)
    }
    model.show(.trial)
    precondition(model.localShortcutRoute == .trial)
    model.show(.home)
    precondition(model.page == .home && model.engine == .audio)
    model.saveService(PolishSettings(mode: .formal, model: "another"), for: .audio)
    precondition(model.enabled && model.globalInput)
    model.enabled = false
    model.show(.trial)
    precondition(model.localShortcutRoute == .demo)
    model.show(.history)
    model.search = "保留搜索"
    model.start(model.localShortcutRoute)
    precondition(!model.busy && model.page == .history && model.search == "保留搜索")
    precondition(model.headline == "听写已关闭")
    model.show(.home)
    model.engine = .doubao
    model.saveService(value, for: .polish)
    let restored = Model(library: library)
    precondition(!restored.enabled && restored.polish == value && restored.engine == (restored.pluginVersion == nil ? .audio : .doubao))
    precondition(restored.audio.model == "another")
    print("Settings persistence, channel readiness and explicit disable passed")
  }

  static func checkShortcuts() throws {
    let fn = Shortcut([63])
    let space = Shortcut([49, 63])
    let shift = Shortcut([56, 63])
    var bindings = ShortcutSettings(legacy: "F6")
    precondition(bindings.hold == [Shortcut([97])] && bindings.primary == fn)
    precondition(bindings.update(.toggle, old: nil, new: space) == nil)
    precondition(bindings.update(.hold, old: nil, new: space) != nil)
    precondition(bindings.update(.hold, old: nil, new: shift) == nil)
    precondition(!Shortcut([49]).isValid && !Shortcut([0]).isValid && !Shortcut([56, 0]).isValid)
    let restored = try JSONDecoder().decode(
      ShortcutSettings.self, from: JSONEncoder().encode(bindings))
    precondition(restored == bindings)
    let old = #"{"toggle":[{"codes":[63]}],"hold":[]}"#
    var upgraded = try JSONDecoder().decode(ShortcutSettings.self, from: Data(old.utf8))
    let paste = ShortcutSettings.defaultPaste
    precondition(upgraded.action(for: paste) == .paste && upgraded.primaryAction == .toggle)
    precondition(upgraded.update(.toggle, old: fn, new: nil) != nil)
    precondition(upgraded.update(.paste, old: paste, new: Shortcut([55, 9])) != nil)
    precondition(upgraded.update(.paste, old: paste, new: nil) == nil)
    let unbound = try JSONDecoder().decode(
      ShortcutSettings.self, from: JSONEncoder().encode(upgraded))
    precondition(unbound.paste.isEmpty)
    let occupied = #"{"toggle":[],"hold":[{"codes":[61,9]}]}"#
    let kept = try JSONDecoder().decode(ShortcutSettings.self, from: Data(occupied.utf8))
    precondition(kept.paste.isEmpty && kept.action(for: paste) == .hold)
    let right = Shortcut([61])
    var standard = ShortcutSettings()
    precondition(!standard.usesStandaloneFn && standard.primary == right)
    precondition(standard.action(for: fn) == nil && standard.action(for: Shortcut([58])) == nil)
    precondition(standard.paste == [Shortcut([61, 9])])
    precondition(standard.holdDelay(for: right) == 0.28)
    precondition(standard.isTap(right, duration: 0.1))
    precondition(!standard.isTap(right, duration: 0.28))
    precondition(!standard.isTap(right, duration: 1.2))
    precondition(standard.update(.hold, old: nil, new: right) != nil)
    let domain = "FeltShortcutTest-" + UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    precondition(standard.update(.toggle, old: nil, new: space) == nil)
    defaults.set(try JSONEncoder().encode(standard), forKey: "shortcuts")
    precondition(ShortcutSettings.load(defaults) == standard)
    precondition(standard.update(.hold, old: right, new: nil) == nil)
    precondition(standard.holdDelay(for: right) == nil)
    precondition(standard.update(.hold, old: nil, new: right) == nil)
    var input = ShortcutGesture()
    precondition(input.update(61, down: true, time: 0) == .pending(right))
    precondition(input.update(9, down: true, time: 0.1) == .pending(paste))
    precondition(input.update(9, down: false, time: 0.2) == .released(paste, duration: 0.1))
    precondition(input.update(61, down: false, time: 0.3) == .ignored)
    precondition(input.update(63, down: true, time: 1) == .pending(fn))
    precondition(input.update(49, down: true, time: 2) == .pending(space))
    precondition(input.update(49, down: false, time: 2.25) == .released(space, duration: 0.25))
    precondition(input.update(63, down: false, time: 2.5) == .ignored)
    precondition(input.update(63, down: true, time: 3) == .pending(fn))
    input.reset()
    precondition(input.update(63, down: false, time: 3.5) == .ignored)
    precondition(Session.Presentation(saved: "脉冲") == .dot)
    precondition(Session.Presentation(saved: "行间") == .inline)
    precondition(Session.Presentation(saved: "校样") == .proof)
    print("Shortcut editing, conflicts, chords and preferences passed")
  }

  @MainActor static func checkStats() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 14))!
    let midnight = calendar.startOfDay(for: now)
    func entry(_ days: Int, _ seconds: Int, _ text: String) -> Entry {
      let date = calendar.date(byAdding: .day, value: days, to: midnight)!
      return Entry(id: UUID(), date: date, app: "Fixture", seconds: seconds, text: text)
    }
    let entries = [
      entry(-7, 10, "上周"), entry(-6, 20, "起点"), entry(-1, 10, "昨天"),
      entry(0, 2, "你好，Felt 2.0！\n"), entry(0, 18, "测试。"), entry(1, 50, "明天"),
    ]
    func stats(_ period: DictationStats.Period) -> DictationStats {
      DictationStats(entries, period: period, today: now, calendar: calendar)
    }
    let today = stats(.today)
    precondition(today.characters == 10 && today.seconds == 20 && today.charactersPerMinute == 30)
    let week = stats(.lastSevenDays)
    precondition(week.characters == 14 && week.seconds == 50 && week.charactersPerMinute == 17)
    precondition(week.hourly[0] == 14 && week.hourly.reduce(0,+) == week.characters)
    let afternoon = Entry(id: UUID(), date: now, app: "Fixture", seconds: 2, text: "下午好！")
    precondition(DictationStats([afternoon], period: .today, today: now, calendar: calendar).hourly[14] == 3)
    precondition(today.estimatedSecondsSaved == 0)
    precondition(DictationStats([afternoon], period: .today, today: now, calendar: calendar).estimatedSecondsSaved == 1)
    precondition(History(entries, query: nil, source: nil, day: now, calendar: calendar).days.first?.entries.count == 2)
    let all = stats(.all)
    precondition(all.characters == 16 && all.seconds == 60)
    let empty = DictationStats([], period: .today, today: now)
    precondition(empty.characters == 0 && empty.seconds == 0 && empty.charactersPerMinute == nil)
    let matches = History(entries, query: " FELT ", source: "Fixture", calendar: calendar)
    precondition(matches.days.first?.id == midnight && matches.days.first?.entries.count == 1)
    precondition(
      History(entries, query: "Fixture", source: nil, calendar: calendar).days.count == 5)
    let filtered = History(entries, query: nil, source: "Other")
    precondition(filtered.days.isEmpty && filtered.sources == ["Fixture"])
    print("Dictation stats and history passed")
  }

  static func checkPCM() throws {
    for rate in [44100.0, 48000, 16000] {
      let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
      let encoder = try PCMEncoder(format: format)
      let count = AVAudioFrameCount(rate / 25)
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count)!
      buffer.frameLength = count
      for i in 0..<Int(count) {
        buffer.floatChannelData![0][i] = Float(0.12 * sin(2 * Double.pi * 400 * Double(i) / rate))
      }
      var bytes = 0
      for _ in 0..<25 {
        let chunk = try encoder.convert(buffer)
        bytes += chunk.pcm.count
        precondition(chunk.pcm.count % 2 == 0 && chunk.level > 0)
      }
      print("PCM", rate, bytes)
      precondition(abs(bytes - 32000) < 128)
    }
  }
  @MainActor static func checkUtilities() async throws {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var prefs = PrivacySettings(defaults: defaults)
    precondition(prefs.rules.isEmpty && prefs.retention == .forever)
    prefs.setRule(id: "example.APP", name: "Fixture", policy: .noHistory)
    precondition(prefs.policy(for: "example.app") == .noHistory)
    prefs.setRule(id: "Example.App", name: "Fixture", policy: .blocked)
    prefs.retention = .week
    prefs.save(to: defaults)
    let saved = PrivacySettings(defaults: defaults)
    precondition(saved.retention == .week && saved.rules.count == 1)
    precondition(
      saved.policy(for: "EXAMPLE.app") == .blocked && saved.policy(for: "example.app2") == nil)
    prefs.setRule(id: "example.app", name: "Fixture", policy: nil)
    precondition(prefs.rules.isEmpty)
    let launch = NSAppleEventDescriptor(
      eventClass: kCoreEventClass, eventID: kAEOpenApplication,
      targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
      transactionID: AETransactionID(kAnyTransactionID))
    precondition(!LoginItem.launchedAtLogin(launch))
    launch.setParam(
      NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
    precondition(LoginItem.launchedAtLogin(launch))
    let check = MicCheck()
    for (levels, result) in [([Double](), "未收到音频"), ([0.01], "输入音量过低"), ([0.6, 0], "已收到声音")] {
      let (stream, sink) = AudioFeed.makeStream()
      check.observe(stream)
      for level in levels { sink.yield(Packet(pcm: Data(), level: level)) }
      sink.finish()
      for _ in 0..<100 {
        if !check.active { break }
        try await Task.sleep(for: .milliseconds(5))
      }
      precondition(check.result?.contains(result) == true && !check.active && check.level == 0)
    }
    let (stream, sink) = AudioFeed.makeStream()
    check.observe(stream)
    check.stop("已断开")
    sink.finish()
    await Task.yield()
    precondition(check.result == "已断开" && !check.active)
    print("Privacy, login event and synthetic microphone diagnostics passed")
  }

  @MainActor static func main() async throws {
    try await checkUtilities()
    for mode in Session.Presentation.allCases {
      var floating = Model.Route.floating.makeSession(mode)
      let floatingID = floating.id
      for event in [Session.Event.press, .result([Segment(text: "示例", final: true)]),
                    .release, .audioDrained, .done, .processed("示例。")] {
        let effects = floating.handle(event, for: floatingID)
        precondition(!effects.contains(.checkTarget) && !effects.contains(.copyResult))
      }
      precondition(floating.phase == .reviewing && floating.copyOnly)
      precondition(floating.handle(.approve, for: floatingID) == [.copyResult])
      precondition(!Model.Route.trial.makeSession(mode).copyOnly)
      precondition(!Model.Route.external.makeSession(mode).copyOnly)

      var session = Session(mode)
      let id = session.id
      let events: [Session.Event] = [
        .press, .result([Segment(text: "示例", final: true)]), .requireCopy, .release,
        .audioDrained, .done, .processed("示例。"),
      ]
      for event in events {
        let effects = session.handle(event, for: id)
        precondition(!effects.contains(.checkTarget) && !effects.contains(.copyResult))
      }
      precondition(session.phase == .reviewing && session.text == "示例。")
      precondition(session.handle(.targetValidated(true), for: id).isEmpty)
      precondition(session.handle(.approve, for: id) == [.copyResult])
      precondition(session.handle(.escape, for: id) == [.tearDown])
      precondition(session.text.isEmpty && session.handle(.approve, for: id).isEmpty)

      var moved = Session(mode)
      let movedID = moved.id
      for event in [Session.Event.press, .result([Segment(text: "示例", final: true)]),
                    .release, .audioDrained, .done, .requireCopy, .processed("示例。")] {
        _ = moved.handle(event, for: movedID)
      }
      precondition(moved.phase == .reviewing && moved.copyOnly)
      precondition(moved.handle(.approve, for: movedID) == [.copyResult])
    }
    print("Manual copy without an input field passed")
    let cursor = CFRange(location: 2, length: 1)
    precondition(Target.confirmsWrite(before: "🎙旧", after: "🎙新", range: cursor, text: "新"))
    precondition(!Target.confirmsWrite(before: "🎙旧", after: "🎙旧", range: cursor, text: "新"))
    precondition(!Target.confirmsWrite(before: "🎙旧", after: "新🎙旧", range: cursor, text: "新"))
    precondition(Target.confirmsWrite(before: "", after: "你好", range: nil, text: "你好"))
    precondition(!Target.confirmsWrite(before: "已有", after: "已有。", range: nil, text: "已有"))
    let empty = CFRange(location: 0, length: 0)
    precondition(Target.isEditor(role: "AXGroup", editable: nil, enabled: true, range: empty, writable: true))
    precondition(!Target.isEditor(role: "AXGroup", editable: nil, enabled: true, range: empty, writable: false))
    precondition(!Target.isEditor(role: "AXGroup", editable: nil, enabled: true, range: nil, writable: true))
    precondition(!Target.isEditor(role: "AXTextArea", editable: false, enabled: true, range: empty, writable: true))
    precondition(!Target.isEditor(role: "AXTextField", editable: true, enabled: false, range: empty, writable: true))
    precondition(Target.isEditor(role: "AXTextArea", editable: nil, enabled: true, range: nil, writable: false))
    precondition(Target.terminalInput(classes: ["xterm-helper-textarea"], labels: []))
    for label in ["终端输入", "Terminal input", "终端 1，zsh", "Terminal 2, bash\nHelp", "Terminal 7"] {
      precondition(Target.terminalInput(classes: [], labels: [label]))
    }
    for label in ["Terminal.swift", "终端设置", "Terminal 2 notes", "Editor content", ""] {
      precondition(!Target.terminalInput(classes: ["inputarea"], labels: [label]))
    }
    precondition(Target.safeTerminalText("现在是 6:30。"))
    for text in ["one\ntwo", "one\r", "one\t", "\u{1b}"] {
      precondition(!Target.safeTerminalText(text))
    }
    let moved = CFRange(location: 4, length: 0)
    precondition(
      Target.confirmsInsertion(from: empty, to: moved, text: "一二三四") { span in
        span.location == 0 && span.length == 4 ? "一二三四" : nil
      })
    precondition(!Target.confirmsInsertion(from: empty, to: empty, text: "一二三四") { _ in "一二三四" })
    precondition(!Target.confirmsInsertion(from: empty, to: moved, text: "一二三四") { _ in "其他内容" })
    precondition(!Target.confirmsInsertion(from: empty, to: moved, text: "一二三四") { _ in nil })
    precondition(
      Target.confirmsInsertion(from: cursor, to: moved, text: "🎙") { span in
        span.location == 2 && span.length == 2 ? "🎙" : nil
      })
    print("Write confirmation passed")
    let area = CGRect(x: -900, y: 30, width: 900, height: 600)
    let hud = CGSize(width: 200, height: 38)
    func origin(_ rect: CGRect) -> CGPoint? {
      Target.inlineOrigin(anchor: rect, size: hud, area: area)
    }
    precondition(origin(CGRect(x: -400, y: 200, width: 0, height: 18)) == CGPoint(x: -400, y: 154))
    precondition(origin(CGRect(x: -100, y: 35, width: 90, height: 50)) == CGPoint(x: -206, y: 93))
    precondition(origin(area) == nil)
    precondition(origin(CGRect(x: 10, y: 40, width: 80, height: 40)) == nil)
    print("Inline placement passed")
    try checkShortcuts()
    checkStats()
    try checkPCM()
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    checkSettings(directory.appendingPathComponent("Settings"))
    let library = Library(directory: directory)
    precondition(SettingsTab.allCases.filter { $0.matches(" 润色 ") } == [.voice, .models])
    precondition(SettingsTab.allCases.filter { $0.matches("whisper") } == [.models])
    precondition(SettingsTab.allCases.filter { $0.matches("麦克风") } == [.voice, .system])
    let proposed = try library.validatedTerm(from: " 艾欧艾斯 ", to: " iOS ")
    precondition([proposed].replacing(in: "升级艾欧艾斯") == "升级iOS")
    precondition(library.terms.isEmpty && Library(directory: directory).terms.isEmpty)
    let word = Term("a.", "$1")
    precondition((try? library.saveTerm(from: word.from, to: word.to)) == true)
    precondition((try? library.saveTerm(from: " a ", to: "A")) == true)
    let termID = library.terms[0].id
    precondition((try? library.saveTerm(from: "a", to: "a.", editing: termID)) == true)
    precondition((try? library.saveTerm(from: word.from, to: "B", editing: termID)) == nil)
    precondition((try? library.saveTerm(from: " a", to: "C")) == nil)
    precondition((try? library.saveTerm(from: "x", to: " x ")) == nil)
    precondition((try? library.saveTerm(from: String(repeating: "词", count: 49), to: "C")) == nil)
    precondition((try? library.saveTerm(from: "D", to: String(repeating: "字", count: 61))) == nil)
    precondition((try? library.saveTerm(from: "D", to: "E", editing: UUID())) == nil)
    precondition(Library(directory: directory).terms.first?.id == termID)
    precondition(library.terms.replacing(in: "a. a ab") == "$1 a. a.b")
    let entry = Entry(id: UUID(), date: .now, app: "Fixture", seconds: 1, text: "测试")
    library.record(entry)
    let loaded = Library(directory: directory)
    precondition(loaded.entries.first?.id == entry.id && loaded.terms.count == 2)
    precondition(loaded.delete(entry.id))
    precondition(loaded.entries.isEmpty)
    precondition(DictationStats(loaded.entries, period: .today, today: entry.date).characters == 0)
    loaded.restore(entry)
    precondition(loaded.entries.count == 1)
    precondition(DictationStats(loaded.entries, period: .today, today: entry.date).characters == 2)
    let expired = Retention.week.cutoff(at: entry.date)!.addingTimeInterval(-1)
    let draft = Entry(
      id: UUID(), date: expired, app: "Fixture", seconds: 10, text: "未写入", draftReason: "中断")
    precondition(loaded.record(draft))
    let restored = Library(directory: directory)
    precondition(restored.all.count == 2 && restored.all.first?.draftReason == "中断")
    precondition(restored.entries.count == 1 && restored.entries.first?.id == entry.id)
    restored.prune(.forever, at: entry.date)
    precondition(restored.all.count == 2)
    restored.prune(.week, at: entry.date)
    let pruned = Library(directory: directory)
    precondition(
      pruned.all.count == 1 && pruned.all.first?.id == entry.id && pruned.terms.count == 2)
    print("Library, draft exclusion and retention passed")

    let child = Process()
    child.executableURL = URL(fileURLWithPath: CommandLine.arguments[1])
    let output = Pipe()
    child.standardOutput = output
    try child.run()
    defer { if child.isRunning { child.terminate() } }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    let port = UInt16(
      String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))!
    let endpoint = Endpoint(port: port, token: String(repeating: "X", count: 64))
    let client = SpeechClient()
    var state = Session(.dot)
    let id = state.id
    _ = state.handle(.press, for: id)
    _ = state.handle(.release, for: id)
    let (feed, sink) = AudioFeed.makeStream()
    try client.open(
      endpoint, engine: .doubao, id: id, feed: feed, level: { _ in },
      failure: { _ in preconditionFailure("unexpected failure") },
      event: { frame in
        _ = state.handle(frame, for: id)
      })
    for i in 0..<10 { sink.yield(Packet(pcm: Data(repeating: UInt8(i), count: 1280), level: 0)) }
    sink.finish()
    for _ in 0..<100 {
      if state.phase == .processing { break }
      try await Task.sleep(for: .milliseconds(30))
    }
    client.close()
    precondition(state.phase == .processing && state.text == "明天 3 点")
    print("WebSocket frames, PCM order, revision and done passed")

    var config = PolishSettings()
    config.base = "http://example.org/v1"
    precondition(config.endpoint == nil)
    config.base = "https://user:pass@example.org/v1"
    precondition(config.endpoint == nil)
    let unchanged = try await PolishClient(settings: config).rewrite(state.text)
    precondition(unchanged == state.text)
    config.base = "http://127.0.0.1:\(port)/v1"
    config.model = "model-a"
    config.mode = .custom
    precondition(!config.valid)
    config.custom = "测试指令"
    precondition(config.prompt.contains(config.custom))
    let ai = PolishClient(settings: config, key: "fixture")
    let models = try await ai.models()
    precondition(models == ["model-a", "model-b"])
    let rewritten = try await ai.rewrite(state.text)
    precondition(rewritten == "明天三点。")
    var cancelled = state
    _ = cancelled.handle(.escape, for: id)
    precondition(cancelled.handle(.processed(rewritten), for: id).isEmpty && cancelled.text.isEmpty)
    precondition(state.handle(.processed(rewritten), for: id) == [.checkTarget])
    precondition(state.handle(.processed("迟到的结果"), for: id).isEmpty)
    precondition(state.handle(.targetValidated(true), for: id) == [.writeOnce(rewritten)])
    var saved = entry
    saved.original = "原文搜索"
    let copy = try JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(saved))
    precondition(History([copy], query: "原文", source: nil).days.count == 1)
    for invalid in [
      #"{"choices":[{"message":{"content":" "}}]}"#,
      #"{"choices":[{"message":{"content":"不完整"},"finish_reason":"length"}]}"#,
      #"{"choices":[]}"#,
    ] {
      precondition((try? PolishClient.parse(Data(invalid.utf8))) == nil)
    }
    do {
      _ = try await PolishClient(settings: config).models()
      preconditionFailure("expected auth error")
    } catch PolishError.auth {}
    var audioConfig = config
    audioConfig.model = "audio"
    let audioClient = PolishClient(settings: audioConfig, key: "fixture", service: .audio)
    var clip = DirectAudio()
    try clip.append(Packet(pcm: Data([1, 2]), level: 0.1))
    try clip.append(Packet(pcm: Data([3, 4]), level: 0.2))
    precondition((try? DirectAudio.wav(Data())) == nil)
    precondition((try? DirectAudio.wav(Data([1]))) == nil)
    let direct = try await audioClient.transcribe(clip.pcm)
    precondition(direct == "直出结果")
    let silent = try await audioClient.transcribe(Data(repeating: 0, count: 12800))
    precondition(silent.isEmpty)
    do {
      _ = try await ai.transcribe(clip.pcm)
      preconditionFailure("text service accepted audio")
    } catch PolishError.settings {}
    print("Audio direct: PCM order, WAV format, multimodal prompt, silence and service isolation passed")

    config.model = "redirect"
    do {
      _ = try await PolishClient(settings: config, key: "fixture").rewrite("明天 3 点")
      preconditionFailure("redirect was accepted")
    } catch PolishError.service {}
    config.model = "slow"
    config.timeout = 1
    do {
      _ = try await PolishClient(settings: config, key: "fixture").rewrite("明天 3 点")
      preconditionFailure("timeout missing")
    } catch let error as URLError where error.code == .timedOut {}
    print("AI model list, rewrite, history, cancellation, response validation and timeout passed")

    try await endpoint.testChannel(.wetype)
    do {
      _ = try Reply(type: "error", segments: nil).event()
      preconditionFailure("expected cloud failure")
    } catch InputFailure.cloud {}
    print("Synthetic silence and channel error reporting passed")

    let style = PolishSettings(mode: .natural, model: "text", usesKey: true)
    for engine in [Engine.offline, .doubao, .wetype] {
      precondition(engine.textProcessing(style) == style)
      precondition(engine.textProcessing(PolishSettings()).mode == .original)
    }
    precondition(Engine.audio.textProcessing(style).mode == .original)
    let modelFixtures = directory.appendingPathComponent("Models")
    func fixture(_ family: String, _ paths: [String]) throws -> URL {
      let root = modelFixtures.appendingPathComponent(family)
      for path in paths {
        let file = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([0]).write(to: file)
      }
      return root
    }
    let sense = try fixture("sense", ["model.int8.onnx", "tokens.txt"])
    let whisper = try fixture("whisper", ["base-encoder.int8.onnx", "base-decoder.onnx", "base-tokens.txt"])
    let qwen = try fixture("qwen", ["conv_frontend.onnx", "encoder.onnx", "decoder.int8.onnx", "tokenizer/vocab.json"])
    precondition(OfflineModel(sense)?.family == .sense)
    precondition(OfflineModel(whisper)?.family == .whisper)
    precondition(OfflineModel(qwen)?.family == .qwen)
    let suite = UUID().uuidString
    let prefs = UserDefaults(suiteName: suite)!
    defer { prefs.removePersistentDomain(forName: suite) }
    let catalog = OfflineLibrary(defaults: prefs)
    precondition(catalog.add(sense) && catalog.add(whisper) && catalog.add(qwen))
    precondition(OfflineLibrary(defaults: prefs).selected?.family == .qwen)
    try FileManager.default.removeItem(at: qwen)
    catalog.refresh()
    precondition(catalog.selected == nil)
    let worker = URL(fileURLWithPath: CommandLine.arguments[2]).appendingPathComponent("Helpers/felt-asr")
    precondition(FileManager.default.isExecutableFile(atPath: worker.path))
    if let path = ProcessInfo.processInfo.environment["FELT_ASR_TEST_MODEL"] {
      let model = OfflineModel(URL(fileURLWithPath: path))!
      let asr = OfflineASR(model: model, language: .auto, executable: worker)
      let runtime = OfflineRuntime(idle: .milliseconds(200))
      runtime.prepare(asr)
      let worker = try runtime.acquire(asr)
      defer { runtime.unload() }
      let empty = try await worker.finish()
      precondition(empty.isEmpty)
      if let sample = ProcessInfo.processInfo.environment["FELT_ASR_TEST_PCM"] {
        let pcm = try Data(contentsOf: URL(fileURLWithPath: sample))
        let text = try await worker.finish(pcm)
        precondition(!text.isEmpty)
        runtime.release(worker)
        let reused = try runtime.acquire(asr)
        precondition(reused === worker)
        reused.append(pcm.prefix(32000))
        let again = try await reused.finish(Data(pcm.dropFirst(32000)))
        precondition(text == again)
        let cleared = try await reused.finish()
        precondition(cleared.isEmpty)
        if pcm.count <= 192_000 {
          // Cross the 24-second window with unrelated packet boundaries.
          var long = Data()
          while long.count <= 25 * 32_000 { long.append(pcm) }
          let expected = try await reused.finish(long)
          for offset in stride(from: 0, to: long.count, by: 32_000) {
            reused.append(long.subdata(in: offset..<min(long.count, offset + 32_000)))
          }
          let segmented = try await reused.finish()
          precondition(segmented == expected)
        }
        runtime.release(reused)
        let changed = OfflineASR(model: model, language: .zh, executable: asr.executable)
        let replacement = try runtime.acquire(changed)
        precondition(replacement !== reused)
        replacement.append(pcm)
        replacement.stop()
        do {
          _ = try await replacement.finish()
          preconditionFailure("interrupted recognition must not yield a transcript")
        } catch {}
        let fresh = try runtime.acquire(asr)
        let recovered = try await fresh.finish(pcm)
        precondition(recovered == text)
        runtime.release(fresh)
        try await Task.sleep(for: .milliseconds(550))
        precondition(!fresh.running && !worker.running)
        print("Bundled local ASR reuse, segmentation, language change, cancellation and idle expiry passed")
      }
    }
    print("Offline model discovery, persistence and text processing routes passed")

    let service = Process()
    let stdin = Pipe()
    let ready = Pipe()
    let contents = URL(fileURLWithPath: CommandLine.arguments[2])
    let helpers = try FileManager.default.contentsOfDirectory(atPath: contents.appendingPathComponent("Helpers").path)
    precondition(helpers == ["felt-asr"])
    guard CommandLine.arguments.count > 3, !CommandLine.arguments[3].isEmpty else { return }
    let plugin = URL(fileURLWithPath: CommandLine.arguments[3]).appendingPathComponent("Contents")
    service.executableURL = plugin.appendingPathComponent("MacOS/FeltSpeech")
    service.arguments = [plugin.appendingPathComponent("Resources/engine.yaml").path]
    service.standardInput = stdin
    service.standardOutput = ready
    service.environment = ["FELT_DEVICE_DIR": directory.path]
    try service.run()
    defer { if service.isRunning { service.terminate() } }
    let embedded = try JSONDecoder().decode(
      Endpoint.self, from: ready.fileHandleForReading.readDataToEndOfFile())
    try await embedded.check()
    var request = try embedded.request("healthz")
    request.setValue(nil, forHTTPHeaderField: "Authorization")
    let (_, response) = try await URLSession.shared.data(for: request)
    precondition((response as? HTTPURLResponse)?.statusCode == 401)
    let socket = URLSession.shared.webSocketTask(
      with: try embedded.request("v1/ws/doubao", socket: true))
    socket.resume()
    // Invalid first frame exits before any provider can be contacted.
    try await socket.send(.string(#"{"type":"finish"}"#))
    let msg = try await socket.receive()
    guard case .string(let line) = msg, line.contains("error") else {
      throw URLError(.cannotParseResponse)
    }
    socket.cancel(with: .normalClosure, reason: nil)
    try stdin.fileHandleForWriting.close()
    for _ in 0..<50 {
      if !service.isRunning { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    precondition(!service.isRunning)
    print("Helper health, 401, local WebSocket and EOF shutdown passed")
  }
}
