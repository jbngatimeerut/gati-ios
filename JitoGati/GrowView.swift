import SwiftUI

struct GrowView: View {
    var startTab: Int = 0
    @EnvironmentObject var session: Session
    @State private var mode = 0                       // 0 = Setu board, 1 = Give a referral
    @State private var filter = 0                     // 0 = Open, 1 = Closed
    @State private var open: [SetuPost] = []
    @State private var closed: [SetuPost] = []
    @State private var showCompose = false

    private var list: [SetuPost] { filter == 0 ? open : closed }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            AppTheme.paperBG.ignoresSafeArea()
            Image(systemName: "hexagon")
                .resizable().scaledToFit().frame(width: 300)
                .foregroundStyle(AppTheme.forest.opacity(0.035))
                .rotationEffect(.degrees(-12)).offset(x: 140, y: 300).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    modeChips
                    if mode == 0 {
                        statsCard
                        filterChips
                        if list.isEmpty {
                            emptyState
                        } else {
                            VStack(spacing: 12) {
                                ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                                    SetuRow(post: p,
                                            isClosed: filter == 1,
                                            canResolve: filter == 0 && p.memberId == session.member?.memberId,
                                            onChange: { Task { await load() } })
                                    if (i + 1) % 10 == 0 { AdCardView(slot: "SETU_INLINE", chapterId: session.member?.chapterId) }
                                }
                            }
                        }
                    } else {
                        ReferralForm()
                    }
                    Color.clear.frame(height: 100)
                }
                .padding(.horizontal, 20).padding(.top, 8)
            }

            if mode == 0 {
                Button { showCompose = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                        Text("Post").font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20).padding(.vertical, 15)
                    .background(AppTheme.forestBG, in: Capsule())
                    .shadow(color: AppTheme.forest.opacity(0.4), radius: 12, y: 6)
                }
                .padding(.trailing, 20).padding(.bottom, 108)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { mode = startTab }
        .task { await load() }
        .sheet(isPresented: $showCompose) { ComposeSetu(onPosted: { Task { await load() } }) }
        // Live update: a reply or a newly-matched post pushed for this member re-runs the same
        // load this screen already does on open — no separate merge logic to get wrong.
        .onReceive(NotificationCenter.default.publisher(for: .incomingAppNotification)) { note in
            guard let n = note.object as? AppNotification, n.type == "SETU_REPLY" || n.type == "SETU_MATCH" else { return }
            Task { await load() }
        }
    }

    // MARK: Header
    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("SETU · NEEDS & OFFERS").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
            Text("Ask. Offer.\nGrow together.").font(.system(size: 29, weight: .semibold, design: .serif))
                .foregroundStyle(AppTheme.ink2).lineSpacing(2)
        }
        .padding(.top, 6)
    }

    // MARK: Mode chips (Setu board / Referral)
    private var modeChips: some View {
        HStack(spacing: 10) {
            chipButton("Setu board", "link", mode == 0) { mode = 0 }
            chipButton("Give a referral", "hand.raised.fill", mode == 1) { mode = 1 }
            Spacer()
        }
    }
    private func chipButton(_ t: String, _ icon: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12))
                Text(t).font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(on ? .white : AppTheme.forest)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(on ? AnyShapeStyle(AppTheme.forest) : AnyShapeStyle(AppTheme.paper2), in: Capsule())
            .overlay(Capsule().stroke(AppTheme.line2, lineWidth: on ? 0 : 1))
        }
    }

    // MARK: Stats hero
    private var statsCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24).fill(AppTheme.forestBG)
                .shadow(color: AppTheme.forest.opacity(0.28), radius: 20, y: 10)
            HStack(alignment: .top, spacing: 14) {
                Text("RECOGNITION").font(.system(size: 9, weight: .bold)).tracking(2)
                    .foregroundStyle(AppTheme.antique.opacity(0.8))
                    .fixedSize().rotationEffect(.degrees(-90)).frame(width: 18).padding(.top, 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text("THIS MONTH").font(.system(size: 10, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 34) {
                        stat("OPEN", "\(open.count)", AppTheme.antique)
                        stat("CLOSED", "\(closed.count)", .white)
                        stat("REPLIES", "—", .white)
                    }.padding(.top, 10)
                    Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1).padding(.vertical, 14)
                    HStack(spacing: 8) {
                        Image(systemName: "crown.fill").font(.system(size: 11)).foregroundStyle(AppTheme.antique)
                        Text("Every need answered builds the circle.").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.85))
                    }
                }
            }.padding(20)
        }
    }
    private func stat(_ l: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l).font(.system(size: 9.5, weight: .semibold)).tracking(1).foregroundStyle(.white.opacity(0.55))
            Text(v).font(.system(size: 26, weight: .bold, design: .monospaced)).foregroundStyle(c)
        }
    }

    // MARK: Open / Closed filter
    private var filterChips: some View {
        HStack(spacing: 10) {
            segChip("Open", open.count, filter == 0) { filter = 0 }
            segChip("Closed", closed.count, filter == 1) { filter = 1 }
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

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: filter == 0 ? "tray" : "checkmark.seal").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
            Text(filter == 0 ? "No open needs or offers yet." : "No closed deals yet.")
                .font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 36)
    }

    private func load() async {
        open = (try? await session.api.setu(chapterId: session.member?.chapterId, status: "OPEN")) ?? []
        closed = (try? await session.api.setu(chapterId: session.member?.chapterId, status: "CLOSED")) ?? []
    }
}

