import PhotosUI
import SwiftUI

// Shared editorial header for leadership screens
private struct LeadHeader: View {
    let kicker: String, title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kicker).font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
            Text(title).font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
    }
}
private struct EmptyNote: View {
    let icon: String, text: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
            Text(text).font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 40)
    }
}
private func pillButton(_ label: String, _ icon: String, filled: Bool, danger: Bool = false, _ act: @escaping () -> Void) -> some View {
    Button(action: act) {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold))
            Text(label).font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(filled ? .white : (danger ? Color(hex: 0xE01F26) : AppTheme.forest))
        .padding(.horizontal, 14).frame(height: 34)
        .background(filled ? AnyShapeStyle(danger ? Color(hex: 0xE01F26) : AppTheme.forest) : AnyShapeStyle(AppTheme.paper2), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2, lineWidth: filled ? 0 : 1))
    }
}
private func whiteCard<C: View>(@ViewBuilder _ c: () -> C) -> some View {
    c().padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.line2))
        .shadow(color: AppTheme.forest.opacity(0.05), radius: 8, y: 4)
}

// MARK: - Profile change approvals
struct ApprovalsView: View {
    @EnvironmentObject var session: Session
    @State private var edits: [PendingEdit] = []
    private let labels: [String: String] = ["company": "Company", "brandName": "Brand", "category": "Category", "subCategory": "Products/Services", "phone": "Phone", "whatsapp": "WhatsApp", "website": "Website", "about": "About", "photoUrl": "Photo", "coverUrl": "Cover", "productImages": "Product images"]

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "LEADERSHIP · REVIEW", title: "Approvals")
                    if edits.isEmpty { EmptyNote(icon: "checkmark.seal", text: "No pending profile changes.") }
                    ForEach(edits) { e in
                        whiteCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    Circle().fill(AppTheme.forest.opacity(0.12)).frame(width: 40, height: 40)
                                        .overlay(Text(String((e.memberName ?? "?").prefix(1))).font(.system(size: 15, weight: .bold)).foregroundStyle(AppTheme.forest))
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(e.memberName ?? "Member").font(.system(size: 15.5, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                                        Text("Requested profile changes").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                                    }
                                    Spacer()
                                }
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach((e.data ?? [:]).sorted(by: { $0.key < $1.key }), id: \.key) { k, v in
                                        HStack(alignment: .top, spacing: 8) {
                                            Text((labels[k] ?? k).uppercased()).font(.system(size: 9.5, weight: .bold)).tracking(0.5).foregroundStyle(AppTheme.antique).frame(width: 92, alignment: .leading)
                                            Text(k == "photoUrl" ? "Updated photo" : (k == "coverUrl" ? "Updated cover" : (k == "productImages" ? "\(v.split(separator: ",").count) image(s)" : v)))
                                                .font(.system(size: 13)).foregroundStyle(AppTheme.ink2)
                                            Spacer()
                                        }
                                    }
                                }
                                .padding(12).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                                HStack(spacing: 10) {
                                    pillButton("Approve", "checkmark", filled: true) { act(e.id, true) }
                                    pillButton("Reject", "xmark", filled: false, danger: true) { act(e.id, false) }
                                    Spacer()
                                }
                            }
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        // Live update: a member submitting a new edit re-runs the same pull this screen already
        // does on open, so the queue grows without leadership needing to re-open the screen.
        .onReceive(NotificationCenter.default.publisher(for: .incomingAppNotification)) { note in
            guard let n = note.object as? AppNotification, n.type == "APPROVAL_PENDING" else { return }
            Task { await load() }
        }
    }
    private func load() async { edits = (try? await session.api.pendingEdits(chapterId: session.member?.chapterId)) ?? [] }
    private func act(_ id: String, _ approve: Bool) {
        Task { @MainActor in
            if approve { try? await session.api.approveEdit(id) } else { try? await session.api.rejectEdit(id) }
            await load()
        }
    }
}

