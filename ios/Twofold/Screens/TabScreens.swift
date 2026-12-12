import SwiftUI

// MARK: - Budget

/// Budget (Duo5HomeBudget): Left to assign (or Unbudgeted) with Income / Budgeted / To pots,
/// the groups with their bars, the 50/30/20 check, rollover and New category. With many
/// categories the groups fold and you get search and All / Over budget / Near limit.
/// Open Duo: the limit card for the picked category sits beside the list; folded, tapping
/// a category opens its sheet. Two edits to one limit (one of you offline): pick one here.
@MainActor
struct BudgetView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @State private var sel: String?
    @State private var search = ""
    @State private var filter: BudgetFilter = .all
    @State private var open: Set<String> = ["needs", "wants"]
    @State private var showStyle = false
    @Environment(\.halfPane) private var halfPane

    /// Above this many categories the groups fold and search and filters show.
    private static let foldAt = 12

    var body: some View {
        if let L = store.ledger() {
            ScrollViewReader { proxy in
                page(L)
                    .onChange(of: sel) { _, _ in
                        // Open Duo: the limit card sits at the top of this half; show it.
                        if halfPane { withAnimation(Motion.spring) { proxy.scrollTo("budget-limit", anchor: .top) } }
                    }
            }
        }
    }

    private func page(_ L: Ledger) -> some View {
        Page(title: "Budget", cap: L.periodName, route: nil) {
            GlowButton("Reports", compact: true) { router.open(.reports) }
        } content: {
            if halfPane {
                // Open Duo, right half (Duo5HomeBudget): the picked category's limit card on
                // top, then the list.
                conflicts(L)
                Color.clear.frame(height: 0).id("budget-limit")
                if let row = selectedRow(L) {
                    BudgetLimitCard(L: L, row: row)
                        .id(row.id)
                        .rise(0)
                }
                listColumn(L)
            } else if router.isWide {
                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 14) { listColumn(L) }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(alignment: .leading, spacing: 14) { sideColumn(L) }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                conflicts(L)
                listColumn(L)
            }
        }
    }

    @ViewBuilder private func listColumn(_ L: Ledger) -> some View {
        headerCard(L).rise(0)
        if L.budgetStyle == "50/30/20" || showStyle { styleCheck(L).rise(1) }
        categoriesCard(L).rise(2)
    }

    /// Open Duo: the conflicts and the picked category's limit card.
    @ViewBuilder private func sideColumn(_ L: Ledger) -> some View {
        conflicts(L)
        if let row = selectedRow(L) {
            BudgetLimitCard(L: L, row: row)
                .id(row.id)
                .rise(1)
        }
    }

    private func selectedRow(_ L: Ledger) -> BudgetRow? {
        if let sel, let r = L.rows.first(where: { $0.id == sel }) { return r }
        return L.rows.first
    }

    private func pick(_ id: String) {
        if router.isWide {
            withAnimation(Motion.quick) { sel = id }
        } else {
            router.form = .budget(id)
        }
    }

    // MARK: Header

    private func headerCard(_ L: Ledger) -> some View {
        let left = L.leftToAssign
        let note = L.assignNote
        // Zero-based budgets assign every bit of income; the other styles just show what's unbudgeted.
        let lead: String = L.isZeroBased ? "Left to assign" : "Unbudgeted"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                Button { router.open(.reports) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lead).font(.geist(16, .medium)).foregroundStyle(Tok.sub2)
                        BigAmount(currency: L.money.currency, value: L.money.num(left), size: 30, color: left < 0 ? Tok.hot : Tok.text)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHint("Opens Reports")
                .frame(maxWidth: .infinity, alignment: .leading)
                if L.budgetStyle != "50/30/20" {
                    GlowButton("50/30/20", kind: .outline, compact: true) {
                        withAnimation(Motion.spring) { showStyle.toggle() }
                    }
                    .accessibilityHint(showStyle ? "Hides the 50/30/20 check" : "Shows the 50/30/20 check")
                }
            }
            if !note.isEmpty {
                Text(note).font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .top, spacing: 8) {
                stat("Income", L.money.f(L.income), hint: "Opens your pay") { router.form = .pay(store.me) }
                stat("Budgeted", L.money.f(L.totalLimit), hint: nil, nil)
                stat("To pots", L.money.f(L.goalsMonthly), hint: "Opens Savings") { router.select(.savings) }
            }
            .padding(.top, 16)
        }
        .glassCard()
    }

    @ViewBuilder
    private func stat(_ label: String, _ value: String, hint: String?, _ action: (() -> Void)?) -> some View {
        let content = VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.geist(12)).foregroundStyle(Tok.sub)
            Text(value).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { content }
                .buttonStyle(.press)
                .accessibilityHint(hint ?? "")
        } else {
            content.accessibilityElement(children: .combine)
        }
    }

    // MARK: 50/30/20

    /// Budget style 50/30/20: what's planned for needs, wants and savings against the guide.
    private func styleCheck(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            CardHeader(title: "50 / 30 / 20 check")
            ForEach(L.styleBands) { b in styleBand(b, L) }
        }
        .glassCard()
    }

    private func styleBand(_ b: StyleBand, _ L: Ledger) -> some View {
        let income = L.income
        let share: Double = income > 0 ? b.amount / income : 0
        let pct = Int((share * 100).rounded())
        let guide = Int(b.guide * 100)
        let over: Bool = b.name != "Savings" && share > b.guide + 0.005
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.name).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    Text("\(pct)% of income, guide is \(guide)%").font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                AmountText(text: L.money.f(b.amount))
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    GlowBar(ratio: Money.pct(share), hot: over, height: 8)
                    Rectangle().fill(Tok.text).frame(width: 2, height: 16)
                        .offset(x: g.size.width * b.guide - 1)
                }
                .frame(height: 16)
            }
            .frame(height: 16)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(b.name): \(L.money.f(b.amount)), \(pct)% of income. Guide \(guide)%")
    }

    // MARK: Categories

    private func isMany(_ L: Ledger) -> Bool { L.rows.count > BudgetView.foldAt }

    private func keep(_ r: BudgetRow) -> Bool {
        switch filter {
        case .all: return true
        case .over: return r.left < 0
        case .near: return r.left >= 0 && r.ratio > 0.85
        }
    }

    private func matches(_ r: BudgetRow) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || r.name.localizedCaseInsensitiveContains(q)
    }

    private func count(_ f: BudgetFilter, _ L: Ledger) -> Int {
        L.rows.filter { r in
            switch f {
            case .all: return true
            case .over: return r.left < 0
            case .near: return r.left >= 0 && r.ratio > 0.85
            }
        }.count
    }

    private func categoriesCard(_ L: Ledger) -> some View {
        let many = isMany(L)
        let ownCats = L.rows.filter { $0.group != .personal }
        let anyShown: Bool = !many || L.rows.contains { keep($0) && matches($0) }
        let rollOn = L.household.rollover ?? false
        return VStack(alignment: .leading, spacing: 0) {
            if many { searchAndFilters(L) }
            if ownCats.isEmpty {
                EmptyState(icon: "🏷️", title: "No categories yet",
                           text: "Add what you spend on, like groceries or rent, and give each a monthly limit.",
                           action: (label: "New category", run: { router.form = .newCategory }))
            }
            ForEach(Catalog.groups, id: \.0) { item in
                groupSection(L, item.0, item.1, many: many)
            }
            if !anyShown {
                Text("No categories match.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.vertical, 14)
            }
            FlowRow(spacing: 8) {
                GlowButton("New category", icon: "plus", compact: true) { router.form = .newCategory }
                GlowButton(rollOn ? "Rollover on" : "Rollover off", compact: true) {
                    store.updateHousehold(["rollover": !rollOn])
                }
                .accessibilityHint(rollOn ? "Unspent money carries into next month. Double-tap to turn off." : "Double-tap to carry unspent money into next month.")
            }
            .padding(.top, 16)
            Text(router.isWide
                 ? "Tap a category to change its limit, move money in, rename or delete it."
                 : "Tap a category to rename it, change its limit, move money in or delete it.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .glassCard()
    }

    private func searchAndFilters(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SearchField(text: $search, prompt: "Search \(L.rows.count) categories")
            FlowRow(spacing: 6) {
                ForEach(BudgetFilter.allCases, id: \.self) { f in
                    Chip("\(f.rawValue) · \(count(f, L))", on: filter == f, compact: true) {
                        withAnimation(Motion.quick) { filter = f }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Show")
        }
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func groupSection(_ L: Ledger, _ g: CatGroup, _ title: String, many: Bool) -> some View {
        let all: [BudgetRow] = L.rows.filter { $0.group == g }
        let shown: [BudgetRow] = many ? all.filter { keep($0) && matches($0) } : all
        if !all.isEmpty && !shown.isEmpty {
            let isOpen: Bool = !many || open.contains(g.rawValue) || filter != .all || !search.isEmpty
            let spent: Double = all.reduce(0) { $0 + $1.spent }
            let avail: Double = all.reduce(0) { $0 + $1.avail }
            let sum: String = "\(L.money.num(spent)) of \(L.money.num(avail))"
            if many {
                foldButton(g, title: title, count: all.count, sum: sum, isOpen: isOpen)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Cap(title)
                    Spacer()
                    Text(sum).font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .padding(.top, 16).padding(.bottom, 2)
            }
            if isOpen {
                ForEach(shown) { r in rowButton(r, L) }
            }
        }
    }

    private func foldButton(_ g: CatGroup, title: String, count: Int, sum: String, isOpen: Bool) -> some View {
        Button {
            withAnimation(Motion.quick) {
                if open.contains(g.rawValue) { open.remove(g.rawValue) } else { open.insert(g.rawValue) }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.sub)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                Text(title).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text("\(count) categories").font(.geist(13)).foregroundStyle(Tok.sub)
                Spacer(minLength: 8)
                Text(sum).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityValue(isOpen ? "Open" : "Folded")
        .accessibilityHint(isOpen ? "Folds the group" : "Opens the group")
    }

    private func rowButton(_ r: BudgetRow, _ L: Ledger) -> some View {
        let selected: Bool = router.isWide && selectedRow(L)?.id == r.id
        let conflict: Bool = store.limitConflicts.contains { $0.cat == r.id }
        return Button { pick(r.id) } label: {
            BudgetRowLabel(row: r, money: L.money, selected: selected, conflict: conflict)
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(router.isWide ? "Shows its limit beside the list" : "Opens its limit")
    }

    // MARK: Two edits to one limit

    @ViewBuilder private func conflicts(_ L: Ledger) -> some View {
        ForEach(store.limitConflicts) { c in
            BudgetConflictCard(L: L, conflict: c).rise(0)
        }
    }
}

fileprivate enum BudgetFilter: String, CaseIterable {
    case all = "All", over = "Over budget", near = "Near limit"
}

/// One category: name and limit, the bar, what's spent and left (or over).
private struct BudgetRowLabel: View {
    var row: BudgetRow
    var money: Money
    var selected: Bool
    var conflict: Bool

    var body: some View {
        let over = row.left < 0
        let hot = row.ratio > 0.9
        let tail: String = over ? "\(money.num(-row.left)) over" : "\(money.num(row.left)) left"
        let leftText: String = over ? money.f(-row.left) + " over" : money.f(row.left) + " left"
        let detail: String = "\(money.f(row.spent)) of \(money.f(row.avail)) · " + leftText
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if conflict {
                    Circle().fill(Tok.hot).frame(width: 8, height: 8).accessibilityHidden(true)
                }
                Text(row.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                // Rollover on: what came over from last month.
                if abs(row.carry) >= 1 {
                    Text("rolled \(row.carry > 0 ? "+" : "")\(money.num(row.carry))").font(.geist(11)).foregroundStyle(Tok.sub)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(conflict ? "Two edits, pick one" : "of \(money.num(row.avail))")
                    .font(.geist(13)).foregroundStyle(conflict ? Tok.hot : Tok.sub).lineLimit(1)
            }
            HStack(spacing: 10) {
                GlowBar(ratio: row.ratio, hot: hot)
                Text("\(money.num(row.spent)) · \(tail)").font(.geist(13)).foregroundStyle(hot ? Tok.hot : Tok.sub2)
                    .lineLimit(1).fixedSize()
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, selected ? 10 : 0)
        .frame(minHeight: 50)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tok.cap.opacity(0.13))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Tok.cap.opacity(0.4), lineWidth: 1.5))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.name), \(detail)" + (conflict ? ", two edits to its limit, pick one" : ""))
    }
}

/// The limit card beside the list on the open Duo: steps of 50 with round − and +, the
/// 3-month average, move money in from another category, Save limit, rename or regroup
/// (its sheet) and delete.
@MainActor
private struct BudgetLimitCard: View {
    var L: Ledger
    var row: BudgetRow
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    /// nil: unchanged (shows the saved limit).
    @State private var limit: Double?
    @State private var moveFrom = ""
    @State private var moveText = ""
    @State private var saved = false
    @State private var deleting = false

    private var current: Double { L.household.budgets[row.id] ?? 0 }
    private var value: Double { limit ?? current }
    private var lock: Bool { Catalog.isPocketMoney(row.id) }
    /// What a move takes: the typed amount, or 200.
    private var moveAmount: Double { parseAmount(moveText).map { max(0, $0) } ?? 200 }
    private var dirty: Bool { (limit != nil && value != current) || !moveFrom.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Limit for \(row.name)")
            stepper.padding(.top, 14)
            Text("Spent \(L.money.f(row.spent)) so far this month").font(.geist(12)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity).padding(.top, 8)
            averageChip.padding(.top, 10)
            moveIn
            GlowButton(saved && !dirty ? "Limit saved" : "Save limit", kind: .primary, full: true) { save() }
                .padding(.top, 14)
            if !lock {
                HStack(spacing: 8) {
                    GlowButton("Rename or move group", compact: true, full: true) { router.form = .budget(row.id) }
                    GlowButton("Delete", kind: .danger, compact: true) { deleting = true }
                }
                .padding(.top, 10)
            }
        }
        .glassCard()
        .confirmationDialog("Delete \(row.name)?", isPresented: $deleting, titleVisibility: .visible) {
            deleteActions
        } message: {
            Text(usageText)
        }
    }

    private var stepper: some View {
        HStack(spacing: 10) {
            RoundButton(icon: "minus", label: "Lower by \(L.money.f(50))") { step(-50) }
            Text(L.money.f(value)).font(.geist(22, .medium)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(Tok.field).overlay(Capsule().strokeBorder(Tok.fieldBorder, lineWidth: 1)))
                .accessibilityLabel("Limit \(L.money.f(value))")
            RoundButton(icon: "plus", label: "Raise by \(L.money.f(50))") { step(50) }
        }
    }

    private var averageChip: some View {
        let avg = L.average(of: row.id)
        return HStack {
            Spacer()
            Chip("3-month average · \(L.money.f(avg))", on: limit != nil && value == avg, compact: true) {
                withAnimation(Motion.quick) { limit = avg; saved = false }
            }
            .accessibilityHint("Sets the limit to the 3-month average")
            Spacer()
        }
    }

    @ViewBuilder private var moveIn: some View {
        let from: [BudgetRow] = Array(L.rows.filter { $0.id != row.id && $0.left > 0 }.sorted { $0.left > $1.left }.prefix(6))
        if !from.isEmpty {
            Cap("Move money in from").padding(.top, 16)
            FlowRow(spacing: 6) {
                ForEach(from) { r in
                    Chip("\(r.name) · \(L.money.num(r.left)) left", on: moveFrom == r.id, compact: true) {
                        moveFrom = moveFrom == r.id ? "" : r.id
                        saved = false
                    }
                }
            }
            .padding(.top, 8)
            if !moveFrom.isEmpty {
                TextField("", text: $moveText, prompt: Text("Amount to move (200)").foregroundStyle(Tok.sub))
                    .keyboardType(.decimalPad)
                    .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .glassField()
                    .keyboardDoneBar()
                    .padding(.top, 8)
                    .accessibilityLabel("Amount to move")
            }
            Text(moveFrom.isEmpty
                 ? "Optional. Tap one to move \(L.money.f(200)) in."
                 : "\(L.money.f(moveAmount)) comes off \(L.categoryName(moveFrom)) and goes on top of this one when you save.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func step(_ d: Double) {
        withAnimation(Motion.quick) { limit = max(0, value + d) }
        saved = false
    }

    private func save() {
        guard dirty else { return }
        if limit != nil && value != current { store.setBudget(row.id, value) }
        if !moveFrom.isEmpty {
            // Never more than the other category's limit (as the Mac).
            let mv = min(moveAmount, L.household.budgets[moveFrom] ?? 0)
            if mv > 0 { store.moveBudget(from: moveFrom, to: row.id, amount: mv) }
        }
        limit = nil
        moveFrom = ""
        moveText = ""
        saved = true
    }

    private var used: Int {
        let u = L.usage(of: row.id)
        return u.entries + u.bills
    }

    private var usageText: String {
        let u = L.usage(of: row.id)
        if u.entries + u.bills == 0 { return "Nothing uses this category yet, so it can go straight away." }
        var parts: [String] = []
        if u.entries > 0 { parts.append("\(u.entries) " + (u.entries == 1 ? "entry" : "entries")) }
        if u.bills > 0 { parts.append("\(u.bills) " + (u.bills == 1 ? "bill" : "bills")) }
        let verb = u.entries + u.bills == 1 ? "uses" : "use"
        return "\(parts.joined(separator: " and ")) \(verb) this category. Uncategorised entries stay in Activity but stop counting toward any budget."
    }

    @ViewBuilder private var deleteActions: some View {
        if used == 0 {
            Button("Delete category", role: .destructive) { store.deleteCategory(row.id, moveTo: nil) }
        } else {
            Button("Delete and leave them uncategorised", role: .destructive) { store.deleteCategory(row.id, moveTo: nil) }
            Button("Move them to another category first") { router.form = .budget(row.id) }
        }
        Button("Keep it", role: .cancel) {}
    }
}

/// Two changes to one limit (made while one of you was offline): both choices, pick one.
@MainActor
private struct BudgetConflictCard: View {
    var L: Ledger
    var conflict: LimitConflict
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        let c = conflict
        let cat = L.categoryName(c.cat)
        let them = L.name(c.theirs.by)
        VStack(alignment: .leading, spacing: 0) {
            Cap("Two changes to one limit", color: Tok.hot)
            Text("You and \(them) both changed the \(cat) limit while one of you was offline. Pick the one to keep.")
                .font(.geist(14)).foregroundStyle(Tok.sub2).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                choice("Your change", sub: "\(L.name(c.mine.by)) · \(when(c.mine.at)) · was \(L.money.f(c.mine.from))",
                       amount: L.money.f(c.mine.v)) { store.resolveLimit(c, keepMine: true) }
                choice("\(them)’s change", sub: "\(them) · \(when(c.theirs.at)) · was \(L.money.f(c.theirs.from))",
                       amount: L.money.f(c.theirs.v)) { store.resolveLimit(c, keepMine: false) }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(cat) limit")
            Text("Entries never clash: if you both log at once, both entries stay. Only edits to the same thing ask.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
    }

    private func when(_ d: Date) -> String {
        DateKit.cal.isDateInToday(d)
            ? d.formatted(date: .omitted, time: .shortened)
            : d.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }

    private func choice(_ title: String, sub: String, amount: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.geist(15)).foregroundStyle(Tok.text)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(.geist(16, .semibold)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(minHeight: 56)
            .background {
                let s = RoundedRectangle(cornerRadius: 20, style: .continuous)
                s.fill(Tok.glassGradient).overlay(s.strokeBorder(Tok.stroke, lineWidth: 1))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Keeps this limit")
    }
}

// MARK: - Savings

/// Savings (Duo5HomeSavings): what's saved with growth and APY, the pots with quick
/// Deposit / Withdraw, round-ups ready to move, and the Savings pots and Net worth pages.
@MainActor
struct SavingsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    /// The pot Savings pots opens on (shared with PotsView).
    @AppStorage(PotKit.selectionKey) private var selId = ""

    var body: some View {
        if let L = store.ledger() { page(L) }
    }

    private func page(_ L: Ledger) -> some View {
        Page(title: "Savings", cap: L.periodName, route: nil) {
            RoundButton(icon: "plus", label: "New pot", size: 44) { router.form = .pot(nil) }
        } content: {
            TwoUp {
                PotsSummaryCard(L: L).rise(0)
                PotsRoundUpCard(L: L)
                linkCard("🫙", "Savings pots", "Deposit, withdraw, auto-save, round-ups and sweep", index: 2) { router.open(.pots) }
                linkCard("📈", "Net worth · \(L.money.f(L.netWorth))", "Assets, investments, gains", index: 3) { router.open(.worth) }
            } right: {
                if L.goals.isEmpty {
                    EmptyState(icon: "🛟", title: "No pots yet",
                               text: "Make a pot for each thing you save for, like an emergency fund or a trip.",
                               action: (label: "Make a pot", run: { router.form = .pot(nil) }))
                        .glassCard()
                        .rise(1)
                } else {
                    ForEach(Array(L.goals.enumerated()), id: \.element.id) { i, g in
                        potCard(g, L).rise(i + 1)
                    }
                    GlowButton("New pot", icon: "plus", compact: true) { router.form = .pot(nil) }
                }
            }
        }
    }

    private func potCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let r: Double = g.target > 0 ? saved / g.target : 0
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                selId = g.id
                router.open(.pots)
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        InitialTile(name: g.name)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(g.name).font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                            Text(PotKit.status(g, L)).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(L.money.num(saved)) of \(L.money.num(g.target))").font(.geist(13)).foregroundStyle(Tok.sub2)
                            .lineLimit(1).fixedSize()
                    }
                    GlowBar(ratio: r, height: 8).padding(.top, 12)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Savings pots")
            HStack(spacing: 8) {
                GlowButton("Deposit", compact: true) { PotKit.deposit(g, L, store, router) }
                    .accessibilityLabel("Deposit into \(g.name)")
                GlowButton("Withdraw", compact: true) { PotKit.withdraw(g, L, store, router) }
                    .accessibilityLabel("Withdraw from \(g.name)")
            }
            .padding(.top, 12)
        }
        .glassCard(padding: 18, radius: 28)
    }

    private func linkCard(_ icon: String, _ title: String, _ sub: String, index: Int, _ action: @escaping () -> Void) -> some View {
        MoreRowCard(icon: icon, title: title, sub: sub, action: action).rise(index)
    }
}

// MARK: - More

/// More (Duo5HomeMore): Activity, Accounts, Reports, Us two and Settings, plus the other
/// pages that also live under Plan ahead and Savings.
@MainActor
struct MoreView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if let L = store.ledger() { page(L) }
    }

    private func page(_ L: Ledger) -> some View {
        let other: Who = store.me == .a ? .b : .a
        return Page(title: "More", cap: "\(L.name(store.me)) & \(L.name(other)) · shared budget", route: nil) {
            TwoUp {
                Text("Everything else").font(.geist(18, .semibold)).foregroundStyle(Tok.text).padding(.horizontal, 4)
                ForEach(Array(mainRows(L).enumerated()), id: \.offset) { i, r in
                    MoreRowCard(icon: r.icon, title: r.title, sub: r.sub, action: r.run).rise(i)
                }
            } right: {
                Text("Also here").font(.geist(18, .semibold)).foregroundStyle(Tok.text).padding(.horizontal, 4)
                ForEach(Array(extraRows(L).enumerated()), id: \.offset) { i, r in
                    MoreRowCard(icon: r.icon, title: r.title, sub: r.sub, action: r.run).rise(i + 5)
                }
            }
        }
    }

    private typealias MoreRow = (icon: String, title: String, sub: String, run: () -> Void)

    private func mainRows(_ L: Ledger) -> [MoreRow] {
        let n = L.monthTx.count
        let entries: String = "\(n) entr\(n == 1 ? "y" : "ies") this month · search, filters, import a statement"
        let accts: String = L.accounts.count == 1 ? "1 account · balances, cards, balance history"
            : "\(L.accounts.count) accounts and cards · balances, balance history"
        return [
            (icon: "🧾", title: "Activity", sub: entries, run: { router.open(.activity(account: nil)) }),
            (icon: "🏦", title: "Accounts", sub: accts, run: { router.open(.accounts) }),
            (icon: "📊", title: "Reports", sub: "Where the money went", run: { router.open(.reports) }),
            (icon: "🤝", title: "Us two", sub: "Pay, pocket money, settle up, money date", run: { router.open(.us) }),
            (icon: "⚙️", title: "Settings", sub: "Names, currency, budget style, look, invite code", run: { router.open(.settings) }),
        ]
    }

    private func extraRows(_ L: Ledger) -> [MoreRow] {
        let bills: String = L.unpaidBills.isEmpty
            ? (L.bills.isEmpty ? "Add your monthly bills" : "All paid this month")
            : "\(L.money.f(L.unpaidTotal)) still due this month"
        let debt: String = L.allDebts.isEmpty ? "Nothing owed" : "Debt-free by \(L.debtFreeLabel)"
        return [
            (icon: "📥", title: "Import a statement", sub: "CSV, PDF or Excel", run: { router.open(.importStatement) }),
            (icon: "📅", title: "Bills & subscriptions", sub: bills, run: { router.open(.bills) }),
            (icon: "💳", title: "Debt & cards", sub: debt, run: { router.open(.debt) }),
            (icon: "🫙", title: "Savings pots", sub: "\(L.money.f(L.inPots)) in \(L.goals.count) pot\(L.goals.count == 1 ? "" : "s")", run: { router.open(.pots) }),
            (icon: "📈", title: "Net worth", sub: "\(L.money.f(L.netWorth)) across everything you own", run: { router.open(.worth) }),
            (icon: "🗓️", title: "Plan ahead", sub: "Next 30 days, goals and big purchases", run: { router.select(.plan) }),
        ]
    }
}

/// A page link as a glass card (".mrow"): icon, title, note, chevron.
private struct MoreRowCard: View {
    var icon: String
    var title: String
    var sub: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(icon).font(.system(size: 20)).frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(2)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Tok.sub)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 14).padding(.horizontal, 18)
            .frame(minHeight: 56)
            .glassCard(padding: 0, radius: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
    }
}
