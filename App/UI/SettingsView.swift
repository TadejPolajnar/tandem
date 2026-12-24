import SwiftUI

struct SettingsView: View {
  var body: some View {
    TabView {
      GeneralSettingsView()
        .tabItem { Label("General", systemImage: "gearshape") }
      AccountsSettingsView()
        .tabItem { Label("Accounts", systemImage: "person.2") }
      ShortcutsSettingsView()
        .tabItem { Label("Shortcuts", systemImage: "keyboard") }
      UsageSettingsView()
        .tabItem { Label("Usage", systemImage: "chart.bar") }
      AdvancedSettingsView()
        .tabItem { Label("Advanced", systemImage: "chevron.left.forwardslash.chevron.right") }
    }
    .frame(width: 560)
    .frame(minHeight: 420)
  }
}

struct GeneralSettingsView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var settings = model.settings
    Form {
      Section("Startup") {
        Toggle("Launch at login", isOn: $settings.launchAtLogin)
        Picker("Menu bar shows", selection: $settings.menuBarStyle) {
          ForEach(MenuBarStyle.allCases) { style in Text(style.title).tag(style) }
        }
      }
      Section("Switching") {
        Picker("If Claude Code sessions are running", selection: $settings.runningSessionsPolicy) {
          ForEach(RunningSessionsPolicy.allCases) { policy in Text(policy.title).tag(policy) }
        }
        .pickerStyle(.segmented)
        Toggle(isOn: $settings.saveLiveBeforeSwitch) {
          Text("Save the live sign-in before every switch")
          Text("Claude Code renews its tokens while you work. Without this, a saved copy can go stale.")
        }
        Toggle(isOn: $settings.perTerminalMode) {
          Text("Separate account per terminal")
          Text("Clicking an account opens a Terminal with its own Claude config folder instead of switching the global sign-in. Each folder holds a copy of that account's tokens in a credentials file.")
        }
      }
      Section("Alerts") {
        LabeledContent("Notify when the active account reaches") {
          HStack {
            Slider(value: Binding(get: { Double(settings.alertThreshold) }, set: { settings.alertThreshold = Int($0) }), in: 50...100, step: 5) {
              Text("Alert threshold")
            }
            .labelsHidden()
            .frame(width: 140)
            Text("\(settings.alertThreshold)%")
              .monospacedDigit()
              .frame(width: 40, alignment: .trailing)
          }
        }
        Toggle("Notify when a saved sign-in expires", isOn: $settings.notifyOnExpiry)
        Toggle("Offer to save new sign-ins made outside the app", isOn: $settings.offerToSaveNewSignIns)
      }
    }
    .formStyle(.grouped)
    .onAppear { settings.refreshLaunchAtLogin() }
  }
}

struct AccountsSettingsView: View {
  @Environment(AppModel.self) private var model
  @State private var editing: AccountProfile?

