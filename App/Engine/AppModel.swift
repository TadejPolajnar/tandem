import AppKit
import Foundation

enum PopoverNotice: Equatable {
  case switched(to: AccountProfile, from: AccountProfile?)
  case unsavedSignIn(LiveIdentity)
  case queued(AccountProfile)
  case error(String)
}

@MainActor
@Observable
final class AppModel {
  static let shared = AppModel()

  let settings = AppSettings()
  let store = ClaudeCodeStore()
  let vault = VaultKeychain()
  let usageService = UsageService()
  let notifications = NotificationService()
  let profileStore: ProfileStore
  let switcher: AccountSwitcher
  let terminal: TerminalLauncher

  var profiles: [AccountProfile] = []
  var activeProfileID: UUID?
  var previousProfileID: UUID?
  var liveIdentity: LiveIdentity?
  var liveSignedIn = false
  var runningSessions = 0
  var pendingSwitch: AccountProfile?
  var queuedSwitch: AccountProfile? { didSet { updateSessionPolling() } }
  var isSwitching = false
  var notice: PopoverNotice?
  var compatibility = CompatibilityReport()
  var addAccountSession: AddAccountSession?
  var excludedSessionPIDs: Set<Int32> = []
  var isRefreshingUsage = false
  var unregisteredShortcuts: [Int] = []

  @ObservationIgnored private var hotkeys: HotkeyManager?
  @ObservationIgnored private var watcher: ConfigWatcher?
  @ObservationIgnored private var timers: [Timer] = []
  @ObservationIgnored private var sessionTimer: Timer?
  @ObservationIgnored private var isPopoverVisible = false
  @ObservationIgnored private var registeredShortcuts: [Int: UUID]?
  @ObservationIgnored private var alertedWindow: String?
  @ObservationIgnored private var notifiedUnsavedEmail: String?
  @ObservationIgnored private var started = false
  @ObservationIgnored private var switchQueue: Task<Void, Never>?
  @ObservationIgnored var openAddAccountWindow: (() -> Void)?
  @ObservationIgnored var closeAddAccountWindow: (() -> Void)?

  var activeProfile: AccountProfile? {
    profiles.first { $0.id == activeProfileID }
  }

  var savedProfiles: [AccountProfile] {
    profiles.filter { $0.id != activeProfileID }
  }

  var sessionMonitor: SessionMonitor {
    SessionMonitor(projectsDirectory: store.projectsDirectory, excludedPIDs: excludedSessionPIDs)
  }

  init() {
    profileStore = ProfileStore(directory: store.appSupportDirectory)
    switcher = AccountSwitcher(store: store, vault: vault)
    terminal = TerminalLauncher(store: store, vault: vault)
    let (document, unreadableCopy) = profileStore.load()
    profiles = document.profiles
    activeProfileID = document.activeProfileID
    previousProfileID = document.previousProfileID
    if let unreadableCopy {
      notice = .error("The saved account list could not be read. It was moved to \(unreadableCopy.lastPathComponent).")
    }
  }

  func start() {
    guard !started else { return }
    started = true
    try? store.ensureAppSupportDirectory()
    notifications.configure()
    notifications.onSwitch = { [weak self] id in
      guard let self, let profile = self.profiles.first(where: { $0.id == id }) else { return }
      self.requestSwitch(to: profile)
    }
    notifications.onSaveNewSignIn = { [weak self] in self?.beginSaveLiveSignIn() }
    hotkeys = HotkeyManager()
    registerHotkeys()
    watcher = ConfigWatcher(url: store.configURL) { [weak self] in
      Task { await self?.configChanged() }
    }
    schedule(seconds: Double(settings.activeUsagePollMinutes * 60)) { await $0.refreshActiveUsage() }
    schedule(seconds: Double(settings.savedUsagePollMinutes * 60)) { await $0.checkSavedSignIns() }
    schedule(seconds: Double(settings.liveSaveMinutes * 60)) { await $0.saveLiveSignInNow() }
    Task {
      await refreshLiveState()
      await refreshActiveUsage()
      await checkSavedSignIns(includingExpired: true)
    }
  }

