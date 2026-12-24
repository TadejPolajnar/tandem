import Foundation

struct AccountSwitcher {
  var store: ClaudeCodeStore
  var vault: VaultKeychain

  func saveLiveSignIn(into profile: AccountProfile, retryRefused: Bool) async throws -> AccountProfile {
    let live = try await store.readLiveSignIn()
    guard profile.matches(live.identity) else { return profile }
    try vault.store(live.credential, for: profile.id, retryRefused: retryRefused)
    var updated = profile
    updated.oauthAccount = live.identity.oauthAccount
    updated.plan = live.credential.planName
    updated.organizationName = live.identity.organizationName
    updated.signInExpired = false
    updated.lastSavedAt = Date()
    return updated
  }

  func apply(_ target: AccountProfile, backupCount: Int) async throws {
    let credential = try vault.load(for: target.id)
    _ = try store.backupConfig(keeping: backupCount)
    let previousAccount = store.readOAuthAccount()
    let previousPayload: [String: Any]?
    do {
      previousPayload = try await store.readKeychainPayload()
    } catch ClaudeCodeError.keychainMissing {
      previousPayload = nil
    }
    do {
      try await store.writeCredential(credential)
      try store.writeIdentity(target.oauthAccount)
      try await verify(target: target, credential: credential)
    } catch {
      do {
        try store.writeIdentity(previousAccount)
        if let previousPayload {
          try await store.writeKeychainPayload(previousPayload)
        } else {
          try await store.removeCredential()
        }
      } catch let rollbackError {
        throw ClaudeCodeError.rollbackFailed(rollbackError.localizedDescription)
      }
      throw error
    }
    store.writeStatusLine(profile: target)
  }

  private func verify(target: AccountProfile, credential: CredentialPayload) async throws {
    let identity = store.readIdentity()
    let written = try await store.readCredential()
    guard let identity, target.matches(identity), written.accessToken == credential.accessToken else {
      throw ClaudeCodeError.verificationFailed
    }
  }
}
