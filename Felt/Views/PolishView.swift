import SwiftUI

struct ServiceEdit: Identifiable {
  let id = UUID()
  let service: ModelService
  var mode: PolishMode?
}

struct PolishView: View {
  let model: Model
  @Environment(\.dismiss) private var dismiss
  private var locked: Bool { model.busy || model.pasting || model.micCheck.active || model.probing }
  let service: ModelService
  private var isAudio: Bool { service == .audio }
  private var saved: PolishSettings { isAudio ? model.audio : model.polish }
  @Environment(\.feltPalette) private var palette
  @State private var draft: PolishSettings
  @State private var key = ""
  @State private var removeKey = false
  @State private var models = [String]()
  @State private var result = ""
  @State private var request: Task<Void, Never>?

  init(model: Model, edit: ServiceEdit) {
    self.model = model
    service = edit.service
    var initial = edit.service == .audio ? model.audio : model.polish
    if let mode = edit.mode { initial.mode = mode }
    _draft = State(initialValue: initial)
  }

  private var existingKey: Bool {
    draft.base == saved.base && saved.usesKey
  }

  private var settings: PolishSettings {
    var value = draft
    value.model = value.model.trimmingCharacters(in: .whitespacesAndNewlines)
    value.usesKey = !key.isEmpty || (existingKey && !removeKey)
    return value
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(isAudio ? "语音大模型" : "文字润色").font(.system(size: 19, weight: .semibold))
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(FeltActionStyle())
        Button("保存") { save() }
          .buttonStyle(FeltActionStyle(primary: true))
          .keyboardShortcut(.defaultAction)
          .disabled(
            locked || request != nil || draft.endpoint == nil
              || ((isAudio || draft.mode != .original) && !settings.valid))
      }.padding(20)
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          HStack {
            Text(isAudio ? "整理方式" : "转写后处理").font(.headline)
            Spacer()
            ChoiceField(
              label: "处理方式", selection: $draft.mode, values: PolishMode.allCases, width: 160
            ) {
              isAudio && $0 == .original ? "逐字转写" : $0.rawValue
            }
          }
          Text(isAudio && draft.mode == .original ? "保留原话，仅转写音频。" : draft.mode.instruction)
            .foregroundStyle(palette.muted)
          if draft.mode == .custom {
            TextField("例如，整理成简短的工作周报，按主题分段。", text: $draft.custom, axis: .vertical)
              .lineLimit(3...9).textFieldStyle(.roundedBorder)
          }
          Divider()
          Text(isAudio ? "OpenAI 兼容服务 · 需支持 input_audio" : "OpenAI 兼容服务").font(.headline)
          Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
            GridRow {
              Text("服务地址")
              TextField("https://…/v1", text: $draft.base)
            }
            GridRow {
              Text("API Key")
              HStack {
                SecureField(existingKey && !removeKey ? "已存入钥匙串，留空保留" : "本地服务可留空", text: $key)
                if existingKey && key.isEmpty {
                  Button(removeKey ? "撤销移除" : "移除密钥") { removeKey.toggle() }
                }
              }
            }
            GridRow {
              Text("模型")
              HStack {
                TextField("输入模型 ID", text: $draft.model)
                if !models.isEmpty {
                  ChoiceField(
                    label: "选择模型", selection: $draft.model, values: models,
                    width: 108, display: "选择模型", title: { $0 })
                }
                Button("获取列表") { run(list: true) }.disabled(draft.endpoint == nil)
              }
            }
            GridRow {
              Text("超时")
              Stepper(
                isAudio ? "\(draft.timeout) 秒后停止等待" : "\(draft.timeout) 秒后使用原文",
                value: $draft.timeout,
                in: isAudio ? 5...120 : 2...30)
            }
          }.textFieldStyle(.roundedBorder)
          if draft.endpoint == nil {
            Text("请填写 HTTPS 基础地址，不含参数。仅本机可用 HTTP。").foregroundStyle(palette.amber)
          }
          Text(
            isAudio
              ? "完整录音和提示词会发送到上述服务，包括「不留记录」的应用。不会再次润色或自动切换渠道。测试发送 0.4 秒合成静音和提示词，可能产生费用。"
              : "选择润色模式并保存后，转写文字将发送到上述服务，包括设为「不留记录」的应用。开启记录后会同时保存原文与改写结果。测试仅发送示例句和当前提示词。"
          )
          .font(.system(size: 12.5)).foregroundStyle(palette.muted)
          .fixedSize(horizontal: false, vertical: true).lineSpacing(3)
          HStack {
            Button("测试连接") { run(list: false) }.fixedSize().disabled(!settings.valid)
            if request != nil { ProgressView().controlSize(.small) }
            if request != nil { Text("连接中…").foregroundStyle(palette.muted) }
            if !result.isEmpty {
              Text(result).foregroundStyle(palette.accent).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
          }
        }.padding(20).disabled(locked || request != nil)
      }
    }
    .frame(width: 508, height: 458)
    .onChange(of: draft.base) {
      key = ""
      removeKey = false
      models = []
    }
    .onChange(of: draft) { result = "" }
    .onChange(of: key) { result = "" }
    .onDisappear {
      request?.cancel()
      request = nil
      key = ""
    }
  }

  private func run(list: Bool) {
    var value = settings
    if !isAudio && value.mode == .original { value.mode = .natural }
    let client = PolishClient(settings: value, key: key, service: service)
    result = ""
    request = Task {
      defer { request = nil }
      do {
        if list {
          models = try await client.models()
          result = "已获取 \(models.count) 个模型"
        } else if isAudio {
          try await client.testAudio()
          result = "已收到音频请求的响应，请到试说区验证实际转写。"
        } else {
          let sample = try await client.rewrite("嗯，明天两点，不对，三点开会。")
          result = "连接成功 · " + String(sample.prefix(200))
        }
      } catch {
        result = (error as? PolishError)?.rawValue ?? "连接失败，请检查网络或超时设置。也可手动填写模型 ID。"
      }
    }
  }

  private func save() {
    let value = settings
    do {
      let store = PolishKey(service: service)
      if !key.isEmpty || removeKey { try store.set(key, for: value.base) }
      if saved.base != value.base && saved.usesKey {
        try store.set("", for: saved.base)
      }
      model.saveService(value, for: service)
      key = ""
      dismiss()
      model.message(isAudio ? "已保存语音大模型设置" : "已保存文字润色设置")
    } catch { result = "保存失败，请检查钥匙串权限。" }
  }
}
