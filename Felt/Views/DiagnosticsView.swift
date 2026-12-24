import SwiftUI

struct MicCheckRow: View {
  @Environment(\.feltPalette) private var palette
  let model: Model
  private var check: MicCheck { model.micCheck }
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 14) {
        GeometryReader { geometry in
          let count = 48
          HStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { i in
              let active = Double(i) < check.level * Double(count)
              let barColor: Color =
                i > 40 ? palette.crimson : (i > 32 ? palette.amber : palette.ready)
              RoundedRectangle(cornerRadius: 2).fill(
                active ? barColor : palette.muted.opacity(0.19)
              )
              .frame(height: 5 + CGFloat(i) * 0.23)
            }
          }.frame(width: geometry.size.width, height: 20)
        }.frame(height: 20)
          .accessibilityElement(children: .ignore).accessibilityLabel("输入电平")
          .accessibilityValue(check.level.formatted(.percent.precision(.fractionLength(0))))
        Button(check.active ? "停止 · \(check.remaining) 秒" : "检测麦克风") {
          if check.active { check.stop() } else { check.start(device: model.device) }
        }.buttonStyle(FeltActionStyle())
          .disabled(
            !check.active && (!model.inputAvailable || model.busy || model.pasting || model.probing)
          )
      }
      .animation(.linear(duration: 0.08), value: check.level)
      Text(
        check.active
          ? "请对着麦克风说几句话。仅在本机检测。"
          : check.result ?? (model.inputAvailable ? "检测 6 秒，不保存或上传音频。" : "请连接麦克风后再检测。")
      )
      .font(.system(size: 12.5)).foregroundStyle(palette.muted)
    }
    .padding(.leading, 58).padding(.trailing, 18).padding(.bottom, 17)
  }
}

extension Preferences {
  @ViewBuilder var diagnostics: some View {
    section("本机") {
      diagnostic(
        "麦克风", !model.hasMic ? "需要麦克风权限" : (model.inputAvailable ? model.inputName : "输入设备未连接"),
        ok: model.inputAvailable
      ) {
        Button(model.hasMic ? "更换设备" : "允许访问") {
          if model.hasMic { model.settingsTab = .voice } else { model.grantMic() }
        }
      }
      divider
      diagnostic("辅助功能", model.hasAccess ? "已授权跨应用写入" : "只可在试说区听写", ok: model.hasAccess) {
        if !model.hasAccess {
          Button("打开系统设置") { model.openPrivacy("Accessibility") }
        }
      }
      divider
      diagnostic("全局快捷键", keyStatus, ok: model.globalInput && model.interceptsKeys) {
        Button("重新检查") { model.refreshKeys() }
      }
      if model.engine.usesPlugin {
        divider
        diagnostic("本机识别插件", model.localService.description, ok: model.localService == .ready)
        {
          Button("检查连接") { model.check() }
            .disabled(locked || model.localService == .checking)
        }
      }
    }
    if model.engine == .offline {
      section("本地识别") {
        diagnostic(
          "模型加载", model.probing ? "正在检查…" : model.offlineStatus ?? "检查当前模型能否在本机加载。",
          ok: model.offlineStatus == "模型加载成功" || model.offlineStatus == "上次本地识别已完成"
        ) {
          if model.probing {
            Button("取消检查") { model.probe?.cancel() }
          } else if model.offline.selected == nil {
            Button("选择模型") { model.settingsTab = .models }
          } else {
            Button("检查加载") { model.checkOffline() }.disabled(locked)
          }
        }
      }
    } else {
      section("云端识别") {
        diagnostic(
          model.engine.title,
          model.probing ? "正在测试…" : model.cloud[model.engine]?.description ?? "还没有识别或测试结果",
          ok: model.cloud[model.engine].map { $0.failure == nil } ?? false
        ) {
          if model.probing {
            Button("取消测试") { model.probe?.cancel() }
          } else if model.enabled && model.channelConfigured {
            Button("测试渠道") { confirmProbe = true }.disabled(locked)
          } else {
            Button("设置听写") { model.settingsTab = .voice }
          }
        }
        .confirmationDialog(
          "向\(model.engine.title)发送 0.4 秒生成的静音？", isPresented: $confirmProbe,
          titleVisibility: .visible
        ) {
          Button("测试渠道") { model.testChannel() }
          Button("取消", role: .cancel) {}
        } message: {
          Text(model.engine == .audio ? "发送合成静音和当前整理提示词，可能产生费用。不会打开麦克风。" : "只检查所选渠道能否完成会话，不会打开麦克风。")
        }
      }
      Text("本机检查不会连接云端。渠道测试使用合成静音，实际识别效果可到试说区验证。")
        .font(.system(size: 12.5)).foregroundStyle(palette.muted)
    }

  }
  private var keyStatus: String {
    if !model.enabled { return "听写已关闭" }
    if !model.channelConfigured { return "请先完成模型配置" }
    if !model.hasMic || !model.hasAccess { return "等待麦克风或辅助功能权限" }
    return model.interceptsKeys ? "已监听全局快捷键" : "监听受限，无法拦截按键。请检查辅助功能授权。"
  }

  private func diagnostic<Buttons: View>(
    _ title: String, _ detail: String, ok: Bool,
    @ViewBuilder buttons: () -> Buttons
  ) -> some View {
    HStack(spacing: 14) {
      TallyDot(color: ok ? palette.ready : palette.amber)
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.system(size: 14, weight: .medium))
        Text(detail).font(.system(size: 12.5)).foregroundStyle(palette.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer()
      buttons().buttonStyle(FeltActionStyle()).fixedSize()
    }.padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 68)
  }
}
