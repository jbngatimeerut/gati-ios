import SwiftUI

struct SearchView: View {
    @EnvironmentObject var session: Session
    @State private var query = ""
    @State private var all: [SearchItem] = []
    @State private var results: [SearchItem] = []
    @State private var loading = false
    @State private var record = SearchRecord()

    private let categories = [
        "Textiles","Gold & Jewellery","Export","Real Estate","Finance","Hospitality",
        "Logistics","Legal","Technology","Retail","Healthcare","Education","Manufacturing","Photography","Gifting"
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
    private var shown: [SearchItem] {
        query.trimmingCharacters(in: .whitespaces).count >= 2 ? results : all
    }

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            Image(systemName: "hexagon").resizable().scaledToFit().frame(width: 300)
                .foregroundStyle(AppTheme.forest.opacity(0.035))
                .rotationEffect(.degrees(-12)).offset(x: 150, y: 320).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    searchField
                    chipRow
                    countRow
                    VStack(spacing: 12) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { i, m in
                            NavigationLink { MemberProfileView(slug: m.slug ?? "") } label: { MemberRow(item: m) }
                                .buttonStyle(.plain)
                                .simultaneousGesture(TapGesture().onEnded { recordMember(m) })
                            if (i + 1) % 10 == 0 { AdCardView(slot: "DIRECTORY_INLINE") }
                        }
                    }
                    if shown.isEmpty && !loading {
                        VStack(spacing: 8) {
                            Image(systemName: "person.2").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                            Text("No members match that search.").font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft)
                        }.frame(maxWidth: .infinity).padding(.vertical, 40)
                    }
                    Color.clear.frame(height: 100)
                }
                .padding(.horizontal, 20).padding(.top, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await loadAll(); loadRecord() }
        .onChange(of: query) { _, q in Task { await run(q) } }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("JBN GATI").font(.system(size: 21, weight: .bold, design: .serif)).foregroundStyle(AppTheme.forest)
                Text("MEMBER DIRECTORY").font(.system(size: 9.5, weight: .semibold)).tracking(1.6).foregroundStyle(AppTheme.inkSoft)
            }
            Spacer()
            NavigationLink { MyCardView() } label: {
                ZStack {
                    Circle().fill(AppTheme.forest).frame(width: 40, height: 40)
                    Text(String((session.member?.name ?? "?").prefix(1))).font(.headline).foregroundStyle(.white)
                }.overlay(Circle().stroke(AppTheme.antique, lineWidth: 1.5))
            }
        }.padding(.top, 6)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(AppTheme.inkSoft)
            TextField("", text: $query, prompt: Text("Search name, business, category…").foregroundStyle(AppTheme.inkSoft.opacity(0.7)))
                .font(.system(size: 15.5)).foregroundStyle(AppTheme.ink2)
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(AppTheme.inkSoft.opacity(0.6)) }
            }
        }
        .padding(.horizontal, 16).frame(height: 52)
        .background(AppTheme.paper2, in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(AppTheme.line2))
    }

    // Scrollable chips: top-searched members first, then categories
    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 9) {
                ForEach(topMembers, id: \.slug) { m in
                    Button { query = m.name } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "person.fill").font(.system(size: 10))
                            Text(m.name).font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 8)
                        .background(AppTheme.forest, in: Capsule())
                    }
                }
                ForEach(topCategories, id: \.self) { c in
                    Button { query = c; recordCategory(c) } label: {
                        Text(c).font(.system(size: 13, weight: .medium)).foregroundStyle(AppTheme.forest)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(AppTheme.paper2, in: Capsule())
                            .overlay(Capsule().stroke(AppTheme.line2))
                    }
                }
            }
        }
    }

    private var countRow: some View {
        HStack {
            Text("SHOWING").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(AppTheme.inkSoft)
            Text("\(shown.count) MEMBERS").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(AppTheme.ink2)
            Spacer()
        }
    }

    private func loadAll() async { loading = true; all = (try? await session.api.search()) ?? []; loading = false }
    private func run(_ q: String) async {
        guard q.trimmingCharacters(in: .whitespaces).count >= 2 else { results = []; return }
        let remote = (try? await session.api.search(q)) ?? []
        results = remote.isEmpty
            ? all.filter { [$0.name, $0.company, $0.brandName, $0.category].compactMap { $0 }.joined(separator: " ").localizedCaseInsensitiveContains(q) }
            : remote
    }
    private func recordMember(_ m: SearchItem) {
        guard let s = m.slug, let n = m.name else { return }
        record.members[s] = (record.members[s] ?? 0) + 1
        record.memberNames[s] = n
        saveRecord()
    }
    private func recordCategory(_ c: String) { record.categories[c] = (record.categories[c] ?? 0) + 1; saveRecord() }
    private func saveRecord() { if let d = try? JSONEncoder().encode(record) { UserDefaults.standard.set(d, forKey: "searchRecord") } }
    private func loadRecord() {
        if let d = UserDefaults.standard.data(forKey: "searchRecord"), let r = try? JSONDecoder().decode(SearchRecord.self, from: d) { record = r }
    }
}

// MARK: - Member row (brand under name, no gold/platinum badges)
struct MemberRow: View {
    let item: SearchItem
    private var tags: [String] { [item.category, item.subCategory, item.chapter?.city].compactMap { $0 }.filter { !$0.isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 12) {
                Avatar(url: item.photoUrl, name: item.name, size: 56, premiumColor: item.premiumColor)
                    .overlay(Circle().stroke(AppTheme.antique.opacity(0.5), lineWidth: 1.5))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(item.name ?? "").font(.system(size: 17, weight: .bold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        if item.verified == true {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 13)).foregroundStyle(AppTheme.antique)
                        }
                    }
                    // Brand name (fallback to company)
                    if !item.displayBrand.isEmpty {
                        Text(item.displayBrand).font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest).lineLimit(1)
                    }
                    // Role/Designation
                    if let role = item.roleLabel, !role.isEmpty, role != "MEMBER" {
                        Text(role).font(.system(size: 11.5, weight: .medium)).foregroundStyle(AppTheme.antique).lineLimit(1)
                    }
                    if let city = item.chapter?.city {
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.and.ellipse").font(.system(size: 10))
                            Text(city).font(.system(size: 12))
                        }.foregroundStyle(AppTheme.inkSoft)
                    }
                }
                Spacer()
            }
            if !tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(tags.prefix(3), id: \.self) { t in
                        Text(t.uppercased()).font(.system(size: 9, weight: .bold)).tracking(0.4).foregroundStyle(AppTheme.forest)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(AppTheme.forest.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                    }
                    Spacer()
                }
            }
            HStack(spacing: 10) {
                Spacer()
                NavigationLink { ConversationView(peerName: item.name ?? "", peerSlug: item.slug) } label: {
                    Image(systemName: "bubble.left.fill").font(.system(size: 13)).foregroundStyle(AppTheme.forest)
                        .frame(width: 40, height: 34).background(AppTheme.paper2, in: RoundedRectangle(cornerRadius: 9))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(AppTheme.line2))
                }
                NavigationLink { MemberProfileView(slug: item.slug ?? "") } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "link").font(.system(size: 11, weight: .bold))
                        Text("Connect").font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 14).frame(height: 34)
                    .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 9))
                }
            }
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(AppTheme.line2))
        .shadow(color: AppTheme.forest.opacity(0.06), radius: 10, y: 5)
    }
}
