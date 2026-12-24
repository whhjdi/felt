import SwiftUI

/// Shared sizing for the floating NSPanel, the in-window trial and its sample.
struct HUDContent {
  let mode: Session.Presentation
  let phase: Session.Phase
  let text: String
  let started: Date
  var headline = ""
  var destination = "试说区"
  var tapToStop = false
  var frozen = false
  var directAudio = false
  var copyOnly = false

  @MainActor static func live(_ model: Model) -> Self {
    Self(
      mode: model.session.presentation, phase: model.phase, text: model.session.text,
      started: model.started, headline: model.headline,
      destination: model.target?.title ?? "试说区", tapToStop: model.activation == .toggle,
      directAudio: model.directAudio, copyOnly: model.session.copyOnly)
  }
  var review: Bool { phase == .reviewing || phase == .recovery }
  var recording: Bool { phase == .capturing }
  var feedback: Bool { [.idle, .completed, .cancelled].contains(phase) }
  var canStop: Bool { recording && tapToStop }
  var showsStopSlot: Bool { tapToStop && phase != .processing }
  var inline: Bool { mode == .inline && !review && !feedback }
  var caption: String {
    if directAudio && text.isEmpty { return recording ? "录音中" : "正在识别…" }
    if text.isEmpty { return recording ? "正在听…" : "定稿中…" }
    // Display only the latest phrase. Preserve line breaks in the actual transcript.
    let tail = text.suffix(96)
    let line = tail.split(whereSeparator: { $0.isNewline }).joined(separator: " ")
    return (tail.startIndex == text.startIndex ? "" : "…") + line
  }
  private func width(_ string: String) -> CGFloat {
    ceil(
      (string as NSString).size(withAttributes: [
        .font: NSFont.systemFont(ofSize: 14, weight: .medium)
      ]).width)
  }
  var size: CGSize {
    if review {
      let maxWidth: CGFloat = 312
      let height = (text as NSString).boundingRect(
        with: NSSize(width: maxWidth, height: .greatestFiniteMagnitude),
        options: [.usesLineFragmentOrigin, .usesFontLeading],
        attributes: [.font: NSFont.systemFont(ofSize: 14)]
      ).height
      return CGSize(width: 344, height: 104 + min(98, max(24, ceil(height * 1.25))))
    }
    if feedback { return CGSize(width: min(320, max(96, width(headline) + 52)), height: 38) }
    if phase == .processing {
      return CGSize(width: 116, height: 38)
    }
    if mode == .dot { return CGSize(width: tapToStop ? 140 : 108, height: 44) }
    let extra: CGFloat = 66 + (tapToStop ? 32 : 0)
    let visible = caption + (inline && recording ? "▏" : "")
    let ideal = width(visible) + extra
    return CGSize(width: min(336, max(160, ceil(ideal / 8) * 8)), height: 44)
  }
}

struct Overlay: View {
  let model: Model
  var returnEnabled = true
  var panelHosted = false
  @Environment(\.accessibilityReduceMotion) private var reduce

  var body: some View {
    let hud = HUDContent.live(model)
    let closing = hud.feedback && hud.headline.isEmpty
    Group {
      if !closing {
        FloatingHUD(
          hud: hud, model: model, returnEnabled: returnEnabled, animatesReveal: !panelHosted,
          cancel: { model.cancel() }
        ) {
          if hud.recording {
            model.release()
          } else if hud.phase == .reviewing {
            model.approve()
          } else if hud.phase == .recovery {
            model.rescue()
          }
        }
        .transition(.opacity)
      }
    }
    .animation(closing && !reduce ? .easeOut(duration: 0.13) : nil, value: closing)
  }
}

