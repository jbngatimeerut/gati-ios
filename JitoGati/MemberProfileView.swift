import SwiftUI

struct MemberProfileView: View {
    @EnvironmentObject var session: Session
    let slug: String
    // Set when this profile was opened via an ad's "Connect" CTA, so a submitted lead is
    // attributed back to that campaign.
    var campaignId: String? = nil
    @State private var card: CardProfile?
    @State private var selected: IdURL?
    @State private var isLoading = true

    private var cardURL: URL? { URL(string: AppConfig.apiBase + "m/" + slug) }
    private var vcardURL: URL? { URL(string: AppConfig.apiBase + "api/m/" + slug + "/vcard") }
    private var products: [String] { card?.productImages?.items ?? [] }
    private var tags: [String] { [card?.category, card?.subCategory].compactMap { $0 }.filter { !$0.isEmpty } }
    private var specialties: [String] { (card?.labels ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    private var brandOrCompany: String { (card?.brandName?.isEmpty == false ? card?.brandName : card?.company) ?? "" }

    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            if isLoading {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.4).tint(AppTheme.forest)
                    Text("Loading Profile...").font(.system(size: 13, weight: .medium)).foregroundStyle(AppTheme.inkSoft)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        coverSection
                        contentSection
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    if let url = cardURL { ShareLink(item: url) { Image(systemName: "square.and.arrow.up").foregroundStyle(.white) } }
                    NavigationLink { Text("QR") } label: { Image(systemName: "qrcode").foregroundStyle(.white) }
                }
            }
        }
        .task { isLoading = true; card = try? await session.api.card(slug: slug); isLoading = false }
        .fullScreenCover(item: $selected) { item in imageViewer(item.url) }
    }

    // MARK: Cover + avatar (merging design)
    private var coverSection: some View {
        ZStack(alignment: .bottom) {
            CoverImage(url: card?.coverUrl)
                .frame(height: 260).frame(maxWidth: .infinity).clipped()
            .overlay(LinearGradient(colors: [.clear, .clear, AppTheme.paper.opacity(0.4), AppTheme.paper], startPoint: .top, endPoint: .bottom))

            // Avatar overlapping the cover-content boundary
            Avatar(url: card?.photoUrl, name: card?.name, size: 110, premiumColor: card?.premiumColor)
                .overlay(Circle().stroke(.white, lineWidth: 5))
                .overlay(Circle().stroke(AppTheme.antique, lineWidth: 2).padding(-4))
                .offset(y: 55)
        }
    }

    private var contentSection: some View {
        VStack(spacing: 18) {
            // Name + badge
            VStack(spacing: 6) {
                Spacer().frame(height: 58) // room for avatar overlap
                HStack(spacing: 6) {
                    Text(card?.name ?? "").font(.system(size: 26, weight: .bold, design: .serif)).foregroundStyle(AppTheme.ink2)
                    if card?.verified == true { Image(systemName: "checkmark.seal.fill").font(.system(size: 18)).foregroundStyle(AppTheme.antique) }
                }
                if !brandOrCompany.isEmpty {
                    Text(brandOrCompany).font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.forest).italic()
                }
                // Role/Designation from the card data (subCategory doubles as role display)
                // The role comes from search results but card profile doesn't have roleLabel
                // Show the chapter brand instead

                if let city = card?.chapterCity {
                    HStack(spacing: 12) {
                        HStack(spacing: 4) { Image(systemName: "mappin.and.ellipse").font(.system(size: 11)); Text(city) }
                            .font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                    }
                }
            }

            // Save to contacts
            if let v = vcardURL {
                Link(destination: v) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.crop.square.filled.and.at.rectangle").font(.system(size: 16))
                        Text("Save to Contacts").font(.system(size: 15, weight: .semibold))
                        Image(systemName: "chevron.right").font(.system(size: 12))
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(AppTheme.forestBG, in: RoundedRectangle(cornerRadius: 16))
                }
            }

            // Contact actions
            HStack(spacing: 0) {
                internalMessageBtn()
                contactBtn("phone.fill", "Call", card?.phone.flatMap { URL(string: "tel:\($0.filter { $0.isNumber })") })
                contactBtn("message.fill", "WhatsApp", card?.whatsapp.flatMap { URL(string: "https://wa.me/\($0.filter { $0.isNumber })") })
                contactBtn("envelope.fill", "Email", card?.email.flatMap { URL(string: "mailto:\($0)") })
            }
            .padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 18))
            .shadow(color: AppTheme.forest.opacity(0.06), radius: 10, y: 5)

            // About
            if let a = card?.about, !a.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About").font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                    Rectangle().fill(AppTheme.antique).frame(height: 1)
                    Text(a).font(.system(size: 14)).foregroundStyle(AppTheme.ink2.opacity(0.82)).lineSpacing(4)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
                .shadow(color: AppTheme.forest.opacity(0.06), radius: 10, y: 5)
            }

            // Specialties / Labels
            if !specialties.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Specialties").font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        Spacer()
                    }
                    Rectangle().fill(AppTheme.antique).frame(height: 1)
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
            }

            // Product Catalog — horizontal scroll cards
            if !products.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Product Catalog").font(.system(size: 20, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        Spacer()
                        Text("VIEW ALL →").font(.system(size: 11, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(products, id: \.self) { itemStr in
                                ProductCatalogCard(itemStr: itemStr) { selected = IdURL(url: itemStr.components(separatedBy: "|")[0]) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 0)
            }

            // Request a callback
            LeadCallbackForm(slug: slug, ownerName: card?.name, specialties: specialties, campaignId: campaignId)

            Color.clear.frame(height: 100)
        }
        .padding(.horizontal, 20)
    }

    // MARK: Contact button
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

    @ViewBuilder private func internalMessageBtn() -> some View {
        NavigationLink { ConversationView(peerName: card?.name ?? "", peerSlug: slug) } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(AppTheme.forest.opacity(0.08)).frame(width: 56, height: 56)
                    Image(systemName: "bubble.left.fill").font(.system(size: 20)).foregroundStyle(AppTheme.forest)
                }
                Text("Chat").font(.system(size: 11, weight: .medium)).foregroundStyle(AppTheme.inkSoft)
            }.frame(maxWidth: .infinity)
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

