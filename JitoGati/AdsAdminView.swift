import SwiftUI
import PhotosUI

// Leadership-only (CONVENER / CO_CONVENER / TECHNOLOGY_COORDINATOR) screen for managing
// sponsorship tiers (Title Sponsor, Powered By...), their ad campaigns, signup invites, and the
// revenue overview. Mirrors PremiumCategoriesView.swift's structure where the two overlap.
// Untiered campaigns show under a pinned "Community Spotlight" pseudo-group.
private let AD_SLOTS: [(String, String)] = [
    ("HOME_HERO", "Home header"), ("DIRECTORY_INLINE", "Directory feed"),
    ("SETU_INLINE", "Setu feed"), ("PROFILE_FOOTER", "Digital card footer"),
]

struct AdsAdminView: View {
    @EnvironmentObject var session: Session
    @State private var tab = 0

    var body: some View {
        ZStack {
            ScreenBG()
            VStack(spacing: 0) {
                header
                Picker("", selection: $tab) {
                    Text("Tiers").tag(0); Text("Invites").tag(1); Text("Revenue").tag(2)
                }.pickerStyle(.segmented).padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 10)
                Group {
                    if tab == 0 { AdTiersTab() }
                    else if tab == 1 { AdInvitesTab() }
                    else { AdOverviewTab() }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text("LEADERSHIP · MONETIZATION").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                Text("Ads & sponsors").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
            }
            Spacer()
        }.padding(.horizontal, 20).padding(.top, 6)
    }
}

private struct AdTiersTab: View {
    @EnvironmentObject var session: Session
    @State private var tiers: [SponsorshipTier] = []
    @State private var campaigns: [AdCampaign] = []
    @State private var showCreateTier = false

    private var spotlightCount: Int { campaigns.filter { $0.tierId == nil }.count }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Spacer()
                    Button { showCreateTier = true } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: 24)).foregroundStyle(AppTheme.forest)
                    }
                }
                NavigationLink {
                    AdTierDetailView(tier: nil, campaigns: campaigns.filter { $0.tierId == nil }, onChange: { Task { await load() } })
                } label: {
                    row(name: "Community Spotlight", color: "#8A8471", priority: nil, count: spotlightCount, active: true)
                }.buttonStyle(.plain)
                ForEach(tiers) { tier in
                    NavigationLink {
                        AdTierDetailView(tier: tier, campaigns: campaigns.filter { $0.tierId == tier.id }, onChange: { Task { await load() } })
                    } label: {
                        row(name: tier.name, color: tier.color, priority: tier.priority, count: campaigns.filter { $0.tierId == tier.id }.count, active: tier.active)
                    }.buttonStyle(.plain)
                }
                Color.clear.frame(height: 40)
            }.padding(.horizontal, 20)
        }
        .task { await load() }
        .sheet(isPresented: $showCreateTier) { CreateAdTierSheet(onCreated: { Task { await load() } }) }
    }

    private func row(name: String, color: String, priority: Int?, count: Int, active: Bool) -> some View {
        HStack(spacing: 12) {
            Circle().fill(Color(hexString: color) ?? AppTheme.forest).frame(width: 34, height: 34)
                .overlay(Image(systemName: "megaphone.fill").font(.system(size: 13)).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                Text("\(priority.map { "Priority \($0) · " } ?? "")\(count) campaign(s)\(active ? "" : " · Inactive")")
                    .font(.system(size: 12)).foregroundStyle(active ? AppTheme.inkSoft : Color(hex: 0xC0392B))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
        }
        .padding(14)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
    }

    private func load() async {
        tiers = (try? await session.api.adTiers(chapterId: session.member?.chapterId)) ?? []
        campaigns = (try? await session.api.adCampaigns()) ?? []
    }
}

