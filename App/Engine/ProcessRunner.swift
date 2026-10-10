import Foundation

struct ProcessResult {
  var status: Int32
  var stdout: String
  var stderr: String

  var succeeded: Bool { status == 0 }
}

enum ProcessRunner {
  static func run(_ executable: String, _ arguments: [String] = [], stdin: Data? = nil, environment: [String: String]? = nil) async throws -> ProcessResult {
    try await withCheckedThrowingContinuation { continuation in
      let process = Process()
      process.executableURL = URL(fileURLWithPath: executable)
      process.arguments = arguments
      if let environment {
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
      }
      let outPipe = Pipe()
      let errPipe = Pipe()
      let inPipe = Pipe()
      process.standardOutput = outPipe
      process.standardError = errPipe
      process.standardInput = inPipe

      let collector = OutputCollector()
      let group = DispatchGroup()
      group.enter()
      DispatchQueue.global().async {
        collector.stdout = outPipe.fileHandleForReading.readDataToEndOfFile()
        group.leave()
      }
      group.enter()
      DispatchQueue.global().async {
        collector.stderr = errPipe.fileHandleForReading.readDataToEndOfFile()
        group.leave()
      }
      process.terminationHandler = { finished in
        group.notify(queue: .global()) {
          continuation.resume(returning: ProcessResult(
            status: finished.terminationStatus,
            stdout: String(decoding: collector.stdout, as: UTF8.self),
            stderr: String(decoding: collector.stderr, as: UTF8.self)
          ))
        }
      }
      do {
        try process.run()
      } catch {
        continuation.resume(throwing: error)
        return
      }
      if let stdin {
        inPipe.fileHandleForWriting.write(stdin)
      }
      try? inPipe.fileHandleForWriting.close()
    }
  }

  static let knownToolDirectories = ["~/.local/bin", "~/.claude/local", "/opt/homebrew/bin", "/usr/local/bin"]

  static func findTool(_ name: String) async -> String? {
    for directory in knownToolDirectories {
      let path = (directory as NSString).expandingTildeInPath + "/" + name
      if FileManager.default.isExecutableFile(atPath: path) { return path }
    }
    guard let output = await loginShellOutput("command -v \(name)") else { return nil }
    let path = output.split(separator: "\n").last.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
    return path.hasPrefix("/") ? path : nil
  }

  static func loginShellPATH() async -> String? {
    guard let output = await loginShellOutput("print -r -- $PATH") else { return nil }
    return output.split(separator: "\n").last.map(String.init)
  }

  private static func loginShellOutput(_ command: String) async -> String? {
    guard let result = try? await run("/bin/zsh", ["-lic", command]), result.succeeded else { return nil }
    let text = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? nil : text
  }
}

private final class OutputCollector: @unchecked Sendable {
  var stdout = Data()
  var stderr = Data()
}
