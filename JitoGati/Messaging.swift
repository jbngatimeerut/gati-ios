import SwiftUI
import PhotosUI
import CoreLocation
import ContactsUI

// A pushed (not modal) chat destination, so opening a brand-new conversation from the
// compose picker behaves exactly like tapping an existing thread row.
struct ChatDestination: Hashable {
    let peerName: String
    var peerId: String? = nil
    var peerSlug: String? = nil
    var peerPhoto: String? = nil
    var peerPremiumColor: String? = nil
}

// Self-contained navigation context for embedding MessagesView somewhere other than its
// own tab (e.g. the "Messages" shortcut under More) without touching the tab's own path.
struct MessagesNavWrapper: View {
    @State private var path = NavigationPath()
    var body: some View {
        NavigationStack(path: $path) {
            MessagesView(isActive: .constant(true), path: $path)
        }
    }
}

struct MessagesView: View {
    @EnvironmentObject var session: Session
    @Binding var isActive: Bool
    @Binding var path: NavigationPath
    @State private var threads: [MsgThread] = []
    @State private var query = ""
    private var filtered: [MsgThread] { query.isEmpty ? threads : threads.filter { ($0.member?.name ?? "").localizedCaseInsensitiveContains(query) } }
    @State private var showingNewMessage = false
    @State private var isEditing = false
    @State private var selectedIDs: Set<String> = []
    @State private var showDeleteConfirm = false
    @State private var isLoading = true

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            AppTheme.paperBG.ignoresSafeArea()

            if isLoading && threads.isEmpty {
                ProgressView().tint(AppTheme.forest).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "bubble.left.and.bubble.right").font(.system(size: 32)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                    Text(query.isEmpty ? "No conversations yet.\nTap the compose icon to start." : "No matching chats.").font(.system(size: 15)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 80)
            } else {
                List {
                    ForEach(filtered) { t in
                        Group {
                            if isEditing {
                                Button(action: { toggleSelect(t.id) }) { threadRow(t) }.buttonStyle(.plain)
                            } else {
                                ZStack {
                                    NavigationLink(destination: ConversationView(peerName: t.member?.name ?? "", peerId: t.member?.id, peerPhoto: t.member?.photoUrl, peerPremiumColor: t.member?.premiumColor)) {
                                        EmptyView()
                                    }.opacity(0)
                                    threadRow(t)
                                }
                            }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(AppTheme.paper2)
                        .listRowSeparatorTint(AppTheme.line2)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle("Chats")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(isEditing ? "Done" : "Edit") {
                    withAnimation { isEditing.toggle() }
                    if !isEditing { selectedIDs.removeAll() }
                }
                .foregroundStyle(AppTheme.forest)
            }
            ToolbarItem(placement: .topBarTrailing) {
                if isEditing {
                    Button("Delete") { showDeleteConfirm = true }
                        .foregroundStyle(selectedIDs.isEmpty ? AppTheme.inkSoft.opacity(0.5) : Color.red)
                        .disabled(selectedIDs.isEmpty)
                } else {
                    Button(action: { showingNewMessage = true }) {
                        Image(systemName: "square.and.pencil")
                    }
                    .foregroundStyle(AppTheme.forest)
                }
            }
        }
        .alert("Delete \(selectedIDs.count) chat\(selectedIDs.count == 1 ? "" : "s")?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) { Task { await deleteSelected() } }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Messages will be permanently deleted. This can't be undone.")
        }
        .sheet(isPresented: $showingNewMessage, onDismiss: { Task { await loadThreads() } }) {
            NavigationStack {
                NewMessagePicker(onSelect: { m in
                    showingNewMessage = false
                    path.append(ChatDestination(peerName: m.name ?? "", peerId: m.id, peerPhoto: m.photoUrl, peerPremiumColor: m.premiumColor))
                })
            }
        }
        .navigationDestination(for: ChatDestination.self) { d in
            ConversationView(peerName: d.peerName, peerId: d.peerId, peerSlug: d.peerSlug, peerPhoto: d.peerPhoto, peerPremiumColor: d.peerPremiumColor)
        }
        .task { await loadThreads(); await pollThreads() }
        .onChange(of: isActive) { newValue in
            if newValue { Task { await loadThreads() } }
        }
        .onAppear { Task { await loadThreads() } }
        .onReceive(NotificationCenter.default.publisher(for: .incomingMessage)) { _ in
            Task { await loadThreads() }
        }
    }

