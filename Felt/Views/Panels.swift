import SwiftUI

struct Trial: View {
  @Environment(\.feltPalette) private var palette
  @Bindable var model: Model
  @State private var touching = false
  @State private var preview = false
  private var active: Bool { model.busy && model.route.isTrial }
  private var tapping: Bool {
    (active ? model.activation : model.shortcuts.primaryAction) == .toggle
  }
  private var modeLabel: String {
    model.enabled ? model.engine.title : "离线演示"
  }

  var body: some View {
    GeometryReader { geometry in
      let compact = geometry.size.height < 590
      VStack(spacing: 0) {
        HStack {
          Text("试说区").font(.system(size: 23, weight: .semibold))
          Spacer()
          Button {
            model.settings(.voice)
          } label: {
            Label(model.enabled ? "听写设置" : "配置听写", systemImage: "slider.horizontal.3")
          }.buttonStyle(FeltActionStyle()).disabled(model.busy)
        }
        .padding(.top, 24)
        .frame(height: compact ? 72 : 86)

        VStack(spacing: 0) {
          if preview && !active {
            ModePreview(mode: model.presentation, tapToStop: tapping)
              .id(model.presentation)
          } else {
            canvas
          }
          Rectangle().fill(palette.rule).frame(height: 1)
          if preview && !active {
            HStack {
              Label("示例不使用麦克风，也不保存记录", systemImage: "mic.slash")
                .foregroundStyle(palette.muted).font(.system(size: 12))
              Spacer()
              Button("返回试说") { preview = false }.buttonStyle(FeltActionStyle(primary: true))
            }.padding(.horizontal, 18).frame(height: 60)
          } else {
            controlFooter
          }
        }
        .panel(radius: 17, highlighted: active)
        .padding(.top, 6)

        HStack {
          Text("浮窗样式").font(.system(size: 14, weight: .semibold))
          Spacer()
          Button {
            preview.toggle()
          } label: {
            Label(preview ? "关闭示例" : "浮窗示例", systemImage: preview ? "eye.slash" : "eye")
              .font(.system(size: 12.5, weight: .medium))
              .foregroundStyle(palette.accent).padding(.horizontal, 6).frame(height: 26)
          }.buttonStyle(QuietButton()).disabled(model.busy)
        }.padding(.top, compact ? 10 : 18).padding(.bottom, 8)
        HStack(spacing: 10) {
          ForEach(Session.Presentation.allCases, id: \.self) { mode in
            styleChoice(mode, compact: compact)
          }
        }.disabled(model.busy)
      }
      .frame(maxWidth: 740, maxHeight: 780)
      .padding(.horizontal, 28).padding(.bottom, compact ? 18 : 28)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .onChange(of: model.phase, initial: true) { if active { preview = false } }
    }
  }