// MARK: - Setu row (editorial style, like the broadcast list)
private struct SetuRow: View {
    @EnvironmentObject var session: Session
    let post: SetuPost
    let isClosed: Bool
    let canResolve: Bool
    let onChange: () -> Void

    @State private var showReplies = false
    @State private var replies: [SetuReply] = []
    @State private var reply = ""
    @State private var busy = false

    private var isOffer: Bool { (post.type ?? "") == "OFFER" }
    private var accent: Color { isClosed ? AppTheme.antique : (isOffer ? AppTheme.forest : Color(hex: 0xB4632B)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // ── Card ──
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    // Poster photo
                    Avatar(url: post.member?.photoUrl, name: post.member?.name, size: 46, premiumColor: post.member?.premiumColor)
                        .overlay(Circle().stroke(accent.opacity(0.4), lineWidth: 1.5))
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text((isClosed ? "CLOSED DEAL" : (isOffer ? "OFFER" : "NEED")))
                                .font(.system(size: 9.5, weight: .bold)).tracking(1).foregroundStyle(accent)
                            if isClosed { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(AppTheme.antique) }
                            Circle().fill(accent.opacity(0.5)).frame(width: 3, height: 3)
                            Text(post.category ?? "General").font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft)
                            Spacer()
                            Text(rel(post.createdAt)).font(.system(size: 10.5)).foregroundStyle(AppTheme.inkSoft.opacity(0.8))
                        }
                        Text(post.member?.name ?? "Member").font(.system(size: 14, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                        if let c = post.member?.brandName ?? post.member?.company, !c.isEmpty {
                            Text(c).font(.system(size: 11.5)).foregroundStyle(AppTheme.forest)
                        }
                    }
                }

                Text(post.text ?? "")
                    .font(.system(size: 15.5, weight: .medium, design: .serif))
                    .foregroundStyle(AppTheme.ink2)
                    .fixedSize(horizontal: false, vertical: true)

                // ── Actions ──
                HStack(spacing: 14) {
                    Button {
                        showReplies.toggle()
                        if showReplies { Task { replies = (try? await session.api.setuReplies(post.id)) ?? [] } }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bubble.left").font(.system(size: 11))
                            Text(showReplies ? "Hide" : (isClosed ? "View replies" : "Reply")).font(.system(size: 12.5, weight: .semibold))
                        }.foregroundStyle(AppTheme.forest)
                    }
                    if canResolve && !isClosed {
                        Button {
                            Task { try? await session.api.resolveSetu(post.id); onChange() }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "checkmark.seal").font(.system(size: 11))
                                Text("Mark closed").font(.system(size: 12.5, weight: .semibold))
                            }.foregroundStyle(AppTheme.antique)
                        }
                    }
                    Spacer()
                }

                if showReplies { repliesBlock }
            }
            .padding(16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(isClosed ? AppTheme.antique.opacity(0.3) : AppTheme.line2))
            .shadow(color: AppTheme.forest.opacity(0.05), radius: 8, y: 4)
            .opacity(isClosed ? 0.72 : 1)                    // closed = opaque/dimmed
            .overlay(alignment: .topTrailing) {
                if isClosed {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13)).foregroundStyle(AppTheme.antique)
                        .padding(8).background(.ultraThinMaterial, in: Circle())
                        .padding(10)
                }
            }
        }
        .padding(.vertical, 6)
    }

    // Timeline-style replies (photo + connector line)
    private var repliesBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            if replies.isEmpty {
                Text("No replies yet.").font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft).padding(.vertical, 8)
            }
            ForEach(Array(replies.enumerated()), id: \.element.id) { idx, r in
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 0) {
                        Avatar(url: r.photoUrl, name: r.memberName, size: 28, premiumColor: r.premiumColor)
                            .overlay(Circle().stroke(AppTheme.line2, lineWidth: 1))
                        if idx < replies.count - 1 {
                            Rectangle().fill(AppTheme.line2).frame(width: 1.5).frame(maxHeight: .infinity)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(r.memberName ?? "Member").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                            Text(rel(r.createdAt)).font(.system(size: 10)).foregroundStyle(AppTheme.inkSoft.opacity(0.7))
                        }
                        Text(r.text ?? "").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                    }
                    .padding(.bottom, 12)
                    Spacer()
                }
            }
            if !isClosed {
                HStack(spacing: 8) {
                    TextField("", text: $reply, prompt: Text("Write a reply…").foregroundStyle(AppTheme.inkSoft.opacity(0.7)))
                        .font(.system(size: 13.5)).foregroundStyle(AppTheme.ink2)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2))
                    Button { send() } label: {
                        Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 38, height: 38).background(AppTheme.forest, in: Circle())
                    }.disabled(busy)
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
        .background(AppTheme.paper2, in: RoundedRectangle(cornerRadius: 14))
        .padding(.top, 4)
    }

    private func send() {
        let t = reply.trimmingCharacters(in: .whitespaces); guard !t.isEmpty else { return }
        reply = ""; busy = true
        Task { @MainActor in
            try? await session.api.replySetu(post.id, text: t)
            replies = (try? await session.api.setuReplies(post.id)) ?? []
            busy = false
        }
    }
    private func rel(_ s: String?) -> String {
        guard let s, let d = ISO8601DateFormatter().date(from: s) else { return "" }
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .abbreviated; return f.localizedString(for: d, relativeTo: Date())
    }
}