    private func loadThreads() async {
        let result = (try? await session.api.threads()) ?? []
        withAnimation(.easeInOut(duration: 0.2)) { threads = result }
        isLoading = false
    }

    // Lightweight polling so a new thread / incoming message shows up on its own while this
    // tab is open, without needing a full push/websocket layer.
    private func pollThreads() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if Task.isCancelled { break }
            if isActive { await loadThreads() }
        }
    }

    private func toggleSelect(_ id: String) {
        if selectedIDs.contains(id) { selectedIDs.remove(id) } else { selectedIDs.insert(id) }
    }

    private func deleteSelected() async {
        for id in selectedIDs {
            try? await session.api.deleteThread(memberId: id)
        }
        selectedIDs.removeAll()
        isEditing = false
        await loadThreads()
    }

    private func selectionCircle(_ selected: Bool) -> some View {
        ZStack {
            Circle().fill(selected ? AppTheme.forest : Color.clear)
            Circle().stroke(selected ? AppTheme.forest : AppTheme.line2, lineWidth: 1.5)
            if selected { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white) }
        }
        .frame(width: 22, height: 22)
    }

    private func threadRow(_ t: MsgThread) -> some View {
        HStack(spacing: 12) {
            if isEditing { selectionCircle(selectedIDs.contains(t.id)) }
            Avatar(url: t.member?.photoUrl, name: t.member?.name, size: 52, premiumColor: t.member?.premiumColor)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    Text(t.member?.name ?? "").font(.system(size: 16, weight: .semibold)).foregroundStyle(AppTheme.ink2).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(rel(t.atString)).font(.system(size: 14)).foregroundStyle(t.unread ?? 0 > 0 ? AppTheme.forest : AppTheme.inkSoft)
                }
                HStack(alignment: .top) {
                    Text(t.last ?? "").font(.system(size: 15)).foregroundStyle(AppTheme.inkSoft).lineLimit(2)
                    Spacer(minLength: 4)
                    if let u = t.unread, u > 0 {
                        Text("\(u)").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white).frame(minWidth: 20).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(AppTheme.forest, in: Capsule())
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func rel(_ s: String?) -> String {
        guard let s, let d = parseISODate(s) else { return "" }
        let cal = Calendar.current; let f = DateFormatter()
        if cal.isDateInToday(d) { f.dateFormat = "h:mm a" } else if cal.isDateInYesterday(d) { return "Yesterday" } else { f.dateFormat = "M/d/yy" }
        return f.string(from: d)
    }
}

struct NewMessagePicker: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    var onSelect: (MemberLite) -> Void
    @State private var members: [MemberLite] = []
    @State private var query = ""
    private var filtered: [MemberLite] { query.isEmpty ? members : members.filter { ($0.name ?? "").localizedCaseInsensitiveContains(query) } }
    var body: some View {
        ZStack {
            AppTheme.paperBG.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(AppTheme.inkSoft)
                        TextField("", text: $query, prompt: Text("Search contacts…").foregroundStyle(AppTheme.inkSoft.opacity(0.7))).foregroundStyle(AppTheme.ink2)
                    }
                    .padding(.horizontal, 16).frame(height: 44)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.line2))
                    .padding(16)

                    LazyVStack(spacing: 0) {
                        ForEach(filtered) { m in
                            Button { onSelect(m) } label: {
                                HStack(spacing: 14) {
                                    Avatar(url: m.photoUrl, name: m.name, size: 48, premiumColor: m.premiumColor)
                                    VStack(alignment: .leading, spacing: 2) { 
                                        Text(m.name ?? "").font(.system(size: 16, weight: .medium)).foregroundStyle(AppTheme.ink2)
                                        if let c = m.company { Text(c).font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft) } 
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 10).padding(.horizontal, 16)
                                .background(Color.white.opacity(0.5))
                                .overlay(Rectangle().fill(AppTheme.line2).frame(height: 0.5).padding(.leading, 78), alignment: .bottom)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .navigationTitle("Select Contact").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .task { members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? [] }
    }
}

struct ConversationView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    
    let peerName: String
    var peerId: String? = nil
    var peerSlug: String? = nil
    var peerPhoto: String? = nil
    var peerPremiumColor: String? = nil

    @State private var resolvedId: String?
    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var showAttach = false
    @State private var showPhotoPicker = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var sending = false
    @State private var loadGen = 0
    @State private var isLoading = true

    var body: some View {
        VStack(spacing: 0) {
            customNavBar

            ZStack {
                // Subtle WhatsApp-style background
                AppTheme.paperBG.ignoresSafeArea()

                if isLoading && messages.isEmpty {
                    ProgressView().tint(AppTheme.forest)
                } else {
                    ScrollView {
                        // We render from bottom to top using inverted scale
                        LazyVStack(spacing: 8) {
                            // Assuming API returns oldest first, we reverse it so index 0 is bottom
                            ForEach(messages.reversed()) { m in
                                bubble(m)
                                    .rotationEffect(.degrees(180)) // Flip bubble back up
                                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                            }
                        }.padding(16)
                    }
                    .rotationEffect(.degrees(180)) // Flip scrollview upside down
                }
            }

            inputBar
        }
        .screenCaptureProtected()
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .task { await start(); await pollMessages() }
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhoto, matching: .images)
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            sendPhoto(item)
        }
        .onReceive(NotificationCenter.default.publisher(for: .incomingMessage)) { note in
            guard let incoming = note.object as? IncomingSocketMessage, incoming.peerId == resolvedId else { return }
            guard !messages.contains(where: { $0.id == incoming.message.id }) else { return }
            withAnimation(.easeInOut(duration: 0.2)) { messages.append(incoming.message) }
        }
        .onDisappear { session.activePeerId = nil }
    }

    private var customNavBar: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold))
                    Avatar(url: peerPhoto, name: peerName, size: 36, premiumColor: peerPremiumColor)
                }.foregroundStyle(AppTheme.forest)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(peerName).font(.system(size: 16, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                Text("tap here for contact info").font(.system(size: 11)).foregroundStyle(AppTheme.inkSoft)
            }
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.ignoresSafeArea(edges: .top))
        .shadow(color: Color.black.opacity(0.05), radius: 2, y: 1)
    }

    @ViewBuilder private func bubble(_ m: ChatMessage) -> some View {
        let isMine = m.mine == true
        HStack(alignment: .bottom, spacing: 4) {
            if isMine { Spacer(minLength: 40) }
            
            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                switch m.kind ?? "TEXT" {
                case "IMAGE":
                    if let url = m.mediaUrl, let u = mediaURL(url) {
                        AsyncImage(url: u) { phase in
                            switch phase {
                            case .success(let img): img.resizable().scaledToFill().frame(maxWidth: 240, maxHeight: 300).clipShape(RoundedRectangle(cornerRadius: 12))
                            default: RoundedRectangle(cornerRadius: 12).fill(AppTheme.paper).frame(width: 200, height: 160).overlay(ProgressView().tint(AppTheme.forest))
                            }
                        }
                    }
                case "DOCUMENT":
                    HStack(spacing: 10) {
                        Image(systemName: "doc.fill").font(.system(size: 24)).foregroundStyle(isMine ? Color.black : AppTheme.forest)
                        Text(filename(m.meta) ?? "Document").font(.system(size: 15)).foregroundStyle(isMine ? Color.black : AppTheme.ink2)
                    }
                    .padding(12).background(isMine ? Color.black.opacity(0.05) : Color.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                case "CONTACT":
                    HStack(spacing: 10) {
                        Image(systemName: "person.crop.circle.fill").font(.system(size: 24)).foregroundStyle(isMine ? Color.black : AppTheme.forest)
                        Text(m.body ?? "Contact").font(.system(size: 15, weight: .medium)).foregroundStyle(isMine ? Color.black : AppTheme.ink2)
                    }
                    .padding(12).background(isMine ? Color.black.opacity(0.05) : Color.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                case "LOCATION":
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.circle.fill").font(.system(size: 24)).foregroundStyle(.red)
                        VStack(alignment: .leading) {
                            Text("📍 Location shared").font(.system(size: 15, weight: .medium)).foregroundStyle(isMine ? Color.black : AppTheme.ink2)
                            if let b = m.body, !b.isEmpty { Text(b).font(.system(size: 13)).foregroundStyle(isMine ? Color.black.opacity(0.8) : AppTheme.inkSoft) }
                        }
                    }
                    .padding(12).background(isMine ? Color.black.opacity(0.05) : Color.black.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                default:
                    Text(m.body ?? "").font(.system(size: 15)).foregroundStyle(isMine ? Color.black : Color.primary)
                }
                
                // Inline Timestamp
                HStack(spacing: 4) {
                    Text(time(m.createdAt)).font(.system(size: 11)).foregroundStyle(isMine ? Color(white: 0.9) : Color.secondary)
                    if isMine {
                        let isRead = m.readAt != nil
                        HStack(spacing: -3) {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(isRead ? Color.blue : Color(white: 0.8))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(isMine ? Color(red: 0.86, green: 0.97, blue: 0.77) : Color(UIColor.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: Color.black.opacity(0.05), radius: 1, y: 1)
            
            if !isMine { Spacer(minLength: 40) }
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Menu {
                Button(action: { showPhotoPicker = true }) {
                    Label("Photos", systemImage: "photo")
                }
                Button(action: { shareDocument() }) {
                    Label("Document", systemImage: "doc")
                }
                Button(action: { shareLocation() }) {
                    Label("Location", systemImage: "location")
                }
                Button(action: { shareContact() }) {
                    Label("Contact", systemImage: "person.crop.circle")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.blue)
                    .frame(width: 32, height: 32)
                    .padding(.leading, 8)
                    .padding(.bottom, 6)
            }
            
            HStack(alignment: .bottom) {
                TextField("", text: $draft, prompt: Text(""), axis: .vertical)
                    .font(.system(size: 16))
                    .lineLimit(1...6)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                
                if draft.trimmingCharacters(in: .whitespaces).isEmpty {
                    Image(systemName: "camera")
                        .font(.system(size: 20))
                        .foregroundStyle(Color.blue)
                        .padding(.trailing, 10).padding(.bottom, 8)
                }
            }
            .background(Color(UIColor.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.secondary.opacity(0.3), lineWidth: 0.5))
            
            if !draft.trimmingCharacters(in: .whitespaces).isEmpty {
                Button(action: { sendText() }) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(Color.blue)
                }
                .disabled(sending)
                .padding(.bottom, 3)
                .padding(.trailing, 8)
            } else {
                Button(action: { }) {
                    Image(systemName: "mic")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.blue)
                }
                .padding(.bottom, 6)
                .padding(.trailing, 8)
            }
        }
        .padding(.vertical, 8)
        .background(Color(UIColor.secondarySystemGroupedBackground).ignoresSafeArea(edges: .bottom))
        .shadow(color: Color.black.opacity(0.05), radius: 1, y: -1)
    }

    // MARK: Send actions
    private func sendText() {
        let body = draft.trimmingCharacters(in: .whitespaces); guard !body.isEmpty else { return }
        draft = ""; showAttach = false; sending = true
        // Optimistic bubble: shows instantly instead of waiting on the round trip. The
        // follow-up loadMessages() replaces it with the server's real record once it lands.
        let tempId = "pending-\(UUID().uuidString)"
        withAnimation(.easeInOut(duration: 0.2)) {
            messages.append(ChatMessage(id: tempId, body: body, mine: true, createdAt: isoFormatter.string(from: Date()), kind: "TEXT", mediaUrl: nil, meta: nil, readAt: nil))
        }
        Task { @MainActor in
            if resolvedId == nil, let s = peerSlug { resolvedId = (try? await session.api.resolveMember(slug: s))?.id }
            if resolvedId == nil, let pid = peerId { resolvedId = pid }
            guard let rid = resolvedId else {
                sending = false
                withAnimation { messages.removeAll { $0.id == tempId } }
                return
            }
            do {
                try await session.api.sendMessage(toId: rid, toSlug: nil, body: body)
                await loadMessages(rid)
            } catch {
                print("SEND ERR TEXT: \(error)")
                withAnimation { messages.removeAll { $0.id == tempId } }
            }
            sending = false
        }
    }
    private func sendPhoto(_ item: PhotosPickerItem) {
        sending = true
        Task { @MainActor in
            do {
                if let data = try await item.loadTransferable(type: Data.self) {
                    let url = try await session.api.uploadData(data, filename: "photo_\(Int(Date().timeIntervalSince1970)).jpg", mime: "image/jpeg")
                    if resolvedId == nil, let pid = peerId { resolvedId = pid }
                    if let rid = resolvedId { try await session.api.sendMessage(toId: rid, toSlug: nil, body: "📷 Photo", kind: "IMAGE", mediaUrl: url) }
                } else {
                    print("Could not load transferable Data from PhotosPickerItem")
                }
            } catch {
                print("Failed to send photo: \(error)")
            }
            await reload(); sending = false
        }
    }
    private func shareContact() {
        showAttach = false; sending = true
        let name = session.member?.name ?? "Contact"
        let meta = "{\"name\":\"\(name)\"}"
        Task { @MainActor in
            do {
                if resolvedId == nil, let pid = peerId { resolvedId = pid }
                if let rid = resolvedId { try await session.api.sendMessage(toId: rid, toSlug: nil, body: name, kind: "CONTACT", meta: meta) }
                await reload()
            } catch {
                print("SEND ERR: \(error)")
            }
            sending = false
        }
    }
    private func shareLocation() {
        showAttach = false; sending = true
        let lm = CLLocationManager()
        lm.requestWhenInUseAuthorization()
        Task { @MainActor in
            let loc = lm.location
            let lat = loc?.coordinate.latitude ?? 0
            let lng = loc?.coordinate.longitude ?? 0
            let meta = "{\"lat\":\(lat),\"lng\":\(lng)}"
            if resolvedId == nil, let pid = peerId { resolvedId = pid }
            if let rid = resolvedId { try? await session.api.sendMessage(toId: rid, toSlug: nil, body: "📍 Location (\(String(format: "%.4f", lat)), \(String(format: "%.4f", lng)))", kind: "LOCATION", meta: meta) }
            await reload(); sending = false
        }
    }
    private func shareDocument() {
        showAttach = false; sending = true
        let meta = "{\"name\":\"Document.pdf\"}"
        Task { @MainActor in
            do {
                if resolvedId == nil, let pid = peerId { resolvedId = pid }
                if let rid = resolvedId {
                    try await session.api.sendMessage(toId: rid, toSlug: nil, body: "Document.pdf", kind: "DOCUMENT", meta: meta)
                }
                await reload()
            } catch {
                print("SEND ERR: \(error)")
            }
            sending = false
        }
    }

    // Guards against out-of-order network responses: an in-flight load from `start()` can
    // otherwise land after a post-send reload and silently overwrite the just-sent message.
    private func loadMessages(_ id: String) async {
        loadGen += 1
        let gen = loadGen
        let result = (try? await session.api.messagesWith(memberId: id)) ?? []
        if gen == loadGen {
            withAnimation(.easeInOut(duration: 0.2)) { messages = result }
            isLoading = false
        }
    }
    private func start() async {
        var id = peerId
        if id == nil, let s = peerSlug { id = (try? await session.api.resolveMember(slug: s))?.id }
        resolvedId = id
        session.activePeerId = id
        guard let id else { return }
        await loadMessages(id)
    }
    // Fallback in case the socket connection drops; the live push in messaging.gateway.ts is
    // the primary path now, this just guarantees eventual consistency.
    private func pollMessages() async {
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if Task.isCancelled { break }
            if let id = resolvedId { await loadMessages(id) }
        }
    }
    private func reload() async {
        if resolvedId == nil, let s = peerSlug { resolvedId = (try? await session.api.resolveMember(slug: s))?.id }
        if resolvedId == nil, let pid = peerId { resolvedId = pid }
        if let id = resolvedId { await loadMessages(id) }
    }
    private func time(_ s: String?) -> String {
        guard let s, let d = parseISODate(s) else { return "" }
        let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d)
    }
    private func filename(_ meta: String?) -> String? {
        guard let meta, let d = meta.data(using: .utf8),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return j["filename"] as? String
    }
}
