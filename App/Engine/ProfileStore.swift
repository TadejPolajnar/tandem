import Foundation

struct ProfileDocument: Codable {
  var version = 1
  var profiles: [AccountProfile] = []
  var activeProfileID: UUID?
  var previousProfileID: UUID?
}

struct ProfileStore {
  var directory: URL

  var fileURL: URL { directory.appendingPathComponent("profiles.json") }

  /// Returns the document and, when the file exists but cannot be decoded, the path of the copy it was moved to.
  func load() -> (document: ProfileDocument, unreadableCopy: URL?) {
    guard let data = try? Data(contentsOf: fileURL) else { return (ProfileDocument(), nil) }
    if let document = try? decoder.decode(ProfileDocument.self, from: data) {
      return (document, nil)
    }
    let copy = directory.appendingPathComponent("profiles-unreadable-\(Int(Date().timeIntervalSince1970)).json")
    try? FileManager.default.moveItem(at: fileURL, to: copy)
    return (ProfileDocument(), copy)
  }

  func save(_ document: ProfileDocument) {
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    guard let data = try? encoder.encode(document) else { return }
    if !FileManager.default.createFile(atPath: fileURL.path, contents: data, attributes: [.posixPermissions: 0o600]) {
      try? data.write(to: fileURL, options: [.atomic])
    }
  }

  private var encoder: JSONEncoder {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return encoder
  }

  private var decoder: JSONDecoder {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }
}
