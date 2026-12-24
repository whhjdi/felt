import SwiftUI

/// Local example only. It has no access to a microphone, a target or a history file.
struct ModePreview: View {
  @Environment(\.feltPalette) private var palette
  @Environment(\.accessibilityReduceMotion) private var reduce
  let mode: Session.Presentation
  let tapToStop: Bool
  @State private var started = Date.now
  @State private var step = 0
  @State private var result: Bool?
  private let samples = ["明天下午", "明天下午两点", "明天下午三点", "明天下午三点，一起看设计稿。"]

  var body: some View {
    let proof = mode == .proof
    let last = samples.count - 1
    let finished = reduce || step >= last
    let settling = !reduce && step == last && proof
    let text = finished ? samples[last] : samples[step]
    let hud = HUDContent(
      mode: mode, phase: settling ? .finalizing : proof && finished ? .reviewing : .capturing,
      text: text, started: started, destination: "示例", tapToStop: tapToStop,
      frozen: finished && !settling)
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Label(mode.rawValue + "预览", systemImage: "eye").font(.system(size: 13, weight: .medium))
        Spacer()
        Button {
          result = nil
          step = 0
          started = .now
        } label: {
          Label("重播", systemImage: "arrow.clockwise")
        }.buttonStyle(.plain).foregroundStyle(palette.accent)
          .help("仅播放示例，不使用麦克风")
      }.foregroundStyle(palette.muted).font(.system(size: 12.5))
        .padding(.horizontal, 18).frame(height: 44)
      ZStack(alignment: .topLeading) {
        HStack(spacing: 3) {
          Text("我们约在" + (result == true ? samples[last] : ""))
            .font(.system(size: 15)).foregroundStyle(result == true ? palette.ink : palette.muted)
          Capsule().fill(palette.accent).frame(width: 2, height: 18)
        }.padding(.top, 24).padding(.leading, 26)
        if result == nil {
          FloatingHUD(hud: hud, cancel: { result = false }) {
            if proof && !finished { step = last + 1 } else { result = true }
          }
          .id(started)
          .transition(
            reduce
              ? .identity
              : .scale(scale: 0.94, anchor: hud.inline ? .topLeading : .bottom).combined(
                with: .opacity)
          )
          .shadow(
            color: Color(rgb: 0x050403).opacity(palette.light ? 0.14 : 0.38), radius: 10, y: 4
          )
          .padding(.leading, hud.inline ? 89 : 0)
          .padding(.top, hud.inline ? 52 : 0)
          .padding(.bottom, hud.inline ? 0 : hud.review ? 10 : 22)
          .frame(
            maxWidth: .infinity, maxHeight: .infinity,
            alignment: hud.inline ? .topLeading : .bottom)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.track)
        .animation(reduce ? nil : .easeOut(duration: 0.18), value: started)
        .animation(reduce ? nil : .easeOut(duration: 0.16), value: result)
        .clipShape(RoundedRectangle(cornerRadius: 11)).padding(.horizontal, 16)
      Text(mode.detail).font(.system(size: 12.5)).foregroundStyle(palette.muted).padding(
        .horizontal, 20
      ).frame(height: 42)
    }
    .task(id: started) {
      guard !reduce else { return }
      for next in 1...(proof ? last + 1 : last) {
        do {
          try await Task.sleep(for: .milliseconds(next > last ? 520 : next == last ? 1250 : 820))
        } catch { return }
        guard !Task.isCancelled && result == nil && step <= last else { return }
        step = next
      }
    }
  }
}
