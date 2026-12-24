import SwiftUI

extension Color {
  init(rgb: UInt32) {
    self.init(
      .sRGB, red: Double((rgb >> 16) & 255) / 255,
      green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
  }
}

// Shared acoustic-studio surfaces for the main window, sidebar, status popover and floating HUD.
struct FeltPalette {
  let light: Bool
  let contrast: ColorSchemeContrast

  var surface: Color { Color(rgb: light ? 0xF7F8FA : 0x141416) }
  var sidebar: Color { Color(rgb: light ? 0xEDEEF1 : 0x1B1B1E) }
  var card: Color { Color(rgb: light ? 0xFFFFFF : 0x202023) }
  var ink: Color { Color(rgb: light ? 0x1D1D20 : 0xF5F5F7) }
  var muted: Color {
    if contrast == .increased { return Color(rgb: light ? 0x343438 : 0xDFDFE4) }
    return Color(rgb: light ? 0x626269 : 0xADADB5)
  }

  static let brand = Color(rgb: 0x458BFF)
  static let recorder = Color(rgb: 0x141416)
  static let recordingMark = Color(rgb: 0xFF453A)

  // Keep small blue labels legible on both neutral surfaces and tinted selections.
  var accent: Color { Color(rgb: light ? 0x095BBE : 0x79B2FF) }
  var action: Color { Color(rgb: light ? 0x1263D6 : 0x1969D9) }
  var control: Color { light ? action : Self.brand }
  var cyan: Color { Color(rgb: light ? 0x087890 : 0x53C3DF) }
  var amber: Color { Color(rgb: light ? 0xA75B09 : 0xF0A33B) }
  var crimson: Color { light ? Color(rgb: 0xCB302A) : Self.recordingMark }
  var ready: Color { Color(rgb: light ? 0x19824D : 0x34C77B) }

  var chip: Color { Color(rgb: light ? 0xEFF0F3 : 0x303034) }
  var footer: Color { sidebar }
  var selected: Color { Color(rgb: light ? 0xFFFFFF : 0x3D3D42) }
  var field: Color { Color(rgb: light ? 0xEFF0F3 : 0x19191C) }
  var rule: Color { ink.opacity(contrast == .increased ? 0.3 : 0.085) }
  var track: Color { ink.opacity(light ? 0.055 : 0.065) }
  var keyTop: Color { Color(rgb: light ? 0xFFFFFF : 0x353539) }
  var keyBottom: Color { Color(rgb: light ? 0xECEEF1 : 0x28282C) }
  var keyEdge: Color { Color(rgb: light ? 0xC9CAD0 : 0x101012) }
}

extension EnvironmentValues {
  var feltPalette: FeltPalette {
    FeltPalette(light: colorScheme == .light, contrast: colorSchemeContrast)
  }
}

struct FeltAppearance: ViewModifier {
  @AppStorage("light") private var light = false
  @Environment(\.colorSchemeContrast) private var contrast

  func body(content: Content) -> some View {
    let palette = FeltPalette(light: light, contrast: contrast)
    content
      .background(palette.surface)
      .foregroundStyle(palette.ink)
      .tint(palette.accent)
      .environment(\.colorScheme, light ? .light : .dark)
      .onChange(of: light, initial: true) {
        // The title bar, popover arrow and native controls are hosted by AppKit.
        let appearance: NSAppearance.Name = light ? .aqua : .darkAqua
        if NSApp.appearance?.name != appearance {
          NSApp.appearance = NSAppearance(named: appearance)
        }
      }
  }
}

struct FeltActionStyle: ButtonStyle {
  @Environment(\.feltPalette) private var palette
  @Environment(\.isEnabled) private var enabled
  @State private var hovering = false
  var primary = false
  var destructive = false

  func makeBody(configuration: Configuration) -> some View {
    let foreground: Color =
      primary
      ? Color(rgb: 0xFFFFFF)
      : destructive ? palette.crimson : palette.ink
    let background: Color =
      primary
      ? (hovering ? palette.action.opacity(0.9) : palette.action)
      : (hovering ? palette.selected : palette.chip)
    configuration.label
      .font(.system(size: 12.5, weight: .medium))
      .foregroundStyle(foreground)
      .padding(.horizontal, primary ? 13 : 11).frame(height: primary ? 30 : 28)
      .background(background, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      .overlay {
        if !primary {
          RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.rule)
        }
      }
      .opacity(!enabled ? 0.42 : configuration.isPressed ? 0.82 : 1)
      .onHover { hovering = $0 }
  }
}

struct QuietButton: ButtonStyle {
  @Environment(\.feltPalette) private var palette
  @Environment(\.isEnabled) private var enabled
  @State private var hovering = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(Rectangle())
      .background(
        hovering && enabled ? palette.track : .clear,
        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
      )
      .opacity(!enabled ? 0.38 : configuration.isPressed ? 0.65 : 1)
      .onHover { hovering = $0 }
  }
}

