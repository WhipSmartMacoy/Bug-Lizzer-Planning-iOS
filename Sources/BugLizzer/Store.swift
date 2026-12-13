import Foundation
import Observation
import Supabase
import SwiftUI

enum Phase: Equatable {
    case loading
    case signedOut
    case needsName(email: String)
    case waiting(name: String)
    case ready
}

/// All household data and every read/write the app does. Mirrors the web app's `DB` object.
@MainActor
@Observable
final class Store {
    let client = SupabaseClient(supabaseURL: Config.url, supabaseKey: Config.key)

    var phase: Phase = .loading
    var me: Member?
    var recipes: [Recipe] = []
    var prices: [String: Price] = [:]
    var meals: [Meal] = []
    var have: [Have] = []
    var members: [Member] = []
    var activity: [Activity] = []

    /// Monday of the week being looked at (shared by Plan and Shop).
    var week: String = Dates.monday(of: Dates.today)
    var toast: String?

    /// "What's in the fridge" picks for Use it up. Kept on this phone only, like the web app.
    private(set) var fridge: [String] = UserDefaults.standard.stringArray(forKey: "blp.fridge") ?? []
    func toggleFridge(_ i: String) {
        if fridge.contains(i) { fridge.removeAll { $0 == i } } else { fridge.append(i) }
        UserDefaults.standard.set(fridge, forKey: "blp.fridge")
    }
    func clearFridge() {
        fridge = []
        UserDefaults.standard.set(fridge, forKey: "blp.fridge")
    }

    private let decoder = JSONDecoder()
    private var loading = false

    // MARK: - Sign-in

    func start() async {
        let session: Session
        do { session = try await client.auth.session }
        catch { phase = .signedOut; return }

        let uid = session.user.id.uuidString.lowercased()
        do {
            let res = try await client.from("members").select().eq("user_id", value: uid).execute()
            let rows = try decoder.decode([Member].self, from: res.data)
            guard let m = rows.first else {
                phase = .needsName(email: session.user.email ?? "")
                return
            }
            me = m
            if !m.approved { phase = .waiting(name: m.name); return }
            phase = .ready
            await load()
        } catch {
            show("Couldn't reach the household: \(error.localizedDescription)")
            if phase == .loading { phase = .signedOut }
        }
    }

    func sendCode(to email: String) async -> Bool {
        do {
            try await client.auth.signInWithOTP(email: email)
            return true
        } catch {
            show(error.localizedDescription)
            return false
        }
    }

    func verify(email: String, code: String) async {
        do {
            _ = try await client.auth.verifyOTP(email: email, token: code, type: .email)
            await start()
        } catch {
            show("That code didn't work: \(error.localizedDescription)")
        }
    }

    func join(name: String) async {
        do {
            let user = try await client.auth.session.user
            try await client.from("members")
                .insert(NewMember(user_id: user.id.uuidString.lowercased(), name: name))
                .execute()
            await start()
        } catch {
            show(error.localizedDescription)
        }
    }

    func signOut() async {
        try? await client.auth.signOut()
        me = nil
        recipes = []; meals = []; have = []; members = []; activity = []; prices = [:]
        phase = .signedOut
    }

    // MARK: - Loading

    private func rows<T: Decodable>(_ builder: PostgrestBuilder, as type: T.Type) async throws -> [T] {
        let res = try await builder.execute()
        return try decoder.decode([T].self, from: res.data)
    }

    func load() async {
        if loading { return }
        loading = true
        defer { loading = false }
        do {
            async let r = rows(client.from("recipes").select().order("added_at", ascending: false), as: Recipe.self)
            async let p = rows(client.from("prices").select(), as: Price.self)
            async let m = rows(client.from("meal_plan").select().order("planned_for").order("added_at"), as: Meal.self)
            async let h = rows(client.from("week_have").select(), as: Have.self)
            async let mem = rows(client.from("members").select().order("created_at"), as: Member.self)
            async let act = rows(client.from("activity").select().order("created_at", ascending: false).limit(150), as: Activity.self)

            recipes = try await r
            let priceRows = try await p
            prices = Dictionary(priceRows.map { ($0.ingredient, $0) }, uniquingKeysWith: { a, _ in a })
            meals = try await m
            have = try await h
            members = try await mem
            activity = try await act
            if let id = me?.userId, let fresh = members.first(where: { $0.userId == id }) { me = fresh }
        } catch {
            show("Couldn't load: \(error.localizedDescription)")
        }
    }

    /// Runs a write, reports any error, then reloads. Returns true on success.
    @discardableResult
    // Builders that encode a body (insert/update/upsert) can throw, so they're passed as a throwing closure.
    private func run(_ builder: @autoclosure () throws -> PostgrestBuilder) async -> Bool {
        do {
            _ = try await builder().execute()
            await load()
            return true
        } catch {
            show("Could not save: \(error.localizedDescription)")
            await load()
            return false
        }
    }

    // MARK: - Writes

