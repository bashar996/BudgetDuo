import Foundation

enum CatGroup: String { case needs, wants, personal }

struct Category: Identifiable, Equatable {
    let id: String
    let name: String
    let group: CatGroup
    /// Pocket-money categories belong to one partner.
    var owner: Who? = nil
    var custom = false
    /// Day-to-day spending that coach tips watch (same flags as the Mac's catalog).
    var variable = false
}

enum Catalog {
    static let categories: [Category] = [
        Category(id: "housing", name: "Housing", group: .needs),
        Category(id: "groceries", name: "Groceries", group: .needs, variable: true),
        Category(id: "utilities", name: "Utilities", group: .needs),
        Category(id: "transport", name: "Transport", group: .needs, variable: true),
        Category(id: "insurance", name: "Insurance", group: .needs),
        Category(id: "health", name: "Health", group: .needs, variable: true),
        Category(id: "kids", name: "Kids & family", group: .needs, variable: true),
        Category(id: "debt", name: "Debt payments", group: .needs),
        Category(id: "dining", name: "Dining out", group: .wants, variable: true),
        Category(id: "fun", name: "Entertainment", group: .wants, variable: true),
        Category(id: "shopping", name: "Shopping", group: .wants, variable: true),
        Category(id: "subs", name: "Subscriptions", group: .wants),
        Category(id: "travel", name: "Travel & events", group: .wants, variable: true),
        Category(id: "gifts", name: "Gifts & giving", group: .wants, variable: true),
        Category(id: "allowA", name: "", group: .personal, owner: .a, variable: true),
        Category(id: "allowB", name: "", group: .personal, owner: .b, variable: true),
    ]

    /// The emoji on a category's tile (Add entry, Budget, Activity). Your own categories get a tag.
    static func emoji(_ id: String) -> String {
        switch id {
        case "housing": return "🏠"
        case "groceries": return "🛒"
        case "utilities": return "💡"
        case "transport": return "🚕"
        case "insurance": return "🛡️"
        case "health": return "🩺"
        case "kids": return "🧸"
        case "debt": return "💳"
        case "dining": return "🍽️"
        case "fun": return "🎬"
        case "shopping": return "🛍️"
        case "subs": return "🔁"
        case "travel": return "✈️"
        case "gifts": return "🎁"
        case "allowA", "allowB": return "👛"
        case "income": return "💰"
        case "transfer": return "🔀"
        default: return "🏷️"
        }
    }

    /// Built-in categories followed by the ones you added.
    static func all(custom: [CustomCategory]?) -> [Category] {
        categories + (custom ?? []).map { Category(id: $0.id, name: $0.name, group: CatGroup(rawValue: $0.g) ?? .wants, custom: true, variable: true) }
    }

    /// The household's categories: built-ins minus the ones it removed (`catDel`)
    /// with renames and group moves (`catOv`) applied, then its own (`custom`).
    /// Pocket money can't be renamed, moved or removed.
    static func effective(_ h: Household) -> [Category] {
        let gone = Set(h.catDel ?? [])
        let ov = h.catOv ?? [:]
        let builtIns: [Category] = categories.compactMap { (c: Category) -> Category? in
            if c.group == .personal { return c }
            if gone.contains(c.id) { return nil }
            guard let o = ov[c.id] else { return c }
            let g: CatGroup = o.g == "wants" ? .wants : o.g == "needs" ? .needs : c.group
            return Category(id: c.id, name: o.name, group: g, variable: c.variable)
        }
        let own: [Category] = (h.custom ?? []).filter { !gone.contains($0.id) }.map {
            Category(id: $0.id, name: $0.name, group: $0.g == "needs" ? .needs : .wants, custom: true, variable: true)
        }
        return builtIns + own
    }

    /// Where a category's money can sit on the Budget page: one of the four spending jars,
    /// or with the bills (off the top on payday).
    static let jars: [(id: String, label: String)] = [
        ("wk", "Weekly spending"), ("kids", "Kids & family"), ("home", "Home & health"),
        ("fun", "Gifts & fun"), ("bill", "Bills"),
    ]

    /// Where a category goes unless you moved it: Groceries, Dining out and Transport fill the
    /// weekly jar; the other day-to-day categories (`variable`, including all of your own) go to
    /// Home & health (Needs) or Gifts & fun (Wants); fixed costs go with the bills. nil for pocket money.
    static func defaultJar(_ id: String, group: CatGroup, variable: Bool) -> String? {
        if group == .personal { return nil }
        switch id {
        case "groceries", "dining", "transport": return "wk"
        case "kids": return "kids"
        case "health", "shopping": return "home"
        case "fun", "gifts", "travel": return "fun"
        default: break
        }
        guard variable else { return "bill" }
        return group == .needs ? "home" : "fun"
    }

    /// Where a category goes: the household's choice (`catJar`) if it made one, else the default.
    static func jar(_ id: String, group: CatGroup, variable: Bool, _ h: Household) -> String? {
        if group == .personal { return nil }
        if let j = h.catJar?[id], jars.contains(where: { $0.id == j }) { return j }
        return defaultJar(id, group: group, variable: variable)
    }

    /// The same, with `billCat` (your parents' rent's own category, `ParentsCat.only`) kept with
    /// the bills whatever its saved place, so its cheque is counted once, as the bill. Use
    /// `Ledger.jar(of:)` where there's a ledger.
    static func jar(_ id: String, group: CatGroup, variable: Bool, _ h: Household, billCat: String?) -> String? {
        if group == .personal { return nil }
        if let c = billCat, c == id { return "bill" }
        return jar(id, group: group, variable: variable, h)
    }

    static func isPocketMoney(_ id: String) -> Bool { id == "allowA" || id == "allowB" }

    static let groups: [(CatGroup, String)] = [(.needs, "Needs"), (.wants, "Wants"), (.personal, "Pocket money")]

    static let moneyDateChecks = [
        "Look at the categories that ran over",
        "Confirm next month’s bills",
        "Top up the savings goals",
        "Agree on planned purchases",
        "Pick one thing to celebrate",
    ]

    static let currencies = ["AED", "د.إ", "SAR", "$", "€", "£"]
}
