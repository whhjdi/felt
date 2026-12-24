import SwiftUI

struct MainView: View {
  let model: Model
  @Environment(\.feltPalette) private var palette

  var body: some View {
    HStack(spacing: 0) {
      if model.page != .welcome {
        Sidebar(model: model)
        Rectangle().fill(palette.rule).frame(width: 1).ignoresSafeArea()
      }
      Group {
        switch model.page {
        case .home: HomeView(model: model)
        case .history: Journal(model: model)
        case .dictionary: DictionaryView(model: model)
        case .settings: Preferences(model: model)
        case .trial: Trial(model: model)
        case .welcome: Welcome(model: model)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(palette.surface)
    }
    .frame(minWidth: 740, minHeight: 520)
    .overlay(alignment: .bottom) {
      if !model.notice.isEmpty {
        HStack(spacing: 10) {
          Text(model.notice).font(.system(size: 12.5, weight: .medium))
          if let entry = model.undoEntry {
            Button("撤销") {
              model.library.restore(entry)
              model.message("已恢复")
            }.buttonStyle(.plain).foregroundStyle(palette.accent).font(
              .system(size: 12.5, weight: .semibold))
          }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(palette.card, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.rule))
        .shadow(color: .black.opacity(palette.light ? 0.1 : 0.34), radius: 10, y: 4)
        .padding(.bottom, 20)
        .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .alert(
      "本机资料",
      isPresented: Binding(
        get: { model.library.problem != nil }, set: { if !$0 { model.library.problem = nil } })
    ) {
      Button("知道了") { model.library.problem = nil }
    } message: {
      Text(model.library.problem ?? "")
    }
    .onExitCommand {
      if model.busy {
        model.cancel()
      } else if model.search != nil {
        model.search = nil
      } else if model.page == .settings {
        if model.shortcutEdit != nil {
          model.shortcutEdit = nil
        } else {
          model.show(model.settingsOrigin)
        }
      } else if model.page == .welcome {
        model.show(.home)
      }
    }
  }
}
