import SwiftUI

/// Where a budget item goes on Budget (as the iPhone's category sheet): its own jar, the weekly
/// jar (refills on Mondays) or a bill on the checklist. Stored with `store.setCategoryJar`:
/// "wk", "bill" or an own-jar id ("kids", "home", "fun"); nil when it's the default anyway.
enum MacCatJar {
    enum Place { case own, weekly, bill }

    /// What a category goes in when nothing is picked.
    static func fallback(_ id: String?, group: String, variable: Bool) -> String {
        let g: CatGroup = group == "wants" ? .wants : .needs
        return Catalog.defaultJar(id ?? "", group: g, variable: variable) ?? "bill"
    }

    static func place(_ jar: String) -> Place {
        switch jar {
        case "wk": return .weekly
        case "bill": return .bill
        default: return .own
        }
    }

    /// "Its own jar": keep the default when it is one, else the one for its group.
    static func own(_ fallback: String, group: String) -> String {
        if fallback != "wk" && fallback != "bill" { return fallback }
        return group == "wants" ? "fun" : "home"
    }

    /// A weekly amount as the month's share: × days in the month ÷ 7, to the unit.
    static func monthly(_ weekly: Double, days: Int) -> Double {
        (weekly * Double(max(1, days)) / 7).rounded()
    }

    static func weekly(_ monthly: Double, days: Int) -> Double {
        (monthly * 7 / Double(max(1, days))).rounded()
    }
}

/// "Goes in" (Its own jar / The weekly jar / A bill) and "Each month / Each week".
struct MacCatPlaceFields: View {
    var place: MacCatJar.Place
    var weekly: Bool
    var pick: (MacCatJar.Place) -> Void
    var per: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel("Goes in")
            FlowRow(spacing: 8) {
                Chip("Its own jar", on: place == .own, compact: true) { pick(.own) }
                    .help("A jar of its own on Budget")
                Chip("The weekly jar", on: place == .weekly, compact: true) { pick(.weekly) }
                    .help("Part of the weekly jar, which refills every Monday")
                Chip("A bill", on: place == .bill, compact: true) { pick(.bill) }
                    .help("Paid with the bills, off the top")
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Goes in")
            FieldLabel("Amount").padding(.top, 4)
            HStack(spacing: 8) {
                Chip("Each month", on: !weekly, compact: true) { per(false) }
                Chip("Each week", on: weekly, compact: true) { per(true) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Amount")
        }
    }
}

/// One category's limit card (Budget's details, and the BudgetPanel): − and + in steps of 50
/// (each month or each week), the 3-month average, move money in from another category, rename,
/// Needs or Wants and where it goes, the latest entries, and delete in two steps (with where its
/// entries and bills go). Pocket money only has the limit controls.
@MainActor
struct MacLimitEditor: View {
    var cat: String
    var ledger: Ledger
    /// In the side panel: Save closes it.
    var inPanel = false
    /// After a delete (the Budget page picks another category).
    var onDeleted: () -> Void = {}

    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name: String
    @State private var group: String
    @State private var limit: String
    @State private var from: String? = nil
    @State private var move = "200"
    @State private var deleting = false
    @State private var moveTo: String? = nil
    @State private var error = ""
    @State private var saved = false
    /// "Goes in": a jar id or "bill" picked here; "" follows the default.
    @State private var jar: String
    /// The amount typed is a weekly one.
    @State private var weekly = false

    init(cat: String, ledger: Ledger, inPanel: Bool = false, onDeleted: @escaping () -> Void = {}) {
        self.cat = cat
        self.ledger = ledger
        self.inPanel = inPanel
        self.onDeleted = onDeleted
        let row = ledger.rows.first { $0.id == cat }
        _name = State(initialValue: row?.name ?? ledger.categoryName(cat))
        _group = State(initialValue: row?.group == .wants ? "wants" : "needs")
        _limit = State(initialValue: MacMoney.field(ledger.household.budgets[cat] ?? 0))
        _jar = State(initialValue: ledger.household.catJar?[cat] ?? "")
    }

    /// As the jars count it (`Ledger.jarRows`): your parents' cheques are their bill's.
    private var row: BudgetRow? { ledger.jarRows.first { $0.id == cat } }
    /// Every category can be renamed, moved and deleted except the two pocket-money ones.
    private var editable: Bool { (row?.group ?? .personal) != .personal }
    private var value: Double { max(0, MacMoney.parse(limit) ?? 0) }
    private var days: Int { ledger.periodDays }
    /// What's saved as the month's limit.
    private var monthlyValue: Double { weekly ? MacCatJar.monthly(value, days: days) : value }

