import AppKit
import SwiftUI
import UniformTypeIdentifiers

extension Preferences {
  @ViewBuilder var privacy: some View {
    section("听写记录") {
      row("clock", "自动保存记录", "关闭后仍可手动保存草稿。上一句在内存中暂存 5 分钟。") {
        Toggle("自动保存记录", isOn: $model.keep).labelsHidden()
      }
      divider
      row("calendar", "自动清理", "同时清理过期的记录和草稿，保留个人词典。") {
        ChoiceField(
          label: "自动清理", selection: Binding(get: { model.privacy.retention }, set: { changeRetention($0) }),
          values: Retention.allCases, title: { $0.title })
      }
      if !model.library.all.isEmpty || model.recent.entry != nil || !model.trialText.isEmpty {
        divider
        row("trash", "清空听写内容", "删除记录、草稿、试说区文字和暂存的上一句。") {
          Button("清空", role: .destructive) { confirmClear = true }.buttonStyle(
            FeltActionStyle(destructive: true))
        }
      }
    }
    .disabled(locked)
    .confirmationDialog("清空本机的听写记录和草稿？", isPresented: $confirmClear, titleVisibility: .visible) {
      Button("清空", role: .destructive) {
        model.undoEntry = nil
        model.notice = ""
        model.recent.update(nil)
        model.trialText = ""
        model.library.clear()
      }
      Button("取消", role: .cancel) {}
    }
    .confirmationDialog(
      "立即清理超期的记录和草稿？",
      isPresented: Binding(
        get: { pendingRetention != nil }, set: { if !$0 { pendingRetention = nil } }),
      titleVisibility: .visible, presenting: pendingRetention
    ) { period in
      Button("清理并启用", role: .destructive) { model.privacy.retention = period }
      Button("取消", role: .cancel) {}
    } message: { period in
      Text("只保留最近 \(period.rawValue) 天的内容。已清理的文字无法恢复。")
    }

    section("按应用设置") {
      row("hand.raised", "隐私例外", "不留记录会同时禁用草稿保存和上一句暂存。禁用听写还会阻止录音和快速粘贴。") {
        Button("添加应用…") { chooseApp() }.buttonStyle(FeltActionStyle())
      }
      ForEach(model.privacy.rules) { rule in
        divider
        HStack(spacing: 10) {
          if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: rule.id) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(
              width: 24, height: 24)
          }
          Text(rule.name).lineLimit(1).truncationMode(.middle).help(rule.id)
          Spacer()
          ChoiceField(
            label: rule.name,
            selection: Binding(
              get: { rule.policy },
              set: { model.privacy.setRule(id: rule.id, name: rule.name, policy: $0) }),
            values: AppRule.Policy.allCases, width: 138, title: { $0.rawValue })
          Button {
            model.privacy.setRule(id: rule.id, name: rule.name, policy: nil)
          } label: {
            Image(systemName: "minus.circle").frame(width: 26, height: 26)
          }.buttonStyle(QuietButton()).accessibilityLabel("移除 " + rule.name)
        }.padding(.horizontal, 16).frame(height: 50)
      }
    }.disabled(locked)
    Text("规则只影响之后的听写。不留记录时仍使用所选识别渠道和润色服务。部分应用写入时需要临时使用剪贴板，剪贴板工具可能保留文字。")
      .font(.system(size: 12.5)).foregroundStyle(palette.muted).lineSpacing(3)
  }

  private func changeRetention(_ period: Retention) {
    if let cutoff = period.cutoff(at: .now), model.library.all.contains(where: { $0.date < cutoff })
    {
      pendingRetention = period
    } else {
      model.privacy.retention = period
    }
  }

  private func chooseApp() {
    let dialog = NSOpenPanel()
    dialog.allowedContentTypes = [.application]
    dialog.directoryURL = URL(fileURLWithPath: "/Applications")
    dialog.prompt = "添加"
    dialog.message = "选择一个应用。添加后默认不保留之后的听写记录。"
    dialog.allowsMultipleSelection = false
    guard dialog.runModal() == .OK, let url = dialog.url else { return }
    guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty,
      id.lowercased() != Bundle.main.bundleIdentifier?.lowercased()
    else {
      model.message("请选择其他可识别的应用")
      return
    }
    guard model.privacy.policy(for: id) == nil else {
      model.message("这个应用已在列表中")
      return
    }
    model.privacy.setRule(
      id: id, name: url.deletingPathExtension().lastPathComponent, policy: .noHistory)
  }
}
