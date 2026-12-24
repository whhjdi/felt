import SwiftUI

/// One hit area for the label and indicator. Keep selection owned by the caller.
struct ChoiceField<Value: Hashable>: View {
  let label: String
  @Binding var selection: Value
  let values: [Value]
  var width: CGFloat = 204
  var symbol: String? = nil
  var display: String? = nil
  let title: (Value) -> String

  @Environment(\.feltPalette) private var palette
  @State private var open = false
  @FocusState private var focus: Value?

  var body: some View {
    Button {
      open = true
    } label: {
      HStack(spacing: 7) {
        if let symbol {
          Image(systemName: symbol).frame(width: 16).foregroundStyle(palette.muted)
        }
        Text(display ?? title(selection)).lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 0)
        Image(systemName: "chevron.up.chevron.down")
          .font(.system(size: 10, weight: .medium)).foregroundStyle(palette.muted)
      }
      .font(.system(size: symbol == nil ? 13 : 12))
      .padding(.horizontal, 10).frame(width: width, height: symbol == nil ? 32 : 30)
      .background(
        symbol == nil ? palette.field.opacity(palette.light ? 0.64 : 0.86) : .clear,
        in: RoundedRectangle(cornerRadius: 8)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 8).strokeBorder(
          open ? palette.accent : symbol == nil ? palette.rule : .clear)
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(QuietButton())
    .accessibilityLabel(label).accessibilityValue(title(selection)).help(title(selection))
    .popover(isPresented: $open, arrowEdge: .bottom) {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 2) {
            ForEach(values, id: \.self) { value in
              Button {
                open = false
                if selection != value { selection = value }
              } label: {
                HStack(spacing: 8) {
                  Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(palette.accent).opacity(selection == value ? 1 : 0)
                  Text(title(value)).lineLimit(1).truncationMode(.middle)
                  Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).frame(height: 30)
                .background(
                  selection == value ? palette.accent.opacity(0.12) : .clear,
                  in: RoundedRectangle(cornerRadius: 7)
                )
                .contentShape(Rectangle())
              }
              .buttonStyle(QuietButton()).id(value).focused($focus, equals: value)
              .accessibilityAddTraits(selection == value ? .isSelected : [])
              .help(title(value))
            }
          }
          .padding(6)
        }
        .frame(width: max(234, width), height: CGFloat(min(8, values.count) * 32 + 10))
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { proxy.scrollTo(selection, anchor: .center) }
        .onMoveCommand { direction in
          guard direction == .up || direction == .down, !values.isEmpty else { return }
          let index = values.firstIndex(of: focus ?? selection) ?? 0
          let next = values[(index + (direction == .up ? -1 : 1) + values.count) % values.count]
          focus = next
          proxy.scrollTo(next)
        }
        .onExitCommand { open = false }
      }
    }
  }
}

struct InputChoice: View {
  @Bindable var model: Model
  var compact = false
  var body: some View {
    ChoiceField(
      label: "麦克风", selection: $model.device,
      values: [""] + model.inputs.map(\.uniqueID), width: compact ? 172 : 204,
      symbol: compact ? "mic" : nil, display: model.currentInput
    ) { id in
      if id.isEmpty { return "系统默认 · " + (model.defaultInput ?? "无可用设备") }
      return model.inputs.first { $0.uniqueID == id }?.localizedName ?? "设备未连接"
    }
  }
}