  private func schedule(seconds: TimeInterval, _ action: @escaping (AppModel) async -> Void) {
    timers.append(repeatingTimer(seconds: max(seconds, 30), action))
  }

  private func repeatingTimer(seconds: TimeInterval, _ action: @escaping (AppModel) async -> Void) -> Timer {
    let timer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: true) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        await action(self)
      }
    }
    timer.tolerance = seconds / 10
    return timer
  }

  func popoverVisibilityChanged(_ visible: Bool) {
    isPopoverVisible = visible
    updateSessionPolling()
    guard visible else { return }
    Task {
      await refreshSessions()
      await refreshLiveState()
    }
  }

  private func updateSessionPolling() {
    guard isPopoverVisible || queuedSwitch != nil else {
      sessionTimer?.invalidate()
      sessionTimer = nil
      return
    }
    guard sessionTimer == nil else { return }
    sessionTimer = repeatingTimer(seconds: 15) { await $0.refreshSessions() }
  }

  func registerHotkeys() {
    guard let hotkeys else { return }
    let shortcuts = Dictionary(profiles.compactMap { profile in profile.shortcutDigit.map { ($0, profile.id) } }) { $1 }
    guard shortcuts != registeredShortcuts else { return }
    registeredShortcuts = shortcuts
    var handlers: [Int: () -> Void] = [:]
    for (digit, id) in shortcuts {
      handlers[digit] = { [weak self] in
        guard let self, let current = self.profile(id: id) else { return }
        self.requestSwitch(to: current)
      }
    }
    unregisteredShortcuts = hotkeys.setDigitShortcuts(handlers)
  }

  // MARK: - Persistence

  func persist() {
    profileStore.save(ProfileDocument(profiles: profiles, activeProfileID: activeProfileID, previousProfileID: previousProfileID))
    registerHotkeys()
  }

  func profile(id: UUID) -> AccountProfile? {
    profiles.first { $0.id == id }
  }

  func update(_ profile: AccountProfile) {
    guard let index = profiles.firstIndex(where: { $0.id == profile.id }), profiles[index] != profile else { return }
    profiles[index] = profile
    persist()
  }

  func rename(_ profile: AccountProfile, to label: String) {
    let trimmed = label.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return }
    var updated = profile
    updated.label = trimmed
    update(updated)
    if updated.id == activeProfileID { store.writeStatusLine(profile: updated) }
  }

  func setColor(_ color: AccountColor, for profile: AccountProfile) {
    var updated = profile
    updated.color = color
    update(updated)
  }

  func setShortcut(_ digit: Int?, for profile: AccountProfile) {
    if let digit {
      for other in profiles where other.id != profile.id && other.shortcutDigit == digit {
        var cleared = other
        cleared.shortcutDigit = nil
        update(cleared)
      }
    }
    guard var updated = self.profile(id: profile.id) else { return }
    updated.shortcutDigit = digit
    update(updated)
  }

  func move(from source: IndexSet, to destination: Int) {
    profiles.move(fromOffsets: source, toOffset: destination)
    persist()
  }

  func remove(_ profile: AccountProfile) {
    do {
      try vault.remove(for: profile.id)
    } catch {
      notice = .error("\(profile.label) was not removed, because its saved sign-in could not be deleted: \(error.localizedDescription)")
      return
    }
    terminal.removeConfigDirectory(for: profile)
    profiles.removeAll { $0.id == profile.id }
    if activeProfileID == profile.id { activeProfileID = nil }
    if previousProfileID == profile.id { previousProfileID = nil }
    persist()
    store.writeStatusLine(profile: liveSignedIn ? activeProfile : nil)
  }

  /// Saves a captured sign-in as a new account, or updates the account that already matches it.
  func addProfile(from live: LiveSignIn, label: String, color: AccountColor, shortcutDigit: Int?) throws -> AccountProfile {
    if let existing = profiles.first(where: { $0.matches(live.identity) }) {
      return try updateSignIn(of: existing, with: live, label: label, color: color, shortcutDigit: shortcutDigit)
    }
    let profile = AccountProfile(
      id: UUID(),
      label: label,
      color: color,
      shortcutDigit: nil,
      email: live.identity.email,
      organizationName: live.identity.organizationName,
      plan: live.credential.planName,
      accountUUID: live.identity.accountUUID,
      organizationUUID: live.identity.organizationUUID,
      oauthAccount: live.identity.oauthAccount,
      signInExpired: false,
      lastSavedAt: Date(),
      usage: nil
    )
    try vault.store(live.credential, for: profile.id)
    profiles.append(profile)
    setShortcut(shortcutDigit, for: profile)
    return self.profile(id: profile.id) ?? profile
  }

  func updateSignIn(of profile: AccountProfile, with live: LiveSignIn, label: String, color: AccountColor, shortcutDigit: Int?) throws -> AccountProfile {
    var updated = profile
    updated.label = label
    updated.color = color
    updated.email = live.identity.email
    updated.organizationName = live.identity.organizationName
    updated.plan = live.credential.planName
    updated.accountUUID = live.identity.accountUUID
    updated.organizationUUID = live.identity.organizationUUID
    updated.oauthAccount = live.identity.oauthAccount
    updated.signInExpired = false
    updated.lastSavedAt = Date()
    try vault.store(live.credential, for: updated.id)
    update(updated)
    setShortcut(shortcutDigit, for: updated)
    return self.profile(id: updated.id) ?? updated
  }

  func markActive(_ profile: AccountProfile) {
    if activeProfileID != profile.id { previousProfileID = activeProfileID }
    activeProfileID = profile.id
    persist()
    store.writeStatusLine(profile: profile)
    Task { await refreshLiveState() }
  }

  // MARK: - Live state

  /// Claude Code rewrites its config several times a minute while sessions run, almost never to change the account.
  private func configChanged() async {
    let identity = await readIdentity()
    guard identity != liveIdentity || !liveSignedIn else { return }
    await refreshLiveState()
  }

  private func readIdentity() async -> LiveIdentity? {
    await Task.detached { [store] in store.readIdentity() }.value
  }

  func refreshLiveState() async {
    let identity = await readIdentity()
    let credential = try? await store.readCredential()
    let signedIn = identity != nil && credential != nil
    if liveIdentity != identity { liveIdentity = identity }
    if liveSignedIn != signedIn { liveSignedIn = signedIn }
    guard let identity, liveSignedIn else {
      store.writeStatusLine(profile: nil)
      return
    }
    if let match = profiles.first(where: { $0.matches(identity) }) {
      if activeProfileID != match.id {
        previousProfileID = activeProfileID
        activeProfileID = match.id
        persist()
      }
      store.writeStatusLine(profile: match)
      if case .unsavedSignIn = notice { notice = nil }
      return
    }
    store.writeStatusLine(profile: nil)
    guard addAccountSession == nil, settings.offerToSaveNewSignIns, settings.dismissedLiveEmail != identity.email else { return }
    notice = .unsavedSignIn(identity)
    if notifiedUnsavedEmail != identity.email {
      notifiedUnsavedEmail = identity.email
      notifications.post(
        id: "new-sign-in",
        category: NotificationKind.newSignIn,
        title: "New sign-in detected",
        body: "Claude Code is now signed in as \(identity.email), which isn't saved yet."
      )
    }
  }

  func dismissUnsavedSignIn() {
    if case .unsavedSignIn(let identity) = notice { settings.dismissedLiveEmail = identity.email }
    notice = nil
  }

  func refreshSessions() async {
    let count = await sessionMonitor.runningSessionPIDs().count
    if runningSessions != count { runningSessions = count }
    if let queued = queuedSwitch, await isIdle() {
      queuedSwitch = nil
      if let current = profile(id: queued.id) { await performSwitch(to: current) }
    }
  }

  private func isIdle() async -> Bool {
    let pids = await sessionMonitor.runningSessionPIDs()
    runningSessions = pids.count
    if pids.isEmpty { return true }
    return await sessionMonitor.transcriptsAreIdle(for: settings.idleSeconds)
  }

  // MARK: - Switching

  /// Row click: switches the global sign-in, or opens a terminal when per-terminal mode is on.
  func activate(_ profile: AccountProfile) {
    if settings.perTerminalMode {
      openTerminal(as: profile)
    } else {
      requestSwitch(to: profile)
    }
  }

  func requestSwitch(to profile: AccountProfile) {
    guard !isSwitching else { return }
    guard profile.id != activeProfileID || !liveSignedIn else { return }
    guard !profile.signInExpired else {
      beginReSignIn(profile)
      openAddAccountWindow?()
      return
    }
    Task {
      await refreshSessions()
      if runningSessions == 0 {
        await performSwitch(to: profile)
        return
      }
      switch settings.runningSessionsPolicy {
      case .ask:
        pendingSwitch = profile
        notice = nil
      case .waitUntilIdle:
        queueSwitch(profile)
      case .switchNow:
        await performSwitch(to: profile)
      }
    }
  }

  func confirmPendingSwitch(now: Bool) {
    guard let pending = pendingSwitch, let profile = profile(id: pending.id) else {
      pendingSwitch = nil
      return
    }
    pendingSwitch = nil
    if now {
      Task { await performSwitch(to: profile) }
    } else {
      queueSwitch(profile)
    }
  }

  func cancelPendingSwitch() {
    pendingSwitch = nil
    queuedSwitch = nil
    if case .queued = notice { notice = nil }
  }

  private func queueSwitch(_ profile: AccountProfile) {
    queuedSwitch = profile
    notice = .queued(profile)
  }

  /// Runs one switch or restore at a time, in order.
  private func exclusive(_ operation: @escaping @MainActor () async -> Void) async {
    let previous = switchQueue
    let task = Task { @MainActor in
      await previous?.value
      await operation()
    }
    switchQueue = task
    await task.value
  }

  func performSwitch(to profile: AccountProfile) async {
    await exclusive { [self] in
      isSwitching = true
      defer { isSwitching = false }
      let from = activeProfile
      do {
        if settings.saveLiveBeforeSwitch, let from, let saved = try? await switcher.saveLiveSignIn(into: from, retryRefused: true) {
          update(saved)
        }
        try await switcher.apply(profile, backupCount: settings.backupCount)
        previousProfileID = from?.id
        activeProfileID = profile.id
        persist()
        notice = .switched(to: profile, from: from?.id == profile.id ? nil : from)
        await refreshLiveState()
        await refreshActiveUsage()
      } catch {
        notice = .error(error.localizedDescription)
      }
    }
  }

  func restore(_ profile: AccountProfile) async {
    await exclusive { [self] in
      isSwitching = true
      defer { isSwitching = false }
      do {
        try await switcher.apply(profile, backupCount: settings.backupCount)
        activeProfileID = profile.id
        persist()
        await refreshLiveState()
      } catch {
        notice = .error(error.localizedDescription)
      }
    }
  }

  func undoLastSwitch() {
    guard case .switched(_, let from) = notice, let from, let target = profile(id: from.id) else { return }
    notice = nil
    Task { await performSwitch(to: target) }
  }

  func saveLiveSignInNow() async {
    guard let active = activeProfile else { return }
    if let saved = try? await switcher.saveLiveSignIn(into: active, retryRefused: false) {
      update(saved)
    }
  }

  // MARK: - Usage

  func refreshActiveUsage() async {
    guard let active = activeProfile, liveSignedIn else { return }
    await refreshUsage(for: active)
  }

  func refreshUsage(for profile: AccountProfile) async {
    isRefreshingUsage = true
    defer { isRefreshingUsage = false }
    let credential: CredentialPayload?
    if profile.id == activeProfileID {
      credential = try? await store.readCredential()
    } else {
      credential = try? vault.load(for: profile.id)
    }
    guard let credential else { return }
    do {
      let usage = try await usageService.fetchUsage(accessToken: credential.accessToken)
      guard var current = self.profile(id: profile.id) else { return }
      current.usage = usage
      current.signInExpired = false
      update(current)
      if current.id == activeProfileID { evaluateLimitAlert(for: current) }
    } catch UsageError.unauthorized where profile.id != activeProfileID {
      await renew(profile, credential: credential)
    } catch {
      NSLog("Usage refresh failed for \(profile.label): \(error.localizedDescription)")
    }
  }

  func refreshAllUsage() async {
    for profile in profiles { await refreshUsage(for: profile) }
  }

  func checkSavedSignIns(includingExpired: Bool = false) async {
    for profile in savedProfiles where includingExpired || !profile.signInExpired {
      let credential: CredentialPayload
      do {
        credential = try await Task.detached { [vault] in try vault.load(for: profile.id, retryRefused: false) }.value
      } catch VaultError.missing {
        markExpired(profile)
        continue
      } catch {
        NSLog("Saved sign-in not readable for \(profile.label): \(error.localizedDescription)")
        continue
      }
      if credential.isAccessTokenExpired {
        await renew(profile, credential: credential)
      } else {
        await refreshUsage(for: profile)
      }
    }
  }

  /// Marks the account expired only when the token endpoint rejects its refresh token. Network trouble is not expiry.
  private func renew(_ profile: AccountProfile, credential: CredentialPayload) async {
    do {
      let renewed = try await usageService.refresh(credential)
      try vault.store(renewed, for: profile.id)
      guard var current = self.profile(id: profile.id) else { return }
      current.signInExpired = false
      current.plan = renewed.planName
      if let usage = try? await usageService.fetchUsage(accessToken: renewed.accessToken) {
        current.usage = usage
      }
      update(current)
    } catch UsageError.unauthorized {
      markExpired(profile)
    } catch {
      NSLog("Token renewal postponed for \(profile.label): \(error.localizedDescription)")
    }
  }

  private func markExpired(_ profile: AccountProfile) {
    guard var current = self.profile(id: profile.id), !current.signInExpired else { return }
    current.signInExpired = true
    update(current)
    guard settings.notifyOnExpiry else { return }
    notifications.post(
      id: "expired-\(profile.id.uuidString)",
      category: NotificationKind.expired,
      title: "\(profile.label) needs to sign in again",
      body: "Its saved sign-in expired after a long time unused."
    )
  }

  private func evaluateLimitAlert(for profile: AccountProfile) {
    guard let usage = profile.usage, usage.fiveHourPercent >= Double(settings.alertThreshold) else { return }
    let windowKey = "\(profile.id.uuidString)-\(usage.fiveHourResetsAt?.timeIntervalSince1970 ?? 0)"
    guard alertedWindow != windowKey else { return }
    alertedWindow = windowKey
    let suggestion = savedProfiles
      .filter { !$0.signInExpired && ($0.usage?.tightestPercent ?? 100) < Double(settings.alertThreshold) }
      .min { ($0.usage?.tightestPercent ?? 100) < ($1.usage?.tightestPercent ?? 100) }
    var body = "Resets at \(usage.fiveHourResetClock)."
    var info: [String: String] = [:]
    if let suggestion, let left = suggestion.usage.map({ Int(100 - $0.tightestPercent) }) {
      body += " \(suggestion.label) has \(left)% left."
      info["profileID"] = suggestion.id.uuidString
    }
    notifications.post(
      id: "limit-\(windowKey)",
      category: NotificationKind.limit,
      title: "\(profile.label): \(Int(usage.fiveHourPercent))% of the 5-hour limit used",
      body: body,
      userInfo: info
    )
  }

  // MARK: - Add account

  func beginAddAccount() {
    guard addAccountSession == nil else { return }
    let session = AddAccountSession(model: self)
    addAccountSession = session
    Task { await session.start() }
  }

  func beginReSignIn(_ profile: AccountProfile) {
    guard addAccountSession == nil else { return }
    let session = AddAccountSession(model: self, reSignIn: profile)
    addAccountSession = session
    Task { await session.start() }
  }

  func beginSaveLiveSignIn() {
    guard addAccountSession == nil else {
      openAddAccountWindow?()
      return
    }
    Task {
      guard let live = try? await store.readLiveSignIn() else { return }
      addAccountSession = AddAccountSession(model: self, capturedLive: live)
      notice = nil
      openAddAccountWindow?()
    }
  }

  func addAccountWindowClosed() {
    guard let session = addAccountSession, !session.isFinished else { return }
    Task { await session.cancel() }
  }

  func finishAddAccount() {
    addAccountSession = nil
    closeAddAccountWindow?()
  }

  // MARK: - Integrations

  func openConfigFolder() {
    NSWorkspace.shared.open(store.claudeDirectory)
  }

  func openTerminal(as profile: AccountProfile) {
    do {
      try terminal.openTerminal(for: profile)
    } catch {
      notice = .error(error.localizedDescription)
    }
  }

  func copyShellCommand(for profile: AccountProfile) {
    do {
      _ = try terminal.prepareConfigDirectory(for: profile)
    } catch {
      notice = .error(error.localizedDescription)
      return
    }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(terminal.shellCommand(for: profile), forType: .string)
  }

  /// `tandem://use/<account>` switches through the normal running-sessions policy. Any app or web page
  /// can open a URL, so the scheme stays off until the user turns it on in Settings.
  func handle(url: URL) {
    guard url.scheme == "tandem", url.host == "use" else { return }
    guard settings.allowURLSwitching else {
      notice = .error("A tandem:// link tried to switch accounts. Allow links in Settings → Shortcuts to use them.")
      return
    }
    let name = url.pathComponents.dropFirst().first ?? ""
    if let profile = profile(named: name) { requestSwitch(to: profile) }
  }

  func profile(named name: String) -> AccountProfile? {
    profiles.first { $0.slug == name.lowercased() || $0.label.caseInsensitiveCompare(name) == .orderedSame || $0.id.uuidString == name.uppercased() }
  }

  func runCompatibilityCheck() async {
    compatibility = await CompatibilityReport.run(store: store)
  }

  // MARK: - Menu bar

  var menuBarDimmed: Bool { isSwitching || queuedSwitch != nil }

  var menuBarBadge: StatusItemRenderer.Badge {
    guard liveSignedIn else { return .needsSignIn }
    let letter: String
    let color: NSColor
    if let active = activeProfile {
      letter = active.monogram
      color = active.color.nsColor
    } else if let liveIdentity {
      letter = String(liveIdentity.email.prefix(1)).uppercased()
      color = AccountColor.graphite.nsColor
    } else {
      return .none
    }
    if settings.menuBarStyle == .quotaRing {
      return .ring(letter, color, percent: activeProfile?.usage?.fiveHourPercent ?? 0)
    }
    return .monogram(letter, color)
  }

  var menuBarPercentText: String? {
    guard liveSignedIn, let usage = activeProfile?.usage, usage.fiveHourPercent >= Double(settings.alertThreshold) else { return nil }
    return "\(Int(usage.fiveHourPercent))%"
  }
}