    func plan(_ recipeId: Int, on day: String) async {
        if await run(try client.from("meal_plan").insert(NewMeal(recipe_id: recipeId, planned_for: day))) {
            show("Planned for \(Dates.longName(day))")
        }
    }
    func unplan(_ meal: Meal) async { _ = await run(try client.from("meal_plan").delete().eq("id", value: meal.id)) }
    func move(_ meal: Meal, to day: String) async {
        _ = await run(try client.from("meal_plan").update(MoveMeal(planned_for: day)).eq("id", value: meal.id))
    }
    func setCooked(_ mealId: Int, _ cooked: Bool) async {
        let patch = cooked ? CookedPatch(cookedAt: Dates.nowStamp(), cookedBy: me?.userId)
                           : CookedPatch(cookedAt: nil, cookedBy: nil)
        _ = await run(try client.from("meal_plan").update(patch).eq("id", value: mealId))
    }
    func madeToday(_ recipe: Recipe) async {
        let today = Dates.today
        if let m = meals.first(where: { $0.recipeId == recipe.id && $0.plannedFor == today && !$0.isCooked }) {
            await setCooked(m.id, true)
        } else {
            do {
                let res = try await client.from("meal_plan")
                    .insert(NewMeal(recipe_id: recipe.id, planned_for: today))
                    .select().single().execute()
                let meal = try decoder.decode(Meal.self, from: res.data)
                await setCooked(meal.id, true)
            } catch {
                show(error.localizedDescription); return
            }
        }
        show("Logged as cooked today")
    }
    func setHave(_ ingredient: String, _ value: Bool) async {
        if value {
            _ = await run(try client.from("week_have").insert(NewHave(week_start: week, ingredient: ingredient)))
        } else {
            _ = await run(try client.from("week_have").delete().eq("week_start", value: week).eq("ingredient", value: ingredient))
        }
    }
    func setPrice(_ ingredient: String, price: String, item: String) async {
        var p = price.trimmingCharacters(in: .whitespaces)
        if !p.isEmpty && !p.hasPrefix("$") { p = "$" + p }
        let i = item.trimmingCharacters(in: .whitespaces)
        _ = await run(try client.from("prices").upsert(PriceUpsert(
            ingredient: ingredient, price: p.isEmpty ? nil : p, item: i.isEmpty ? nil : i,
            source: "Household", link: Config.fairway(ingredient).absoluteString,
            updatedBy: me?.userId ?? "", updatedAt: Dates.nowStamp())))
    }
    func readRecipe(url: String) async -> RecipeDraft {
        let host = URL(string: url)?.host?.replacingOccurrences(of: "www.", with: "") ?? ""
        var d = RecipeDraft(url: url, site: host)
        do {
            let r: ImportResult = try await client.functions.invoke(
                "import-recipe", options: FunctionInvokeOptions(body: ["url": url]), decoder: decoder)
            d.title = r.title ?? ""
            d.image = r.image
            d.site = r.site ?? host
            d.ingredients = r.ingredients ?? []
            if let e = r.error { d.warning = e }
            else if r.foundIngredients != true { d.warning = "No ingredient list found on that page (it may need a sign-in)." }
        } catch {
            d.warning = "Couldn't read that page."
        }
        return d
    }
    func save(_ d: RecipeDraft) async -> Bool {
        let ok = await run(try client.from("recipes").insert(NewRecipe(
            url: d.url, title: d.title, imageUrl: d.image, site: d.site.isEmpty ? nil : d.site,
            ingredients: d.ingredients, status: d.status)))
        if ok { show(d.status == "past" ? "Added as a past recipe" : "Added as a new recipe") }
        return ok
    }
    func setStatus(_ recipe: Recipe, _ status: String) async {
        if await run(try client.from("recipes").update(StatusPatch(status: status)).eq("id", value: recipe.id)) {
            show(status == "past" ? "Moved to past recipes" : "Moved to new recipes")
        }
    }
    func delete(_ recipe: Recipe) async {
        if await run(try client.from("recipes").delete().eq("id", value: recipe.id)) { show("Removed") }
    }
    func approve(_ m: Member) async {
        if await run(try client.from("members").update(ApprovePatch(approved: true)).eq("user_id", value: m.userId)) {
            show("Approved")
        }
    }
    func remove(_ m: Member) async { _ = await run(try client.from("members").delete().eq("user_id", value: m.userId)) }

    // MARK: - Lookups & counting (only meals put on the calendar count)

    func recipe(_ id: Int) -> Recipe? { recipes.first { $0.id == id } }
    func name(of uid: String?) -> String { members.first { $0.userId == uid }?.name ?? "Someone" }
    func color(of uid: String?) -> Color {
        let i = members.firstIndex { $0.userId == uid } ?? 0
        return Palette.avatars[i % Palette.avatars.count]
    }
    func timesPlanned(_ id: Int) -> Int { meals.filter { $0.recipeId == id }.count }
    func lastCooked(_ id: Int) -> Meal? {
        meals.filter { $0.recipeId == id && $0.isCooked }.max { ($0.cookedAt ?? "") < ($1.cookedAt ?? "") }
    }
    var weekDays: [String] { Dates.days(from: week) }
    var weekMeals: [Meal] {
        let end = Dates.add(week, 6)
        return meals.filter { $0.plannedFor >= week && $0.plannedFor <= end }
    }
    func meals(on day: String) -> [Meal] { meals.filter { $0.plannedFor == day } }
    func haveIt(_ ingredient: String) -> Have? { have.first { $0.weekStart == week && $0.ingredient == ingredient } }
    var allIngredients: [String] { Array(Set(recipes.flatMap { $0.ingredients })).sorted() }

    /// ingredient -> (times planned, times cooked)
    var usage: [String: (planned: Int, cooked: Int)] {
        var u: [String: (planned: Int, cooked: Int)] = [:]
        for m in meals {
            guard let r = recipe(m.recipeId) else { continue }
            for i in r.ingredients {
                var v = u[i] ?? (0, 0)
                v.planned += 1
                if m.isCooked { v.cooked += 1 }
                u[i] = v
            }
        }
        return u
    }

    // MARK: - Toast

    func show(_ text: String) {
        toast = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self.toast == text { self.toast = nil }
        }
    }
}