    private var fallbackJar: String { MacCatJar.fallback(cat, group: group, variable: row?.variable ?? true) }
    private var shownJar: String { jar.isEmpty ? fallbackJar : jar }
    /// nil when it's where the category goes by default anyway.
    private var jarToSave: String? { shownJar == fallbackJar ? nil : shownJar }

    var body: some View {
        let del: (() -> Void)? = editable ? { delete() } : nil
        VStack(alignment: .leading, spacing: 16) {
            if deleting { deleteCard }
            limitBlock
            averageBlock
            moveBlock
            if editable { renameBlock }
            latestBlock
            MacPanelFooter(error: error, saveTitle: saved ? "Limit saved" : "Save limit",
                           deleteTitle: deleting ? "Confirm delete" : "Delete",
                           onDelete: del, shortcut: inPanel) { save() }
        }
        .onChange(of: limit) { _, _ in saved = false; error = "" }
        .onChange(of: from) { _, _ in saved = false }
        .onChange(of: jar) { _, _ in saved = false }
        .onChange(of: group) { _, _ in saved = false }
    }

    private func pickPlace(_ p: MacCatJar.Place) {
        switch p {
        case .weekly: jar = "wk"
        case .bill: jar = "bill"
        case .own: jar = MacCatJar.own(fallbackJar, group: group)
        }
        error = ""
    }

    /// Switches between a monthly and a weekly amount, keeping what it comes to.
    private func per(_ week: Bool) {
        guard week != weekly else { return }
        let v: Double = week ? MacCatJar.weekly(value, days: days) : MacCatJar.monthly(value, days: days)
        weekly = week
        limit = MacMoney.field(v)
    }

    // MARK: Limit

    private var limitBlock: some View {
        let L = ledger
        let spent: Double = row?.spent ?? 0
        let carry: Double = row?.carry ?? 0
        let sign: String = carry > 0 ? "+" : ""
        let carryNote: String = abs(carry) >= 1 ? " · rolled over " + sign + L.money.f(carry) : ""
        let spentLine: String = "Spent \(L.money.f(spent)) so far in \(L.periodName)" + carryNote
        let perLine: String = weekly ? "About \(L.money.f(monthlyValue)) a month · " : ""
        return VStack(alignment: .leading, spacing: 12) {
            Cap((weekly ? "Each week for " : "Limit for ") + name)
            HStack(spacing: 14) {
                RoundButton(icon: "minus", label: "Lower by \(L.money.f(50))", size: 44) { limit = MacMoney.field(max(0, value - 50)) }
                    .help("Lower by \(L.money.f(50))")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(L.money.currency).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                    TextField("", text: $limit, prompt: Text("0").foregroundStyle(Tok.dim))
                        .font(.geist(34)).foregroundStyle(Tok.text)
                        .multilineTextAlignment(.center)
                        .frame(minWidth: 80, maxWidth: 170)
                        .accessibilityLabel(weekly ? "Weekly amount" : "Monthly limit")
                }
                .frame(maxWidth: .infinity)
                RoundButton(icon: "plus", label: "Raise by \(L.money.f(50))", size: 44) { limit = MacMoney.field(value + 50) }
                    .help("Raise by \(L.money.f(50))")
            }
            Text(perLine + spentLine)
                .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            if let r = row, r.avail > 0 || r.spent > 0 {
                GlowBar(ratio: min(1, r.ratio), hot: r.ratio > 0.9)
            }
            if store.limitConflicts.contains(where: { $0.cat == cat }) {
                Tag("Two edits to this limit · pick one on Budget", .warn)
            }
        }
    }

    private var averageBlock: some View {
        let avg: Double = ledger.jarAverage(of: cat)
        return GlowButton("Use 3-month average · " + ledger.money.f(avg), kind: .outline, compact: true) {
            limit = MacMoney.field(weekly ? MacCatJar.weekly(avg, days: days) : avg)
        }
    }

    // MARK: Move money in

