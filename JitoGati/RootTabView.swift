import SwiftUI

struct RootTabView: View {
    @EnvironmentObject var session: Session
    @State private var tab = 0
    @State private var homePath = NavigationPath()
    @State private var dirPath = NavigationPath()
    @State private var setuPath = NavigationPath()
    @State private var msgPath = NavigationPath()
    @State private var morePath = NavigationPath()
    @State private var dues: [PaymentDue] = []
    @State private var isCompact = false
    @State private var dismissedGraceDueIds: Set<String> = []
    @State private var pendingAdInvite: AdSignupInvite?

    // Hard-blocks only when there's no deadline at all (today's existing immediate-block
    // behavior) or the deadline has already passed. A future deadline is a grace period —
    // see graceDue below — not a block.
    private var openDue: PaymentDue? { dues.first { ($0.status ?? "") == "DUE" && ($0.dueAt == nil || $0.isOverdue) } }
    private var graceDue: PaymentDue? {
        dues.first { ($0.status ?? "") == "DUE" && $0.dueAt != nil && !$0.isOverdue && !dismissedGraceDueIds.contains($0.id) }
    }

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                NavigationStack(path: $homePath) { HomeView().safeAreaInset(edge: .bottom) { if isDockVisible { dock } } }
                    .tag(0)
                    .toolbar(.hidden, for: .tabBar)
                NavigationStack(path: $dirPath) { SearchView().safeAreaInset(edge: .bottom) { if isDockVisible { dock } } }
                    .tag(1)
                    .toolbar(.hidden, for: .tabBar)
                NavigationStack(path: $setuPath) { GrowView().safeAreaInset(edge: .bottom) { if isDockVisible { dock } } }
                    .tag(2)
                    .toolbar(.hidden, for: .tabBar)
                NavigationStack(path: $msgPath) {
                    MessagesView(isActive: Binding(get: { tab == 3 }, set: { _ in }), path: $msgPath)
                        .safeAreaInset(edge: .bottom) { if isDockVisible { dock } }
                }
                    .tag(3)
                    .toolbar(.hidden, for: .tabBar)
                NavigationStack(path: $morePath) { MoreView().safeAreaInset(edge: .bottom) { if isDockVisible { dock } } }
                    .tag(4)
                    .toolbar(.hidden, for: .tabBar)
            }
        .simultaneousGesture(
            DragGesture().onChanged { v in
                let dy = v.translation.height
                if dy < -15 && !isCompact {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { isCompact = true }
                } else if dy > 15 && isCompact {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { isCompact = false }
                }
            }
        )
        .task { await poll() }
        .task { await loadAdInvite() }
        .onReceive(NotificationCenter.default.publisher(for: .openAdSignup)) { _ in Task { await loadAdInvite() } }
        .fullScreenCover(item: Binding<PaymentDue?>(get: { openDue }, set: { _ in })) { due in
            PaymentBlockerView(due: due, onChange: { Task { await loadDues() } })
        }
        .sheet(item: Binding<PaymentDue?>(get: { openDue == nil ? graceDue : nil }, set: { _ in })) { due in
            PaymentBlockerView(due: due, onChange: { Task { await loadDues() } }, dismissible: true)
                .onDisappear { dismissedGraceDueIds.insert(due.id) }
        }
        .sheet(item: $pendingAdInvite) { invite in AdSignupSheet(invite: invite) }
        } // ZStack
    } // body

    private var isDockVisible: Bool {
        switch tab {
        case 0: return homePath.isEmpty
        case 1: return dirPath.isEmpty
        case 2: return setuPath.isEmpty
        case 3: return msgPath.isEmpty
        default: return morePath.isEmpty
        }
    }

    private var dock: some View {
        HStack(alignment: .center, spacing: 0) {
            dockBtn(0, "house.fill", "Home")
            dockBtn(1, "rectangle.stack.fill", "Directory")
            dockBtn(2, "link", "Setu")
            dockBtn(3, "message.fill", "Messages")
            dockBtn(4, "ellipsis", "More")
        }
        .padding(.vertical, isCompact ? 4 : 6)
        .padding(.horizontal, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .background { Capsule().fill(Color.white.opacity(0.4)).blur(radius: 4) }
        .overlay(Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1))
        .shadow(color: AppTheme.forest.opacity(0.12), radius: 15, y: 8)
        .padding(.horizontal, isCompact ? 60 : 30)
        .padding(.bottom, 8)
        .opacity(isDockVisible ? (isCompact ? 0.9 : 1.0) : 0)
        .scaleEffect(isDockVisible ? 1.0 : 0.8)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isDockVisible)
    }

    private func dockBtn(_ i: Int, _ icon: String, _ label: String) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                if tab == i { popToRoot(i) } else { tab = i }
                isCompact = false
            }
        } label: {
            VStack(spacing: isCompact ? 0 : 2) {
                Image(systemName: icon)
                    .font(.system(size: isCompact ? 16 : 18, weight: tab == i ? .semibold : .medium))
                    .frame(height: 20)
                if !isCompact {
                    Text(label).font(.system(size: 9, weight: tab == i ? .bold : .medium))
                }
            }
            .foregroundStyle(tab == i ? AppTheme.forest : AppTheme.inkSoft.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func popToRoot(_ i: Int) {
        switch i {
        case 0: homePath = NavigationPath()
        case 1: dirPath = NavigationPath()
        case 2: setuPath = NavigationPath()
        case 3: msgPath = NavigationPath()
        default: morePath = NavigationPath()
        }
    }

    private func loadDues() async {
        if let id = session.member?.memberId { dues = (try? await session.api.dues(memberId: id)) ?? [] }
    }
    private func poll() async {
        while !Task.isCancelled { await loadDues(); try? await Task.sleep(nanoseconds: 15_000_000_000) }
    }
    private func loadAdInvite() async {
        pendingAdInvite = try? await session.api.myAdInvite()
    }
}

