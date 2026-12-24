import SwiftUI
import UniformTypeIdentifiers

struct Journal: View {
  @Environment(\.feltPalette) private var palette
  @Bindable var model: Model
  @State private var period = DictationStats.Period.today
  @State private var today = Calendar.current.startOfDay(for: .now)
  @FocusState private var searching: Bool
  @State private var source: String?
  @State private var day: Date?
  @State private var pickingDay = false
  @State private var pendingDay = Date.now

  var body: some View {
    let history = History(model.library.all, query: model.search, source: source, day: day)
    let filtering = model.search != nil || source != nil || day != nil
    VStack(spacing: 0) {
      topBar(history)
      if let day {
        HStack {
          Button {
            self.day = nil
          } label: {
            HStack(spacing: 6) {
              Text(day, format: .dateTime.year().month().day())
              Image(systemName: "xmark.circle.fill")
            }
          }.buttonStyle(FeltActionStyle()).help("清除日期筛选")
          Spacer()
        }.frame(maxWidth: 800).padding(.horizontal, 28)
      }
      if model.library.all.isEmpty && !filtering {
        ScrollView {
          emptyState(filtering: false)
            .padding(.horizontal, 24)
            .containerRelativeFrame(.vertical) { height, _ in max(330, height - 64) }
        }
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            if !filtering && !model.library.entries.isEmpty {
              overview
                .padding(.top, 6)
                .padding(.bottom, 8)
            }
            if history.days.isEmpty {
              emptyState(filtering: true)
            }
            ForEach(history.days) { day in
              HStack(spacing: 8) {
                Text(title(day.id))
                  .font(.system(size: 15, weight: .semibold))
                  .foregroundStyle(palette.ink)
                Text("\(day.entries.count) 条")
                  .font(.system(size: 12))
                  .foregroundStyle(palette.muted).monospacedDigit()
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.top, 18)
              .padding(.bottom, 10)

              VStack(spacing: 0) {
                ForEach(day.entries) { entry in
                  RecordRow(model: model, entry: entry, searching: model.search?.isEmpty == false)
                  if entry.id != day.entries.last?.id {
                    Rectangle().fill(palette.rule).frame(height: 1).padding(.leading, 60).padding(
                      .trailing, 16)
                  }
                }
              }
              .panel(radius: 15)
            }
          }
          .frame(maxWidth: 800)
          .padding(.horizontal, 28)
          .padding(.bottom, 28)
          .frame(maxWidth: .infinity)
        }
        .id(source)
      }
    }
    .onChange(of: history.sources) {
      if let source, !history.sources.contains(source) { self.source = nil }
    }
    .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
      today = Calendar.current.startOfDay(for: .now)
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in
      today = Calendar.current.startOfDay(for: .now)
    }
  }

  private func topBar(_ history: History) -> some View {
    HStack(spacing: 10) {
      Text("听写记录")
        .font(.system(size: 23, weight: .semibold))
        .fixedSize()
      Spacer()
      if !history.sources.isEmpty {
        ChoiceField(
          label: "来源应用", selection: $source, values: [nil] + history.sources.map { Optional($0) },
          width: 115, title: { $0 ?? "全部应用" })
      }
      if model.search != nil {
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 12.5))
            .foregroundStyle(palette.muted)
          TextField(
            "搜索文字或应用",
            text: Binding(
              get: { model.search ?? "" },
              set: { if model.search != nil { model.search = $0 } })
          )
          .focused($searching)
          .textFieldStyle(.plain)
          .font(.system(size: 13))
          Button {
            model.search = nil
          } label: {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 13))
              .foregroundStyle(palette.muted)
          }.buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .frame(height: 31)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(searching ? palette.accent : palette.rule)
        )
        .frame(maxWidth: 210)
        .onAppear { searching = true }
      } else if !history.sources.isEmpty {
        Button {
          model.search = ""
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 12))
            Text("搜索").font(.system(size: 12.5))
            Spacer()
            Text("⌘F").font(.system(size: 11.5)).foregroundStyle(palette.muted)
          }
          .foregroundStyle(palette.muted)
          .padding(.horizontal, 9)
          .frame(minWidth: 100, maxWidth: 168).frame(height: 31)
        }
        .panel(radius: 8)
        .buttonStyle(QuietButton())
        .help("搜索听写 ⌘F")
      }
      if !history.sources.isEmpty {
        Button {
          pendingDay = day ?? today
          pickingDay = true
        } label: {
          Image(systemName: "calendar").frame(width: 30, height: 30)
            .foregroundStyle(day == nil ? palette.muted : palette.accent)
        }.buttonStyle(QuietButton()).help("按日期筛选").accessibilityLabel("按日期筛选")
          .popover(isPresented: $pickingDay) {
            VStack {
              DatePicker("听写日期", selection: $pendingDay, displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden()
              HStack {
                Button("全部日期") {
                  day = nil
                  pickingDay = false
                }
                Spacer()
                Button("筛选") {
                  day = pendingDay
                  pickingDay = false
                }
                .buttonStyle(FeltActionStyle(primary: true))
              }
            }.padding(14)
          }
        Button {
          export(history)
        } label: {
          Image(systemName: "square.and.arrow.up").frame(width: 30, height: 30)
        }.buttonStyle(QuietButton()).foregroundStyle(palette.muted)
          .disabled(history.days.isEmpty)
          .help("导出当前结果为文本文件").accessibilityLabel("导出当前结果")
      }
    }
    .frame(maxWidth: 800)
    .padding(.horizontal, 28)
    .padding(.top, 24)
    .frame(height: 86)
  }

  private func export(_ history: History) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.plainText]
    panel.nameFieldStringValue = "Felt 听写记录.txt"
    panel.message =
      "导出当前筛选结果中的 \(history.days.reduce(0) { $0 + $1.entries.count }) 条记录（含匹配的草稿），不包含润色前原文。"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let content = history.days.flatMap(\.entries).map { entry in
      let stamp = entry.date.formatted(date: .numeric, time: .standard)
      let draft = entry.draftReason == nil ? "" : " · 草稿"
      return "\(stamp) · \(entry.app)\(draft)\n\(entry.text)"
    }.joined(separator: "\n\n")
    do {
      try content.write(to: url, atomically: true, encoding: .utf8)
      model.message("已导出听写记录")
    } catch { model.message("导出失败，请检查保存位置") }
  }

  private var overview: some View {
    DictationOverview(library: model.library, today: today, period: $period)
      .padding(.horizontal, 20).padding(.vertical, 18)
      .panel(radius: 16)
  }

  @ViewBuilder private func emptyState(filtering: Bool) -> some View {
    if filtering {
      VStack(spacing: 12) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 18))
          .foregroundStyle(palette.muted)
          .frame(width: 42, height: 42)
          .background(palette.track, in: Circle())
        Text("没有找到匹配的听写记录")
          .font(.system(size: 13.5))
          .foregroundStyle(palette.muted)
        Button("清除筛选") {
          model.search = nil
          source = nil
          day = nil
        }.buttonStyle(FeltActionStyle())
      }
      .frame(maxWidth: .infinity)
      .padding(.top, 64)
    } else {
      VStack(spacing: 0) {
        Spectrum()
          .frame(maxWidth: 450)
          .frame(height: 116)
          .background(
            RadialGradient(
              colors: [palette.accent.opacity(0.09), .clear], center: .center, startRadius: 5,
              endRadius: 130
            ).frame(height: 260)
          )
          .overlay {
            Image(systemName: "mic.fill").font(.system(size: 22, weight: .medium))
              .foregroundStyle(palette.accent).frame(width: 60, height: 60)
              .background(palette.card, in: Circle())
              .overlay(Circle().strokeBorder(palette.accent.opacity(0.18)))
              .shadow(color: palette.accent.opacity(0.20), radius: 14, y: 5)
              .accessibilityHidden(true)
          }
          .padding(.bottom, 24)
        if model.ready && !model.busy {
          HStack(spacing: 9) {
            Text(model.shortcuts.primaryAction.instruction)
            Keycap(text: model.shortcuts.primary.label, prominent: true)
            Text("开始听写")
          }.font(.system(size: 24, weight: .semibold))
        } else {
          Text(model.enabled ? model.indicator : "从第一句听写开始")
            .font(.system(size: 25, weight: .semibold))
        }
        Text(
          model.ready
            ? "将光标放在输入框中，试着说一句话。" : model.enabled ? "完成设置后，在任意输入框中用快捷键听写。" : "用声音打字，或先试试无需授权的离线演示。"
        )
        .font(.system(size: 13.5)).foregroundStyle(palette.muted)
        .padding(.top, 10)
        HStack(spacing: 12) {
          if !model.ready && !model.busy {
            Button(model.enabled ? "检查听写设置" : "配置听写") {
              model.settings(
                model.enabled && model.globalInput && model.inputAvailable ? .system : .voice)
            }.buttonStyle(FeltActionStyle(primary: true))
          }
          Button {
            model.show(.trial)
          } label: {
            Label(model.enabled ? "进入试说区" : "体验离线演示", systemImage: "waveform")
          }.buttonStyle(FeltActionStyle(primary: model.ready))
        }.padding(.top, 24)
        HStack(spacing: 5) {
          Image(systemName: "lock")
          Text(model.keep ? "仅在本机保存文字，不保存录音" : "听写记录已关闭")
          if !model.keep {
            Button("开启本机记录") { model.keep = true }
              .buttonStyle(.plain).foregroundStyle(palette.accent)
          }
        }
        .font(.system(size: 12)).foregroundStyle(palette.muted).padding(.top, 24)
      }
      .frame(maxWidth: .infinity)

    }
  }

  private func title(_ date: Date) -> String {
    if date == today { return "今天" }
    if date == Calendar.current.date(byAdding: .day, value: -1, to: today) { return "昨天" }
    return date.formatted(.dateTime.year().month().day())
  }
}

