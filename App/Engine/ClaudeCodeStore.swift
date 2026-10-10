import Foundation
import Security

enum ClaudeCodeError: LocalizedError {
  case configMissing
  case configUnreadable
  case keychainMissing
  case keychainUnreadable(String)
  case keychainWriteFailed(String)
  case verificationFailed
  case rollbackFailed(String)

  var errorDescription: String? {
    switch self {
    case .configMissing: return "~/.claude.json was not found. Run Claude Code once first."
    case .configUnreadable: return "~/.claude.json could not be parsed."
    case .keychainMissing: return "Claude Code has no saved sign-in in the Keychain."
    case .keychainUnreadable(let detail): return "The Claude Code Keychain entry could not be read: \(detail)"
    case .keychainWriteFailed(let detail): return "Writing the Keychain failed: \(detail)"
    case .verificationFailed: return "The switch did not apply cleanly and was rolled back."
    case .rollbackFailed(let detail): return "The switch failed and the rollback also failed: \(detail). Check Claude Code's sign-in."
    }
  }
}

struct ClaudeCodeStore {
  static let keychainService = "Claude Code-credentials"
  static let securityTool = "/usr/bin/security"
  private static let itemNotFoundStatus: Int32 = 44

  var home = FileManager.default.homeDirectoryForCurrentUser

  var configURL: URL { home.appendingPathComponent(".claude.json") }
  var claudeDirectory: URL { home.appendingPathComponent(".claude", isDirectory: true) }
  var projectsDirectory: URL { claudeDirectory.appendingPathComponent("projects", isDirectory: true) }
  var statusLineDirectory: URL { claudeDirectory.appendingPathComponent("switcher", isDirectory: true) }

