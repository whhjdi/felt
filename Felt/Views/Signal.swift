import SwiftUI

/// A static illustration, independent of the live input meter.
struct Spectrum: View {
  var body: some View {
    Canvas { context, size in
      let gradient = Gradient(colors: [
        FeltPalette.brand, Color(rgb: 0x77C9FF), FeltPalette.brand,
      ])
      let shading = GraphicsContext.Shading.linearGradient(
        gradient, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
      for strand in 0...32 {
        let t = Double(strand) / 32
        var path = Path()
        for i in 0...260 {
          let x = Double(i) / 260
          let envelope = pow(sin(.pi * x), 2)
          let phase = x * 19 + t * 3.7
          let y = sin(phase) * (0.32 + t * 0.1) + 0.1 * cos(32 * x - t * 4)
          let point = CGPoint(x: x * size.width, y: size.height * (0.5 + envelope * y))
          if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        context.opacity = 0.28 + 0.5 * abs(t - 0.5)
        context.stroke(path, with: shading, lineWidth: 0.9)
      }
    }
    .mask(
      LinearGradient(
        colors: [.clear, .black, .black, .black, .clear],
        startPoint: .leading, endPoint: .trailing)
    )
    .accessibilityHidden(true)
  }
}

struct Meter: View {
  let model: Model?
  let started: Date
  let frozen: Bool
  let recording: Bool
  @Environment(\.accessibilityReduceMotion) private var reduce
  private static let samples: [(Double, Double)] = [
    (0, 0), (0.13, 0.32), (0.25, 0.96), (0.49, 0.34), (0.6, 0.07), (0.76, 0.69), (0.92, 0.49),
    (1.03, 1), (1.21, 0.38), (1.38, 0.12), (1.55, 0.76), (1.74, 0.29), (1.9, 0.01), (2.03, 0.01),
    (2.14, 0.51), (2.32, 0.91), (2.52, 0.31), (2.7, 0.17), (2.88, 0.86), (3.03, 0.45), (3.17, 0.68),
    (3.34, 0.23), (3.51, 0.81), (3.66, 0.38), (3.79, 0.53), (4.08, 0),
  ]
  private static func demo(_ t: Double) -> Double {
    for i in 1..<samples.count {
      let (end, y) = samples[i]
      if t > end { continue }
      let (start, x) = samples[i - 1]
      let k = max(0, (t - start) / (end - start))
      return x + (y - x) * k * k * (3 - 2 * k)
    }
    return 0
  }

  var body: some View {
    let preview = model == nil || model?.route == .demo
    let live = recording && !reduce && !frozen
    TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !live || !preview)) { tick in
      let elapsed = tick.date.timeIntervalSince(started)
      let level = live ? (preview ? Self.demo(elapsed) : model?.level ?? 0) : 0
      FeltGlyph(level: min(1, level * 1.35), animated: live)
        .frame(width: 19, height: 18)
    }
    .accessibilityHidden(true)
  }
}

/// The top edge stays fixed as the three strokes respond to the same input at different speeds.
struct FeltGlyph: View {
  var level: Double = 0
  var animated = false
  var body: some View {
    GeometryReader { proxy in
      let unit = proxy.size.width / 24
      HStack(alignment: .top, spacing: 2.5 * unit) {
        ForEach(0..<3) { i in
          let rest = 21 - 6.5 * Double(i)
          let height = rest + [-5.0, 6.5, 11.0][i] * level
          Capsule().frame(width: 5 * unit, height: height * unit)
            .animation(animated ? .easeOut(duration: [0.21, 0.09, 0.15][i]) : nil, value: level)
        }
      }
      .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.19, d: 1, tx: 3.8 * unit, ty: 0))
    }.aspectRatio(24.0 / 21, contentMode: .fit)
      .accessibilityHidden(true)
  }
}
