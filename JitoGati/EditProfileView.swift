import SwiftUI
import PhotosUI

struct EditProfileView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var card: CardProfile?
    @State private var loaded = false

    // Fields
    @State private var company = ""
    @State private var brandName = ""
    @State private var category = ""
    @State private var subCategory = ""
    @State private var about = ""
    @State private var website = ""
    @State private var phone = ""
    @State private var whatsapp = ""

    // Photos
    @State private var photoUrl = ""
    @State private var coverUrl = ""
    @State private var profilePick: PhotosPickerItem?
    @State private var coverPick: PhotosPickerItem?
    @State private var uploading: String?

    // Products
    @State private var products: [ProductItem] = []
    @State private var productPick: PhotosPickerItem?

    // Labels / Specialties
    @State private var labels: [String] = []
    @State private var newLabel = ""

    @State private var saving = false
    @State private var msg: String?

    struct ProductItem: Identifiable { let id = UUID(); var url: String; var description: String }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.paperBG.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        photosSection
                        fieldsSection
                        labelsSection
                        productsSection
                        saveSection
                        Color.clear.frame(height: 40)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Edit profile").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.foregroundStyle(AppTheme.forest) } }
            .task { await load() }
            .onChange(of: profilePick) { _, item in if let item { Task { await upload(item, target: "photo") } } }
            .onChange(of: coverPick) { _, item in if let item { Task { await upload(item, target: "cover") } } }
            .onChange(of: productPick) { _, item in if let item { Task { await upload(item, target: "product") } } }
        }
    }

    // MARK: Photos
    private var photosSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("PHOTOS").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)

            // Cover
            ZStack(alignment: .bottomTrailing) {
                Group {
                    if !coverUrl.isEmpty, let u = mediaURL(coverUrl) {
                        AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Color(hex: 0x8B93A1) }
                    } else { Color(hex: 0x8B93A1) }
                }
                .frame(height: 140).frame(maxWidth: .infinity).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 16))

                PhotosPicker(selection: $coverPick, matching: .images) {
                    HStack(spacing: 5) {
                        Image(systemName: "camera.fill").font(.system(size: 12))
                        Text(uploading == "cover" ? "Uploading…" : "Cover").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(10)
            }

            // Profile photo
            HStack(spacing: 16) {
                ZStack(alignment: .bottomTrailing) {
                    if !photoUrl.isEmpty, let u = mediaURL(photoUrl) {
                        AsyncImage(url: u) { $0.resizable().scaledToFill() } placeholder: { Circle().fill(AppTheme.paper) }
                            .frame(width: 80, height: 80).clipShape(Circle())
                    } else {
                        Circle().fill(AppTheme.forest.opacity(0.12)).frame(width: 80, height: 80)
                            .overlay(Text(String((session.member?.name ?? "?").prefix(1))).font(.title2.bold()).foregroundStyle(AppTheme.forest))
                    }
                    PhotosPicker(selection: $profilePick, matching: .images) {
                        Image(systemName: "camera.fill").font(.system(size: 11)).foregroundStyle(.white)
                            .frame(width: 28, height: 28).background(AppTheme.forest, in: Circle())
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Profile photo").font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                    Text(uploading == "photo" ? "Uploading…" : "Tap camera to change").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                }
                Spacer()
            }
        }
    }

    // MARK: Fields
    private var fieldsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("BUSINESS DETAILS").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
            editField("Company name", $company, icon: "building.2")
            editField("Brand name", $brandName, icon: "tag")
            editField("Category", $category, icon: "square.grid.2x2")
            editField("Products / Services", $subCategory, icon: "shippingbox")
            editField("Phone", $phone, icon: "phone", keyboard: .phonePad)
            editField("WhatsApp", $whatsapp, icon: "message", keyboard: .phonePad)
            editField("Website", $website, icon: "globe", keyboard: .URL)
            VStack(alignment: .leading, spacing: 5) {
                Text("ABOUT").font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                TextField("", text: $about, prompt: Text("Tell the network about your business…").foregroundStyle(AppTheme.inkSoft.opacity(0.6)), axis: .vertical)
                    .lineLimit(4...8).font(.system(size: 14.5)).foregroundStyle(AppTheme.ink2)
                    .padding(13).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
            }
        }
    }
    private func editField(_ placeholder: String, _ binding: Binding<String>, icon: String? = nil, keyboard: UIKeyboardType = .default) -> some View {
        HStack(spacing: 9) {
            if let icon { Image(systemName: icon).font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft.opacity(0.7)).frame(width: 20) }
            TextField("", text: binding, prompt: Text(placeholder).foregroundStyle(AppTheme.inkSoft.opacity(0.6)))
                .keyboardType(keyboard)
        }
        .font(.system(size: 14.5)).foregroundStyle(AppTheme.ink2)
        .padding(13).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
    }

    // MARK: Labels / Specialties — Apple-style
    private var labelsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SPECIALTIES / LABELS").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
            Text("Add labels that describe what you deal in. These show on your profile and in search.")
                .font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft)

            // Existing labels
            FlowLayout(spacing: 8) {
                ForEach(labels, id: \.self) { label in
                    HStack(spacing: 6) {
                        Text(label).font(.system(size: 13, weight: .semibold)).foregroundStyle(AppTheme.forest)
                        Button {
                            withAnimation { labels.removeAll { $0 == label } }
                        } label: {
                            Image(systemName: "trash.fill").font(.system(size: 11)).foregroundStyle(Color(hex: 0xE01F26).opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(AppTheme.forest.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2))
                }
            }

            // Add new label
            HStack(spacing: 8) {
                TextField("", text: $newLabel, prompt: Text("New label…").foregroundStyle(AppTheme.inkSoft.opacity(0.6)))
                    .font(.system(size: 14)).foregroundStyle(AppTheme.ink2)
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2))
                    .onSubmit { addLabel() }
                Button { addLabel() } label: {
                    Image(systemName: "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 42, height: 42).background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 10))
                }
                .disabled(newLabel.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(16).background(Color.white, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: AppTheme.forest.opacity(0.05), radius: 8, y: 4)
    }
    private func addLabel() {
        let t = newLabel.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !labels.contains(t) else { return }
        withAnimation { labels.append(t) }
        newLabel = ""
    }

    // MARK: Products — cards with description + delete
    private var productsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("PRODUCT CATALOG").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                Spacer()
                PhotosPicker(selection: $productPick, matching: .images) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                        Text("Add product").font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(AppTheme.forest)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(AppTheme.paper2, in: Capsule())
                    .overlay(Capsule().stroke(AppTheme.line2))
                }
            }

            if products.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 24)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                    Text("No products yet.\nTap \"Add product\" to upload photos.").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 24)
            }

            ForEach($products) { $product in
                VStack(spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        AsyncImage(url: mediaURL(product.url)) { $0.resizable().scaledToFill() } placeholder: { AppTheme.paper }
                            .frame(height: 180).frame(maxWidth: .infinity).clipped()
                        Button {
                            withAnimation { products.removeAll { $0.id == product.id } }
                        } label: {
                            Image(systemName: "trash.fill").font(.system(size: 13)).foregroundStyle(.white)
                                .frame(width: 34, height: 34).background(Color(hex: 0xE01F26).opacity(0.85), in: Circle())
                        }
                        .padding(10)
                    }
                    TextField("", text: $product.description,
                              prompt: Text("Add product description…").foregroundStyle(AppTheme.inkSoft.opacity(0.6)), axis: .vertical)
                        .lineLimit(2...4).font(.system(size: 13.5)).foregroundStyle(AppTheme.ink2)
                        .padding(12).background(AppTheme.paper)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.line2))
                .shadow(color: AppTheme.forest.opacity(0.06), radius: 8, y: 4)
            }
        }
    }

    // MARK: Save
    private var saveSection: some View {
        VStack(spacing: 10) {
            if let msg { Text(msg).font(.system(size: 13, weight: .semibold)).foregroundStyle(msg.contains("✓") ? AppTheme.forest : Color(hex: 0xE01F26)) }
            SubmitButton(title: "Save changes", icon: "checkmark", busy: saving) { save() }
        }
    }

    // MARK: Data
    private func load() async {
        guard !loaded else { return }
        card = try? await session.api.card(slug: session.member?.slug ?? "")
        company = card?.company ?? ""
        brandName = card?.brandName ?? ""
        category = card?.category ?? ""
        subCategory = card?.subCategory ?? ""
        about = card?.about ?? ""
        website = card?.website ?? ""
        phone = card?.phone ?? ""
        whatsapp = card?.whatsapp ?? ""
        photoUrl = card?.photoUrl ?? ""
        coverUrl = card?.coverUrl ?? ""
        labels = (card?.labels ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        products = (card?.productImages?.items ?? []).map { itemStr in
            let parts = itemStr.components(separatedBy: "|")
            return ProductItem(url: parts[0], description: parts.count > 1 ? String(parts[1..<parts.count].joined(separator: "|")) : "")
        }
        loaded = true
    }

    private func upload(_ item: PhotosPickerItem, target: String) async {
        uploading = target
        defer { uploading = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        guard let url = try? await session.api.uploadFile(data, filename: "\(target)_\(Int(Date().timeIntervalSince1970)).jpg") else { return }
        await MainActor.run {
            switch target {
            case "photo": photoUrl = url
            case "cover": coverUrl = url
            case "product": withAnimation { products.append(ProductItem(url: url, description: "")) }
            default: break
            }
        }
    }

    private func save() {
        saving = true; msg = nil
        let productUrls = products.map { "\($0.url)|\($0.description)" }.joined(separator: ",")
        let labelStr = labels.joined(separator: ",")
        Task { @MainActor in
            struct EditReq: Codable {
                let company: String; let brandName: String; let category: String; let subCategory: String
                let about: String; let website: String; let phone: String; let whatsapp: String
                let photoUrl: String; let coverUrl: String; let productImages: String; let labels: String
            }
            let body = EditReq(company: company, brandName: brandName, category: category, subCategory: subCategory,
                               about: about, website: website, phone: phone, whatsapp: whatsapp,
                               photoUrl: photoUrl, coverUrl: coverUrl, productImages: productUrls, labels: labelStr)
            do {
                let encoded = try session.api.enc.encode(body)
                let respData = try await session.api.data("api/members/me", method: "PATCH", jsonBody: encoded, auth: true)
                struct SaveResp: Codable { let ok: Bool?; let pending: Bool?; let applied: Bool? }
                let resp = try? JSONDecoder().decode(SaveResp.self, from: respData)
                if resp?.pending == true {
                    msg = "Changes submitted for approval ✓"
                } else {
                    msg = "Profile updated ✓"
                }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                dismiss()
            } catch { msg = "Could not save. Try again." }
            saving = false
        }
    }
}
