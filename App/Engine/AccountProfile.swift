import Foundation

struct AccountProfile: Codable, Identifiable, Equatable {
  var id: UUID
  var label: String
  var color: AccountColor
  var shortcutDigit: Int?
  var email: String
  var organizationName: String
  var plan: String
  var accountUUID: String
  var organizationUUID: String
  var oauthAccount: JSONValue
  var signInExpired: Bool
  var lastSavedAt: Date?
  var usage: UsageSnapshot?

  var monogram: String {
    String(label.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
  }

  var subtitle: String { "\(email) · \(plan)" }

  var shortcutText: String? {
    guard let shortcutDigit else { return nil }
    return "⌥⇧\(shortcutDigit)"
  }

  var slug: String {
    let ascii = label.lowercased().unicodeScalars.map { scalar -> Character in
      scalar.isASCII && (scalar.properties.isAlphabetic || ("0"..."9").contains(scalar)) ? Character(scalar) : "-"
    }
    let joined = String(ascii).split(separator: "-").joined(separator: "-")
    return joined.isEmpty ? id.uuidString.lowercased() : joined
  }

  /// Same user and, when both sides know it, the same organization. One user can belong to several organizations.
  func matches(_ identity: LiveIdentity) -> Bool {
    let sameUser: Bool
    if !accountUUID.isEmpty, !identity.accountUUID.isEmpty {
      sameUser = accountUUID == identity.accountUUID
    } else {
      sameUser = email.caseInsensitiveCompare(identity.email) == .orderedSame
    }
    guard sameUser else { return false }
    if organizationUUID.isEmpty || identity.organizationUUID.isEmpty { return true }
    return organizationUUID == identity.organizationUUID
  }
}

struct LiveIdentity: Equatable {
  var email: String
  var accountUUID: String
  var organizationUUID: String
  var organizationName: String
  var oauthAccount: JSONValue

  init?(oauthAccount: JSONValue) {
    guard let email = oauthAccount["emailAddress"]?.stringValue, !email.isEmpty else { return nil }
    self.email = email
    self.accountUUID = oauthAccount["accountUuid"]?.stringValue ?? ""
    self.organizationUUID = oauthAccount["organizationUuid"]?.stringValue ?? ""
    self.organizationName = oauthAccount["organizationName"]?.stringValue ?? ""
    self.oauthAccount = oauthAccount
  }
}

struct LiveSignIn: Equatable {
  var identity: LiveIdentity
  var credential: CredentialPayload
}