struct TallyDot: View {
  let color: Color
  var pulse = false
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var glowing = false

  var body: some View {
    ZStack {
      if pulse && !reduce {
        Circle()
          .fill(color.opacity(0.32))
          .frame(width: 12, height: 12)
          .scaleEffect(glowing ? 1.25 : 0.75)
          .opacity(glowing ? 0.25 : 0.85)
          .animation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true), value: glowing)
          .onAppear { glowing = true }
      }
      Circle()
        .fill(color)
        .frame(width: 6.5, height: 6.5)
        .shadow(color: pulse ? color.opacity(0.6) : .clear, radius: 3)
    }
    .frame(width: 12, height: 12)
    .accessibilityHidden(true)
  }
}

struct FeltSegments<Option: Hashable & RawRepresentable>: View where Option.RawValue == String {
  @Environment(\.feltPalette) private var palette
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var highlight
  let options: [Option]
  @Binding var selection: Option
  var compact = false
  let hint: (Option) -> String

  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.self) { mode in
        segmentButton(mode)
      }
    }
    .buttonStyle(QuietButton())
    .padding(3)
    .background(palette.track, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: selection)
    .accessibilityElement(children: .contain)
  }

  private func segmentButton(_ mode: Option) -> some View {
    let active = selection == mode
    let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
    return Button {
      selection = mode
    } label: {
      Text(mode.rawValue)
        .font(.system(size: compact ? 12 : 12.5, weight: active ? .semibold : .medium))
        .foregroundStyle(active ? palette.ink : palette.muted)
        .padding(.horizontal, compact ? 10 : 12)
        .frame(minWidth: compact ? 48 : 56)
        .frame(height: compact ? 24 : 26)
        .background {
          if active {
            shape
              .fill(palette.selected)
              .overlay(shape.strokeBorder(palette.rule))
              .shadow(color: Color.black.opacity(palette.light ? 0.06 : 0.2), radius: 2, y: 1)
              .matchedGeometryEffect(id: "selection", in: highlight)
          }
        }
        .contentShape(Rectangle())
    }
    .help(hint(mode))
    .accessibilityHint(hint(mode))
    .accessibilityAddTraits(active ? .isSelected : [])
  }
}

struct ModeSwitch: View {
  @Bindable var model: Model

  var body: some View {
    FeltSegments(
      options: Session.Presentation.allCases, selection: $model.presentation, hint: { $0.detail }
    )
    .accessibilityLabel("浮窗")
    .disabled(model.busy)
  }
}

struct Keycap: View {
  @Environment(\.feltPalette) private var palette
  let text: String
  var prominent = false

  var body: some View {
    let radius: CGFloat = prominent ? 8 : 5
    Text(text.replacingOccurrences(of: " ", with: "\u{00a0}"))
      .font(.system(size: prominent ? 18 : 11.5, weight: .medium, design: .rounded))
      .foregroundStyle(palette.ink)
      .fixedSize()
      .padding(.horizontal, prominent ? 11 : 7)
      .frame(height: prominent ? 34 : 22)
      .background {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(palette.keyEdge).offset(y: prominent ? 2 : 1.5)
        shape.fill(
          LinearGradient(
            colors: [palette.keyTop, palette.keyBottom], startPoint: .top, endPoint: .bottom))
        shape.strokeBorder(palette.rule)
      }
  }
}

private struct PanelSurface: ViewModifier {
  @Environment(\.feltPalette) private var palette
  let radius: CGFloat
  let highlighted: Bool

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    content
      .background(palette.card)
      .clipShape(shape)
      .overlay(
        shape.strokeBorder(
          highlighted ? palette.accent.opacity(palette.light ? 0.32 : 0.36) : palette.rule)
      )
  }
}

extension View {
  func panel(radius: CGFloat = 12, highlighted: Bool = false) -> some View {
    modifier(PanelSurface(radius: radius, highlighted: highlighted))
  }
}