  var body: some View {
    VStack(spacing: 0) {
      List {
        ForEach(model.profiles) { profile in
          HStack(spacing: 10) {
            MonogramBadge(letter: profile.monogram, color: profile.color, size: 24)
            VStack(alignment: .leading, spacing: 1) {
              Text(profile.label).font(.system(size: 13, weight: .medium))
              Text(profile.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            if profile.id == model.activeProfileID {
              Text("Active").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tint)
            }
            if profile.signInExpired {
              Text("Sign-in expired").font(.system(size: 11)).foregroundStyle(UsageTone.warning.color)
            }
            Button("Edit…") { editing = profile }
              .controlSize(.small)
          }
          .padding(.vertical, 4)
        }
        .onMove { model.move(from: $0, to: $1) }
      }
      Divider()
      HStack {
        Button("Add account…", systemImage: "plus") {
          model.beginAddAccount()
          model.openAddAccountWindow?()
        }
        Spacer()
        Text("Drag to reorder.").font(.system(size: 11)).foregroundStyle(.secondary)
      }
      .padding(10)
    }
    .sheet(item: $editing) { profile in
      AccountEditSheet(profile: profile)
    }
  }
}

struct AccountEditSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  var profile: AccountProfile
  @State private var label = ""
  @State private var color: AccountColor = .blue
  @State private var digit = 0
  @State private var confirmingRemoval = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Edit \(profile.label)").font(.headline)
      Form {
        TextField("Label", text: $label)
        Picker("Color", selection: $color) {
          ForEach(AccountColor.allCases) { Text($0.title).tag($0) }
        }
        Picker("Shortcut", selection: $digit) {
          Text("None").tag(0)
          ForEach(1...9, id: \.self) { Text("⌥⇧\($0)").tag($0) }
        }
        LabeledContent("Email", value: profile.email)
        LabeledContent("Organization", value: profile.organizationName)
        LabeledContent("Plan", value: profile.plan)
      }
      HStack {
        Button("Remove account…", role: .destructive) { confirmingRemoval = true }
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          model.rename(profile, to: label)
          if let current = model.profiles.first(where: { $0.id == profile.id }) {
            model.setColor(color, for: current)
          }
          if let current = model.profiles.first(where: { $0.id == profile.id }) {
            model.setShortcut(digit == 0 ? nil : digit, for: current)
          }
          dismiss()
        }
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding(20)
    .frame(width: 380)
    .onAppear {
      label = profile.label
      color = profile.color
      digit = profile.shortcutDigit ?? 0
    }
    .alert("Remove \(profile.label)?", isPresented: $confirmingRemoval) {
      Button("Remove", role: .destructive) {
        model.remove(profile)
        dismiss()
      }
      Button("Cancel", role: .cancel) {}
    }
  }
}

struct ShortcutsSettingsView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var settings = model.settings
    Form {
      Section {
        ForEach(model.profiles) { profile in
          Picker(selection: Binding(get: { profile.shortcutDigit ?? 0 }, set: { model.setShortcut($0 == 0 ? nil : $0, for: profile) })) {
            Text("None").tag(0)
            ForEach(1...9, id: \.self) { Text("⌥⇧\($0)").tag($0) }
          } label: {
            HStack(spacing: 8) {
              MonogramBadge(letter: profile.monogram, color: profile.color, size: 20)
              Text(profile.label)
            }
          }
        }
      } header: {
        Text("Global shortcuts")
      } footer: {
        if model.unregisteredShortcuts.isEmpty {
          Text("Shortcuts use Option-Shift and a digit, and work from any app. Giving a digit to one account removes it from any other.")
        } else {
          Text("macOS refused to register ⌥⇧\(model.unregisteredShortcuts.map(String.init).joined(separator: ", ⌥⇧")). Another app may own the combination.")
        }
      }
      Section {
        Toggle(isOn: $settings.allowURLSwitching) {
          Text("Allow tandem:// links to switch accounts")
          Text("Any app or web page can open a link, so leave this off unless you use the URL scheme or the switcher command.")
        }
        LabeledContent("URL scheme", value: "tandem://use/<account>")
        LabeledContent("Shortcuts app", value: "Switch Claude Code account")
        LabeledContent("Command line", value: "switcher use <account>")
      } header: {
        Text("Other ways to switch")
      }
    }
    .formStyle(.grouped)
  }
}

