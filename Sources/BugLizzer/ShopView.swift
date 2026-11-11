import SwiftUI

struct ShopView: View {
    @Environment(Store.self) private var store
    @AppStorage("blp.hideStaples") private var hideStaples = true
    @AppStorage("blp.hideCooked") private var hideCooked = false
    @State private var editing: IngredientRef?

    struct Need { var first: String; var uses: [Meal] }

    var needs: [String: Need] {
        var need: [String: Need] = [:]
        let meals = store.weekMeals
            .filter { store.recipe($0.recipeId) != nil && !(hideCooked && $0.isCooked) }
            .sorted { $0.plannedFor < $1.plannedFor }
        for m in meals {
            for i in store.recipe(m.recipeId)!.ingredients {
                if hideStaples && Config.staples.contains(i) { continue }
                need[i, default: Need(first: m.plannedFor, uses: [])].uses.append(m)
            }
        }
        return need
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    WeekPicker()
                    Toggle("Hide staples (oil, spices…)", isOn: $hideStaples)
                    Toggle("Hide meals already cooked", isOn: $hideCooked)
                }
                content
            }
            .navigationTitle("Shop")
            .refreshable { await store.load() }
            .sheet(item: $editing) { ref in PriceEditor(ingredient: ref.id) }
        }
    }

    @ViewBuilder var content: some View {
        let need = needs
        if store.recipes.isEmpty {
            Section { Text("The recipe box is empty. Add a recipe under **Recipes**, then put it on a day.").foregroundStyle(.secondary) }
        } else if need.isEmpty {
            Section { Text("Put recipes on days under **Plan** and this week's shopping list fills in here.").foregroundStyle(.secondary) }
        } else {
            let all = Array(need.keys)
            let left = all.filter { store.haveIt($0) == nil }
            let known = left.compactMap { store.prices[$0]?.amount }
            let unknown = left.count - known.count
            let total = known.reduce(0, +).formatted(.currency(code: "USD"))
            let extra = unknown > 0 ? " + \(unknown) item\(unknown > 1 ? "s" : "") without a price" : ""
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(left.count) to buy · \(all.count - left.count) already at home")
                    Text("About **\(total)**\(extra)")
                }
                .font(.subheadline)
            }
            let byDay = Dictionary(grouping: all) { need[$0]!.first }
            ForEach(byDay.keys.sorted(), id: \.self) { day in
                Section("Needed by \(Dates.longName(day)) \(Dates.short(day))\(day < Dates.today ? " (past)" : "")") {
                    let items = byDay[day]!.sorted {
                        let a = need[$0]!.uses.count, b = need[$1]!.uses.count
                        return a != b ? a > b : $0 < $1
                    }
                    ForEach(items, id: \.self) { i in
                        ShopRow(ingredient: i, uses: need[i]!.uses) { editing = IngredientRef(id: i) }
                    }
                }
            }
        }
    }
}

struct ShopRow: View {
    @Environment(Store.self) private var store
    let ingredient: String
    let uses: [Meal]
    let editPrice: () -> Void

    var body: some View {
        let h = store.haveIt(ingredient)
        HStack(alignment: .top, spacing: 12) {
            Button {
                Task { await store.setHave(ingredient, h == nil) }
            } label: {
                Image(systemName: h != nil ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(h != nil ? Palette.green : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(h != nil ? "Have it" : "Need to buy")

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(ingredient.capitalizedFirst)
                        .strikethrough(h != nil, color: .secondary)
                        .foregroundStyle(h != nil ? Color.secondary : Color.primary)
                    if uses.count > 1 { Tag(text: "\(uses.count) meals", color: .orange) }
                }
                if let h { Text("\(store.name(of: h.markedBy)) has it").font(.caption).foregroundStyle(.secondary) }
                Text(uses.map { "\(Dates.dayName($0.plannedFor)) · \(store.recipe($0.recipeId)?.title ?? "")" }.joined(separator: "\n"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            PriceLabel(ingredient: ingredient, edit: editPrice)
        }
    }
}

/// Price, or "Needs price", with tap-to-edit.
struct PriceLabel: View {
    @Environment(Store.self) private var store
    let ingredient: String
    let edit: () -> Void

    var body: some View {
        Button(action: edit) {
            if let p = store.prices[ingredient], let price = p.price {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(price).font(.subheadline.weight(.medium))
                    if let item = p.item { Text(item).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
            } else {
                Text("Needs price").font(.caption).foregroundStyle(.orange)
            }
        }
        .buttonStyle(.borderless)
        .frame(maxWidth: 120, alignment: .trailing)
    }
}

struct PriceEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let ingredient: String
    @State private var price = ""
    @State private var item = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("$0.00", text: $price).keyboardType(.decimalPad)
                    TextField("What you bought (optional)", text: $item)
                } footer: {
                    if let p = store.prices[ingredient], p.source == "Household", let by = p.updatedBy {
                        Text("Last set by \(store.name(of: by))")
                    }
                }
                Section {
                    Link(destination: Config.fairway(store.prices[ingredient]?.item ?? ingredient)) {
                        Label("Look it up on Fairway", systemImage: "safari")
                    }
                    if let s = store.prices[ingredient]?.link, let u = URL(string: s) {
                        Link(destination: u) { Label("Open the saved product page", systemImage: "link") }
                    }
                }
            }
            .navigationTitle(ingredient.capitalizedFirst)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await store.setPrice(ingredient, price: price, item: item)
                            dismiss()
                        }
                    }
                }
            }
            .onAppear {
                price = store.prices[ingredient]?.price ?? ""
                item = store.prices[ingredient]?.item ?? ""
            }
        }
        .presentationDetents([.medium])
    }
}
