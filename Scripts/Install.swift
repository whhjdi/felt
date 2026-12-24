import AppKit
import Darwin

// Invoked by install-local.sh after the new bundle and any installed copy have been verified.
guard CommandLine.arguments.count >= 3, ["install", "replace"].contains(CommandLine.arguments[2])
else {
  fail("请使用 Scripts/install-local.sh 进行安装。")
}
let files = FileManager.default
let destination = URL(fileURLWithPath: "/Applications/Felt.app")
let next = URL(fileURLWithPath: CommandLine.arguments[1])
let replace = CommandLine.arguments[2] == "replace"
let configuration = NSWorkspace.OpenConfiguration()
if let page = CommandLine.arguments.last, ["--settings", "--trial"].contains(page) {
  configuration.arguments = [page]
}

func fail(_ reason: String) -> Never {
  FileHandle.standardError.write(Data((reason + "\n").utf8))
  exit(1)
}

@MainActor func stopIdleCopy() async {
  let copies = NSRunningApplication.runningApplications(withBundleIdentifier: "com.signcl.felt")
  guard !copies.isEmpty else { return }
  let releases = ["Debug", "Release"].map {
    files.currentDirectoryPath + "/.build/Build/Products/\($0)/Felt.app"
  }
  guard copies.count == 1, let app = copies.first, let path = app.bundleURL?.path,
    path == destination.path || releases.contains(path)
  else { fail("正在运行另一份 Felt，请先退出它。") }
  let windows = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]]
  guard let windows,
    !windows.contains(where: {
      ($0[kCGWindowOwnerPID as String] as? Int32) == app.processIdentifier
        && ($0[kCGWindowLayer as String] as? Int) == NSWindow.Level.floating.rawValue
        && ($0[kCGWindowIsOnscreen as String] as? Bool) == true
    })
  else { fail("请结束当前听写或审阅后再更新。") }
  guard app.terminate() else { fail("无法正常退出 Felt。") }
  for _ in 0..<80 {
    if app.isTerminated { return }
    try? await Task.sleep(for: .milliseconds(100))
  }
  fail("仍在等待 Felt 退出，已保留原版本。")
}

@MainActor func launch() async throws {
  let app: NSRunningApplication = try await NSWorkspace.shared.openApplication(
    at: destination, configuration: configuration)
  try await Task.sleep(for: .milliseconds(750))
  guard app.bundleURL?.path == destination.path, !app.isTerminated else {
    throw CocoaError(.executableLoad)
  }
}

let stage = next.deletingLastPathComponent()
guard next.lastPathComponent == "Felt.app",
  stage.deletingLastPathComponent().path == "/Applications",
  stage.lastPathComponent.hasPrefix(".Felt."), files.fileExists(atPath: next.path)
else { fail("安装包路径无效。") }

await stopIdleCopy()
let mode = UInt32(replace ? RENAME_SWAP : RENAME_EXCL)
guard renamex_np(next.path, destination.path, mode) == 0 else {
  fail("安装失败，未替换旧版本。\(String(cString: strerror(errno)))")
}
do {
  try await launch()
} catch {
  if replace && renamex_np(next.path, destination.path, UInt32(RENAME_SWAP)) == 0 {
    try? await launch()
    fail("新版启动失败，已恢复原版本。\(error.localizedDescription)")
  }
  fail("启动失败，安装目录保留在 \(stage.path)。\(error.localizedDescription)")
}