  private func styleChoice(_ mode: Session.Presentation, compact: Bool) -> some View {
    let selected = model.presentation == mode
    let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
    return Button {
      model.presentation = mode
      preview = true
    } label: {
      VStack(spacing: compact ? 6 : 10) {
        HStack(spacing: 7) {
          FeltGlyph().frame(width: 12, height: 11)
            .foregroundStyle(FeltPalette.recordingMark)
            .frame(width: 19, height: 19)
          if mode == .dot {
            Text("00:03").font(.system(size: 10, weight: .semibold, design: .rounded))
              .foregroundStyle(.white)
          }
          if mode != .dot {
            VStack(alignment: .leading, spacing: 3) {
              Capsule().frame(width: 28, height: 2)
              Capsule().frame(width: 18, height: 2)
            }.foregroundStyle(.white.opacity(0.8))
          }
          if mode == .proof {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white)
              .font(.system(size: 12))
          }
        }.padding(.leading, 4).padding(.trailing, 9).frame(height: 27)
          .background(FeltPalette.recorder, in: RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.13)))
          .accessibilityHidden(true)
        Text(mode.rawValue).font(.system(size: 13, weight: selected ? .semibold : .medium))
          .foregroundStyle(selected ? palette.accent : palette.ink)
      }
      .frame(maxWidth: .infinity).frame(height: compact ? 75 : 91)
      .background(selected ? palette.accent.opacity(0.075) : palette.card, in: shape)
      .overlay(
        shape.strokeBorder(
          selected ? palette.accent.opacity(0.85) : palette.rule, lineWidth: selected ? 1.5 : 1)
      )
      .overlay(alignment: .topTrailing) {
        if selected {
          Image(systemName: "checkmark.circle.fill").font(.system(size: 13))
            .foregroundStyle(palette.accent).padding(8)
        }
      }
      .contentShape(shape)
    }.buttonStyle(QuietButton()).help(mode.detail)
      .accessibilityHint(mode.detail).accessibilityAddTraits(selected ? .isSelected : [])
  }

  private var canvas: some View {
    VStack(spacing: 0) {
      HStack(spacing: 6) {
        TallyDot(
          color: active ? palette.crimson : palette.accent,
          pulse: active && model.phase == .capturing)
        Text(modeLabel).font(.system(size: 12.5, weight: .medium))
        if model.enabled {
          Text("·")
          Text(model.currentInput).lineLimit(1).truncationMode(.middle)
        }
        Spacer()
        if !model.trialText.isEmpty {
          Button {
            model.copy(model.trialText)
          } label: {
            Label("复制", systemImage: "doc.on.doc").padding(.horizontal, 6).frame(height: 28)
          }.help("复制全部试说文字")
          Button {
            model.trialText = ""
          } label: {
            Image(systemName: "trash").frame(width: 28, height: 28)
          }.help("清空试说文字").accessibilityLabel("清空").disabled(model.busy)
        }
      }
      .buttonStyle(QuietButton()).font(.system(size: 12)).foregroundStyle(palette.muted)
      .padding(.horizontal, 18).frame(height: 46)

      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            if model.trialText.isEmpty && !active {
              VStack(spacing: 10) {
                TrialWave().frame(maxWidth: 354).frame(height: 76)
                Text(model.enabled ? "试着说一句话" : "体验一次听写")
                  .font(.system(size: 21, weight: .semibold))
                Text(model.enabled ? model.processingSummary : "离线演示使用示例文字，不会打开麦克风。")
                  .font(.system(size: 13)).foregroundStyle(palette.muted)
                  .multilineTextAlignment(.center).lineSpacing(3).frame(maxWidth: 410)
              }
              .fixedSize(horizontal: false, vertical: true)
              .frame(maxWidth: .infinity).padding(.bottom, 22)
              .containerRelativeFrame(.vertical) { height, _ in max(204, height) }
            } else {
              if !model.trialText.isEmpty {
                Text(model.trialText).textSelection(.enabled).font(.system(size: 16))
                  .lineSpacing(7).frame(maxWidth: .infinity, alignment: .leading)
              }
              if active {
                Overlay(model: model)
                  .shadow(color: .black.opacity(palette.light ? 0.14 : 0.36), radius: 12, y: 4)
                  .frame(
                    maxWidth: .infinity,
                    alignment: model.session.presentation == .inline ? .leading : .center
                  )
                  .padding(.vertical, 20)
              }
              Color.clear.frame(height: 8).id("end")
            }
          }.padding(.horizontal, 24)
        }
        .onChange(of: model.trialText) {
          if !model.trialText.isEmpty { proxy.scrollTo("end", anchor: .bottom) }
        }
        .onChange(of: model.phase, initial: true) {
          if active || !model.trialText.isEmpty { proxy.scrollTo("end", anchor: .bottom) }
        }
      }
    }

  }

  private var controlFooter: some View {
    HStack(spacing: 12) {
      if model.busy && !active {
        Text("请先在浮窗中结束本次听写").foregroundStyle(palette.muted)
        Spacer()
      } else if !model.busy || model.phase == .capturing {
        HStack(spacing: 7) {
          if model.busy {
            TallyDot(color: palette.crimson, pulse: true)
            Text(tapping ? "录音中 · 再按快捷键结束，Esc 取消" : "录音中 · 松开结束，Esc 取消")
              .foregroundStyle(palette.ink)
          } else {
            Text(model.shortcuts.primaryAction.instruction)
              .foregroundStyle(palette.muted)
            Keycap(text: model.shortcuts.primary.label)
            Text("听写 · Esc 取消")
              .foregroundStyle(palette.muted)
          }
        }
        Spacer()
        if tapping {
          Button {
            if active { model.release() } else { model.start(model.enabled ? .trial : .demo) }
          } label: {
            Label(
              active ? "结束听写" : (model.enabled ? "开始听写" : "开始演示"),
              systemImage: active ? "stop.fill" : "mic.fill")
          }
          .buttonStyle(FeltActionStyle(primary: !active, destructive: active))
          .disabled(model.busy && !active)
        } else {
          HStack(spacing: 6) {
            Image(systemName: "mic.fill")
              .foregroundStyle(model.busy ? palette.crimson : Color.white)
            Text(model.busy ? "松开结束" : "按住说话")
              .foregroundStyle(model.busy ? palette.ink : Color.white)
          }
          .font(.system(size: 12.5, weight: .medium))
          .padding(.horizontal, 14)
          .frame(height: 30)
          .background(
            model.busy ? palette.chip : palette.action,
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
          )
          .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
              .strokeBorder(model.busy ? palette.crimson.opacity(0.6) : .clear)
          )
          .contentShape(Rectangle())
          .gesture(
            DragGesture(minimumDistance: 0).onChanged { _ in
              guard !touching, !model.busy else { return }
              touching = true
              model.start(model.enabled ? .trial : .demo, via: .hold)
            }.onEnded { _ in
              if touching { model.release() }
              touching = false
            }
          )
          .accessibilityAddTraits(.isButton)
          .accessibilityAction {
            if model.busy {
              model.release()
            } else {
              model.start(model.enabled ? .trial : .demo, via: .hold)
            }
          }
        }
      } else {
        Text(
          model.phase == .reviewing ? "请在浮窗中确认写入" : model.phase == .recovery ? "本次未写入" : "正在定稿…"
        )
        .foregroundStyle(palette.muted)
        Spacer()
        Button("取消") { model.cancel() }.buttonStyle(FeltActionStyle())
      }
    }
    .font(.system(size: 12.5))
    .padding(.horizontal, 18)
    .frame(height: 60)
    .background(palette.track.opacity(0.45))
  }
}