// MARK: - Referral approvals
// The amount a member enters when submitting a referral (GrowView's ReferralForm) doesn't count
// toward the chapter's network value until leadership approves it here — approving calls the
// same referrals/:id/close endpoint that already existed, now leadership-gated server-side.
// Only this screen (and the aggregate on Home) ever shows referral data: this one has full
// submitter attribution, Home only gets the anonymous total.
struct ReferralApprovalsView: View {
    @EnvironmentObject var session: Session
    @State private var data: ReferralOversightResp?
    @State private var editedAmounts: [String: String] = [:]
    @State private var busyId: String?

    private var pending: [ReferralRow] { (data?.rows ?? []).filter { ($0.status ?? "") != "CLOSED" } }
    private var approved: [ReferralRow] { (data?.rows ?? []).filter { ($0.status ?? "") == "CLOSED" } }

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "LEADERSHIP · REVIEW", title: "Referral approvals")

                    if let totals = data?.totals {
                        ZStack {
                            RoundedRectangle(cornerRadius: 20).fill(AppTheme.forestBG).shadow(color: AppTheme.forest.opacity(0.25), radius: 16, y: 8)
                            HStack {
                                stat("\(totals.count)", "SUBMITTED")
                                Divider().frame(height: 34).overlay(Color.white.opacity(0.15))
                                stat("\(totals.closed)", "APPROVED")
                                Divider().frame(height: 34).overlay(Color.white.opacity(0.15))
                                stat(totals.totalClosed?.inr ?? "₹0", "TOTAL VALUE")
                            }.padding(18)
                        }
                    }

                    Text("PENDING APPROVAL").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique)
                    if pending.isEmpty { EmptyNote(icon: "checkmark.seal", text: "No referrals waiting for approval.") }
                    ForEach(pending) { r in pendingRow(r) }

                    Text("APPROVED").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique).padding(.top, 6)
                    if approved.isEmpty { EmptyNote(icon: "checkmark.seal", text: "No approved referrals yet.") }
                    ForEach(approved) { r in approvedRow(r) }

                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.system(size: 18, weight: .bold, design: .monospaced)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(l).font(.system(size: 9, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.6))
        }.frame(maxWidth: .infinity)
    }

    private func pendingRow(_ r: ReferralRow) -> some View {
        whiteCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Avatar(url: r.from?.photoUrl, name: r.from?.name, size: 40, premiumColor: r.from?.premiumColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.from?.name ?? "Member").font(.system(size: 15, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        if let c = (r.from?.brandName?.isEmpty == false ? r.from?.brandName : r.from?.company), !c.isEmpty {
                            Text(c).font(.system(size: 11.5)).foregroundStyle(AppTheme.forest)
                        }
                    }
                    Spacer()
                    Text(rel(r.createdAt)).font(.system(size: 10.5)).foregroundStyle(AppTheme.inkSoft.opacity(0.8))
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("REFERRED TO").font(.system(size: 9, weight: .bold)).tracking(0.5).foregroundStyle(AppTheme.antique)
                        Text(r.to?.name ?? "—").font(.system(size: 12.5, weight: .medium)).foregroundStyle(AppTheme.ink2)
                    }
                    Text([r.contactName, r.detail].compactMap { $0 }.joined(separator: " — ")).font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                }
                HStack(spacing: 8) {
                    Text("₹").font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.antique)
                    TextField("Amount", text: amountBinding(for: r))
                        .keyboardType(.numberPad)
                        .font(.system(size: 14)).foregroundStyle(AppTheme.ink2)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2))
                    pillButton(busyId == r.id ? "Approving…" : "Approve", "checkmark", filled: true) { approve(r) }
                        .disabled(busyId == r.id || (currentAmount(for: r) ?? 0) <= 0)
                }
            }
        }
    }

    private func approvedRow(_ r: ReferralRow) -> some View {
        whiteCard {
            HStack(spacing: 10) {
                Avatar(url: r.from?.photoUrl, name: r.from?.name, size: 36, premiumColor: r.from?.premiumColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.from?.name ?? "Member").font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                    Text(r.contactName ?? "").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                }
                Spacer()
                Text(r.closedAmount?.inr ?? "₹0").font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(AppTheme.forest)
            }
        }
    }

    private func currentAmount(for r: ReferralRow) -> Double? {
        if let s = editedAmounts[r.id] { return Double(s) }
        return r.closedAmount?.value
    }
    private func amountBinding(for r: ReferralRow) -> Binding<String> {
        Binding(
            get: { editedAmounts[r.id] ?? (r.closedAmount.map { String(format: "%.0f", $0.value) } ?? "") },
            set: { editedAmounts[r.id] = $0.filter { $0.isNumber } }
        )
    }
    private func approve(_ r: ReferralRow) {
        guard let amt = currentAmount(for: r), amt > 0 else { return }
        busyId = r.id
        Task { @MainActor in
            try? await session.api.closeReferral(r.id, amount: amt)
            await load()
            busyId = nil
        }
    }
    private func load() async { data = try? await session.api.referralOversight(chapterId: session.member?.chapterId) }
    private func rel(_ s: String?) -> String {
        guard let s, let d = parseISODate(s) else { return "" }
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated; return f.localizedString(for: d, relativeTo: Date())
    }
}

