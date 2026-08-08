import SwiftUI

// Named-sponsor logo strip for the pre-login screen — the "front page" placement for named
// sponsorship (there's no member session yet, so this only ever opens the sponsor's public web
// card or external link, never an in-app profile push). Renders nothing when there are no live
// named sponsors.
struct SponsorLogoStrip: View {
    @EnvironmentObject var session: Session
    @State private var sponsors: [NamedSponsorLogo] = []

    var body: some View {
        Group {
            if !sponsors.isEmpty {
                VStack(spacing: 10) {
                    Text("PROUDLY SUPPORTED BY").font(.system(size: 9.5, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.inkSoft)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 22) {
                            ForEach(sponsors) { s in
                                Button { open(s) } label: {
                                    VStack(spacing: 5) {
                                        if let url = mediaURL(s.logoUrl) {
                                            AsyncImage(url: url) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                                                .frame(height: 34)
                                        }
                                        if let tierName = s.tierName {
                                            Text(tierName.uppercased()).font(.system(size: 8.5, weight: .bold)).tracking(0.4).foregroundStyle(AppTheme.antique)
                                        }
                                    }
                                }.buttonStyle(.plain)
                            }
                        }.padding(.horizontal, 4)
                    }
                }
                .padding(.bottom, 22)
            }
        }
        .task {
            sponsors = (try? await session.api.namedSponsorLogos()) ?? []
        }
    }

    private func open(_ s: NamedSponsorLogo) {
        guard let raw = s.linkUrl else { return }
        let url: URL?
        if s.linkIsProfile {
            let base = AppConfig.apiBase.hasSuffix("/") ? AppConfig.apiBase : AppConfig.apiBase + "/"
            url = URL(string: base + raw.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        } else if raw.hasPrefix("http://") || raw.hasPrefix("https://") {
            url = URL(string: raw)
        } else {
            url = nil
        }
        if let url { UIApplication.shared.open(url) }
    }
}
