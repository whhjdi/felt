import CryptoKit
import Foundation
import Security

@objc(FeltKeyAccess) protocol KeyAccess {
  func checkSession(_ session: UInt32, reply: @escaping (Bool) -> Void)
  func read(_ service: String, base: String, reply: @escaping (String?) -> Void)
  func store(_ service: String, base: String, key: String, reply: @escaping (Bool) -> Void)
}

enum KeyPeer {
  static let app = "com.signcl.felt"
  static let service = "com.signcl.felt.KeyAccess"

  static var securitySession: SecuritySessionId? {
    var id: SecuritySessionId = 0
    guard SessionGetInfo(callerSecuritySession, &id, nil) == errSecSuccess else { return nil }
    return id
  }

  // Each side requires a specific peer identifier signed by its own leaf certificate.
  static func requirement(for identifier: String) -> String? {
    var code: SecCode?
    var binary: SecStaticCode?
    var info: CFDictionary?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
      SecCodeCopyStaticCode(code, [], &binary) == errSecSuccess, let binary,
      SecCodeCopySigningInformation(binary, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        == errSecSuccess,
      let chain = (info as? [String: Any])?[kSecCodeInfoCertificates as String]
        as? [SecCertificate],
      let leaf = chain.first
    else { return nil }
    // Apple's certificate leaf requirement uses the SHA-1 fingerprint of the DER certificate.
    let pin = Insecure.SHA1.hash(data: SecCertificateCopyData(leaf) as Data)
      .map { String(format: "%02X", $0) }.joined()
    return "identifier \"\(identifier)\" and certificate leaf = H\"\(pin)\""
  }
}

enum ModelService: String, Sendable {
  case polish, audio
}

enum KeyFailure: Error { case unavailable }

struct KeychainStore {
  let service: ModelService
  private func query(_ base: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.signcl.felt." + service.rawValue,
      kSecAttrAccount as String: base,
    ]
  }

  func read(_ base: String) throws -> String {
    var request = query(base)
    request[kSecReturnData as String] = true
    var result: CFTypeRef?
    guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty
    else { throw KeyFailure.unavailable }
    return key
  }

  func set(_ key: String, for base: String) throws {
    let identity = query(base)
    if key.isEmpty {
      let status = SecItemDelete(identity as CFDictionary)
      guard status == errSecSuccess || status == errSecItemNotFound else {
        throw KeyFailure.unavailable
      }
      return
    }
    let value = [kSecValueData as String: Data(key.utf8)]
    var status = SecItemUpdate(identity as CFDictionary, value as CFDictionary)
    if status == errSecItemNotFound {
      status = SecItemAdd(identity.merging(value) { _, new in new } as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw KeyFailure.unavailable }
  }
}
