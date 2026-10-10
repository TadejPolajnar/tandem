import Foundation

struct SessionMonitor {
  var projectsDirectory: URL
  var excludedPIDs: Set<Int32> = []

  func runningSessionPIDs() async -> Set<Int32> {
    async let exact = ProcessRunner.run("/usr/bin/pgrep", ["-x", "claude"])
    async let commandLine = ProcessRunner.run("/usr/bin/pgrep", ["-f", "claude/cli.js"])
    var pids = Set<Int32>()
    for result in [try? await exact, try? await commandLine] {
      guard let result else { continue }
      for line in result.stdout.split(separator: "\n") {
        if let pid = Int32(line.trimmingCharacters(in: .whitespaces)) { pids.insert(pid) }
      }
    }
    pids.remove(ProcessInfo.processInfo.processIdentifier)
    return pids.subtracting(excludedPIDs)
  }

  func transcriptsAreIdle(for seconds: Int) async -> Bool {
    guard FileManager.default.fileExists(atPath: projectsDirectory.path) else { return true }
    let result = try? await ProcessRunner.run("/usr/bin/find", [
      projectsDirectory.path, "-name", "*.jsonl", "-mtime", "-\(max(seconds, 1))s", "-print", "-quit",
    ])
    return (result?.stdout ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}
