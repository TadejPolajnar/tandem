import SwiftUI

struct AddAccountView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Group {
      if let session = model.addAccountSession {
        AddAccountContent(session: session)
      } else {
        VStack(spacing: 12) {
          Text("No sign-in in progress.")
            .foregroundStyle(.secondary)
          Button("Add a Claude account") {
            model.beginAddAccount()
          }
        }
        .padding(30)
      }
    }
    .frame(width: 440)
    .onDisappear { model.addAccountWindowClosed() }
  }
}

private struct AddAccountContent: View {
  @Environment(AppModel.self) private var model
  @Bindable var session: AddAccountSession

  var body: some View {
    switch session.step {
    case .savingCurrent, .waitingForBrowser, .failed:
      signInStep
    case .captured, .saving:
      nameStep
    }
  }

  private var signInStep: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 4) {
        Text(session.reSignInProfile.map { "Sign in again as \($0.label)" } ?? "Add a Claude account")
          .font(.system(size: 15, weight: .semibold))
        Text("Finish signing in in your browser. No terminal needed.")
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
      }
      VStack(alignment: .leading, spacing: 10) {
        progressRow(done: session.step != .savingCurrent, active: session.step == .savingCurrent, text: session.previousProfile.map { "Saved \($0.label)'s current sign-in" } ?? "Backed up the current sign-in")
        progressRow(done: false, active: session.step == .waitingForBrowser, text: "Waiting for browser sign-in…")
        progressRow(done: false, active: false, text: "Save the new account")
      }
      .padding(12)
      .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
      Text("Signing in replaces Claude Code's active credentials. The current account is backed up first and restored if you cancel.")
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
      if case .failed(let message) = session.step {
        Text(message).font(.system(size: 12)).foregroundStyle(UsageTone.critical.color)
      }
      if !session.processOutput.isEmpty {
        ScrollView {
          Text(session.processOutput)
            .font(.system(size: 11, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 90)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
      }
      HStack {
        Button("Open browser again") { session.openBrowserAgain() }
          .buttonStyle(.link)
          .disabled(session.step == .savingCurrent)
        Spacer()
        Button("Cancel") { Task { await session.cancel() } }
          .keyboardShortcut(.cancelAction)
      }
    }
    .padding(16)
  }

  private func progressRow(done: Bool, active: Bool, text: String) -> some View {
    HStack(spacing: 10) {
      if done {
        Image(systemName: "checkmark.circle.fill").foregroundStyle(UsageTone.normal.color)
      } else if active {
        ProgressView().controlSize(.small)
      } else {
        Image(systemName: "circle").foregroundStyle(.tertiary)
      }
      Text(text)
        .font(.system(size: 13, weight: active ? .semibold : .regular))
        .foregroundStyle(done || active ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
    }
    .frame(width: 16, alignment: .leading)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var nameStep: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 10) {
        MonogramBadge(letter: String(session.label.prefix(1)).uppercased(), color: session.color, size: 32)
        VStack(alignment: .leading, spacing: 1) {
          Text(session.captured?.identity.email ?? "").font(.system(size: 13, weight: .semibold))
          Text("\(session.captured?.identity.organizationName ?? "") · \(session.captured?.credential.planName ?? "")")
            .font(.system(size: 12)).foregroundStyle(.secondary)
        }
      }
      VStack(alignment: .leading, spacing: 6) {
        Text("Label").font(.system(size: 12, weight: .semibold))
        TextField("Label", text: $session.label)
          .textFieldStyle(.roundedBorder)
      }
      VStack(alignment: .leading, spacing: 6) {
        Text("Color").font(.system(size: 12, weight: .semibold))
        HStack(spacing: 10) {
          ForEach(AccountColor.allCases) { color in
            Button {
              session.color = color
            } label: {
              Circle()
                .fill(color.color)
                .frame(width: 24, height: 24)
                .overlay(Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 2).padding(-2))
                .overlay(Circle().strokeBorder(color.color, lineWidth: 2).padding(-4).opacity(session.color == color ? 1 : 0))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(color.title)
            .accessibilityAddTraits(session.color == color ? .isSelected : [])
          }
        }
        .padding(.leading, 4)
      }
      HStack {
        Text("Shortcut").font(.system(size: 12, weight: .semibold))
        Spacer()
        Picker("Shortcut", selection: Binding(get: { session.shortcutDigit ?? 0 }, set: { session.shortcutDigit = $0 == 0 ? nil : $0 })) {
          Text("None").tag(0)
          ForEach(1...9, id: \.self) { digit in Text("⌥⇧\(digit)").tag(digit) }
        }
        .labelsHidden()
        .frame(width: 90)
      }
      if session.reSignInProfile == nil, let previous = session.previousProfile {
        VStack(alignment: .leading, spacing: 6) {
          Text("After saving").font(.system(size: 12, weight: .semibold))
          Picker("After saving", selection: $session.afterSaving) {
            Text("Switch back to \(previous.label)").tag(AddAccountSession.AfterSaving.switchBack)
            Text("Make \(session.label.isEmpty ? "this account" : session.label) active").tag(AddAccountSession.AfterSaving.makeActive)
          }
          .pickerStyle(.radioGroup)
          .labelsHidden()
        }
      }
      HStack {
        Spacer()
        Button("Discard") { Task { await session.cancel() } }
          .keyboardShortcut(.cancelAction)
        Button("Save account") { Task { await session.save() } }
          .keyboardShortcut(.defaultAction)
          .disabled(session.step == .saving)
      }
    }
    .padding(16)
  }
}
