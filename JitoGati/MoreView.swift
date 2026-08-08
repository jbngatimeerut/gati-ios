import SwiftUI

struct MoreView: View {
    @EnvironmentObject var session: Session
    @State private var showPw = false

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            Image(systemName: "hexagon").resizable().scaledToFit().frame(width: 300)
                .foregroundStyle(AppTheme.forest.opacity(0.035))
                .rotationEffect(.degrees(-12)).offset(x: 150, y: 340).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text("ACCOUNT").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique).padding(.top, 10)

                    // Profile header card
                    NavigationLink { MyCardView() } label: {
                        HStack(spacing: 14) {
                            Avatar(url: session.member?.photoUrl, name: session.member?.name, size: 56, premiumColor: session.member?.premiumColor)
                                .overlay(Circle().stroke(AppTheme.antique, lineWidth: 2))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.member?.name ?? "").font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(AppTheme.ink2)
                                Text(roleLabel).font(.system(size: 12.5, weight: .medium)).foregroundStyle(AppTheme.forest)
                                HStack(spacing: 5) {
                                    Image(systemName: "crown.fill").font(.system(size: 9)).foregroundStyle(AppTheme.antique)
                                    Text("Gold Circle Member").font(.system(size: 10.5, weight: .bold)).foregroundStyle(AppTheme.antique)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                        }
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(AppTheme.line2))
                        .shadow(color: AppTheme.forest.opacity(0.06), radius: 10, y: 5)
                    }.buttonStyle(.plain)

                    // Network group
                    listGroup("NETWORK") {
                        rowLink("My digital card", "person.text.rectangle") { MyCardView() }
                        rowLink("Edit profile", "pencil.circle") { EditProfileView() }
                        rowLink("Messages", "bubble.left.and.bubble.right") { MessagesNavWrapper() }
                        rowLink("Refer & Setu", "hand.raised.fill") { GrowView(startTab: 1) }
                        rowLink("Sponsors", "megaphone") { SponsorsView() }
                    }

                    if session.isLeader {
                        listGroup("LEADERSHIP") {
                            rowLink("Payments", "indianrupeesign.circle") { PaymentsView() }
                            rowLink("Mark today's attendance", "checkmark.circle") { MarkTodayView() }
                            rowLink("Events & meetings", "calendar.badge.clock") { EventsView() }
                        rowLink("Attendance history", "calendar") { AttendanceHistoryView() }
                            rowLink("Approvals", "checkmark.seal") { ApprovalsView() }
                            rowLink("Referral approvals", "indianrupeesign.circle") { ReferralApprovalsView() }
                            rowLink("NFC cards", "wave.3.right.circle") { NfcCardsView() }
                            rowLink("Login activity", "chart.line.uptrend.xyaxis") { LoginActivityView() }
                            if session.isCategoryManager {
                                rowLink("Premium categories", "crown.fill") { PremiumCategoriesView() }
                                rowLink("Ads & sponsors", "megaphone.fill") { AdsAdminView() }
                            }
                        }
                    }
                    if session.isAdmin {
                        listGroup("SUPER ADMIN") {
                            rowLink("Ecosystem summary", "chart.bar.fill") { AdminSummaryView() }
                            rowLink("Onboard member", "person.badge.plus") { OnboardView() }
                            rowLink("Feature access", "slider.horizontal.3") { FeatureAccessView() }
                            rowLink("Audit log", "doc.text.magnifyingglass") { AuditLogView() }
                        }
                    }

                    listGroup("SETTINGS") {
                        rowButton("Change password", "lock") { showPw = true }
                        rowButton("Sign out", "arrow.backward.square", danger: true) { session.signOut() }
                    }
                    Color.clear.frame(height: 100)
                }
                .padding(.horizontal, 20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showPw) { ChangePasswordSheet() }
    }

    private var roleLabel: String { (session.member?.role ?? "").replacingOccurrences(of: "_", with: " ").capitalized }

    private func listGroup<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
            VStack(spacing: 0) { content() }
                .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.line2))
                .shadow(color: AppTheme.forest.opacity(0.05), radius: 8, y: 4)
        }
    }
    private func rowLink<D: View>(_ label: String, _ icon: String, @ViewBuilder _ dest: () -> D) -> some View {
        NavigationLink(destination: dest()) { rowInner(label, icon, false) }.buttonStyle(.plain)
    }
    private func rowButton(_ label: String, _ icon: String, danger: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { rowInner(label, icon, danger) }.buttonStyle(.plain)
    }
    private func rowInner(_ label: String, _ icon: String, _ danger: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                Image(systemName: icon).font(.system(size: 16)).foregroundStyle(danger ? Color(hex: 0xE01F26) : AppTheme.forest).frame(width: 26)
                Text(label).font(.system(size: 15, weight: .medium)).foregroundStyle(danger ? Color(hex: 0xE01F26) : AppTheme.ink2)
                Spacer()
                if !danger { Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft.opacity(0.4)) }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            Divider().background(AppTheme.line2).padding(.leading, 55)
        }
    }
}

struct ChangePasswordSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var cur = ""; @State private var nw = ""; @State private var c2 = ""
    @State private var msg: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.paperBG.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("SECURITY").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Change password").font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        EntryCard(icon: "lock", title: "UPDATE PASSWORD") {
                            secure("Current password", $cur)
                            secure("New password", $nw)
                            secure("Confirm new password", $c2)
                            if let msg { Text(msg).font(.system(size: 13, weight: .semibold)).foregroundStyle(msg.contains("✓") ? AppTheme.forest : Color(hex: 0xE01F26)) }
                            SubmitButton(title: "Update password", icon: "checkmark", enabled: !cur.isEmpty && !nw.isEmpty) { update() }
                        }
                    }.padding(20)
                }
            }
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.foregroundStyle(AppTheme.forest) } }
        }
    }
    private func secure(_ p: String, _ b: Binding<String>) -> some View {
        SecureField("", text: b, prompt: Text(p).foregroundStyle(AppTheme.inkSoft.opacity(0.65)))
            .font(.system(size: 14.5)).foregroundStyle(AppTheme.ink2)
            .padding(13).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
    }
    private func update() {
        guard nw.count >= 6 else { msg = "Min 6 characters."; return }
        guard nw == c2 else { msg = "Passwords don't match."; return }
        Task { @MainActor in
            do { try await session.api.changePassword(current: cur, new: nw); msg = "Changed ✓"; try? await Task.sleep(nanoseconds: 700_000_000); dismiss() }
            catch { msg = "Current password is incorrect." }
        }
    }
}
