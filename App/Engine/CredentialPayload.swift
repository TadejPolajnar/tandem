import Foundation

struct CredentialPayload: Codable, Equatable {
  var raw: [String: JSONValue]

  static let keychainKey = "claudeAiOauth"

  init(raw: [String: JSONValue]) {
    self.raw = raw
  }

  init(from decoder: Decoder) throws {
    raw = try [String: JSONValue](from: decoder)
  }

  func encode(to encoder: Encoder) throws {
    try raw.encode(to: encoder)
  }

  var accessToken: String {
    get { raw["accessToken"]?.stringValue ?? "" }
    set { raw["accessToken"] = .string(newValue) }
  }

  var refreshToken: String? {
    get { raw["refreshToken"]?.stringValue }
    set { raw["refreshToken"] = newValue.map { .string($0) } }
  }

  var expiresAt: Double? {
    get { raw["expiresAt"]?.doubleValue }
    set { raw["expiresAt"] = newValue.map { .number($0) } }
  }

  var refreshTokenExpiresAt: Double? { raw["refreshTokenExpiresAt"]?.doubleValue }

  var scopes: [String]? {
    get {
      guard case .array(let items)? = raw["scopes"] else { return nil }
      return items.compactMap(\.stringValue)
    }
    set { raw["scopes"] = newValue.map { .array($0.map { .string($0) }) } }
  }

  var subscriptionType: String? { raw["subscriptionType"]?.stringValue }
  var rateLimitTier: String? { raw["rateLimitTier"]?.stringValue }

  var isUsable: Bool { !accessToken.isEmpty }

  var expiresDate: Date? {
    guard let expiresAt else { return nil }
    return Date(timeIntervalSince1970: expiresAt / 1000)
  }

  var isAccessTokenExpired: Bool {
    guard let expiresDate else { return false }
    return expiresDate.timeIntervalSinceNow < 60
  }

  var isRefreshTokenExpired: Bool {
    guard let refreshTokenExpiresAt else { return false }
    return Date(timeIntervalSince1970: refreshTokenExpiresAt / 1000) < Date()
  }

  var planName: String {
    if let tier = rateLimitTier?.lowercased() {
      if tier.contains("max_20x") { return "Max 20×" }
      if tier.contains("max_5x") { return "Max 5×" }
    }
    switch subscriptionType?.lowercased() {
    case "max": return "Max"
    case "pro": return "Pro"
    case "team": return "Team"
    case "enterprise": return "Enterprise"
    case let other?: return other.capitalized
    case nil: return "Unknown plan"
    }
  }
}
