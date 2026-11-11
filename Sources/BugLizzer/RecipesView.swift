import SwiftUI

struct RecipesView: View {
    @Environment(Store.self) private var store
    @State private var search = ""
    @State private var filter = "all"
    @State private var sort = "added"
    @State private var adding = false

    var list: [Recipe] {
        let q = search.lowercased()
        var l = store.recipes.filter {
            q.isEmpty || $0.title.lowercased().contains(q) || $0.ingredients.contains { $0.contains(q) }
        }
        switch filter {
        case "new": l = l.filter { !$0.isPast }
        case "past": l = l.filter { $0.isPast }
        case "planned": l = l.filter { store.timesPlanned($0.id) > 0 }
        default: break
        }
        switch sort {
        case "made":
            l.sort {
                let a = store.timesPlanned($0.id), b = store.timesPlanned($1.id)
                return a != b ? a > b : $0.title < $1.title
            }
        case "name": l.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        default: break // newest first, as loaded
        }
        return l
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Show", selection: $filter) {
                        Text("All").tag("all")
                        Text("New").tag("new")
                        Text("Past").tag("past")
                        Text("Planned").tag("planned")
                    }
                    .pickerStyle(.segmented)
                }
                if list.isEmpty {
                    Text(store.recipes.isEmpty
                         ? "The recipe box is empty. Tap + and paste a recipe link to add the first one."
                         : "No matches.")
                        .foregroundStyle(.secondary)
                }
                ForEach(list) { r in
                    NavigationLink(value: r.id) { RecipeRow(recipe: r) }
                }
            }
            .navigationTitle("Recipe box")
            .searchable(text: $search, prompt: "Recipe or ingredient")
            .refreshable { await store.load() }
            .navigationDestination(for: Int.self) { id in RecipeDetail(recipeId: id) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort", selection: $sort) {
                            Text("Newest first").tag("added")
                            Text("Most planned").tag("made")
                            Text("A–Z").tag("name")
                        }
                    } label: { Image(systemName: "arrow.up.arrow.down") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $adding) { AddRecipeSheet() }
        }
    }
}

struct RecipeRow: View {
    @Environment(Store.self) private var store
    let recipe: Recipe
    var note: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            RecipeThumb(url: recipe.imageUrl)
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title).font(.body.weight(.medium)).lineLimit(2)
                Text([recipe.site, "added by \(store.name(of: recipe.addedBy))"].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 6) {
                    if recipe.isPast { Tag(text: "Past", color: .secondary) }
                    else { Tag(text: "New · to try", color: Palette.green) }
                    let n = store.timesPlanned(recipe.id)
                    if n > 0 { Tag(text: "Planned \(n)×", color: .blue) }
                }
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 2)
    }
}

