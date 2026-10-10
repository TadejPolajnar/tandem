import Foundation

struct CompatibilityReport {
  struct Check: Identifiable {
    var id: String { title }
    var title: String
    var passed: Bool
    var detail: String
  }

  var checks: [Check] = []
  var claudePath: String?
  var claudeVersion: String?
  var checkedAt: Date?

  var allPassed: Bool { checks.allSatisfy(\.passed) }

  static func run(store: ClaudeCodeStore) async -> CompatibilityReport {
    var report = CompatibilityReport()
    let configExists = FileManager.default.fileExists(atPath: store.configURL.path)
    report.checks.append(Check(title: "~/.claude.json exists", passed: configExists, detail: store.configURL.path))
    let identity = store.readIdentity()
    report.checks.append(Check(title: "oauthAccount has the expected shape", passed: identity != nil, detail: identity.map { "Signed in as \($0.email)" } ?? "No emailAddress found under oauthAccount"))
    let credential = try? await store.readCredential()
    report.checks.append(Check(title: "Keychain entry is readable", passed: credential != nil, detail: credential == nil ? "No claudeAiOauth.accessToken in \"\(ClaudeCodeStore.keychainService)\"" : "Found access and refresh tokens"))
    if let path = await ProcessRunner.findTool("claude") {
      report.claudePath = path
      let version = try? await ProcessRunner.run(path, ["--version"])
      report.claudeVersion = version?.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
      report.checks.append(Check(title: "Claude Code CLI found", passed: true, detail: report.claudeVersion ?? path))
    } else {
      report.checks.append(Check(title: "Claude Code CLI found", passed: false, detail: "claude was not found in the usual install folders or on the login shell PATH"))
    }
    report.checkedAt = Date()
    return report
  }
}
