import SwiftUI

struct MyCardView: View {
    @EnvironmentObject var session: Session
    @State private var card: CardProfile?
    @State private var selected: IdURL?
    @State private var showEdit = false

    private var slug: String { session.member?.slug ?? "" }
    private var cardURL: URL? { URL(string: AppConfig.apiBase + "m/" + slug) }
    private var vcardURL: URL? { URL(string: AppConfig.apiBase + "api/m/" + slug + "/vcard") }
    private var products: [String] { card?.productImages?.items ?? [] }
    private var tags: [String] { [card?.category, card?.subCategory].compactMap { $0 }.filter { !$0.isEmpty } }
    private var specialties: [String] { (card?.labels ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    profileCard
                    buttons
                    contactCard
                    if !specialties.isEmpty { specialtiesCard }
                    if !products.isEmpty { catalog }
                    LeadCallbackForm(slug: slug, ownerName: card?.name ?? session.member?.name, specialties: specialties)
                    AdCardView(slot: "PROFILE_FOOTER")
                    Color.clear.frame(height: 90)
                }
                .padding(16)
            }
        }
        .screenCaptureProtected()
        .navigationTitle("My Card").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showEdit = true } label: { Image(systemName: "pencil").foregroundStyle(AppTheme.forest) } } }
        .sheet(isPresented: $showEdit, onDismiss: { Task { card = try? await session.api.card(slug: slug) } }) { EditProfileView() }
        .task { card = try? await session.api.card(slug: slug) }
        .fullScreenCover(item: $selected) { item in imageViewer(item.url) }
    }

    private var specialtiesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SPECIALTIES").font(.system(size: 11, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
            FlowLayout(spacing: 8) {
                ForEach(specialties, id: \.self) { label in
                    Text(label.uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.5)
                        .foregroundStyle(AppTheme.forest)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(AppTheme.forest.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.line2))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(18)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18)).modifier(CardShadow())
    }

    private var profileCard: some View {
        VStack(spacing: 0) {
            CoverImage(url: card?.coverUrl)
            .frame(height: 132).frame(maxWidth: .infinity).clipped()

            VStack(spacing: 7) {
                Avatar(url: card?.photoUrl, name: card?.name ?? session.member?.name, size: 88, premiumColor: card?.premiumColor ?? session.member?.premiumColor)
                    .overlay(Circle().stroke(.white, lineWidth: 4))
                    .overlay(Circle().stroke(AppTheme.antique, lineWidth: 2).padding(-3))
                    .offset(y: -46).padding(.bottom, -38)
                HStack(spacing: 6) {
                    Text(card?.name ?? session.member?.name ?? "").font(.system(size: 22, weight: .bold, design: .serif)).foregroundStyle(AppTheme.ink2)
                    if card?.verified == true { Image(systemName: "checkmark.seal.fill").font(.system(size: 16)).foregroundStyle(AppTheme.antique) }
                }
                if let co = card?.company { Text(co).font(.system(size: 14.5, weight: .medium)).foregroundStyle(AppTheme.forest) }
                if !tags.isEmpty { HStack(spacing: 6) { ForEach(tags, id: \.self) { chip($0) } }.padding(.top, 3) }
                // Role/Designation
                if let role = session.member?.role, !role.isEmpty, role != "MEMBER" {
                    Text(role.replacingOccurrences(of: "_", with: " ").capitalized)
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AppTheme.antique)
                        .padding(.top, 2)
                }
                if let a = card?.about { Text(a).font(.system(size: 13)).foregroundStyle(AppTheme.ink2.opacity(0.7)).multilineTextAlignment(.center).padding(.top, 6) }
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
        .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 24)).modifier(CardShadow())
    }
    private func chip(_ t: String) -> some View {
        Text(t.uppercased()).font(.system(size: 9.5, weight: .bold)).tracking(0.5).foregroundStyle(AppTheme.forest)
            .padding(.horizontal, 10).padding(.vertical, 5).background(AppTheme.forest.opacity(0.09), in: Capsule())
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if let url = cardURL {
                ShareLink(item: url) {
                    Label("Tap to share", systemImage: "dot.radiowaves.left.and.right").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(.white)
                }
            }
            if let v = vcardURL {
                Link(destination: v) {
                    Label("Save to contacts", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(AppTheme.paper2, in: RoundedRectangle(cornerRadius: 12)).foregroundStyle(AppTheme.forest)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
                }
            }
        }
    }

    private var contactCard: some View {
        HStack(spacing: 0) {
            contactBtn("phone.fill", "Call", card?.phone.flatMap { URL(string: "tel:\($0.filter { $0.isNumber })") })
            contactBtn("message.fill", "WhatsApp", card?.whatsapp.flatMap { URL(string: "https://wa.me/\($0.filter { $0.isNumber })") })
            contactBtn("envelope.fill", "Email", card?.email.flatMap { URL(string: "mailto:\($0)") })
            contactBtn("globe", "Website", card?.website.flatMap { URL(string: $0) })
        }
        .padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 18)).modifier(CardShadow())
    }
    @ViewBuilder private func contactBtn(_ icon: String, _ label: String, _ url: URL?) -> some View {
        let enabled = url != nil
        let (bg, fg): (Color, Color) = {
            switch label {
            case "Call": return (AppTheme.forest, .white)
            case "WhatsApp": return (Color(hex: 0x25D366).opacity(0.16), Color(hex: 0x1DA851))
            default: return (Color.black.opacity(0.05), AppTheme.ink2)
            }
        }()
        Link(destination: url ?? URL(string: "about:blank")!) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(enabled ? bg : AppTheme.forest.opacity(0.04)).frame(width: 56, height: 56)
                    Image(systemName: icon).font(.system(size: 20)).foregroundStyle(enabled ? fg : AppTheme.inkSoft.opacity(0.4))
                }
                Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(enabled ? AppTheme.inkSoft : AppTheme.inkSoft.opacity(0.4))
            }.frame(maxWidth: .infinity)
        }.disabled(!enabled)
    }

    private var catalog: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Product Catalog").font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(products, id: \.self) { itemStr in
                        ProductCatalogCard(itemStr: itemStr) { selected = IdURL(url: itemStr.components(separatedBy: "|")[0]) }
                    }
                }
            }
        }
    }
    private func imageViewer(_ url: String) -> some View {
        ZStack {
            Color.black.ignoresSafeArea()
            AsyncImage(url: mediaURL(url)) { $0.resizable().scaledToFit() } placeholder: { ProgressView().tint(.white) }
            VStack { HStack { Spacer(); Button { selected = nil } label: { Image(systemName: "xmark.circle.fill").font(.title).foregroundStyle(.white.opacity(0.85)) }.padding() }; Spacer() }
        }.onTapGesture { selected = nil }
    }
}
