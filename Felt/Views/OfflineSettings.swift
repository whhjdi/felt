import SwiftUI

extension Preferences {
  var offlineSettings: some View {
    let library = model.offline
    return section("本地语音识别") {
      row(
        "cpu", "模型",
        model.probing
          ? "正在加载…"
          : model.offlineStatus ?? (library.selected == nil ? "请选择解压后的模型目录。" : "在本机运行")
      ) {
        if !library.models.isEmpty {
          ChoiceField(
            label: "模型",
            selection: Binding(
              get: { library.selected?.id ?? "" },
              set: {
                library.select($0)
                model.offlineStatus = nil
              }),
            values: library.models.map(\.id)
          ) { id in
            library.models.first { $0.id == id }?.title ?? "选择模型"
          }.disabled(locked)
        }
      }
      if let selected = library.selected, selected.languages.count > 1 {
        divider
        row("globe", "识别语言", "固定语言可减少短句误判。") {
          ChoiceField(
            label: "识别语言",
            selection: Binding(
              get: { library.language },
              set: {
                library.language = $0
                model.offlineStatus = nil
              }),
            values: selected.languages, title: { $0.title }
          ).disabled(locked)
        }
      }
      HStack {
        Button("添加目录…") {
          model.chooseOfflineDirectory()
        }.disabled(locked)
        Button("刷新") {
          model.offlineRuntime.unload()
          library.refresh()
          model.prepareOffline()
          model.offlineStatus = nil
        }.disabled(locked)
        Spacer()
        if model.probing {
          Button("取消检查") { model.probe?.cancel() }
        } else {
          Button("检查加载") { model.checkOffline() }.disabled(locked || library.selected == nil)
        }
      }.buttonStyle(FeltActionStyle()).padding(.horizontal, 16).padding(.vertical, 12)
      Text(
        "支持 SenseVoice、Whisper 和 Qwen3-ASR 的 sherpa-onnx 模型包。启用本地识别后自动预加载，闲置 5 分钟释放。检查加载不会开启麦克风。"
      )
      .font(.system(size: 12)).foregroundStyle(palette.muted)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(
        .bottom, 14)
    }
  }
}

extension Model {
  func chooseOfflineDirectory() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.prompt = "添加模型"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard offline.add(url) else {
      message("未找到支持的 ONNX 模型文件")
      return
    }
    offlineStatus = nil
  }
}