// MARK: - NFC card management
struct NfcCardsView: View {
    @EnvironmentObject var session: Session
    @State private var cards: [NfcCard] = []
    @State private var members: [MemberLite] = []
    @State private var msg: String?
    @State private var search = ""
    private var activeByMember: Set<String> { Set(cards.filter { $0.status == "ACTIVE" }.compactMap { $0.memberId }) }
    private var active: [NfcCard] { cards.filter { $0.status == "ACTIVE" } }
    private var issuable: [MemberLite] {
        let base = members.filter { !activeByMember.contains($0.id) }
        return search.isEmpty ? base : base.filter { ($0.name ?? "").localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "LEADERSHIP · CREDENTIALS", title: "NFC cards")

                    ZStack {
                        RoundedRectangle(cornerRadius: 20).fill(AppTheme.forestBG).shadow(color: AppTheme.forest.opacity(0.25), radius: 16, y: 8)
                        HStack {
                            stat("\(active.count)", "ACTIVE")
                            Divider().frame(height: 34).overlay(Color.white.opacity(0.15))
                            stat("\(members.count)", "MEMBERS")
                            Divider().frame(height: 34).overlay(Color.white.opacity(0.15))
                            stat("\(issuable.count)", "UNISSUED")
                        }.padding(18)
                    }

                    Text("ACTIVE CARDS").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique)
                    if active.isEmpty { EmptyNote(icon: "wave.3.right", text: "No active cards yet.") }
                    ForEach(active) { c in
                        whiteCard {
                            HStack(spacing: 12) {
                                ZStack { Circle().fill(AppTheme.forest.opacity(0.12)).frame(width: 40, height: 40); Image(systemName: "wave.3.right").foregroundStyle(AppTheme.forest) }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.member?.name ?? "Unassigned").font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                    Text(c.member?.company ?? "").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                                }
                                Spacer()
                                pillButton("Revoke", "xmark.circle", filled: false, danger: true) { Task { try? await session.api.revokeCard(c.id); await load() } }
                            }
                        }
                    }

                    Text("ISSUE A CARD").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique).padding(.top, 6)
                    if let msg { Text(msg).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AppTheme.forest) }
                    FormField(placeholder: "Search member…", text: $search, icon: "magnifyingglass")
                    ForEach(issuable.sorted { ($0.name ?? "") < ($1.name ?? "") }) { m in
                        whiteCard {
                            HStack {
                                Text(m.name ?? "").font(.system(size: 14.5)).foregroundStyle(AppTheme.ink2); Spacer()
                                pillButton("Issue", "plus", filled: true) { Task { try? await session.api.issueCard(memberId: m.id); msg = "Card issued to \(m.name ?? "member") ✓"; await load() } }
                            }
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }
    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 3) {
            Text(v).font(.system(size: 24, weight: .bold, design: .monospaced)).foregroundStyle(.white)
            Text(l).font(.system(size: 9, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.6))
        }.frame(maxWidth: .infinity)
    }
    private func load() async {
        cards = (try? await session.api.nfcCards()) ?? []
        members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? []
    }
}

