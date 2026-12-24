import SwiftUI

struct Welcome: View {
  @Environment(\.feltPalette) private var palette
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var setup = false
  @State private var editor: ServiceEdit?
  @Bindable var model: Model

  var body: some View {
    GeometryReader { proxy in
      let compact = proxy.size.height < 600 || proxy.size.width < 830
      HStack(spacing: 0) {
        illustration
          .frame(width: proxy.size.width * 0.41)
        VStack(alignment: .leading, spacing: 0) {
          HStack(spacing: 6) {
            ForEach(0..<2, id: \.self) { step in
              let current = step == (setup ? 1 : 0)
              Capsule().fill(current ? palette.accent : palette.muted.opacity(0.4))
                .frame(width: current ? 24 : 7, height: 6)
            }
            Spacer()
            if !setup {
              Button("跳过") { model.show(.home) }
                .buttonStyle(QuietButton()).foregroundStyle(palette.muted)
            }
          }
          .frame(height: 20)
          .padding(.top, compact ? 30 : 48)
          Spacer(minLength: compact ? 8 : 16)
          VStack(alignment: .leading, spacing: compact ? 10 : 14) {
            Text(setup ? "准备好听写" : "欢迎使用 Felt")
              .font(.system(size: compact ? 28 : 34, weight: .bold))
            Text(setup ? setupNote : "把光标放在想输入的位置，说完就能写入。")
              .font(.system(size: 14)).foregroundStyle(palette.muted)
              .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
          }
          .padding(.bottom, compact ? 8 : 20)
          VStack(spacing: 0) {
            if setup {
              setupControls
                .disabled(model.busy || model.probing || model.pasting || model.micCheck.active)
            } else {
              shortcut(.toggle, "hand.tap", "按一次开始，再按一次结束")
              Divider()
              shortcut(.hold, "mic", "浮窗出现后说话，松开结束")
              Divider()
              shortcut(.paste, "doc.on.clipboard", "在其他应用中粘贴最近的定稿")
            }
          }
          .frame(height: setup ? (compact ? 276 : 326) : (compact ? 202 : 236))
          Spacer(minLength: compact ? 8 : 16)
          HStack(spacing: 18) {
            if setup {
              Button("上一步") { setup = false }
            } else if !model.enabled || model.channelConfigured {
              Button(model.enabled ? "进入试说区" : "体验离线演示") { model.show(.trial) }
            }
            Spacer(minLength: 0)
            Button {
              if setup { model.show(.home) } else { setup = true }
            } label: {
              HStack(spacing: 9) {
                Text(setup ? "进入首页" : "下一步")
                Image(systemName: "arrow.right").fontWeight(.semibold)
              }
              .font(.system(size: 14, weight: .semibold)).padding(.horizontal, 21)
              .frame(height: 40).foregroundStyle(.white)
              .background(palette.action, in: RoundedRectangle(cornerRadius: 11))
            }
            .keyboardShortcut(.defaultAction)
          }
          .buttonStyle(QuietButton())
          .foregroundStyle(palette.accent)
          .padding(.bottom, compact ? 32 : 50)
        }
        .frame(maxWidth: 450)
        .padding(.horizontal, compact ? 32 : 48)
        .frame(maxWidth: .infinity)
        .background(palette.surface)
      }
      .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: setup)
    }
    .sheet(item: $editor) { item in
      PolishView(model: model, edit: item).modifier(FeltAppearance())
    }
  }

  private var setupNote: String {
    if model.ready { return "已开启全局听写，进入首页后就可以开始使用。" }
    return "在这里完成配置，也可以稍后再设置。"
  }

  private var status: String {
    if !model.hasMic { return "需要先允许麦克风访问" }
    if !model.channelConfigured { return "请先配置识别渠道" }
    if !model.inputAvailable { return "请连接麦克风" }
    if !model.hasAccess { return "仅限试说区，授权后可跨应用输入" }
    return model.enabled ? model.indicator : "开启后即可使用快捷键听写"
  }

  @ViewBuilder private var setupControls: some View {
    guideRow("mic", "麦克风", model.hasMic ? (model.inputAvailable ? "已授权" : "设备未连接") : "用于录制你说的话") {
      if model.hasMic {
        InputChoice(model: model, compact: true)
      } else {
        Button("允许访问") { model.grantMic() }.buttonStyle(FeltActionStyle())
      }
    }
    Divider()
    guideRow("text.cursor", "辅助功能", "跨应用写入时需要") {
      permission(model.hasAccess, "打开系统设置") { model.openPrivacy("Accessibility") }
    }
    Divider()
    VStack(spacing: 9) {
      guideRow("waveform", "识别渠道", channelNote) {
        ChoiceField(label: "识别渠道", selection: $model.engine,
                    values: model.availableEngines, width: 142, title: { $0.title })
      }
      HStack(spacing: 15) {
        if model.engine == .offline {
          if model.offline.models.isEmpty {
            Button("添加模型目录…") { model.chooseOfflineDirectory() }
          } else {
            Menu("选择本地模型") {
              ForEach(model.offline.models, id: \.id) { option in
                Button(option.title) {
                  model.offline.select(option.id)
                  model.offlineStatus = nil
                }
              }
              Divider()
              Button("添加模型目录…") { model.chooseOfflineDirectory() }
            }.menuStyle(.borderlessButton).fixedSize()
          }
        } else if model.engine == .audio {
          Button(model.audio.valid ? "编辑模型…" : "配置语音大模型…") {
            editor = ServiceEdit(service: .audio)
          }
        }
        if model.pluginVersion == nil {
          Button("添加识别插件…") { SpeechPluginPicker.choose(for: model) }
        }
        Spacer(minLength: 0)
      }
      .padding(.leading, 36).font(.system(size: 12.5, weight: .medium))
      .buttonStyle(.plain).foregroundStyle(palette.accent)
    }
    .padding(.vertical, 9)
    Divider()
    guideRow("waveform.circle", "启用听写", status) {
      Toggle("启用听写", isOn: model.dictationSwitch)
        .labelsHidden().toggleStyle(.switch).controlSize(.small)
        .disabled(!model.enabled && (!model.hasMic || !model.channelConfigured || !model.inputAvailable))
    }
  }

  private var channelNote: String {
    switch model.engine {
    case .offline: model.offline.selected?.title ?? "选择解压后的模型目录"
    case .audio: model.audio.valid ? model.audio.model : "需要支持音频输入的模型"
    case .doubao, .wetype: "录音将发送给云端识别服务"
    }
  }

  private func shortcut(_ action: ShortcutAction, _ icon: String, _ detail: String) -> some View {
    guideRow(icon, action.title, detail) {
      if let key = model.shortcuts[action].first {
        HStack(spacing: 4) {
          ForEach(key.parts, id: \.self) { Keycap(text: $0) }
        }.fixedSize()
      } else {
        Text("未设置").foregroundStyle(palette.muted)
      }
    }
  }

  private func guideRow<Control: View>(
    _ icon: String, _ title: String, _ detail: String, @ViewBuilder control: () -> Control
  ) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.system(size: 18, weight: .medium))
        .foregroundStyle(palette.accent).frame(width: 24)
      VStack(alignment: .leading, spacing: 5) {
        Text(title).font(.system(size: 14, weight: .semibold))
        Text(detail).font(.system(size: 12.5)).foregroundStyle(palette.muted)
          .lineLimit(2).fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
      control()
    }.frame(maxHeight: .infinity)
  }

  private var checkmark: some View {
    Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.ready)
      .font(.system(size: 18)).accessibilityLabel("已就绪")
  }

  @ViewBuilder private func permission(_ granted: Bool, _ label: String, action: @escaping () -> Void) -> some View {
    if granted { checkmark }
    else { Button(label, action: action).buttonStyle(FeltActionStyle()) }
  }

  private var illustration: some View {
    ZStack {
      palette.sidebar
      RadialGradient(colors: [palette.control.opacity(0.23), .clear],
                     center: .center, startRadius: 10, endRadius: 250)
      Canvas { context, size in
        for i in -24...24 {
          let x = size.width / 2 + CGFloat(i) * 10
          let t = Double(abs(i))
          let span = 6 + 108 * exp(-pow((t - 10) / 5, 2)) * (0.65 + 0.35 * cos(t * 1.38))
          let bar = CGRect(x: x - 2, y: (size.height - span) / 2, width: 4, height: span)
          context.fill(Path(roundedRect: bar, cornerRadius: 2), with: .color(palette.accent.opacity(0.55)))
        }
      }
      .accessibilityHidden(true)
      let face = RoundedRectangle(cornerRadius: 28, style: .continuous)
      ZStack {
        face.fill(Color(rgb: 0x124A9F)).offset(y: 8)
          .shadow(color: .black.opacity(0.26), radius: 16, y: 14)
        face.fill(LinearGradient(colors: [Color(rgb: 0x509AFF), Color(rgb: 0x1B66DC)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
        face.strokeBorder(.white.opacity(0.32), lineWidth: 1.5)
        if setup {
          Image(systemName: "mic.fill").font(.system(size: 54, weight: .medium))
        } else {
          Text(model.shortcuts.primary == ShortcutSettings.defaultKey ? "⌥" : model.shortcuts.primary.label)
            .font(.system(size: 64, weight: .medium, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.2).padding(14)
        }
      }
      .frame(width: 128, height: 128).foregroundStyle(.white)
      .rotationEffect(.degrees(setup || reduceMotion ? 0 : -9))
      .accessibilityHidden(true)
      VStack(spacing: 0) {
        Wordmark().padding(.top, 64)
        Spacer()
        Text(setup ? "权限可随时在系统设置中调整" :
              (model.shortcuts.primary == ShortcutSettings.defaultKey ? "键盘右侧的 Option 键" : "可在设置中自定义快捷键"))
          .font(.system(size: 13, weight: .medium)).foregroundStyle(palette.muted)
          .padding(.bottom, 58)
      }
    }.clipped()
  }
}
