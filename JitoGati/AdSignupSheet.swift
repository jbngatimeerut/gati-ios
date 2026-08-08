import SwiftUI
import PhotosUI

extension Notification.Name {
    // Posted when the user taps a local "you're invited to sponsor" notification, so RootTabView
    // can re-check for a pending invite immediately instead of waiting for its next appearance.
    static let openAdSignup = Notification.Name("openAdSignup")
}

private let AD_SLOTS: [(String, String)] = [
    ("HOME_HERO", "Home header"), ("DIRECTORY_INLINE", "Directory feed"),
    ("SETU_INLINE", "Setu feed"), ("PROFILE_FOOTER", "Digital card footer"),
]

// The deadline-bound ad signup form — leadership invited this member (no payment gateway; they
// pay leadership directly afterward). Uses iOS's native glass material rather than the app's usual
// opaque-white cards, per the "glass theme for iOS" design ask. Dismissible ("Remind me later") —
// only the deadline itself, not dismissal, stops it from showing again on the next app open.
struct AdSignupSheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let invite: AdSignupInvite

    @State private var slot = "HOME_HERO"
    @State private var title = ""
    @State private var imageUrl: String?
    @State private var videoUrl: String?
    @State private var logoUrl: String?
    @State private var targetUrl = ""
    @State private var creativeItem: PhotosPickerItem?
    @State private var logoItem: PhotosPickerItem?
    @State private var uploading = false
    @State private var busy = false
    @State private var err: String?
    @State private var done = false
    @State private var now = Date()
    private let timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private var deadline: Date { ISO8601DateFormatter().date(from: invite.deadline) ?? Date() }
    private var countdown: String {
        let secs = deadline.timeIntervalSince(now)
        if secs <= 0 { return "Deadline passed" }
        let h = Int(secs / 3600); let d = h / 24
        return d > 0 ? "\(d)d \(h % 24)h left" : "\(h)h \(Int(secs.truncatingRemainder(dividingBy: 3600) / 60))m left"
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    if done { doneCard } else { formCard }
                }
                .padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26))
                .background { RoundedRectangle(cornerRadius: 26).fill(Color.white.opacity(0.35)).blur(radius: 6) }
                .overlay(RoundedRectangle(cornerRadius: 26).stroke(Color.white.opacity(0.6), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
                .padding(20)
            }
        }
        .onReceive(timer) { now = $0 }
    }

    private var doneCard: some View {
        VStack(spacing: 12) {
            Text("✅").font(.system(size: 40))
            Text("Form submitted").font(.system(size: 22, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
            Text("Please complete your sponsorship payment directly with the leadership team. Once they confirm it and set your run dates, your ad goes live automatically — you'll be notified.")
                .font(.system(size: 13.5)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
            Button("Done") { dismiss() }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 8)
        }.frame(maxWidth: .infinity).padding(.vertical, 10)
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 4) {
                Text((invite.tier?.name).map { "\($0.uppercased()) SPONSORSHIP" } ?? "COMMUNITY SPOTLIGHT AD")
                    .font(.system(size: 10.5, weight: .bold)).tracking(1.2).foregroundStyle(AppTheme.antique)
                Text("You're invited to run an ad").font(.system(size: 22, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                Text(countdown).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0xC0392B))
            }.frame(maxWidth: .infinity)

            labeled("AD TITLE") { TextField("e.g. 20% off this festive season", text: $title).font(.system(size: 15)).padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12)) }
            labeled("WHERE SHOULD IT RUN?") {
                Picker("", selection: $slot) { ForEach(AD_SLOTS, id: \.0) { s in Text(s.1).tag(s.0) } }
                    .pickerStyle(.menu).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            labeled("AD CREATIVE — IMAGE OR VIDEO UP TO 30S, 4K ALLOWED") {
                PhotosPicker("Choose creative", selection: $creativeItem, matching: .any(of: [.images, .videos]))
                    .font(.system(size: 14)).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                if uploading { ProgressView() }
                if imageUrl != nil { Label("Image attached", systemImage: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(AppTheme.forest) }
                if videoUrl != nil { Label("Video attached", systemImage: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(AppTheme.forest) }
            }
            if invite.tier != nil {
                labeled("BUSINESS LOGO — SHOWN ON THE SIGN-IN SCREEN") {
                    PhotosPicker("Choose logo", selection: $logoItem, matching: .images)
                        .font(.system(size: 14)).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    if logoUrl != nil { Label("Logo attached", systemImage: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(AppTheme.forest) }
                }
            }
            labeled("EXTERNAL LINK (OPTIONAL — LEAVE BLANK TO SEND INTERESTED MEMBERS TO YOUR PROFILE)") {
                TextField("https://…", text: $targetUrl).keyboardType(.URL).textInputAutocapitalization(.never)
                    .font(.system(size: 15)).padding(12).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }

            if let err { Text(err).font(.system(size: 12.5)).foregroundStyle(Color(hex: 0xC0392B)) }

            Button(busy ? "Submitting…" : "Submit") { submit() }
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity).padding(.vertical, 13)
                .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 13))
                .disabled(busy)
            Button("Remind me later") { dismiss() }
                .font(.system(size: 14, weight: .medium)).foregroundStyle(AppTheme.inkSoft)
                .frame(maxWidth: .infinity).padding(.vertical, 6)
        }
        .onChange(of: creativeItem) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                uploading = true
                if let r = try? await session.api.uploadAdMedia(data, filename: "creative", mime: "application/octet-stream") {
                    if r.kind == "video" { videoUrl = r.url; imageUrl = nil } else { imageUrl = r.url; videoUrl = nil }
                }
                uploading = false
            }
        }
        .onChange(of: logoItem) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
                if let r = try? await session.api.uploadAdMedia(data, filename: "logo", mime: "application/octet-stream") { logoUrl = r.url }
            }
        }
    }

    private func labeled<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 10, weight: .bold)).tracking(0.5).foregroundStyle(AppTheme.inkSoft)
            content()
        }
    }

    private func submit() {
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { err = "Give your ad a title."; return }
        guard imageUrl != nil || videoUrl != nil else { err = "Upload an ad image or video."; return }
        busy = true; err = nil
        Task { @MainActor in
            do {
                try await session.api.submitAdSignup(inviteId: invite.id, SubmitSignupReq(
                    slot: slot, title: title.trimmingCharacters(in: .whitespaces), imageUrl: imageUrl, videoUrl: videoUrl,
                    logoUrl: logoUrl, targetUrl: targetUrl.trimmingCharacters(in: .whitespaces).isEmpty ? nil : targetUrl
                ))
                done = true
            } catch { err = "Could not submit — please try again." }
            busy = false
        }
    }
}