// Reverse lead capture ("Request a Callback") — shared between MemberProfileView (viewing
// someone else's card) and MyCardView (previewing your own). The phone field uses .phonePad,
// which has no Return key on iOS, so without an explicit keyboard "Done" accessory the keyboard
// can strand itself over the submit button with no way to dismiss it — hence the FocusState wiring.
struct LeadCallbackForm: View {
    @EnvironmentObject var session: Session
    let slug: String
    let ownerName: String?
    var specialties: [String] = []
    var campaignId: String? = nil

    @State private var cbName = ""
    @State private var cbPhone = ""
    @State private var cbCompany = ""
    @State private var selectedInterests: Set<String> = []
    @State private var cbMsg: String?
    @State private var cbBusy = false
    @FocusState private var fieldFocused: Bool

    private var firstName: String { ownerName?.split(separator: " ").first.map(String.init) ?? "they" }
    private var interestOptions: [String] { specialties + ["Partnership", "General Inquiry"] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "bell.fill").font(.system(size: 14)).foregroundStyle(AppTheme.antique)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Request a Callback").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    Text("\(firstName.uppercased()) WILL CONTACT YOU WITHIN 24 HRS")
                        .font(.system(size: 9, weight: .bold)).tracking(1).foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            .background(AppTheme.forestBG, in: UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18))

            VStack(alignment: .leading, spacing: 12) {
                Text("Leave your details — \(firstName) will reach out.")
                    .font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                field("YOUR NAME", "Full name", $cbName, contentType: .name)
                field("MOBILE NUMBER", "98765 43210", $cbPhone, number: true, contentType: .telephoneNumber)
                if !interestOptions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("I AM INTERESTED IN").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                        FlowLayout(spacing: 8) {
                            ForEach(interestOptions, id: \.self) { opt in
                                let on = selectedInterests.contains(opt)
                                Button {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        if on { selectedInterests.remove(opt) } else { selectedInterests.insert(opt) }
                                    }
                                } label: {
                                    Text(opt).font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(on ? .white : AppTheme.ink2)
                                        .padding(.horizontal, 13).padding(.vertical, 8)
                                        .background(on ? AppTheme.forest : AppTheme.paper, in: RoundedRectangle(cornerRadius: 9))
                                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(AppTheme.line2, lineWidth: on ? 0 : 1))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                if let cbMsg { Text(cbMsg).font(.system(size: 13, weight: .semibold)).foregroundStyle(cbMsg.contains("✓") ? AppTheme.forest : Color(hex: 0xE01F26)) }
                Button { fieldFocused = false; sendCallback() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "paperplane.fill").font(.system(size: 14))
                        Text(cbBusy ? "Sending…" : "Send Notify Request").font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 15)
                    .background(AppTheme.forestBG, in: RoundedRectangle(cornerRadius: 14))
                }.disabled(cbBusy)
                HStack(spacing: 5) {
                    Image(systemName: "lock.fill").font(.system(size: 9))
                    Text("Secured by JBN GATI · GDPR compliant")
                }.font(.system(size: 10.5, weight: .medium)).foregroundStyle(AppTheme.inkSoft.opacity(0.7)).frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(16).background(Color.white)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 18, bottomTrailingRadius: 18))
        }
        .shadow(color: AppTheme.forest.opacity(0.08), radius: 12, y: 6)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { fieldFocused = false }
            }
        }
    }

    @ViewBuilder private func field(_ label: String, _ placeholder: String, _ binding: Binding<String>, number: Bool = false, contentType: UITextContentType) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
            TextField("", text: binding, prompt: Text(placeholder).foregroundStyle(AppTheme.inkSoft.opacity(0.6)))
                .keyboardType(number ? .phonePad : .default)
                .textContentType(contentType)
                .focused($fieldFocused)
                .font(.system(size: 15)).foregroundStyle(AppTheme.ink2)
                .padding(13).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
        }
    }
    private func sendCallback() {
        guard !cbName.isEmpty else { cbMsg = "Please enter your name."; return }
        guard cbPhone.filter({ $0.isNumber }).count >= 7 else { cbMsg = "Please enter a valid phone."; return }
        cbBusy = true; cbMsg = nil
        Task { @MainActor in
            do {
                try await session.api.requestCallback(slug: slug, name: cbName, phone: cbPhone, company: cbCompany, interests: Array(selectedInterests), campaignId: campaignId)
                cbMsg = "Callback requested ✓"; cbName = ""; cbPhone = ""; cbCompany = ""; selectedInterests = []
            }
            catch { cbMsg = "Could not submit — try again." }
            cbBusy = false
        }
    }
}

// Flow layout for labels/specialties
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: ProposedViewSize(width: bounds.width, height: nil), subviews: subviews)
        for (idx, pt) in result.positions.enumerated() { subviews[idx].place(at: CGPoint(x: bounds.minX + pt.x, y: bounds.minY + pt.y), proposal: .unspecified) }
    }
    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxW = proposal.width ?? .infinity
        var positions: [CGPoint] = []; var x: CGFloat = 0; var y: CGFloat = 0; var rowH: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x + s.width > maxW && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            positions.append(CGPoint(x: x, y: y))
            rowH = max(rowH, s.height); x += s.width + spacing
        }
        return (CGSize(width: maxW, height: y + rowH), positions)
    }
}