    private var moveBlock: some View {
        let L = ledger
        let sources: [BudgetRow] = Array(L.jarRows.filter { $0.id != cat && $0.left > 0 }.sorted { $0.left > $1.left }.prefix(6))
        let src: BudgetRow? = from.flatMap { id in L.jarRows.first { $0.id == id } }
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Move money in from")
            if sources.isEmpty {
                Text("No other category has room left this month.").font(.geist(13)).foregroundStyle(Tok.sub)
            } else {
                FlowRow(spacing: 8) {
                    ForEach(sources) { r in
                        Chip(r.name + " · " + L.money.f(r.left) + " left", on: from == r.id, compact: true) {
                            from = from == r.id ? nil : r.id
                        }
                    }
                }
            }
            if let src {
                HStack(spacing: 10) {
                    FieldLabel("Amount to move")
                    GlassField(placeholder: "0", text: $move).frame(maxWidth: 160)
                }
                let amt: Double = MacMoney.parse(move) ?? 0
                Text(L.money.f(amt) + " comes off " + src.name + " and goes on top of this one when you save.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            } else if !sources.isEmpty {
                Text("Optional. Pick one to move money in.").font(.geist(12)).foregroundStyle(Tok.sub)
            }
        }
    }

    // MARK: Rename

    private var renameBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Cap("Rename, group, jar or bill")
            GlassField(placeholder: "Name", text: $name)
            HStack(spacing: 8) {
                Chip("Needs", on: group == "needs", compact: true) { group = "needs" }
                Chip("Wants", on: group == "wants", compact: true) { group = "wants" }
            }
            MacCatPlaceFields(place: MacCatJar.place(shownJar), weekly: weekly, pick: { pickPlace($0) }, per: { per($0) })
                .padding(.top, 4)
        }
    }

    // MARK: Latest

    @ViewBuilder private var latestBlock: some View {
        let latest: [Tx] = Array(ledger.jarExpenses.filter { $0.cat == cat }.prefix(4))
        if !latest.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Latest in this category").padding(.bottom, 4)
                ForEach(Array(latest.enumerated()), id: \.element.id) { pair in
                    TandemEntryRow(tx: pair.element, ledger: ledger, first: pair.offset == 0, showWho: false)
                }
            }
        }
    }

    // MARK: Delete

    private var usage: (entries: Int, bills: Int) { ledger.usage(of: cat) }

    private var deleteCard: some View {
        let u = usage
        let n = u.entries + u.bills
        var parts: [String] = []
        if u.entries > 0 { parts.append("\(u.entries) \(u.entries == 1 ? "entry" : "entries")") }
        if u.bills > 0 { parts.append("\(u.bills) \(u.bills == 1 ? "bill" : "bills")") }
        let verb: String = n == 1 ? " uses" : " use"
        let them: String = n == 1 ? "it" : "they"
        let info: String = n > 0
            ? parts.joined(separator: " and ") + verb + " this category. Where should " + them + " go?"
            : "Nothing uses this category yet, so it can go straight away."
        return VStack(alignment: .leading, spacing: 12) {
            Text("Delete this category?").font(.geist(17, .semibold))
            Text(info).font(.geist(14)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
            if n > 0 {
                FlowRow(spacing: 8) {
                    ForEach(ledger.rows.filter { $0.id != cat }) { r in
                        Chip(r.name, on: moveTo == r.id, compact: true) { moveTo = r.id; error = "" }
                    }
                    Chip("Leave uncategorised", on: moveTo == "none", compact: true) { moveTo = "none"; error = "" }
                }
                Text("Uncategorised entries stay in Activity but stop counting toward any budget.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
            GlowButton("Keep category", compact: true) { deleting = false; moveTo = nil; error = "" }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Tok.hot.opacity(0.08))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Tok.hot.opacity(0.35), lineWidth: 1)))
    }

    private func delete() {
        if !deleting { deleting = true; moveTo = nil; error = ""; return }
        let u = usage
        if u.entries + u.bills > 0 && moveTo == nil { error = "Choose where its entries should go."; return }
        let target: String? = (moveTo == nil || moveTo == "none") ? nil : moveTo
        store.deleteCategory(cat, moveTo: target)
        if MacActivityState.shared.cat == cat { MacActivityState.shared.cat = nil }
        if inPanel { router.close() } else { onDeleted() }
    }

    // MARK: Save

    private func save() {
        let nm = name.trimmingCharacters(in: .whitespaces)
        if editable {
            if nm.isEmpty { error = "Give it a name."; return }
            let clash = ledger.rows.contains { $0.id != cat && $0.name.lowercased() == nm.lowercased() }
            if clash { error = "You already have a category with that name."; return }
        }
        let current: Double = ledger.household.budgets[cat] ?? 0
        let next: Double = monthlyValue
        if abs(next - current) > 0.001 { store.setBudget(cat, next) }
        if let src = from, let amt = MacMoney.parse(move), amt > 0 {
            let room: Double = ledger.household.budgets[src] ?? 0
            let mv = min(amt, room)
            if mv > 0 { store.moveBudget(from: src, to: cat, amount: mv) }
        }
        if editable, let r = row {
            let oldGroup = r.group == .wants ? "wants" : "needs"
            if nm != r.name || group != oldGroup { store.updateCategory(cat, name: nm, group: group) }
            if jarToSave != ledger.household.catJar?[cat] { store.setCategoryJar(cat, jarToSave) }
        }
        if inPanel {
            router.close()
        } else {
            from = nil
            saved = true
        }
    }
}