struct UsageSettingsView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var settings = model.settings
    Form {
      Section {
        ForEach(model.profiles) { profile in
          VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
              MonogramBadge(letter: profile.monogram, color: profile.color, size: 20)
              Text(profile.label).font(.system(size: 13, weight: .medium))
              Spacer()
              Text(profile.usage?.updatedText ?? "Not loaded").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if let usage = profile.usage {
              usageLine("5-hour", percent: usage.fiveHourPercent, reset: usage.fiveHourResetText)
              usageLine("Weekly", percent: usage.weeklyPercent, reset: usage.weeklyResetText)
            }
          }
          .padding(.vertical, 2)
        }
        Button(model.isRefreshingUsage ? "Refreshing…" : "Refresh all") { Task { await model.refreshAllUsage() } }
          .disabled(model.isRefreshingUsage)
      } header: {
        Text("Accounts")
      }
      Section("Polling") {
        Stepper("Active account every \(settings.activeUsagePollMinutes) min", value: $settings.activeUsagePollMinutes, in: 1...60)
        Stepper("Saved accounts every \(settings.savedUsagePollMinutes) min", value: $settings.savedUsagePollMinutes, in: 5...240, step: 5)
        Text("Changes to polling intervals apply after the app restarts.")
          .font(.system(size: 11)).foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
  }

  private func usageLine(_ title: String, percent: Double, reset: String) -> some View {
    HStack(spacing: 8) {
      Text(title).font(.system(size: 12)).frame(width: 50, alignment: .leading)
      UsageBar(percent: percent)
      Text("\(Int(percent))% · \(reset)").font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
        .frame(width: 140, alignment: .trailing)
    }
  }
}

struct AdvancedSettingsView: View {
  @Environment(AppModel.self) private var model
  @State private var installMessage: String?

  var body: some View {
    @Bindable var settings = model.settings
    Form {
      Section("Switching") {
        Stepper("Sessions count as idle after \(settings.idleSeconds) s without transcript changes", value: $settings.idleSeconds, in: 5...300, step: 5)
        Stepper("Keep the last \(settings.backupCount) backups of ~/.claude.json", value: $settings.backupCount, in: 1...50)
        Stepper("Save the live sign-in every \(settings.liveSaveMinutes) min", value: $settings.liveSaveMinutes, in: 1...60)
        Button("Show backups folder") { NSWorkspace.shared.open(model.store.backupsDirectory) }
      }
      Section {
        LabeledContent("Status line file", value: model.store.statusLineDirectory.appendingPathComponent("active").path)
        LabeledContent("Per-terminal configs", value: model.store.configsDirectory.path)
        Button("Install command-line tool…") { installTool() }
        if let installMessage {
          Text(installMessage).font(.system(size: 11)).foregroundStyle(.secondary)
        }
      } header: {
        Text("Integrations")
      } footer: {
        Text("The switcher tool supports use, list, current, and env. Per-terminal config folders hold a plain credentials file; check that your Claude Code version reads it.")
      }
      Section {
        ForEach(model.compatibility.checks) { check in
          LabeledContent {
            Text(check.detail).font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
          } label: {
            Label(check.title, systemImage: check.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
              .foregroundStyle(check.passed ? UsageTone.normal.color : UsageTone.critical.color)
          }
        }
        Button("Run check again") { Task { await model.runCompatibilityCheck() } }
      } header: {
        Text("Compatibility")
      } footer: {
        Text("Claude Code's Keychain layout, oauthAccount shape, and usage endpoint are undocumented and can change with any release.")
      }
    }
    .formStyle(.grouped)
    .task {
      if model.compatibility.checkedAt == nil { await model.runCompatibilityCheck() }
    }
  }

  private func installTool() {
    guard let source = Bundle.main.url(forResource: "switcher", withExtension: nil) else {
      installMessage = "The bundled tool was not found."
      return
    }
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "switcher"
    panel.directoryURL = URL(fileURLWithPath: "/usr/local/bin")
    panel.message = "Choose where to put the switcher command. A folder on your PATH, such as /usr/local/bin or ~/.local/bin, works best."
    NSApp.activate(ignoringOtherApps: true)
    guard panel.runModal() == .OK, let destination = panel.url else { return }
    do {
      if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
      try FileManager.default.copyItem(at: source, to: destination)
      try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destination.path)
      installMessage = "Installed to \(destination.path)"
    } catch {
      installMessage = error.localizedDescription
    }
  }
}
