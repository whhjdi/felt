import SwiftUI

struct Sidebar: View {
  @Bindable var model: Model
  @Environment(\.feltPalette) private var palette
  @AppStorage("light") private var light = false

  private var locked: Bool {
    model.busy || model.pasting || model.micCheck.active || model.probing
  }

  private var needsAttention: Bool {
    model.enabled && !model.ready
  }

  @State private var query = ""
  @FocusState private var searching: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if model.page == .settings {
        settingsNavigation
      } else {
        mainNavigation
        Spacer(minLength: 12)
        navItem(.settings, "设置", "gearshape", alert: needsAttention)
        Rectangle().fill(palette.rule).frame(height: 1).padding(.horizontal, 8).padding(.top, 8)
        dictationToggle.padding(.top, 8).padding(.bottom, 12)
      }
    }
    .padding(.horizontal, 12)
    .frame(width: 196)
    .frame(maxHeight: .infinity)
    .background(palette.sidebar)
    .onReceive(NotificationCenter.default.publisher(for: .findFeltSetting)) { _ in searching = true
    }
    .onChange(of: model.page) { query = "" }
    .onChange(of: model.settingsTab) { query = "" }
  }

  private var settingsNavigation: some View {
    let matches = SettingsTab.allCases.filter { $0.matches(query) }
    return VStack(alignment: .leading, spacing: 0) {
      Button {
        model.show(model.settingsOrigin)
      } label: {
        Label("返回", systemImage: "chevron.left")
          .font(.system(size: 13, weight: .medium))
          .padding(.horizontal, 10).frame(height: 30)
      }.buttonStyle(QuietButton()).keyboardShortcut("[", modifiers: .command)
      HStack(spacing: 6) {
        Image(systemName: "magnifyingglass").foregroundStyle(palette.muted)
        TextField("搜索设置", text: $query)
          .focused($searching)
          .textFieldStyle(.plain)
          .onSubmit {
            if let tab = matches.first { select(tab) }
          }
          .onExitCommand {
            if query.isEmpty { searching = false } else { query = "" }
          }
        if !query.isEmpty {
          Button {
            query = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }
          .buttonStyle(.plain).foregroundStyle(palette.muted).accessibilityLabel("清除搜索")
        }
      }
      .font(.system(size: 12.5)).padding(.horizontal, 9).frame(height: 30)
      .background(palette.surface, in: RoundedRectangle(cornerRadius: 8))
      .overlay(
        RoundedRectangle(cornerRadius: 8).strokeBorder(searching ? palette.accent : palette.rule)
      )
      .padding(.vertical, 18)
      if matches.isEmpty {
        Text("没有匹配的设置").foregroundStyle(palette.muted).padding(10)
      }
      VStack(spacing: 3) {
        ForEach(matches, id: \.self) { tab in
          if tab == .privacy && query.isEmpty {
            Rectangle().fill(palette.rule).frame(height: 1).padding(9)
          }
          navItem(
            .settings, tab.rawValue, tab.icon, alert: tab == .voice && needsAttention, tab: tab)
        }
      }
      Spacer()
    }.padding(.top, 40)
  }

  private func select(_ tab: SettingsTab) {
    query = ""
    searching = false
    model.settingsTab = tab
  }

  @ViewBuilder private var mainNavigation: some View {
    HStack {
      Wordmark()
      Spacer()
      Button {
        light.toggle()
      } label: {
        Image(systemName: light ? "moon" : "sun.max")
          .font(.system(size: 13))
          .foregroundStyle(palette.muted)
          .frame(width: 26, height: 26)
      }
      .buttonStyle(QuietButton())
      .help(light ? "切换至深色" : "切换至浅色")
    }
    .padding(.leading, 10)
    .padding(.trailing, 6)
    .padding(.top, 42)
    .padding(.bottom, 20)

    VStack(spacing: 3) {
      navItem(.home, "首页", "house")
      navItem(.history, "听写记录", "clock.arrow.circlepath", badge: model.library.all.count)
      navItem(.trial, "试说区", "waveform", live: model.busy && model.route != .external)
      navItem(.dictionary, "个人词典", "book.closed", badge: model.library.terms.count)
    }
  }

  private var dictationToggle: some View {
    Toggle(isOn: model.dictationSwitch) {
      HStack(spacing: 9) {
        Image(systemName: "mic")
          .font(.system(size: 13)).frame(width: 18)
          .foregroundStyle(palette.muted)
        Text("全局听写")
          .font(.system(size: 13.5, weight: .medium))
          .foregroundStyle(palette.ink.opacity(0.84))
        Spacer(minLength: 0)
      }
    }
    .toggleStyle(.switch)
    .controlSize(.mini)
    .tint(palette.ready)
    .disabled(locked)
    .accessibilityLabel("全局听写")
    .help(model.enabled ? "关闭全局听写" : "开启全局听写")
    .padding(.horizontal, 10)
    .frame(height: 38)
  }

  private func navItem(
    _ page: Model.Page, _ title: String, _ symbol: String,
    badge: Int = 0, live: Bool = false, alert: Bool = false, tab: SettingsTab? = nil
  ) -> some View {
    let active = model.page == page && (tab == nil || model.settingsTab == tab)
    return Button {
      if let tab {
        select(tab)
      } else {
        model.show(page)
      }
    } label: {
      HStack(spacing: 9) {
        Image(systemName: symbol)
          .font(.system(size: 13, weight: active ? .semibold : .regular))
          .foregroundStyle(active ? palette.accent : palette.muted)
          .frame(width: 18)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(.system(size: 13.5, weight: active ? .semibold : .medium))
            .foregroundStyle(active ? palette.accent : palette.ink.opacity(0.84))
          if let tab, !query.isEmpty,
            let keyword = tab.keywords.first(where: { $0.localizedCaseInsensitiveContains(query) })
          {
            Text(keyword).font(.system(size: 11)).foregroundStyle(palette.muted).lineLimit(1)
          }
        }
        Spacer()
        if live {
          TallyDot(color: palette.crimson, pulse: true)
        } else if alert {
          Circle().fill(palette.amber).frame(width: 6, height: 6)
        } else if badge > 0 {
          Text("\(badge)")
            .font(.system(size: 11.5, weight: .medium, design: .rounded)).monospacedDigit()
            .foregroundStyle(active ? palette.accent : palette.muted)
            .padding(.horizontal, 6).frame(minWidth: 21, minHeight: 18)
            .background(active ? palette.accent.opacity(0.1) : palette.track, in: Capsule())
        }
      }
      .padding(.horizontal, 10)
      .frame(height: query.isEmpty ? 38 : 46)
      .background(
        active ? palette.accent.opacity(0.13) : .clear,
        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
      )
      .accessibilityAddTraits(active ? .isSelected : [])
      .contentShape(Rectangle())
    }
    .buttonStyle(QuietButton())
  }
}

extension Model {
  var dictationSwitch: Binding<Bool> {
    Binding(
      get: { self.enabled },
      set: { value in
        self.enabled = value
        if value && !self.hasMic { self.grantMic() }
      })
  }
}

extension Notification.Name {
  static let findFeltSetting = Notification.Name("findFeltSetting")
}
