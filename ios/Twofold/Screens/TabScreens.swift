import SwiftUI

// The Budget, Savings and More tabs' first pages (Duo5HomeBudget, Duo5HomeSavings,
// Duo5HomeMore). On the open Duo they sit in the right half beside the still scene
// (`halfPane`) and scroll on their own; folded they fill the phone with the same column.

// MARK: - Shared pieces (private to these three tabs)

/// The column a tab's first page scrolls in: 14pt between blocks, 18pt from the top.
/// Open Duo (right half): 16pt on the left, 8pt beside the rail strip, as on the boards.
@MainActor
private struct TabPane<Content: View>: View {
    /// Side margin when folded.
    var side: CGFloat = 16
    @ViewBuilder var content: Content
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(.leading, side)
                .padding(.trailing, halfPane ? 8 : side)
                .padding(.top, 18)
                .padding(.bottom, 24 + barInset)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// Folded pages' big title ("More", 28pt, as on Fold5More).
private struct TabBigTitle: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28).foregroundStyle(Tok.text)
            .padding(.horizontal, 4).padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The boards' glass pills in their exact sizes (".gg", ".go", ".gb" with inline sizes):
/// height, font size and side padding vary per use, the fill is the shared GlowFill.
private struct TabPillStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var height: CGFloat = 44
    var size: CGFloat = 14
    var pad: CGFloat = 16
    var full = false

    func makeBody(configuration: Configuration) -> some View {
        TabPillBody(configuration: configuration, kind: kind, height: height, size: size, pad: pad, full: full)
    }

    private struct TabPillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let height: CGFloat
        let size: CGFloat
        let pad: CGFloat
        let full: Bool
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(size, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(textColor)
                .padding(.horizontal, pad)
                .frame(minHeight: height)
                .frame(maxWidth: full ? .infinity : nil)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.95 : 1)
                .animation(Motion.quick, value: configuration.isPressed)
        }

        private var textColor: Color {
            switch kind {
            case .primary: return Tok.primaryText
            case .glass: return Color.dyn(0xF4FFF9, 0x16201B)
            case .outline: return Color.dyn(0xE6FFF3, 0x14523F)
            case .danger: return Tok.hot
            }
        }
    }
}

/// The boards' small chip (".chip" at 34pt, 13pt type, 12pt sides). Lit when picked.
private struct TabChip: View {
    var label: String
    var on: Bool
    var action: () -> Void