private struct CreateAdTierSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    var onCreated: () -> Void
    @State private var name = ""
    @State private var priority = "10"
    @State private var color = Color(hex: 0xB8873A)
    @State private var busy = false
    @State private var msg: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Sponsorship tier") {
                    TextField("Name (e.g. Title Sponsor)", text: $name)
                    TextField("Priority (lower = higher rank)", text: $priority).keyboardType(.numberPad)
                    ColorPicker("Color", selection: $color, supportsOpacity: false)
                }
                if let msg { Text(msg).foregroundStyle(.red).font(.system(size: 13)) }
            }
            .navigationTitle("New Tier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Saving…" : "Create") { create() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                }
            }
        }
    }

    private func create() {
        busy = true
        Task { @MainActor in
            do {
                try await session.api.createAdTier(CreateTierReq(
                    chapterId: session.member?.chapterId, name: name, priority: Int(priority) ?? 100, color: color.hexString
                ))
                onCreated(); dismiss()
            } catch { msg = "Could not create tier." }
            busy = false
        }
    }
}

private struct AdTierDetailView: View {
    @EnvironmentObject var session: Session
    let tier: SponsorshipTier?
    let campaigns: [AdCampaign]
    var onChange: () -> Void

    @State private var name: String
    @State private var priority: String
    @State private var color: Color
    @State private var active: Bool
    @State private var showCreateCampaign = false
    @State private var activating: AdCampaign?

    init(tier: SponsorshipTier?, campaigns: [AdCampaign], onChange: @escaping () -> Void) {
        self.tier = tier
        self.campaigns = campaigns
        self.onChange = onChange
        _name = State(initialValue: tier?.name ?? "")
        _priority = State(initialValue: String(tier?.priority ?? 100))
        _color = State(initialValue: Color(hexString: tier?.color ?? "#8A8471") ?? .gray)
        _active = State(initialValue: tier?.active ?? true)
    }

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    if let tier {
                        settingsCard(tier)
                    }
                    campaignsCard
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20).padding(.top, 8)
            }
        }
        .navigationTitle(tier?.name ?? "Community Spotlight").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCreateCampaign) {
            CreateAdCampaignSheet(tierId: tier?.id, onCreated: onChange)
        }
        .sheet(item: $activating) { c in
            ActivateAdCampaignSheet(campaign: c, onActivated: onChange)
        }
    }

    private func settingsCard(_ tier: SponsorshipTier) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Tier settings")
                FormField(placeholder: "Name", text: $name, icon: "tag")
                FormField(placeholder: "Priority", text: $priority, icon: "arrow.up.arrow.down").keyboardType(.numberPad)
                ColorPicker("Color", selection: $color, supportsOpacity: false)
                Toggle("Active", isOn: $active).tint(AppTheme.forest)
                Button("Save changes") { Task { await save(tier) } }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 10))
                Button(role: .destructive) { Task { await deleteTier(tier) } } label: {
                    Text("Delete tier").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: 0xC0392B))
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                }
            }
        }
    }

    private var campaignsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    sectionTitle("Campaigns (\(campaigns.count))")
                    Spacer()
                    Button { showCreateCampaign = true } label: { Image(systemName: "plus.circle.fill").foregroundStyle(AppTheme.forest) }
                }
                if campaigns.isEmpty {
                    Text("No campaigns yet.").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                }
                ForEach(campaigns) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(c.title).font(.system(size: 14, weight: .medium)).foregroundStyle(AppTheme.ink2)
                            statusPill(c.status)
                        }
                        Text("\(c.sponsor?.name ?? "")\(c.sponsor?.member != nil ? " (member)" : "") · \(AD_SLOTS.first { $0.0 == c.slot }?.1 ?? c.slot) · \(c.impressions) views · \(c.clicks) clicks")
                            .font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                        HStack(spacing: 10) {
                            if c.status == "DRAFT" || c.status == "PENDING_APPROVAL" {
                                Button("Activate") { activating = c }
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(AppTheme.forest)
                            }
                            if c.status == "LIVE" {
                                Button("Pause") { Task { try? await session.api.pauseAdCampaign(c.id); onChange() } }
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(AppTheme.inkSoft)
                            }
                            if c.status == "PAUSED" {
                                Button("Resume") { Task { try? await session.api.resumeAdCampaign(c.id); onChange() } }
                                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(AppTheme.forest)
                            }
                            Button("Remove") { Task { try? await session.api.deleteAdCampaign(c.id); onChange() } }
                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(hex: 0xC0392B))
                        }
                    }.padding(.vertical, 6)
                    Divider()
                }
            }
        }
    }

    private func statusPill(_ status: String) -> some View {
        let (bg, fg, label): (Color, Color, String) = {
            switch status {
            case "LIVE": return (Color(hex: 0xE7EEE3), Color(hex: 0x33542F), status)
            case "PAUSED": return (Color(hex: 0xF3E7D3), Color(hex: 0x8A5A18), status)
            case "PENDING_APPROVAL": return (Color(hex: 0xF3E7D3), Color(hex: 0x8A5A18), "PENDING REVIEW")
            default: return (Color(hex: 0xEFEBE0), AppTheme.inkSoft, status)
            }
        }()
        return Text(label).font(.system(size: 9.5, weight: .bold)).tracking(0.5).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 2).background(bg, in: Capsule())
    }

    private func save(_ tier: SponsorshipTier) async {
        try? await session.api.updateAdTier(tier.id, UpdateTierReq(name: name, priority: Int(priority) ?? tier.priority, color: color.hexString, active: active))
        onChange()
    }
    private func deleteTier(_ tier: SponsorshipTier) async {
        try? await session.api.deleteAdTier(tier.id)
        onChange()
    }
}

