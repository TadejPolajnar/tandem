import SwiftUI

struct UsageSnapshot: Codable, Equatable {
  var fiveHourPercent: Double
  var fiveHourResetsAt: Date?
  var weeklyPercent: Double
  var weeklyResetsAt: Date?
  var fetchedAt: Date

  var tightestPercent: Double { max(fiveHourPercent, weeklyPercent) }
  var tightestText: String {
    let window = weeklyPercent >= fiveHourPercent ? "weekly" : "5-hour"
    return "\(Int(tightestPercent))% \(window)"
  }

  var summaryText: String {
    "5-hour: \(Int(fiveHourPercent))% · \(fiveHourResetText)\nWeekly: \(Int(weeklyPercent))% · \(weeklyResetText)"
  }

  var fiveHourResetText: String {
    guard let resetsAt = fiveHourResetsAt else { return "not started" }
    let remaining = resetsAt.timeIntervalSinceNow
    if remaining <= 0 { return "resets now" }
    let hours = Int(remaining) / 3600
    let minutes = (Int(remaining) % 3600) / 60
    if hours > 0 { return "resets in \(hours)h \(minutes)m" }
    return "resets in \(minutes)m"
  }

  var weeklyResetText: String {
    guard let resetsAt = weeklyResetsAt else { return "not started" }
    let formatter = DateFormatter()
    formatter.dateFormat = "EEE"
    return "resets \(formatter.string(from: resetsAt))"
  }

  var fiveHourResetClock: String {
    guard let resetsAt = fiveHourResetsAt else { return "" }
    return resetsAt.formatted(date: .omitted, time: .shortened)
  }

  var updatedText: String {
    let seconds = Int(-fetchedAt.timeIntervalSinceNow)
    if seconds < 60 { return "Usage updated just now" }
    let minutes = seconds / 60
    if minutes < 60 { return "Usage updated \(minutes) min ago" }
    return "Usage updated \(minutes / 60) h ago"
  }
}

enum UsageTone {
  case normal, warning, critical

  init(percent: Double) {
    if percent >= 90 {
      self = .critical
    } else if percent >= 70 {
      self = .warning
    } else {
      self = .normal
    }
  }

  var nsColor: NSColor {
    switch self {
    case .normal: return NSColor(red: 0.18, green: 0.52, blue: 0.25, alpha: 1)
    case .warning: return NSColor(red: 0.76, green: 0.42, blue: 0.04, alpha: 1)
    case .critical: return NSColor(red: 0.76, green: 0.16, blue: 0.12, alpha: 1)
    }
  }

  var color: Color { Color(nsColor: nsColor) }
}