    private static let offText = Color.dyn(0xD6DEDA, 0x2C3A33)
    private static let offTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.09, paper: 1)
    private static let offBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    private static let offBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.14)

    var body: some View {
        Button(action: action) {
            Text(label).font(.geist(13, .medium)).lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .foregroundStyle(on ? Tok.onLit : TabChip.offText)
                .background { fill }
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var fill: some View {
        if on {
            Capsule().fill(Tok.litGradient)
                .overlay {
                    // Paper: the ink chip is lit from below with mint (Night: a soft outer glow).
                    Capsule().fill(LinearGradient(colors: [.clear, Color.dyn(0xA0F5D2, 0xA0F5D2, night: 0, paper: 0.45)],
                                                  startPoint: .center, endPoint: .bottom))
                }
                .shadow(color: Tok.glow.opacity(0.3), radius: 10)
        } else {
            Capsule().fill(LinearGradient(colors: [TabChip.offTop, TabChip.offBottom], startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(TabChip.offBorder, lineWidth: 1))
        }
    }
}

// MARK: - Budget

/// Budget (Duo5HomeBudget): "Budget · December" with Reports, the limit card for the picked
/// category (− / + in steps of 50, move money in from another category, Save limit, the
/// 3-month average, rename or regroup, delete), then Left to assign (or Unbudgeted) with the
/// 50/30/20 check, the groups with their bars, New category and Rollover. With many
/// categories the groups fold and search and All / Over budget / Near limit show.
/// Two edits to one limit (one of you offline): "Two edits to one limit" at the top, pick one.
@MainActor
struct BudgetView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @State private var sel: String?
    @State private var search = ""
    @State private var filter: BudgetFilter = .all
    @State private var open: Set<String> = ["needs", "wants"]
    /// nil: shown when the budget style is 50/30/20; the 50/30/20 button flips it.
    @State private var showStyle: Bool?
    /// Conflicts picked here: they stay as a done card (with what was kept) while you're on the tab.
    @State private var kept: [BudgetKept] = []

    /// Above this many categories the groups fold and search and filters show.
    private static let foldAt = 12

    var body: some View {
        if let L = store.ledger() {
            ScrollViewReader { proxy in
                TabPane {
                    conflicts(L)
                    // Picking a category scrolls here, so its limit card shows under the title.
                    titleRow(L).id("budget-limit")
                    if let row = selectedRow(L) {
                        BudgetLimitCard(L: L, row: row)
                            .id(row.id)
                            .rise(0)
                    }
                    listCard(L).rise(1)
                }
                .onChange(of: sel) { _, id in
                    // A category with two edits to its limit shows the pick-one card first.
                    let target: String = store.limitConflicts.contains { $0.cat == id } ? "budget-conflicts" : "budget-limit"
                    withAnimation(Motion.spring) { proxy.scrollTo(target, anchor: .top) }
                }
                .onChange(of: store.limitConflicts.map(\.cat)) { _, cats in
                    if cats.contains(where: { c in !kept.contains { $0.id == c } }) {
                        withAnimation(Motion.spring) { proxy.scrollTo("budget-conflicts", anchor: .top) }
                    }
                }
                .onDisappear { kept = [] }
            }
        }
    }

    private func selectedRow(_ L: Ledger) -> BudgetRow? {
        if let sel, let r = L.rows.first(where: { $0.id == sel }) { return r }
        return L.rows.first
    }

    private func pick(_ id: String) {
        withAnimation(Motion.quick) { sel = id }
    }

    // MARK: Title

    /// "Budget · December" (18pt) with the Reports pill (40pt), 4pt in from the column.
    private func titleRow(_ L: Ledger) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text("Budget · \(L.monthName)").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Reports") { router.open(.reports) }
                .buttonStyle(TabPillStyle(height: 40, size: 14, pad: 16))
        }
        .padding(.horizontal, 4).padding(.top, 4)
    }

    // MARK: Two edits to one limit

    @ViewBuilder private func conflicts(_ L: Ledger) -> some View {
        let live: [LimitConflict] = store.limitConflicts
        let done: [BudgetKept] = kept.filter { k in !live.contains { $0.cat == k.id } }
        if !live.isEmpty || !done.isEmpty {
            Text("Two edits to one limit").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                .padding(.horizontal, 4).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
                .id("budget-conflicts")
            ForEach(live) { c in
                BudgetConflictCard(L: L, conflict: c, keptMine: nil) { mine in
                    withAnimation(Motion.spring) {
                        kept.removeAll { $0.id == c.cat }
                        kept.append(BudgetKept(conflict: c, mine: mine))
                        store.resolveLimit(c, keepMine: mine)
                    }
                }
                .rise(0)
            }
            ForEach(done) { k in
                BudgetConflictCard(L: L, conflict: k.conflict, keptMine: k.mine) { _ in }
            }
            Text("Entries never clash: if you both log at once, both entries stay. Only edits to the same thing ask.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    // MARK: Left to assign, groups

    private func styleShown(_ L: Ledger) -> Bool { showStyle ?? (L.budgetStyle == "50/30/20") }

    private func listCard(_ L: Ledger) -> some View {
        let many = isMany(L)
        let ownCats = L.rows.filter { $0.group != .personal }
        let anyShown: Bool = !many || L.rows.contains { keep($0) && matches($0) }
        return VStack(alignment: .leading, spacing: 0) {
            header(L)
            if styleShown(L) {
                styleCheck(L).padding(.top, 18)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            if many { searchAndFilters(L) }
            if ownCats.isEmpty {
                EmptyState(icon: "🏷️", title: "No categories yet",
                           text: "Add what you spend on, like groceries or rent, and give each a monthly limit.",
                           action: (label: "New category", run: { router.form = .newCategory }))
                    .padding(.top, 8)
            }
            ForEach(Catalog.groups, id: \.0) { item in
                groupSection(L, item.0, item.1, many: many)
            }
            if !anyShown {
                Text("No categories match.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 14)
            }
            actions(L).padding(.top, 14)
        }
        .glassCard(padding: 22, radius: 34)
    }

    /// "Left to assign" (zero-based) or "Unbudgeted", the amount (30pt), and the 50/30/20 pill.
    /// The figure comes from your pay: tapping it opens the pay form.
    private func header(_ L: Ledger) -> some View {
        let left = L.leftToAssign
        let lead: String = L.isZeroBased ? "Left to assign" : "Unbudgeted"
        // Only the notes that ask for something (no pay set, over-assigned, money still to give a job).
        let note: String = (L.income == 0 || left != 0) ? L.assignNote : ""
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Button { router.form = .pay(store.me) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lead).font(.geist(16)).foregroundStyle(Tok.sub2)
                        Text(L.money.f(left)).font(.geist(30, .semibold)).foregroundStyle(left < 0 ? Tok.hot : Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .contentTransition(.numericText())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Income \(L.money.f(L.income)), budgeted \(L.money.f(L.totalLimit)), to pots \(L.money.f(L.goalsMonthly)). Opens your pay")
                .frame(maxWidth: .infinity, alignment: .leading)
                let shown = styleShown(L)
                Button("50/30/20") {
                    withAnimation(Motion.spring) { showStyle = !shown }
                }
                .buttonStyle(TabPillStyle(kind: .outline, height: 44, size: 15, pad: 20))
                .accessibilityHint(shown ? "Hides the 50/30/20 check" : "Shows the 50/30/20 check")
            }
            if !note.isEmpty {
                Text(note).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Budget style 50/30/20: what's planned for needs, wants and savings against the guide.
    private func styleCheck(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap("50 / 30 / 20 check")
            ForEach(L.styleBands) { b in styleBand(b, L) }
        }
    }

    private func styleBand(_ b: StyleBand, _ L: Ledger) -> some View {
        let income = L.income
        let share: Double = income > 0 ? b.amount / income : 0
        let pct = Int((share * 100).rounded())
        let guide = Int(b.guide * 100)
        let over: Bool = b.name != "Savings" && share > b.guide + 0.005
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(b.name).font(.geist(15)).foregroundStyle(Tok.text)
                Text("\(pct)% · guide \(guide)%").font(.geist(13)).foregroundStyle(over ? Tok.hot : Tok.sub)
                Spacer(minLength: 8)
                Text(L.money.num(b.amount)).font(.geist(13)).foregroundStyle(Tok.sub)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    GlowBar(ratio: Money.pct(share), hot: over, height: 6)
                    Rectangle().fill(Tok.text).frame(width: 2, height: 12)
                        .offset(x: g.size.width * b.guide - 1)
                }
                .frame(height: 12)
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(b.name): \(L.money.f(b.amount)), \(pct)% of income. Guide \(guide)%")
    }

    private func isMany(_ L: Ledger) -> Bool { L.rows.count > BudgetView.foldAt }

    private func isOver(_ r: BudgetRow) -> Bool { r.left < 0 }
    private func isNear(_ r: BudgetRow) -> Bool { r.left >= 0 && r.ratio > 0.85 }

    private func keep(_ r: BudgetRow) -> Bool {
        switch filter {
        case .all: return true
        case .over: return isOver(r)
        case .near: return isNear(r)
        }
    }

    private func matches(_ r: BudgetRow) -> Bool {
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || r.name.localizedCaseInsensitiveContains(q)
    }

    private func count(_ f: BudgetFilter, _ L: Ledger) -> Int {
        switch f {
        case .all: return L.rows.count
        case .over: return L.rows.filter { isOver($0) }.count
        case .near: return L.rows.filter { isNear($0) }.count
        }
    }

    /// Many categories: the search field (44pt) and All · n / Over budget · n / Near limit · n.
    private func searchAndFilters(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SearchField(text: $search, prompt: "Search \(L.rows.count) categories")
                .accessibilityLabel("Search categories")
            FlowRow(spacing: 6) {
                ForEach(BudgetFilter.allCases, id: \.self) { f in
                    TabChip(label: "\(f.rawValue) · \(count(f, L))", on: filter == f) {
                        withAnimation(Motion.quick) { filter = f }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Show")
        }
        .padding(.top, 14)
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
                    .padding(.top, 6)
            } else {
                Cap(title).padding(.top, 18)
                    .accessibilityValue(sum)
            }
            if isOpen {
                ForEach(shown) { r in rowButton(r, L) }
            }
        }
    }

    /// A folding group (".grp"): chevron, name with its count under it, spent of limit.
    private func foldButton(_ g: CatGroup, title: String, count: Int, sum: String, isOpen: Bool) -> some View {
        Button {
            withAnimation(Motion.quick) {
                if open.contains(g.rawValue) { _ = open.remove(g.rawValue) } else { _ = open.insert(g.rawValue) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.text)
                    .frame(width: 14, height: 14)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    Text("\(count) categor\(count == 1 ? "y" : "ies")").font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(sum).font(.geist(13, .medium)).foregroundStyle(Tok.sub).lineLimit(1).fixedSize()
            }
            .padding(.vertical, 7)
            .frame(minHeight: 51)
            .overlay(alignment: .top) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isOpen ? "Open" : "Folded")
        .accessibilityHint(isOpen ? "Folds the group" : "Opens the group")
    }

    private func rowButton(_ r: BudgetRow, _ L: Ledger) -> some View {
        let selected: Bool = selectedRow(L)?.id == r.id
        let conflict: Bool = store.limitConflicts.contains { $0.cat == r.id }
        return Button { pick(r.id) } label: {
            BudgetRowLabel(row: r, money: L.money, conflict: conflict)
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint("Shows its limit above the list")
    }

    /// New category and Rollover (44pt glass pills).
    private func actions(_ L: Ledger) -> some View {
        let rollOn = L.household.rollover ?? false
        return FlowRow(spacing: 8) {
            Button("New category") { router.form = .newCategory }
                .buttonStyle(TabPillStyle(height: 44, size: 14, pad: 16))
            Button(rollOn ? "Rollover on" : "Rollover off") {
                store.updateHousehold(["rollover": !rollOn])
            }
            .buttonStyle(TabPillStyle(height: 44, size: 14, pad: 16))
            .accessibilityHint(rollOn ? "Unspent money carries into next month. Double-tap to turn off." : "Double-tap to carry unspent money into next month.")
        }
    }
}

fileprivate enum BudgetFilter: String, CaseIterable {
    case all = "All", over = "Over budget", near = "Near limit"
}

/// A conflict picked on this screen, kept as a done card.
private struct BudgetKept: Identifiable {
    var conflict: LimitConflict
    var mine: Bool
    var id: String { conflict.cat }
}

/// One category as on the board: name and "of 7,500", then the bar (its length is what's
/// spent against the limit, at most 80% of the row) with what's spent beside it. Red past 90%.
private struct BudgetRowLabel: View {
    var row: BudgetRow
    var money: Money
    var conflict: Bool

    private static let spentColor = Color.dyn(0xCFEFE2, 0x2C3A33)

    var body: some View {
        let over = row.left < 0
        let hot = row.ratio > 0.9
        let fraction: CGFloat = CGFloat(min(0.8, max(0, row.ratio) * 0.8))
        let leftText: String = over ? money.f(-row.left) + " over" : money.f(row.left) + " left"
        let detail: String = "\(money.f(row.spent)) of \(money.f(row.avail)) · " + leftText
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(row.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                // Rollover on: what came over from last month.
                if abs(row.carry) >= 1 {
                    Text("rolled \(row.carry > 0 ? "+" : "")\(money.num(row.carry))").font(.geist(11)).foregroundStyle(Tok.sub)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(conflict ? "● Two edits, pick one" : "of \(money.num(row.avail))")
                    .font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            GeometryReader { g in
                HStack(spacing: 10) {
                    GrowFill(ratio: 1, style: hot ? Tok.hotGradient : Tok.accentGradient)
                        .frame(width: g.size.width * fraction, height: 6)
                    Text(money.num(row.spent)).font(.geist(13)).foregroundStyle(hot ? Tok.hot : BudgetRowLabel.spentColor)
                        .lineLimit(1).fixedSize()
                }
                .frame(height: g.size.height)
            }
            .frame(height: 17)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.name), \(detail)" + (conflict ? ", two edits to its limit, pick one" : ""))
    }
}

/// The limit card for the picked category: steps of 50 with round − and +, move money in
/// from another category, Save limit, the 3-month average (tap it to use it), rename or
/// regroup (its sheet) and delete.
@MainActor
private struct BudgetLimitCard: View {
    var L: Ledger
    var row: BudgetRow
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// nil: unchanged (shows the saved limit).
    @State private var limit: Double?
    @State private var moveFrom = ""
    @State private var moveText = ""
    @State private var saved = false
    @State private var deleting = false
    @State private var burst = 0
    @State private var burstOn = false

    private static let pillTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 0.65)
    private static let pillBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.37)
    private static let pillBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.138)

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
            moveIn
            saveButton.padding(.top, 12)
            averageLine.padding(.top, 10)
            if !lock {
                HStack(spacing: 8) {
                    Button("Rename or move group") { router.form = .budget(row.id) }
                        .buttonStyle(TabPillStyle(height: 40, size: 13, pad: 26, full: true))
                    Button("Delete") { deleting = true }
                        .buttonStyle(TabPillStyle(kind: .danger, height: 40, size: 13, pad: 16))
                        .accessibilityLabel("Delete \(row.name)")
                }
                .padding(.top, 10)
            }
        }
        .glassCard(padding: 20, radius: 34)
        .confirmationDialog("Delete \(row.name)?", isPresented: $deleting, titleVisibility: .visible) {
            deleteActions
        } message: {
            Text(usageText)
        }
    }

    /// − [ AED 1,400 ] +  (52pt round glass buttons around the value pill).
    private var stepper: some View {
        HStack(spacing: 10) {
            RoundButton(icon: "minus", label: "Lower by \(L.money.f(50))") { step(-50) }
            Text(L.money.f(value)).font(.geist(24, .medium)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                .background {
                    Capsule().fill(LinearGradient(colors: [BudgetLimitCard.pillTop, BudgetLimitCard.pillBottom], startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(BudgetLimitCard.pillBorder, lineWidth: 1))
                }
                .accessibilityLabel("Limit \(L.money.f(value))")
            RoundButton(icon: "plus", label: "Raise by \(L.money.f(50))") { step(50) }
        }
    }

    @ViewBuilder private var moveIn: some View {
        let from: [BudgetRow] = Array(L.rows.filter { $0.id != row.id && $0.left > 0 }.sorted { $0.left > $1.left }.prefix(3))
        if !from.isEmpty {
            Cap("Move money in from").padding(.top, 14)
            FlowRow(spacing: 6) {
                ForEach(from) { r in
                    TabChip(label: "\(r.name) · \(L.money.num(r.left)) left", on: moveFrom == r.id) {
                        withAnimation(Motion.quick) { moveFrom = moveFrom == r.id ? "" : r.id }
                        saved = false
                    }
                }
            }
            .padding(.top, 8)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Move money in from")
            if !moveFrom.isEmpty {
                // How much to move (200 unless you type another amount).
                TextField("", text: $moveText, prompt: Text("Amount to move (200)").foregroundStyle(Tok.sub))
                    .keyboardType(.decimalPad)
                    .font(.geist(14)).foregroundStyle(Tok.text)
                    .padding(.horizontal, 16).frame(minHeight: 40)
                    .background(Capsule().fill(Tok.field).overlay(Capsule().strokeBorder(Tok.fieldBorder, lineWidth: 1)))
                    .keyboardDoneBar()
                    .padding(.top, 8)
                    .accessibilityLabel("Amount to move")
                    .transition(.opacity)
            }
            Text(moveFrom.isEmpty
                 ? "Optional. Tap one to move \(L.money.f(200)) in."
                 : "\(L.money.f(moveAmount)) comes off \(L.categoryName(moveFrom)) and goes on top of this one when you save.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Save limit (the primary pill); "Limit saved" with a burst once saved.
    private var saveButton: some View {
        GlowButton(saved && !dirty ? "Limit saved" : "Save limit", kind: .primary, full: true) { save() }
            .overlay {
                if !reduce {
                    Capsule().stroke(Tok.glow, lineWidth: 2)
                        .scaleEffect(burstOn ? 1.12 : 1)
                        .opacity(burstOn ? 0 : (burst > 0 ? 0.9 : 0))
                        .allowsHitTesting(false)
                }
            }
            .sensoryFeedback(.success, trigger: burst)
    }

    private var averageLine: some View {
        let avg = L.average(of: row.id)
        return Button {
            withAnimation(Motion.quick) { limit = avg }
            saved = false
        } label: {
            Text("3-month average \(L.money.f(avg)) · tap a category below to change it")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("3-month average \(L.money.f(avg))")
        .accessibilityHint("Sets the limit to the 3-month average")
    }

    private func step(_ d: Double) {
        withAnimation(Motion.quick) { limit = max(0, value + d) }
        saved = false
    }

    private func save() {
        if limit != nil && value != current { store.setBudget(row.id, value) }
        if !moveFrom.isEmpty {
            // Never more than the other category's limit (as the Mac).
            let mv = min(moveAmount, L.household.budgets[moveFrom] ?? 0)
            if mv > 0 { store.moveBudget(from: moveFrom, to: row.id, amount: mv) }
        }
        withAnimation(Motion.quick) {
            limit = nil
            moveFrom = ""
            moveText = ""
            saved = true
        }
        burst += 1
        burstOn = false
        if !reduce {
            DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.8)) { burstOn = true } }
        }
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

/// Two changes to one limit (made while one of you was offline): both choices as rows, pick
/// one (Duo5StatesConflict). Once picked: what was kept, in the caption colour.
@MainActor
private struct BudgetConflictCard: View {
    var L: Ledger
    var conflict: LimitConflict
    /// nil: not picked yet; true / false: your change / theirs was kept.
    var keptMine: Bool?
    var onPick: (Bool) -> Void

    private static let bodyColor = Color.dyn(0xBAC3BE, 0x46504A)
    private static let rowText = Color.dyn(0xD6DEDA, 0x2C3A33)

    var body: some View {
        let c = conflict
        let cat = L.categoryName(c.cat)
        let them = L.name(c.theirs.by)
        VStack(alignment: .leading, spacing: 0) {
            Text("You and \(them) both changed the \(cat) limit while one of you was offline. Pick the one to keep.")
                .font(.geist(14)).foregroundStyle(BudgetConflictCard.bodyColor)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                choice("Your change", sub: "\(L.name(c.mine.by)) · \(when(c.mine.at))",
                       amount: L.money.f(c.mine.v), on: keptMine == true) { onPick(true) }
                choice("\(them)’s change", sub: "\(them) · \(when(c.theirs.at))",
                       amount: L.money.f(c.theirs.v), on: keptMine == false) { onPick(false) }
            }
            .padding(.top, 12)
            .disabled(keptMine != nil)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(cat) limit")
            if let mine = keptMine {
                Text(mine ? "Kept your \(L.money.f(c.mine.v)). \(them) sees the change too."
                          : "Kept \(them)’s \(L.money.f(c.theirs.v)). \(them) sees the change too.")
                    .font(.geist(14)).foregroundStyle(Tok.cap)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
                    .transition(.opacity)
            }
        }
        .glassCard(padding: 18, radius: 34)
    }

    private func when(_ d: Date) -> String {
        DateKit.cal.isDateInToday(d)
            ? d.formatted(date: .omitted, time: .shortened)
            : d.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }

    /// A choice (".mrow" with role radio): title and who · when, the amount on the right.
    private func choice(_ title: String, sub: String, amount: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15, .medium)).foregroundStyle(on ? Tok.text : BudgetConflictCard.rowText)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(.geist(16, .semibold)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 50)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.05))
                    .opacity(on ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "" : "Keeps this limit")
    }
}

// MARK: - Savings

/// Savings (Duo5HomeSavings): what's saved in the pots with what moved in this month, a card
/// per pot (tap: Savings pots, where you deposit and withdraw), round-ups ready to move, and
/// Net worth. New pot sits under the cards.
@MainActor
struct SavingsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    /// The pot Savings pots opens on (shared with PotsView).
    @AppStorage(PotKit.selectionKey) private var selId = ""

    private static let amountColor = Color.dyn(0xBAC3BE, 0x46504A)
    private static let track = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 0.57)
    private static let barStart = Color.dyn(0x9FE8CF, 0x2B8C6B)

    var body: some View {
        if let L = store.ledger() {
            TabPane {
                if !halfPane { TabBigTitle(text: "Savings") }
                summary(L).rise(0)
                PotsRoundUpCard(L: L)
                if L.goals.isEmpty {
                    EmptyState(icon: "🛟", title: "No pots yet",
                               text: "Make a pot for each thing you save for, like an emergency fund or a trip.",
                               action: (label: "Make a pot", run: { router.form = .pot(nil) }))
                        .glassCard(padding: 18, radius: 34)
                        .rise(1)
                } else {
                    ForEach(Array(L.goals.enumerated()), id: \.element.id) { i, g in
                        potCard(g, L).rise(i + 1)
                    }
                }
                worthCard(L).rise(L.goals.count + 1)
                if !L.goals.isEmpty {
                    Button("New pot") { router.form = .pot(nil) }
                        .buttonStyle(TabPillStyle(height: 44, size: 14, pad: 16))
                }
            }
        }
    }

    /// "Saved in your pots", the total (36pt), what moved in this month and round-ups.
    private func summary(_ L: Ledger) -> some View {
        let moved = L.movedIntoPotsThisMonth
        let roundOn = L.household.roundUps ?? false
        let movedText: String = moved >= 0 ? "\(L.money.f(moved)) moved in this month" : "\(L.money.f(-moved)) taken out this month"
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Saved in your pots")
            Text(L.money.f(L.inPots)).font(.geist(36, .semibold)).tracking(em: -0.02, size: 36).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(.top, 6)
            Text(movedText + " · round-ups \(roundOn ? "on" : "off")").font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
        .glassCard(padding: 20, radius: 34)
    }

    /// One pot: emoji and name (16pt), saved of target (13pt), the 8pt bar.
    private func potCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let r: Double = g.target > 0 ? min(1, saved / g.target) : 0
        return Button {
            selId = g.id
            router.open(.pots)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    Text("\(SavingsView.emoji(g.name)) \(g.name)").font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(L.money.f(saved)) of \(L.money.num(g.target))").font(.geist(13)).foregroundStyle(SavingsView.amountColor)
                        .lineLimit(1).fixedSize()
                        .padding(.top, 1)
                }
                ZStack(alignment: .leading) {
                    Capsule().fill(SavingsView.track)
                    GrowFill(ratio: r, style: LinearGradient(colors: [SavingsView.barStart, Color(hex: 0xD8F59A)], startPoint: .leading, endPoint: .trailing))
                }
                .frame(height: 8)
                .padding(.top, 12)
            }
            .padding(.vertical, 16).padding(.horizontal, 18)
            .glassCard(padding: 0, radius: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(g.name), \(L.money.f(saved)) of \(L.money.f(g.target)), \(PotKit.status(g, L))")
        .accessibilityHint("Opens Savings pots to deposit or withdraw")
        .accessibilityAddTraits(.isButton)
    }

    /// Net worth · AED 312,400 (16pt semibold), "Assets, investments, gains", and ›.
    private func worthCard(_ L: Ledger) -> some View {
        Button { router.open(.worth) } label: {
            HStack(spacing: 14) {
                Text("📈").font(.system(size: 20)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Net worth · \(L.money.f(L.netWorth))").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text("Assets, investments, gains").font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("›").font(.geist(16)).foregroundStyle(Tok.sub).accessibilityHidden(true)
            }
            .padding(.vertical, 16).padding(.horizontal, 18)
            .glassCard(padding: 0, radius: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
    }

    /// The boards give each pot an emoji; pots only have a name, so pick one from it.
    private static func emoji(_ name: String) -> String {
        let n = name.lowercased()
        let table: [([String], String)] = [
            (["emergency", "rainy", "buffer", "safety"], "🛟"),
            (["house", "home", "deposit", "flat", "apartment"], "🏡"),
            (["school", "fees", "tuition", "education", "uni"], "🎒"),
            (["trip", "travel", "holiday", "summer", "vacation", "getaway"], "🏖️"),
            (["car", "vehicle"], "🚗"),
            (["wedding", "ring"], "💍"),
            (["baby", "kid"], "🍼"),
            (["eid", "gift", "christmas", "birthday"], "🎁"),
            (["laptop", "phone", "tech", "computer"], "💻"),
            (["health", "medical", "dental"], "🩺"),
        ]
        for (words, e) in table where words.contains(where: { n.contains($0) }) { return e }
        return "🫙"
    }
}

// MARK: - More

/// More: Activity, Accounts, Reports, Us two and Settings. Open Duo (Duo5HomeMore):
/// "Everything else" and a glass card per page. Folded and upright (Fold5More, Up5More):
/// "More", one card of rows with icon tiles, and where Bills, Debt, Pots and Net worth live.
@MainActor
struct MoreView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane

    var body: some View {
        if let L = store.ledger() {
            if halfPane {
                TabPane {
                    Text("Everything else").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                        .padding(.horizontal, 4).padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(rows(L).enumerated()), id: \.offset) { i, r in
                        MoreCardRow(icon: r.icon, title: r.title, sub: r.sub, action: r.run).rise(i)
                    }
                }
            } else {
                TabPane(side: 18) {
                    TabBigTitle(text: "More")
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(rows(L).enumerated()), id: \.offset) { _, r in
                                MoreTileRow(icon: r.icon, title: r.title, sub: r.sub, action: r.run)
                            }
                        }
                        .padding(.vertical, 6).padding(.horizontal, 12)
                        .glassCard(padding: 0, radius: 34)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("More pages")
                        .rise(0)
                        Text("Bills and Debt live under Plan ahead. Pots and Net worth live under Savings.")
                            .font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 6).padding(.top, 12)
                    }
                }
            }
        }
    }

    private typealias MoreRow = (icon: String, title: String, sub: String, run: () -> Void)

    /// The five pages. Open: the board's fuller notes; folded: the shorter ones.
    private func rows(_ L: Ledger) -> [MoreRow] {
        let n = L.accounts.count
        let accts: String = halfPane ? "Balances, cards, balance history"
            : "\(n) account\(n == 1 ? "" : "s"), balance history"
        let us: String = halfPane ? "Pay, pocket money, settle up, money date" : "Pay, pocket money, settle up"
        let settings: String = halfPane ? "Names, currency, budget style, Night or Paper" : "Names, currency, Night or Paper"
        return [
            (icon: "🧾", title: "Activity", sub: "Search, filters, import a statement", run: { router.open(.activity(account: nil)) }),
            (icon: "🏦", title: "Accounts", sub: accts, run: { router.open(.accounts) }),
            (icon: "📊", title: "Reports", sub: "Where the money went", run: { router.open(.reports) }),
            (icon: "🤝", title: "Us two", sub: us, run: { router.open(.us) }),
            (icon: "⚙️", title: "Settings", sub: settings, run: { router.open(.settings) }),
        ]
    }
}