struct RecipeDetail: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let recipeId: Int
    @State private var confirmDelete = false

    var body: some View {
        if let r = store.recipe(recipeId) {
            List {
                if let s = r.imageUrl, let u = URL(string: s) {
                    AsyncImage(url: u) { phase in
                        if let img = phase.image { img.resizable().scaledToFill() }
                        else { Color.secondary.opacity(0.1) }
                    }
                    .frame(height: 220)
                    .clipped()
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    Text(r.title).font(.title2.bold())
                    if let u = URL(string: r.url) {
                        Link(destination: u) { Label("Open the recipe on \(r.site ?? "the website")", systemImage: "safari") }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Added by \(store.name(of: r.addedBy))")
                        if let lc = store.lastCooked(r.id), let at = lc.cookedAt {
                            Text("Last cooked \(Dates.short(at)) by \(store.name(of: lc.cookedBy))")
                        }
                        Text("Planned \(store.timesPlanned(r.id)) time\(store.timesPlanned(r.id) == 1 ? "" : "s")")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Menu {
                        ForEach(store.weekDays, id: \.self) { d in
                            Button("\(Dates.longName(d)) \(Dates.short(d))") { Task { await store.plan(r.id, on: d) } }
                        }
                    } label: { Label("Plan for a day this week", systemImage: "calendar.badge.plus") }
                    Button { Task { await store.madeToday(r) } } label: {
                        Label("Made it today", systemImage: "checkmark.circle")
                    }
                    Button { Task { await store.setStatus(r, r.isPast ? "new" : "past") } } label: {
                        Label(r.isPast ? "Mark as new (not cooked yet)" : "Mark as past (cooked before)",
                              systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                Section("Ingredients") {
                    if r.ingredients.isEmpty { Text("No ingredients listed").italic().foregroundStyle(.secondary) }
                    ForEach(r.ingredients, id: \.self) { i in
                        HStack {
                            Text(i.capitalizedFirst)
                                .fontWeight(store.fridge.contains(i) ? .semibold : .regular)
                            if Config.staples.contains(i) { Tag(text: "staple") }
                            Spacer()
                            if let p = store.prices[i]?.price { Text(p).foregroundStyle(.secondary) }
                        }
                    }
                }
                Section {
                    Button("Remove from the recipe box", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Remove \(r.title)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    Task { await store.delete(r); dismiss() }
                }
            } message: {
                Text("It also comes off any days it's planned for.")
            }
        } else {
            Text("This recipe was removed.").foregroundStyle(.secondary)
        }
    }
}

struct AddRecipeSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var status = "new"
    @State private var draft: RecipeDraft?
    @State private var reading = false
    @State private var newIngredient = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kind", selection: $status) {
                        Text("New recipe").tag("new")
                        Text("Past recipe").tag("past")
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(status == "past" ? "A recipe the household has cooked before." : "A recipe you haven't cooked yet. Cooking it moves it to Past.")
                }
                Section {
                    HStack {
                        TextField("Paste a recipe link", text: $url)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        PasteButton(payloadType: String.self) { items in
                            if let s = items.first { url = s.trimmingCharacters(in: .whitespacesAndNewlines) }
                        }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.capsule)
                    }
                    Button {
                        read()
                    } label: {
                        if reading { ProgressView() } else { Text(draft == nil ? "Read recipe" : "Read again") }
                    }
                    .disabled(reading || URL(string: url)?.scheme?.hasPrefix("http") != true)
                } footer: {
                    Text("NYT Cooking, Serious Eats, or any recipe page. Only the title, photo and ingredient names are kept; the recipe itself stays on its website.")
                }

                if let d = draft { preview(d) }
            }
            .navigationTitle("Add a recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(draft == nil || draft?.title.trimmingCharacters(in: .whitespaces).isEmpty == true)
                }
            }
        }
    }

    @ViewBuilder func preview(_ d: RecipeDraft) -> some View {
        if let w = d.warning {
            Section { Text("\(w) Fill in the details below to add it anyway.").foregroundStyle(.orange) }
        }
        Section("Title") {
            HStack(spacing: 12) {
                RecipeThumb(url: d.image)
                TextField("Title", text: Binding(get: { draft?.title ?? "" }, set: { draft?.title = $0 }), axis: .vertical)
            }
            Text("From \(d.site)").font(.caption).foregroundStyle(.secondary)
        }
        Section {
            ForEach(d.ingredients, id: \.self) { i in Text(i) }
                .onDelete { idx in draft?.ingredients.remove(atOffsets: idx) }
            HStack {
                TextField("Add one that was missed, e.g. leeks", text: $newIngredient)
                    .textInputAutocapitalization(.never)
                    .onSubmit(addIngredient)
                Button("Add", action: addIngredient).disabled(newIngredient.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Ingredients")
        } footer: {
            Text("Names only. Swipe left to drop one.")
        }
    }

    func read() {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let dup = store.recipes.first(where: { $0.url == u }) {
            store.show("Already in the box: \(dup.title)")
            return
        }
        reading = true
        Task {
            draft = await store.readRecipe(url: u)
            reading = false
        }
    }

    func addIngredient() {
        let parts = newIngredient.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for p in parts where draft?.ingredients.contains(p) == false { draft?.ingredients.append(p) }
        draft?.ingredients.sort()
        newIngredient = ""
    }

    func save() {
        guard var d = draft else { return }
        d.title = d.title.trimmingCharacters(in: .whitespacesAndNewlines)
        d.status = status
        Task {
            if await store.save(d) { dismiss() }
        }
    }
}
