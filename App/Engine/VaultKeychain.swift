import Foundation
import Security

enum VaultError: LocalizedError {
  case status(OSStatus)
  case missing

  var errorDescription: String? {
    switch self {
    case .status(let status):
      return SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
    case .missing:
      return "No saved sign-in for this account."
    }
  }
}

struct VaultKeychain {
  var service = "Tandem account vault"

  func store(_ credential: CredentialPayload, for profileID: UUID) throws {
    let data = try JSONEncoder().encode(credential)
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: profileID.uuidString,
    ]
    let update: [String: Any] = [kSecValueData as String: data]
    let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
    if status == errSecItemNotFound {
      var add = query
      add[kSecValueData as String] = data
      add[kSecAttrLabel as String] = "Tandem account sign-in"
      let addStatus = SecItemAdd(add as CFDictionary, nil)
      guard addStatus == errSecSuccess else { throw VaultError.status(addStatus) }
    } else if status != errSecSuccess {
      throw VaultError.status(status)
    }
  }

  func load(for profileID: UUID) throws -> CredentialPayload {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: profileID.uuidString,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status != errSecItemNotFound else { throw VaultError.missing }
    guard status == errSecSuccess, let data = item as? Data else { throw VaultError.status(status) }
    return try JSONDecoder().decode(CredentialPayload.self, from: data)
  }

  func remove(for profileID: UUID) {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: profileID.uuidString,
    ]
    SecItemDelete(query as CFDictionary)
  }
}
