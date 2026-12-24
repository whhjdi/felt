import AVFoundation
import SwiftUI

// NSOpenPanel can grey out valid .bundle packages when filtering by UTType.bundle.
@MainActor final class SpeechPluginPicker: NSObject, NSOpenSavePanelDelegate {
  static func choose(for model: Model) {
    let panel = NSOpenPanel()
    let picker = SpeechPluginPicker()
    panel.delegate = picker
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.treatsFilePackagesAsDirectories = false
    panel.prompt = model.pluginVersion == nil ? "添加" : "更新"
    panel.message = "请选择解压后的 FeltSpeech.bundle"
    guard withExtendedLifetime(picker, { panel.runModal() }) == .OK,
      let url = panel.url, url.pathExtension.lowercased() == "bundle" else { return }
    model.changePlugin(url)
  }

  func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
    if url.pathExtension.lowercased() == "bundle" { return true }
    // Keep ordinary folders navigable without accepting other file packages.
    let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
    return info?.isDirectory == true && info?.isPackage != true
  }
}

struct Preferences: View {
  @Environment(\.feltPalette) var palette
  @Bindable var model: Model
  @AppStorage("light") private var light = false
  @State private var removingPlugin = false
  @State var confirmClear = false
  @State var pendingRetention: Retention?
  @State var confirmProbe = false
  @State private var editor: ServiceEdit?

  var locked: Bool { model.busy || model.pasting || model.micCheck.active || model.probing }

  var body: some View {
    GeometryReader { geometry in
      let compact = geometry.size.height < 590
      VStack(spacing: 0) {
        header.frame(height: compact ? 70 : 86)
        ScrollView {
          VStack(alignment: .leading, spacing: compact ? 16 : 24) {
            switch model.settingsTab {
            case .voice: voice
            case .interaction: interaction
            case .privacy: privacy
            case .system: diagnostics
            case .models: models
            case .general: general
            }
          }
          .frame(maxWidth: 668)
          .padding(.horizontal, 28)
          .padding(.top, compact ? 4 : 8)
          .padding(.bottom, 36)
          .frame(maxWidth: .infinity)
        }
        .id(model.settingsTab)
      }
    }
    .sheet(item: $editor) { item in
      PolishView(model: model, edit: item)
        .modifier(FeltAppearance())
    }
    .toggleStyle(.switch).tint(palette.control)
    .onAppear { model.refresh() }
    .onChange(of: model.settingsTab) { leavePage() }
    .onDisappear { leavePage() }
  }

  private var header: some View {
    HStack {
      Text(model.settingsTab.rawValue)
        .font(.system(size: 23, weight: .semibold))
      Spacer()
      if model.settingsTab == .voice {
        Toggle("启用听写", isOn: model.dictationSwitch)
          .disabled(locked).font(.system(size: 13, weight: .medium))
          .controlSize(.small)
      }
    }
    .frame(maxWidth: 668)
    .padding(.horizontal, 28)
    .padding(.top, 24)

  }

  private func leavePage() {
    model.shortcutEdit = nil
    model.micCheck.stop()
    model.probe?.cancel()
  }

  @ViewBuilder private var general: some View {
    section("应用偏好") {
      row(
        "power", "登录时启动",
        model.login.error
          ?? (model.login.status == .requiresApproval ? "请在系统登录项中允许 Felt。" : "登录后在后台运行，不打开主窗口。")
      ) {
        if model.login.status == .requiresApproval || model.login.error != nil {
          Button("打开登录项") { model.login.openSettings() }.buttonStyle(FeltActionStyle())
        } else {
          Toggle("登录时启动", isOn: Binding(get: { model.login.enabled }, set: { model.login.set($0) }))
            .labelsHidden().disabled(model.login.updating)
        }
      }
      divider
      row("speaker.wave.2", "听写提示音", "开始、结束和失败时播放不同的短音。") {
        Toggle("听写提示音", isOn: $model.sounds).labelsHidden()
      }
      divider
      row("circle.lefthalf.filled", "浅色外观", "用于主窗口、菜单栏和审阅浮窗。录音时保持深色。") {
        Toggle("浅色外观", isOn: $light).labelsHidden()
      }
      divider
      row("sparkles", "初次使用引导", "查看基本操作与权限说明。") {
        Button("查看引导") { model.show(.welcome) }.buttonStyle(FeltActionStyle())
      }
    }
  }

