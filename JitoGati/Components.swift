import SwiftUI

struct Avatar: View {
    let url: String?
    let name: String?
    var size: CGFloat = 60
    // Hex string (e.g. "#D4AF37") from the member's premium category, if any — nil for a
    // regular member. Drives both the colored ring and the small badge, so every screen that
    // passes this through automatically gets the same premium visual identity.
    var premiumColor: String? = nil

    private var ringColor: Color? { premiumColor.flatMap { Color(hexString: $0) } }

    var body: some View {
        ZStack {
            Group {
                if let u = mediaURL(url) {
                    AsyncImage(url: u) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else if phase.error != nil {
                            fallback
                        } else {
                            Color.black.opacity(0.06)
                        }
                    }
                } else {
                    fallback
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(
                Circle().stroke(ringColor ?? .clear, lineWidth: max(2, size * 0.045))
            )

            if let ringColor {
                Image(systemName: "crown.fill")
                    .font(.system(size: max(9, size * 0.24), weight: .bold))
                    .foregroundStyle(.white)
                    .padding(size * 0.09)
                    .background(ringColor, in: Circle())
                    .overlay(Circle().stroke(Color.white, lineWidth: 1.2))
                    .offset(x: size * 0.36, y: size * 0.36)
            }
        }
        .frame(width: size, height: size)
    }

    private var fallback: some View {
        ZStack {
            Color.black.opacity(0.06)
            Text(String((name ?? "?").prefix(1))).font(.headline).foregroundStyle(AppTheme.inkSoft)
        }
    }
}

// Cover/banner image with a real failure state (unlike a 2-closure AsyncImage, which shows the
// same placeholder for "still loading" and "the URL 404'd" — indistinguishable to the user).
struct CoverImage: View {
    let url: String?
    var body: some View {
        Group {
            if let u = mediaURL(url) {
                AsyncImage(url: u) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if phase.error != nil {
                        fallback
                    } else {
                        Color(hex: 0x8B93A1)
                    }
                }
            } else {
                fallback
            }
        }
    }
    private var fallback: some View {
        ZStack {
            Color(hex: 0x8B93A1)
            Image(systemName: "photo").font(.system(size: 22)).foregroundStyle(.white.opacity(0.6))
        }
    }
}

// Product catalog card. The stored format is "url|free-text description" (set in
// EditProfileView's product editor). If that description has multiple lines, the first is
// styled as a title and any line containing "₹" is styled as a price — this is presentational
// only (no separate name/MOQ/price fields exist in the data model), so it degrades gracefully
// for a plain single-line description too.
struct ProductCatalogCard: View {
    let itemStr: String
    let onTap: () -> Void

    private var parts: [String] { itemStr.components(separatedBy: "|") }
    private var url: String { parts.first ?? itemStr }
    private var descLines: [String] {
        guard parts.count > 1 else { return [] }
        let joined = parts[1..<parts.count].joined(separator: "|")
        return joined.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                AsyncImage(url: mediaURL(url)) { $0.resizable().scaledToFill() } placeholder: { AppTheme.paper }
                    .frame(width: 180, height: 160).clipped()
                if !descLines.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(descLines.enumerated()), id: \.offset) { idx, line in
                            if idx == 0 {
                                Text(line).font(.system(size: 13, weight: .bold, design: .serif)).foregroundStyle(AppTheme.ink2).lineLimit(2)
                            } else if line.contains("₹") {
                                Text(line).font(.system(size: 12, weight: .bold)).foregroundStyle(AppTheme.antique)
                            } else {
                                Text(line).font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft)
                            }
                        }
                    }
                    .padding(10).frame(width: 180, alignment: .leading)
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
            .shadow(color: AppTheme.forest.opacity(0.06), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
    }
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.line2))
            .shadow(color: AppTheme.forest.opacity(0.06), radius: 10, y: 5)
    }
}

// Shared premium screen background (cream + faint GATI polygon)
struct ScreenBG: View {
    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            Image(systemName: "hexagon").resizable().scaledToFit().frame(width: 300)
                .foregroundStyle(AppTheme.forest.opacity(0.035))
                .rotationEffect(.degrees(-12)).offset(x: 150, y: 330).ignoresSafeArea()
        }
    }
}

func sectionTitle(_ t: String) -> some View {
    Text(t).font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(AppTheme.ink2)
}

struct IdURL: Identifiable { let url: String; var id: String { url } }

struct ProductGallery: View {
    let images: [String]
    @State private var selected: IdURL?
    var body: some View {
        if !images.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Products").font(.subheadline.bold()).foregroundStyle(.white)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(images, id: \.self) { url in
                            Button { selected = IdURL(url: url) } label: {
                                AsyncImage(url: mediaURL(url)) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                                    .frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
            }
            .fullScreenCover(item: $selected) { item in
                ZStack {
                    Color.black.ignoresSafeArea()
                    AsyncImage(url: URL(string: item.url)) { $0.resizable().scaledToFit() } placeholder: { ProgressView().tint(.white) }
                    VStack { HStack { Spacer(); Button { selected = nil } label: { Image(systemName: "xmark.circle.fill").font(.title).foregroundStyle(.white.opacity(0.8)) }.padding() }; Spacer() }
                }
                .onTapGesture { selected = nil }
            }
        }
    }
}


struct CardShadow: ViewModifier {
    func body(content: Content) -> some View {
        content.shadow(color: AppTheme.forest.opacity(0.08), radius: 14, x: 0, y: 7)
    }
}


extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
