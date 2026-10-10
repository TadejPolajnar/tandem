import SwiftUI

struct MonogramBadge: View {
  var letter: String
  var color: AccountColor
  var size: CGFloat
  var dashed = false

  var body: some View {
    ZStack {
      if dashed {
        Circle()
          .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5]))
          .foregroundStyle(.tertiary)
      } else {
        Circle().fill(color.color)
      }
      Text(letter)
        .font(.system(size: size * 0.46, weight: .bold))
        .foregroundStyle(dashed ? AnyShapeStyle(.secondary) : AnyShapeStyle(.white))
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}

struct UsageBar: View {
  var percent: Double
  var height: CGFloat = 6

  var body: some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Capsule().fill(Color.primary.opacity(0.08))
        Capsule()
          .fill(UsageTone(percent: percent).color)
          .frame(width: max(proxy.size.width * min(percent, 100) / 100, height))
      }
    }
    .frame(height: height)
    .accessibilityHidden(true)
  }
}
