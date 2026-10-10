import AppKit

struct StatusItemRenderer {
  enum Badge {
    case monogram(String, NSColor)
    case ring(String, NSColor, percent: Double)
    case needsSignIn
    case none
  }

  static func compose(badge: Badge, percentText: String?, dimmed: Bool, glyphColor: NSColor) -> NSImage {
    let glyphWidth: CGFloat = 18
    let badgeWidth: CGFloat = 18
    let gap: CGFloat = 4
    let textFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    let textWidth: CGFloat = percentText.map { NSAttributedString(string: $0, attributes: [.font: textFont]).size().width + gap } ?? 0
    let size = NSSize(width: glyphWidth + gap + badgeWidth + textWidth, height: 18)
    return NSImage(size: size, flipped: false) { _ in
      NSGraphicsContext.current?.cgContext.setAlpha(dimmed ? 0.5 : 1)
      drawGlyph(color: glyphColor)
      drawBadge(badge, originX: glyphWidth + gap)
      if let percentText {
        let percent = Double(percentText.dropLast()) ?? 0
        let attributes: [NSAttributedString.Key: Any] = [.font: textFont, .foregroundColor: UsageTone(percent: percent).nsColor]
        let string = NSAttributedString(string: percentText, attributes: attributes)
        let bounds = string.size()
        string.draw(at: NSPoint(x: glyphWidth + gap + badgeWidth + gap, y: 9 - bounds.height / 2 + 0.5))
      }
      return true
    }
  }

  private static func drawGlyph(color: NSColor) {
    let path = NSBezierPath()
    path.appendOval(in: NSRect(x: 1.25, y: 4.5, width: 9, height: 9))
    path.appendOval(in: NSRect(x: 7.75, y: 4.5, width: 9, height: 9))
    path.lineWidth = 1.4
    color.setStroke()
    path.stroke()
  }

  private static func drawBadge(_ badge: Badge, originX: CGFloat) {
    let center = NSPoint(x: originX + 9, y: 9)
    switch badge {
    case .monogram(let letter, let color):
      drawDisc(center: center, radius: 7.5, color: color)
      drawLetter(letter, color: .white, center: center, size: 9.5)
    case .ring(let letter, let color, let percent):
      let track = NSBezierPath()
      track.appendArc(withCenter: center, radius: 7, startAngle: 0, endAngle: 360)
      track.lineWidth = 2.2
      NSColor.gray.withAlphaComponent(0.35).setStroke()
      track.stroke()
      let clamped = max(0, min(percent, 100))
      if clamped > 0 {
        let fill = NSBezierPath()
        fill.appendArc(withCenter: center, radius: 7, startAngle: 90, endAngle: 90 - 360 * clamped / 100, clockwise: true)
        fill.lineWidth = 2.2
        fill.lineCapStyle = .round
        UsageTone(percent: clamped).nsColor.setStroke()
        fill.stroke()
      }
      drawLetter(letter, color: color, center: center, size: 8.5)
    case .needsSignIn:
      let dashed = NSBezierPath(ovalIn: NSRect(x: originX + 2, y: 2, width: 13, height: 13))
      dashed.lineWidth = 1.5
      dashed.setLineDash([2.2, 1.6], count: 2, phase: 0)
      NSColor.gray.setStroke()
      dashed.stroke()
      let badgeCenter = NSPoint(x: originX + 14, y: 14)
      drawDisc(center: badgeCenter, radius: 4, color: UsageTone.warning.nsColor)
      drawLetter("!", color: .white, center: badgeCenter, size: 6.5)
    case .none:
      break
    }
  }

  private static func drawDisc(center: NSPoint, radius: CGFloat, color: NSColor) {
    let path = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    color.setFill()
    path.fill()
  }

  private static func drawLetter(_ letter: String, color: NSColor, center: NSPoint, size: CGFloat) {
    let attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: size, weight: .bold),
      .foregroundColor: color,
    ]
    let string = NSAttributedString(string: letter, attributes: attributes)
    let bounds = string.size()
    string.draw(at: NSPoint(x: center.x - bounds.width / 2, y: center.y - bounds.height / 2 + 0.5))
  }
}