/// Static idle illustration. Live levels are shown by the session HUD.
private struct TrialWave: View {
  @Environment(\.feltPalette) private var palette
  var body: some View {
    Canvas { context, size in
      var bars = Path()
      for index in 0..<65 {
        let t = Double(index - 32) / 32
        let envelope = exp(-4 * t * t)
        let height =
          3 + (size.height - 4) * envelope * (0.18 + 0.82 * abs(cos(10 * t) * cos(26 * t)))
        let x = size.width * (Double(index) + 0.5) / 65
        bars.addRoundedRect(
          in: CGRect(
            x: x - 1.6, y: (size.height - height) / 2,
            width: 3.2, height: height), cornerSize: CGSize(width: 1.6, height: 1.6))
      }
      context.fill(bars, with: .color(palette.muted.opacity(0.72)))
    }
    .accessibilityHidden(true)
  }
}

struct MenuView: View {
  @Environment(\.feltPalette) private var palette
  @Bindable var model: Model

  private var locked: Bool {
    model.busy || model.pasting || model.micCheck.active || model.probing
  }

  private var statusColor: Color {
    if model.phase == .capturing { return palette.crimson }
    if model.busy { return palette.accent }
    if !model.enabled { return palette.muted.opacity(0.6) }
    return model.ready ? palette.ready : palette.amber
  }

  var body: some View {
    VStack(spacing: 4) {
      HStack(spacing: 8) {
        Wordmark()
        Spacer()
        HStack(spacing: 5) {
          TallyDot(color: statusColor, pulse: model.phase == .capturing)
          Text(model.indicator)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.muted)
            .lineLimit(1)
        }
        Toggle(
          "开启听写",
          isOn: model.dictationSwitch
        )
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.mini)
        .tint(palette.ready)
        .disabled(locked)
        .accessibilityLabel("开启听写")
      }
      .padding(.horizontal, 8)
      .padding(.top, 4)
      .padding(.bottom, 8)

