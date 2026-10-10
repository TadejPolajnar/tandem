import AppKit
import SwiftUI

@main
struct TandemApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
  @State private var model = AppModel.shared

  var body: some Scene {
    MenuBarExtra {
      PopoverView()
        .environment(model)
    } label: {
      MenuBarLabel()
        .environment(model)
    }
    .menuBarExtraStyle(.window)

    Window("Add a Claude account", id: WindowID.addAccount) {
      AddAccountView()
        .environment(model)
    }
    .windowResizability(.contentSize)
    .defaultPosition(.center)

    Settings {
      SettingsView()
        .environment(model)
    }
  }
}

enum WindowID {
  static let addAccount = "add-account"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    AppModel.shared.start()
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls { AppModel.shared.handle(url: url) }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    false
  }
}