private struct ActivateAdCampaignSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let campaign: AdCampaign
    var onActivated: () -> Void
    @State private var startsAt = Date()
    @State private var endsAt = Date().addingTimeInterval(30 * 86400)
    @State private var busy = false
    @State private var msg: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Confirm the offline payment, then set the run window") {
                    DatePicker("Runs from", selection: $startsAt, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("Runs until", selection: $endsAt, displayedComponents: [.date, .hourAndMinute])
                }
                if let msg { Text(msg).foregroundStyle(.red).font(.system(size: 13)) }
            }
            .navigationTitle("Activate \"\(campaign.title)\"").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Activating…" : "Go live") { activate() }.disabled(busy || endsAt <= startsAt)
                }
            }
        }
    }

    private func activate() {
        busy = true
        Task { @MainActor in
            do {
                let iso = ISO8601DateFormatter()
                try await session.api.activateAdCampaign(campaign.id, startsAt: iso.string(from: startsAt), endsAt: iso.string(from: endsAt))
                onActivated(); dismiss()
            } catch { msg = "Could not activate — check the dates." }
            busy = false
        }
    }
}

private struct CreateAdCampaignSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let tierId: String?
    var onCreated: () -> Void

    @State private var sponsorName = ""
    @State private var members: [MemberLite] = []
    @State private var memberId: String?
    @State private var slot = "HOME_HERO"
    @State private var title = ""
    @State private var targetUrl = ""
    @State private var imageUrl: String?
    @State private var videoUrl: String?
    @State private var logoUrl: String?
    @State private var creativeItem: PhotosPickerItem?
    @State private var logoItem: PhotosPickerItem?
    @State private var uploading = false
    @State private var busy = false
    @State private var msg: String?

    private var canCreate: Bool {
        !sponsorName.trimmingCharacters(in: .whitespaces).isEmpty && !title.trimmingCharacters(in: .whitespaces).isEmpty
            && (memberId != nil || !targetUrl.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Campaign") {
                    TextField("Sponsor name", text: $sponsorName)
                    Picker("Link to member (optional)", selection: $memberId) {
                        Text("Not a member — external sponsor").tag(String?.none)
                        ForEach(members) { m in Text(m.name ?? "").tag(String?.some(m.id)) }
                    }
                    Picker("Placement", selection: $slot) {
                        ForEach(AD_SLOTS, id: \.0) { s in Text(s.1).tag(s.0) }
                    }
                    TextField("Ad title", text: $title)
                    if memberId == nil {
                        TextField("Link (https://…)", text: $targetUrl).keyboardType(.URL).textInputAutocapitalization(.never)
                    }
                }
                Section("Creative — image or video, max 30s / 4K") {
                    PhotosPicker("Choose creative", selection: $creativeItem, matching: .any(of: [.images, .videos]))
                    if uploading { ProgressView() }
                    if let imageUrl, let url = mediaURL(imageUrl) {
                        AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.clear }.frame(height: 80)
                    }
                    if videoUrl != nil { Label("Video attached", systemImage: "checkmark.circle.fill").foregroundStyle(AppTheme.forest) }
                }
                Section("Business logo — shown on the pre-login sponsor strip") {
                    PhotosPicker("Choose logo", selection: $logoItem, matching: .images)
                    if let logoUrl, let url = mediaURL(logoUrl) {
                        AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.clear }.frame(height: 50)
                    }
                }
                if let msg { Text(msg).foregroundStyle(.red).font(.system(size: 13)) }
            }
            .navigationTitle("New Campaign")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Saving…" : "Create") { create() }.disabled(!canCreate || busy)
                }
            }
            .task { members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? [] }
            .onChange(of: creativeItem) { _, newItem in
                Task {
                    guard let newItem, let data = try? await newItem.loadTransferable(type: Data.self) else { return }
                    uploading = true
                    if let r = try? await session.api.uploadAdCreative(data, filename: "creative", mime: "application/octet-stream") {
                        if r.kind == "video" { videoUrl = r.url; imageUrl = nil } else { imageUrl = r.url; videoUrl = nil }
                    }
                    uploading = false
                }
            }
            .onChange(of: logoItem) { _, newItem in
                Task {
                    guard let newItem, let data = try? await newItem.loadTransferable(type: Data.self) else { return }
                    if let r = try? await session.api.uploadAdCreative(data, filename: "logo", mime: "application/octet-stream") { logoUrl = r.url }
                }
            }
        }
    }

    private func create() {
        busy = true
        Task { @MainActor in
            do {
                let sponsors = try await session.api.adSponsors()
                let existing = sponsors.first { $0.name.lowercased() == sponsorName.trimmingCharacters(in: .whitespaces).lowercased() }
                let sponsor: Sponsor
                if let existing {
                    sponsor = existing
                } else {
                    sponsor = try await session.api.createAdSponsor(CreateSponsorReq(name: sponsorName.trimmingCharacters(in: .whitespaces), contact: nil, memberId: memberId))
                }
                try await session.api.createAdCampaign(CreateCampaignReq(
                    tierId: tierId, chapterId: session.member?.chapterId, sponsorId: sponsor.id, slot: slot,
                    title: title, imageUrl: imageUrl, videoUrl: videoUrl, logoUrl: logoUrl,
                    targetUrl: targetUrl.isEmpty ? nil : targetUrl, startsAt: nil, endsAt: nil
                ))
                onCreated(); dismiss()
            } catch { msg = "Could not create campaign." }
            busy = false
        }
    }
}

