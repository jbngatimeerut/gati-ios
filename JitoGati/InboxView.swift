import SwiftUI

struct InboxView: View {
    @EnvironmentObject var session: Session
    @State private var tab = 0
    @State private var broadcasts: [Broadcast] = []
    @State private var leads: [Lead] = []
    @State private var showCompose = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            AppTheme.paperBG.ignoresSafeArea()
            Image(systemName: "hexagon").resizable().scaledToFit().frame(width: 300)
                .foregroundStyle(AppTheme.forest.opacity(0.035))
                .rotationEffect(.degrees(-12)).offset(x: 150, y: 330).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    segmented
                    if tab == 0 { broadcastList } else { leadList }
                    Color.clear.frame(height: 100)
                }
                .padding(.horizontal, 20).padding(.top, 8)
            }

            if tab == 0 && session.isLeader {
                Button { showCompose = true } label: {
                    HStack(spacing: 8) { Image(systemName: "plus"); Text("Broadcast").font(.system(size: 15, weight: .semibold)) }
                        .foregroundStyle(.white).padding(.horizontal, 20).padding(.vertical, 15)
                        .background(AppTheme.forestBG, in: Capsule())
                        .shadow(color: AppTheme.forest.opacity(0.4), radius: 12, y: 6)
                }.padding(.trailing, 20).padding(.bottom, 108)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            broadcasts = (try? await session.api.inbox(chapterId: session.member?.chapterId)) ?? []
            leads = (try? await session.api.myLeads()) ?? []
        }
        .sheet(isPresented: $showCompose) { ComposeBroadcast(onPosted: { Task { broadcasts = (try? await session.api.inbox(chapterId: session.member?.chapterId)) ?? [] } }) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("INBOX · UPDATES").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
            Text("From the Circle").font(.system(size: 29, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
        }.padding(.top, 6)
    }

    private var segmented: some View {
        HStack(spacing: 10) {
            segChip("Broadcasts", broadcasts.count, tab == 0) { tab = 0 }
            segChip("Leads", leads.count, tab == 1) { tab = 1 }
            Spacer()
        }
    }
    private func segChip(_ t: String, _ n: Int, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 6) {
                Text(t).font(.system(size: 14, weight: .semibold))
                Text("\(n)").font(.system(size: 12, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(on ? Color.white.opacity(0.22) : AppTheme.forest.opacity(0.10), in: Capsule())
            }
            .foregroundStyle(on ? .white : AppTheme.forest)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(on ? AnyShapeStyle(AppTheme.forest) : AnyShapeStyle(AppTheme.paper2), in: Capsule())
            .overlay(Capsule().stroke(AppTheme.line2, lineWidth: on ? 0 : 1))
        }
    }

    private var broadcastList: some View {
        VStack(spacing: 0) {
            if broadcasts.isEmpty { emptyState("megaphone", "No broadcasts yet.") }
            ForEach(Array(broadcasts.enumerated()), id: \.offset) { _, b in
                HStack(alignment: .top, spacing: 13) {
                    ZStack {
                        Circle().fill(AppTheme.forest.opacity(0.10)).frame(width: 44, height: 44)
                        Image(systemName: "megaphone.fill").font(.system(size: 16)).foregroundStyle(AppTheme.forest)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text("CHAPTER BROADCAST").font(.system(size: 9.5, weight: .bold)).tracking(1).foregroundStyle(AppTheme.antique)
                            Circle().fill(AppTheme.forest).frame(width: 4, height: 4)
                            Text(rel(b.createdAt)).font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft)
                            Spacer()
                        }
                        Text(b.title ?? "Announcement").font(.system(size: 16.5, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2).lineLimit(2)
                        Text(b.body ?? b.message ?? b.text ?? "").font(.system(size: 13.5)).foregroundStyle(AppTheme.inkSoft).lineLimit(3)
                        Text("JBN · Meerut").font(.system(size: 12, weight: .semibold)).foregroundStyle(AppTheme.forest).padding(.top, 2)
                    }
                }
                .padding(.vertical, 14)
                Divider().background(AppTheme.line2)
            }
        }
    }

    private var leadList: some View {
        VStack(spacing: 10) {
            if leads.isEmpty { emptyState("person.crop.circle.badge.questionmark", "No leads yet. Share your card to capture leads.") }
            ForEach(leads) { l in
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(AppTheme.antique.opacity(0.15)).frame(width: 44, height: 44)
                        Text(String((l.name ?? "?").prefix(1))).font(.system(size: 16, weight: .bold)).foregroundStyle(AppTheme.antique)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l.name ?? "").font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                        Text([l.company, l.phone].compactMap { $0 }.joined(separator: " · ")).font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft)
                    }
                    Spacer()
                    if let p = l.phone, let u = URL(string: "tel:\(p.filter { $0.isNumber })") {
                        Link(destination: u) {
                            Image(systemName: "phone.fill").font(.system(size: 14)).foregroundStyle(.white)
                                .frame(width: 40, height: 40).background(AppTheme.forest, in: Circle())
                        }
                    }
                }
                .padding(14)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(AppTheme.line2))
                .shadow(color: AppTheme.forest.opacity(0.05), radius: 8, y: 4)
            }
        }
    }

    private func emptyState(_ icon: String, _ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
            Text(text).font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity).padding(.vertical, 40)
    }
    private func rel(_ s: String?) -> String {
        guard let s, let d = ISO8601DateFormatter().date(from: s) else { return "" }
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated
        return f.localizedString(for: d, relativeTo: Date())
    }
}

// Broadcast composer (leaders) — entry-card pattern
private struct ComposeBroadcast: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let onPosted: () -> Void
    @State private var title = ""; @State private var body_ = ""; @State private var busy = false

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.paperBG.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("NEW BROADCAST").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Address the circle").font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
                        EntryCard(icon: "megaphone", title: "CHAPTER BROADCAST") {
                            StepRow(number: 1, active: !title.isEmpty, showRail: true) {
                                stepLabel("Headline"); FormField(placeholder: "Title", text: $title, icon: "textformat")
                            }
                            StepRow(number: 2, active: !body_.isEmpty, showRail: false) {
                                stepLabel("Message"); FormField(placeholder: "Write your message…", text: $body_, multiline: true)
                            }
                            SubmitButton(title: "Send to chapter", icon: "paperplane.fill", busy: busy, enabled: !title.isEmpty && !body_.isEmpty) { send() }
                        }
                    }.padding(20)
                }
            }
            .navigationTitle("New broadcast").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.foregroundStyle(AppTheme.forest) } }
        }
    }
    private func send() {
        busy = true
        Task { @MainActor in
            try? await session.api.postBroadcast(BroadcastReq(chapterId: session.member?.chapterId ?? "", scope: "CHAPTER_MEMBERS", kind: "MESSAGE", title: title, body: body_))
            busy = false; onPosted(); dismiss()
        }
    }
}
