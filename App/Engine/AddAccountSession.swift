import AppKit
import Foundation

@MainActor
@Observable
final class AddAccountSession {
  enum Step: Equatable {
    case savingCurrent
    case waitingForBrowser
    case captured
    case saving
    case failed(String)
  }

  enum AfterSaving: String, CaseIterable, Identifiable {
    case switchBack, makeActive
    var id: String { rawValue }
  }

  var step: Step = .savingCurrent
  var captured: LiveSignIn?
  var loginURL: String?
  var processOutput = ""
  var label = ""
  var color: AccountColor = .blue
  var shortcutDigit: Int?
  var afterSaving: AfterSaving = .switchBack
  var reSignInProfile: AccountProfile?
  var previousProfile: AccountProfile?
  var previousSignIn: LiveSignIn?

  var previousLabel: String { previousProfile?.label ?? "the current account" }
  var isFinished = false

  private var process: Process?
  private var pollTask: Task<Void, Never>?
  private var candidateToken: String?
  private unowned let model: AppModel

  init(model: AppModel, reSignIn profile: AccountProfile? = nil) {
    self.model = model
    self.reSignInProfile = profile
    if let profile {
      label = profile.label
      color = profile.color
      shortcutDigit = profile.shortcutDigit
    }
  }

  init(model: AppModel, capturedLive: LiveSignIn) {
    self.model = model
    self.captured = capturedLive
    self.afterSaving = .makeActive
    self.step = .captured
    prefill(from: capturedLive)
  }

  func start() async {
    step = .savingCurrent
    previousSignIn = try? await model.store.readLiveSignIn()
    await model.saveLiveSignInNow()
    previousProfile = model.activeProfile
    step = .waitingForBrowser
    await launchLogin()
    pollTask = Task { [weak self] in
      while let self, !Task.isCancelled, self.step == .waitingForBrowser {
        try? await Task.sleep(for: .seconds(1))
        await self.checkForNewSignIn()
      }
    }
  }

  private func launchLogin() async {
    guard let path = await ProcessRunner.findTool("claude") else {
      processOutput = "The claude command was not found. Run `claude auth login` in a terminal; this window keeps watching for the new sign-in."
      return
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = ["auth", "login"]
    var environment = ProcessInfo.processInfo.environment
    environment["TERM"] = "dumb"
    environment["CI"] = "1"
    if let shellPath = await ProcessRunner.loginShellPATH() {
      environment["PATH"] = shellPath
    }
    process.environment = environment
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    process.standardInput = Pipe()
    pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
      let data = handle.availableData
      guard !data.isEmpty else {
        handle.readabilityHandler = nil
        return
      }
      let text = String(decoding: data, as: UTF8.self)
      Task { @MainActor in self?.consume(output: text) }
    }
    process.terminationHandler = { [weak self] finished in
      Task { @MainActor in
        guard let self, self.step == .waitingForBrowser, finished.terminationStatus != 0 else { return }
        self.processOutput += "\nclaude auth login exited with status \(finished.terminationStatus). You can also sign in from a terminal with `claude auth login`; this window keeps watching."
      }
    }
    do {
      try process.run()
      self.process = process
      model.excludedSessionPIDs.insert(process.processIdentifier)
    } catch {
      processOutput = "Could not start claude auth login: \(error.localizedDescription)"
    }
  }

  private func consume(output: String) {
    processOutput += output
    if loginURL == nil, let range = processOutput.range(of: #"https://[^\s\u{1B}]+"#, options: .regularExpression) {
      loginURL = String(processOutput[range])
    }
  }

  /// Accepts a sign-in only once the identity and token have both changed, stayed the same for two polls,
  /// and the token's profile reports the same email. Claude Code writes the config and the Keychain in
  /// separate steps, so a single read can pair a new identity with the old token.
  private func checkForNewSignIn() async {
    guard let live = try? await model.store.readLiveSignIn() else { return }
    let previousToken = previousSignIn?.credential.accessToken ?? ""
    let changedToken = live.credential.accessToken != previousToken
    let changedAccount: Bool
    if let previous = previousSignIn?.identity {
      changedAccount = live.identity.accountUUID != previous.accountUUID
        || live.identity.organizationUUID != previous.organizationUUID
        || live.identity.email.caseInsensitiveCompare(previous.email) != .orderedSame
    } else {
      changedAccount = true
    }
    if let target = reSignInProfile {
      guard target.matches(live.identity), changedToken else { return }
    } else {
      guard changedAccount, changedToken else { return }
    }
    guard candidateToken == live.credential.accessToken else {
      candidateToken = live.credential.accessToken
      return
    }
    guard let remote = try? await model.usageService.fetchProfile(accessToken: live.credential.accessToken),
          remote.email.caseInsensitiveCompare(live.identity.email) == .orderedSame else { return }
    captured = live
    prefill(from: live)
    step = .captured
    stopProcess()
  }

  private func prefill(from live: LiveSignIn) {
    guard reSignInProfile == nil else { return }
    let organization = live.identity.organizationName.replacingOccurrences(of: "'s Organization", with: "")
    label = organization.isEmpty ? live.identity.email.split(separator: "@").first.map(String.init) ?? "Account" : organization
    color = AccountColor.next(after: model.profiles.map(\.color))
    let used = Set(model.profiles.compactMap(\.shortcutDigit))
    shortcutDigit = (1...9).first { !used.contains($0) }
  }

  func openBrowserAgain() {
    if let loginURL, let url = URL(string: loginURL) {
      NSWorkspace.shared.open(url)
    } else {
      stopProcess()
      Task { await launchLogin() }
    }
  }

  func cancel() async {
    guard !isFinished else { return }
    isFinished = true
    stopProcess()
    if let previousProfile {
      await model.restore(previousProfile)
    } else if let previousSignIn {
      try? await model.store.writeCredential(previousSignIn.credential)
      try? model.store.writeIdentity(previousSignIn.identity.oauthAccount)
    }
    model.finishAddAccount()
  }

  func save() async {
    guard let captured, !isFinished else { return }
    step = .saving
    let trimmed = label.trimmingCharacters(in: .whitespaces)
    let finalLabel = trimmed.isEmpty ? captured.identity.email : trimmed
    do {
      let profile: AccountProfile
      if let existing = reSignInProfile {
        profile = try model.updateSignIn(of: existing, with: captured, label: finalLabel, color: color, shortcutDigit: shortcutDigit)
      } else {
        profile = try model.addProfile(from: captured, label: finalLabel, color: color, shortcutDigit: shortcutDigit)
      }
      isFinished = true
      if afterSaving == .switchBack, let previousProfile, previousProfile.id != profile.id {
        await model.restore(previousProfile)
      } else {
        model.markActive(profile)
      }
      model.finishAddAccount()
      await model.refreshUsage(for: profile)
    } catch {
      step = .failed(error.localizedDescription)
    }
  }

  private func stopProcess() {
    pollTask?.cancel()
    if let process {
      model.excludedSessionPIDs.remove(process.processIdentifier)
      if process.isRunning { process.terminate() }
    }
    process = nil
  }
}