      if model.phase == .reviewing || model.phase == .recovery || model.busy {
        VStack(spacing: 4) {
          if model.phase == .reviewing {
            let copy = model.session.copyOnly
            item(copy ? "复制听写结果" : "确认写入", copy ? "doc.on.doc" : "checkmark") { model.approve() }
          }
          if model.phase == .recovery { item("复制未写入文字", "doc.on.doc") { model.rescue() } }
          if model.canSaveDraft {
            item("保存本机草稿", "square.and.arrow.down") { model.saveDraft() }
          }
          if model.busy { item("取消听写", "xmark") { model.cancel() } }
        }
        .padding(.vertical, 4)
        .background(palette.track, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.bottom, 4)
      }

      if model.phase != .recovery, let recent = model.recent.entry {
        Button {
          model.copy(recent.text)
        } label: {
          HStack(spacing: 8) {
            Image(systemName: "doc.on.doc")
              .font(.system(size: 11.5))
              .foregroundStyle(palette.accent)
            VStack(alignment: .leading, spacing: 2) {
              Text("复制上一句")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.muted)
              Text(recent.text)
                .font(.system(size: 12))
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
            }
            Spacer(minLength: 4)
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 7)
          .background(palette.track, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, 4)
      }

      item(
        model.enabled ? "进入试说区" : "体验离线演示", "waveform", model.shortcuts.primary.label, isKey: true
      ) {
        model.show(.trial)
      }
      item("听写记录", "clock.arrow.circlepath") { model.show(.history) }
      item("个人词典", "book.closed") { model.show(.dictionary) }

      Rectangle().fill(palette.rule).frame(height: 1).padding(.vertical, 4).padding(.horizontal, 6)

      HStack(spacing: 0) {
        item("听写设置", "slider.horizontal.3") { model.settings(.voice) }
        inputMenu
      }
      item("快捷键与浮窗", "keyboard", model.presentation.rawValue) { model.settings(.interaction) }
      item("服务诊断", "stethoscope") { model.settings(.system) }

      Rectangle().fill(palette.rule).frame(height: 1).padding(.vertical, 4).padding(.horizontal, 6)

      item("退出 Felt", "power", "⌘Q") { NSApp.terminate(nil) }
    }
    .padding(10)
    .frame(width: 304)
    .buttonStyle(QuietButton())
  }

  private var inputMenu: some View {
    Menu {
      Section("麦克风") {
        if model.hasMic {
          Picker("麦克风", selection: $model.device) {
            Text("系统默认 · " + (model.defaultInput ?? "无可用设备")).tag("")
            ForEach(model.inputs, id: \.uniqueID) { input in
              Text(input.localizedName).tag(input.uniqueID)
            }
          }.pickerStyle(.inline)
        } else {
          Button("设置麦克风…") { model.settings(.voice) }
        }
      }
      Section("识别渠道") {
        Picker("识别渠道", selection: $model.engine) {
          ForEach(model.availableEngines, id: \.self) { engine in
            Text(engine.title).tag(engine)
          }
        }.pickerStyle(.inline)
      }
    } label: {
      HStack(spacing: 5) {
        Text(model.engine.title).lineLimit(1)
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .medium))
      }
      .font(.system(size: 11.5)).foregroundStyle(palette.muted)
      .padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
    }
    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    .disabled(locked)
    .accessibilityLabel("切换麦克风或识别渠道")
    .help("切换麦克风或识别渠道")
  }

  private func item(
    _ label: String, _ symbol: String, _ detail: String = "", isKey: Bool = false,
    _ action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 9) {
        Image(systemName: symbol)
          .font(.system(size: 12.5))
          .frame(width: 18)
          .foregroundStyle(palette.muted)
        Text(label)
          .font(.system(size: 13))
        Spacer()
        if isKey {
          Text(model.shortcuts.primaryAction.instruction)
            .foregroundStyle(palette.muted)
            .font(.system(size: 11.5))
          Keycap(text: detail)
        } else if !detail.isEmpty {
          Text(detail)
            .foregroundStyle(palette.muted)
            .font(.system(size: 11.5, design: .monospaced))
        }
      }
      .padding(.horizontal, 8)
      .frame(height: 32)
      .contentShape(Rectangle())
    }
  }
}
