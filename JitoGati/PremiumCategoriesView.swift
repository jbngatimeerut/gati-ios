import SwiftUI

// Leadership-only (CONVENER / CO_CONVENER / TECHNOLOGY_COORDINATOR — see auth/leadership.ts
// PREMIUM_CATEGORY_MANAGERS server-side) screen for managing premium membership tiers: custom
// name, display priority, a color used consistently everywhere a member's avatar renders
// (see Avatar in Components.swift), active status, member assignment, and per-category feature
// permissions.
struct PremiumCategoriesView: View {
    @EnvironmentObject var session: Session
    @State private var categories: [PremiumCategory] = []
    @State private var showCreate = false

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if categories.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "crown").font(.system(size: 26)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
                            Text("No premium categories yet. Create one to get started.")
                                .font(.system(size: 14)).foregroundStyle(AppTheme.inkSoft).multilineTextAlignment(.center)
                        }.frame(maxWidth: .infinity).padding(.vertical, 50)
                    } else {
                        ForEach(categories) { cat in
                            NavigationLink { PremiumCategoryDetailView(category: cat, onChange: { Task { await load() } }) } label: {
                                row(cat)
                            }.buttonStyle(.plain)
                        }
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20).padding(.top, 8)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .sheet(isPresented: $showCreate) { CreateCategorySheet(onCreated: { Task { await load() } }) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 6) {
                Text("LEADERSHIP · MONETIZATION").font(.system(size: 10, weight: .bold)).tracking(1.4).foregroundStyle(AppTheme.antique)
                Text("Premium categories").font(.system(size: 27, weight: .semibold, design: .serif)).foregroundStyle(AppTheme.ink2)
            }
            Spacer()
            Button { showCreate = true } label: {
                Image(systemName: "plus.circle.fill").font(.system(size: 26)).foregroundStyle(AppTheme.forest)
            }
        }.padding(.top, 6)
    }

    private func row(_ cat: PremiumCategory) -> some View {
        HStack(spacing: 12) {
            Circle().fill(Color(hexString: cat.color) ?? AppTheme.forest).frame(width: 34, height: 34)
                .overlay(Image(systemName: "crown.fill").font(.system(size: 13)).foregroundStyle(.white))
            VStack(alignment: .leading, spacing: 2) {
                Text(cat.name).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(AppTheme.ink2)
                Text("Priority \(cat.priority) · \(cat.members?.count ?? 0) member(s)\(cat.active ? "" : " · Inactive")")
                    .font(.system(size: 12)).foregroundStyle(cat.active ? AppTheme.inkSoft : Color(hex: 0xC0392B))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(AppTheme.inkSoft.opacity(0.5))
        }
        .padding(14)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AppTheme.line2))
    }

    private func load() async { categories = (try? await session.api.premiumCategories(chapterId: session.member?.chapterId)) ?? [] }
}

private struct CreateCategorySheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    var onCreated: () -> Void
    @State private var name = ""
    @State private var priority = "10"
    @State private var color = Color(hex: 0xD4AF37)
    @State private var busy = false
    @State private var msg: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Category") {
                    TextField("Name (e.g. Gold)", text: $name)
                    TextField("Priority (lower = higher rank)", text: $priority).keyboardType(.numberPad)
                    ColorPicker("Color", selection: $color, supportsOpacity: false)
                }
                if let msg { Text(msg).foregroundStyle(.red).font(.system(size: 13)) }
            }
            .navigationTitle("New Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Saving…" : "Create") { create() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || busy)
                }
            }
        }
    }

    private func create() {
        busy = true
        Task { @MainActor in
            do {
                try await session.api.createPremiumCategory(CreateCategoryReq(
                    chapterId: session.member?.chapterId, name: name, priority: Int(priority) ?? 100, color: color.hexString
                ))
                onCreated(); dismiss()
            } catch { msg = "Could not create category." }
            busy = false
        }
    }
}

