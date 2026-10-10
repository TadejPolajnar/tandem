import SwiftUI

enum AccountColor: String, Codable, CaseIterable, Identifiable {
  case blue, green, purple, orange, pink, graphite

  var id: String { rawValue }

  var title: String {
    switch self {
    case .blue: return "Blue"
    case .green: return "Green"
    case .purple: return "Purple"
    case .orange: return "Orange"
    case .pink: return "Pink"
    case .graphite: return "Graphite"
    }
  }

  var nsColor: NSColor {
    switch self {
    case .blue: return NSColor(red: 0.18, green: 0.44, blue: 0.92, alpha: 1)
    case .green: return NSColor(red: 0.12, green: 0.48, blue: 0.27, alpha: 1)
    case .purple: return NSColor(red: 0.43, green: 0.27, blue: 0.79, alpha: 1)
    case .orange: return NSColor(red: 0.76, green: 0.25, blue: 0.05, alpha: 1)
    case .pink: return NSColor(red: 0.72, green: 0.20, blue: 0.48, alpha: 1)
    case .graphite: return NSColor(red: 0.37, green: 0.37, blue: 0.39, alpha: 1)
    }
  }

  var color: Color { Color(nsColor: nsColor) }

  static func next(after used: [AccountColor]) -> AccountColor {
    allCases.first { !used.contains($0) } ?? allCases[used.count % allCases.count]
  }
}
