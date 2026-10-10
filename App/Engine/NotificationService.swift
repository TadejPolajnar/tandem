import Foundation
import UserNotifications

enum NotificationKind {
  static let limit = "LIMIT"
  static let newSignIn = "NEW_SIGN_IN"
  static let expired = "EXPIRED"
  static let switchAction = "SWITCH"
  static let saveAction = "SAVE"
  static let dismissAction = "DISMISS"
}

@MainActor
final class NotificationService: NSObject, UNUserNotificationCenterDelegate {
  var onSwitch: ((UUID) -> Void)?
  var onSaveNewSignIn: (() -> Void)?

  func configure() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    let switchAction = UNNotificationAction(identifier: NotificationKind.switchAction, title: "Switch", options: [])
    let dismiss = UNNotificationAction(identifier: NotificationKind.dismissAction, title: "Dismiss", options: [])
    let save = UNNotificationAction(identifier: NotificationKind.saveAction, title: "Save as account…", options: [.foreground])
    let ignore = UNNotificationAction(identifier: NotificationKind.dismissAction, title: "Ignore", options: [])
    center.setNotificationCategories([
      UNNotificationCategory(identifier: NotificationKind.limit, actions: [switchAction, dismiss], intentIdentifiers: []),
      UNNotificationCategory(identifier: NotificationKind.newSignIn, actions: [save, ignore], intentIdentifiers: []),
      UNNotificationCategory(identifier: NotificationKind.expired, actions: [], intentIdentifiers: []),
    ])
    center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
  }

  func post(id: String, category: String, title: String, body: String, userInfo: [String: String] = [:]) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    content.categoryIdentifier = category
    content.userInfo = userInfo
    let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
    UNUserNotificationCenter.current().add(request)
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    let action = response.actionIdentifier
    let profileID = (response.notification.request.content.userInfo["profileID"] as? String).flatMap(UUID.init)
    let category = response.notification.request.content.categoryIdentifier
    await MainActor.run {
      switch category {
      case NotificationKind.limit:
        if action == NotificationKind.switchAction, let profileID {
          onSwitch?(profileID)
        }
      case NotificationKind.newSignIn:
        if action == NotificationKind.saveAction || action == UNNotificationDefaultActionIdentifier {
          onSaveNewSignIn?()
        }
      default:
        break
      }
    }
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
    [.banner, .sound]
  }
}
