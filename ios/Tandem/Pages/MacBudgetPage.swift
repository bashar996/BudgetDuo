import SwiftUI

/// Budget (board MacBudget, Round 29): every jar as glass, the picked jar on the right, both
/// rents as their own cards and the bills on a line by date.
/// - The main column: left to spend this month (the bar with today's mark; click it for the
///   month); the jars, 4 across (more when there are many, with search and filters): the weekly
///   jar first, one per budget item, the Subscriptions jar (it opens Subscriptions), then pocket
///   money, each filled to what's left with its daily amount under it; the Rent jar (your own
///   rent only) and Parents' rent (counted with the bills, never a jar), each opening its page;
///   the bills this month on a line by date (click one for it; List shows the checklist with
///   hold to Pay, the tick that marks one not paid with Undo, and the debt payments).
/// - Jar to jar: drag one jar onto another to move 100 (the same move as "Move 100 in from"),
///   or click a tile under "Move 100 in from", or right-click a jar › Move 100 to.
/// - The right column: the picked jar (the big jar with today's line dashed across it, what's
///   left of its limit and a day, the pace), Move 100 in from, its recent spending (click one to
///   edit it), Edit jar (the limit panel); the weekly jar's weeks and how a week that went over
///   or under carries on; a bill (hold to pay, its amount when it changes, its payments); the
///   debt payments and Extra to debt; or the month (where the money goes, left to assign with
///   the 50/30/20 check, month end, pocket money, savings pots, every category with search and
///   filters and New category). Two edits to one limit: the pick-one cards top it.
/// - ← → ↑ ↓ move through the jars and bills once the jars have focus.
@MainActor
struct MacBudgetPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("tandem.budget.weekMode") private var modeRaw = MacBlendMode.spread.rawValue
    /// The bills as a checklist under the line.
    @AppStorage("tandem.budget.billList") private var billList = false
    /// nil: the jar that most needs a look.
    @State private var sel: MacBlendSel?
    /// The weekly jar's categories show (Edit jar on the weekly jar).
    @State private var editing = false
    /// Search and filter in the details' category cards.
    @State private var search = ""
    @State private var filter: MacBudFilter = .all
    /// Search and filter above the jars (many items).
    @State private var jarSearch = ""
    @State private var jarFilter: MacBudFilter = .all
    /// nil: shown when the budget style is 50/30/20.
    @State private var showStyle: Bool?
    @State private var kept: [MacBudKept] = []
    @State private var moveNote: String?
    /// The details' amount being typed: a bill's this month, or the extra to debt.
    @State private var typed = AmountEntry()
    /// The jar a dragged jar is over.
    @State private var dropOn: String?
    @FocusState private var gridFocus: Bool

    /// Above this many jars search and filters show.
    private static let manyAt = 12
    /// What a dragged jar carries: "jar:" and its id.
    private static let dragTag = "jar:"

    private var mode: MacBlendMode { MacBlendMode(rawValue: modeRaw) ?? .spread }

    var body: some View {
        if let L = store.ledger() {
            let B = MacBlend(L, mode: mode, subsSpent: subsJar(L).gone)
            let many: Bool = tiles(B).count > 8
            MacScreen(title: "Budget", cap: L.monthName, glow: PageGlow.green, minHeight: minHeight(B), fill: !many) {
                HStack(spacing: 8) {
                    MacSubChip(.payday, text: MacBKPayday.chip(L))
                    GlowButton("+ Jar", compact: true, height: 38, fontSize: 14, hPad: 16) { router.open(.category) }
                        .help("New category: its own jar, the weekly jar or a bill")
                        .accessibilityLabel("New category")
                }
            } content: {
                MacBKNarrow { narrow in
                    MacColumns([.flex(1, min: 460), .fixed(narrow ? 272 : 316)], spacing: MacScreenMetrics.gap) {
                        mainColumn(L, B, narrow: narrow)
                        MacBKFitScroll(alignment: .top) {
                            sideColumn(L, B, narrow: narrow)
                        }
                    }
                }
            }
        }
    }

    /// The Subscriptions jar this month, as the Subscriptions page works it out.
    private func subsJar(_ L: Ledger) -> MacSubJarMonth {
        MacSubPlan.jarMonth(L, rows: MacSubPlan.rows(L))
    }

    /// Tall enough for two rows of jars, the rent cards and the bills (with the checklist when
    /// it's open); below it the page scrolls.
    private func minHeight(_ B: MacBlend) -> CGFloat {
        let rows: CGFloat = CGFloat(max(1, (tiles(B).count + 3) / 4))
        let list: CGFloat = billList ? CGFloat(max(1, B.items.count)) * 66 : 0
        return 96 + 14 + 24 + rows * 172 + 14 + 84 + 14 + 150 + list
    }

    // MARK: Picking

    /// The picked thing, or the jar that most needs a look: the first one Over, then the first
    /// one Spending fast, otherwise the first jar. The month when there are no jars.
    private func current(_ B: MacBlend) -> MacBlendSel {
        if let s = sel, B.has(s) { return s }
        if let j = B.jars.first(where: { B.gauge($0).pace == .over }) { return .jar(j.id) }
        if let j = B.jars.first(where: { B.gauge($0).pace == .fast }) { return .jar(j.id) }
        if let j = B.jars.first { return .jar(j.id) }
        if B.weekly != nil { return .week }
        return .month
    }

    private func pick(_ s: MacBlendSel) {
        MacMotion.run(reduce, Motion.quick) {
            sel = s
            editing = false
            search = ""
            filter = .all
            moveNote = nil
        }
    }

    private func conflicted(_ id: String) -> Bool { store.limitConflicts.contains { $0.cat == id } }

    /// Everything in order, for the arrow keys: the month, the jars, then the bills.
    private func order(_ B: MacBlend) -> [MacBlendSel] {
        var out: [MacBlendSel] = [.month]
        for t in tiles(B) {
            switch t {
            case .jar(let j): out.append(j.weekly ? .week : .jar(j.id))
            case .subs: break
            }
        }
        for item in B.items {
            switch item {
            case .bill(let b): out.append(.bill(b.id))
            case .debt: out.append(.debt)
            }
        }
        return out
    }

    private func step(_ d: Int, _ B: MacBlend) {
        let all = order(B)
        guard !all.isEmpty else { return }
        let i: Int = all.firstIndex(of: current(B)) ?? 0
        let next: Int = min(max(0, i + d), all.count - 1)
        if next != i { pick(all[next]) }
    }

    // MARK: The main column

    private func mainColumn(_ L: Ledger, _ B: MacBlend, narrow: Bool) -> some View {
        VStack(spacing: 14) {
            headCard(L, B).rise(0)
            jarsCard(L, B, narrow: narrow)
                .frame(maxHeight: .infinity)
                .rise(1)
            rentCards(L).rise(2)
            billsCard(L, B).rise(3)
        }
    }

    /// "3 of 5 paid · AED 4,108 to go", "All paid".
    private func billsHead(_ L: Ledger, _ B: MacBlend) -> String? {
        let n = B.items.count
        if n == 0 { return nil }
        if B.paidCount >= n { return "All paid" }
        return "\(B.paidCount) of \(n) paid · " + L.money.f(B.toGo) + " to go"
    }

    /// "LEFT TO SPEND", what's left (46pt), the bar with today's mark, what's spent "of" what the
    /// jars hold. Click it for the month.
    private func headCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        let g = B.total
        let over = g.left < -0.5
        let big: String = over ? m.num(-g.left) : m.num(g.left)
        let cap: String = over ? "Over this month" : "Left to spend"
        let days = B.monthDaysLeft
        let daysText: String = "\(days) day" + (days == 1 ? "" : "s")
        let perDay: String = over ? "Move money in to cover it" : "About " + m.f(g.perDay) + " a day for " + daysText
        let on = current(B) == .month
        let say: String = "\(L.monthName): \(m.f(abs(g.left))) \(over ? "over" : "left to spend"). \(m.f(g.spent)) spent of \(m.f(g.limit)). Today's mark is at \(Int((g.frac * 100).rounded())) percent. \(perDay)."
        return MacBudCardButton(on: on, action: { pick(.month) }, radius: 24) {
            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Cap(cap)
                    Text(big).font(.geist(46, .semibold)).tracking(em: -0.04, size: 46).monospacedDigit()
                        .foregroundStyle(over ? Tok.hot : Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 11) {
                    MacBudBar(ratio: g.ratio, mark: g.frac, tone: g.pace.tone, big: true)
                    HStack {
                        Text(m.num(g.spent) + " spent")
                        Spacer(minLength: 8)
                        Text("of " + m.num(g.limit))
                    }
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.top, 18)
            }
            .padding(.vertical, 16).padding(.horizontal, 20)
        }
        .help("The month: pay, limits and month end. " + perDay)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(say)
        .accessibilityHint("Shows the month on the right: pay, limits, month end")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Jars

    /// One tile on the grid: a jar (the weekly jar, a budget item, pocket money) or the
    /// Subscriptions jar.
    private enum Tile: Identifiable {
        case jar(MacBlendJar)
        case subs(BudgetRow)
        var id: String {
            switch self {
            case .jar(let j): return j.id
            case .subs(let r): return "subs-" + r.id
            }
        }
    }

    /// The weekly jar first, then one jar per budget item, the Subscriptions jar, pocket money.
    /// While searching or filtering, only the matching jars.
    private func tiles(_ B: MacBlend) -> [Tile] {
        let look = looking(B)
        let shown: [MacBlendJar] = shownJars(B)
        var out: [Tile] = []
        if !look, let w = B.weekly { out.append(.jar(w)) }
        out += shown.filter { !$0.personal }.map { Tile.jar($0) }
        if !look, let r = B.subsRow { out.append(.subs(r)) }
        out += shown.filter { $0.personal }.map { Tile.jar($0) }
        return out
    }

    private func looking(_ B: MacBlend) -> Bool {
        let many = B.jars.count > MacBudgetPage.manyAt
        let typed = !jarSearch.trimmingCharacters(in: .whitespaces).isEmpty
        return many && (typed || jarFilter != .all)
    }

    private func shownJars(_ B: MacBlend) -> [MacBlendJar] {
        looking(B) ? B.jars.filter { jarKeep($0) } : B.jars
    }

    private func isOver(_ r: BudgetRow) -> Bool { r.left < 0 }
    private func isNear(_ r: BudgetRow) -> Bool { r.left >= 0 && r.ratio > 0.85 }

    private func jarKeep(_ j: MacBlendJar) -> Bool {
        let q = jarSearch.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty && !j.name.localizedCaseInsensitiveContains(q) { return false }
        switch jarFilter {
        case .all: return true
        case .over: return j.cats.contains { isOver($0) }
        case .near: return j.cats.contains { isNear($0) }
        }
    }

    private func jarCount(_ f: MacBudFilter, _ B: MacBlend) -> Int {
        switch f {
        case .all: return B.jars.count
        case .over: return B.jars.filter { j in j.cats.contains { isOver($0) } }.count
        case .near: return B.jars.filter { j in j.cats.contains { isNear($0) } }.count
        }
    }

    /// The jars card: search and filters when there are many, then the grid (4 across, more
    /// when the column is wide and there are many jars).
    @ViewBuilder
    private func jarsCard(_ L: Ledger, _ B: MacBlend, narrow: Bool) -> some View {
        let all: [Tile] = tiles(B)
        if B.jars.isEmpty && B.subsRow == nil && B.weekly == nil {
            EmptyState(icon: "🏷️", title: "No categories yet",
                       text: "Add what you spend on, like groceries or rent, and give each a monthly limit.",
                       action: (label: "New category", run: { router.open(.category) }))
                .glassCard(padding: 23, radius: 24)
        } else {
            VStack(spacing: 10) {
                if B.jars.count > MacBudgetPage.manyAt { jarFinder(B) }
                if all.count > 8 {
                    // Many jars: as many across as fit, the card as tall as its rows.
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: narrow ? 112 : 124), spacing: 6)], spacing: 4) {
                        ForEach(all) { t in
                            tile(L, B, t, narrow: narrow).frame(height: narrow ? 150 : 168)
                        }
                    }
                } else {
                    // Up to two rows of four, sharing the card's height.
                    VStack(spacing: 4) {
                        ForEach(0..<max(1, (all.count + 3) / 4), id: \.self) { r in
                            HStack(spacing: 6) {
                                ForEach(0..<4, id: \.self) { c in
                                    let i = r * 4 + c
                                    if i < all.count {
                                        tile(L, B, all[i], narrow: narrow)
                                    } else {
                                        Color.clear.frame(maxWidth: .infinity)
                                    }
                                }
                            }
                            .frame(minHeight: narrow ? 150 : 168, maxHeight: .infinity)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
                if all.isEmpty {
                    Text("No jars match.").font(.geist(14)).foregroundStyle(Tok.sub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 12).padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { GlassCardBackground(radius: 24) }
            .focusable()
            .focusEffectDisabled()
            .focused($gridFocus)
            .onKeyPress(.rightArrow) { step(1, B); return .handled }
            .onKeyPress(.leftArrow) { step(-1, B); return .handled }
            .onKeyPress(.downArrow) { step(1, B); return .handled }
            .onKeyPress(.upArrow) { step(-1, B); return .handled }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Jars. Drag one onto another to move \(L.money.num(MacBlend.step))")
        }
    }

    private func jarFinder(_ B: MacBlend) -> some View {
        HStack(spacing: 10) {
            SearchField(text: $jarSearch, prompt: "Search \(B.jars.count) jars")
                .accessibilityLabel("Search jars")
            ForEach(MacBudFilter.allCases, id: \.self) { f in
                Chip("\(f.rawValue) · \(jarCount(f, B))", on: jarFilter == f, height: 34, fontSize: 13, hPad: 12) {
                    MacMotion.run(reduce, Motion.quick) { jarFilter = f }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Find jars")
    }

    @ViewBuilder
    private func tile(_ L: Ledger, _ B: MacBlend, _ t: Tile, narrow: Bool) -> some View {
        switch t {
        case .jar(let j): jarTile(L, B, j, narrow: narrow)
        case .subs(let r): subsTile(L, B, r, narrow: narrow)
        }
    }

    /// The jar's size on the grid (the board's 82 × 96; 66 × 77 in a small window).
    private func jarSize(_ narrow: Bool) -> CGSize { narrow ? CGSize(width: 66, height: 77) : CGSize(width: 82, height: 96) }

    /// A jar on the grid: the glass jar filled to what's left (red edge once over; the ring when
    /// picked or when a dragged jar is over it), what's left (or "−120" and "over"), the name and
    /// its daily amount. Click: the jar on the right. Drag onto another jar: move 100.
    private func jarTile(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar, narrow: Bool) -> some View {
        let m = L.money
        let g = B.gauge(j)
        let over: Bool = g.pace == .over
        let s: MacBlendSel = j.weekly ? .week : .jar(j.id)
        let on: Bool = current(B) == s
        let conflict: Bool = j.cats.contains { conflicted($0.id) }
        let big: String = over ? "−" + m.num(g.spent - g.limit) : m.num(g.left)
        let line: String = jarLine(m, g, weekly: j.weekly, conflict: conflict)
        let size = jarSize(narrow)
        let emoji: String = j.weekly ? "🗓️" : Catalog.emoji(j.id)
        let leftSay: String = over ? m.f(g.spent - g.limit) + " over its limit of " + m.f(g.limit)
                                   : m.f(g.left) + " left of " + m.f(g.limit) + (j.weekly ? " this week" : "")
        let daySay: String = (!over && g.limit > 0) ? ", about " + m.f(g.perDay) + " a day" : ""
        let aria: String = j.name + ", " + leftSay + daySay + ". " + g.pace.word + (conflict ? ". Two edits to a limit, pick one" : "")
        return Button { pick(s); gridFocus = true } label: {
            VStack(spacing: 0) {
                MacBKGlassJar(level: g.level, hue: MacBKHue.of(j.id), emoji: emoji, over: over, picked: on,
                              targeted: dropOn == j.id)
                    .frame(width: size.width, height: size.height)
                Text(big).font(.geist(19, .semibold)).tracking(em: -0.02, size: 19).monospacedDigit()
                    .foregroundStyle(over ? Tok.hot : Tok.text)
                    .contentTransition(.numericText())
                    .padding(.top, narrow ? 4 : 8)
                Text(j.name).font(.geist(12.5)).foregroundStyle(Tok.text)
                    .padding(.top, 3)
                Text(line).font(.geist(12)).foregroundStyle(conflict || over ? Tok.hot : Tok.sub)
                    .padding(.top, 2)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.vertical, 8).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.press)
        .macHover(radius: 20, inset: 0)
        .modifier(MacBKDrag(payload: canGive(j) ? MacBudgetPage.dragTag + j.id : nil))
        .dropDestination(for: String.self) { (items: [String], _: CGPoint) -> Bool in
            dropped(L, B, items, onto: j)
        } isTargeted: { (inside: Bool) in
            if inside { dropOn = j.id } else if dropOn == j.id { dropOn = nil }
        }
        .contextMenu { jarMenu(L, B, j) }
        .help(j.name + ": " + leftSay)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Shows the jar on the right")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// "82 a day", "over", "● Two edits".
    private func jarLine(_ m: Money, _ g: MacBudGauge, weekly: Bool, conflict: Bool) -> String {
        if conflict { return "● Two edits, pick one" }
        if g.limit <= 0 && g.spent <= 0 { return "No limit yet" }
        if g.pace == .over { return "over" + (weekly ? " this week" : "") }
        return m.num(g.perDay) + " a day"
    }

    /// The Subscriptions jar: glass in its colour, what's left of what it holds; it opens
    /// Subscriptions (where a jar that holds less than the subscriptions take is funded).
    private func subsTile(_ L: Ledger, _ B: MacBlend, _ r: BudgetRow, narrow: Bool) -> some View {
        let m = L.money
        let sj = subsJar(L)
        let g = MacBudGauge(limit: sj.limit, spent: B.subsSpent, frac: B.monthFrac, daysLeft: B.monthDaysLeft)
        let over: Bool = g.pace == .over
        let big: String = over ? "−" + m.num(g.spent - g.limit) : m.num(g.left)
        let conflict = conflicted(r.id)
        let line: String = conflict ? "● Two edits, pick one" : (sj.short >= 1 ? "Holds too little" : "Subscriptions pay here")
        let size = jarSize(narrow)
        let state: String = over ? m.f(g.spent - g.limit) + " over" : m.f(g.left) + " left"
        let shortSay: String = sj.short >= 1 ? ". Holds \(m.f(sj.limit)) of the \(m.f(sj.need)) a month your subscriptions take" : ""
        let say: String = "\(r.name) jar, \(state) of \(m.f(g.limit))\(shortSay)"
        return Button { router.go(.subs) } label: {
            VStack(spacing: 0) {
                MacBKGlassJar(level: g.level, hue: MacBKHue.of(MacBlend.subsId), emoji: Catalog.emoji(MacBlend.subsId), over: over)
                    .frame(width: size.width, height: size.height)
                Text(big).font(.geist(19, .semibold)).tracking(em: -0.02, size: 19).monospacedDigit()
                    .foregroundStyle(over ? Tok.hot : Tok.text)
                    .padding(.top, narrow ? 4 : 8)
                Text(r.name).font(.geist(12.5)).foregroundStyle(Tok.text).padding(.top, 3)
                Text(line).font(.geist(12)).foregroundStyle(conflict || sj.short >= 1 ? Tok.hot : Tok.sub).padding(.top, 2)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.vertical, 8).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.press)
        .macHover(radius: 20, inset: 0)
        .help("Open Subscriptions")
        .contextMenu {
            Button("Open Subscriptions") { router.go(.subs) }
            Button("Edit limit") { router.open(.budget(r.id)) }
            Button("Show its entries") {
                MacActivityState.shared.reset()
                MacActivityState.shared.cat = r.id
                router.go(.activity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(say)
        .accessibilityHint("Opens Subscriptions")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func jarMenu(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar) -> some View {
        let m = L.money
        Button("Show it") { pick(j.weekly ? .week : .jar(j.id)) }
        Button(j.personal ? "Edit limit" : "Edit jar") { editJar(j) }
        Button("Show its entries") { showEntries(j) }
        if canGive(j) {
            Menu("Move \(m.num(MacBlend.step)) to") {
                ForEach(movable(B).filter { canTake($0) && $0.id != j.id }) { o in
                    Button(o.name) { move(L, B, from: j, to: o) }
                }
            }
        }
        if canTake(j) {
            Menu("Move \(m.num(MacBlend.step)) in from") {
                ForEach(movable(B).filter { canGive($0) && $0.id != j.id }) { o in
                    Button(o.name) { move(L, B, from: o, to: j) }
                }
                if B.buffer >= MacBlend.step {
                    Button("Bill buffer") { moveFromBuffer(L, to: j) }
                }
            }
        }
    }

    /// Edit jar: one category opens its limit panel; the weekly jar shows its categories.
    private func editJar(_ j: MacBlendJar) {
        if j.cats.count == 1 {
            router.open(.budget(j.cats[0].id))
        } else {
            pick(j.weekly ? .week : .jar(j.id))
            MacMotion.run(reduce, Motion.quick) { editing = true }
        }
    }

    private func showEntries(_ j: MacBlendJar) {
        MacActivityState.shared.reset()
        if j.cats.count == 1 { MacActivityState.shared.cat = j.cats[0].id }
        router.go(.activity)
    }

    // MARK: Jar to jar

    /// A jar can give 100: not pocket money, and a category in it has 100 of limit.
    private func canGive(_ j: MacBlendJar) -> Bool {
        !j.personal && j.id != MacBlend.subsId && j.cats.contains { $0.limit >= MacBlend.step }
    }

    /// A jar can take money in: it has a category.
    private func canTake(_ j: MacBlendJar) -> Bool { !j.cats.isEmpty && j.id != MacBlend.subsId }

    private func dropped(_ L: Ledger, _ B: MacBlend, _ items: [String], onto j: MacBlendJar) -> Bool {
        dropOn = nil
        guard let raw = items.first, raw.hasPrefix(MacBudgetPage.dragTag) else { return false }
        let id = String(raw.dropFirst(MacBudgetPage.dragTag.count))
        guard id != j.id else { return false }
        let from: MacBlendJar? = id == MacBlend.weekId ? B.weekly : B.jars.first { $0.id == id }
        guard let o = from else { return false }
        return move(L, B, from: o, to: j)
    }

    /// Moves 100 of limit from one jar to another (`HouseholdStore.moveBudget`, the same move as
    /// Move money in); the month total stays the same.
    @discardableResult
    private func move(_ L: Ledger, _ B: MacBlend, from o: MacBlendJar, to j: MacBlendJar) -> Bool {
        let m = L.money
        guard canGive(o) else {
            let why: String = o.personal ? "Pocket money stays yours to spend." : "\(o.name) has less than \(m.num(MacBlend.step)) to give."
            MacMotion.run(reduce, Motion.quick) { moveNote = why }
            return false
        }
        guard canTake(j) else { return false }
        moveIn(L, B, from: o, to: j)
        return true
    }

    // MARK: Rents

    /// Both rents as their own cards: the Rent jar (your own rent only) and Parents' rent
    /// (counted with the bills, never a jar). Each opens its page.
    private func rentCards(_ L: Ledger) -> some View {
        let c: RentCards = RentJar.cards(L)
        return HStack(spacing: 14) {
            rentCard(L, c.own)
            parentsCard(L, c)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func rentCard(_ L: Ledger, _ jar: RentJarState?) -> some View {
        let m = L.money
        let line: String
        let say: String
        if let j = jar {
            let lead: String = j.behind > 0 ? "! " + j.status + " · " : (j.dueToday != nil ? "Due today · " : "")
            line = lead + "Next cheque " + RentJar.shortDay(j.next)
            say = "Rent jar, \(m.f(j.inJar)) of \(m.f(j.amt)). \(j.status). Next cheque \(DateKit.dateLabel(j.next))"
        } else {
            line = "Not set up · set it up on its page"
            say = "Rent jar, not set up"
        }
        return Button { router.open(.rentJar) } label: {
            HStack(spacing: 12) {
                Text("🏠").font(.system(size: 26)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Rent jar").font(.geist(14, .semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let j = jar {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(m.num(j.inJar)).font(.geist(14, .semibold)).monospacedDigit()
                                Text("of " + m.num(j.amt)).font(.geist(12)).foregroundStyle(Tok.sub)
                            }
                        }
                    }
                    MacBKBar(level: jar?.level ?? 0, warm: (jar?.behind ?? 0) > 0)
                        .padding(.top, 8).padding(.bottom, 7)
                    Text(line).font(.geist(12)).foregroundStyle((jar?.behind ?? 0) > 0 ? Tok.hot : Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Tok.text)
            .padding(.vertical, 12).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 24) }
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.press)
        .help("Open the Rent jar")
        .contextMenu {
            Button("Open the Rent jar") { router.open(.rentJar) }
            Button(jar == nil ? "Set up the rent jar…" : "Change rent cheques…") { router.open(.rentSetup) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(say)
        .accessibilityHint("Opens the Rent jar")
        .accessibilityAddTraits(.isButton)
    }

    private func parentsCard(_ L: Ledger, _ c: RentCards) -> some View {
        let m = L.money
        let book: ParentsBook? = c.parents
        let row: BillRow? = book.flatMap { b in L.billRows.first { $0.bill.id == b.bill.id } }
        let amount: Double = row?.planned ?? book?.bill.amt ?? 0
        let line: String = parentsLine(L, c)
        let say: String = book.map { b in "Parents’ rent, \(m.f(amount)) a month, \(b.count) of 12 cheques paid. \(line)" } ?? "Parents’ rent, not set up"
        return Button { router.open(.parentsRent) } label: {
            HStack(spacing: 12) {
                Text("🏡").font(.system(size: 26)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Parents’ rent").font(.geist(14, .semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if book != nil {
                            Text(m.num(amount)).font(.geist(14, .semibold)).monospacedDigit()
                        }
                    }
                    HStack(spacing: 3) {
                        ForEach(0..<12, id: \.self) { k in
                            let paid: Bool = book?.paid[k] ?? false
                            Capsule().fill(paid ? AnyShapeStyle(MacBKInk.okGradient) : AnyShapeStyle(MacBKInk.faint))
                                .overlay(Capsule().strokeBorder(paid ? Color.clear : MacBKInk.line, lineWidth: 1))
                                .frame(height: 8)
                        }
                    }
                    .padding(.top, 8).padding(.bottom, 7)
                    Text(line).font(.geist(12)).foregroundStyle(c.parentsLate ? Tok.hot : Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Tok.text)
            .padding(.vertical, 12).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 24) }
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.press)
        .help("Open Parents’ rent")
        .contextMenu {
            Button("Open Parents’ rent") { router.open(.parentsRent) }
            Button(book == nil ? "Set up parents’ rent…" : "Change parents’ rent…") { router.open(.parentsSetup) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(say)
        .accessibilityHint("Opens Parents’ rent")
        .accessibilityAddTraits(.isButton)
    }

    /// "Next, Jan 1 to 3 · with the bills", "Dec 1 to 3 · with the bills", "! December late ·
    /// with the bills".
    private func parentsLine(_ L: Ledger, _ c: RentCards) -> String {
        guard let b = c.parents else { return "Not set up · with the bills, never a jar" }
        let days: String = b.from == b.to ? "\(b.from)" : "\(b.from) to \(b.to)"
        if c.parentsLate { return "! \(DateKit.monthName(c.month)) late · with the bills" }
        if c.parentsPaid {
            let next: String = DateKit.monthName(DateKit.addMonths(c.month, 1), short: true)
            return "Next, \(next) \(days) · with the bills"
        }
        return "\(DateKit.monthName(c.month, short: true)) \(days) · with the bills"
    }

    // MARK: Bills on a line

    /// "BILLS THIS MONTH", what's still to go, List; the bills on a line by date (the line fills
    /// to today); with List, the checklist under it.
    private func billsCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { router.go(.bills) } label: {
                    Cap("Bills this month").contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Open Bills")
                .accessibilityHint("Opens Bills")
                Spacer(minLength: 8)
                if B.items.isEmpty {
                    EmptyView()
                } else if B.paidCount >= B.items.count {
                    Text("All paid").font(.geist(12)).foregroundStyle(Tok.sub)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(m.num(B.toGo)).font(.geist(14, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("to go").font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                    .help(billsHead(L, B) ?? "")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(billsHead(L, B) ?? "")
                }
                if !B.items.isEmpty {
                    Chip(billList ? "Line" : "List", on: billList, height: 28, fontSize: 12, hPad: 10) {
                        MacMotion.run(reduce, Motion.quick) { billList.toggle() }
                    }
                    .help(billList ? "Hide the checklist" : "Show the bills as a checklist, with hold to Pay")
                    .accessibilityLabel("Checklist")
                    .accessibilityValue(billList ? "Shown" : "Hidden")
                }
            }
            if B.items.isEmpty {
                HStack(spacing: 12) {
                    Text("No bills yet.").font(.geist(14)).foregroundStyle(Tok.sub)
                    GlowButton("Add a bill", compact: true, height: 36, fontSize: 13, hPad: 14) {
                        router.open(.item(.bill, who: nil, id: nil))
                    }
                }
                .padding(.vertical, 14)
            } else {
                billLine(L, B).padding(.top, 6)
                if billList {
                    checklist(L, B)
                        .padding(.top, 4)
                        .macTransition(.opacity)
                }
            }
        }
        .padding(.top, 12).padding(.horizontal, 20).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// One bubble on the line: a bill or the debt payments.
    private struct Dot: Identifiable {
        let id: String
        let sel: MacBlendSel
        let day: Int
        let amount: Double
        let paid: Bool
        let emoji: String
        let hue: MacBKHue
        let name: String
        let date: String
    }

    private func dots(_ L: Ledger, _ B: MacBlend) -> [Dot] {
        let parentsId: String? = L.household.parentsBill
        var out: [Dot] = []
        for item in B.items {
            switch item {
            case .bill(let b):
                let isParents: Bool = b.row.bill.id == parentsId
                out.append(Dot(id: b.id, sel: .bill(b.id), day: b.row.dueDay, amount: b.amount, paid: b.row.isPaid,
                               emoji: isParents ? "🏡" : Catalog.emoji(b.row.bill.cat),
                               hue: isParents ? MacBKHue(top: Color(hex: 0xFFE3D6), bottom: Color(hex: 0xEBA98B)) : MacBKHue.of(b.row.bill.cat),
                               name: b.row.bill.name, date: b.row.due))
            case .debt(let d):
                let due: String = d.due ?? L.periodTo
                out.append(Dot(id: "debt", sel: .debt, day: Int(due.suffix(2)) ?? L.periodDays, amount: d.amount, paid: d.paid,
                               emoji: "💳", hue: MacBKHue(top: Color(hex: 0xFFD0D3), bottom: Color(hex: 0xE77F88)),
                               name: "Debt payments", date: due))
            }
        }
        return out
    }

    /// Where a date sits on the line (0…1): its place in the budget month.
    private func spot(_ L: Ledger, _ date: String) -> CGFloat {
        let days: Int = max(1, L.periodDays)
        let i: Int = Period.daysBetween(L.periodFrom, date)
        return CGFloat(max(0, min(days - 1, i))) / CGFloat(max(1, days - 1))
    }

    /// The line (104 tall): the axis filled to today, each bill a bubble sized by its amount at
    /// its date (faded with a tick once paid), its date under it. Bubbles that would touch move
    /// aside. Click one for it on the right.
    private func billLine(_ L: Ledger, _ B: MacBlend) -> some View {
        let all: [Dot] = dots(L, B)
        return GeometryReader { g in
            let w: CGFloat = g.size.width
            let placed: [MacBKPlaced] = place(L, all, width: w)
            ZStack(alignment: .topLeading) {
                Capsule().fill(MacBKInk.faint)
                    .overlay(Capsule().strokeBorder(MacBKInk.line, lineWidth: 1))
                    .frame(width: w, height: 4)
                    .offset(y: 74)
                Capsule().fill(MacBKInk.okGradient)
                    .frame(width: max(4, w * CGFloat(B.monthFrac)), height: 4)
                    .offset(y: 74)
                ForEach(placed) { p in
                    if let d = all.first(where: { $0.id == p.id }) {
                        bubble(L, B, d, size: p.size, label: p.label)
                            .position(x: p.x, y: 70 - p.size / 2)
                    }
                }
            }
            .frame(width: w, height: 104, alignment: .topLeading)
        }
        .frame(height: 104)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bills this month, by date")
    }

    private func bubbleSize(_ amount: Double) -> CGFloat {
        CGFloat(min(58, max(30, 24 + (max(0, amount)).squareRoot() * 0.52)))
    }

    /// Each bubble's place: x by date, moved aside when it would touch its neighbour (to the
    /// right, then back from the right edge); a date shows when there's room for it.
    private func place(_ L: Ledger, _ all: [Dot], width w: CGFloat) -> [MacBKPlaced] {
        let sorted: [Dot] = all.sorted { $0.date < $1.date }
        let sizes: [CGFloat] = sorted.map { bubbleSize($0.amount) }
        let want: [CGFloat] = sorted.indices.map { (i: Int) -> CGFloat in
            let half: CGFloat = sizes[i] / 2
            return half + 4 + (w - sizes[i] - 8) * spot(L, sorted[i].date)
        }
        var xs: [CGFloat] = want
        for i in xs.indices where i > 0 {
            xs[i] = max(xs[i], xs[i - 1] + (sizes[i] + sizes[i - 1]) / 2 + 3)
        }
        if let last = xs.indices.last {
            xs[last] = min(xs[last], w - sizes[last] / 2)
            var i = last - 1
            while i >= 0 {
                xs[i] = min(xs[i], xs[i + 1] - (sizes[i] + sizes[i + 1]) / 2 - 3)
                i -= 1
            }
        }
        var out: [MacBKPlaced] = []
        var lastLabel: CGFloat = -1000
        for i in sorted.indices {
            let room: Bool = xs[i] - lastLabel > 48
            if room { lastLabel = xs[i] }
            out.append(MacBKPlaced(id: sorted[i].id, x: xs[i], size: sizes[i], label: room))
        }
        return out
    }

    private func bubble(_ L: Ledger, _ B: MacBlend, _ d: Dot, size: CGFloat, label: Bool) -> some View {
        let m = L.money
        let on: Bool = current(B) == d.sel
        let state: String = d.paid ? "paid" : "to pay"
        return Button { pick(d.sel) } label: {
            ZStack {
                Circle().fill(RadialGradient(colors: [d.hue.top, d.hue.bottom], center: UnitPoint(x: 0.4, y: 0.32),
                                             startRadius: 0, endRadius: size * 0.7))
                Circle().fill(RadialGradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0)],
                                             center: UnitPoint(x: 0.34, y: 0.26), startRadius: 0, endRadius: size * 0.3))
                Text(d.emoji).font(.system(size: size * 0.48))
            }
            .frame(width: size, height: size)
            .saturation(d.paid ? 0.6 : 1)
            .opacity(d.paid ? 0.45 : 1)
            .overlay(alignment: .topTrailing) {
                if d.paid { MacBKTick(size: 18).offset(x: 5, y: -5) }
            }
            .overlay {
                if on { Circle().strokeBorder(MacBKInk.ring, lineWidth: 2.5).padding(-4) }
            }
            .shadow(color: Color.black.opacity(0.35), radius: 9, y: 8)
            .overlay(alignment: .bottom) {
                if label {
                    Text(MacBlend.day(d.date)).font(.geist(11.5, .medium))
                        .foregroundStyle(d.paid ? Tok.sub : Tok.text)
                        .fixedSize()
                        .offset(y: 26)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .help("\(d.name), \(m.f(d.amount)), \(state) · \(MacBlend.day(d.date))")
        .contextMenu {
            Button("Show it") { pick(d.sel) }
            if case .bill(let id) = d.sel {
                Button("Edit bill") { router.open(.item(.bill, who: nil, id: id)) }
            }
            Button("All bills") { router.go(.bills) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(d.name), \(m.f(d.amount)), \(d.paid ? "paid" : "due") \(DateKit.dateLabel(d.date))")
        .accessibilityHint("Shows it on the right, with hold to pay")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Bills checklist

    private func checklist(_ L: Ledger, _ B: MacBlend) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(B.items.enumerated()), id: \.element.id) { i, item in
                switch item {
                case .bill(let b): billRow(L, B, b, first: i == 0)
                case .debt(let d): debtRow(L, B, d, first: i == 0)
                }
            }
        }
        .overlay(alignment: .top) { MacBudRule() }
    }

    private func billWhen(_ L: Ledger, _ b: MacBudBill) -> String {
        if b.row.isPaid { return paidText(L, b) }
        // Your parents' rent, paid any day of its window (`Ledger.payBy`).
        if L.payBy(b.row.bill, due: b.row.due) != b.row.due { return L.billStatus(b.row) }
        return dueText(L, b.row.due)
    }

    /// "Paid Dec 1", else "AED 350 · due Dec 18 · in 6 days".
    private func billSub(_ L: Ledger, _ b: MacBudBill) -> String {
        if b.row.isPaid { return paidText(L, b) }
        if L.payBy(b.row.bill, due: b.row.due) != b.row.due { return L.money.f(b.amount) + " · " + L.billStatus(b.row) }
        return L.money.f(b.amount) + " · " + dueLower(L, b.row.due)
    }

    private func paidText(_ L: Ledger, _ b: MacBudBill) -> String {
        guard let t = b.payment else { return "Paid" }
        return t.date == L.todayIso ? "Paid today" : "Paid " + MacBlend.day(t.date)
    }

    private func dueLower(_ L: Ledger, _ due: String) -> String {
        let n = L.daysUntil(due)
        if n < 0 { return "overdue since " + MacBlend.day(due) }
        if n == 0 { return "due today" }
        return "due " + MacBlend.day(due) + " · in \(n) day" + (n == 1 ? "" : "s")
    }

    private func dueText(_ L: Ledger, _ due: String) -> String {
        let n = L.daysUntil(due)
        if n < 0 { return "Overdue since " + MacBlend.day(due) }
        if n == 0 { return "Due today" }
        return "Due " + MacBlend.day(due) + " · in \(n) day" + (n == 1 ? "" : "s")
    }

    private func debtSub(_ L: Ledger, _ d: MacBudDebt) -> String {
        if d.paid { return "Paid this month · from your payoff plan" }
        if let due = d.due { return dueText(L, due) + " · from your payoff plan" }
        return "Each month · from your payoff plan"
    }

    private func debtLine(_ L: Ledger, _ d: MacBudDebt) -> String {
        if d.paid { return "Paid this month · payoff plan" }
        let when: String = d.due.map { dueLower(L, $0) } ?? "each month"
        return L.money.f(d.amount) + " · " + when + " · payoff plan"
    }

    /// Paid: delete this month's payment (Undo on the toast). Not paid: log the payment.
    private func toggle(_ L: Ledger, _ b: MacBudBill) {
        if b.row.isPaid, let t = b.payment {
            router.delete(t, store)
        } else {
            store.togglePaid(b.row, account: L.mainAccountId)
        }
    }

    /// A bill: the circle, the name (soft once paid), paid or what it comes to and when, the
    /// "more than November" tag. Not paid: hold to Pay. Paid: the amount; the ticked circle
    /// marks it not paid (with Undo).
    private func billRow(_ L: Ledger, _ B: MacBlend, _ b: MacBudBill, first: Bool) -> some View {
        let paid = b.row.isPaid
        let name = b.row.bill.name
        let sub = billSub(L, b)
        let amount = L.money.f(b.amount)
        let on = current(B) == .bill(b.id)
        return HStack(spacing: 12) {
            MacBudCheck(on: paid, tappable: paid) { if paid { toggle(L, b) } }
                .help("Mark as not paid")
                .accessibilityLabel("\(name) paid. Mark as not paid")
            Button { pick(.bill(b.id)) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).font(.geist(16)).foregroundStyle(paid ? Tok.sub : Tok.text).lineLimit(2)
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                        if let tag = b.tag {
                            MacBudTag(text: tag).padding(.top, 5)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if paid {
                        Text(amount).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                            .lineLimit(1).fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows the bill")
            .accessibilityAddTraits(on ? .isSelected : [])
            if !paid {
                HoldButton("Pay", doneTitle: "Paid", done: false, holdingTitle: "Keep holding", full: true,
                           voiceLabel: "Pay \(name), \(amount)", height: 44, fontSize: 14, hPad: 14,
                           onConfirm: { toggle(L, b) })
                    .frame(minWidth: 96)
                    .fixedSize()
                    .help("Hold to pay \(amount)")
                    .accessibilityHint("Logs the payment from your main account")
            }
        }
        .padding(.vertical, 11)
        .background { rowMark(on) }
        .overlay(alignment: .top) { if !first { MacBudRule() } }
        .contextMenu {
            Button("Show the bill") { pick(.bill(b.id)) }
            Button("Edit bill") { router.open(.item(.bill, who: nil, id: b.id)) }
            Button("All bills") { router.go(.bills) }
        }
    }

    /// The picked checklist line: a faint wash behind it.
    @ViewBuilder private func rowMark(_ on: Bool) -> some View {
        if on {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tok.line)
                .padding(.horizontal, -9)
                .allowsHitTesting(false)
        }
    }

    /// The payoff plan's line: its circle fills once every payment is logged; Pay opens the
    /// payments (loans hold to pay, cards pay on the keypad), never a one-click payment.
    private func debtRow(_ L: Ledger, _ B: MacBlend, _ d: MacBudDebt, first: Bool) -> some View {
        let sub = debtLine(L, d)
        let on = current(B) == .debt
        return HStack(spacing: 12) {
            MacBudCheck(on: d.paid, tappable: d.paid) { pick(.debt) }
                .accessibilityLabel("Debt payments paid. Show them")
            Button { pick(.debt) } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Debt payments").font(.geist(16)).foregroundStyle(d.paid ? Tok.sub : Tok.text).lineLimit(1)
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if d.paid {
                        Text(L.money.f(d.amount)).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                            .lineLimit(1).fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows each loan and card payment")
            .accessibilityAddTraits(on ? .isSelected : [])
            if !d.paid {
                GlowButton("Pay", compact: true, full: true, height: 44, fontSize: 14, hPad: 14) { pick(.debt) }
                    .frame(minWidth: 96)
                    .fixedSize()
                    .help("Shows each loan and card payment")
                    .accessibilityLabel("Pay debt payments, \(L.money.f(d.amount))")
            }
        }
        .padding(.vertical, 11)
        .background { rowMark(on) }
        .overlay(alignment: .top) { if !first { MacBudRule() } }
    }

    // MARK: Two edits to one limit

    @ViewBuilder private func conflicts(_ L: Ledger) -> some View {
        let live: [LimitConflict] = store.limitConflicts
        let done: [MacBudKept] = kept.filter { k in !live.contains { $0.cat == k.id } }
        if !live.isEmpty || !done.isEmpty {
            Text("Two edits to one limit").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                .padding(.horizontal, 4).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(live) { c in
                MacBudConflictCard(L: L, conflict: c, keptMine: nil) { mine in keep(c, mine) }
                    .rise(0)
            }
            ForEach(done) { k in
                MacBudConflictCard(L: L, conflict: k.conflict, keptMine: k.mine) { _ in }
            }
            Text("Entries never clash: if you both log at once, both entries stay. Only edits to the same thing ask.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func keep(_ c: LimitConflict, _ mine: Bool) {
        MacMotion.run(reduce, Motion.spring) {
            kept.removeAll { $0.id == c.cat }
            kept.append(MacBudKept(conflict: c, mine: mine))
            store.resolveLimit(c, keepMine: mine)
        }
    }

    // MARK: The right column

    @ViewBuilder
    private func sideColumn(_ L: Ledger, _ B: MacBlend, narrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            conflicts(L)
            VStack(alignment: .leading, spacing: 14) { details(L, B, narrow: narrow) }
                .id(current(B))
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func details(_ L: Ledger, _ B: MacBlend, narrow: Bool) -> some View {
        switch current(B) {
        case .month:
            monthDetails(L, B)
        case .week:
            if let w = B.weekly { jarDetails(L, B, w, narrow: narrow) } else { monthDetails(L, B) }
        case .jar(let id):
            if let j = B.jars.first(where: { $0.id == id }) { jarDetails(L, B, j, narrow: narrow) } else { monthDetails(L, B) }
        case .bill(let id):
            if let b = B.bills.first(where: { $0.id == id }) { billDetails(L, B, b) } else { monthDetails(L, B) }
        case .debt:
            if let d = B.debt { debtDetails(L, B, d) } else { monthDetails(L, B) }
        }
    }

    // MARK: A jar

    @ViewBuilder private func jarDetails(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar, narrow: Bool) -> some View {
        let weekly = j.weekly
        pickedCard(L, B, j, narrow: narrow).rise(0)
        moveCard(L, B, j).rise(1)
        recentCard(L, j).rise(2)
        GlowButton(editing && weekly ? "Hide categories" : (j.personal ? "Edit limit" : "Edit jar"), full: true, height: 42, fontSize: 15) {
            if weekly {
                MacMotion.run(reduce, Motion.quick) { editing.toggle() }
            } else {
                editJar(j)
            }
        }
        .help(weekly ? "The categories in the weekly jar, each with its limit" : "Limit, move money in, rename, where it goes, delete")
        if weekly {
            if editing {
                catsCard(L, title: "In the weekly jar", rows: j.cats)
                    .macTransition(.opacity)
            }
            weeksCard(L, B).rise(3)
            modeCard(B).rise(4)
            howCard(L, B).rise(5)
        }
    }

    /// The board's pace words: Going fast (warm), Over (warm), Room to spare, On track.
    private func paceWord(_ p: MacBudPace) -> (text: String, kind: MacBKPill.Kind) {
        switch p {
        case .over: return (text: "Over", kind: .warn)
        case .fast: return (text: "Going fast", kind: .warn)
        case .room: return (text: "Room to spare", kind: .ok)
        case .track: return (text: "On track", kind: .ok)
        }
    }

    /// The picked jar: its name and pace, the big jar with today's line dashed across it, what's
    /// left (46pt) and "left of 900 · 12 a day", and what that means.
    private func pickedCard(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar, narrow: Bool) -> some View {
        let m = L.money
        let g = B.gauge(j)
        let over: Bool = g.pace == .over
        let word = paceWord(g.pace)
        let big: String = over ? m.num(g.spent - g.limit) : m.num(g.left)
        let week: String = j.weekly ? " this week" : ""
        let sub: String = over ? "over its \(m.num(g.limit))\(week)" : "left of \(m.num(g.limit))\(week) · \(m.num(g.perDay)) a day"
        let emoji: String = j.weekly ? "🗓️" : Catalog.emoji(j.id)
        let aria: String = "\(j.name), \(over ? m.f(g.spent - g.limit) + " over its limit of " + m.f(g.limit) : m.f(g.left) + " left of " + m.f(g.limit))\(week), about \(m.f(g.perDay)) a day. \(word.text)."
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(j.name).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MacBKPill(text: word.text, kind: word.kind)
            }
            MacBKGlassJar(level: g.level, hue: MacBKHue.of(j.id), emoji: emoji, over: over, line: 1 - g.frac)
                .frame(width: narrow ? 116 : 138, height: narrow ? 134 : 160)
                .padding(.top, 16).padding(.bottom, 14)
            Text(big).font(.geist(46, .semibold)).tracking(em: -0.04, size: 46).monospacedDigit()
                .foregroundStyle(over ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(sub).font(.geist(13)).foregroundStyle(Tok.sub)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 7)
            Text(say(L, B, j, g) + " The dashed line is where it should be by today, " + MacBlend.day(L.todayIso) + ".")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .contentTransition(.opacity)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background { GlassCardBackground(radius: 24) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(aria)
    }

    /// "MOVE 100 IN FROM" ("COVER IT" when over): a tile per jar with room (and the bill buffer
    /// when it has 100 to give), then "or drag one jar onto another" or what just moved.
    private func moveCard(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar) -> some View {
        let m = L.money
        let step = MacBlend.step
        let over = B.gauge(j).pace == .over
        let from: [MacBlendJar] = donors(B, for: j)
        let buffer = B.buffer >= step
        let capText: String = (over ? "Cover it · " : "Move ") + m.num(step) + " in from"
        let fallback: String = from.isEmpty && !buffer ? "No jar has room to spare right now. Or drag one jar onto another." : "or drag one jar onto another"
        let note: String = target(j) == nil ? "Add a category to this jar first." : (moveNote ?? fallback)
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
        return VStack(alignment: .leading, spacing: 0) {
            Cap(capText)
            if !from.isEmpty || buffer {
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(from) { o in
                        moveTile(Catalog.emoji(o.id), o.name, say: "Move \(m.f(step)) from \(o.name)") { moveIn(L, B, from: o, to: j) }
                    }
                    if buffer {
                        moveTile("🧾", "Bill buffer", say: "Move \(m.f(step)) from the bill buffer") { moveFromBuffer(L, to: j) }
                    }
                }
                .padding(.top, 10)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(capText)
            }
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .contentTransition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// ".mv button": 64 tall, the emoji over the name.
    private func moveTile(_ emoji: String, _ name: String, say: String, _ action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button(action: action) {
            VStack(spacing: 5) {
                Text(emoji).font(.system(size: 21)).accessibilityHidden(true)
                Text(name).font(.geist(12.5, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(shape.fill(MacBKInk.faint))
            .overlay(shape.strokeBorder(MacBKInk.line, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .macHover(radius: 18, inset: 0)
        .help(say)
        .accessibilityLabel(say)
    }

    /// The jar's last three entries this month (click one to edit it), and See all spending.
    private func recentCard(_ L: Ledger, _ j: MacBlendJar) -> some View {
        let ids = Set(j.cats.map(\.id))
        let mine: [Tx] = L.jarExpenses.filter { ids.contains($0.cat) }.sorted(by: MacBudgetPage.newer)
        let list: [Tx] = Array(mine.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                let who: String = t.who == .joint ? "Joint" : L.name(t.who)
                entryFact(L, t, sub: MacBlend.day(t.date) + " · " + who, first: i == 0)
            }
            if list.isEmpty {
                Text("Nothing spent here yet this month.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 12)
            }
            Button { showEntries(j) } label: {
                Text("See all spending").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .overlay(alignment: .top) { MacBudRule() }
            .help("Every entry in \(j.name), in Activity")
            .accessibilityHint("Opens Activity")
        }
        .padding(.vertical, 6).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Recent in \(j.name)")
    }

    /// What the jar's pace means, in a sentence.
    private func say(_ L: Ledger, _ B: MacBlend, _ j: MacBlendJar, _ g: MacBudGauge) -> String {
        let m = L.money
        if g.limit <= 0 && g.spent <= 0 {
            return "Give \(j.name) a limit with Edit jar."
        }
        let diff = (g.spent - g.line).rounded()
        var s: String
        switch g.pace {
        case .over:
            let by = m.f(g.spent - g.limit)
            if j.weekly {
                s = "\(by) over this week. "
                s += B.mode == .spread ? "It evens out over the weeks left." : "Next week starts that much lower."
            } else {
                s = "Moving \(m.f(MacBlend.step)) in from a jar with room covers it; the month total stays the same."
            }
        case .fast:
            s = "\(m.f(diff)) past today's line."
        case .room:
            s = "\(m.f(-diff)) under today's line, so there's room."
        case .track:
            s = "Close to today's line."
        }
        if j.weekly {
            if B.now + 1 < B.weeks.count {
                s += " Refills Monday with \(m.f(B.weeks[B.now + 1].allot))."
            } else {
                s += " Last week of \(L.monthName)."
            }
        }
        return s
    }

    /// The category the money goes into: the jar's biggest.
    private func target(_ j: MacBlendJar) -> String? {
        j.cats.max(by: { $0.limit < $1.limit })?.id
    }

    /// Every jar money can move between, the weekly jar first (the same jars a drag can use).
    private func movable(_ B: MacBlend) -> [MacBlendJar] {
        (B.weekly.map { [$0] } ?? []) + B.jars
    }

    /// Other jars with room to spare: after the move at least half of what their remaining days
    /// need stays; roomiest first, at most three. The weekly jar counts (unless it holds this
    /// jar's category); not pocket money, not the Subscriptions jar, not one of this jar's
    /// categories, and the category needs 100 of limit to give.
    private func donors(_ B: MacBlend, for j: MacBlendJar) -> [MacBlendJar] {
        let rest = 1 - B.monthFrac
        let step = MacBlend.step
        let ok: [MacBlendJar] = movable(B).filter { (o: MacBlendJar) -> Bool in
            guard o.id != j.id, !o.personal, o.id != MacBlend.subsId else { return false }
            guard !j.cats.contains(where: { $0.id == o.id }) else { return false }
            guard !o.cats.contains(where: { c in j.cats.contains { $0.id == c.id } }) else { return false }
            guard o.cats.contains(where: { $0.limit >= step }) else { return false }
            return o.left - step >= o.avail * rest * 0.5
        }
        let sorted: [MacBlendJar] = ok.sorted { (a: MacBlendJar, b: MacBlendJar) -> Bool in
            (a.left - a.avail * rest) > (b.left - b.avail * rest)
        }
        return Array(sorted.prefix(3))
    }

    private func moveIn(_ L: Ledger, _ B: MacBlend, from o: MacBlendJar, to j: MacBlendJar) {
        let step = MacBlend.step
        guard let t = target(j) else { return }
        let givers: [BudgetRow] = o.cats.filter { $0.limit >= step && $0.id != t }
        guard let f = givers.max(by: { $0.left < $1.left })?.id else {
            MacMotion.run(reduce, Motion.quick) { moveNote = "\(o.name) has nothing else to give." }
            return
        }
        store.moveBudget(from: f, to: t, amount: step)
        let note: String = "Moved \(L.money.f(step)) from \(o.name) to \(j.name). The month total stays \(L.money.f(B.allAvail))."
        MacMotion.run(reduce, Motion.quick) { moveNote = note }
    }

    private func moveFromBuffer(_ L: Ledger, to j: MacBlendJar) {
        let step = MacBlend.step
        guard let t = target(j) else { return }
        store.setBudget(t, (L.household.budgets[t] ?? 0) + step)
        let note: String = "Moved \(L.money.f(step)) from the bill buffer into \(j.name)."
        MacMotion.run(reduce, Motion.quick) { moveNote = note }
    }

    nonisolated static func newer(_ a: Tx, _ b: Tx) -> Bool {
        if a.date != b.date { return a.date > b.date }
        return (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
    }


    // MARK: Pieces

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .glassCard(padding: 18, radius: 24)
    }

    private func listCard<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.top, 4).padding(.bottom, 6)
            content()
        }
        .glassCard(vertical: 12, horizontal: 18, radius: 24)
    }

    private func bigFigure(_ text: String, color: Color = Tok.text) -> some View {
        Text(text).font(.geist(34, .semibold)).tracking(em: -0.02, size: 34).foregroundStyle(color)
            .lineLimit(1).minimumScaleFactor(0.6)
            .contentTransition(.numericText())
    }

    private func soft(_ text: String, top: CGFloat) -> some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, top)
    }

    private func pill(_ title: String, _ action: @escaping () -> Void) -> some View {
        GlowButton(title, compact: true, height: 44, fontSize: 14, hPad: 18, action: action)
    }

    /// A list line: name (14pt) over a soft line (12pt), the value on the right; a hairline
    /// between. With an action it's a button.
    @ViewBuilder
    private func fact(_ title: String, sub: String?, value: String, first: Bool, hot: Bool = false,
                      hint: String? = nil, action: (() -> Void)? = nil) -> some View {
        let row = HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(14)).foregroundStyle(Tok.text).lineLimit(2)
                if let sub, !sub.isEmpty {
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(value).font(.geist(14, .medium)).foregroundStyle(hot ? Tok.hot : Tok.text)
                .lineLimit(1).fixedSize()
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { MacBudRule() } }
        .contentShape(Rectangle())
        if let action {
            Button(action: action) { row }
                .buttonStyle(.press)
                .macHover(radius: 12, inset: 8)
                .accessibilityElement(children: .combine)
                .accessibilityHint(hint ?? "")
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    /// An entry as a list line: click to edit it; right-click to edit or delete (with Undo).
    private func entryFact(_ L: Ledger, _ t: Tx, sub: String, first: Bool) -> some View {
        let name: String = t.name.isEmpty ? L.categoryName(t.cat) : t.name
        return fact(name, sub: sub, value: L.money.f(t.amt), first: first, hint: "Opens the entry") { router.edit(t) }
            .contextMenu {
                Button("Edit") { router.edit(t) }
                Button("Delete", role: .destructive) { router.delete(t, store) }
            }
    }

    // MARK: Weekly jar

    private func weeksCard(_ L: Ledger, _ B: MacBlend) -> some View {
        card {
            Cap("Weekly jar · \(L.monthName)")
            HStack(alignment: .top, spacing: 8) {
                ForEach(B.weeks) { w in weekColumn(w, B, L.money) }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .contain)
            Text(weekText(L, B)).font(.geist(14)).foregroundStyle(Tok.text)
                .lineSpacing(6.3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
                .contentTransition(.opacity)
        }
    }

    private func modeCard(_ B: MacBlend) -> some View {
        let spread: String = "Calmest: one heavy week costs a little from each week left. A light week works the same way and gives the rest a little more."
        let next: String = "Quickest to feel: the next week pays for it, or gets the extra if you spent less."
        return card {
            Cap("When a week goes over or under")
            FlowRow(spacing: 8) {
                ForEach([MacBlendMode.spread, .next], id: \.self) { md in
                    Chip(md == .spread ? "Spread over the month" : "Take it from next week", on: B.mode == md, compact: true) {
                        MacMotion.run(reduce, Motion.quick) { modeRaw = md.rawValue }
                    }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Even it out")
            soft(B.mode == .spread ? spread : next, top: 10)
        }
    }

    private func howCard(_ L: Ledger, _ B: MacBlend) -> some View {
        card {
            Cap("How it works")
            VStack(alignment: .leading, spacing: 3) {
                howLine(1, "Payday: bills, savings and pocket money come off the top.")
                howLine(2, "\(L.money.f(B.jarLimit)) fills the spending jars. The weekly jar refills every Monday.")
                howLine(3, "Over or under in a week evens out across the weeks left, so the month still balances.")
            }
            .padding(.top, 8)
        }
    }

    /// One week: its jar (dashed and full when it's still to come, glowing this week), the
    /// dates, the amount (red when over) and a word.
    private func weekColumn(_ w: MacBlendWeek, _ B: MacBlend, _ m: Money) -> some View {
        let isNow = w.id == B.now
        let planned = w.id > B.now
        let over = !planned && w.left < 0
        let level: Double = planned ? 1 : (w.allot > 0 ? Money.pct(w.left / w.allot) : 0)
        let hot = !planned && (over || level < 0.2)
        let amount: String = planned ? m.num(w.allot) : (over ? "+" + m.num(-w.left) : m.num(w.left))
        let word: String = planned ? "to spend" : (over ? "over" : (isNow ? "left" : "saved"))
        let label = MacBlend.range(w.from, w.to)
        let ariaDone: String = over ? "\(label): went \(m.f(-w.left)) over \(m.f(w.allot))" : "\(label): \(m.f(w.left)) left of \(m.f(w.allot))"
        let aria: String = planned ? "\(label): \(m.f(w.allot)) planned" : ariaDone
        let weight: GeistWeight = isNow ? .semibold : .regular
        return VStack(spacing: 6) {
            MacBlendJarView(level: level, tone: hot ? .hot : .ok, width: 40, height: 52, top: 12, bottom: 16,
                            planned: planned, glow: isNow)
            Text(label).font(.geist(11, weight)).foregroundStyle(isNow ? Tok.text : Tok.sub)
            Text(amount).font(.geist(12, .semibold)).foregroundStyle(over ? Tok.hot : Tok.text)
            Text(word).font(.geist(11, weight)).foregroundStyle(isNow ? Tok.text : Tok.sub)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    private func howLine(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(n).").font(.geist(14)).foregroundStyle(Tok.text)
                .padding(.trailing, 4)
                .frame(width: 18, alignment: .trailing)
            Text(text).font(.geist(14)).foregroundStyle(Tok.text)
                .lineSpacing(6.3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func weekText(_ L: Ledger, _ B: MacBlend) -> String {
        let m = L.money
        let wk: Double = B.weekly?.avail ?? 0
        guard wk > 0 else {
            return "Give the categories in the weekly jar a limit and it fills every Monday with that week's share."
        }
        guard B.now > 0, B.now < B.weeks.count else {
            let perDay = m.f((wk / Double(max(1, L.periodDays))).rounded())
            return "The weekly jar holds \(m.f(wk)) for \(L.monthName): \(m.f(B.base7)) a full week, about \(perDay) a day. It refills every Monday."
        }
        let prev = B.weeks[B.now - 1]
        let cur = B.weeks[B.now]
        let d = prev.spent - prev.allot
        let n = B.now
        if abs(d) < 1 {
            return "Week \(n) came in right on its \(m.f(prev.allot)). The weeks after it carry on as planned."
        }
        let amt = m.f(abs(d))
        let over = d > 0
        if B.mode == .spread {
            let daysLeft = Period.daysBetween(cur.from, L.period.to) + 1
            let perDay = m.f(max(1, (abs(d) / Double(max(1, daysLeft))).rounded()))
            let next: Double = B.now + 1 < B.weeks.count ? B.weeks[B.now + 1].allot : cur.allot
            let lead: String = over ? "Week \(n) went \(amt) over, which is fine." : "Week \(n) came in \(amt) under."
            let more: String = over ? "less" : "more"
            return lead + " It is spread over the \(daysLeft) days left, about \(perDay) a day \(more), so every week after it gets \(m.f(next)) instead of \(m.f(B.base7))."
        }
        let base = MacBlend.r10(wk * Double(cur.days) / Double(max(1, L.periodDays)))
        let lead: String = over ? "Week \(n) went \(amt) over" : "Week \(n) came in \(amt) under"
        return lead + ", so this week started with \(m.f(cur.allot)) instead of \(m.f(base)). The weeks after it are back to \(m.f(B.base7))."
    }

    // MARK: Categories and limits

    private func keepRow(_ r: BudgetRow) -> Bool {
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

    private func count(_ f: MacBudFilter, _ L: Ledger) -> Int {
        switch f {
        // As the jars count them (`Ledger.jarRows`): your parents' cheques are their bill's.
        case .all: return L.jarRows.count
        case .over: return L.jarRows.filter { isOver($0) }.count
        case .near: return L.jarRows.filter { isNear($0) }.count
        }
    }

    /// Categories (a jar's, or every one), each with what's spent of its limit; click one for
    /// its limit card. With many, search and filters look through all of them.
    private func catsCard(_ L: Ledger, title: String, rows: [BudgetRow]) -> some View {
        let many = L.jarRows.count > MacBudgetPage.manyAt
        let typed = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let look = many && (typed || filter != .all)
        let shown: [BudgetRow] = look ? L.jarRows.filter { keepRow($0) && matches($0) } : rows
        return card {
            Cap(look ? "Every category" : title)
            if many {
                VStack(alignment: .leading, spacing: 10) {
                    SearchField(text: $search, prompt: "Search \(L.jarRows.count) categories")
                        .accessibilityLabel("Search categories")
                    FlowRow(spacing: 6) {
                        ForEach(MacBudFilter.allCases, id: \.self) { f in
                            Chip("\(f.rawValue) · \(count(f, L))", on: filter == f, height: 34, fontSize: 13, hPad: 12) {
                                MacMotion.run(reduce, Motion.quick) { filter = f }
                            }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Show")
                }
                .padding(.top, 12)
            }
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                    catRow(L, r, first: i == 0)
                }
            }
            .padding(.top, 8)
            if shown.isEmpty {
                Text(look ? "No categories match." : "Nothing here yet.")
                    .font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
            }
            GlowButton("New category", icon: "plus", compact: true, height: 40, fontSize: 14, hPad: 16) {
                router.open(.category)
            }
            .padding(.top, 12)
        }
    }

    private func catRow(_ L: Ledger, _ r: BudgetRow, first: Bool) -> some View {
        let m = L.money
        let conflict = conflicted(r.id)
        let state: String = r.left < 0 ? m.num(-r.left) + " over" : m.num(r.left) + " left"
        var sub: String = "\(m.f(r.spent)) of \(m.num(r.avail)) · " + state
        if abs(r.carry) >= 1 { sub += " · rolled \(r.carry > 0 ? "+" : "")\(m.num(r.carry))" }
        if conflict { sub = "● Two edits, pick one" }
        return Button { router.open(.budget(r.id)) } label: {
            ListRow(title: r.name, sub: sub, first: first) {
                IconTile(icon: Catalog.emoji(r.id))
            } trailing: {
                Text(conflict ? "—" : m.num(r.limit)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .macHover(radius: 14, inset: 6)
        .help("Open its limit panel")
        .accessibilityHint("Opens its limit in the side panel")
        .contextMenu {
            Button("Open in a panel") { router.open(.budget(r.id)) }
            Button("Show its entries") {
                MacActivityState.shared.reset()
                MacActivityState.shared.cat = r.id
                router.go(.activity)
            }
        }
    }

    // MARK: A bill

    @ViewBuilder private func billDetails(_ L: Ledger, _ B: MacBlend, _ b: MacBudBill) -> some View {
        let m = L.money
        let paid = b.row.isPaid
        let amount = m.f(b.amount)
        card {
            Text(paid ? "Paid this month" : "To pay this month").font(.geist(13)).foregroundStyle(Tok.sub2)
            bigFigure(amount)
            Text(billWhen(L, b)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
            if let tag = b.tag {
                MacBudTag(text: tag).padding(.top, 8)
            }
            HoldButton("Hold to pay \(amount)", doneTitle: "Paid \(amount) · click to undo", done: paid,
                       holdingTitle: "Keep holding", full: true, voiceLabel: "Pay \(b.row.bill.name)",
                       height: 48, fontSize: 16,
                       onConfirm: { toggle(L, b) }, onUndo: { toggle(L, b) })
                .padding(.top, 14)
                .accessibilityHint(paid ? "Deletes this month's payment, with Undo" : "Logs the payment from your main account")
                // It pays the saved amount, so it waits while another one is typed below.
                .disabled(typed.typing)
                .opacity(typed.typing ? 0.5 : 1)
        }
        .rise(0)
        if b.varies {
            varyCard(L, b.row).rise(1)
        }
        paymentsCard(L, b).rise(2)
        HStack(spacing: 8) {
            pill("Edit bill") { router.open(.item(.bill, who: nil, id: b.row.bill.id)) }
            pill("All bills") { router.go(.bills) }
        }
    }

    private func paymentsCard(_ L: Ledger, _ b: MacBudBill) -> some View {
        let all: [Tx] = L.tx.filter { $0.billId == b.row.bill.id }.sorted(by: MacBudgetPage.newer)
        let list: [Tx] = Array(all.prefix(4))
        return listCard("Payments") {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                let who: String = t.who == .joint ? "both" : L.name(t.who)
                fact(DateKit.monthName(t.month), sub: MacBlend.day(t.date) + " · " + who, value: L.money.f(t.amt),
                     first: i == 0, hint: "Opens the entry") { router.edit(t) }
            }
            if list.isEmpty {
                Text("No payments logged yet.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            }
        }
    }

    /// A bill that changes each month: this month's amount in steps of 50, or typed.
    private func varyCard(_ L: Ledger, _ r: BillRow) -> some View {
        let m = L.money
        let amt = MacBlend.billAmount(L, r)
        let name = r.bill.name
        let prev = DateKit.monthName(DateKit.addMonths(r.paidKey, -1))
        var note = "Whatever it comes to, the difference comes from the bill buffer, so your jars stay the same."
        if let last = MacBlend.lastAmount(L, r) {
            let d = amt - last
            if abs(d) < 0.5 { note = "Same as \(prev). The buffer is untouched." }
            else if d > 0 { note = "\(m.f(d)) more than \(prev), taken from the bill buffer. Your jars stay the same." }
            else { note = "\(m.f(-d)) less than \(prev), added to the bill buffer." }
        }
        let capText: String = "\(name) \(r.isPaid ? "came in" : "is due") · changes each month"
        return card {
            Cap(capText)
            stepRow("This month", key: r.bill.id + "-" + r.paidKey, value: amt, m, rule: TypedAmount(decimals: 2), step: 50,
                    less: "\(name) \(m.f(50)) less", more: "\(name) \(m.f(50)) more") { setBillAmount(L, r, $0) }
            soft(note, top: 8)
        }
    }

    private func setBillAmount(_ L: Ledger, _ r: BillRow, _ v: Double) {
        // Deleted while its amount was being typed: don't bring it back.
        guard store.bills.contains(where: { $0.id == r.bill.id }) else { return }
        if r.isPaid, var t = MacBlend.payment(L, r) {
            t.amt = v
            store.save(t)
        } else {
            var b = r.bill
            b.amt = v
            store.save(b)
        }
    }

    /// A label, − the amount + (`step` at a time, never under 0); click the amount to type it.
    private func stepRow(_ label: String, key: String, value: Double, _ m: Money, rule: TypedAmount = TypedAmount(),
                         step: Double, less: String, more: String, set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: less, size: 40) { set(max(0, typed.take(value, key: key) - step)) }
                .help(less)
            TypeAmount(value: value, shown: TypedAmount.label(value, m), label: label, entry: typed, key: key, rule: rule,
                       minWidth: 92, height: 40, less: { set(max(0, value - step)) }, more: { set(value + step) }, set: set)
            RoundButton(icon: "plus", label: more, size: 40) { set(typed.take(value, key: key) + step) }
                .help(more)
        }
        .padding(.top, 14)
    }

    // MARK: Debt payments

    @ViewBuilder private func debtDetails(_ L: Ledger, _ B: MacBlend, _ d: MacBudDebt) -> some View {
        let m = L.money
        card {
            Text("From your payoff plan").font(.geist(13)).foregroundStyle(Tok.sub2)
            bigFigure(m.f(d.amount))
            Text(debtSub(L, d)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(d.parts.enumerated()), id: \.element.id) { i, p in
                    debtPart(L, p, first: i == 0)
                }
                if d.extra > 0 {
                    fact("Extra to debt", sub: "Paid with the bills", value: m.f(d.extra), first: d.parts.isEmpty)
                }
            }
            .padding(.top, 10)
        }
        .rise(0)
        extraCard(L, B).rise(1)
    }

    /// A loan (hold to pay its installment) or a card (Pay: in full, the minimum or another
    /// amount on the keypad).
    private func debtPart(_ L: Ledger, _ p: MacBudDebtPay, first: Bool) -> some View {
        let m = L.money
        let fallback: String = p.card != nil ? "Card minimum" : "Each month"
        let paidText: String = p.plan ? "Billed to the card" : "Paid this month"
        let when: String = p.paid ? paidText : (p.due.map { dueText(L, $0) } ?? fallback)
        let kind: String = p.plan ? "Installment plan · " : (p.card != nil ? "Card minimum · " : "Installment · ")
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.geist(15)).foregroundStyle(p.paid ? Tok.sub : Tok.text).lineLimit(2)
                    Text(kind + when)
                        .font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(m.f(p.amount)).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
            .accessibilityElement(children: .combine)
            if let loan = p.loan {
                loanPay(L, loan, p)
            } else if let a = p.card, !p.paid {
                cardPay(L, a)
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { MacBudRule() } }
    }

    /// The latest installment logged for a loan (what Undo removes).
    private func latestInstallment(_ L: Ledger, _ d: Debt) -> Tx? {
        let mine: [Tx] = L.loanPayments(d).filter { $0.debtPart != "extra" && $0.debtPart != "fee" }
        return mine.max { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    /// Hold to pay the installment; the paid state undoes the latest one (with Undo).
    private func loanPay(_ L: Ledger, _ loan: Debt, _ p: MacBudDebtPay) -> some View {
        var undo: (() -> Void)? = nil
        if p.paid, let t = latestInstallment(L, loan) { undo = { router.delete(t, store) } }
        let amount = L.money.f(p.amount)
        return HoldButton("Hold to pay " + amount, doneTitle: "Paid · click to undo", done: p.paid,
                          holdingTitle: "Keep holding", compact: true, full: true, voiceLabel: "Pay \(p.name), \(amount)",
                          onConfirm: { store.payInstallment(loan) }, onUndo: undo)
            .accessibilityHint("Logs the installment")
    }

    /// Cards pay through the keypad: Pay in full, Minimum or Other amount.
    private func cardPay(_ L: Ledger, _ a: Account) -> some View {
        let cs = L.cardState(a)
        let m = L.money
        return Menu {
            Button("Pay in full, \(m.f(cs.owedOnCard))") { payCard(L, a, cs.owedOnCard) }
            Button("Minimum, \(m.f(cs.minDue))") { payCard(L, a, cs.minDue) }
            Button("Other amount…") { payCard(L, a, nil) }
        } label: {
            Text("Pay").font(.geist(14, .semibold)).foregroundStyle(Tok.ggText)
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Pay \(a.name): in full, the minimum or another amount")
        .accessibilityLabel("Pay \(a.name)")
        .accessibilityHint("Pay in full, the minimum or another amount")
    }

    /// Opens the entry panel as a move from the main account to the card.
    private func payCard(_ L: Ledger, _ a: Account, _ amount: Double?) {
        let other: String? = L.accounts.first(where: { $0.type != .card })?.id
        let from: String? = L.mainAccountId == a.id ? other : L.mainAccountId
        router.add(TxPreset(type: .transfer, name: "\(a.name) payment", amt: amount, acct: from, to: a.id))
    }

    /// Extra to debt in steps of 250, the debt-free date and the buffer after it, the payoff plan.
    private func extraCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        let extra = L.extraPayment
        return card {
            Cap("Extra to debt · paid with the bills")
            stepRow("Each month", key: "extra", value: extra, m, step: 250,
                    less: "Pay \(m.num(250)) less", more: "Pay \(m.num(250)) more") { store.setExtra($0) }
            HStack(alignment: .top, spacing: 10) {
                stat("Debt-free by", L.debtFreeLabel, color: Tok.text)
                stat("Bill buffer after this", m.f(B.buffer), color: B.buffer < 0 ? Tok.hot : Tok.text)
            }
            .padding(.top, 12)
            pill("Open payoff plan") { router.go(.debts) }
                .padding(.top, 12)
        }
    }

    private func stat(_ label: String, _ value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.geist(12)).foregroundStyle(Tok.sub)
            Text(value).font(.geist(20, .semibold)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: The month

    @ViewBuilder private func monthDetails(_ L: Ledger, _ B: MacBlend) -> some View {
        monthCard(L, B).rise(0)
        assignCard(L).rise(1)
        endsCard(L).rise(2)
        if !B.pocketRows.isEmpty {
            pocketCard(L, B).rise(3)
        }
        savingsCard(L, B).rise(4)
        catsCard(L, title: "Every category · limits", rows: L.jarRows.filter { $0.group != .personal })
            .rise(5)
        HStack(spacing: 8) {
            pill("Reports") { router.go(.reports) }
        }
    }

    private func openPay() { router.open(.item(.income, who: store.me, id: nil)) }

    /// Where the month's money goes: income (opens your pay), bills and debt, pots, pocket
    /// money, the jars and the bill buffer.
    private func monthCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        let paid: String = billsHead(L, B) ?? "No bills yet"
        let nJars: Int = B.jars.filter { !$0.personal }.count + (B.subsRow == nil ? 0 : 1)
        let jarsSub: String = "\(nJars) jar" + (nJars == 1 ? "" : "s") + ", one per item"
        let bufferSub: String = "What isn't in a bill or a jar. A bill that comes in higher takes the difference from here, so your jars stay the same."
        return listCard("Where \(L.monthName) goes") {
            fact("Income", sub: L.income > 0 ? "Both of your pay" : "Set your pay", value: m.f(L.income), first: true,
                 hint: "Opens your pay") { openPay() }
            fact("Bills & debt", sub: paid, value: m.f(B.billsTotal), first: false, hint: "Opens Bills") { router.go(.bills) }
            fact("Savings pots", sub: "Moved on payday, before any spending", value: m.f(B.savings), first: false,
                 hint: "Opens Savings") { router.go(.savings) }
            fact("Pocket money", sub: "Yours to spend, no questions", value: m.f(B.pocket), first: false)
            fact("Spending jars", sub: jarsSub, value: m.f(B.jarLimit), first: false)
            fact("Spent so far", sub: "Of what the jars and pocket money hold", value: m.f(B.total.spent), first: false)
            fact("Bill buffer", sub: bufferSub, value: m.f(B.buffer), first: false, hot: B.buffer < 0)
        }
    }

    private func savingsCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        return card {
            Cap("Savings pots · off the top")
            bigFigure(m.f(B.savings)).padding(.top, 6)
            soft("Moved on payday, before any spending", top: 2)
            VStack(spacing: 0) {
                ForEach(Array(L.goals.enumerated()), id: \.element.id) { i, g in
                    goalRow(L, g, first: i == 0)
                }
            }
            .padding(.top, 8)
            if L.goals.isEmpty {
                Text("No pots yet.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
                GlowButton("Add a pot", compact: true, height: 40, fontSize: 14, hPad: 16) { router.open(.pot(nil)) }
                    .padding(.top, 12)
            }
        }
    }

    private func goalRow(_ L: Ledger, _ g: Goal, first: Bool) -> some View {
        let m = L.money
        let saved = L.saved(g)
        let sub: String = g.target > 0 ? "\(m.f(saved)) of \(m.num(g.target))" : "\(m.f(saved)) so far"
        return Button { router.open(.pot(g)) } label: {
            ListRow(title: g.name, sub: sub, first: first) {
                IconTile(icon: "🌱")
            } trailing: {
                Text(m.num(g.monthly)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .macHover(radius: 14, inset: 6)
    }

    private func pocketCard(_ L: Ledger, _ B: MacBlend) -> some View {
        let m = L.money
        return card {
            Cap("Pocket money · off the top")
            bigFigure(m.f(B.pocket)).padding(.top, 6)
            soft("Yours to spend, no questions", top: 2)
            VStack(spacing: 0) {
                ForEach(Array(B.pocketRows.enumerated()), id: \.element.id) { i, r in
                    pocketRow(L, r, first: i == 0)
                }
            }
            .padding(.top, 8)
        }
    }

    private func pocketRow(_ L: Ledger, _ r: BudgetRow, first: Bool) -> some View {
        let m = L.money
        let who: String = r.id == "allowA" ? L.household.nameA : L.household.nameB
        let state: String = r.left < 0 ? "\(m.f(-r.left)) over" : "\(m.f(r.left)) left"
        let sub: String = conflicted(r.id) ? "● Two edits, pick one" : state
        return Button { router.open(.budget(r.id)) } label: {
            ListRow(title: who, sub: sub, first: first) {
                MacBudLetterTile(name: who)
            } trailing: {
                Text(m.num(r.limit)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .macHover(radius: 14, inset: 6)
        .help("Open the limit panel")
        .accessibilityHint("Opens the limit in the side panel")
    }

    /// Where what's left goes at month end: Savings (the sweep), next month's jars (rollover) or
    /// nowhere (it stays in the account).
    private func endsCard(_ L: Ledger) -> some View {
        let h = L.household
        let sweep = h.sweep ?? false
        let roll = h.rollover ?? false
        let next = DateKit.monthName(DateKit.addMonths(L.ym, 1))
        let pot: Goal? = L.roundUpPot
        let potName: String = pot?.name ?? "savings"
        var note = "Stays in your account as spare money."
        if sweep && roll {
            note = "What's left in each category carries into \(next), and the rest goes to \(pot?.name ?? "your savings")."
        } else if sweep {
            note = "Goes to the \(potName) pot."
        } else if roll {
            note = "Gives \(next) a head start: what's left in each category carries over."
        }
        return card {
            Cap("On \(MacBlend.day(L.periodTo)), what's left goes to")
            FlowRow(spacing: 8) {
                if pot != nil {
                    Chip("Savings", on: sweep, compact: true) {
                        store.updateHousehold(["sweep": true, "rollover": false])
                    }
                }
                Chip("\(next)'s jars", on: roll, compact: true) {
                    store.updateHousehold(["rollover": true, "sweep": false])
                }
                .help("Rollover: unspent money rolls into next month")
                Chip("Stays in the account", on: !sweep && !roll, compact: true) {
                    store.updateHousehold(["rollover": false, "sweep": false])
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Month-end leftover goes to")
            soft(note, top: 10)
        }
    }

    private func styleShown(_ L: Ledger) -> Bool { showStyle ?? (L.budgetStyle == "50/30/20") }

    /// "Left to assign" (zero-based) or "Unbudgeted": the amount opens your pay; 50/30/20 shows
    /// the check under it.
    private func assignCard(_ L: Ledger) -> some View {
        let left = L.leftToAssign
        let lead: String = L.isZeroBased ? "Left to assign" : "Unbudgeted"
        let note: String = (L.income == 0 || left != 0) ? L.assignNote : ""
        let shown = styleShown(L)
        let hint: String = "Income \(L.money.f(L.income)), budgeted \(L.money.f(L.totalLimit)), to pots \(L.money.f(L.goalsMonthly)). Opens your pay"
        return card {
            HStack(alignment: .center, spacing: 10) {
                Button { openPay() } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lead).font(.geist(16)).foregroundStyle(Tok.sub2)
                        Text(L.money.f(left)).font(.geist(30, .semibold)).foregroundStyle(left < 0 ? Tok.hot : Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .contentTransition(.numericText())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Your pay")
                .accessibilityElement(children: .combine)
                .accessibilityHint(hint)
                .frame(maxWidth: .infinity, alignment: .leading)
                GlowButton("50/30/20", kind: .outline, compact: true) {
                    MacMotion.run(reduce, Motion.spring) { showStyle = !shown }
                }
                .help(shown ? "Hide the 50/30/20 check" : "Show the 50/30/20 check")
            }
            if !note.isEmpty {
                soft(note, top: 8)
            }
            if shown {
                styleCheck(L).padding(.top, 18)
                    .macTransition(AnyTransition.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func styleCheck(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap("50 / 30 / 20 check")
            ForEach(L.styleBands) { b in styleBand(b, L) }
            if L.income == 0 {
                Text("Set your monthly pay to see the check.").font(.geist(13)).foregroundStyle(Tok.sub)
            }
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
}
