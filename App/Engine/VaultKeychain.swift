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

/// Keeps every account in one Keychain item and reads it once per launch, because macOS asks for
/// permission per item and per read. Accounts saved by older versions move over from their own items.
final class VaultKeychain: @unchecked Sendable {
  private static let sharedAccount = "all-accounts"

  private let service: String
  private let lock = NSLock()
  private var credentials: [String: CredentialPayload]?
  private var refusedReads: [String: OSStatus] = [:]

  init(service: String = "Tandem account vault") {
    self.service = service
  }

  /// Background work passes `retryRefused: false`, so a refused permission does not bring the dialog back on every poll.
  func store(_ credential: CredentialPayload, for profileID: UUID, retryRefused: Bool = true) throws {
    try lock.withLock {
      try save(credential, for: profileID, in: loadShared(retryRefused: retryRefused))
    }
  }

  func load(for profileID: UUID, retryRefused: Bool = true) throws -> CredentialPayload {
    try lock.withLock {
      let shared = try loadShared(retryRefused: retryRefused)
      if let credential = shared[profileID.uuidString] { return credential }
      guard let data = try read(account: profileID.uuidString, retryRefused: retryRefused) else { throw VaultError.missing }
      let credential = try JSONDecoder().decode(CredentialPayload.self, from: data)
      try save(credential, for: profileID, in: shared)
      return credential
    }
  }

  func remove(for profileID: UUID) throws {
    try lock.withLock {
      var shared = try loadShared(retryRefused: true)
      if shared.removeValue(forKey: profileID.uuidString) != nil { try write(shared) }
      let status = deleteItem(account: profileID.uuidString)
      guard status == errSecSuccess || status == errSecItemNotFound else { throw VaultError.status(status) }
    }
  }

  private func save(_ credential: CredentialPayload, for profileID: UUID, in shared: [String: CredentialPayload]) throws {
    guard shared[profileID.uuidString] != credential else { return }
    var updated = shared
    updated[profileID.uuidString] = credential
    try write(updated)
    deleteItem(account: profileID.uuidString)
  }

  private func loadShared(retryRefused: Bool) throws -> [String: CredentialPayload] {
    if let credentials { return credentials }
    let data = try read(account: Self.sharedAccount, retryRefused: retryRefused)
    let loaded = try data.map { try JSONDecoder().decode([String: CredentialPayload].self, from: $0) } ?? [:]
    credentials = loaded
    return loaded
  }

  private func read(account: String, retryRefused: Bool) throws -> Data? {
    if !retryRefused, let status = refusedReads[account] { throw VaultError.status(status) }
    var request = query(account: account)
    request[kSecReturnData as String] = true
    request[kSecMatchLimit as String] = kSecMatchLimitOne
    var item: CFTypeRef?
    let status = SecItemCopyMatching(request as CFDictionary, &item)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = item as? Data else {
      refusedReads[account] = status
      throw VaultError.status(status)
    }
    refusedReads[account] = nil
    return data
  }

  private func write(_ updated: [String: CredentialPayload]) throws {
    let data = try JSONEncoder().encode(updated)
    let item = query(account: Self.sharedAccount)
    var status = SecItemUpdate(item as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if status == errSecItemNotFound {
      var add = item
      add[kSecValueData as String] = data
      add[kSecAttrLabel as String] = "Tandem account sign-ins"
      status = SecItemAdd(add as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw VaultError.status(status) }
    credentials = updated
  }

  @discardableResult
  private func deleteItem(account: String) -> OSStatus {
    SecItemDelete(query(account: account) as CFDictionary)
  }

  private func query(account: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
    ]
  }
}