struct FloatingHUD: View {
  @AppStorage("light") private var light = false
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceMotion) private var reduce
  let hud: HUDContent
  var model: Model?
  var returnEnabled = true
  var animatesReveal = true
  let cancel: () -> Void
  let action: () -> Void

  private var palette: FeltPalette {
    FeltPalette(light: light && (hud.review || hud.feedback), contrast: contrast)
  }

  private var paper: Color { hud.review || hud.feedback ? palette.card : FeltPalette.recorder }
  private var ink: Color { palette.ink }
  private var tint: Color { palette.accent }
  private var secondary: Color { ink.opacity(palette.light ? 0.68 : 0.72) }

  var body: some View {
    let size = hud.size
    let shape = RoundedRectangle(
      cornerRadius: hud.review ? 18 : 15, style: .continuous)
    Group {
      if hud.review {
        review
      } else if hud.feedback {
        feedback
      } else {
        capture
      }
    }
    .frame(width: size.width, height: size.height)
    .foregroundStyle(ink)
    .background(paper, in: shape)
    .clipShape(shape)
    .overlay {
      shape.strokeBorder(
        ink.opacity(contrast == .increased ? 0.55 : 0.16),
        lineWidth: contrast == .increased ? 1.5 : 0.75
      ).allowsHitTesting(false)
    }
    .environment(\.colorScheme, palette.light ? .light : .dark)
    .modifier(HUDReveal(reveal: animatesReveal && !hud.frozen && (hud.review || hud.feedback)))
  }

  private var capture: some View {
    HStack(spacing: 10) {
      if hud.phase == .processing {
        if hud.frozen || reduce {
          Image(systemName: "ellipsis").accessibilityHidden(true)
        } else {
          ProgressView().tint(tint).controlSize(.small).accessibilityHidden(true)
        }
        Text("正在润色").font(.system(size: 13, weight: .medium)).fixedSize()
      } else {
        Meter(
          model: model, started: hud.started, frozen: hud.frozen,
          recording: hud.recording
        )
        .foregroundStyle(hud.recording ? FeltPalette.recordingMark : secondary)
        .frame(width: 32, height: 32)
        if hud.mode == .dot {
          timer.frame(width: 46)
        } else {
          let cursor = Text(hud.inline && hud.recording ? "▏" : "").foregroundColor(secondary)
          Text("\(hud.caption)\(cursor)")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(hud.text.isEmpty ? secondary : ink)
            .lineLimit(1).truncationMode(.head)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(hud.caption)
        }
      }
      if hud.showsStopSlot {
        ZStack {
          if hud.canStop {
            Button(action: action) {
              RoundedRectangle(cornerRadius: 2.25).fill(ink).frame(width: 10, height: 10)
                .frame(width: 28, height: 28).overlay(
                  Circle().strokeBorder(ink.opacity(0.24), lineWidth: 1)
                ).contentShape(Circle())
            }.buttonStyle(HUDButton(fill: ink.opacity(0.08), radius: 14)).help("结束听写")
              .accessibilityLabel("结束听写")
          } else {
            Image(systemName: "ellipsis").foregroundStyle(secondary).accessibilityLabel("定稿中")
          }
        }.frame(width: 28, height: 28)
          .animation(reduce ? nil : .easeOut(duration: 0.14), value: hud.canStop)
      }
    }
    .padding(.leading, hud.phase == .processing ? 14 : 6).padding(
      .trailing, hud.showsStopSlot ? 8 : 14)
  }

  @ViewBuilder private var timer: some View {
    Group {
      if !hud.recording {
        Text("定稿中").foregroundStyle(secondary)
      } else if hud.frozen {
        Text("00:03")
      } else {
        TimelineView(.periodic(from: hud.started, by: 1)) { tick in
          let t = max(0, Int(tick.date.timeIntervalSince(hud.started)))
          Text(String(format: "%02d:%02d", t / 60, t % 60))
            .contentTransition(reduce ? .identity : .numericText(value: Double(t)))
            .animation(reduce ? nil : .easeOut(duration: 0.18), value: t)
        }
      }
    }.font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
  }

  private var review: some View {
    let confirm = hud.phase == .reviewing
    let title: String
    if hud.copyOnly && confirm {
      title = hud.headline.isEmpty ? "听写完成" : hud.headline
    } else if confirm {
      title = (hud.headline.isEmpty ? "审阅 · " : "原文 · ") + hud.destination
    } else {
      title = hud.headline.isEmpty ? "未写入，请复制文字" : hud.headline
    }
    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 7) {
        if confirm {
          FeltGlyph().frame(width: 16, height: 14).foregroundStyle(tint)
        } else {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.amber)
        }
        Text(title).lineLimit(1).fontWeight(.medium).foregroundStyle(secondary)
        Spacer(minLength: 4)
        Text("\(hud.text.count) 字").monospacedDigit().fixedSize().foregroundStyle(secondary)
      }
      .font(.system(size: 12.5)).frame(height: 40).padding(.horizontal, 16)

      ScrollView {
        Text(hud.text).font(.system(size: 14)).lineSpacing(4)
          .frame(maxWidth: .infinity, alignment: .leading)
          .fixedSize(horizontal: false, vertical: true)
      }
      .scrollBounceBehavior(.basedOnSize)
      .padding(.horizontal, 16).padding(.bottom, 10)

      Rectangle().fill(ink.opacity(0.10)).frame(height: 0.5).padding(.horizontal, 16)
      HStack(spacing: 8) {
        if let model, model.canSaveDraft {
          Button {
            model.saveDraft()
          } label: {
            Label("保存草稿", systemImage: "square.and.arrow.down")
              .padding(.horizontal, 5).frame(height: 28)
          }
          .buttonStyle(QuietButton()).foregroundStyle(ink)
          .help("仅把本次文字保存在本机，关闭自动记录时也可单独保存。")
        }
        Spacer(minLength: 0)
        Button(action: cancel) {
          Text(hud.copyOnly && confirm ? "关闭" : "取消").padding(.horizontal, 9).frame(height: 28)
        }.buttonStyle(QuietButton()).foregroundStyle(secondary)
        Button(action: action) {
          HStack(spacing: 6) {
            if confirm && hud.copyOnly {
              Label("复制", systemImage: "doc.on.doc")
            } else {
              Text(confirm ? "确认写入" : "复制文字")
            }
            if returnEnabled {
              Image(systemName: "return").font(.system(size: 10, weight: .semibold))
                .opacity(0.7)
                .accessibilityHidden(true)
            }
          }.foregroundStyle(paper).padding(.horizontal, 12).frame(height: 28)
        }.buttonStyle(HUDButton(fill: tint, radius: 9))
          .fixedSize(horizontal: true, vertical: false)
          .keyboardShortcut(model == nil && !hud.frozen ? .defaultAction : nil)
      }
      .font(.system(size: 12.5, weight: .medium)).lineLimit(1)
      .padding(.horizontal, 12).frame(height: 49)
    }
  }

  private var feedback: some View {
    let success = hud.headline == "已复制"
    let icon = success ? "checkmark.circle.fill" : "info.circle"
    return HStack(spacing: 8) {
      Image(systemName: icon).foregroundStyle(tint).font(.system(size: 16))
      Text(hud.headline).lineLimit(1).minimumScaleFactor(0.9).truncationMode(.tail)
    }.font(.system(size: 13, weight: .medium)).padding(.horizontal, 12)
  }
}

private struct HUDButton: ButtonStyle {
  let fill: Color
  let radius: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var hovered = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .circular))
      .opacity(configuration.isPressed ? 0.72 : 1)
      .brightness(hovered && !configuration.isPressed ? 0.06 : 0)
      .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
      .animation(reduce ? nil : .easeOut(duration: 0.11), value: configuration.isPressed)
      .animation(reduce ? nil : .easeOut(duration: 0.14), value: hovered)
      .onHover { hovered = $0 }
  }
}

/// Animate the new surface only. Never stretch the text or move the caret anchor during revisions.
private struct HUDReveal: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduce
  let reveal: Bool
  @State private var appearing = false

  func body(content: Content) -> some View {
    content
      .opacity(appearing ? 0.55 : 1)
      .offset(y: appearing ? 4 : 0)
      .task(id: reveal) {
        guard !reduce, reveal else {
          appearing = false
          return
        }
        appearing = true
        await Task.yield()
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.16)) { appearing = false }
      }
  }
}
