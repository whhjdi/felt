import AppKit
import Observation
import ServiceManagement

@MainActor @Observable final class LoginItem {
  private(set) var status = SMAppService.mainApp.status
  private(set) var updating = false
  var error: String?
  var enabled: Bool { status == .enabled }
  func refresh() {
    let current = SMAppService.mainApp.status
    if current != status { error = nil }
    status = current
  }

  func set(_ value: Bool) {
    guard !updating, value != enabled else { return }
    updating = true
    error = nil
    Task {
      defer {
        refresh()
        updating = false
      }
      do {
        if value {
          try SMAppService.mainApp.register()
        } else {
          try await SMAppService.mainApp.unregister()
        }
      } catch {
        self.error = "更改失败，请在系统的登录项中检查 Felt。"
      }
    }
  }
  func openSettings() { SMAppService.openSystemSettingsLoginItems() }

  static func launchedAtLogin(_ event: NSAppleEventDescriptor?) -> Bool {
    guard let event, event.eventID == kAEOpenApplication else { return false }
    return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
      == keyAELaunchedAsLogInItem
      || event.paramDescriptor(forKeyword: keyAELaunchedAsLogInItem) != nil
  }
}

enum SoundCue: String {
  case start = "Pop"
  case finish = "Tink"
  case failure = "Basso"

  @MainActor func play() {
    guard let sound = NSSound(named: NSSound.Name(rawValue)) else { return }
    sound.volume = 0.32
    sound.play()
  }
}
