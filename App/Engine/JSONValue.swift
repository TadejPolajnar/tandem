import Foundation

enum JSONValue: Codable, Equatable {
  case string(String)
  case number(Double)
  case bool(Bool)
  case null
  case array([JSONValue])
  case object([String: JSONValue])

  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: JSONValue].self))
    }
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .bool(let value): try container.encode(value)
    case .null: try container.encodeNil()
    case .array(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    }
  }

  init?(any: Any) {
    switch any {
    case let value as String: self = .string(value)
    case let value as NSNumber:
      if CFGetTypeID(value) == CFBooleanGetTypeID() {
        self = .bool(value.boolValue)
      } else {
        self = .number(value.doubleValue)
      }
    case is NSNull: self = .null
    case let value as [Any]: self = .array(value.compactMap { JSONValue(any: $0) })
    case let value as [String: Any]:
      var object: [String: JSONValue] = [:]
      for (key, item) in value {
        if let converted = JSONValue(any: item) { object[key] = converted }
      }
      self = .object(object)
    default: return nil
    }
  }

  var anyValue: Any {
    switch self {
    case .string(let value): return value
    case .number(let value):
      if value == value.rounded(), abs(value) < 9_007_199_254_740_992 { return Int64(value) }
      return value
    case .bool(let value): return value
    case .null: return NSNull()
    case .array(let value): return value.map(\.anyValue)
    case .object(let value): return value.mapValues(\.anyValue)
    }
  }

  subscript(key: String) -> JSONValue? {
    if case .object(let object) = self { return object[key] }
    return nil
  }

  var stringValue: String? {
    if case .string(let value) = self { return value }
    return nil
  }

  var doubleValue: Double? {
    if case .number(let value) = self { return value }
    return nil
  }

  var boolValue: Bool? {
    if case .bool(let value) = self { return value }
    return nil
  }
}
