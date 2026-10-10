import AppKit
import Foundation

enum TerminalError: LocalizedError {
  case appleScript(String)

  var errorDescription: String? {
    switch self {
    case .appleScript(let detail): return "Terminal could not be opened: \(detail)"
    }
  }
}

struct TerminalLauncher {
  var store: ClaudeCodeStore
  var vault: VaultKeychain

  func configDirectory(for profile: AccountProfile) -> URL {
    store.configsDirectory.appendingPathComponent(profile.id.uuidString, isDirectory: true)
  }

  /// Writes the account's identity and a credentials file into its own config folder. An existing
  /// credentials file is kept, because a terminal session may have rotated the tokens since.
  func prepareConfigDirectory(for profile: AccountProfile) throws -> URL {
    let directory = configDirectory(for: profile)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let configURL = directory.appendingPathComponent(".claude.json")
    var config: [String: Any] = [:]
    if let data = try? Data(contentsOf: configURL),
       let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
      config = existing
    }
    config["oauthAccount"] = profile.oauthAccount.anyValue
    config["hasCompletedOnboarding"] = true
    let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .withoutEscapingSlashes])
    guard FileManager.default.createFile(atPath: configURL.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
      throw CocoaError(.fileWriteUnknown)
    }

    let credentialURL = directory.appendingPathComponent(".credentials.json")
    if !FileManager.default.fileExists(atPath: credentialURL.path) {
      let credential = try vault.load(for: profile.id)
      let wrapped: [String: Any] = [CredentialPayload.keychainKey: JSONValue.object(credential.raw).anyValue]
      let credentialData = try JSONSerialization.data(withJSONObject: wrapped)
      guard FileManager.default.createFile(atPath: credentialURL.path, contents: credentialData, attributes: [.posixPermissions: 0o600]) else {
        throw CocoaError(.fileWriteUnknown)
      }
    }
    return directory
  }

  func removeConfigDirectory(for profile: AccountProfile) {
    try? FileManager.default.removeItem(at: configDirectory(for: profile))
  }

  func shellCommand(for profile: AccountProfile) -> String {
    let path = configDirectory(for: profile).path.replacingOccurrences(of: "'", with: "'\\''")
    return "export CLAUDE_CONFIG_DIR='\(path)' && claude"
  }

  func openTerminal(for profile: AccountProfile) throws {
    _ = try prepareConfigDirectory(for: profile)
    let command = shellCommand(for: profile).replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    let script = """
    tell application "Terminal"
      activate
      do script "\(command)"
    end tell
    """
    var error: NSDictionary?
    NSAppleScript(source: script)?.executeAndReturnError(&error)
    if let error {
      let message = error[NSAppleScript.errorMessage] as? String ?? "\(error)"
      throw TerminalError.appleScript(message)
    }
  }
}