// MARK: - Login activity
struct LoginActivityView: View {
    @EnvironmentObject var session: Session
    @State private var events: [LoginEvent] = []
    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "LEADERSHIP · SECURITY", title: "Login activity")
                    if events.isEmpty { EmptyNote(icon: "clock.arrow.circlepath", text: "No activity yet.") }
                    VStack(spacing: 0) {
                        ForEach(events) { e in
                            HStack(alignment: .top, spacing: 12) {
                                ZStack { Circle().fill(AppTheme.forest.opacity(0.10)).frame(width: 34, height: 34); Image(systemName: "person.fill.checkmark").font(.system(size: 13)).foregroundStyle(AppTheme.forest) }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.member?.name ?? e.actorName ?? "Member").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                    Text([e.action, e.ip].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                                }
                                Spacer()
                                Text(shortDT(e.createdAt)).font(.system(size: 11, design: .monospaced)).foregroundStyle(AppTheme.inkSoft.opacity(0.8))
                            }
                            .padding(.vertical, 12)
                            Divider().background(AppTheme.line2)
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { events = (try? await session.api.loginLog()) ?? [] }
    }
    private func shortDT(_ s: String?) -> String {
        guard let s, let d = parseISODate(s) else { return "" }
        let f = DateFormatter(); f.dateFormat = "d MMM, HH:mm"; return f.string(from: d)
    }
}

// MARK: - Admin summary — never had a UI before; the endpoint existed but was unreachable
// (see AdminController's role-mismatch fix in api/src/admin/admin.controller.ts).
struct AdminSummaryView: View {
    @EnvironmentObject var session: Session
    @State private var summary: AdminSummary?

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "SUPER ADMIN · OVERVIEW", title: "Ecosystem summary")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        metricCard("MEMBERS", "\(summary?.members ?? 0)", "person.2.fill")
                        metricCard("VERIFIED", "\(summary?.verifiedPct ?? 0)%", "checkmark.seal.fill")
                        metricCard("CHAPTERS", "\(summary?.chapters ?? 0)", "building.2.fill")
                        metricCard("OPEN SETU", "\(summary?.openSetu ?? 0)", "link")
                        metricCard("LIVE ADS", "\(summary?.liveAds ?? 0)", "megaphone.fill")
                        metricCard("ORDERS", "\(summary?.orders ?? 0)", "bag.fill")
                    }
                    whiteCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("CLOSED BUSINESS (APPROVED REFERRALS)").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                            Text(formatINR(summary?.closedBusiness ?? 0)).font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundStyle(AppTheme.forest)
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { summary = try? await session.api.adminSummary() }
    }
    private func metricCard(_ label: String, _ value: String, _ icon: String) -> some View {
        whiteCard {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.system(size: 16)).foregroundStyle(AppTheme.forest)
                Text(value).font(.system(size: 22, weight: .bold, design: .monospaced)).foregroundStyle(AppTheme.ink2)
                Text(label).font(.system(size: 9.5, weight: .semibold)).tracking(1).foregroundStyle(AppTheme.inkSoft)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func formatINR(_ n: Double) -> String {
        if n >= 1e7 { return "₹\(String(format: "%.2f", n / 1e7))Cr" }
        if n >= 1e5 { return "₹\(String(format: "%.2f", n / 1e5))L" }
        let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0
        return "₹" + (f.string(from: NSNumber(value: n)) ?? "\(Int(n))")
    }
}

