import Foundation
import UserNotifications
import UIKit

// Wire payload pushed by RealtimeGateway (api/src/realtime/realtime.gateway.ts) whenever a
// message is sent to this member — see messaging.service.ts `send()`.
struct IncomingSocketMessage: Codable {
    let type: String
    let peerId: String
    let peer: ThreadMember
    let message: ChatMessage
}

// Every other domain (setu, referrals, approvals, leads, broadcasts, cards) pushes this same
// shape over the same socket, distinguished only by the top-level `type` field being
// "notification" instead of "message" — see notifications.service.ts `notify()`.
struct IncomingAppNotification: Codable {
    let type: String
    let notification: AppNotification
}
// Peeked first on every incoming frame to decide which concrete shape to decode into.
private struct SocketEnvelope: Codable { let type: String }

extension Notification.Name {
    static let incomingMessage = Notification.Name("incomingMessage")
    static let incomingAppNotification = Notification.Name("incomingAppNotification")
}

// Raw WebSocket client (no external dependency needed — URLSessionWebSocketTask speaks plain
// WebSocket, matching the server's @nestjs/platform-ws gateway) that keeps a live connection
// open so new messages arrive instantly instead of via polling. Auto-reconnects with backoff.
final class MessageSocket: NSObject {
    static let shared = MessageSocket()

    private var task: URLSessionWebSocketTask?
    private var token: String?
    private var reconnectAttempt = 0
    private var manuallyClosed = true

    // Invoked on the main thread for every message pushed to this member.
    var onMessage: ((IncomingSocketMessage) -> Void)?
    // Invoked on the main thread for every cross-domain notification pushed to this member
    // (setu, referrals, approvals, leads, broadcasts, cards...).
    var onAppNotification: ((AppNotification) -> Void)?

    func connect(token: String) {
        self.token = token
        manuallyClosed = false
        open()
    }

    func disconnect() {
        manuallyClosed = true
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    private func open() {
        guard let token else { return }
        let base = AppConfig.apiBase.hasSuffix("/") ? String(AppConfig.apiBase.dropLast()) : AppConfig.apiBase
        let wsBase = base.replacingOccurrences(of: "https://", with: "wss://").replacingOccurrences(of: "http://", with: "ws://")
        guard let url = URL(string: wsBase) else { return }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let t = URLSession.shared.webSocketTask(with: req)
        task = t
        t.resume()
        reconnectAttempt = 0
        listen()
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .failure:
                self.scheduleReconnect()
            case .success(let message):
                if case .string(let text) = message, let data = text.data(using: .utf8),
                   let envelope = try? JSONDecoder().decode(SocketEnvelope.self, from: data) {
                    switch envelope.type {
                    case "message":
                        if let decoded = try? JSONDecoder().decode(IncomingSocketMessage.self, from: data) {
                            DispatchQueue.main.async { self.onMessage?(decoded) }
                        }
                    case "notification":
                        if let decoded = try? JSONDecoder().decode(IncomingAppNotification.self, from: data) {
                            DispatchQueue.main.async { self.onAppNotification?(decoded.notification) }
                        }
                    default: break
                    }
                }
                self.listen()
            }
        }
    }

    private func scheduleReconnect() {
        guard !manuallyClosed else { return }
        reconnectAttempt += 1
        let delay = min(Double(reconnectAttempt) * 2, 15)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.manuallyClosed else { return }
            self.open()
        }
    }
}

// Local (on-device) notifications for incoming messages. This does not need APNs/push
// certificates — it fires from the app process itself while the socket is connected, which
// covers foreground and short-lived-background delivery. True remote push (waking the app from
// a fully killed state) would need a separate Apple Push Notification setup.
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    func requestAuthorization() {
        UNUserNotificationCenter.current().delegate = self
        MeetingReminderScheduler.registerCategory()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            DispatchQueue.main.async { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    func notifyIncoming(_ incoming: IncomingSocketMessage) {
        let content = UNMutableNotificationContent()
        content.title = incoming.peer.name ?? "New message"
        content.body = Self.previewText(incoming.message)
        content.sound = .default
        let request = UNNotificationRequest(identifier: incoming.message.id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // Same foreground-banner mechanism as messages, generalized for setu/referral/approval/lead/
    // broadcast/card notifications — one banner path for every domain, not a new one per type.
    func notifyApp(_ n: AppNotification) {
        let content = UNMutableNotificationContent()
        content.title = n.title
        content.body = n.body ?? ""
        content.sound = .default
        content.userInfo = ["type": n.type]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: n.id, content: content, trigger: nil))
    }

    // Show the banner even while the app is in the foreground.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    // Outlook-style Snooze/Dismiss on a meeting reminder. Dismiss (and swiping away, and tapping
    // the notification itself) all need no special handling — only Snooze re-schedules anything.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.actionIdentifier == MeetingReminderScheduler.snoozeAction {
            MeetingReminderScheduler.handleSnooze(originalRequest: response.notification.request)
        }
        if response.notification.request.content.userInfo["type"] as? String == "AD_SIGNUP_INVITE" {
            NotificationCenter.default.post(name: .openAdSignup, object: nil)
        }
        completionHandler()
    }

    private static func previewText(_ m: ChatMessage) -> String {
        switch m.kind {
        case "IMAGE": return "📷 Photo"
        case "DOCUMENT": return "📄 Document"
        case "CONTACT": return "👤 Contact"
        case "LOCATION": return "📍 Location"
        default: return m.body ?? ""
        }
    }
}
