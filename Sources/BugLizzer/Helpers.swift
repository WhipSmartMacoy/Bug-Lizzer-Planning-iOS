import Foundation
import SwiftUI

enum Config {
    // Same Supabase project as the web app. Both values are designed to be public;
    // row-level security in the database is what keeps household data private.
    static let url = URL(string: "https://ndbanzpiwhaqvtsepszf.supabase.co")!
    static let key = "sb_publishable_ShdakQ72QP9DFFyTPcg0_g_IBZBdNcc"

    static func fairway(_ q: String) -> URL {
        var c = URLComponents(string: "https://shop.fairwaymarket.com/store/fairway/s")!
        c.queryItems = [URLQueryItem(name: "k", value: q)]
        return c.url!
    }

    // Same list as the web app: things most kitchens already have.
    static let staples: Set<String> = [
        "olive oil", "garlic", "butter", "sugar", "brown sugar", "flour", "neutral oil", "soy sauce",
        "red pepper flakes", "cumin", "paprika", "cayenne", "oregano", "turmeric", "cinnamon", "nutmeg",
        "honey", "mustard", "rice vinegar", "sesame oil", "baking soda", "baking powder", "vanilla",
        "coriander", "cornstarch", "bay leaves",
    ]
}

/// Dates are kept as "yyyy-MM-dd" strings in local time, weeks start Monday (same as the web app).
enum Dates {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    private static func formatter(_ format: String, posix: Bool = false) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = cal
        f.timeZone = .current
        f.locale = posix ? Locale(identifier: "en_US_POSIX") : .current
        f.dateFormat = format
        return f
    }
    private static let isoDay = formatter("yyyy-MM-dd", posix: true)
    private static let shortDay = formatter("EEE")
    private static let longDay = formatter("EEEE")
    private static let monthDay = formatter("MMM d")

    static var today: String { isoDay.string(from: Date()) }
    static func date(_ s: String) -> Date { isoDay.date(from: String(s.prefix(10))) ?? Date() }
    static func add(_ s: String, _ days: Int) -> String {
        isoDay.string(from: cal.date(byAdding: .day, value: days, to: date(s)) ?? date(s))
    }
    static func monday(of s: String) -> String {
        let weekday = cal.component(.weekday, from: date(s)) // Sunday = 1
        return add(s, -((weekday + 5) % 7))
    }
    static func days(from monday: String) -> [String] { (0..<7).map { add(monday, $0) } }
    static func dayName(_ s: String) -> String { shortDay.string(from: date(s)) }
    static func longName(_ s: String) -> String { longDay.string(from: date(s)) }
    static func short(_ s: String) -> String { monthDay.string(from: date(s)) }

    static func timestamp(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        // Postgres can send 5-digit fractions; drop the fraction and try again.
        if let r = s.range(of: #"\.\d+"#, options: .regularExpression) {
            var t = s; t.removeSubrange(r)
            return f.date(from: t)
        }
        return nil
    }
    static func ago(_ s: String) -> String {
        guard let d = timestamp(s) else { return "" }
        if Date().timeIntervalSince(d) < 60 { return "just now" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }
    static func nowStamp() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

enum Palette {
    static let green = Color(red: 0.25, green: 0.42, blue: 0.29)
    static let avatars: [Color] = [
        Color(red: 0.25, green: 0.42, blue: 0.29), Color(red: 0.73, green: 0.47, blue: 0.17),
        Color(red: 0.35, green: 0.44, blue: 0.66), Color(red: 0.65, green: 0.27, blue: 0.23),
        Color(red: 0.48, green: 0.36, blue: 0.60), Color(red: 0.18, green: 0.50, blue: 0.53),
        Color(red: 0.54, green: 0.43, blue: 0.23),
    ]
}

struct Avatar: View {
    @Environment(Store.self) private var store
    let userId: String?
    var size: CGFloat = 28

    var body: some View {
        let name = store.name(of: userId)
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(store.color(of: userId)))
            .accessibilityLabel(name)
    }
}

struct Tag: View {
    let text: String
    var color: Color = .secondary
    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.14)))
            .foregroundStyle(color)
    }
}

struct RecipeThumb: View {
    let url: String?
    var size: CGFloat = 56
    var body: some View {
        Group {
            if let s = url, let u = URL(string: s) {
                AsyncImage(url: u) { phase in
                    if let img = phase.image { img.resizable().scaledToFill() }
                    else { Color.secondary.opacity(0.12) }
                }
            } else {
                Color.secondary.opacity(0.12)
                    .overlay(Image(systemName: "fork.knife").foregroundStyle(.secondary))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Makes a String usable with .sheet(item:)
struct IngredientRef: Identifiable { let id: String }
