import SwiftUI

struct HouseholdView: View {
    @Environment(Store.self) private var store
    @State private var removing: Member?

    var body: some View {
        NavigationStack {
            List {
                if let me = store.me {
                    Section {
                        HStack(spacing: 12) {
                            Avatar(userId: me.userId, size: 40)
                            VStack(alignment: .leading) {
                                Text(me.name).font(.headline)
                                Text(me.isAdmin ? "Admin" : "Member").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Sign out") { Task { await store.signOut() } }
                                .buttonStyle(.bordered)
                        }
                    }
                }

                Section("Household") {
                    ForEach(store.members) { m in memberRow(m) }
                }

                Section("Who cooked") {
                    ForEach(store.members.filter { $0.approved }
                        .sorted { cooked(by: $0) > cooked(by: $1) }) { m in
                        HStack {
                            Avatar(userId: m.userId, size: 24)
                            Text(m.name)
                            Spacer()
                            Text("\(store.recipes.filter { $0.addedBy == m.userId }.count) added · \(store.meals.filter { $0.addedBy == m.userId }.count) planned · \(cooked(by: m)) cooked")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Who did what") {
                    if store.activity.isEmpty {
                        Text("Nothing yet. Add a recipe or plan a meal.").foregroundStyle(.secondary)
                    }
                    ForEach(store.activity) { a in
                        HStack(alignment: .top, spacing: 10) {
                            Avatar(userId: a.userId, size: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                let item = (a.action.contains("home") || a.action.contains("buy")) ? a.item.capitalizedFirst : a.item
                                Text("**\(store.name(of: a.userId))** \(a.action) **\(item)**")
                                    .font(.subheadline)
                                Text(Dates.ago(a.createdAt)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Household")
            .refreshable { await store.load() }
            .confirmationDialog("Remove \(removing?.name ?? "")?", isPresented: Binding(
                get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button("Remove from the household", role: .destructive) {
                    if let m = removing { Task { await store.remove(m) } }
                    removing = nil
                }
            }
        }
    }

    func cooked(by m: Member) -> Int { store.meals.filter { $0.cookedBy == m.userId }.count }

    @ViewBuilder func memberRow(_ m: Member) -> some View {
        let isMe = m.userId == store.me?.userId
        let admin = store.me?.isAdmin == true
        HStack(spacing: 10) {
            Avatar(userId: m.userId)
            Text(m.name)
            if m.isAdmin { Tag(text: "admin") }
            if isMe { Tag(text: "you", color: Palette.green) }
            Spacer()
            if !m.approved {
                if admin {
                    Button("Approve") { Task { await store.approve(m) } }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                } else {
                    Text("waiting for approval").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .swipeActions {
            if admin && !isMe {
                Button("Remove", role: .destructive) { removing = m }
            }
        }
    }
}
