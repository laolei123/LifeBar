import Foundation
@preconcurrency import UserNotifications
import UIKit

final class DigestNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // The foreground app already shows attention items; avoid duplicate alerts.
        completionHandler([])
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let route = response.notification.request.content.userInfo["route"] as? String
        if let route, let url = URL(string: route), LifeBarRoute(url: url) != nil {
            Task { @MainActor in UIApplication.shared.open(url) }
        }
        completionHandler()
    }
}