  var appSupportDirectory: URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? home
    return base.appendingPathComponent("Tandem", isDirectory: true)
  }
  var backupsDirectory: URL { appSupportDirectory.appendingPathComponent("Backups", isDirectory: true) }
  var configsDirectory: URL { appSupportDirectory.appendingPathComponent("Configs", isDirectory: true) }

  func ensureAppSupportDirectory() throws {
    try FileManager.default.createDirectory(at: appSupportDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }

  // MARK: - ~/.claude.json

  func readConfig() throws -> [String: Any] {
    guard FileManager.default.fileExists(atPath: configURL.path) else { throw ClaudeCodeError.configMissing }
    let data = try Data(contentsOf: configURL)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw ClaudeCodeError.configUnreadable
    }
    return object
  }

  func readIdentity() -> LiveIdentity? {
    guard let config = try? readConfig(),
          let account = config["oauthAccount"],
          let json = JSONValue(any: account) else { return nil }
    return LiveIdentity(oauthAccount: json)
  }

  func readOAuthAccount() -> JSONValue? {
    guard let config = try? readConfig(), let account = config["oauthAccount"] else { return nil }
    return JSONValue(any: account)
  }

  func writeIdentity(_ oauthAccount: JSONValue?) throws {
    var config = try readConfig()
    if let oauthAccount {
      config["oauthAccount"] = oauthAccount.anyValue
    } else {
      config.removeValue(forKey: "oauthAccount")
    }
    let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .withoutEscapingSlashes])
    let tempURL = configURL.deletingLastPathComponent().appendingPathComponent(".claude.json.tandem-\(UUID().uuidString.prefix(8))")
    let permissions = (try? FileManager.default.attributesOfItem(atPath: configURL.path))?[.posixPermissions] ?? 0o600
    guard FileManager.default.createFile(atPath: tempURL.path, contents: data, attributes: [.posixPermissions: permissions]),
          rename(tempURL.path, configURL.path) == 0 else {
      try? FileManager.default.removeItem(at: tempURL)
      throw ClaudeCodeError.configUnreadable
    }
  }

  func backupConfig(keeping count: Int) throws -> URL {
    try FileManager.default.createDirectory(at: backupsDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let stamp = String(format: "%.0f", Date().timeIntervalSince1970 * 1000)
    let destination = backupsDirectory.appendingPathComponent("claude-\(stamp)-\(UUID().uuidString.prefix(6)).json")
    try FileManager.default.copyItem(at: configURL, to: destination)
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
    pruneBackups(keeping: count)
    return destination
  }

  func pruneBackups(keeping count: Int) {
    guard let items = try? FileManager.default.contentsOfDirectory(at: backupsDirectory, includingPropertiesForKeys: nil) else { return }
    let sorted = items.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    for url in sorted.dropFirst(max(count, 1)) {
      try? FileManager.default.removeItem(at: url)
    }
  }

  // MARK: - Keychain

  func readKeychainPayload() async throws -> [String: Any] {
    let result = try await ProcessRunner.run(Self.securityTool, ["find-generic-password", "-s", Self.keychainService, "-w"])
    if result.status == Self.itemNotFoundStatus { throw ClaudeCodeError.keychainMissing }
    guard result.succeeded else { throw ClaudeCodeError.keychainUnreadable(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)) }
    var text = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.hasPrefix("{"), let decoded = Data(hexString: text), let string = String(data: decoded, encoding: .utf8) {
      text = string
    }
    guard let data = text.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw ClaudeCodeError.keychainUnreadable("the entry is not JSON")
    }
    return object
  }

  func readCredential() async throws -> CredentialPayload {
    let payload = try await readKeychainPayload()
    guard let oauth = payload[CredentialPayload.keychainKey], let json = JSONValue(any: oauth), case .object(let raw) = json else {
      throw ClaudeCodeError.keychainMissing
    }
    let credential = CredentialPayload(raw: raw)
    guard credential.isUsable else { throw ClaudeCodeError.keychainMissing }
    return credential
  }

  func readLiveSignIn() async throws -> LiveSignIn {
    guard let identity = readIdentity() else { throw ClaudeCodeError.configMissing }
    let credential = try await readCredential()
    return LiveSignIn(identity: identity, credential: credential)
  }

  func writeCredential(_ credential: CredentialPayload) async throws {
    var payload: [String: Any]
    do {
      payload = try await readKeychainPayload()
    } catch ClaudeCodeError.keychainMissing {
      payload = [:]
    }
    payload[CredentialPayload.keychainKey] = JSONValue.object(credential.raw).anyValue
    try await writeKeychainPayload(payload)
  }

  func removeCredential() async throws {
    var payload = try await readKeychainPayload()
    payload.removeValue(forKey: CredentialPayload.keychainKey)
    try await writeKeychainPayload(payload)
  }

  /// Creates the item through `security` when it is missing, so its access list keeps trusting the tool Claude Code uses.
  /// The data itself goes through the Security framework, because `security -i` truncates lines above 4 KB.
  func writeKeychainPayload(_ payload: [String: Any]) async throws {
    let data = try JSONSerialization.data(withJSONObject: payload, options: [.withoutEscapingSlashes])
    let probe = try await ProcessRunner.run(Self.securityTool, ["find-generic-password", "-s", Self.keychainService])
    if probe.status == Self.itemNotFoundStatus {
      try await createPlaceholderItem()
    } else if !probe.succeeded {
      throw ClaudeCodeError.keychainWriteFailed(probe.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.keychainService,
    ]
    let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    guard status == errSecSuccess else {
      let message = SecCopyErrorMessageString(status, nil) as String? ?? "status \(status)"
      throw ClaudeCodeError.keychainWriteFailed(message)
    }
  }

  private func createPlaceholderItem() async throws {
    let account = await keychainAccountName()
    let hex = Data("{}".utf8).map { String(format: "%02x", $0) }.joined()
    let script = "add-generic-password -U -a \"\(account)\" -s \"\(Self.keychainService)\" -X \(hex)\n"
    let result = try await ProcessRunner.run(Self.securityTool, ["-i"], stdin: Data(script.utf8))
    guard result.succeeded else {
      throw ClaudeCodeError.keychainWriteFailed(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
    }
  }

  private func keychainAccountName() async -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._@-"))
    let result = try? await ProcessRunner.run(Self.securityTool, ["find-generic-password", "-s", Self.keychainService])
    if let line = result?.stdout.split(separator: "\n").first(where: { $0.contains("\"acct\"") }),
       let range = line.range(of: "=\"") {
      let value = String(line[range.upperBound...].dropLast())
      if !value.isEmpty, value.unicodeScalars.allSatisfy(allowed.contains) { return value }
    }
    let user = NSUserName()
    return user.unicodeScalars.allSatisfy(allowed.contains) ? user : "claude"
  }

  // MARK: - Status line

  func writeStatusLine(profile: AccountProfile?) {
    try? FileManager.default.createDirectory(at: statusLineDirectory, withIntermediateDirectories: true)
    let labelURL = statusLineDirectory.appendingPathComponent("active")
    let jsonURL = statusLineDirectory.appendingPathComponent("active.json")
    guard let profile else {
      try? FileManager.default.removeItem(at: labelURL)
      try? FileManager.default.removeItem(at: jsonURL)
      return
    }
    try? profile.label.write(to: labelURL, atomically: true, encoding: .utf8)
    let info: [String: Any] = ["id": profile.id.uuidString, "label": profile.label, "email": profile.email, "plan": profile.plan]
    if let data = try? JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted]) {
      try? data.write(to: jsonURL, options: [.atomic])
    }
  }
}

extension Data {
  init?(hexString: String) {
    let characters = Array(hexString)
    guard characters.count % 2 == 0 else { return nil }
    var bytes: [UInt8] = []
    bytes.reserveCapacity(characters.count / 2)
    var index = 0
    while index < characters.count {
      guard let byte = UInt8(String(characters[index...index + 1]), radix: 16) else { return nil }
      bytes.append(byte)
      index += 2
    }
    self.init(bytes)
  }
}
