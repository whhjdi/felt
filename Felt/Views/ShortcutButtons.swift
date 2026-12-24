import SwiftUI

struct ShortcutButtons: View {
  @Environment(\.feltPalette) private var palette
  let model: Model
  let action: ShortcutAction

  var body: some View {
    let edit = model.shortcutEdit
    let recording = edit?.action == action
    let bindings = model.shortcuts[action]
    HStack(alignment: .top, spacing: 9) {
      VStack(alignment: .trailing, spacing: 7) {
        ForEach(bindings, id: \.self) { key in
          if recording && edit?.old == key {
            recorder
          } else {
            HStack(spacing: 3) {
              Button {
                model.shortcutEdit = .init(action: action, old: key)
              } label: {
                HStack(spacing: 5) {
                  ForEach(key.parts, id: \.self) { part in Keycap(text: part) }
                }.padding(.leading, 6).padding(.trailing, 4).frame(minWidth: 61, minHeight: 34)
              }.help("点击后按下新的快捷键")
              if action == .paste || model.shortcuts.count > 1 {
                Button {
                  model.saveShortcut(action, old: key, new: nil)
                } label: {
                  Image(systemName: "xmark").font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.muted).frame(width: 23, height: 30)
                }.help("移除 " + key.label).accessibilityLabel("移除 " + key.label)
              }
            }.padding(.trailing, 4).background(palette.field, in: RoundedRectangle(cornerRadius: 9))
          }
        }
        if recording && edit?.old == nil { recorder }
      }
      if !recording {
        Button {
          model.shortcutEdit = .init(action: action, old: nil)
        } label: {
          HStack(spacing: 5) {
            Image(systemName: "plus").font(.system(size: 13, weight: .medium))
            if bindings.isEmpty { Text("添加快捷键") }
          }.foregroundStyle(palette.muted).padding(.horizontal, 8).frame(
            minWidth: 32, minHeight: 34)
        }.help("添加快捷键").accessibilityLabel("给" + action.title + "添加快捷键")
      }
    }.buttonStyle(QuietButton()).disabled(model.busy)
  }
  private var recorder: some View {
    HStack(spacing: 10) {
      Text(model.shortcutEdit?.pending?.label ?? "按下新的快捷键")
      Button("取消") { model.shortcutEdit = nil }.foregroundStyle(palette.accent)
    }.font(.system(size: 13)).padding(.horizontal, 11).frame(height: 34)
      .background(palette.field, in: RoundedRectangle(cornerRadius: 9))
      .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(palette.accent))
      .help("松开保存，Esc 取消")
  }
}
