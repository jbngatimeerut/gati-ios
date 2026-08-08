import SwiftUI
import AVKit

// A single horizontal ad banner, reused for every placement zone — never its own screen. Renders
// nothing if the zone has no live ad. Fires an impression once on appear and a click on tap. When
// the sponsor is a linked community member, tapping pushes straight to their digital-card profile
// (carrying the campaign id so a submitted lead is attributed back to this ad); otherwise it opens
// the sponsor's own external link.
struct AdCardView: View {
    let slot: String
    var chapterId: String? = nil
    @EnvironmentObject var session: Session
    @State private var ad: AdCampaign?
    @State private var impressionFired = false

    var body: some View {
        Group {
            if let ad {
                Group {
                    if ad.linkIsProfile == true, let slug = ad.sponsor?.member?.slug {
                        NavigationLink { MemberProfileView(slug: slug, campaignId: ad.id) } label: { banner(ad) }
                    } else if let urlStr = ad.linkUrl ?? ad.targetUrl, let url = URL(string: urlStr), url.scheme == "http" || url.scheme == "https" {
                        Link(destination: url) { banner(ad) }
                    }
                }
                .buttonStyle(.plain)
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

    @ViewBuilder private func banner(_ ad: AdCampaign) -> some View {
        HStack(spacing: 0) {
            media(ad).frame(width: 96, height: 72).clipped()
            VStack(alignment: .leading, spacing: 2) {
                Text("SPONSORED\(ad.tier.map { " · \($0.name.uppercased())" } ?? "")")
                    .font(.system(size: 9.5, weight: .bold)).tracking(0.5).foregroundStyle(AppTheme.inkSoft.opacity(0.7))
                Text(ad.title).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(AppTheme.ink2).lineLimit(1)
                if let name = ad.sponsor?.name { Text(name).font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft).lineLimit(1) }
            }
            .padding(.horizontal, 12)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft.opacity(0.5)).padding(.trailing, 12)
        }
        .frame(minHeight: 72)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
    }

    @ViewBuilder private func media(_ ad: AdCampaign) -> some View {
        if let v = ad.videoUrl, let url = mediaURL(v) {
            LoopingVideoView(url: url)
        } else if let url = mediaURL(ad.imageUrl) {
            AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.15) }
        } else {
            Color.gray.opacity(0.1)
        }
    }
}

// Muted, looping, silent video playback for small ad-banner thumbnails — AVKit's VideoPlayer
// always shows native transport controls, which is wrong for a passive banner, so this wraps
// AVPlayerLayer directly instead.
struct LoopingVideoView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        let item = AVPlayerItem(url: url)
        let player = AVQueuePlayer()
        view.looper = AVPlayerLooper(player: player, templateItem: item)
        player.isMuted = true
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        player.play()
        return view
    }
    func updateUIView(_ uiView: PlayerContainerView, context: Context) {}

    final class PlayerContainerView: UIView {
        var looper: AVPlayerLooper?
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
