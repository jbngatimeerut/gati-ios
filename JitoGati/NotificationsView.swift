import SwiftUI

struct NotificationsView: View {
    @EnvironmentObject var session: Session

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if session.notifications.items.isEmpty {
                        empty
                    } else {
                        ForEach(session.notifications.items) { n in
                            row(n).onTapGesture { Task { await session.notifications.markRead(n.id) } }
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20).padding(.top, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await session.notifications.refresh() }
        .refreshable { await session.notifications.refresh() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text("UPDATES").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                Text("Notifications").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
            }
            Spacer()
            if session.notifications.unreadCount > 0 {
                Button("Mark all read") { Task { await session.notifications.markAllRead() } }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest)
            }
        }.padding(.top, 6)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "bell.badge").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
            Text("Nothing yet — referrals, setu replies, approvals and more will show up here.")
                .font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 60).padding(.horizontal, 20)
    }

    private func row(_ n: AppNotification) -> some View {
        let unread = n.readAt == nil
        return HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(AppTheme.paper2).frame(width: 38, height: 38).overlay(Circle().stroke(AppTheme.line2))
                Image(systemName: icon(for: n.type)).font(.system(size: 15, weight: .medium)).foregroundStyle(AppTheme.forest)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(n.title).font(.system(size: 14.5, weight: unread ? .bold : .semibold)).foregroundStyle(AppTheme.ink2)
                if let body = n.body, !body.isEmpty {
                    Text(body).font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft).lineLimit(2)
                }
            }
            Spacer()
            if unread { Circle().fill(AppTheme.antique).frame(width: 8, height: 8).padding(.top, 4) }
        }
        .padding(14)
        .background(unread ? AppTheme.paper2 : Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
    }

    private func icon(for type: String) -> String {
        switch type {
        case "SETU_REPLY", "SETU_MATCH": return "link"
        case "REFERRAL_RECEIVED", "REFERRAL_CLOSED": return "arrow.left.arrow.right.circle"
        case "APPROVAL_PENDING", "APPROVAL_APPROVED", "APPROVAL_REJECTED": return "checkmark.seal"
        case "LEAD_CAPTURED": return "person.crop.circle.badge.plus"
        case "BROADCAST": return "megaphone"
        case "CARD_ISSUED": return "creditcard"
        case "INVITE_ACCEPTED": return "person.badge.plus"
        default: return "bell"
        }
    }
}