// MARK: - Compose (post a need / offer) — stepped entry pattern
private struct ComposeSetu: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let onPosted: () -> Void
    @State private var type = "NEED"
    @State private var category = ""
    @State private var text = ""
    @State private var busy = false

    private let quickCats = ["Packaging", "Logistics", "Textiles", "Finance", "Legal"]

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.paperBG.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("SETU · POST").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                        Text("Ask or offer").font(.system(size: 26, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)

                        EntryCard(icon: "square.and.pencil", title: "NEW SETU ENTRY") {
                            // Step 1 — type
                            StepRow(number: 1, active: true, showRail: true) {
                                stepLabel("What are you posting?")
                                HStack(spacing: 10) {
                                    typeCard("NEED", "I need", "questionmark.bubble.fill", Color(hex: 0xB4632B))
                                    typeCard("OFFER", "I offer", "hand.raised.fill", AppTheme.forest)
                                }
                            }
                            // Step 2 — category
                            StepRow(number: 2, active: !category.isEmpty, showRail: true) {
                                stepLabel("Category")
                                FormField(placeholder: "e.g. Packaging", text: $category, icon: "tag")
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(quickCats, id: \.self) { c in
                                            Button { category = c } label: {
                                                Text(c).font(.system(size: 12.5, weight: .medium))
                                                    .foregroundStyle(category == c ? .white : AppTheme.forest)
                                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                                    .background(category == c ? AnyShapeStyle(AppTheme.forest) : AnyShapeStyle(AppTheme.paper2), in: Capsule())
                                                    .overlay(Capsule().stroke(AppTheme.line2, lineWidth: category == c ? 0 : 1))
                                            }
                                        }
                                    }
                                }
                            }
                            // Step 3 — details
                            StepRow(number: 3, active: !text.isEmpty, showRail: false) {
                                stepLabel("Details")
                                FormField(placeholder: "Describe your need or offer…", text: $text, multiline: true)
                            }
                            SubmitButton(title: "Post to Setu", icon: "paperplane.fill", busy: busy, enabled: !text.isEmpty) { post() }
                        }
                        Color.clear.frame(height: 30)
                    }.padding(20)
                }
            }
            .navigationTitle("New Setu post").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.foregroundStyle(AppTheme.forest) } }
        }
    }

    private func typeCard(_ v: String, _ label: String, _ icon: String, _ c: Color) -> some View {
        Button { type = v } label: {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 18)).foregroundStyle(type == v ? .white : c)
                Text(label).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(type == v ? .white : AppTheme.ink2)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 15)
            .background(type == v ? AnyShapeStyle(c) : AnyShapeStyle(AppTheme.paper), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(AppTheme.line2, lineWidth: type == v ? 0 : 1))
        }
    }
    private func post() {
        guard !text.isEmpty else { return }
        busy = true
        Task { @MainActor in
            try? await session.api.postSetu(SetuReq(chapterId: session.member?.chapterId ?? "",
                                                    type: type,
                                                    category: category.isEmpty ? "General" : category,
                                                    text: text))
            busy = false; onPosted(); dismiss()
        }
    }
}

