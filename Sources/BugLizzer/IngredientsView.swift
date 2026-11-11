import SwiftUI

struct IngredientsView: View {
    @State private var mode = "use"

    var body: some View {
        NavigationStack {
            Group {
                switch mode {
                case "fridge": UseItUpList()
                case "discover": DiscoverList()
                default: UsageList()
                }
            }
            .navigationTitle("Ingredients")
            .navigationDestination(for: Int.self) { id in RecipeDetail(recipeId: id) }
            .safeAreaInset(edge: .top) {
                Picker("View", selection: $mode) {
                    Text("Most used").tag("use")
                    Text("Use it up").tag("fridge")
                    Text("Discover").tag("discover")
                }
                .pickerStyle(.segmented)
                .padding(.horizontal).padding(.bottom, 6)
                .background(.bar)
            }
        }
    }
}

/// What we use most (only planned/cooked meals count), with prices.
struct UsageList: View {
    @Environment(Store.self) private var store
    @State private var search = ""
    @State private var needPriceOnly = false
    @State private var editing: IngredientRef?

    var body: some View {
        let u = store.usage
        let q = search.lowercased()
        let rows = store.allIngredients
            .filter { (q.isEmpty || $0.contains(q)) && (!needPriceOnly || store.prices[$0]?.price == nil) }
            .sorted {
                let a = u[$0] ?? (0, 0), b = u[$1] ?? (0, 0)
                if a.planned != b.planned { return a.planned > b.planned }
                if a.cooked != b.cooked { return a.cooked > b.cooked }
                return $0 < $1
            }
        let maxPlanned = max(1, rows.map { u[$0]?.planned ?? 0 }.max() ?? 1)

        List {
            Toggle("Only ones that need a price", isOn: $needPriceOnly)
            if rows.isEmpty {
                Text(store.recipes.isEmpty ? "Add recipes to the box and their ingredients show up here." : "Nothing matches.")
                    .foregroundStyle(.secondary)
            }
            ForEach(rows, id: \.self) { i in
                let v = u[i] ?? (0, 0)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(i.capitalizedFirst)
                            if Config.staples.contains(i) { Tag(text: "staple") }
                        }
                        GeometryReader { g in
                            Capsule().fill(Palette.green.opacity(v.planned > 0 ? 0.8 : 0.12))
                                .frame(width: max(6, g.size.width * CGFloat(v.planned) / CGFloat(maxPlanned)))
                        }
                        .frame(height: 5)
                        Text("Planned \(v.planned) · cooked \(v.cooked)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    PriceLabel(ingredient: i) { editing = IngredientRef(id: i) }
                }
            }
        }
        .searchable(text: $search, prompt: "Ingredient")
        .refreshable { await store.load() }
        .sheet(item: $editing) { ref in PriceEditor(ingredient: ref.id) }
    }
}

/// Pick what's in the fridge; see recipes in the box that use it.
struct UseItUpList: View {
    @Environment(Store.self) private var store
    @State private var search = ""

    var body: some View {
        let q = search.lowercased()
        let ings = store.allIngredients.filter { !Config.staples.contains($0) && (q.isEmpty || $0.contains(q)) }
        let fridge = Set(store.fridge)
        let scored = Array(Scored.rank(store.recipes.compactMap { r -> Scored? in
            let hit = r.ingredients.filter { fridge.contains($0) }.count
            let buy = r.ingredients.filter { !fridge.contains($0) && !Config.staples.contains($0) }
            return hit > 0 ? Scored(recipe: r, count: hit, other: buy) : nil
        }).prefix(24))

        List {
            Section {
                if ings.isEmpty {
                    Text("Ingredients show up here once there are recipes in the box.").foregroundStyle(.secondary)
                }
                FlowChips(items: ings, selected: fridge) { store.toggleFridge($0) }
                if !store.fridge.isEmpty {
                    Button("Clear", role: .destructive) { store.clearFridge() }
                }
            } header: {
                Text("What's in the fridge?")
            } footer: {
                Text("Your picks stay on this phone.")
            }
            Section("Recipes that use it") {
                if store.fridge.isEmpty {
                    Text("Pick a few ingredients to see what to cook.").foregroundStyle(.secondary)
                } else if scored.isEmpty {
                    Text("No recipes in the box use those.").foregroundStyle(.secondary)
                }
                ForEach(scored) { item in
                    NavigationLink(value: item.recipe.id) {
                        RecipeRow(recipe: item.recipe,
                                  note: "Uses \(item.count) of yours · " + (item.other.isEmpty ? "nothing else to buy" : "still need: " + item.other.joined(separator: ", ")))
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Ingredient")
    }
}

/// New recipes in the box that reuse what the household already buys.
struct DiscoverList: View {
    @Environment(Store.self) private var store

    var body: some View {
        let u = store.usage
        let top = Set(u.keys.filter { !Config.staples.contains($0) }
            .sorted { u[$0]!.planned > u[$1]!.planned }
            .prefix(25))
        let list = store.recipes
            .filter { !$0.isPast && store.timesPlanned($0.id) == 0 }
            .compactMap { r -> Scored? in
                let shared = r.ingredients.filter { top.contains($0) }.count
                let extra = r.ingredients.filter { u[$0] == nil && !Config.staples.contains($0) }
                return shared > 0 ? Scored(recipe: r, count: shared, other: extra) : nil
            }
        let ranked = Scored.rank(list)

        List {
            if top.isEmpty {
                Text("Plan a few meals first. Then this shows recipes in the box that reuse what you already buy.")
                    .foregroundStyle(.secondary)
            } else if ranked.isEmpty {
                Text("Every new recipe in the box has been planned. Add more!").foregroundStyle(.secondary)
            }
            ForEach(ranked) { item in
                NavigationLink(value: item.recipe.id) {
                    RecipeRow(recipe: item.recipe,
                              note: "Shares \(item.count) ingredients with your plans" + (item.other.isEmpty ? "" : " · new to buy: " + item.other.joined(separator: ", ")))
                }
            }
        }
        .refreshable { await store.load() }
    }
}

/// Wrapping row of tappable ingredient chips.
struct FlowChips: View {
    let items: [String]
    let selected: Set<String>
    let tap: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { i in
                let on = selected.contains(i)
                Button { tap(i) } label: {
                    Text(i)
                        .font(.subheadline)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(on ? Palette.green : Color.secondary.opacity(0.12)))
                        .foregroundStyle(on ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}

/// A recipe with how many ingredients matched and which others it needs.
struct Scored: Identifiable {
    let recipe: Recipe
    let count: Int
    let other: [String]
    var id: Int { recipe.id }

    static func rank(_ list: [Scored]) -> [Scored] {
        list.sorted { a, b in a.count != b.count ? a.count > b.count : a.other.count < b.other.count }
    }
}