/// A category's limit in the side panel (from Today, Reports, …).
@MainActor
struct BudgetPanel: View {
    var cat: String
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let L = store.ledger() {
            PanelFrame(title: L.categoryName(cat), cap: "Category") {
                MacLimitEditor(cat: cat, ledger: L, inPanel: true)
            }
        }
    }
}

/// New category (as the iPhone's sheet): its name, Needs or Wants, where it goes on Budget (its
/// own jar, the weekly jar or a bill) and how much, each month or each week (a weekly amount is
/// saved as the month's share: × days in the month ÷ 7).
@MainActor
struct CategoryPanel: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var group = "needs"
    @State private var limit = ""
    @State private var error = ""
    /// "Goes in": a jar id or "bill"; "" follows the default for the group.
    @State private var jar = ""
    @State private var weekly = false
    @FocusState private var focused: Bool

    private var days: Int { store.ledger()?.periodDays ?? 30 }
    private var value: Double { max(0, MacMoney.parse(limit) ?? 0) }
    private var monthlyValue: Double { weekly ? MacCatJar.monthly(value, days: days) : value }
    private var fallbackJar: String { MacCatJar.fallback(nil, group: group, variable: true) }
    private var shownJar: String { jar.isEmpty ? fallbackJar : jar }

    var body: some View {
        let cur: String = store.household?.currency ?? ""
        let money = Money(currency: cur)
        PanelFrame(title: "New category", cap: "Budget") {
            FieldLabel("Name")
            TextField("", text: $name, prompt: Text("e.g. Pets").foregroundStyle(Tok.sub))
                .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                .focused($focused)
                .glassField()
            FieldLabel("Group").padding(.top, 4)
            HStack(spacing: 8) {
                Chip("Needs", on: group == "needs", compact: true) { group = "needs" }
                Chip("Wants", on: group == "wants", compact: true) { group = "wants" }
            }
            MacCatPlaceFields(place: MacCatJar.place(shownJar), weekly: weekly, pick: { pickPlace($0) }, per: { per($0) })
                .padding(.top, 4)
            FieldLabel((weekly ? "Each week" : "Each month") + " (\(cur))").padding(.top, 4)
            GlassField(placeholder: "0", text: $limit)
                .accessibilityLabel(weekly ? "Weekly amount" : "Monthly limit")
            if weekly && value > 0 {
                Text("About \(money.f(monthlyValue)) a month").font(.geist(13)).foregroundStyle(Tok.sub)
            }
        } footer: {
            MacPanelFooter(error: error, saveTitle: "Add category") { save() }
        }
        .onChange(of: name) { _, _ in error = "" }
        .onAppear { focused = true }
    }

    private func pickPlace(_ p: MacCatJar.Place) {
        switch p {
        case .weekly: jar = "wk"
        case .bill: jar = "bill"
        case .own: jar = MacCatJar.own(fallbackJar, group: group)
        }
        error = ""
    }

    private func per(_ week: Bool) {
        guard week != weekly else { return }
        weekly = week
        guard value > 0 else { return }
        let v: Double = week ? MacCatJar.weekly(value, days: days) : MacCatJar.monthly(value, days: days)
        limit = MacMoney.field(v)
    }

    private func save() {
        let nm = name.trimmingCharacters(in: .whitespaces)
        if nm.isEmpty { error = "Give it a name."; return }
        let names: [String] = store.ledger()?.rows.map { $0.name.lowercased() } ?? []
        if names.contains(nm.lowercased()) { error = "You already have a category with that name."; return }
        let id = store.addCategory(name: nm, group: group, limit: monthlyValue)
        if shownJar != fallbackJar { store.setCategoryJar(id, shownJar) }
        router.close()
    }
}
