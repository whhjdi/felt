import Foundation

enum InputFailure: Error, Equatable {
  case microphone, silent, offline, offlineTimeout, local, cloud, timeout, audio(PolishError)
  var message: String {
    switch self {
    case .microphone: "未收到麦克风输入，请检查设备"
    case .silent: "输入音量过低，未发送录音"
    case .offline: "本地识别失败，请检查模型"
    case .offlineTimeout: "本地识别超时"
    case .local: "无法连接本机识别插件"
    case .cloud: "云端识别中断，请检查网络或切换渠道"
    case .audio(let error): error.rawValue
    case .timeout: "等待云端定稿超时"
    }
  }
}

enum ServiceState: Equatable {
  case unknown, checking, ready, failed

  var description: String {
    switch self {
    case .unknown: "尚未检查"
    case .checking: "正在连接…"
    case .ready: "本机服务可达"
    case .failed: "无法连接本机服务"
    }
  }
}

struct CloudResult {
  let date: Date
  let failure: InputFailure?
  var probe = false
  var description: String {
    let time = date.formatted(.dateTime.month().day().hour().minute())
    return time + " · " + (failure?.message ?? (probe ? "静音测试通过" : "上次识别已完成"))
  }
}