// MARK: - Referral — stepped "introduction entry" pattern
private struct ReferralForm: View {
    @EnvironmentObject var session: Session
    @State private var members: [MemberLite] = []
    @State private var query = ""
    @State private var picked: MemberLite?
    @State private var contactName = ""
    @State private var detail = ""
    @State private var amount = ""
    @State private var msg: String?
    @State private var busy = false

    private var filtered: [MemberLite] {
        query.isEmpty ? [] : members.filter { ($0.name ?? "").localizedCaseInsensitiveContains(query) }.prefix(5).map { $0 }
    }
    private var suggestions: [MemberLite] { Array(members.prefix(3)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Help a fellow member. You get credit when the business closes.")
                .font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)

            EntryCard(icon: "paperplane", title: "NEW INTRODUCTION ENTRY") {
                // Step 1 — who to introduce
                StepRow(number: 1, active: picked != nil, showRail: true) {
                    stepLabel("Select member to introduce")
                    if let p = picked {
                        HStack(spacing: 10) {
                            Circle().fill(AppTheme.forest.opacity(0.12)).frame(width: 36, height: 36)
                                .overlay(Text(String((p.name ?? "?").prefix(1))).font(.system(size: 14, weight: .bold)).foregroundStyle(AppTheme.forest))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name ?? "").font(.system(size: 14.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                                if let c = p.company { Text(c).font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft) }
                            }
                            Spacer()
                            Button { picked = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(AppTheme.inkSoft.opacity(0.6)) }
                        }
                        .padding(11).background(AppTheme.paper, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line2))
                    } else {
                        FormField(placeholder: "Search by name or business…", text: $query, icon: "magnifyingglass")
                        if filtered.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(suggestions) { m in
                                        Button { picked = m; query = "" } label: {
                                            HStack(spacing: 7) {
                                                Circle().fill(AppTheme.forest.opacity(0.12)).frame(width: 24, height: 24)
                                                    .overlay(Text(String((m.name ?? "?").prefix(1))).font(.system(size: 10, weight: .bold)).foregroundStyle(AppTheme.forest))
                                                Text(m.name ?? "").font(.system(size: 12.5, weight: .medium)).foregroundStyle(AppTheme.ink2)
                                            }
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(AppTheme.paper2, in: Capsule())
                                            .overlay(Capsule().stroke(AppTheme.line2))
                                        }
                                    }
                                }
                            }
                        } else {
                            VStack(spacing: 0) {
                                ForEach(filtered) { m in
                                    Button { picked = m; query = "" } label: {
                                        HStack {
                                            Text(m.name ?? "").font(.system(size: 14)).foregroundStyle(AppTheme.ink2)
                                            Spacer()
                                            Text(m.company ?? "").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft)
                                        }.padding(.vertical, 9)
                                    }
                                    Divider().background(AppTheme.line2)
                                }
                            }
                        }
                    }
                }
                // Step 2 — lead details
                StepRow(number: 2, active: !contactName.isEmpty, showRail: true) {
                    stepLabel("Lead details")
                    FormField(placeholder: "Contact name (who you're referring)", text: $contactName, icon: "person")
                    FormField(placeholder: "Business opportunity or sector…", text: $detail, multiline: true)
                }
                // Step 3 — deal amount. Entered now, but only counts toward the chapter's
                // network value once leadership approves it — and only leadership can ever see
                // who submitted it (regular members only see the anonymous total).
                StepRow(number: 3, active: !amount.isEmpty, showRail: false) {
                    stepLabel("Deal amount")
                    Text("If you already know the value of this deal, add it — it stays private to leadership until approved, then rolls into the chapter's total.")
                        .font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft).padding(.bottom, 2)
                    FormField(placeholder: "Amount in ₹ (optional)", text: $amount, icon: "indianrupeesign.circle", keyboard: .numberPad)
                }
                if let msg {
                    Text(msg).font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(msg.contains("✓") ? AppTheme.forest : Color(hex: 0xE01F26))
                }
                SubmitButton(title: "Submit introduction", icon: "paperplane.fill", busy: busy,
                             enabled: picked != nil && !contactName.isEmpty) { submit() }
            }
        }
        .task { members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? [] }
    }

    private func submit() {
        guard let p = picked else { msg = "Select a member."; return }
        guard !contactName.isEmpty else { msg = "Add the contact name."; return }
        busy = true; msg = nil
        let parsedAmount = Double(amount.filter { $0.isNumber || $0 == "." })
        Task { @MainActor in
            do {
                try await session.api.referral(ReferralReq(chapterId: session.member?.chapterId ?? "", toMemberId: p.id, contactName: contactName, detail: detail, amount: parsedAmount))
                msg = "Referral submitted ✓"; picked = nil; contactName = ""; detail = ""; amount = ""
            } catch { msg = "Could not submit." }
            busy = false
        }
    }
}