private struct RecordRow: View {
  @Environment(\.feltPalette) private var palette
  let model: Model
  let entry: Entry
  let searching: Bool
  @State private var hover = false
  @State private var expanded = false
  @State private var comparing = false
  @State private var copied = false
  @FocusState private var focused: Bool

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      SourceIcon(entry: entry).padding(.top, 4)

      VStack(alignment: .leading, spacing: 6) {
        let long = !searching && entry.text.prefix(321).count > 320
        Text(long && !expanded ? String(entry.text.prefix(320)) + "…" : entry.text)
          .font(.system(size: 14.5, weight: .regular))
          .lineSpacing(5)
          .lineLimit(long && !expanded ? 5 : nil)
          .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)

        HStack(spacing: 7) {
          if long {
            Button(expanded ? "收起" : "展开全文") { expanded.toggle() }
              .foregroundStyle(palette.accent)
              .buttonStyle(.plain)
          }
          if let reason = entry.draftReason {
            Label("草稿", systemImage: "doc.badge.clock")
              .foregroundStyle(palette.amber)
              .fixedSize()
              .help(reason)
          }
          Text(entry.app).lineLimit(1)
          Text("·").foregroundStyle(palette.muted.opacity(0.5))
          Text(entry.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
            .monospacedDigit()
          Text("·").foregroundStyle(palette.muted.opacity(0.5))
          Text("\(entry.seconds) 秒").monospacedDigit()
          if entry.original != nil {
            Rectangle().fill(palette.rule).frame(width: 1, height: 11)
            Button {
              comparing.toggle()
            } label: {
              HStack(spacing: 4) {
                Image(systemName: comparing ? "chevron.down" : "chevron.right")
                  .font(.system(size: 9, weight: .semibold))
                Text("原文")
              }
              .font(.system(size: 11.5, weight: .medium))
              .foregroundStyle(comparing ? palette.accent : palette.muted)
            }
            .buttonStyle(.plain).help("查看润色前原文").accessibilityLabel("润色前原文")
          }
        }
        .foregroundStyle(palette.muted)
        .font(.system(size: 12))
        .frame(height: 16)
        if comparing, let original = entry.original {
          HStack(alignment: .top, spacing: 8) {
            Rectangle().fill(palette.accent.opacity(0.45)).frame(width: 2)
            VStack(alignment: .leading, spacing: 6) {
              Text(original)
                .font(.system(size: 13))
                .foregroundStyle(palette.muted)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
              Button("复制原文") { model.copy(original) }
                .buttonStyle(.plain)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.accent)
            }
          }
          .padding(.vertical, 4)
        }
      }

      HStack(spacing: 2) {
        Button {
          if model.library.delete(entry.id) {
            if entry.id == model.recent.entry?.id { model.recent.update(nil) }
            model.message("已删除", undo: entry)
          }
        } label: {
          Image(systemName: "trash")
            .frame(width: 26, height: 26)
        }
        .help("删除记录")
        .accessibilityLabel("删除记录")
        .focused($focused)
        .opacity(hover || focused ? 1 : 0)
        .allowsHitTesting(hover || focused)
        Button {
          copied = model.copy(entry.text)
          Task {
            try? await Task.sleep(for: .seconds(1.2))
            copied = false
          }
        } label: {
          Image(systemName: copied ? "checkmark" : "doc.on.doc")
            .foregroundStyle(copied ? palette.ready : palette.muted)
            .frame(width: 26, height: 26)
        }
        .help("复制文字")
        .accessibilityLabel("复制文字")

      }
      .buttonStyle(QuietButton())
      .foregroundStyle(palette.muted)
      .font(.system(size: 12))
    }
    .padding(.vertical, 14)
    .padding(.horizontal, 16)
    .onChange(of: model.search, initial: true) {
      guard let query = model.search?.trimmingCharacters(in: .whitespacesAndNewlines),
        !query.isEmpty
      else { return }
      comparing =
        entry.original?.localizedCaseInsensitiveContains(query) == true
        && !entry.text.localizedCaseInsensitiveContains(query)
    }
    .background(hover ? palette.track : .clear)
    .contentShape(Rectangle())
    .onHover { hover = $0 }
  }
}

struct SourceIcon: View {
  @Environment(\.feltPalette) private var palette
  let entry: Entry
  private var sourceTint: Color {
    switch sourceIcon {
    case "bubble.left": palette.ready
    case "note.text": palette.amber
    case "globe", "envelope": palette.cyan
    case "macwindow": palette.muted
    default: palette.accent
    }
  }

  private var sourceIcon: String {
    switch entry.app.lowercased() {
    case "备忘录", "notes": "note.text"
    case "cursor", "xcode", "code", "visual studio code": "chevron.left.forwardslash.chevron.right"
    case "微信", "wechat", "messages", "信息", "slack": "bubble.left"
    case "邮件", "mail", "outlook": "envelope"
    case "safari", "google chrome", "arc", "firefox": "globe"
    case "felt": "waveform"
    default: "macwindow"
    }
  }

  var body: some View {
    Image(systemName: sourceIcon)
      .font(.system(size: 13.5, weight: .medium))
      .foregroundStyle(sourceTint)
      .frame(width: 32, height: 32)
      .background(
        sourceTint.opacity(0.11), in: RoundedRectangle(cornerRadius: 8, style: .continuous)
      )
  }
}
