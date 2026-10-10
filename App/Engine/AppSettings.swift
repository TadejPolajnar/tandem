import Foundation
import ServiceManagement

enum MenuBarStyle: String, CaseIterable, Identifiable {
  case monogram, quotaRing

  var id: String { rawValue }
  var title: String {
    switch self {
    case .monogram: return "Monogram"
    case .quotaRing: return "Quota ring"
    }
  }
}

enum RunningSessionsPolicy: String, CaseIterable, Identifiable {
  case ask, waitUntilIdle, switchNow

  var id: String { rawValue }
  var title: String {
    switch self {
    case .ask: return "Ask"
    case .waitUntilIdle: return "Wait until idle"
    case .switchNow: return "Switch now"
    }
  }
}

@Observable
final class AppSettings {
  private let defaults: UserDefaults

  var menuBarStyle: MenuBarStyle { didSet { defaults.set(menuBarStyle.rawValue, forKey: "menuBarStyle") } }
  var runningSessionsPolicy: RunningSessionsPolicy { didSet { defaults.set(runningSessionsPolicy.rawValue, forKey: "runningSessionsPolicy") } }
  var saveLiveBeforeSwitch: Bool { didSet { defaults.set(saveLiveBeforeSwitch, forKey: "saveLiveBeforeSwitch") } }
  var perTerminalMode: Bool { didSet { defaults.set(perTerminalMode, forKey: "perTerminalMode") } }
  var alertThreshold: Int { didSet { defaults.set(alertThreshold, forKey: "alertThreshold") } }
  var notifyOnExpiry: Bool { didSet { defaults.set(notifyOnExpiry, forKey: "notifyOnExpiry") } }
  var offerToSaveNewSignIns: Bool { didSet { defaults.set(offerToSaveNewSignIns, forKey: "offerToSaveNewSignIns") } }
  var idleSeconds: Int { didSet { defaults.set(idleSeconds, forKey: "idleSeconds") } }
  var backupCount: Int { didSet { defaults.set(backupCount, forKey: "backupCount") } }
  var activeUsagePollMinutes: Int { didSet { defaults.set(activeUsagePollMinutes, forKey: "activeUsagePollMinutes") } }
  var savedUsagePollMinutes: Int { didSet { defaults.set(savedUsagePollMinutes, forKey: "savedUsagePollMinutes") } }
  var liveSaveMinutes: Int { didSet { defaults.set(liveSaveMinutes, forKey: "liveSaveMinutes") } }
  var dismissedLiveEmail: String { didSet { defaults.set(dismissedLiveEmail, forKey: "dismissedLiveEmail") } }
  var allowURLSwitching: Bool { didSet { defaults.set(allowURLSwitching, forKey: "allowURLSwitching") } }

  var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
    didSet {
      guard launchAtLogin != oldValue else { return }
      do {
        if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
      } catch {
        NSLog("Launch at login change failed: \(error)")
      }
      launchAtLogin = SMAppService.mainApp.status == .enabled
    }
  }

  func refreshLaunchAtLogin() {
    launchAtLogin = SMAppService.mainApp.status == .enabled
  }

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    defaults.register(defaults: [
      "menuBarStyle": MenuBarStyle.monogram.rawValue,
      "runningSessionsPolicy": RunningSessionsPolicy.ask.rawValue,
      "saveLiveBeforeSwitch": true,
      "perTerminalMode": false,
      "alertThreshold": 90,
      "notifyOnExpiry": true,
      "offerToSaveNewSignIns": true,
      "idleSeconds": 20,
      "backupCount": 10,
      "activeUsagePollMinutes": 3,
      "savedUsagePollMinutes": 15,
      "liveSaveMinutes": 5,
      "dismissedLiveEmail": "",
      "allowURLSwitching": false,
    ])
    menuBarStyle = MenuBarStyle(rawValue: defaults.string(forKey: "menuBarStyle") ?? "") ?? .monogram
    runningSessionsPolicy = RunningSessionsPolicy(rawValue: defaults.string(forKey: "runningSessionsPolicy") ?? "") ?? .ask
    saveLiveBeforeSwitch = defaults.bool(forKey: "saveLiveBeforeSwitch")
    perTerminalMode = defaults.bool(forKey: "perTerminalMode")
    alertThreshold = defaults.integer(forKey: "alertThreshold")
    notifyOnExpiry = defaults.bool(forKey: "notifyOnExpiry")
    offerToSaveNewSignIns = defaults.bool(forKey: "offerToSaveNewSignIns")
    idleSeconds = defaults.integer(forKey: "idleSeconds")
    backupCount = defaults.integer(forKey: "backupCount")
    activeUsagePollMinutes = defaults.integer(forKey: "activeUsagePollMinutes")
    savedUsagePollMinutes = defaults.integer(forKey: "savedUsagePollMinutes")
    liveSaveMinutes = defaults.integer(forKey: "liveSaveMinutes")
    dismissedLiveEmail = defaults.string(forKey: "dismissedLiveEmail") ?? ""
    allowURLSwitching = defaults.bool(forKey: "allowURLSwitching")
  }
}
