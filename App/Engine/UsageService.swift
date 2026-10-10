import Foundation

enum UsageError: LocalizedError {
  case unauthorized
  case network(String)
  case badResponse(Int)

  var errorDescription: String? {
    switch self {
    case .unauthorized: return "The sign-in was rejected."
    case .network(let detail): return "Network error: \(detail)"
    case .badResponse(let code): return "Request failed (\(code))."
    }
  }
}

struct RemoteProfile {
  var email: String
  var accountUUID: String
  var organizationUUID: String
}

struct UsageService {
  static let usageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
  static let profileURL = URL(string: "https://api.anthropic.com/api/oauth/profile")!
  static let tokenURLs = [
    URL(string: "https://platform.claude.com/v1/oauth/token")!,
    URL(string: "https://console.anthropic.com/v1/oauth/token")!,
  ]
  static let clientID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"

  var session = URLSession.shared

  func fetchUsage(accessToken: String) async throws -> UsageSnapshot {
    let data = try await get(Self.usageURL, accessToken: accessToken)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw UsageError.badResponse(0)
    }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter()
    func window(_ key: String) -> (Double, Date?) {
      guard let entry = object[key] as? [String: Any] else { return (0, nil) }
      let percent = (entry["utilization"] as? NSNumber)?.doubleValue ?? 0
      let reset = (entry["resets_at"] as? String).flatMap { formatter.date(from: $0) ?? plain.date(from: $0) }
      return (percent, reset)
    }
    let five = window("five_hour")
    let week = window("seven_day")
    return UsageSnapshot(fiveHourPercent: five.0, fiveHourResetsAt: five.1, weeklyPercent: week.0, weeklyResetsAt: week.1, fetchedAt: Date())
  }

  func fetchProfile(accessToken: String) async throws -> RemoteProfile {
    let data = try await get(Self.profileURL, accessToken: accessToken)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw UsageError.badResponse(0)
    }
    let account = object["account"] as? [String: Any] ?? [:]
    let organization = object["organization"] as? [String: Any] ?? [:]
    return RemoteProfile(
      email: account["email"] as? String ?? "",
      accountUUID: account["uuid"] as? String ?? "",
      organizationUUID: organization["uuid"] as? String ?? ""
    )
  }

  /// Throws `unauthorized` only when the token endpoint rejects the refresh token itself.
  func refresh(_ credential: CredentialPayload) async throws -> CredentialPayload {
    guard let refreshToken = credential.refreshToken, !credential.isRefreshTokenExpired else { throw UsageError.unauthorized }
    var body: [String: Any] = [
      "grant_type": "refresh_token",
      "refresh_token": refreshToken,
      "client_id": Self.clientID,
    ]
    if let scopes = credential.scopes, !scopes.isEmpty { body["scope"] = scopes.joined(separator: " ") }
    let payload = try JSONSerialization.data(withJSONObject: body)
    var lastError: UsageError = .badResponse(0)
    for url in Self.tokenURLs {
      var request = URLRequest(url: url)
      request.httpMethod = "POST"
      request.httpBody = payload
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.setValue("application/json", forHTTPHeaderField: "Accept")
      let data: Data
      let http: HTTPURLResponse
      do {
        let (received, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else { continue }
        data = received
        http = httpResponse
      } catch {
        lastError = .network(error.localizedDescription)
        continue
      }
      switch http.statusCode {
      case 200:
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessToken = object["access_token"] as? String else { throw UsageError.badResponse(200) }
        var renewed = credential
        renewed.accessToken = accessToken
        if let newRefresh = object["refresh_token"] as? String { renewed.refreshToken = newRefresh }
        if let expiresIn = (object["expires_in"] as? NSNumber)?.doubleValue {
          renewed.expiresAt = (Date().timeIntervalSince1970 + expiresIn) * 1000
        }
        if let scope = object["scope"] as? String, !scope.isEmpty { renewed.scopes = scope.split(separator: " ").map(String.init) }
        return renewed
      case 400, 401:
        throw UsageError.unauthorized
      case 404, 500...599:
        lastError = .badResponse(http.statusCode)
        continue
      default:
        throw UsageError.badResponse(http.statusCode)
      }
    }
    throw lastError
  }

  private func get(_ url: URL, accessToken: String) async throws -> Data {
    var request = URLRequest(url: url)
    request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
    request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: request)
    } catch {
      throw UsageError.network(error.localizedDescription)
    }
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    if code == 401 { throw UsageError.unauthorized }
    guard code == 200 else { throw UsageError.badResponse(code) }
    return data
  }
}