private struct AdInvitesTab: View {
    @EnvironmentObject var session: Session
    @State private var invites: [AdSignupInvite] = []
    @State private var showInvite = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("For a member who's already agreed to sponsor with you.").font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft)
                    Spacer()
                    Button { showInvite = true } label: { Image(systemName: "plus.circle.fill").font(.system(size: 24)).foregroundStyle(AppTheme.forest) }
                }
                if invites.isEmpty {
                    Text("No invites sent yet.").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                }
                ForEach(invites) { iv in
                    GlassCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(iv.member?.name ?? "").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                Text("\(iv.tier?.name ?? "Community Spotlight") · deadline \(formatted(iv.deadline))").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                            }
                            Spacer()
                            statusPill(iv.status)
                        }
                    }
                }
                Color.clear.frame(height: 40)
            }.padding(.horizontal, 20).padding(.top, 4)
        }
        .task { await load() }
        .sheet(isPresented: $showInvite) { CreateAdInviteSheet(onCreated: { Task { await load() } }) }
    }

    private func statusPill(_ status: String) -> some View {
        let (bg, fg): (Color, Color) = {
            switch status {
            case "SUBMITTED": return (Color(hex: 0xE7EEE3), Color(hex: 0x33542F))
            case "EXPIRED": return (Color(hex: 0xFBEAE7), Color(hex: 0xC0392B))
            default: return (Color(hex: 0xF3E7D3), Color(hex: 0x8A5A18))
            }
        }()
        return Text(status).font(.system(size: 9.5, weight: .bold)).tracking(0.5).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 3).background(bg, in: Capsule())
    }

    private func formatted(_ iso: String) -> String {
        guard let d = ISO8601DateFormatter().date(from: iso) else { return iso }
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
        return f.string(from: d)
    }

    private func load() async { invites = (try? await session.api.adInvites()) ?? [] }
}