/// Open Duo: a page link as its own glass card (26pt corners): emoji, title, note, chevron.
private struct MoreCardRow: View {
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
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color(hex: 0x9AA39F))
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 14).padding(.horizontal, 18)
            .glassCard(padding: 0, radius: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
    }
}

/// Folded: a page row (".mrow", 50pt) with its icon tile (".ti", 36pt), title, note and ›.
private struct MoreTileRow: View {
    var icon: String
    var title: String
    var sub: String
    var action: () -> Void

    private static let titleColor = Color.dyn(0xD6DEDA, 0x2C3A33)
    private static let tileTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1)
    private static let tileBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    private static let tileBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(icon).font(.system(size: 17))
                    .frame(width: 36, height: 36)
                    .background {
                        let s = RoundedRectangle(cornerRadius: 12, style: .continuous)
                        s.fill(LinearGradient(colors: [MoreTileRow.tileTop, MoreTileRow.tileBottom], startPoint: .top, endPoint: .bottom))
                            .overlay(s.strokeBorder(MoreTileRow.tileBorder, lineWidth: 1))
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15, .medium)).foregroundStyle(MoreTileRow.titleColor).lineLimit(1)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("›").font(.geist(15, .medium)).foregroundStyle(Tok.sub).accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 50)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityElement(children: .combine)
    }
}
