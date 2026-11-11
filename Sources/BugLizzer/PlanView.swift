import SwiftUI

/// "‹ Nov 10 – Nov 16 ›  This week" — shared by Plan and Shop.
struct WeekPicker: View {
    @Environment(Store.self) private var store

    var body: some View {
        HStack {
            Button { store.week = Dates.add(store.week, -7) } label: { Image(systemName: "chevron.left") }
            Spacer()
            VStack(spacing: 2) {
                Text("\(Dates.short(store.week)) – \(Dates.short(Dates.add(store.week, 6)))").font(.headline)
                if store.week != Dates.monday(of: Dates.today) {
                    Button("Back to this week") { store.week = Dates.monday(of: Dates.today) }.font(.caption)
                } else {
                    Text("This week").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { store.week = Dates.add(store.week, 7) } label: { Image(systemName: "chevron.right") }
        }
        .buttonStyle(.borderless)
        .padding(.vertical, 4)
    }
}

struct PlanView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            List {
                Section { WeekPicker() }
                if store.recipes.isEmpty {
                    Section {
                        Text("The recipe box is empty. Add a recipe from its link under **Recipes**, then put it on a day.")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(store.weekDays, id: \.self) { day in
                    DaySection(day: day)
                }
            }
            .navigationTitle("Plan")
            .refreshable { await store.load() }
        }
    }
}

struct DaySection: View {
    @Environment(Store.self) private var store
    let day: String

    var isToday: Bool { day == Dates.today }

    var body: some View {
        Section {
            ForEach(store.meals(on: day)) { meal in
                if let r = store.recipe(meal.recipeId) {
                    MealRow(meal: meal, recipe: r)
                }
            }
            if !store.recipes.isEmpty {
                Menu {
                    ForEach(sortedRecipes) { r in
                        Button(r.title) { Task { await store.plan(r.id, on: day) } }
                    }
                } label: {
                    Label("Add a recipe", systemImage: "plus")
                        .font(.subheadline)
                }
            }
        } header: {
            HStack {
                Text(Dates.longName(day)).fontWeight(isToday ? .bold : .regular)
                Text(Dates.short(day))
                if isToday { Tag(text: "Today", color: Palette.green) }
            }
            .foregroundStyle(day < Dates.today ? Color.secondary : Color.primary)
        }
    }

    /// Most-planned first, like the web app.
    var sortedRecipes: [Recipe] {
        store.recipes.sorted {
            let a = store.timesPlanned($0.id), b = store.timesPlanned($1.id)
            return a != b ? a > b : $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }
}

struct MealRow: View {
    @Environment(Store.self) private var store
    let meal: Meal
    let recipe: Recipe

    var body: some View {
        HStack(spacing: 12) {
            RecipeThumb(url: recipe.imageUrl, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                if let u = URL(string: recipe.url) {
                    Link(recipe.title, destination: u)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .strikethrough(meal.isCooked, color: .secondary)
                } else {
                    Text(recipe.title)
                }
                Text("added by \(store.name(of: meal.addedBy))")
                    .font(.caption).foregroundStyle(.secondary)
                if meal.isCooked {
                    Label("Cooked by \(store.name(of: meal.cookedBy))", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(Palette.green)
                }
            }
            Spacer(minLength: 0)
            Menu {
                Button(meal.isCooked ? "Undo cooked" : "Cooked ✓") {
                    Task { await store.setCooked(meal.id, !meal.isCooked) }
                }
                Menu("Move to…") {
                    ForEach(store.weekDays.filter { $0 != meal.plannedFor }, id: \.self) { d in
                        Button("\(Dates.longName(d)) \(Dates.short(d))") { Task { await store.move(meal, to: d) } }
                    }
                }
                Button("Remove from this day", role: .destructive) { Task { await store.unplan(meal) } }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3)
            }
        }
        .swipeActions(edge: .leading) {
            Button { Task { await store.setCooked(meal.id, !meal.isCooked) } } label: {
                Label(meal.isCooked ? "Undo" : "Cooked", systemImage: meal.isCooked ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(Palette.green)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { Task { await store.unplan(meal) } } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }
}