  @ViewBuilder private var interaction: some View {
    section("快捷键") {
      row("keyboard", "轻按听写", shortcutNote) {
        ShortcutButtons(model: model, action: .toggle)
      }
      divider
      row("hand.tap", "按住说话", "按住至浮窗出现后说话，松开结束。按 Esc 取消。") {
        ShortcutButtons(model: model, action: .hold)
      }
      divider
      row("doc.on.clipboard", "粘贴上一句", "在其他应用的光标处粘贴，成功听写后可用 5 分钟。") {
        ShortcutButtons(model: model, action: .paste)
      }
      if model.shortcuts.usesStandaloneFn {
        divider
        row(
          "globe", "屏蔽系统 Fn 切换",
          "启用听写时自动拦截 Fn。若系统仍触发输入法或表情，可将系统「按下 Fn 键时」设为不执行任何操作。"
        ) {
          Button("打开键盘设置") {
            if let url = URL(
              string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")
            {
              NSWorkspace.shared.open(url)
            }
          }.buttonStyle(FeltActionStyle())
        }
      }
    }
    section("浮窗样式") {
      row("waveform", "显示方式", model.presentation.detail) {
        ModeSwitch(model: model)
      }
      let proof = model.presentation == .proof
      let sample = HUDContent(
        mode: model.presentation, phase: proof ? .reviewing : .capturing, text: "明天下午三点开会。",
        started: .now, destination: "示例", tapToStop: model.shortcuts.primaryAction == .toggle,
        frozen: true)
      FloatingHUD(hud: sample, cancel: {}, action: {})
        .allowsHitTesting(false).accessibilityHidden(true)
        .frame(maxWidth: .infinity).padding(.vertical, 20)
        .background(palette.track)
    }
  }

  private var service: ModelService { model.engine == .audio ? .audio : .polish }
  private var provider: PolishSettings { service == .audio ? model.audio : model.polish }

  private var outputMode: Binding<PolishMode> {
    Binding(
      get: { provider.mode },
      set: { mode in
        var next = provider
        next.mode = mode
        if !next.valid && !(mode == .original && service == .polish) {
          editor = ServiceEdit(service: service, mode: mode)
          return
        }
        model.saveService(next, for: service)
      })
  }

  @ViewBuilder private var voice: some View {
    section("语音输入") {
      row(
        "mic", "麦克风",
        !model.hasMic
          ? "允许访问后才能收音" : model.inputAvailable ? (model.device.isEmpty ? "跟随系统默认输入" : "") : "设备未连接"
      ) {
        if model.hasMic {
          InputChoice(model: model).disabled(locked)
        } else {
          Button("允许访问") { model.grantMic() }.buttonStyle(FeltActionStyle(primary: true))
        }
      }
      if model.hasMic { MicCheckRow(model: model) }
      divider
      row("waveform", "识别渠道", recognitionNote) {
        ChoiceField(
          label: "识别渠道", selection: $model.engine, values: model.availableEngines, title: { $0.title }
        )
        .disabled(locked)
      }
      if model.engine == .offline {
        divider
        row("cpu", "本地模型", model.offline.selected?.title ?? "尚未选择") {
          Button("管理模型") { model.settingsTab = .models }.buttonStyle(FeltActionStyle())
        }
      }
      divider
      row("puzzlepiece.extension", "识别插件",
          model.pluginVersion.map { "豆包输入法、微信输入法 · v\($0)" } ?? "从本机添加更多识别渠道") {
        HStack(spacing: 10) {
          if model.pluginVersion != nil {
            Button("卸载") { removingPlugin = true }.buttonStyle(.plain).foregroundStyle(.secondary)
          }
          Button(model.pluginVersion == nil ? "添加识别引擎" : "更新插件") {
            SpeechPluginPicker.choose(for: model)
          }
            .buttonStyle(FeltActionStyle())
        }
        .disabled(locked || model.localService == .checking)
        .alert("卸载识别插件？", isPresented: $removingPlugin) {
          Button("取消", role: .cancel) {}
          Button("卸载", role: .destructive) { model.changePlugin(nil) }
        } message: { Text("豆包和微信识别将从渠道列表移除。已保存的听写记录和个人词典会保留。") }
      }
    }

    section("文字输出") {
      row("sparkles", service == .audio ? "整理方式" : "文字处理", modeNote) {
        if service == .audio && !model.audio.valid {
          Button("配置语音大模型") { editor = ServiceEdit(service: .audio) }
            .buttonStyle(FeltActionStyle(primary: true)).disabled(locked)
        } else {
          ChoiceField(label: "处理方式", selection: outputMode, values: PolishMode.allCases) {
            service == .audio && $0 == .original ? "逐字转写" : $0.rawValue
          }.disabled(locked)
        }
      }
      divider
      row("text.cursor", "跨应用写入", model.hasAccess ? "" : "需要辅助功能权限，未授权时仅可在试说区听写。") {
        if model.hasAccess {
          Label("已授权", systemImage: "checkmark.circle.fill")
            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(palette.ready)
        } else {
          Button("打开系统设置") { model.openPrivacy("Accessibility") }.buttonStyle(FeltActionStyle())
        }
      }
      HStack(alignment: .firstTextBaseline, spacing: 9) {
        Image(systemName: "lock.shield").foregroundStyle(palette.muted)
        Text(model.processingSummary).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        if service != .audio || provider.valid {
          Button(service == .audio ? "配置语音大模型" : "配置文字模型") {
            editor = ServiceEdit(service: service)
          }.buttonStyle(.plain).foregroundStyle(palette.accent).fixedSize().disabled(locked)
        }
      }.font(.system(size: 12)).foregroundStyle(palette.muted)
        .padding(.horizontal, 18).padding(.vertical, 13)
        .background(palette.track.opacity(0.65))
    }
  }

  @ViewBuilder private var models: some View {
    section("模型接口") {
      serviceRow(.polish, model.polish)
      divider
      serviceRow(.audio, model.audio)
    }
    offlineSettings
  }

  private var recognitionNote: String {
    switch model.engine {
    case .offline: "在本机识别，结束录音后输出全文"
    case .audio: "由语音大模型听完录音，一次完成识别和整理"
    case .doubao, .wetype: "实时转写，使用非官方云端接口"
    }
  }

  private var modeNote: String {
    if service == .audio { return provider.valid ? provider.model : "需要支持音频输入的模型" }
    if provider.mode == .original { return "保留原文，只应用个人词典" }
    return provider.model + " · 失败时使用原文"
  }

  private func serviceRow(_ kind: ModelService, _ config: PolishSettings) -> some View {
    let active = service == kind && (kind == .audio || config.mode != .original)
    let audio = kind == .audio
    let usage = audio ? "上传录音，一次完成识别和整理" : "仅发送转写文字和提示词"
    let detail = config.valid ? config.model + " · " + (config.endpoint?.host ?? "") : usage
    return row(audio ? "waveform" : "sparkles", audio ? "语音大模型" : "文字润色", detail) {
      HStack(spacing: 12) {
        Text(config.valid ? (active ? "使用中" : "已配置") : "未配置")
          .font(.system(size: 12)).foregroundStyle(
            active && config.valid ? palette.ready : palette.muted)
        Button(config.valid ? "编辑" : "配置") { editor = ServiceEdit(service: kind) }
          .buttonStyle(FeltActionStyle()).disabled(locked)
      }
    }
  }

  private var shortcutNote: String {
    let guide = "按一次开始，再按一次结束。"
    guard model.enabled else { return guide }
    if !model.hasMic { return guide + "请先允许麦克风访问。" }
    if !model.hasAccess { return guide + "跨应用听写需要辅助功能权限。" }
    return guide
  }

  var divider: some View {
    Rectangle().fill(palette.rule).frame(height: 1).padding(.leading, 58).padding(.trailing, 18)
  }

  func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(title)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(palette.ink.opacity(0.9))
        .padding(.leading, 2)
      VStack(spacing: 0) {
        content()
      }
      .panel(radius: 15)
    }
  }

  func row<Control: View>(
    _ icon: String, _ title: String, _ detail: String,
    @ViewBuilder control: () -> Control
  ) -> some View {
    HStack(alignment: .center, spacing: 14) {
      HStack(alignment: .center, spacing: 12) {
        Image(systemName: icon).font(.system(size: 14, weight: .medium))
          .foregroundStyle(icon == "trash" ? palette.crimson : palette.accent)
          .frame(width: 28, height: 28)
          .background(
            (icon == "trash" ? palette.crimson : palette.accent).opacity(
              palette.light ? 0.075 : 0.11),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
          )
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(.system(size: 14, weight: .medium))
          if !detail.isEmpty {
            Text(detail).font(.system(size: 12.5)).foregroundStyle(palette.muted)
              .fixedSize(horizontal: false, vertical: true).lineSpacing(2)
          }
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
      control().fixedSize(horizontal: true, vertical: false)
    }.padding(.horizontal, 18).padding(.vertical, 14).frame(minHeight: 60)
  }

}

extension Engine {
  var symbol: String {
    switch self {
    case .doubao: "waveform"
    case .wetype: "bubble.left.and.bubble.right"
    case .audio: "sparkles"
    case .offline: "desktopcomputer"
    }
  }
}
