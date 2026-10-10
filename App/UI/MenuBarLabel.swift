import SwiftUI

struct MenuBarLabel: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWindow) private var openWindow
  @Environment(\.dismissWindow) private var dismissWindow
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Image(nsImage: StatusItemRenderer.compose(
      badge: model.menuBarBadge,
      percentText: model.menuBarPercentText,
      dimmed: model.menuBarDimmed,
      glyphColor: colorScheme == .dark ? .white : .black
    ))
    .renderingMode(.original)
    .accessibilityLabel(accessibilityText)
    .onAppear {
      model.openAddAccountWindow = {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: WindowID.addAccount)
      }
      model.closeAddAccountWindow = {
        dismissWindow(id: WindowID.addAccount)
      }
    }
  }

  private var accessibilityText: String {
    guard model.liveSignedIn else { return "Claude Code needs sign-in" }
    guard let active = model.activeProfile else { return "Claude Code account not saved" }
    if let usage = active.usage {
      return "\(active.label), \(Int(usage.fiveHourPercent))% of 5-hour limit used"
    }
    return active.label
  }
}
