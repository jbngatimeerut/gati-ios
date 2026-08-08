import SwiftUI
import PhotosUI

// Leadership-only (CONVENER / CO_CONVENER / TECHNOLOGY_COORDINATOR) screen for managing
// sponsorship tiers (Title Sponsor, Powered By...) and their ad campaigns — mirrors
// PremiumCategoriesView.swift's structure exactly. Untiered campaigns show under a pinned
// "Community Spotlight" pseudo-group, matching the web admin page's convention.
private let AD_SLOTS: [(String, String)] = [
    ("HOME_HERO", "Home header"), ("DIRECTORY_INLINE", "Directory feed"),
    ("SETU_INLINE", "Setu feed"), ("PROFILE_FOOTER", "Digital card footer"),
    ("SPONSORS_PAGE", "Sponsors page only"),
]

struct AdsAdminView: View {
    @EnvironmentObject var session: Session
    @State private var tiers: [SponsorshipTier] = []
    @State private var campaigns: [AdCampaign] = []
    @State private var showCreateTier = false

    private var spotlightCount: Int { campaigns.filter { $0.tierId == nil }.count }

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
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
                }.padding(.horizontal, 20).padding(.top, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(isPresented: $showCreateTier) { CreateAdTierSheet(onCreated: { Task { await load() } }) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text("LEADERSHIP · MONETIZATION").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                Text("Ads & sponsors").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
            }
            Spacer()
            Button { showCreateTier = true } label: {
                Image(systemName: "plus.circle.fill").font(.system(size: 26)).foregroundStyle(AppTheme.forest)
            }
        }.padding(.top, 6)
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
                        Text("\(c.sponsor?.name ?? "") · \(AD_SLOTS.first { $0.0 == c.slot }?.1 ?? c.slot) · \(c.impressions) views · \(c.clicks) clicks")
                            .font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                        HStack(spacing: 10) {
                            if c.status == "DRAFT" {
                                Button("Approve") { Task { try? await session.api.approveAdCampaign(c.id); onChange() } }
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
        let (bg, fg): (Color, Color) = {
            switch status {
            case "LIVE": return (Color(hex: 0xE7EEE3), Color(hex: 0x33542F))
            case "PAUSED": return (Color(hex: 0xF3E7D3), Color(hex: 0x8A5A18))
            default: return (Color(hex: 0xEFEBE0), AppTheme.inkSoft)
            }
        }()
        return Text(status).font(.system(size: 9.5, weight: .bold)).tracking(0.5).foregroundStyle(fg)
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

private struct CreateAdCampaignSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let tierId: String?
    var onCreated: () -> Void

    @State private var sponsorName = ""
    @State private var slot = "HOME_HERO"
    @State private var title = ""
    @State private var targetUrl = ""
    @State private var imageUrl: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var uploading = false
    @State private var busy = false
    @State private var msg: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Campaign") {
                    TextField("Sponsor name", text: $sponsorName)
                    Picker("Placement", selection: $slot) {
                        ForEach(AD_SLOTS, id: \.0) { s in Text(s.1).tag(s.0) }
                    }
                    TextField("Ad title", text: $title)
                    TextField("Link (https://…)", text: $targetUrl).keyboardType(.URL).textInputAutocapitalization(.never)
                }
                Section("Creative") {
                    PhotosPicker("Choose image", selection: $photoItem, matching: .images)
                    if uploading { ProgressView() }
                    if let imageUrl, let url = mediaURL(imageUrl) {
                        AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                            .frame(height: 80)
                    }
                }
                if let msg { Text(msg).foregroundStyle(.red).font(.system(size: 13)) }
            }
            .navigationTitle("New Campaign")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Saving…" : "Create") { create() }
                        .disabled(sponsorName.trimmingCharacters(in: .whitespaces).isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty || targetUrl.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                }
            }
            .onChange(of: photoItem) { _, newItem in
                Task {
                    guard let newItem, let data = try? await newItem.loadTransferable(type: Data.self) else { return }
                    uploading = true
                    imageUrl = try? await session.api.uploadAdCreative(data)
                    uploading = false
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
                    sponsor = try await session.api.createAdSponsor(CreateSponsorReq(name: sponsorName.trimmingCharacters(in: .whitespaces), contact: nil, memberId: nil))
                }
                try await session.api.createAdCampaign(CreateCampaignReq(
                    tierId: tierId, chapterId: session.member?.chapterId, sponsorId: sponsor.id, slot: slot,
                    title: title, imageUrl: imageUrl, targetUrl: targetUrl, startsAt: nil, endsAt: nil
                ))
                onCreated(); dismiss()
            } catch { msg = "Could not create campaign." }
            busy = false
        }
    }
}
