import SwiftUI

private let SLOT_LABELS: [String: String] = ["HOME_HERO": "Home header", "DIRECTORY_INLINE": "Directory feed", "SETU_INLINE": "Setu feed", "PROFILE_FOOTER": "Digital card footer"]
private func money(_ n: Double) -> String { "₹" + String(format: "%.0f", n) }

// Member-facing performance dashboard for every ad they sponsor, named or Community Spotlight.
// A campaign's card disappears from here the moment leadership removes it (AdsService.removeCampaign
// cascades), matching "the dashboard closes once the ad is removed."
struct MyAdsView: View {
    @EnvironmentObject var session: Session
    @State private var campaigns: [AdCampaignStats] = []
    @State private var loaded = false

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("MY ADS").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Ad performance").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        Text("Closed-out business amounts are private to you and chapter leadership only.")
                            .font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft)
                    }.padding(.top, 6)

                    if loaded && campaigns.isEmpty {
                        GlassCard {
                            Text("You don't have any ads yet. If leadership invites you to sponsor one, you'll get a notification with a form to fill in.")
                                .font(.system(size: 13.5)).foregroundStyle(AppTheme.inkSoft)
                        }
                    }
                    ForEach(campaigns) { c in AdStatsCard(c: c, onChanged: { Task { await load() } }) }
                    Color.clear.frame(height: 60)
                }.padding(.horizontal, 20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    private func load() async {
        campaigns = (try? await session.api.myAdCampaigns()) ?? []
        loaded = true
    }
}

private struct AdStatsCard: View {
    @EnvironmentObject var session: Session
    let c: AdCampaignStats
    var onChanged: () -> Void
    @State private var expanded = false
    @State private var deals: [AdDeal] = []
    @State private var amount = ""
    @State private var note = ""
    @State private var busy = false
    @State private var err: String?

    private var canLogDeal: Bool { ["LIVE", "PAUSED", "ENDED"].contains(c.status) }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                        Text("\(c.tierName ?? "Community Spotlight") · \(SLOT_LABELS[c.slot] ?? c.slot)").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                        statusPill(c.status)
                    }
                    Spacer()
                    if let days = c.daysRemaining, c.status == "LIVE" {
                        VStack(spacing: 0) {
                            Text("\(days)").font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(AppTheme.ink2)
                            Text(days == 1 ? "day left" : "days left").font(.system(size: 9.5)).foregroundStyle(AppTheme.inkSoft)
                        }
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    metric("Impressions", "\(c.impressions)")
                    metric("Clicks", "\(c.clicks)")
                    metric("Click rate", "\(c.ctr)%")
                    metric("Leads", "\(c.leadsCount)")
                    metric("Deals closed", "\(c.dealsCount)")
                    metric("Business value", money(c.dealsTotalInr))
                }

                if canLogDeal {
                    Divider()
                    Button { expanded.toggle(); if expanded && deals.isEmpty { Task { await loadDeals() } } } label: {
                        HStack { Text(expanded ? "Hide" : "Log a closed deal").font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest); Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: 10)).foregroundStyle(AppTheme.forest) }
                    }
                    if expanded {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                TextField("Amount (₹)", text: $amount).keyboardType(.numberPad)
                                    .padding(10).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).stroke(AppTheme.line2))
                                TextField("Note (optional)", text: $note)
                                    .padding(10).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).stroke(AppTheme.line2))
                            }
                            if let err { Text(err).font(.system(size: 12)).foregroundStyle(Color(hex: 0xC0392B)) }
                            Button(busy ? "Adding…" : "Add") { logDeal() }
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).padding(.vertical, 9)
                                .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 9))
                                .disabled(busy)
                            ForEach(deals) { d in
                                HStack {
                                    Text(dealLine(d)).font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft)
                                    Spacer()
                                    Text(money(d.amountInr)).font(.system(size: 12.5, weight: .bold)).foregroundStyle(AppTheme.ink2)
                                }
                                Divider()
                            }
                        }
                    }
                }
            }
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label.uppercased()).font(.system(size: 8.5, weight: .bold)).tracking(0.3).foregroundStyle(AppTheme.inkSoft)
            Text(value).font(.system(size: 14, weight: .bold)).foregroundStyle(AppTheme.ink2)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusPill(_ status: String) -> some View {
        let (bg, fg, label): (Color, Color, String) = {
            switch status {
            case "LIVE": return (Color(hex: 0xE7EEE3), Color(hex: 0x33542F), status)
            case "PAUSED": return (Color(hex: 0xF3E7D3), Color(hex: 0x8A5A18), status)
            case "PENDING_APPROVAL": return (Color(hex: 0xF3E7D3), Color(hex: 0x8A5A18), "AWAITING REVIEW")
            default: return (Color(hex: 0xEFEBE0), AppTheme.inkSoft, status)
            }
        }()
        return Text(label).font(.system(size: 9, weight: .bold)).tracking(0.4).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 3).background(bg, in: Capsule())
    }

    private func dealLine(_ d: AdDeal) -> String {
        let f = DateFormatter(); f.dateStyle = .medium
        let date = ISO8601DateFormatter().date(from: d.createdAt).map { f.string(from: $0) } ?? ""
        return d.note?.isEmpty == false ? "\(date) · \(d.note!)" : date
    }

    private func loadDeals() async { deals = (try? await session.api.myAdDeals(campaignId: c.id)) ?? [] }

    private func logDeal() {
        guard let n = Double(amount), n > 0 else { err = "Enter a valid amount."; return }
        busy = true; err = nil
        Task { @MainActor in
            do {
                try await session.api.addAdDeal(campaignId: c.id, CreateDealReq(amountInr: n, note: note.trimmingCharacters(in: .whitespaces).isEmpty ? nil : note))
                amount = ""; note = ""
                await loadDeals(); onChanged()
            } catch { err = "Could not log this — try again." }
            busy = false
        }
    }
}
