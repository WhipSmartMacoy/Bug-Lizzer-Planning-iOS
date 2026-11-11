import Foundation

// Rows from the household's Supabase tables. Column names match the web app exactly.

struct Member: Codable, Identifiable, Hashable {
    var userId: String
    var name: String
    var approved: Bool
    var isAdmin: Bool
    var createdAt: String?
    var id: String { userId }

    enum CodingKeys: String, CodingKey {
        case userId = "user_id", name, approved, isAdmin = "is_admin", createdAt = "created_at"
    }
}

struct Recipe: Codable, Identifiable, Hashable {
    var id: Int
    var url: String
    var title: String
    var imageUrl: String?
    var site: String?
    var ingredients: [String]
    var addedBy: String
    var addedAt: String
    var status: String

    var isPast: Bool { status == "past" }

    enum CodingKeys: String, CodingKey {
        case id, url, title, imageUrl = "image_url", site, ingredients,
             addedBy = "added_by", addedAt = "added_at", status
    }
}

struct Price: Codable, Identifiable, Hashable {
    var ingredient: String
    var item: String?
    var price: String?
    var size: String?
    var link: String?
    var source: String?
    var updatedBy: String?
    var updatedAt: String?
    var id: String { ingredient }

    /// "$4.98 / lb" -> 4.98
    var amount: Double? {
        guard let p = price else { return nil }
        let digits = p.filter { "0123456789.".contains($0) }
        return Double(digits)
    }

    enum CodingKeys: String, CodingKey {
        case ingredient, item, price, size, link, source,
             updatedBy = "updated_by", updatedAt = "updated_at"
    }
}

struct Meal: Codable, Identifiable, Hashable {
    var id: Int
    var plannedFor: String
    var recipeId: Int
    var addedBy: String
    var addedAt: String
    var cookedBy: String?
    var cookedAt: String?

    var isCooked: Bool { cookedAt != nil }

    enum CodingKeys: String, CodingKey {
        case id, plannedFor = "planned_for", recipeId = "recipe_id", addedBy = "added_by",
             addedAt = "added_at", cookedBy = "cooked_by", cookedAt = "cooked_at"
    }
}

struct Have: Codable, Hashable {
    var weekStart: String
    var ingredient: String
    var markedBy: String

    enum CodingKeys: String, CodingKey {
        case weekStart = "week_start", ingredient, markedBy = "marked_by"
    }
}

struct Activity: Codable, Identifiable, Hashable {
    var id: Int
    var userId: String?
    var action: String
    var item: String
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, userId = "user_id", action, item, createdAt = "created_at"
    }
}

/// What the import-recipe edge function returns for a pasted link.
struct ImportResult: Decodable {
    var title: String?
    var image: String?
    var site: String?
    var ingredients: [String]?
    var foundIngredients: Bool?
    var error: String?

    enum CodingKeys: String, CodingKey {
        case title, image, site, ingredients, foundIngredients = "found_ingredients", error
    }
}

/// A recipe being added, before it's saved to the box.
struct RecipeDraft {
    var url: String
    var title: String = ""
    var image: String?
    var site: String = ""
    var ingredients: [String] = []
    var status: String = "new"
    var warning: String?
}

// MARK: - Write payloads (encode nulls explicitly where the web app does)

struct NewMember: Encodable { let user_id: String; let name: String }
struct NewMeal: Encodable { let recipe_id: Int; let planned_for: String }
struct MoveMeal: Encodable { let planned_for: String }
struct NewHave: Encodable { let week_start: String; let ingredient: String }
struct StatusPatch: Encodable { let status: String }
struct ApprovePatch: Encodable { let approved: Bool }

struct CookedPatch: Encodable {
    let cookedAt: String?
    let cookedBy: String?
    enum CodingKeys: String, CodingKey { case cookedAt = "cooked_at", cookedBy = "cooked_by" }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(cookedAt, forKey: .cookedAt)   // encodes null when nil
        try c.encode(cookedBy, forKey: .cookedBy)
    }
}

struct PriceUpsert: Encodable {
    let ingredient: String
    let price: String?
    let item: String?
    let source: String
    let link: String
    let updatedBy: String
    let updatedAt: String
    enum CodingKeys: String, CodingKey {
        case ingredient, price, item, source, link, updatedBy = "updated_by", updatedAt = "updated_at"
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ingredient, forKey: .ingredient)
        try c.encode(price, forKey: .price)
        try c.encode(item, forKey: .item)
        try c.encode(source, forKey: .source)
        try c.encode(link, forKey: .link)
        try c.encode(updatedBy, forKey: .updatedBy)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

struct NewRecipe: Encodable {
    let url: String
    let title: String
    let imageUrl: String?
    let site: String?
    let ingredients: [String]
    let status: String
    enum CodingKeys: String, CodingKey {
        case url, title, imageUrl = "image_url", site, ingredients, status
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(url, forKey: .url)
        try c.encode(title, forKey: .title)
        try c.encode(imageUrl, forKey: .imageUrl)
        try c.encode(site, forKey: .site)
        try c.encode(ingredients, forKey: .ingredients)
        try c.encode(status, forKey: .status)
    }
}
