import SwiftUI

struct PendingSwitchNotice: View {
  @Environment(AppModel.self) private var model
  var target: AccountProfile

  private var message: String {
    let count = model.runningSessions
    let prefix = count == 1 ? "1 Claude Code session is" : "\(count) Claude Code sessions are"
    let current = model.activeProfile?.label ?? "the current account"
    return "\(prefix) running. Their next turn will run as \(target.label), not \(current)."
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .top, spacing: 8) {
        Image(systemName: "exclamationmark.triangle")
          .foregroundStyle(UsageTone.warning.color)
          .accessibilityHidden(true)
        Text(message)
          .font(.system(size: 12))
      }
      HStack(spacing: 6) {
        Spacer()
        Button("Cancel") { model.cancelPendingSwitch() }
        Button("Switch when idle") { model.confirmPendingSwitch(now: false) }
        Button("Switch now") { model.confirmPendingSwitch(now: true) }
          .keyboardShortcut(.defaultAction)
      }
      .controlSize(.small)
    }
    .padding(10)
    .background(RoundedRectangle(cornerRadius: 9).fill(UsageTone.warning.color.opacity(0.12)))
    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(UsageTone.warning.color.opacity(0.5)))
  }
}

struct NoticeBanner: View {
  @Environment(AppModel.self) private var model
  var notice: PopoverNotice

  var body: some View {
    HStack(spacing: 8) {
      Text(text)
        .font(.system(size: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
      actions
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 8)
    .background(RoundedRectangle(cornerRadius: 8).fill(tint.opacity(0.12)))
  }

  private var text: String {
    switch notice {
    case .switched(let to, _):
      return "Switched to \(to.label). The next turn of every session uses it."
    case .unsavedSignIn(let identity):
      return "Claude Code is signed in as \(identity.email), which isn't saved yet."
    case .queued(let target):
      return "Switching to \(target.label) when running sessions go idle."
    case .error(let message):
      return message
    }
  }

  private var tint: Color {
    switch notice {
    case .switched, .unsavedSignIn: return .accentColor
    case .queued: return UsageTone.warning.color
    case .error: return UsageTone.critical.color
    }
  }

  @ViewBuilder
  private var actions: some View {
    switch notice {
    case .switched(_, let from):
      if from != nil {
        linkButton("Undo") { model.undoLastSwitch() }
      } else {
        linkButton("OK") { model.notice = nil }
      }
    case .unsavedSignIn:
      linkButton("Save as account…") { model.beginSaveLiveSignIn() }
      linkButton("Ignore") { model.dismissUnsavedSignIn() }
    case .queued:
      linkButton("Cancel") { model.cancelPendingSwitch() }
    case .error:
      linkButton("Dismiss") { model.notice = nil }
    }
  }

  private func linkButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(title, action: action)
      .buttonStyle(.plain)
      .font(.system(size: 12, weight: .semibold))
      .foregroundStyle(.tint)
  }
}
