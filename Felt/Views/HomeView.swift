import SwiftUI

struct HomeView: View {
  @Environment(\.feltPalette) private var palette
  @AppStorage("home.recentsCollapsed") private var collapsed = false
  @State private var today = Calendar.current.startOfDay(for: .now)
  let model: Model

  private var statusColor: Color {
    if model.phase == .capturing { return palette.crimson }
    if model.busy { return palette.accent }
    if !model.enabled { return palette.muted }
    return model.ready ? palette.ready : palette.amber
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text("首页").font(.system(size: 23, weight: .semibold))
          Spacer()
          Image(systemName: "calendar").font(.system(size: 12)).foregroundStyle(palette.muted)
          Text(today, format: .dateTime.month(.wide).day().weekday(.wide))
            .foregroundStyle(palette.muted).font(.system(size: 13))
        }
        let entries = model.keep ? model.library.entries : []
        let showTools = collapsed || entries.count < 2
        hero(showShortcut: !showTools)
        if model.keep {
          metrics(DictationStats(entries, period: .today, today: today))
          recent(Array(entries.prefix(4)))
        }
        if showTools { tools }
        if !model.keep { privacy }
      }
      .frame(maxWidth: 800)
      .padding(.horizontal, 28).padding(.top, 42).padding(.bottom, 28)
      .frame(maxWidth: .infinity)
    }
    .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
      today = Calendar.current.startOfDay(for: .now)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in
      today = Calendar.current.startOfDay(for: .now)
    }
  }

  private func hero(showShortcut: Bool) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 7) {
        TallyDot(color: statusColor, pulse: model.phase == .capturing)
        Text(model.indicator).foregroundStyle(palette.ink)
        Rectangle().fill(palette.rule).frame(width: 1, height: 12).padding(.horizontal, 3)
        Text(model.engine.title)
      }.font(.system(size: 12.5, weight: .medium)).foregroundStyle(palette.muted)
      HStack(spacing: 10) {
        if model.enabled && !model.ready {
          Text(model.shortcuts.primaryAction.title)
          Keycap(text: model.shortcuts.primary.label, prominent: true)
        } else {
          Text(model.shortcuts.primaryAction.instruction)
          Keycap(text: model.shortcuts.primary.label, prominent: true)
          Text(model.enabled ? "开始听写" : "体验演示")
        }
      }.font(.system(size: 23, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
      Text(instruction)
        .font(.system(size: 13)).foregroundStyle(palette.muted)
        .frame(maxWidth: 300, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 10) {
        if !model.ready && !model.busy {
          Button(model.enabled ? "检查设置" : "配置听写") {
            model.settings(model.globalInput && model.inputAvailable ? .system : .voice)
          }.buttonStyle(FeltActionStyle(primary: true))
        }
        Button {
          model.show(.trial)
        } label: {
          Label("进入试说区", systemImage: "waveform")
        }.buttonStyle(FeltActionStyle(primary: model.ready))
        if showShortcut {
          Button {
            model.settings(.interaction)
          } label: {
            Label("快捷键", systemImage: "keyboard").font(.system(size: 12.5)).padding(.horizontal, 6)
              .frame(height: 30)
          }.buttonStyle(QuietButton()).foregroundStyle(palette.muted)
            .help("修改快捷键").accessibilityLabel("修改快捷键")
        }
      }
    }
    .padding(.horizontal, 24).padding(.vertical, 20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background {
      GeometryReader { size in
        let width = min(size.size.width * 0.51, max(0, size.size.width - 330))
        ZStack {
          Circle().fill(palette.accent.opacity(0.055)).frame(width: 130, height: 130)
          ForEach([88.0, 130, 148], id: \.self) { d in
            Circle().stroke(palette.accent.opacity(0.12), lineWidth: 0.7).frame(width: d, height: d)
          }
          Spectrum().frame(width: width, height: 104)
          Image(systemName: model.enabled ? "mic.fill" : "waveform")
            .font(.system(size: 23, weight: .medium)).foregroundStyle(palette.accent)
            .frame(width: 58, height: 58)
            .background(palette.card, in: Circle())
            .overlay(Circle().strokeBorder(palette.accent.opacity(0.26)))
            .shadow(color: FeltPalette.brand.opacity(0.2), radius: 12, y: 3)
        }
        .frame(width: width).clipped()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .accessibilityHidden(true)
      }
    }
    .panel(radius: 17)
  }

  private var instruction: String {
    if !model.enabled { return "用示例文字试说，无需开启麦克风。" }
    if !model.channelConfigured || !model.hasMic || !model.inputAvailable {
      return "检查麦克风和识别渠道，完成听写设置。"
    }
    if !model.hasAccess { return "开启辅助功能权限后，即可跨应用输入。" }
    if !model.ready { return "前往诊断查看当前听写状态。" }
    return model.shortcuts.primaryAction == .toggle
      ? "将光标放入输入框，再按一次快捷键结束。" : "将光标放入输入框，松开快捷键结束听写。"
  }

  private func metrics(_ stats: DictationStats) -> some View {
    let saved = stats.estimatedSecondsSaved
    return HStack(spacing: 0) {
      metric("今日听写", "text.alignleft", stats.characters.formatted(), "字")
      Rectangle().fill(palette.rule).frame(width: 1, height: 42)
      metric(
        "预计节省", "clock",
        saved < 60
          ? String(saved)
          : (Double(saved) / 60).formatted(.number.precision(.fractionLength(0...1))),
        saved < 60 ? "秒" : "分钟"
      )
      .help("按手动输入每分钟 60 字估算，减去今天的听写时长，最低为 0 秒。")
      Rectangle().fill(palette.rule).frame(width: 1, height: 42)
      metric("平均速度", "speedometer", stats.charactersPerMinute?.formatted() ?? "—", "字/分")
    }.padding(.vertical, 17).panel(radius: 15)
  }

  private func metric(_ title: String, _ icon: String, _ value: String, _ unit: String) -> some View
  {
    VStack(alignment: .leading, spacing: 7) {
      HStack(spacing: 6) {
        Image(systemName: icon).foregroundStyle(palette.accent)
        Text(title)
      }
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text(value).font(.system(size: 25, weight: .semibold, design: .rounded))
          .monospacedDigit().foregroundStyle(palette.ink)
        Text(unit)
      }
    }.font(.system(size: 12.5)).foregroundStyle(palette.muted)
      .lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, 20)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
  }

  private func recent(_ entries: [Entry]) -> some View {
    VStack(spacing: 10) {
      HStack {
        Button {
          collapsed.toggle()
        } label: {
          HStack(spacing: 7) {
            Text("最近听写").font(.system(size: 16, weight: .semibold))
            Image(systemName: collapsed ? "chevron.right" : "chevron.down")
              .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.muted)
          }.frame(height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(collapsed ? "已收起" : "已展开")
        Spacer()
        Button {
          model.show(.history)
        } label: {
          HStack(spacing: 4) {
            Text("查看全部")
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium))
          }.foregroundStyle(palette.accent).font(.system(size: 12.5))
        }.buttonStyle(.plain)
      }
      if !collapsed {
        VStack(spacing: 0) {
          if entries.isEmpty {
            Label("完成听写后，最近的内容会显示在这里。", systemImage: "clock.arrow.circlepath")
              .foregroundStyle(palette.muted).frame(maxWidth: .infinity).frame(height: 80)
          }
          ForEach(entries) { entry in
            HStack(spacing: 12) {
              SourceIcon(entry: entry).help(entry.app)
              VStack(alignment: .leading, spacing: 3) {
                Text(entry.text).font(.system(size: 13.5)).lineLimit(1)
                Text("\(entry.app)  ·  \(entry.seconds) 秒")
                  .font(.system(size: 11.5)).foregroundStyle(palette.muted).lineLimit(1)
              }.frame(maxWidth: .infinity, alignment: .leading)
              Text(
                Calendar.current.isDate(entry.date, inSameDayAs: today)
                  ? entry.date.formatted(
                    .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                  : entry.date.formatted(.dateTime.month(.defaultDigits).day())
              )
              .font(.system(size: 12)).monospacedDigit().foregroundStyle(palette.muted)
              Button {
                model.copy(entry.text)
              } label: {
                Image(systemName: "doc.on.doc").frame(width: 28, height: 28)
              }.buttonStyle(QuietButton()).foregroundStyle(palette.muted)
                .help("复制全文").accessibilityLabel("复制全文")
            }.padding(.horizontal, 14).frame(height: 56)
            if entry.id != entries.last?.id {
              Rectangle().fill(palette.rule).frame(height: 1).padding(.leading, 58)
            }
          }
        }.panel(radius: 15)
      }
    }
  }

  private var tools: some View {
    HStack(alignment: .top, spacing: 14) {
      VStack(spacing: 0) {
        groupTitle("快捷键", icon: "keyboard") { model.settings(.interaction) }
        ForEach(ShortcutAction.allCases, id: \.self) { action in
          Button {
            model.settings(.interaction)
          } label: {
            HStack(spacing: 5) {
              Text(action.title).lineLimit(1)
              Spacer(minLength: 0)
              if let key = model.shortcuts[action].first {
                ViewThatFits(in: .horizontal) {
                  Keycap(text: key.label)
                  Text(key.label).font(.system(size: 11.5)).lineLimit(1).minimumScaleFactor(0.6)
                }
              } else {
                Text("未设置").foregroundStyle(palette.muted).font(.system(size: 12))
              }
            }.padding(.horizontal, 8).frame(height: 39).contentShape(Rectangle())
          }.buttonStyle(QuietButton())
        }
      }.padding(10).frame(maxWidth: .infinity).panel(radius: 15)
      VStack(spacing: 0) {
        groupTitle("输入偏好", icon: "slider.horizontal.3") { model.settings(.voice) }
        link("浮窗样式", model.presentation.rawValue) { model.settings(.interaction) }
        link("文字处理", (model.engine == .audio ? model.audio : model.polish).mode.rawValue) {
          model.settings(.voice)
        }
        link("个人词典", "\(model.library.terms.count) 个词条") { model.show(.dictionary) }
      }.padding(10).frame(maxWidth: .infinity).panel(radius: 15)
    }.font(.system(size: 13))
  }

  private func groupTitle(_ title: String, icon: String, action: @escaping () -> Void) -> some View
  {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: icon).foregroundStyle(palette.accent)
        Text(title).font(.system(size: 14, weight: .semibold))
        Spacer()
        Image(systemName: "arrow.up.right").font(.system(size: 11)).foregroundStyle(palette.muted)
      }.padding(.horizontal, 8).frame(height: 34).contentShape(Rectangle())
    }.buttonStyle(QuietButton())
      .padding(.bottom, 6)
      .overlay(alignment: .bottom) {
        Rectangle().fill(palette.rule).frame(height: 1).padding(.horizontal, 8)
      }
      .padding(.bottom, 4)
  }

  private func link(_ title: String, _ value: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Text(title)
        Spacer()
        Text(value).foregroundStyle(palette.muted)
        Image(systemName: "chevron.right").font(.system(size: 10)).foregroundStyle(palette.muted)
      }.lineLimit(1).padding(.horizontal, 8).frame(height: 39).contentShape(Rectangle())
    }.buttonStyle(QuietButton())
  }

  private var privacy: some View {
    HStack(spacing: 14) {
      Image(systemName: "lock").font(.system(size: 18))
        .foregroundStyle(palette.muted).frame(width: 38, height: 38)
        .background(palette.track, in: Circle())
      VStack(alignment: .leading, spacing: 5) {
        Text("听写记录已关闭").font(.system(size: 14, weight: .semibold))
        Text("开启后可在首页查看今日统计和最近听写。文字仅保存在本机。")
          .font(.system(size: 12.5)).foregroundStyle(palette.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 4)
      Button("隐私与记录") { model.settings(.privacy) }.buttonStyle(FeltActionStyle())
    }.padding(20).panel(radius: 15)
  }
}
