import SwiftUI

struct SavedAccountRow: View {
  @Environment(AppModel.self) private var model
  var profile: AccountProfile
  @State private var hovering = false
  @State private var renaming = false
  @State private var newLabel = ""
  @State private var confirmingRemoval = false

  var body: some View {
    Group {
      if profile.signInExpired {
        expiredRow
      } else {
        Button {
          model.activate(profile)
        } label: {
          rowContent
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.settings.perTerminalMode ? "Open Terminal as \(profile.label)" : "Switch to \(profile.label)")
      }
    }
    .background(RoundedRectangle(cornerRadius: 7).fill(hovering && !profile.signInExpired ? Color.primary.opacity(0.05) : Color.clear))
    .onHover { hovering = $0 }
    .contextMenu { contextMenu }
    .alert("Rename \(profile.label)", isPresented: $renaming) {
      TextField("Label", text: $newLabel)
      Button("Save") { model.rename(profile, to: newLabel) }
      Button("Cancel", role: .cancel) {}
    }
    .alert("Remove \(profile.label)?", isPresented: $confirmingRemoval) {
      Button("Remove", role: .destructive) { model.remove(profile) }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("The saved sign-in for \(profile.email) is deleted from the Keychain. Claude Code itself is not signed out.")
    }
  }

  private var rowContent: some View {
    HStack(spacing: 10) {
      Circle()
        .strokeBorder(Color.secondary, lineWidth: 1.5)
        .frame(width: 14, height: 14)
      MonogramBadge(letter: profile.monogram, color: profile.color, size: 22)
      VStack(alignment: .leading, spacing: 1) {
        Text(profile.label).font(.system(size: 13, weight: .medium))
        Text(profile.subtitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer(minLength: 8)
      VStack(alignment: .trailing, spacing: 4) {
        Text(profile.usage?.tightestText ?? "—")
          .font(.system(size: 11))
          .foregroundStyle(.secondary)
          .monospacedDigit()
        UsageBar(percent: profile.usage?.tightestPercent ?? 0, height: 4)
          .frame(width: 48)
      }
      .help(profile.usage?.summaryText ?? "Usage not loaded yet")
      Text(profile.shortcutText ?? "")
        .font(.system(size: 11, design: .monospaced))
        .foregroundStyle(.secondary)
        .frame(width: 34, alignment: .trailing)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .frame(minHeight: 44)
    .contentShape(Rectangle())
  }

  private var expiredRow: some View {
    HStack(spacing: 10) {
      Circle()
        .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 2]))
        .foregroundStyle(.tertiary)
        .frame(width: 14, height: 14)
      MonogramBadge(letter: profile.monogram, color: .graphite, size: 22)
      VStack(alignment: .leading, spacing: 1) {
        Text(profile.label).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
        Text("Sign-in expired").font(.system(size: 12)).foregroundStyle(UsageTone.warning.color)
      }
      Spacer(minLength: 8)
      Button("Sign in again") {
        model.beginReSignIn(profile)
        model.openAddAccountWindow?()
      }
      .controlSize(.small)
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .frame(minHeight: 44)
  }

  @ViewBuilder
  private var contextMenu: some View {
    Button("Switch to \(profile.label)") { model.requestSwitch(to: profile) }
      .disabled(profile.signInExpired)
    Divider()
    Button("Rename…") {
      newLabel = profile.label
      renaming = true
    }
    Picker("Color", selection: Binding(get: { profile.color }, set: { model.setColor($0, for: profile) })) {
      ForEach(AccountColor.allCases) { color in
        Text(color.title).tag(color)
      }
    }
    Picker("Shortcut", selection: Binding(get: { profile.shortcutDigit ?? 0 }, set: { model.setShortcut($0 == 0 ? nil : $0, for: profile) })) {
      Text("None").tag(0)
      ForEach(1...9, id: \.self) { digit in
        Text("⌥⇧\(digit)").tag(digit)
      }
    }
    Divider()
    Button("Refresh usage") { Task { await model.refreshUsage(for: profile) } }
    Button("Sign in again…") {
      model.beginReSignIn(profile)
      model.openAddAccountWindow?()
    }
    Button("Open Terminal as \(profile.label)") { model.openTerminal(as: profile) }
    Button("Copy shell command for this account") { model.copyShellCommand(for: profile) }
    Divider()
    Button("Remove account…", role: .destructive) { confirmingRemoval = true }
  }
}
