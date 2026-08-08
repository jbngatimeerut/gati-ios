import SwiftUI

// Renders one native-styled ad card for a placement zone, or nothing if the zone has no live
// ads — never a popup, never blocking. Fires an impression once on appear and a click on tap.
struct AdCardView: View {
    let slot: String
    var chapterId: String? = nil
    @EnvironmentObject var session: Session
    @State private var ad: AdCampaign?
    @State private var impressionFired = false

    var body: some View {
        Group {
            if let ad {
                Link(destination: URL(string: ad.targetUrl) ?? URL(string: "about:blank")!) {
                    HStack(spacing: 12) {
                        if let url = mediaURL(ad.imageUrl) {
                            AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.15) }
                                .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SPONSORED\(ad.tier.map { " · \($0.name.uppercased())" } ?? "")")
                                .font(.system(size: 9.5, weight: .bold)).tracking(0.5).foregroundStyle(AppTheme.inkSoft.opacity(0.7))
                            Text(ad.title).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                            if let name = ad.sponsor?.name { Text(name).font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft) }
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                    }
                    .padding(14)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
                }
                .simultaneousGesture(TapGesture().onEnded { Task { try? await session.api.trackAdClick(ad.id) } })
            }
        }
        .task {
            let ads = (try? await session.api.serveAds(slot: slot, chapterId: chapterId)) ?? []
            ad = ads.first
        }
        .onChange(of: ad?.id) { _, newId in
            guard let newId, !impressionFired else { return }
            impressionFired = true
            Task { try? await session.api.trackAdImpression(newId) }
        }
    }
}
