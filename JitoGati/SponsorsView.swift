import SwiftUI

// Public: every live sponsor is guaranteed a listing here, regardless of which other zone(s)
// their campaign is placed in.
struct SponsorsView: View {
    @EnvironmentObject var session: Session
    @State private var groups: [SponsorGroup] = []
    @State private var loading = true

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Our sponsors").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        Text("The businesses supporting JBN Gati's community and technology costs.")
                            .font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                    }.padding(.top, 6)

                    if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                    } else if groups.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "megaphone").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                            Text("No sponsors yet.").font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft)
                        }.frame(maxWidth: .infinity).padding(.vertical, 50)
                    } else {
                        ForEach(groups, id: \.tier) { group in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(group.tier).font(.system(size: 16, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                                ForEach(group.campaigns) { c in
                                    Link(destination: URL(string: c.targetUrl) ?? URL(string: "about:blank")!) {
                                        HStack(spacing: 12) {
                                            if let url = mediaURL(c.imageUrl) {
                                                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.15) }
                                                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10))
                                            }
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(c.title).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                                if let name = c.sponsor?.name { Text(name).font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft) }
                                            }
                                            Spacer()
                                            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                                        }
                                        .padding(14)
                                        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
                                    }
                                    .simultaneousGesture(TapGesture().onEnded { Task { try? await session.api.trackAdClick(c.id) } })
                                    .task { try? await session.api.trackAdImpression(c.id) }
                                }
                            }
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            groups = (try? await session.api.sponsorsPage()) ?? []
            loading = false
        }
    }
}