private struct CreateAdInviteSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    var onCreated: () -> Void

    @State private var members: [MemberLite] = []
    @State private var tiers: [SponsorshipTier] = []
    @State private var memberId: String?
    @State private var tierId: String?
    @State private var deadline = Date().addingTimeInterval(7 * 86400)
    @State private var busy = false
    @State private var msg: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Member", selection: $memberId) {
                        Text("Select…").tag(String?.none)
                        ForEach(members) { m in Text(m.name ?? "").tag(String?.some(m.id)) }
                    }
                    Picker("Kind of ad", selection: $tierId) {
                        Text("Community Spotlight (untiered)").tag(String?.none)
                        ForEach(tiers) { t in Text(t.name).tag(String?.some(t.id)) }
                    }
                    DatePicker("Deadline to submit", selection: $deadline, displayedComponents: [.date, .hourAndMinute])
                }
                if let msg { Text(msg).foregroundStyle(.red).font(.system(size: 13)) }
            }
            .navigationTitle("Invite a member")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Sending…" : "Send invite") { send() }.disabled(memberId == nil || busy)
                }
            }
            .task {
                members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? []
                tiers = (try? await session.api.adTiers(chapterId: session.member?.chapterId)) ?? []
            }
        }
    }

    private func send() {
        guard let memberId else { return }
        busy = true
        Task { @MainActor in
            do {
                let iso = ISO8601DateFormatter()
                try await session.api.createAdInvite(CreateInviteReq(memberId: memberId, tierId: tierId, deadline: iso.string(from: deadline)))
                onCreated(); dismiss()
            } catch { msg = "Could not send invite." }
            busy = false
        }
    }
}

private struct AdOverviewTab: View {
    @EnvironmentObject var session: Session
    @State private var overview: AdsOverview?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                if let overview {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        stat("Live ads", "\(overview.totals.activeCampaigns)")
                        stat("Pending review", "\(overview.totals.pendingApproval)")
                        stat("Impressions", "\(overview.totals.impressions)")
                        stat("Clicks", "\(overview.totals.clicks)")
                        stat("Leads", "\(overview.totals.leads)")
                        stat("Revenue", money(overview.totals.revenueInr))
                    }
                    ForEach(overview.campaigns) { c in
                        GlassCard {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                Text("\(c.sponsorName ?? "") · \(c.tierName ?? "Spotlight") · \(c.status)").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                                HStack(spacing: 14) {
                                    metric("Views", "\(c.impressions)")
                                    metric("Clicks", "\(c.clicks)")
                                    metric("Leads", "\(c.leadsCount)")
                                    metric("Revenue", money(c.dealsTotalInr))
                                }.padding(.top, 4)
                            }
                        }
                    }
                    if overview.campaigns.isEmpty { Text("No campaigns yet.").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft) }
                } else {
                    ProgressView().padding(.top, 40)
                }
                Color.clear.frame(height: 40)
            }.padding(.horizontal, 20).padding(.top, 4)
        }
        .task { overview = try? await session.api.adsOverview() }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.system(size: 10, weight: .bold)).tracking(0.5).foregroundStyle(AppTheme.inkSoft)
            Text(value).font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
    }
    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 13, weight: .bold)).foregroundStyle(AppTheme.ink2)
            Text(label).font(.system(size: 9.5)).foregroundStyle(AppTheme.inkSoft)
        }
    }
    private func money(_ n: Double) -> String { "₹" + String(format: "%.0f", n) }
}
