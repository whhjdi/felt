import Foundation
import Security

// The companion runs out of process. Never load code from the bundle into Felt.
struct SpeechPlugin {
  static let location = URL.applicationSupportDirectory
    .appendingPathComponent("Felt/Plugins/FeltSpeech.bundle")
  let executable: URL
  let config: URL
  let version: Int

  enum Failure: LocalizedError {
    case signature, incompatible, older
    var errorDescription: String? {
      switch self {
      case .signature: "插件签名无效或与 Felt 不匹配，请选择原始插件包。"
      case .incompatible: "此插件与当前版本的 Felt 不兼容。"
      case .older: "已安装更新版本的插件。"
      }
    }
  }

  init(at url: URL = location) throws {
    var code: SecStaticCode?
    var requirement: SecRequirement?
    guard let rule = KeyPeer.requirement(for: "com.signcl.felt.speech"),
      SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess,
      let requirement,
      SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code,
      SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures), requirement) == errSecSuccess
    else { throw Failure.signature }

    let contents = url.appendingPathComponent("Contents")
    executable = contents.appendingPathComponent("MacOS/FeltSpeech")
    config = contents.appendingPathComponent("Resources/engine.yaml")
    let data = try Data(contentsOf: contents.appendingPathComponent("Info.plist"))
    guard let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
      info["FeltSpeechAPI"] as? Int == 1, info["CFBundleExecutable"] as? String == "FeltSpeech",
      let build = info["CFBundleVersion"] as? String, let version = Int(build), version > 0,
      FileManager.default.isExecutableFile(atPath: executable.path),
      FileManager.default.isReadableFile(atPath: config.path)
    else { throw Failure.incompatible }
    self.version = version
  }

  static func install(from source: URL, to destination: URL = location) throws -> Int {
    let files = FileManager.default
    let parent = destination.deletingLastPathComponent()
    try files.createDirectory(at: parent, withIntermediateDirectories: true)
    let stage = parent.appendingPathComponent(UUID().uuidString + ".bundle")
    defer { try? files.removeItem(at: stage) }
    guard try source.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false
    else { throw Failure.signature }
    try files.copyItem(at: source, to: stage)
    let next = try SpeechPlugin(at: stage)
    if let old = try? SpeechPlugin(at: destination), old.version > next.version {
      throw Failure.older
    }
    let mode = files.fileExists(atPath: destination.path) ? RENAME_SWAP : RENAME_EXCL
    guard renamex_np(stage.path, destination.path, UInt32(mode)) == 0 else {
      throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
    return next.version
  }
}
