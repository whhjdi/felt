import SwiftUI

struct Wordmark: View {
  var body: some View {
    HStack(spacing: 6) {
      HStack(alignment: .top, spacing: 2.5) {
        ForEach([21.0, 14.5, 8.0], id: \.self) { height in
          Capsule().frame(width: 5, height: height)
        }
      }
      .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.19, d: 1, tx: 3.8, ty: 0))
      .foregroundStyle(FeltPalette.brand)
      .frame(width: 24, alignment: .leading)
      FeltLetters().frame(width: 43, height: 20)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Felt")
  }
}

private struct FeltLetters: Shape {
  func path(in rect: CGRect) -> Path {
    // Draw at the size used in the window header. The slightly angled terminals echo the bars.
    var p = Path()
    func move(_ x: CGFloat, _ y: CGFloat) { p.move(to: CGPoint(x: x, y: y)) }
    func line(_ x: CGFloat, _ y: CGFloat) { p.addLine(to: CGPoint(x: x, y: y)) }
    func curve(
      _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat
    ) {
      p.addCurve(
        to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
    }

    // F
    move(0, 16.85)
    line(0, 3.82)
    curve(0, 2.39, 0.79, 1.6, 2.22, 1.6)
    line(11.2, 1.6)
    curve(12.28, 1.6, 12.98, 2.22, 12.77, 3.28)
    curve(12.56, 4.4, 11.91, 4.92, 10.91, 4.92)
    line(4.45, 4.92)
    curve(4.02, 4.92, 3.81, 5.13, 3.81, 5.56)
    line(3.81, 8.89)
    line(8.57, 8.89)
    curve(9.6, 8.89, 10.25, 9.46, 10.04, 10.51)
    curve(9.85, 11.55, 9.22, 12.11, 8.24, 12.11)
    line(3.81, 12.11)
    line(3.81, 16.85)
    curve(3.81, 19.33, 0, 19.33, 0, 16.85)
    p.closeSubpath()

    // e
    move(22.96, 12.94)
    line(14.79, 12.94)
    curve(15.03, 14.87, 16.38, 15.99, 18.4, 15.99)
    curve(19.86, 15.99, 20.69, 15.53, 21.58, 14.93)
    curve(23.23, 13.8, 24.82, 15.93, 23.18, 17.28)
    curve(22.02, 18.31, 20.26, 18.85, 18.21, 18.85)
    curve(13.91, 18.85, 11.15, 16.13, 11.15, 11.98)
    curve(11.15, 7.96, 14.01, 5.07, 17.93, 5.07)
    curve(21.83, 5.07, 24.36, 7.83, 24.36, 11.44)
    curve(24.36, 12.38, 23.88, 12.94, 22.96, 12.94)
    p.closeSubpath()
    move(14.87, 10.58)
    line(20.93, 10.58)
    curve(20.74, 8.86, 19.61, 7.89, 17.92, 7.89)
    curve(16.39, 7.89, 15.16, 8.85, 14.87, 10.58)
    p.closeSubpath()

    // l
    p.addRoundedRect(
      in: CGRect(x: 26.22, y: 0.91, width: 3.68, height: 17.8),
      cornerSize: CGSize(width: 1.84, height: 1.84))

    // t
    move(34.03, 3.75)
    curve(34.03, 1.37, 37.69, 1.14, 37.69, 3.58)
    line(37.69, 5.4)
    line(40.86, 5.4)
    curve(42, 5.4, 42.54, 6.02, 42.37, 6.96)
    curve(42.19, 7.94, 41.55, 8.41, 40.61, 8.41)
    line(37.69, 8.41)
    line(37.69, 13.67)
    curve(37.69, 15.12, 38.34, 15.61, 39.61, 15.61)
    curve(40.11, 15.61, 40.62, 15.45, 41.1, 15.45)
    curve(42.71, 15.45, 43.02, 17.81, 41.47, 18.41)
    curve(40.79, 18.68, 39.91, 18.8, 38.9, 18.8)
    curve(35.74, 18.8, 34.03, 17.26, 34.03, 14.09)
    line(34.03, 8.41)
    line(33.14, 8.41)
    curve(31.01, 8.41, 31.19, 5.4, 33.24, 5.4)
    line(34.03, 5.4)
    p.closeSubpath()
    return p.applying(CGAffineTransform(scaleX: rect.width / 43, y: rect.height / 20))
  }
}