private struct PremiumCategoryDetailView: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let category: PremiumCategory
    var onChange: () -> Void

    @State private var name: String
    @State private var priority: String
    @State private var color: Color
    @State private var active: Bool
    @State private var members: [PremiumCategoryMember]
    @State private var permissions: [String: Bool]
    @State private var allFeatures: [FeatureDef] = []
    @State private var showAddMember = false
    @State private var busy = false

    init(category: PremiumCategory, onChange: @escaping () -> Void) {
        self.category = category
        self.onChange = onChange
        _name = State(initialValue: category.name)
        _priority = State(initialValue: String(category.priority))
        _color = State(initialValue: Color(hexString: category.color) ?? .yellow)
        _active = State(initialValue: category.active)
        _members = State(initialValue: category.members ?? [])
        var perms: [String: Bool] = [:]
        for p in category.permissions ?? [] { perms[p.feature] = p.enabled }
        _permissions = State(initialValue: perms)
    }

    var body: some View {
        ZStack {
            ScreenBG()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    settingsCard
                    membersCard
                    permissionsCard
                    Button(role: .destructive) { Task { await deleteCategory() } } label: {
                        Text("Delete category").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: 0xC0392B))
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                    Color.clear.frame(height: 40)
                }.padding(.horizontal, 20).padding(.top, 8)
            }
        }
        .navigationTitle(category.name).navigationBarTitleDisplayMode(.inline)
        .task { allFeatures = (try? await session.api.premiumFeatures()) ?? [] }
        .sheet(isPresented: $showAddMember) {
            AddMemberToCategorySheet(categoryId: category.id, onAdded: { m in
                members.append(m); onChange()
            })
        }
    }

    private var settingsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                sectionTitle("Settings")
                FormField(placeholder: "Name", text: $name, icon: "tag")
                FormField(placeholder: "Priority", text: $priority, icon: "arrow.up.arrow.down")
                    .keyboardType(.numberPad)
                ColorPicker("Color", selection: $color, supportsOpacity: false)
                Toggle("Active", isOn: $active).tint(AppTheme.forest)
                Button(busy ? "Saving…" : "Save changes") { Task { await save() } }
                    .disabled(busy)
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .background(AppTheme.forest, in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var membersCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    sectionTitle("Members (\(members.count))")
                    Spacer()
                    Button { showAddMember = true } label: { Image(systemName: "plus.circle.fill").foregroundStyle(AppTheme.forest) }
                }
                if members.isEmpty {
                    Text("No members assigned yet.").font(.system(size: 13)).foregroundStyle(AppTheme.inkSoft)
                }
                ForEach(members) { m in
                    HStack(spacing: 10) {
                        Avatar(url: m.photoUrl, name: m.name, size: 34, premiumColor: category.color)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.name ?? "").font(.system(size: 14, weight: .medium)).foregroundStyle(AppTheme.ink2)
                            if let c = (m.brandName?.isEmpty == false ? m.brandName : m.company) { Text(c ?? "").font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft) }
                        }
                        Spacer()
                        Button { Task { await remove(m) } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(AppTheme.inkSoft.opacity(0.6)) }
                    }
                }
            }
        }
    }

    private var permissionsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                sectionTitle("Feature access")
                Text("What members in this category can access, in addition to anything individually granted to them.")
                    .font(.system(size: 12.5)).foregroundStyle(AppTheme.inkSoft)
                ForEach(allFeatures) { f in
                    Toggle(isOn: Binding(
                        get: { permissions[f.key] ?? false },
                        set: { newValue in
                            permissions[f.key] = newValue
                            Task { try? await session.api.setPremiumCategoryPermission(categoryId: category.id, feature: f.key, enabled: newValue) }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(f.label).font(.system(size: 14)).foregroundStyle(AppTheme.ink2)
                            if let d = f.description { Text(d).font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft) }
                        }
                    }.tint(AppTheme.forest)
                }
            }
        }
    }

    private func save() async {
        busy = true
        try? await session.api.updatePremiumCategory(category.id, UpdateCategoryReq(
            name: name, priority: Int(priority) ?? category.priority, color: color.hexString, active: active
        ))
        onChange()
        busy = false
    }

    private func remove(_ m: PremiumCategoryMember) async {
        try? await session.api.unassignPremiumMember(memberId: m.id)
        members.removeAll { $0.id == m.id }
        onChange()
    }

    private func deleteCategory() async {
        try? await session.api.deletePremiumCategory(category.id)
        onChange()
        dismiss()
    }
}

private struct AddMemberToCategorySheet: View {
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    let categoryId: String
    var onAdded: (PremiumCategoryMember) -> Void
    @State private var query = ""
    @State private var members: [MemberLite] = []

    private var filtered: [MemberLite] {
        query.isEmpty ? members : members.filter { ($0.name ?? "").localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                FormField(placeholder: "Search members…", text: $query, icon: "magnifyingglass").padding(16)
                List(filtered) { m in
                    Button {
                        Task {
                            try? await session.api.assignPremiumMember(categoryId: categoryId, memberId: m.id)
                            onAdded(PremiumCategoryMember(id: m.id, name: m.name, slug: nil, photoUrl: m.photoUrl, company: m.company, brandName: m.brandName))
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Avatar(url: m.photoUrl, name: m.name, size: 34)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.name ?? "").font(.system(size: 14, weight: .medium)).foregroundStyle(AppTheme.ink2)
                                if let c = m.company { Text(c).font(.system(size: 11.5)).foregroundStyle(AppTheme.inkSoft) }
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Add member").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task { members = (try? await session.api.members(chapterId: session.member?.chapterId)) ?? [] }
        }
    }
}
