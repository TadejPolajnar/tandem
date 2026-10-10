import AppIntents
import Foundation

struct AccountEntity: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Claude Code account"
  static var defaultQuery = AccountQuery()

  var id: UUID
  var label: String
  var email: String

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(label)", subtitle: "\(email)")
  }

  init(profile: AccountProfile) {
    id = profile.id
    label = profile.label
    email = profile.email
  }
}

struct AccountQuery: EntityQuery {
  @MainActor
  func entities(for identifiers: [UUID]) async throws -> [AccountEntity] {
    AppModel.shared.profiles.filter { identifiers.contains($0.id) }.map(AccountEntity.init)
  }

  @MainActor
  func suggestedEntities() async throws -> [AccountEntity] {
    AppModel.shared.profiles.map(AccountEntity.init)
  }
}

struct SwitchAccountIntent: AppIntent {
  static var title: LocalizedStringResource = "Switch Claude Code account"
  static var description = IntentDescription("Switches the account Claude Code is signed in as.")
  static var openAppWhenRun = false

  @Parameter(title: "Account")
  var account: AccountEntity

  static var parameterSummary: some ParameterSummary {
    Summary("Switch Claude Code to \(\.$account)")
  }

  @MainActor
  func perform() async throws -> some IntentResult & ProvidesDialog {
    let model = AppModel.shared
    guard let profile = model.profiles.first(where: { $0.id == account.id }) else {
      return .result(dialog: "That account is no longer saved.")
    }
    guard !profile.signInExpired else {
      return .result(dialog: "\(profile.label) needs to sign in again first.")
    }
    await model.performSwitch(to: profile)
    if case .error(let message)? = model.notice {
      return .result(dialog: "Switch failed: \(message)")
    }
    guard model.activeProfileID == profile.id, model.liveSignedIn else {
      return .result(dialog: "The switch did not complete.")
    }
    return .result(dialog: "Claude Code now uses \(profile.label).")
  }
}

struct CurrentAccountIntent: AppIntent {
  static var title: LocalizedStringResource = "Get current Claude Code account"
  static var openAppWhenRun = false

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
    let label = AppModel.shared.activeProfile?.label ?? AppModel.shared.liveIdentity?.email ?? "none"
    return .result(value: label, dialog: "Claude Code is using \(label).")
  }
}

struct TandemShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SwitchAccountIntent(),
      phrases: ["Switch Claude Code account in \(.applicationName)"],
      shortTitle: "Switch account",
      systemImageName: "person.2"
    )
    AppShortcut(
      intent: CurrentAccountIntent(),
      phrases: ["Current Claude Code account in \(.applicationName)"],
      shortTitle: "Current account",
      systemImageName: "person"
    )
  }
}