// MARK: - Audit log — the AuditLog table was already populated and append-only server-side,
// but (like login-log) the endpoint was unreachable by any real role until the same fix.
struct AuditLogView: View {
    @EnvironmentObject var session: Session
    @State private var entries: [AuditEntry] = []

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "SUPER ADMIN · AUDIT", title: "Audit log")
                    if entries.isEmpty { EmptyNote(icon: "doc.text.magnifyingglass", text: "No audit entries yet.") }
                    VStack(spacing: 0) {
                        ForEach(entries) { e in
                            HStack(alignment: .top, spacing: 12) {
                                ZStack { Circle().fill(AppTheme.forest.opacity(0.10)).frame(width: 34, height: 34); Image(systemName: "doc.text.fill").font(.system(size: 13)).foregroundStyle(AppTheme.forest) }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.summary ?? [e.actorName, e.action].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                    Text([e.entity, e.role].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                                }
                                Spacer()
                                Text(shortDT(e.createdAt)).font(.system(size: 11, design: .monospaced)).foregroundStyle(AppTheme.inkSoft.opacity(0.8))
                            }
                            .padding(.vertical, 12)
                            Divider().background(AppTheme.line2)
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { entries = (try? await session.api.auditLog()) ?? [] }
    }
    private func shortDT(_ s: String?) -> String {
        guard let s, let d = parseISODate(s) else { return "" }
        let f = DateFormatter(); f.dateFormat = "d MMM, HH:mm"; return f.string(from: d)
    }
}

// MARK: - Feature access
struct FeatureAccessView: View {
    @EnvironmentObject var session: Session
    @State private var features: [FeatureDef] = []
    @State private var feature = "DIGITAL_CARD"
    @State private var granted: [AccessMember] = []
    @State private var members: [MemberLite] = []
    @State private var selectedMember: MemberLite?
    @State private var msg: String?

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "SUPER ADMIN · ACCESS", title: "Feature access")
                    EntryCard(icon: "slider.horizontal.3", title: "GRANT A FEATURE") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("FEATURE").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                            Menu {
                                ForEach(features) { f in Button(f.label) { feature = f.key; Task { await loadGranted() } } }
                            } label: {
                                HStack {
                                    Text(features.first { $0.key == feature }?.label ?? feature).font(.system(size: 15, weight: .medium)).foregroundStyle(AppTheme.ink2)
                                    Spacer(); Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                                }
                                .padding(13).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
                            }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            Text("MEMBER").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                            Menu {
                                ForEach(members.sorted { ($0.name ?? "") < ($1.name ?? "") }) { m in
                                    Button {
                                        selectedMember = m
                                    } label: {
                                        Text("\(m.name ?? "") — \((m.brandName?.isEmpty == false ? m.brandName : m.company) ?? "")")
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(selectedMember?.name ?? "Select a member").font(.system(size: 15, weight: .medium)).foregroundStyle(selectedMember != nil ? AppTheme.ink2 : AppTheme.inkSoft)
                                    if let sm = selectedMember, let b = (sm.brandName?.isEmpty == false ? sm.brandName : sm.company), !b.isEmpty {
                                        Text("· \(b)").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                                    }
                                    Spacer(); Image(systemName: "chevron.up.chevron.down").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                                }
                                .padding(13).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
                            }
                        }
                        if let msg { Text(msg).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(msg.contains("✓") ? AppTheme.forest : Color(hex: 0xE01F26)) }
                        SubmitButton(title: "Grant access", icon: "checkmark", enabled: selectedMember != nil) { grant() }
                    }
                    Text("MEMBERS WITH ACCESS").font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique).padding(.top, 4)
                    if granted.isEmpty { EmptyNote(icon: "person.crop.circle.badge.xmark", text: "No one has this feature yet.") }
                    ForEach(granted) { m in
                        whiteCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(m.name ?? "").font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                    Text([m.company, m.phone].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                                }
                                Spacer()
                                pillButton("Remove", "xmark.circle", filled: false, danger: true) { revoke(m.phone ?? "") }
                            }
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { features = (try? await session.api.features()) ?? []; members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? []; await loadGranted() }
    }
    private func loadGranted() async { granted = (try? await session.api.accessList(feature)) ?? [] }
    private func grant() {
        guard let m = selectedMember else { return }
        msg = nil
        Task { @MainActor in
            do { try await session.api.grantByMemberId(feature: feature, memberId: m.id); msg = "Granted to \(m.name ?? "member") ✓"; selectedMember = nil; await loadGranted() }
            catch { msg = "Could not grant access." }
        }
    }
    private func revoke(_ p: String) { Task { @MainActor in try? await session.api.revokeAccess(feature: feature, phone: p); await loadGranted() } }
}

