import Foundation
import UserNotifications
import UIKit

@MainActor
final class Session: ObservableObject {
    @Published var member: Member?
    @Published var isLoggedIn = false
    let api = APIClient.shared
    let notifications = NotificationsStore(api: APIClient.shared)
    // The peer id of whatever ConversationView is currently on screen, if any — set by
    // ConversationView itself. Used to skip a local notification for the chat you're already
    // looking at.
    var activePeerId: String?

    private static let leaderRoles: Set<String> = [
        "CONVENER","CO_CONVENER","GROUP_HEAD","TREASURER",
        "GROUP_LEAD","GROUP_SECRETARY","TECHNOLOGY_COORDINATOR"
    ]
    private static let adminRoles: Set<String> = [
        "CONVENER","CO_CONVENER","GROUP_HEAD","TREASURER",
        "GROUP_LEAD","GROUP_SECRETARY","TECHNOLOGY_COORDINATOR"
    ]
    // Narrower than leaderRoles — matches PREMIUM_CATEGORY_MANAGERS in auth/leadership.ts.
    private static let categoryManagerRoles: Set<String> = ["CONVENER", "CO_CONVENER", "TECHNOLOGY_COORDINATOR"]
    var isLeader: Bool { Self.leaderRoles.contains(member?.role ?? "") }
    var isAdmin: Bool { Self.adminRoles.contains(member?.role ?? "") }
    var isCategoryManager: Bool { Self.categoryManagerRoles.contains(member?.role ?? "") }

    init() {
        load()
        api.onUnauthorized = { [weak self] in
            Task { @MainActor in self?.signOut() }
        }
        MessageSocket.shared.onMessage = { [weak self] incoming in
            guard let self else { return }
            if incoming.peerId != self.activePeerId {
                NotificationManager.shared.notifyIncoming(incoming)
            }
            NotificationCenter.default.post(name: .incomingMessage, object: incoming)
        }
        MessageSocket.shared.onAppNotification = { [weak self] n in
            self?.notifications.prepend(n)
            NotificationManager.shared.notifyApp(n)
            NotificationCenter.default.post(name: .incomingAppNotification, object: n)
        }
        if let t = api.token {
            MessageSocket.shared.connect(token: t)
            Task { await notifications.refresh() }
        }
    }

    // A session only counts as logged in if we have a token AND its matching member profile
    // AND the token isn't expired — a bare/orphaned token (e.g. left over from manual testing)
    // or a stale expired one must never be enough to skip straight past the login screen.
    private func load() {
        // One-time migration: earlier builds stored the token in UserDefaults. Move it to the
        // Keychain and remove the UserDefaults copy so it isn't left behind unencrypted.
        if let legacy = UserDefaults.standard.string(forKey: "token") {
            KeychainToken.save(legacy)
            UserDefaults.standard.removeObject(forKey: "token")
        }
        guard let t = KeychainToken.load(), !Self.isExpired(t),
              let d = UserDefaults.standard.data(forKey: "member"),
              let m = try? JSONDecoder().decode(Member.self, from: d) else {
            KeychainToken.delete()
            UserDefaults.standard.removeObject(forKey: "member")
            return
        }
        api.token = t
        member = m
        isLoggedIn = true
    }
    private static func isExpired(_ token: String) -> Bool {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return true }
        var base64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let data = Data(base64Encoded: base64),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = json["exp"] as? Double else { return true }
        return Date(timeIntervalSince1970: exp) <= Date()
    }
    func save(token: String, member: Member) {
        api.token = token; self.member = member; isLoggedIn = true
        KeychainToken.save(token)
        if let d = try? JSONEncoder().encode(member) { UserDefaults.standard.set(d, forKey: "member") }
        MessageSocket.shared.connect(token: token)
        // Re-triggers didRegisterForRemoteNotificationsWithDeviceToken so this device's token
        // gets posted under the now-known member id, without waiting for the next app launch.
        UIApplication.shared.registerForRemoteNotifications()
        Task { await notifications.refresh() }
    }
    // Wipes everything this member's session left behind — auth, search history, cached
    // images, and any pending/delivered notifications — so nothing of theirs lingers for
    // whoever signs in next on this device.
    func signOut() {
        api.token = nil; member = nil; isLoggedIn = false; activePeerId = nil
        KeychainToken.delete()
        UserDefaults.standard.removeObject(forKey: "member")
        UserDefaults.standard.removeObject(forKey: "searchRecord")
        URLCache.shared.removeAllCachedResponses()
        // Defensive — this app doesn't rely on cookies for auth, but if a response ever sets
        // one it lands in the shared cookie jar, so clear it out too rather than assume.
        if let cookies = HTTPCookieStorage.shared.cookies {
            cookies.forEach { HTTPCookieStorage.shared.deleteCookie($0) }
        }
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        MessageSocket.shared.disconnect()
        notifications.items = []
        notifications.unreadCount = 0
    }
}
