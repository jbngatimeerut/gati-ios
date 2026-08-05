import Foundation

// The cross-domain notification history — setu replies/matches, referral activity, approval
// decisions, leads, broadcasts, card issuance. Backed by GET /notifications (the permanent
// source of truth) and kept live by MessageSocket's onAppNotification callback, which just
// prepends/bumps this in-memory state — a missed push never loses anything since refresh()
// always re-reads the real rows from Postgres.
@MainActor
final class NotificationsStore: ObservableObject {
    @Published var items: [AppNotification] = []
    @Published var unreadCount: Int = 0
    private let api: APIClient

    init(api: APIClient) { self.api = api }

    func refresh() async {
        async let list = try? api.notifications()
        async let count = try? api.unreadNotificationCount()
        items = await list ?? items
        unreadCount = await count ?? unreadCount
    }

    // Called from Session's socket handler the instant a push arrives.
    func prepend(_ n: AppNotification) {
        items.removeAll { $0.id == n.id }
        items.insert(n, at: 0)
        unreadCount += 1
    }

    func markRead(_ id: String) async {
        guard let idx = items.firstIndex(where: { $0.id == id }), items[idx].readAt == nil else { return }
        items[idx].readAt = isoNow()
        unreadCount = max(0, unreadCount - 1)
        try? await api.markNotificationRead(id)
    }

    func markAllRead() async {
        let now = isoNow()
        for i in items.indices where items[i].readAt == nil { items[i].readAt = now }
        unreadCount = 0
        try? await api.markAllNotificationsRead()
    }

    private func isoNow() -> String { ISO8601DateFormatter().string(from: Date()) }
}