// MARK: - Onboard a member
struct OnboardView: View {
    @EnvironmentObject var session: Session
    @State private var f = OnboardDraft()
    @State private var msg: String?
    @State private var busy = false
    @State private var profilePick: PhotosPickerItem?
    @State private var coverPick: PhotosPickerItem?
    @State private var photoUrl = ""
    @State private var coverUrl = ""
    @State private var labels: [String] = []
    @State private var newLabel = ""
    @State private var uploading: String?
    struct OnboardDraft { var name = ""; var phone = ""; var email = ""; var company = ""; var brandName = ""; var category = ""; var subCategory = ""; var about = ""; var website = "" }

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "SUPER ADMIN · GROWTH", title: "Onboard a member")

                    // Photos section
                    VStack(alignment: .leading, spacing: 10) {
                        Text("PHOTOS").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        HStack(spacing: 16) {
                            ZStack(alignment: .bottomTrailing) {
                                if !photoUrl.isEmpty, let u = mediaURL(photoUrl) {
                                    AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Circle().fill(AppTheme.paper) }
                                        .frame(width: 72, height: 72).clipShape(Circle())
                                } else {
                                    Circle().fill(AppTheme.forest.opacity(0.12)).frame(width: 72, height: 72)
                                        .overlay(Image(systemName: "person.fill").foregroundStyle(AppTheme.forest))
                                }
                                PhotosPicker(selection: $profilePick, matching: .images) {
                                    Image(systemName: "camera.fill").font(.system(size: 10)).foregroundStyle(.white)
                                        .frame(width: 24, height: 24).background(AppTheme.forest, in: Circle())
                                }
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Profile photo").font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                Text(uploading == "photo" ? "Uploading…" : "Tap camera to add").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                            }
                        }
                        ZStack(alignment: .bottomTrailing) {
                            Group {
                                if !coverUrl.isEmpty, let u = mediaURL(coverUrl) {
                                    AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color(hex: 0x8B93A1) }
                                } else { Color(hex: 0x8B93A1) }
                            }.frame(height: 100).frame(maxWidth: .infinity).clipped().clipShape(RoundedRectangle(cornerRadius: 14))
                            PhotosPicker(selection: $coverPick, matching: .images) {
                                HStack(spacing: 4) { Image(systemName: "camera.fill").font(.system(size: 11)); Text("Cover").font(.system(size: 12, weight: .semibold)) }
                                    .foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 6).background(.ultraThinMaterial, in: Capsule())
                            }.padding(8)
                        }
                    }

                    EntryCard(icon: "person.badge.plus", title: "NEW MEMBER ENTRY") {
                        StepRow(number: 1, active: !f.name.isEmpty && !f.phone.isEmpty, showRail: true) {
                            stepLabel("Identity")
                            FormField(placeholder: "Full name", text: $f.name, icon: "person")
                            FormField(placeholder: "Phone", text: $f.phone, icon: "phone", keyboard: .phonePad)
                            FormField(placeholder: "Email (optional)", text: $f.email, icon: "envelope", keyboard: .emailAddress)
                        }
                        StepRow(number: 2, active: !f.company.isEmpty, showRail: true) {
                            stepLabel("Business")
                            FormField(placeholder: "Company", text: $f.company, icon: "building.2")
                            FormField(placeholder: "Brand name", text: $f.brandName, icon: "tag")
                            FormField(placeholder: "Category", text: $f.category)
                            FormField(placeholder: "Products / Services", text: $f.subCategory)
                        }
                        StepRow(number: 3, active: false, showRail: false) {
                            stepLabel("Details")
                            FormField(placeholder: "Website", text: $f.website, icon: "globe")
                            FormField(placeholder: "About", text: $f.about, multiline: true)
                        }

                        // Labels
                        VStack(alignment: .leading, spacing: 8) {
                            stepLabel("Specialties / Labels")
                            FlowLayout(spacing: 8) {
                                ForEach(labels, id: \.self) { label in
                                    HStack(spacing: 6) {
                                        Text(label).font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest)
                                        Button { withAnimation { labels.removeAll { $0 == label } } } label: {
                                            Image(systemName: "trash.fill").font(.system(size: 11)).foregroundStyle(Color(hex: 0xE01F26).opacity(0.7))
                                        }
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(AppTheme.forest.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2))
                                }
                            }
                            HStack(spacing: 8) {
                                TextField("", text: $newLabel, prompt: Text("New label…").foregroundStyle(AppTheme.inkSoft.opacity(0.6)))
                                    .font(.system(size: 14)).foregroundStyle(AppTheme.ink2)
                                    .padding(.horizontal, 12).padding(.vertical, 11)
                                    .background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2))
                                    .onSubmit { addLabel() }
                                Button { addLabel() } label: {
                                    Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                                        .frame(width: 42, height: 42).background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 10))
                                }.disabled(newLabel.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                        }

                        if let msg { Text(msg).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(msg.contains("✓") ? AppTheme.forest : Color(hex: 0xE01F26)) }
                        SubmitButton(title: "Add member", icon: "checkmark", busy: busy, enabled: !f.name.isEmpty && !f.phone.isEmpty) { submit() }
                        Text("Feature access can be set afterward from Feature access.")
                            .font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft)
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .onChange(of: profilePick) { _, item in if let item { Task { await uploadPick(item, "photo") } } }
        .onChange(of: coverPick) { _, item in if let item { Task { await uploadPick(item, "cover") } } }
    }
    private func addLabel() {
        let t = newLabel.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !labels.contains(t) else { return }
        withAnimation { labels.append(t) }
        newLabel = ""
    }
    private func uploadPick(_ item: PhotosPickerItem, _ target: String) async {
        uploading = target
        defer { Task { @MainActor in uploading = nil } }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        guard let url = try? await session.api.uploadFile(data, filename: "\(target)_\(Int(Date().timeIntervalSince1970)).jpg") else { return }
        await MainActor.run { if target == "photo" { photoUrl = url } else { coverUrl = url } }
    }
    private func submit() {
        guard !f.name.isEmpty, !f.phone.isEmpty else { msg = "Name and phone are required."; return }
        busy = true
        Task { @MainActor in
            do {
                // Build full body including photo URLs and labels
                struct FullReq: Codable {
                    let name: String; let phone: String; let email: String; let company: String
                    let brandName: String; let category: String; let subCategory: String; let about: String; let website: String
                    let photoUrl: String; let coverUrl: String; let labels: String
                }
                let body = FullReq(name: f.name, phone: f.phone, email: f.email.isEmpty ? "\(f.phone)@jito.member" : f.email,
                                   company: f.company, brandName: f.brandName, category: f.category, subCategory: f.subCategory,
                                   about: f.about, website: f.website, photoUrl: photoUrl, coverUrl: coverUrl, labels: labels.joined(separator: ","))
                let encoded = try session.api.enc.encode(body)
                _ = try await session.api.data("api/members", method: "POST", jsonBody: encoded, auth: true)
                msg = "Member added ✓"; f = OnboardDraft(); photoUrl = ""; coverUrl = ""; labels = []
            } catch { msg = "Could not add member (admin only)." }
            busy = false
        }
    }
}

