import Foundation
import UserNotifications

public final class NotificationManager: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    public var onNotificationClick: (@Sendable (String) -> Void)?

    public override init() {
        super.init()
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().delegate = self
        }
    }

    public func requestAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    public func notifyIfNeeded(previousState: SessionState?, session: AgentSession, enabled: Bool) {
        guard enabled,
              session.state.triggersNotification,
              previousState != session.state else {
            return
        }
        guard Bundle.main.bundleIdentifier != nil else { return }

        let content = UNMutableNotificationContent()
        let statusLabel = (session.state == .needsInput) ? "Richiede input" : "Turno interrotto"
        content.title = "\(session.provider.displayName) — \(statusLabel)"
        content.body = session.title
        content.sound = .default
        content.userInfo = ["sessionId": session.id]

        let request = UNNotificationRequest(
            identifier: "tastierino-\(session.id)-\(session.state.rawValue)",
            content: content,
            trigger: nil
        )
        TastierinoLogger.shared.log(.notify, "Sending notification for \(session.id) (\(session.state.rawValue))")
        UNUserNotificationCenter.current().add(request)
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let sessionID = response.notification.request.content.userInfo["sessionId"] as? String {
            onNotificationClick?(sessionID)
        }
        completionHandler()
    }
}
