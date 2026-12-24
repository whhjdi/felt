import Foundation

@main
final class KeyService: NSObject, NSXPCListenerDelegate, KeyAccess {
  static func main() {
    let listener = NSXPCListener.service()
    let delegate = KeyService()
    listener.delegate = delegate
    withExtendedLifetime(delegate) { listener.resume() }
  }

  func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection)
    -> Bool
  {
    guard connection.effectiveUserIdentifier == geteuid(),
      let requirement = KeyPeer.requirement(for: KeyPeer.app)
    else { return false }
    connection.setCodeSigningRequirement(requirement)
    connection.exportedInterface = NSXPCInterface(with: KeyAccess.self)
    connection.exportedObject = self
    connection.resume()
    return true
  }

  func checkSession(_ session: UInt32, reply: @escaping (Bool) -> Void) {
    reply(KeyPeer.securitySession == session)
  }

  func read(_ service: String, base: String, reply: @escaping (String?) -> Void) {
    guard let kind = ModelService(rawValue: service) else { return reply(nil) }
    reply(try? KeychainStore(service: kind).read(base))
  }

  func store(_ service: String, base: String, key: String, reply: @escaping (Bool) -> Void) {
    guard let kind = ModelService(rawValue: service) else { return reply(false) }
    do {
      try KeychainStore(service: kind).set(key, for: base)
      reply(true)
    } catch { reply(false) }
  }
}