// MARK: - Events management (for leadership)
struct EventsView: View {
    @EnvironmentObject var session: Session
    @State private var meetings: [Meeting] = []
    @State private var showCreate = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    LeadHeader(kicker: "LEADERSHIP · EVENTS", title: "Meetings & events")
                    if meetings.isEmpty { EmptyNote(icon: "calendar.badge.exclamationmark", text: "No meetings scheduled yet.") }
                    ForEach(meetings) { m in
                        HStack(spacing: 14) {
                            VStack(spacing: 0) {
                                Text(dayNum(m.startsAt)).font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(.white)
                                Text(monTxt(m.startsAt)).font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                            }
                            .frame(width: 50, height: 50).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(m.title ?? "Meeting").font(.system(size: 15.5, weight: .semibold, design: .serif)).foregroundStyle(.white)
                                Text([timeTxt(m.startsAt), m.location].compactMap { $0 }.joined(separator: " · "))
                                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                            }
                            Spacer()
                        }
                        .padding(16).background(AppTheme.forestBG, in: RoundedRectangle(cornerRadius: 18))
                    }
                    Color.clear.frame(height: 100)
                }.padding(.horizontal, 20)
            }
            if session.isLeader {
                Button { showCreate = true } label: {
                    HStack(spacing: 8) { Image(systemName: "plus"); Text("New event").font(.system(size: 15, weight: .semibold)) }
                        .foregroundStyle(.white).padding(.horizontal, 20).padding(.vertical, 15)
                        .background(AppTheme.forestBG, in: Capsule())
                        .shadow(color: AppTheme.forest.opacity(0.4), radius: 12, y: 6)
                }.padding(.trailing, 20).padding(.bottom, 108)
            }
        }
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .task { meetings = (try? await session.api.meetings(chapterId: session.member?.chapterId)) ?? [] }
        .sheet(isPresented: $showCreate) { CreateEventSheet(onCreated: { Task { meetings = (try? await session.api.meetings(chapterId: session.member?.chapterId)) ?? [] } }) }
    }
    private func dayNum(_ s: String?) -> String { guard let s, let d = parseISODate(s) else { return "--" }; let f = DateFormatter(); f.dateFormat = "dd"; return f.string(from: d) }
    private func monTxt(_ s: String?) -> String { guard let s, let d = parseISODate(s) else { return "" }; let f = DateFormatter(); f.dateFormat = "MMM"; return f.string(from: d).uppercased() }
    private func timeTxt(_ s: String?) -> String { guard let s, let d = parseISODate(s) else { return "" }; let f = DateFormatter(); f.timeStyle = .short; return f.string(from: d) }
}

