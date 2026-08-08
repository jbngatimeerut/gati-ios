import SwiftUI

struct SearchRecord: Codable {
    var categories: [String: Int] = [:]
    var members: [String: Int] = [:]
    var memberNames: [String: String] = [:]
}

struct HomeView: View {
    @EnvironmentObject var session: Session
    @State private var meetings: [Meeting] = []
    @State private var broadcasts: [Broadcast] = []
    @State private var leads: [Lead] = []
    @State private var allMembers: [SearchItem] = []
    @State private var networkValue: Double = 0
    @State private var showQR = false
    @State private var searchQuery = ""
    @State private var searchResults: [SearchItem] = []
    @State private var searchActive = false
    @State private var record = SearchRecord()

    private let categories = [
        "Textiles", "Gold & Jewellery", "Export", "Hospitality", "Photography",
        "Gifting", "Real Estate", "Finance", "Legal", "Technology",
        "Logistics", "Healthcare", "Retail", "Manufacturing", "Catering"
    ]
    private var topCategories: [String] {
        let sorted = record.categories.sorted { $0.value > $1.value }.map { $0.key }
        let rest = categories.filter { !sorted.contains($0) }
        return Array((sorted + rest).prefix(20))
    }
    private var topMembers: [(slug: String, name: String)] {
        record.members.sorted { $0.value > $1.value }.prefix(4)
            .compactMap { k, _ in record.memberNames[k].map { (k, $0) } }
    }
    private var firstName: String { session.member?.name?.split(separator: " ").first.map(String.init) ?? "" }
    private let taglines = ["Your network is\nyour net worth.", "Relationships create\nopportunities.", "Trust first.\nBusiness follows.", "From Meerut\nto the world."]
    private var tagline: String { taglines[(Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0) % taglines.count] }

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            Image(systemName: "hexagon").resizable().scaledToFit().frame(width: 320)
                .foregroundStyle(AppTheme.forest.opacity(0.04)).rotationEffect(.degrees(-12)).offset(x: 150, y: 320).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    topBar
                    if !searchActive { greeting }
                    // Named-sponsor banner only — AdsService.serveAds treats "HOME_TOP" as a
                    // synthetic slot covering every live named-sponsorship campaign regardless of
                    // its own placement, so community-spotlight ads never show here.
                    AdCardView(slot: "HOME_TOP", chapterId: session.member?.chapterId)
                    realSearchBar
                    categoryChips
                    if searchActive {
                        searchResultsList
                    } else {
                        recognitionCard
                        AdCardView(slot: "HOME_HERO", chapterId: session.member?.chapterId)
                        inboxSection
                        eventSection
                    }
                    Color.clear.frame(height: 100)
                }.padding(.horizontal, 20).padding(.top, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load(); loadRecord() }
        .sheet(isPresented: $showQR) { qrSheet }
        // Live update: referral closes bump the network-value figure, a new lead/broadcast
        // refreshes those lists — each just re-runs the same call load() already makes.
        .onReceive(NotificationCenter.default.publisher(for: .incomingAppNotification)) { note in
            guard let n = note.object as? AppNotification else { return }
            switch n.type {
            case "REFERRAL_CLOSED":
                Task { networkValue = (try? await session.api.networkValue(chapterId: session.member?.chapterId)) ?? networkValue }
            case "LEAD_CAPTURED":
                Task { leads = (try? await session.api.myLeads()) ?? leads }
            case "BROADCAST":
                Task { broadcasts = (try? await session.api.inbox(chapterId: session.member?.chapterId)) ?? broadcasts }
            default: break
            }
        }
    }

    // MARK: Top bar
    private var topBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("JBN GATI").font(.system(size: 21, weight: .bold, design: .serif)).foregroundStyle(AppTheme.forest)
                Text("JAIN BUSINESS NETWORK").font(.system(size: 9.5, weight: .semibold)).tracking(1.6).foregroundStyle(AppTheme.inkSoft)
            }
            Spacer()
            Button { showQR = true } label: {
                ZStack { Circle().fill(AppTheme.paper2).frame(width: 40, height: 40).overlay(Circle().stroke(AppTheme.line2))
                    Image(systemName: "qrcode").font(.system(size: 16, weight: .medium)).foregroundStyle(AppTheme.forest) }
            }
            NavigationLink { NotificationsView() } label: {
                ZStack { Circle().fill(AppTheme.paper2).frame(width: 40, height: 40).overlay(Circle().stroke(AppTheme.line2))
                    Image(systemName: "bell.badge").font(.system(size: 16, weight: .medium)).foregroundStyle(AppTheme.forest)
                    if session.notifications.unreadCount > 0 { Circle().fill(AppTheme.antique).frame(width: 7, height: 7).offset(x: 7, y: -7) } }
            }.padding(.leading, 6)
            NavigationLink { InboxView() } label: {
                ZStack { Circle().fill(AppTheme.paper2).frame(width: 40, height: 40).overlay(Circle().stroke(AppTheme.line2))
                    Image(systemName: "tray").font(.system(size: 16, weight: .medium)).foregroundStyle(AppTheme.forest)
                    if !broadcasts.isEmpty { Circle().fill(AppTheme.antique).frame(width: 7, height: 7).offset(x: 7, y: -7) } }
            }.padding(.leading, 6)
            NavigationLink { MyCardView() } label: {
                ZStack { Circle().fill(AppTheme.forest).frame(width: 40, height: 40)
                    Text(String((session.member?.name ?? "?").prefix(1))).font(.headline).foregroundStyle(.white)
                }.overlay(Circle().stroke(AppTheme.antique, lineWidth: 1.5))
            }.padding(.leading, 6)
        }
    }

    // MARK: Greeting
    private var greeting: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Jai Jinendra, \(firstName) 🙏").font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.forest)
            Text(tagline).font(.system(size: 30, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2).lineSpacing(2)
        }
    }

    // MARK: Real search (TextField, not a NavigationLink button)
    private var realSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(AppTheme.inkSoft)
            TextField("", text: $searchQuery,
                      prompt: Text("Find members, businesses, categories…").foregroundStyle(AppTheme.inkSoft.opacity(0.7)))
                .font(.system(size: 16)).foregroundStyle(AppTheme.ink2)
                .onTapGesture { searchActive = true }
                .onChange(of: searchQuery) { _, q in Task { await runSearch(q) } }
                .onSubmit { Task { await runSearch(searchQuery) } }
            if !searchQuery.isEmpty {
                Button { searchQuery = ""; searchResults = [] } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(AppTheme.inkSoft)
                }
            }
            if searchActive {
                Button("Cancel") { searchQuery = ""; searchActive = false; searchResults = [] }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.forest)
            }
        }
        .padding(.horizontal, 16).frame(height: 52)
        .background(AppTheme.paper2, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.line2))
    }

    // MARK: Category + member chips (scrollable)
    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(topMembers, id: \.slug) { m in
                    Button { searchQuery = m.name; searchActive = true; Task { await runSearch(m.name) } } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "person.fill").font(.system(size: 10))
                            Text(m.name).font(.system(size: 13, weight: .semibold))
                        }.foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 7).background(AppTheme.forest, in: Capsule())
                    }
                }
                ForEach(topCategories, id: \.self) { cat in
                    Button { searchQuery = cat; searchActive = true; recordCategory(cat); Task { await runSearch(cat) } } label: {
                        Text(cat).font(.system(size: 13, weight: .medium)).foregroundStyle(AppTheme.forest)
                            .padding(.horizontal, 13).padding(.vertical, 7)
                            .background(AppTheme.paper2, in: Capsule()).overlay(Capsule().stroke(AppTheme.line2))
                    }
                }
            }
        }
    }

    // MARK: Search results
    private var searchResultsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            if searchResults.isEmpty && !searchQuery.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "person.2").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                    Text("No members found for \(searchQuery)").font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft)
                }.frame(maxWidth: .infinity).padding(.vertical, 40)
            } else if !searchResults.isEmpty {
                Text("SHOWING \(searchResults.count) RESULTS").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                ForEach(searchResults) { m in
                    NavigationLink { MemberProfileView(slug: m.slug ?? "") } label: { MemberRow(item: m) }
                        .buttonStyle(.plain)
                        .onAppear { recordMember(m) }
                }
            }
        }
    }

    // MARK: Recognition card
    private var recognitionCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24).fill(AppTheme.forestBG).shadow(color: AppTheme.forest.opacity(0.28), radius: 22, y: 12)
            HStack(alignment: .top, spacing: 14) {
                Text("RECOGNITION").font(.system(size: 9, weight: .bold)).tracking(2).foregroundStyle(AppTheme.antique.opacity(0.8))
                    .fixedSize().rotationEffect(.degrees(-90)).frame(width: 18).padding(.top, 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text("NETWORK VALUE").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.6))
                    Text(formatINR(networkValue)).font(.system(size: 38, weight: .bold, design: .monospaced)).foregroundStyle(AppTheme.antique).padding(.top, 4)
                    Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1).padding(.vertical, 16)
                    HStack(spacing: 40) { statBox("CONNECTIONS", "\(allMembers.count)"); statBox("REFERRALS", "—") }
                    HStack(spacing: 10) {
                        Image(systemName: "crown.fill").font(.system(size: 11)).foregroundStyle(AppTheme.antique)
                        Text("Gold Circle Member").font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                    }.padding(.top, 18)
                }
            }.padding(20)
        }
    }
    private func statBox(_ l: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l).font(.system(size: 9.5, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.55))
            Text(v).font(.system(size: 24, weight: .bold, design: .monospaced)).foregroundStyle(.white)
        }
    }
    // Total business closed through approved referrals — real chapter-wide sum, no attribution.
    private func formatINR(_ n: Double) -> String {
        if n >= 1e7 { return "₹\(String(format: "%.2f", n / 1e7))Cr" }
        if n >= 1e5 { return "₹\(String(format: "%.2f", n / 1e5))L" }
        if n <= 0 { return "₹0" }
        let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0
        return "₹" + (f.string(from: NSNumber(value: n)) ?? "\(Int(n))")
    }

    // MARK: Inbox — broadcasts + leads directly visible
    private var inboxSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LEADERSHIP BROADCAST").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                    Text("From the Circle").font(.system(size: 21, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                }
                Spacer()
                NavigationLink { InboxView() } label: { Text("All →").font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest) }
            }.padding(.bottom, 8)

            if broadcasts.isEmpty && leads.isEmpty {
                Text("No broadcasts or leads yet.").font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft).padding(.vertical, 8)
            }

            // Broadcasts with sender photo + timing
            ForEach(Array(broadcasts.prefix(3).enumerated()), id: \.offset) { _, b in
                HStack(alignment: .top, spacing: 13) {
                    ZStack {
                        Circle().fill(AppTheme.forest).frame(width: 44, height: 44)
                        Text(String((b.senderName ?? "J").prefix(1))).font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("CHAPTER BROADCAST").font(.system(size: 9.5, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                            Circle().fill(AppTheme.forest).frame(width: 4, height: 4)
                            Text(rel(b.createdAt)).font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft)
                            Spacer()
                        }
                        Text(b.title ?? "Announcement").font(.system(size: 16.5, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2).lineLimit(2)
                        Text(b.body ?? b.message ?? b.text ?? "").font(.system(size: 13.5)).foregroundStyle(AppTheme.inkSoft).lineLimit(2)
                        HStack(spacing: 6) {
                            Text(b.senderName ?? "JBN · Meerut").font(.system(size: 12, weight: .semibold)).foregroundStyle(AppTheme.forest)
                            if let role = b.senderRole, !role.isEmpty { Text("· \(role)").font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft) }
                        }.padding(.top, 2)
                    }
                }.padding(.vertical, 12)
                Divider().background(AppTheme.line2)
            }

            // Leads section (directly visible)
            if !leads.isEmpty {
                HStack {
                    Text("YOUR LEADS").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                    Text("(\(leads.count))").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(AppTheme.forest)
                    Spacer()
                    NavigationLink { InboxView() } label: { Text("View all →").font(.system(size: 12, weight: .semibold)).foregroundStyle(AppTheme.forest) }
                }.padding(.top, 12)
                ForEach(leads.prefix(3)) { l in
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(AppTheme.antique.opacity(0.15)).frame(width: 40, height: 40)
                            Text(String((l.name ?? "?").prefix(1))).font(.system(size: 15, weight: .bold)).foregroundStyle(AppTheme.antique)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l.name ?? "").font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                            Text([l.company, l.phone].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                        }
                        Spacer()
                        if let p = l.phone, let u = URL(string: "tel:\(p.filter { $0.isNumber })") {
                            Link(destination: u) {
                                Image(systemName: "phone.fill").font(.system(size: 13)).foregroundStyle(.white)
                                    .frame(width: 36, height: 36).background(AppTheme.forest, in: Circle())
                            }
                        }
                    }.padding(.vertical, 6)
                }
            }
        }
    }

    // MARK: Upcoming event — working arrow
    private var eventSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Upcoming").font(.system(size: 21, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                Spacer()
            }
            if meetings.isEmpty {
                Text("No upcoming meetings.").font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft)
            }
            ForEach(meetings.prefix(2)) { e in
                NavigationLink { MeetingDetailView(meeting: e) } label: {
                    HStack(spacing: 16) {
                        VStack(spacing: 0) {
                            Text(dayNum(e.startsAt)).font(.system(size: 22, weight: .bold, design: .serif)).foregroundStyle(.white)
                            Text(monTxt(e.startsAt)).font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                        }.frame(width: 56, height: 56).background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("UPCOMING EVENT").font(.system(size: 9.5, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique)
                            Text(e.title ?? "Chapter meeting").font(.system(size: 16, weight: .semibold, design: .serif)).foregroundStyle(.white).lineLimit(1)
                            Text("\(e.location ?? "Meerut") · \(timeTxt(e.startsAt))").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                        }
                        Spacer()
                        ZStack { Circle().fill(AppTheme.antique).frame(width: 44, height: 44)
                            Image(systemName: "arrow.right").font(.system(size: 16, weight: .bold)).foregroundStyle(AppTheme.forestDeep) }
                    }.padding(18).background(AppTheme.forestBG, in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(.plain)
            }
        }
    }

    // MARK: QR Sheet
    private var qrSheet: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Let's connect").font(.system(size: 24, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.forest)
                Text("Scan to view my JBN card").foregroundStyle(AppTheme.inkSoft)
                if let img = qrImage(from: AppConfig.apiBase + "m/" + (session.member?.slug ?? "")) {
                    Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                        .frame(width: 240, height: 240).padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(AppTheme.antique, lineWidth: 2))
                }
            }.padding()
        }.presentationDetents([.medium, .large])
    }

    // MARK: Data
    private func load() async {
        async let s = session.api.search()
        async let m = session.api.meetings(chapterId: session.member?.chapterId)
        async let b = session.api.inbox(chapterId: session.member?.chapterId)
        async let l = session.api.myLeads()
        async let nv = session.api.networkValue(chapterId: session.member?.chapterId)
        allMembers = (try? await s) ?? []
        let allMeetings = (try? await m) ?? []
        MeetingReminderScheduler.scheduleReminders(for: allMeetings)
        meetings = Array(allMeetings.prefix(3))
        broadcasts = (try? await b) ?? []
        leads = (try? await l) ?? []
        networkValue = (try? await nv) ?? 0
    }
    private func runSearch(_ q: String) async {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { searchResults = []; return }
        let remote = (try? await session.api.search(t)) ?? []
        searchResults = remote.isEmpty
            ? allMembers.filter { [$0.name, $0.company, $0.brandName, $0.category].compactMap { $0 }.joined(separator: " ").localizedCaseInsensitiveContains(t) }
            : remote
    }
    private func recordMember(_ m: SearchItem) {
        guard let s = m.slug, let n = m.name else { return }
        record.members[s] = (record.members[s] ?? 0) + 1; record.memberNames[s] = n; saveRecord()
    }
    private func recordCategory(_ c: String) { record.categories[c] = (record.categories[c] ?? 0) + 1; saveRecord() }
    private func saveRecord() { if let d = try? JSONEncoder().encode(record) { UserDefaults.standard.set(d, forKey: "searchRecord") } }
    private func loadRecord() { if let d = UserDefaults.standard.data(forKey: "searchRecord"), let r = try? JSONDecoder().decode(SearchRecord.self, from: d) { record = r } }
    private func rel(_ s: String?) -> String { guard let s, let d = ISO8601DateFormatter().date(from: s) else { return "" }; let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated; return f.localizedString(for: d, relativeTo: Date()) }
    private func dayNum(_ s: String?) -> String { guard let s, let d = ISO8601DateFormatter().date(from: s) else { return "--" }; let f = DateFormatter(); f.dateFormat = "dd"; return f.string(from: d) }
    private func monTxt(_ s: String?) -> String { guard let s, let d = ISO8601DateFormatter().date(from: s) else { return "" }; let f = DateFormatter(); f.dateFormat = "MMM"; return f.string(from: d).uppercased() }
    private func timeTxt(_ s: String?) -> String { guard let s, let d = ISO8601DateFormatter().date(from: s) else { return "" }; let f = DateFormatter(); f.timeStyle = .short; return f.string(from: d) }
}
