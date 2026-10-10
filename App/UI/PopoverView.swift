import SwiftUI

struct PopoverView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header
      if let pending = model.pendingSwitch {
        PendingSwitchNotice(target: pending)
          .padding(.horizontal, 10)
          .padding(.bottom, 8)
      } else if let notice = model.notice {
        NoticeBanner(notice: notice)
          .padding(.horizontal, 10)
          .padding(.bottom, 8)
      }
      sectionTitle("Active")
      activeSection
      if !model.savedProfiles.isEmpty {
        sectionTitle("Saved")
          .padding(.top, 10)
        VStack(spacing: 2) {
          ForEach(model.savedProfiles) { profile in
            SavedAccountRow(profile: profile)
          }
        }
        .padding(.horizontal, 6)
      }
      Divider()
        .padding(.top, 8)
        .padding(.bottom, 4)
      footer
    }
    .frame(width: 360)
    .background(.regularMaterial)
    .onAppear {
      Task {
        await model.refreshSessions()
        await model.refreshLiveState()
      }
    }
  }

  private var header: some View {
    HStack {
      Text("Claude Code accounts")
        .font(.system(size: 13, weight: .semibold))
      Spacer()
      if model.runningSessions > 0 {
        HStack(spacing: 6) {
          Circle().fill(UsageTone.normal.color).frame(width: 7, height: 7)
          Text(sessionsText)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
      }
    }
    .padding(.horizontal, 14)
    .padding(.top, 12)
    .padding(.bottom, 8)
  }

  private var sessionsText: String {
    model.runningSessions == 1 ? "1 session running" : "\(model.runningSessions) sessions running"
  }

  private func sectionTitle(_ title: String) -> some View {
    Text(title.uppercased())
      .font(.system(size: 11, weight: .semibold))
      .kerning(0.4)
      .foregroundStyle(.secondary)
      .padding(.horizontal, 14)
      .padding(.bottom, 6)
  }

  @ViewBuilder
  private var activeSection: some View {
    if !model.liveSignedIn {
      NeedsSignInCard()
        .padding(.horizontal, 10)
    } else if let active = model.activeProfile {
      ActiveAccountCard(profile: active)
        .padding(.horizontal, 10)
    } else if let identity = model.liveIdentity {
      UnsavedActiveCard(identity: identity)
        .padding(.horizontal, 10)
    }
  }

  private var footer: some View {
    VStack(spacing: 1) {
      FooterButton(title: "Add account…", systemImage: "plus") {
        model.beginAddAccount()
        model.openAddAccountWindow?()
      }
      FooterButton(title: "Open Claude config folder", systemImage: "folder") {
        model.openConfigFolder()
      }
      SettingsLink {
        FooterRowLabel(title: "Settings…", systemImage: nil, shortcut: "⌘,")
      }
      .buttonStyle(FooterButtonStyle())
      .simultaneousGesture(TapGesture().onEnded { NSApp.activate(ignoringOtherApps: true) })
      FooterButton(title: "Quit", systemImage: nil, shortcut: "⌘Q") {
        NSApp.terminate(nil)
      }
      .keyboardShortcut("q")
    }
    .padding(.horizontal, 6)
    .padding(.bottom, 6)
  }
}

struct FooterButton: View {
  var title: String
  var systemImage: String?
  var shortcut: String?
  var action: () -> Void

  var body: some View {
    Button(action: action) {
      FooterRowLabel(title: title, systemImage: systemImage, shortcut: shortcut)
    }
    .buttonStyle(FooterButtonStyle())
  }
}

struct FooterRowLabel: View {
  var title: String
  var systemImage: String?
  var shortcut: String?

  var body: some View {
    HStack(spacing: 8) {
      Group {
        if let systemImage {
          Image(systemName: systemImage)
            .font(.system(size: 12, weight: .medium))
        } else {
          Color.clear
        }
      }
      .frame(width: 14, height: 14)
      Text(title)
      Spacer()
      if let shortcut {
        Text(shortcut)
          .foregroundStyle(.secondary)
      }
    }
    .font(.system(size: 13))
    .padding(.horizontal, 8)
    .padding(.vertical, 5)
    .contentShape(Rectangle())
  }
}

struct FooterButtonStyle: ButtonStyle {
  @State private var hovering = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(hovering ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
      .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Color.accentColor : Color.clear))
      .opacity(configuration.isPressed ? 0.7 : 1)
      .onHover { hovering = $0 }
  }
}

struct ActiveAccountCard: View {
  @Environment(AppModel.self) private var model
  var profile: AccountProfile

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        MonogramBadge(letter: profile.monogram, color: profile.color, size: 28)
        VStack(alignment: .leading, spacing: 1) {
          Text(profile.label).font(.system(size: 14, weight: .semibold))
          Text(profile.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        Spacer()
        Label("Active", systemImage: "checkmark")
          .font(.system(size: 11, weight: .semibold))
          .foregroundStyle(.tint)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(Capsule().fill(Color.accentColor.opacity(0.12)))
      }
      if let usage = profile.usage {
        usageRow(title: "5-hour session", percent: usage.fiveHourPercent, reset: usage.fiveHourResetText)
        usageRow(title: "Weekly", percent: usage.weeklyPercent, reset: usage.weeklyResetText)
      }
      HStack {
        Text(profile.usage?.updatedText ?? "Usage not loaded yet")
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
        Spacer()
        Button(model.isRefreshingUsage ? "Refreshing…" : "Refresh") {
          Task { await model.refreshUsage(for: profile) }
        }
        .buttonStyle(.plain)
        .font(.system(size: 11))
        .foregroundStyle(.tint)
        .disabled(model.isRefreshingUsage)
      }
    }
    .padding(12)
    .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
    .accessibilityElement(children: .combine)
  }

  private func usageRow(title: String, percent: Double, reset: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(title)
        Spacer()
        Text("\(Int(percent))% · \(reset)")
          .foregroundStyle(.secondary)
          .monospacedDigit()
      }
      .font(.system(size: 12))
      UsageBar(percent: percent)
    }
  }
}

struct UnsavedActiveCard: View {
  @Environment(AppModel.self) private var model
  var identity: LiveIdentity

  var body: some View {
    HStack(spacing: 10) {
      MonogramBadge(letter: String(identity.email.prefix(1)).uppercased(), color: .graphite, size: 28)
      VStack(alignment: .leading, spacing: 1) {
        Text(identity.email).font(.system(size: 13, weight: .semibold))
        Text("Signed in, not saved yet").font(.system(size: 12)).foregroundStyle(.secondary)
      }
      Spacer()
      Button("Save as account…") { model.beginSaveLiveSignIn() }
        .controlSize(.small)
    }
    .padding(12)
    .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
  }
}

struct NeedsSignInCard: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    HStack(spacing: 10) {
      MonogramBadge(letter: "!", color: .graphite, size: 28, dashed: true)
      VStack(alignment: .leading, spacing: 1) {
        Text("Claude Code needs sign-in").font(.system(size: 13, weight: .semibold))
        Text(model.activeProfile.map { "Restore \($0.label) or sign in." } ?? "No valid sign-in was found.")
          .font(.system(size: 12)).foregroundStyle(.secondary)
      }
      Spacer()
      if let active = model.activeProfile, !active.signInExpired {
        Button("Restore") { model.requestSwitch(to: active) }
          .controlSize(.small)
      } else {
        Button("Sign in…") {
          model.beginAddAccount()
          model.openAddAccountWindow?()
        }
        .controlSize(.small)
      }
    }
    .padding(12)
    .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
  }
}