struct CreateEventSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let onCreated: () -> Void
    @State private var title = ""; @State private var location = ""; @State private var date = Date()
    @State private var category: MeetingCategory = .referral
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.paperBG.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("NEW EVENT").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Schedule a meeting").font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        EntryCard(icon: "calendar.badge.plus", title: "EVENT DETAILS") {
                            StepRow(number: 1, active: !title.isEmpty, showRail: true) {
                                stepLabel("What")
                                FormField(placeholder: "Event title", text: $title, icon: "textformat")
                                FormField(placeholder: "Location", text: $location, icon: "mappin")
                            }
                            StepRow(number: 2, active: true, showRail: true) {
                                stepLabel("Category")
                                VStack(spacing: 8) {
                                    ForEach(MeetingCategory.allCases, id: \.self) { c in
                                        Button { category = c } label: {
                                            HStack {
                                                Text(c.label).font(.system(size: 14, weight: .semibold))
                                                Spacer()
                                                if category == c { Image(systemName: "checkmark.circle.fill") }
                                            }
                                            .foregroundStyle(category == c ? .white : AppTheme.ink2)
                                            .padding(.horizontal, 14).padding(.vertical, 12)
                                            .background(category == c ? AnyShapeStyle(AppTheme.forest) : AnyShapeStyle(AppTheme.paper), in: RoundedRectangle(cornerRadius: 11))
                                            .overlay(RoundedRectangle(cornerRadius: 11).stroke(AppTheme.line2, lineWidth: category == c ? 0 : 1))
                                        }
                                    }
                                }
                                if !category.tracksAttendance {
                                    Text("Attendance isn't tracked for this category.").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                                }
                            }
                            StepRow(number: 3, active: true, showRail: false) {
                                stepLabel("When")
                                DatePicker("", selection: $date, displayedComponents: [.date, .hourAndMinute])
                                    .labelsHidden().tint(AppTheme.forest)
                            }
                            SubmitButton(title: "Create event", icon: "checkmark", busy: busy, enabled: !title.isEmpty) { create() }
                        }
                    }.padding(20)
                }
            }
            .navigationTitle("").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.foregroundStyle(AppTheme.forest) } }
        }
    }
    private func create() {
        busy = true
        Task { @MainActor in
            try? await session.api.createMeeting(chapterId: session.member?.chapterId ?? "", title: title, location: location, startsAt: ISO8601DateFormatter().string(from: date), category: category)
            busy = false; onCreated(); dismiss()
        }
    }
}
