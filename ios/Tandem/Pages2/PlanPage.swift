import SwiftUI

// Plan ahead (boards Plan7Duo / Plan7Fold / Plan7Up), ported from the iPhone's
// Twofold/Screens/PlanScreens.swift. A look ahead, in two panes that scroll on their own:
// - Coming up: what goes out and comes in, grouped by week (This week, Next week, Week after,
//   Later), over the next 3 weeks or through the end of the month after next, with the total
//   going out. Bills, loan installments, card statements, the payoff plan's extra, salaries,
//   the lowest balance, goals that fall due and planned buys. A bill row opens Bills (a
//   subscription opens Subscriptions); a debt row opens Debts on that card or loan. Then one
//   debt line (opens Debts) and the Bills and Subscriptions tiles (open their pages).
// - Cash, goals and buys: goals and trips as picture cards (Add 500, Log spending; click the
//   cover to edit), the next 30 days with the cushion dashed and the lowest balance, then
//   Planned buys: the month bar (bills, budget, each buy's set-aside and what's left), a row per
//   buy (icon, NEED or WANT, saved so far, the monthly set-aside and its month) and Plan a buy.
//   A buy opens the planned panel; right-click it for whether it fits, both votes, Mark bought,
//   Edit and Delete.
// The debts themselves (payoff plan, cards, loans) live on the Debts page.

@MainActor
struct MacPlanPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var range: MacAheadRange = .three

    init() {}

    var body: some View {
        Group {
            if let L = store.ledger() {
                GeometryReader { g in
                    if g.size.width >= 820 {
                        wide(L, g.size.width)
                    } else {
                        narrow(L)
                    }
                }
            }
        }
        .foregroundStyle(Tok.text)
    }

    // MARK: Layouts

    /// Two panes, each scrolling on its own: Coming up on the left, the rest on the right.
    private func wide(_ L: Ledger, _ width: CGFloat) -> some View {
        let fc = L.forecast()
        let inner: CGFloat = width - 52 - 20
        let left: CGFloat = min(600, max(360, inner / 2))
        return HStack(alignment: .top, spacing: 20) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { comingColumn(L, fc) }
                    .padding(.horizontal, 6).padding(.top, 24).padding(.bottom, 32)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: left + 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Coming up")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { lookingColumn(L, fc, header: true) }
                    .padding(.horizontal, 6).padding(.top, 24).padding(.bottom, 32)
                    .frame(maxWidth: 680, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Cash, goals and buys")
        }
        .padding(.leading, 26).padding(.trailing, 26)
    }

    /// A narrow window: one column, Coming up first.
    private func narrow(_ L: Ledger) -> some View {
        let fc = L.forecast()
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                comingColumn(L, fc)
                lookingColumn(L, fc, header: true).padding(.top, 24)
            }
            .padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Coming up (left)

    @ViewBuilder
    private func comingColumn(_ L: Ledger, _ fc: Ledger.Forecast) -> some View {
        let end = MacAhead.end(L, range)
        let items = MacAhead.items(L, fc, through: end)
        let weeks = MacAhead.weeks(L, items)
        let out: Double = items.filter { $0.amt < 0 }.reduce(0.0) { $0 - $1.amt }
        Color.clear.frame(height: 0).macToolbar(cap: capLine(L), title: "Plan ahead")
        MacAheadLay(title: "Coming up") {
            MacAheadLayText("\(L.money.f(out)) going out")
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: out)
        }
        rangeChips(L).padding(.horizontal, 2).padding(.bottom, 10)
        VStack(alignment: .leading, spacing: 12) {
            if weeks.isEmpty {
                MacAheadSoftNote(range == .three ? "Nothing coming up in the next 3 weeks."
                                                 : "Nothing coming up through \(MacAhead.lastMonthName(L)).")
                    .glassCard(vertical: 10, horizontal: 16)
            }
            ForEach(weeks) { w in
                weekCard(w, L).rise(w.index)
            }
            debtLine(L).rise(4)
            billTiles(L).rise(5)
        }
    }

    /// "December · 19 days left"
    private func capLine(_ L: Ledger) -> String {
        let n = L.daysLeft
        return "\(L.monthName) · \(n) day\(n == 1 ? "" : "s") left"
    }

    /// Next 3 weeks / Through February (the month after next).
    private func rangeChips(_ L: Ledger) -> some View {
        let last = MacAhead.lastMonthName(L)
        return HStack(spacing: 8) {
            Chip("Next 3 weeks", on: range == .three, height: 36, fontSize: 13, hPad: 14) { pick(.three) }
                .help("Today and the next 20 days")
            Chip("Through \(last)", on: range == .all, height: 36, fontSize: 13, hPad: 14) { pick(.all) }
                .help("Up to the end of \(last)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How far ahead")
    }

    private func pick(_ r: MacAheadRange) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { range = r }
    }

    /// A week: its caption, then its rows.
    private func weekCard(_ w: MacAheadWeek, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(w.title).padding(.vertical, 4)
            ForEach(Array(w.rows.enumerated()), id: \.element.id) { k, r in
                MacAheadRow(item: r, L: L, first: k == 0, open: opener(r))
            }
        }
        .padding(.top, 4)
        .glassCard(vertical: 6, horizontal: 16)
    }

    /// Bills open Bills (subscriptions open Subscriptions); loans, cards and the payoff plan
    /// open Debts on that item. Pay, the lowest balance, goals and buys are notes.
    private func opener(_ r: MacAheadItem) -> (() -> Void)? {
        switch r.kind {
        case .bill:
            if r.sub { return { router.go(.subs) } }
            return { router.go(.bills) }
        case .debt:
            let target = r.target
            return { macOpenDebts(router, pick: target) }
        default:
            return nil
        }
    }

    /// "Debt-free by Mar 2029" over "AED 92,860 left · AED 3,758 a month · 3 cards · 2 loans",
    /// "Debts" and the chevron: opens Debts.
    private func debtLine(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let none = debts.isEmpty
        let owed: Double = debts.reduce(0.0) { $0 + $1.balance }
        let monthly: Double = L.debtMonthly + L.extraPayment
        let free = L.debtFreeLabel
        let stuck = !none && free == "Not at this rate"
        let title: String = none ? "No debts" : stuck ? "Not debt-free at this rate" : "Debt-free by \(free)"
        let counts = MacAhead.debtCounts(L)
        let money = "\(L.money.f(owed)) left · \(L.money.f(monthly)) a month"
        let sub: String = none ? (counts.isEmpty ? "Nothing owed" : "Nothing owed · " + counts)
            : (counts.isEmpty ? money : money + " · " + counts)
        let what: String = none ? "nothing owed" : stuck ? "not debt-free at this rate" : "debt-free by \(free)"
        let aria: String = none ? "Debts, \(what). Opens Debts"
            : "Debts, \(what), \(L.money.f(owed)) left, \(L.money.f(monthly)) a month. Opens Debts"
        return MacAheadLinkCard(icon: "💳", title: title, sub: sub, label: "Debts", titleColor: stuck ? Tok.hot : Tok.text,
                                aria: aria, hint: "Opens Debts") { macOpenDebts(router) }
    }

    /// Bills and Subscriptions side by side, the same height.
    private func billTiles(_ L: Ledger) -> some View {
        HStack(alignment: .top, spacing: 10) {
            MacAheadBillsTile(L: L) { router.go(.bills) }
            MacAheadSubsTile(L: L) { router.go(.subs) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Cash, goals and buys (right)

    @ViewBuilder
    private func lookingColumn(_ L: Ledger, _ fc: Ledger.Forecast, header: Bool) -> some View {
        if header {
            MacAheadHead(cap: "Looking ahead", title: "Cash, goals and buys", size: 22)
                .padding(.top, 6)
        }
        forYouTwo(L)
        HStack(spacing: 12) { MacSubCard(.want); MacSubCard(.studio) }.padding(.top, 12).rise(3)
        MacAheadForecastCard(L: L, fc: fc).padding(.top, 12).rise(3)
        MacAheadBuysCard(L: L).padding(.top, 12).rise(4)
    }

    /// "FOR YOU TWO … 4 GOALS · ADD", then the picture cards two across.
    @ViewBuilder
    private func forYouTwo(_ L: Ledger) -> some View {
        let items: [MacAheadPicture] = L.goals.map { MacAheadPicture.goal($0) } + L.trips.map { MacAheadPicture.trip($0) }
        MacAheadLay(title: "For you two") {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if !items.isEmpty { MacAheadLayText(MacAhead.pictureCount(L)) }
                addPictureMenu
            }
        }
        if items.isEmpty {
            EmptyState(icon: "🎯", title: "Nothing planned yet",
                       text: "Add a goal you’re saving towards, or a trip or event with its own budget.",
                       action: (label: "New goal", run: { router.open(.pot(nil)) }))
                .glassCard(padding: 22, radius: 34)
                .rise(2)
        } else {
            pictureGrid(items, L).rise(2)
        }
    }

    private var addPictureMenu: some View {
        Menu {
            Button { router.open(.pot(nil)) } label: { Label("New goal", systemImage: "target") }
            Button { router.open(.item(.event, who: nil, id: nil)) } label: {
                Label("New trip or event", systemImage: "airplane")
            }
        } label: {
            MacAheadLayText("Add", color: Tok.cap)
                .padding(.vertical, 8).padding(.horizontal, 6)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(.vertical, -8).padding(.horizontal, -6)
        .help("Add a goal, a trip or an event")
        .accessibilityLabel("Add a goal, trip or event")
    }

    /// Two columns, 10 apart.
    private func pictureGrid(_ items: [MacAheadPicture], _ L: Ledger) -> some View {
        let starts: [Int] = Array(stride(from: 0, to: items.count, by: 2))
        return VStack(spacing: 10) {
            ForEach(starts, id: \.self) { k in
                HStack(alignment: .top, spacing: 10) {
                    picture(items[k], k, L)
                    if k + 1 < items.count {
                        picture(items[k + 1], k + 1, L)
                    } else {
                        Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func picture(_ item: MacAheadPicture, _ k: Int, _ L: Ledger) -> some View {
        let fill = MacAheadInk.cover(k)
        switch item {
        case .goal(let g):
            MacAheadGoalCard(goal: g, ledger: L, fill: fill).id(item.id)
        case .trip(let t):
            MacAheadTripCard(trip: t, ledger: L, fill: fill).id(item.id)
        }
    }
}

// MARK: Headings

/// A pane's heading: the caption, then the title 2 under it (600, -0.02em).
private struct MacAheadHead: View {
    var cap: String
    var title: String
    var size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(cap)
            Text(title).font(.geist(size, .semibold)).tracking(em: -0.02, size: size)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The ".lay" line: 11pt medium uppercase, .08em, grey; 16 above, 6 in, 10 below.
private struct MacAheadLay<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            MacAheadLayText(title).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.top, 16).padding(.horizontal, 6).padding(.bottom, 10)
    }
}

private struct MacAheadLayText: View {
    var text: String
    var color: Color = Tok.sub
    init(_ text: String, color: Color = Tok.sub) { self.text = text; self.color = color }

    var body: some View {
        Text(text.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.vertical, -1.65)
    }
}

/// A soft note inside a card.
private struct MacAheadSoftNote: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
    }
}

// MARK: Coming up rows

private enum MacAheadRange { case three, all }

/// What a row is; also its order on a day.
private enum MacAheadKind: Int { case debt = 0, bill, income, low, goal, buy }

private struct MacAheadItem: Identifiable {
    let id: String
    /// "yyyy-MM-dd"
    let iso: String
    let name: String
    let note: String
    /// Positive comes in, negative goes out, 0 has no amount (the lowest balance).
    let amt: Double
    let kind: MacAheadKind
    var hot: Bool = false
    /// A subscription's charge: opens Subscriptions instead of Bills.
    var sub: Bool = false
    /// The card or loan Debts opens on (nil: the payoff plan).
    var target: String? = nil
}

private struct MacAheadWeek: Identifiable {
    let index: Int
    let title: String
    var rows: [MacAheadItem]
    var id: Int { index }
}

/// A row: the date (15/600 over the weekday 10pt, 46 wide), the 8pt dot, the name over its
/// note, the amount and, when it opens a page, the chevron. The line above all but the first.
@MainActor
private struct MacAheadRow: View {
    var item: MacAheadItem
    var L: Ledger
    var first: Bool
    var open: (() -> Void)?

    var body: some View {
        if let open {
            Button(action: open) { content }
                .buttonStyle(.press)
                .modifier(MacDebtHover())
                .help(hint)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
                .accessibilityHint(hint)
                .accessibilityAddTraits(.isButton)
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
        }
    }

    private var hint: String {
        if item.kind == .bill { return item.sub ? "Opens Subscriptions" : "Opens Bills" }
        return "Opens Debts"
    }

    private var ink: Color { open == nil ? Tok.text : MacAheadInk.link }

    private var dot: Color {
        switch item.kind {
        case .debt: return MacAheadInk.debtDot
        case .bill: return Tok.text
        case .income: return Tok.cap
        case .low: return item.hot ? Tok.hot : Tok.cap
        case .goal: return MacAheadInk.goalDot
        case .buy: return MacAheadInk.buyDot
        }
    }

    private var amount: String? {
        if item.amt == 0 { return nil }
        return item.amt > 0 ? "+" + L.money.num(item.amt) : L.money.num(item.amt)
    }

    private var aria: String {
        let date: String = MacAhead.weekday(item.iso) + " " + MacAhead.dayText(L, item.iso)
        let head: String = date + ", " + item.name
        let money: String = item.amt == 0 ? "" : (item.amt > 0 ? ", in " : ", out ") + L.money.f(abs(item.amt))
        return head + money + ", " + item.note
    }

    private var content: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(MacAhead.dayText(L, item.iso)).font(.geist(15, .semibold)).foregroundStyle(ink)
                    .multilineTextAlignment(.center).lineLimit(2)
                Text(MacAhead.weekday(item.iso).uppercased()).font(.geist(10)).tracking(em: 0.06, size: 10)
                    .foregroundStyle(Tok.sub).lineLimit(1)
            }
            .frame(width: 46)
            Circle().fill(dot).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.geist(14)).foregroundStyle(ink).lineLimit(2)
                Text(item.note).font(.geist(12)).foregroundStyle(item.hot ? Tok.hot : Tok.sub).lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let amount {
                Text(amount).font(.geist(14, .medium)).foregroundStyle(item.amt > 0 ? Tok.cap : ink)
                    .lineLimit(1).fixedSize()
            }
            if open != nil {
                LineGlyph(name: "chevron.right", size: 18, weight: 2.2).foregroundStyle(ink).opacity(0.6)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if !first { Rectangle().fill(MacAheadInk.upLine).frame(height: 1) }
        }
    }
}

/// A link card (14 × 16): the 36pt tile, the title over its line, a grey word and the chevron.
private struct MacAheadLinkCard: View {
    var icon: String
    var title: String
    var sub: String
    var label: String? = nil
    var titleColor: Color = Tok.text
    var aria: String
    var hint: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15, .medium)).foregroundStyle(titleColor)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(sub).font(.geist(12, .medium)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let label {
                    Text(label).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).fixedSize()
                }
                LineGlyph(name: "chevron.right", size: 18, weight: 2.2).foregroundStyle(Tok.text).opacity(0.6)
            }
            .glassCard(vertical: 14, horizontal: 16)
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .modifier(MacDebtHover())
        .help(hint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: Coming up: the numbers

/// Everything in Coming up, worked out from the ledger ("yyyy-MM-dd" in calendar months).
private enum MacAhead {
    static let weekTitles = ["This week", "Next week", "Week after", "Later"]

    /// Today and the next 20 days, or the last day of the month after next.
    static func end(_ L: Ledger, _ r: MacAheadRange) -> String {
        switch r {
        case .three:
            let d = DateKit.cal.date(byAdding: .day, value: 20, to: L.today) ?? L.today
            return DateKit.iso(d)
        case .all:
            return day(DateKit.addMonths(L.calendarYm, 2), 31)
        }
    }

    /// "February": the month after next.
    static func lastMonthName(_ L: Ledger) -> String {
        DateKit.monthName(DateKit.addMonths(L.calendarYm, 2))
    }

    /// A day of a month, clamped to the month's length.
    static func day(_ ym: String, _ d: Int) -> String {
        ym + "-" + DateKit.pad(min(max(d, 1), Loans.dim(ym)))
    }

    static func monthsBetween(_ a: String, _ b: String) -> Int {
        let (ya, ma) = DateKit.parts(a)
        let (yb, mb) = DateKit.parts(b)
        return (yb * 12 + mb) - (ya * 12 + ma)
    }

    /// This month and each one up to the end.
    static func months(_ L: Ledger, through end: String) -> [String] {
        let last = String(end.prefix(7))
        var out: [String] = []
        var m = L.calendarYm
        while m <= last && out.count < 4 {
            out.append(m)
            m = DateKit.addMonths(m, 1)
        }
        return out
    }

    /// "15" in this month, "Jan 1" after it.
    static func dayText(_ L: Ledger, _ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        if iso.hasPrefix(L.calendarYm) { return "\(d)" }
        return DateKit.monthName(String(iso.prefix(7)), short: true) + " \(d)"
    }

    /// "Tue"
    static func weekday(_ iso: String) -> String {
        let w = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        return DateKit.weekdays[max(0, min(6, w))]
    }

    /// "4 goals", "4 goals · 1 trip"
    static func pictureCount(_ L: Ledger) -> String {
        let g = L.goals.count
        let t = L.trips.count
        let goals = "\(g) goal" + (g == 1 ? "" : "s")
        let trips = "\(t) trip" + (t == 1 ? "" : "s")
        if t == 0 { return goals }
        if g == 0 { return trips }
        return goals + " · " + trips
    }

    /// "3 cards · 2 loans"
    static func debtCounts(_ L: Ledger) -> String {
        let c = L.cards.count
        let l = L.activeLoans.count
        var parts: [String] = []
        if c > 0 { parts.append("\(c) card" + (c == 1 ? "" : "s")) }
        if l > 0 { parts.append("\(l) loan" + (l == 1 ? "" : "s")) }
        return parts.joined(separator: " · ")
    }

    /// Every row up to `end`, by date.
    static func items(_ L: Ledger, _ fc: Ledger.Forecast, through end: String) -> [MacAheadItem] {
        let ms = months(L, through: end)
        var out: [MacAheadItem] = []
        out += bills(L, ms, end)
        out += loans(L, end)
        out += cards(L, end)
        out += extra(L, ms, end)
        out += pay(L, ms, end)
        out += lowest(L, fc, end)
        out += goals(L, end)
        out += buys(L, end)
        return out.sorted(by: before)
    }

    private static func before(_ a: MacAheadItem, _ b: MacAheadItem) -> Bool {
        if a.iso != b.iso { return a.iso < b.iso }
        if a.kind != b.kind { return a.kind.rawValue < b.kind.rawValue }
        return a.name < b.name
    }

    /// In 7-day blocks from today: This week, Next week, Week after, then Later.
    static func weeks(_ L: Ledger, _ items: [MacAheadItem]) -> [MacAheadWeek] {
        var out: [MacAheadWeek] = []
        for it in items {
            let k = min(3, max(0, L.daysUntil(it.iso)) / 7)
            if let i = out.firstIndex(where: { $0.index == k }) {
                out[i].rows.append(it)
            } else {
                out.append(MacAheadWeek(index: k, title: weekTitles[k], rows: [it]))
            }
        }
        return out
    }

    /// Unpaid bills on their day each month (this month's late ones today, "Overdue"). A bill
    /// that shows a loan's installment is a debt row under the loan's name ("32 of 60"). Fix 16:
    /// a month skipped (`BillSkip`, on the iPhone) isn't coming, as in `MoneyAhead`; the next is.
    private static func bills(_ L: Ledger, _ ms: [String], _ end: String) -> [MacAheadItem] {
        var out: [MacAheadItem] = []
        let today = L.todayIso
        for b in L.bills where !L.billEnded(b) {
            let loan: Debt? = b.debtId.flatMap { id in L.debts.first { $0.id == id } }
            for m in ms where !(b.paid[m] ?? false) && !BillSkip.isSkipped(b, ym: m) {
                let due = day(m, b.day)
                // Late only after its last day (`Ledger.payBy`: your parents' rent's window).
                let late: Bool = L.isLate(b, due: due)
                let gone: Bool = due < today
                if gone && m != L.calendarYm { continue }
                let at = gone ? today : due
                guard at <= end else { continue }
                let id = "bill-\(b.id)-\(m)"
                if let d = loan {
                    let note = late ? "Overdue" : loanNote(L, d, month: m)
                    out.append(MacAheadItem(id: id, iso: at, name: d.name, note: note, amt: -b.amt, kind: .debt,
                                            hot: late, target: d.id))
                } else {
                    let note = late ? "Overdue" : (b.sub ? "Subscription" : "Bills")
                    out.append(MacAheadItem(id: id, iso: at, name: b.name, note: note, amt: -b.amt, kind: .bill,
                                            hot: late, sub: b.sub))
                }
            }
        }
        return out
    }

    /// "32 of 60": which installment falls in that month.
    private static func loanNote(_ L: Ledger, _ d: Debt, month m: String) -> String {
        let st = L.loanState(d)
        guard let next = st.nextDue, let term = st.termMonths ?? d.termMonths, term > 0 else { return d.kindLabel }
        let n = st.installmentsPaid + 1 + max(0, monthsBetween(String(next.prefix(7)), m))
        return "\(min(n, term)) of \(term)"
    }

    /// Loans no bill shows: each installment from the next one on (a late one today).
    private static func loans(_ L: Ledger, _ end: String) -> [MacAheadItem] {
        var out: [MacAheadItem] = []
        let today = L.todayIso
        for d in L.activeLoans where L.loanBill(d) == nil {
            let st = L.loanState(d)
            guard let next = st.nextDue, st.installment > 0 else { continue }
            let count = max(1, min(st.installmentsLeft, 4))
            for j in 0..<count {
                let first: String? = d.firstDue.flatMap { $0.count >= 10 ? $0 : nil }
                let later: String = first.map { Loans.nthDue($0, st.installmentsPaid + j) } ?? Loans.nthDue(next, j)
                let due: String = j == 0 ? next : later
                let late = due < today
                let at = late ? today : due
                guard at <= end else { break }
                let note = late ? "Overdue" : loanNote(L, d, month: String(due.prefix(7)))
                out.append(MacAheadItem(id: "loan-\(d.id)-\(j)", iso: at, name: d.name, note: note,
                                        amt: -st.installment, kind: .debt, hot: late, target: d.id))
            }
        }
        return out
    }

    /// Each card with something on it: its next statement due.
    private static func cards(_ L: Ledger, _ end: String) -> [MacAheadItem] {
        var out: [MacAheadItem] = []
        for a in L.cards {
            let cs = L.cardState(a)
            guard cs.owedOnCard >= 0.5, let due = cs.nextDue, due <= end else { continue }
            out.append(MacAheadItem(id: "card-\(a.id)", iso: due, name: "\(a.name) statement", note: cardNote(L, a),
                                    amt: -cs.owedOnCard, kind: .debt, target: a.id))
        }
        return out
    }

    /// "Shared card ··0937", "Bashar ··5512".
    private static func cardNote(_ L: Ledger, _ a: Account) -> String {
        let owner: String = a.who == .joint ? "Shared card" : L.name(a.who)
        guard let last = a.last4, !last.isEmpty else { return owner }
        return owner + " ··" + last
    }

    /// The payoff plan's extra each month, on the payment day of the debt it goes to first.
    private static func extra(_ L: Ledger, _ ms: [String], _ end: String) -> [MacAheadItem] {
        let amt = L.extraPayment
        guard amt > 0, !L.allDebts.isEmpty else { return [] }
        let d = extraDay(L)
        var out: [MacAheadItem] = []
        for m in ms {
            let at = day(m, d)
            guard at >= L.todayIso, at <= end else { continue }
            out.append(MacAheadItem(id: "extra-\(m)", iso: at, name: "Debt payments", note: "From your payoff plan",
                                    amt: -amt, kind: .debt))
        }
        return out
    }

    private static func extraDay(_ L: Ledger) -> Int {
        let snow = L.strategy == "snowball"
        let ordered: [DebtLine] = L.allDebts.sorted { snow ? $0.balance < $1.balance : $0.apr > $1.apr }
        if let id = ordered.first?.id, let d = dueDay(L, id) { return d }
        return L.household.incomes.first(where: { $0.amt > 0 })?.day ?? 1
    }

    private static func dueDay(_ L: Ledger, _ id: String) -> Int? {
        if let a = L.cards.first(where: { $0.id == id }) {
            return a.dueDay.flatMap { $0 > 0 ? $0 : nil }
        }
        guard let d = L.debts.first(where: { $0.id == id }) else { return nil }
        if Loans.isPlan(d) {
            return L.cards.first(where: { $0.id == d.acct })?.dueDay.flatMap { $0 > 0 ? $0 : nil }
        }
        return L.loanState(d).nextDue.flatMap { Int($0.suffix(2)) }
    }

    /// Pay from tomorrow on, one row a day ("Salaries in · Bashar and Eman").
    private static func pay(_ L: Ledger, _ ms: [String], _ end: String) -> [MacAheadItem] {
        var byDay: [String: [Income]] = [:]
        for inc in L.household.incomes where inc.amt > 0 {
            for m in ms {
                let at = day(m, inc.day)
                if at > L.todayIso && at <= end { byDay[at, default: []].append(inc) }
            }
        }
        return byDay.map { entry -> MacAheadItem in
            let list = entry.value
            var names: [String] = []
            for inc in list where !names.contains(L.name(inc.who)) { names.append(L.name(inc.who)) }
            let total: Double = list.reduce(0.0) { $0 + $1.amt }
            let title = list.count > 1 ? "Salaries in" : "Salary in"
            return MacAheadItem(id: "pay-\(entry.key)", iso: entry.key, name: title,
                                note: names.joined(separator: " and "), amt: total, kind: .income)
        }
    }

    /// The lowest point of the 30-day forecast (when it isn't today), against the cushion.
    private static func lowest(_ L: Ledger, _ fc: Ledger.Forecast, _ end: String) -> [MacAheadItem] {
        guard !L.accounts.isEmpty, let low = fc.series.min(), let k = fc.series.firstIndex(of: low), k > 0 else { return [] }
        let d = DateKit.cal.date(byAdding: .day, value: k, to: L.today) ?? L.today
        let at = DateKit.iso(d)
        guard at <= end else { return [] }
        let cushion = L.money.f(L.cushion)
        let below = low < L.cushion
        let note = below ? "Below your \(cushion) cushion" : "Still above your \(cushion) cushion"
        return [MacAheadItem(id: "low", iso: at, name: "Lowest balance, \(L.money.f(low))", note: note,
                             amt: 0, kind: .low, hot: below)]
    }

    /// Goals needed by a month in range, on its last day, with what they'll have by then.
    private static func goals(_ L: Ledger, _ end: String) -> [MacAheadItem] {
        var out: [MacAheadItem] = []
        for g in L.goals where g.target > 0 {
            guard let due = g.due, due.count >= 7 else { continue }
            let ym = String(due.prefix(7))
            let at = day(ym, 31)
            guard at >= L.todayIso, at <= end else { continue }
            let n = max(0, monthsBetween(L.calendarYm, ym))
            let reach: Double = min(g.target, L.saved(g) + g.monthly * Double(n))
            out.append(MacAheadItem(id: "goal-\(g.id)", iso: at, name: g.name, note: "Goal reaches \(L.money.f(reach))",
                                    amt: -g.target, kind: .goal))
        }
        return out
    }

    /// Planned buys: one with a month on the last day of that month; one without a month only
    /// once you've both said yes, at the end of the month it fits.
    private static func buys(_ L: Ledger, _ end: String) -> [MacAheadItem] {
        var out: [MacAheadItem] = []
        let spare = max(0, L.leftToAssign)
        let safe = L.safeToSpend
        for p in L.planned {
            guard let m = MacBuys.month(p) else { continue }
            let ym: String = max(m, L.calendarYm)
            let at = day(ym, 31)
            guard at <= end else { continue }
            let note: String = "Planned buy, " + MacBuys.voteNote(L, p, both: "set aside by then")
            out.append(MacAheadItem(id: "buy-\(p.id)", iso: at, name: p.name, note: note, amt: -p.cost, kind: .buy))
        }
        for p in L.planned where p.A && p.B && MacBuys.month(p) == nil {
            var ym = L.calendarYm
            if safe < p.cost {
                guard spare > 0 else { continue }
                ym = DateKit.addMonths(L.calendarYm, Int((p.cost / spare).rounded(.up)))
            }
            let at = day(ym, 31)
            guard at <= end else { continue }
            out.append(MacAheadItem(id: "buy-\(p.id)", iso: at, name: p.name, note: "Planned buy, both said yes",
                                    amt: -p.cost, kind: .buy))
        }
        return out
    }
}

// MARK: Colours from the board

/// The Plan7 boards' values that have no shared token (Night first, Paper second).
enum MacAheadInk {
    static let link = Color.dyn(0xF2F5F3, 0x1B6B52)
    static let upLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    static let debtDot = Color.dyn(0xF3E56B, 0x7A5F00)
    static let goalDot = Color(hex: 0xD8F59A)
    static let buyDot = Color(hex: 0xD7C6FF)
    static let coverName = Color(hex: 0xF7FAF8)
    static let coverSub = Color(hex: 0xE9F2ED)
    static let nameShadow = Color.dyn(0x000000, 0x16201B, night: 0.5, paper: 0.14)
    static let coverBorder = Color(hex: 0xFFFFFF, opacity: 0.14)
    static let burstRing = Color.dyn(0xE6FFF3, 0x3CBE96, night: 0.95, paper: 0.7)
    static let burstGlow = Color.dyn(0x96F0C8, 0x46C8A0, night: 0.85, paper: 0.55)
    static let cushion = Color(hex: 0xF5A0A4, opacity: 0.6)
    /// --b8: tracks, the panel's field and month edges.
    static let b8 = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    /// --b9: the panel's fields and the Need / Want track.
    static let b9 = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// What's left in the month bar.
    static let left = Color.dyn(0x9FE8CF, 0x2B8C6B)
    static let billSlice = Color(hex: 0xF2F5F3, opacity: 0.55)
    static let budgetSlice = Color(hex: 0xCDB0FF)
    static let iconRing = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.3, paper: 0.6)
    static let need = Color(hex: 0x9FE8CF)
    static let want = Color(hex: 0xD7C6FF)
    static let badgeText = Color(hex: 0x08110D)
    static let resA = Color(hex: 0xD8F59A, opacity: 0.16)
    static let resB = Color(hex: 0x8FE3F0, opacity: 0.12)
    static let jarEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.3, paper: 0.28)
    static let jarGlass = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.5)
    static let jarShine = Color(hex: 0xFFFFFF, opacity: 0.22)

    /// The four picture covers, in turn (the same in both looks).
    static func cover(_ k: Int) -> Gradient {
        let stops: [(UInt32, CGFloat)]
        switch k % 4 {
        case 0: stops = [(0xF2B48C, 0), (0xC9708A, 0.45), (0x3B2A4A, 1)]
        case 1: stops = [(0x9FE3D2, 0), (0x3E8C86, 0.5), (0x0E2A2A, 1)]
        case 2: stops = [(0xD8F59A, 0), (0x6FA86A, 0.5), (0x14281A, 1)]
        default: stops = [(0xD7C6FF, 0), (0x8F86C9, 0.45), (0x262338, 1)]
        }
        return Gradient(stops: stops.map { Gradient.Stop(color: Color(hex: $0.0), location: $0.1) })
    }
}

// MARK: Picture cards

private enum MacAheadPicture: Identifiable {
    case goal(Goal)
    case trip(Trip)
    var id: String {
        switch self {
        case .goal(let g): return "goal-" + g.id
        case .trip(let t): return "trip-" + t.id
        }
    }
}

/// The cover (150 tall, 26 corners): the gradient darkened towards the bottom, the name and its
/// line, with room under them for the pill.
private struct MacAheadCover: View {
    var title: String
    var sub: String
    var fill: Gradient

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(title).font(.geist(16, .semibold)).foregroundStyle(MacAheadInk.coverName)
                .shadow(color: MacAheadInk.nameShadow, radius: 6, y: 2)
                .lineLimit(2).multilineTextAlignment(.center)
            Text(sub).font(.geist(11)).foregroundStyle(MacAheadInk.coverSub)
                .lineLimit(2).multilineTextAlignment(.center)
                .padding(.top, 3)
            Color.clear.frame(height: 46)
        }
        .padding(.horizontal, 8).padding(.bottom, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 150)
        .background {
            ZStack {
                LinearGradient(gradient: fill, startPoint: .top, endPoint: .bottom)
                LinearGradient(stops: [.init(color: Color.black.opacity(0), location: 0.25),
                                       .init(color: Color.black.opacity(0.5), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .circular))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .circular))
    }
}

/// A picture card: click the cover to edit; the pill sits over its bottom.
private struct MacAheadPictureCard<Pill: View>: View {
    var title: String
    var sub: String
    var fill: Gradient
    var editHint: String
    var onEdit: () -> Void
    @ViewBuilder var pill: Pill

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .circular)
        ZStack(alignment: .bottom) {
            Button(action: onEdit) {
                MacAheadCover(title: title, sub: sub, fill: fill)
            }
            .buttonStyle(.press)
            .help(editHint)
            .accessibilityLabel("\(title), \(sub)")
            .accessibilityHint(editHint)
            pill.padding(.bottom, 12)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(MacAheadInk.coverBorder, lineWidth: 1).allowsHitTesting(false))
        .modifier(MacDebtHover())
    }
}

/// The glass pill on a picture card (36 tall), with the burst behind it.
private struct MacAheadPill: View {
    var title: String
    var bursts: Int
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Button(action: action) {
            Text(title).font(.geist(13, .semibold)).foregroundStyle(Tok.ggText)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .background { if !reduce { MacAheadBurst(trigger: bursts) } }
        .animation(Motion.pick(reduce, Motion.quick), value: title)
    }
}

/// The burst: a ring spreading 24pt out from a pill and a wide glow, both fading over 0.8s.
struct MacAheadBurst: View {
    var trigger: Int

    var body: some View {
        KeyframeAnimator(initialValue: 1.0, trigger: trigger) { (t: Double) in
            let s = CGFloat(t)
            ZStack {
                Capsule().fill(MacAheadInk.burstGlow)
                    .padding(-(8 + 14 * s))
                    .blur(radius: 14 + 16 * s)
                    .opacity(1 - t)
                Capsule().fill(MacAheadInk.burstRing)
                    .padding(-24 * s)
                    .opacity(1 - t)
            }
            .mask {
                ZStack {
                    Rectangle().padding(-120)
                    Capsule().blendMode(.destinationOut)
                }
                .compositingGroup()
            }
        } keyframes: { _ in
            KeyframeTrack {
                MoveKeyframe(0.0)
                LinearKeyframe(1.0, duration: 0.8, timingCurve: .easeOut)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A goal. The cover edits it; Add 500 opens a new deposit into it (500 filled in). Once that
/// deposit lands the pill bursts and reads "Added 500"; clicking it then opens that deposit.
@MainActor
private struct MacAheadGoalCard: View {
    var goal: Goal
    var ledger: Ledger
    var fill: Gradient
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var addedId: String?
    @State private var before: Set<String>?
    @State private var asks = 0
    @State private var bursts = 0

    var body: some View {
        let L = ledger
        let g = goal
        let deposits: [Tx] = L.tx.filter { $0.pot == g.id && $0.potDir == .into }
        let ids: Set<String> = Set(deposits.map(\.id))
        let added: Tx? = addedId.flatMap { id in deposits.first { $0.id == id } }
        let addTitle: String = "Add \(L.money.num(500))"
        let pillTitle: String = added.map { "Added \(L.money.num($0.amt))" } ?? addTitle
        let a11y: String = added.map { "Added \(L.money.f($0.amt)) to \(g.name)" } ?? "\(addTitle) to \(g.name)"
        let hint: String = added == nil ? "Opens a new deposit into this goal" : "Opens the deposit to change or delete it"
        MacAheadPictureCard(title: g.name, sub: sub(L), fill: fill, editHint: "Edit the goal", onEdit: { router.open(.pot(g)) }) {
            MacAheadPill(title: pillTitle, bursts: bursts) {
                if let added { router.edit(added) } else { deposit(ids, amount: 500) }
            }
            .help(hint)
            .accessibilityLabel(a11y)
            .accessibilityHint(hint)
        }
        .contextMenu {
            Button("Add \(L.money.num(500))") { deposit(ids, amount: 500) }
            Button("Add money…") { deposit(ids, amount: nil) }
            Button("Edit goal") { router.open(.pot(g)) }
        }
        .onChange(of: ids) { _, new in
            guard let b = before, let id = new.subtracting(b).first else { return }
            before = nil
            addedId = id
            celebrate()
        }
        .onChange(of: router.panel == nil) { _, closed in
            // The entry panel closed without saving: stop waiting (a save lands well within this).
            guard closed, before != nil else { return }
            let ask = asks
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                if asks == ask { before = nil }
            }
        }
    }

    /// "62% · auto-saves 3,000", "Mar 2027 · 3,200 of 9,000" or "AED 7,500 of 18,000".
    private func sub(_ L: Ledger) -> String {
        let g = goal
        let saved = L.saved(g)
        let rem = max(0, g.target - saved)
        let ratio: Double = g.target > 0 ? min(1, saved / g.target) : 0
        let pct = Int((ratio * 100).rounded())
        if g.target > 0 && rem <= 0 { return "Reached · \(L.money.f(saved))" }
        if (g.auto ?? false) && g.monthly > 0 { return "\(pct)% · auto-saves \(L.money.num(g.monthly))" }
        if g.monthly > 0 && g.target > 0 {
            let n = Int((rem / g.monthly).rounded(.up))
            let by = DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true)
            return "\(by) · \(L.money.num(saved)) of \(L.money.num(g.target))"
        }
        return "\(L.money.f(saved)) of \(L.money.num(g.target))"
    }

    /// As Savings › Deposit: a move into the pot's account, tagged with the pot.
    private func deposit(_ ids: Set<String>, amount: Double?) {
        let g = goal
        before = ids
        asks += 1
        router.add(TxPreset(type: .transfer, name: "Deposit · \(g.name)", amt: amount, to: g.acct, pot: g.id, potDir: .into))
    }

    private func celebrate() {
        Task { @MainActor in
            if !reduce { try? await Task.sleep(for: .milliseconds(350)) }
            bursts += 1
        }
    }
}

/// A trip or event with its own budget. The cover edits it; the pill logs spending on it and
/// bursts once the spending lands.
@MainActor
private struct MacAheadTripCard: View {
    var trip: Trip
    var ledger: Ledger
    var fill: Gradient
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var waiting = false
    @State private var bursts = 0

    var body: some View {
        let L = ledger
        let t = trip
        MacAheadPictureCard(title: t.name, sub: sub(L), fill: fill, editHint: "Edit the trip or event",
                            onEdit: { router.open(.item(.event, who: nil, id: t.id)) }) {
            MacAheadPill(title: "Log spending", bursts: bursts) {
                waiting = true
                router.open(.contrib(t))
            }
            .help("Log spending on \(t.name)")
            .accessibilityLabel("Log spending on \(t.name)")
        }
        .contextMenu {
            Button("Log spending") { waiting = true; router.open(.contrib(t)) }
            Button("Edit") { router.open(.item(.event, who: nil, id: t.id)) }
        }
        .onChange(of: t.spent) { old, new in
            guard waiting, new > old else { return }
            waiting = false
            Task { @MainActor in
                if !reduce { try? await Task.sleep(for: .milliseconds(350)) }
                bursts += 1
            }
        }
        .onChange(of: router.panel == nil) { _, closed in
            guard closed, waiting else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                waiting = false
            }
        }
    }

    /// "Mar 2027 · 3,200 of 9,000", or what it's over by.
    private func sub(_ L: Ledger) -> String {
        let t = trip
        let left = t.budget - t.spent
        let amounts: String = left < 0
            ? "\(L.money.f(-left)) over"
            : (t.when.isEmpty ? "\(L.money.f(t.spent)) of \(L.money.num(t.budget))" : "\(L.money.num(t.spent)) of \(L.money.num(t.budget))")
        return t.when.isEmpty ? amounts : "\(t.when) · \(amounts)"
    }
}

// MARK: Forecast

/// Cash in current and cash accounts over the next 30 days: "Next 30 days", the chart with the
/// cushion dashed, the lowest point, and today's cash and the cash in 30 days.
@MainActor
private struct MacAheadForecastCard: View {
    var L: Ledger
    var fc: Ledger.Forecast
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drawn = false

    var body: some View {
        let series = fc.series
        let cushion = L.cushion
        let minV = series.min() ?? 0
        let minIdx = series.firstIndex(of: minV) ?? 0
        let low = minV < cushion
        let noAccounts = L.accounts.isEmpty
        let end = series.last ?? fc.cash
        let lowest: String = "Lowest \(L.money.f(minV)) on \(shortDay(minIdx)). Your cushion is \(L.money.f(cushion))."
        let line: String = noAccounts ? "Add an account and your bills, and the next 30 days appear here."
            : (low ? lowest + " That’s below your cushion." : lowest)
        let cash: String = "Today \(L.money.f(fc.cash)) · in 30 days \(L.money.f(end))"
        let a11y: String = "Cash forecast: lowest point \(L.money.f(minV)) on \(shortDay(minIdx)), "
            + (low ? "below" : "above") + " your \(L.money.f(cushion)) cushion. " + cash
        VStack(alignment: .leading, spacing: 0) {
            Text("Next 30 days").font(.geist(15)).foregroundStyle(Tok.sub2)
            chart(series, cushion: cushion)
                .frame(height: 90)
                .padding(.top, 10)
                .help(cash)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(a11y)
            Text(line).font(.geist(13)).foregroundStyle(low && !noAccounts ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if !noAccounts {
                Text(cash).font(.geist(13)).foregroundStyle(Tok.sub2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .glassCard(padding: 22, radius: 34)
        .onAppear {
            guard !drawn else { return }
            withAnimation(reduce ? nil : .easeOut(duration: 1.0)) { drawn = true }
        }
    }

    private func chart(_ series: [Double], cushion: Double) -> some View {
        let lo: Double = min(series.min() ?? 0, cushion)
        let hi: Double = max(series.max() ?? 0, cushion)
        return ZStack {
            MacAheadLevelLine(value: cushion, lo: lo, hi: hi)
                .stroke(MacAheadInk.cushion, style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
            MacAheadSeriesLine(values: series, lo: lo, hi: hi)
                .trim(from: 0, to: drawn || reduce ? 1 : 0)
                .stroke(Tok.accentGradient, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
    }

    /// "Jan 2"
    private func shortDay(_ offset: Int) -> String {
        let d = DateKit.cal.date(byAdding: .day, value: offset, to: L.today) ?? L.today
        return "\(DateKit.monthName(DateKit.ym(d), short: true)) \(DateKit.day(d))"
    }
}

/// Where a value sits on the chart: between 20/96 (the highest) and 78/96 (the lowest).
private enum MacAheadPlot {
    static func y(_ v: Double, lo: Double, hi: Double, height h: CGFloat) -> CGFloat {
        let top = h * 20 / 96
        let bottom = h * 78 / 96
        let span = hi - lo
        guard span > 0 else { return (top + bottom) / 2 }
        return top + CGFloat((hi - v) / span) * (bottom - top)
    }
}

private struct MacAheadSeriesLine: Shape {
    var values: [Double]
    var lo: Double
    var hi: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let n = max(values.count - 1, 1)
        for k in values.indices {
            let x = rect.width * CGFloat(k) / CGFloat(n)
            let pt = CGPoint(x: x, y: MacAheadPlot.y(values[k], lo: lo, hi: hi, height: rect.height))
            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

private struct MacAheadLevelLine: Shape {
    var value: Double
    var lo: Double
    var hi: Double

    func path(in rect: CGRect) -> Path {
        let y = MacAheadPlot.y(value, lo: lo, hi: hi, height: rect.height)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: y))
        p.addLine(to: CGPoint(x: rect.width, y: y))
        return p
    }
}

// MARK: Bills and Subscriptions tiles

/// A tile: its picture on top, the title 10 under it and its line 2 under that. Opens its page.
private struct MacAheadTile<Top: View>: View {
    var title: String
    var sub: String
    var aria: String
    var hint: String
    var action: () -> Void
    @ViewBuilder var top: Top

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                top
                Text(title).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.top, 10)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassCard(padding: 14)
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .modifier(MacDebtHover())
        .help(hint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
    }
}

private enum MacAheadCoinState { case paid, late, due }

private struct MacAheadCoinItem: Identifiable {
    let id: String
    let state: MacAheadCoinState
}

/// A bill's coin (16pt): lavender due, red late, faded mint paid.
private struct MacAheadCoin: View {
    var state: MacAheadCoinState

    var body: some View {
        Circle()
            .fill(RadialGradient(stops: stops, center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 15.3))
            .frame(width: 16, height: 16)
            .opacity(state == .paid ? 0.55 : 1)
    }

    private var stops: [Gradient.Stop] {
        let c: [(UInt32, CGFloat)]
        switch state {
        case .paid: c = [(0xF1FFD6, 0), (0xD8F59A, 0.5), (0x8FE3F0, 1)]
        case .late: c = [(0xFFE4E5, 0), (0xF5A0A4, 0.5), (0xD35E67, 1)]
        case .due: c = [(0xF6EEFF, 0), (0xCDB0FF, 0.48), (0x8C6BD8, 1)]
        }
        return c.map { Gradient.Stop(color: Color(hex: $0.0), location: $0.1) }
    }
}

/// Bills: a coin per bill this month (not subscriptions), "📅 Bills" and what's still to go.
@MainActor
private struct MacAheadBillsTile: View {
    var L: Ledger
    var action: () -> Void

    var body: some View {
        let rows: [BillRow] = L.billRows.filter { !$0.bill.sub }
        let toGo: Double = rows.filter { !$0.isPaid }.reduce(0.0) { $0 + $1.bill.amt }
        let sub: String = rows.isEmpty ? "Add your bills" : (toGo > 0 ? "\(L.money.f(toGo)) to go" : "All paid")
        let aria: String = rows.isEmpty ? "Bills, none yet"
            : (toGo > 0 ? "Bills, \(L.money.f(toGo)) still to go in \(L.monthName)" : "Bills, all paid in \(L.monthName)")
        MacAheadTile(title: "📅 Bills", sub: sub, aria: aria, hint: "Opens Bills", action: action) {
            HStack(spacing: 4) {
                ForEach(coins(rows)) { c in MacAheadCoin(state: c.state) }
            }
            .frame(height: 16)
        }
    }

    /// One per bill in date order, at most 8; paid ones make room first.
    private func coins(_ rows: [BillRow]) -> [MacAheadCoinItem] {
        var list = rows
        while list.count > 8, let k = list.firstIndex(where: { $0.isPaid }) {
            list.remove(at: k)
        }
        return list.prefix(8).map { (r: BillRow) -> MacAheadCoinItem in
            let state: MacAheadCoinState = r.isPaid ? .paid : (L.isLate(r.bill, due: r.due) ? .late : .due)
            return MacAheadCoinItem(id: r.id, state: state)
        }
    }
}

/// Subscriptions still charging, and what each comes to a month.
private enum MacAheadSubs {
    static let colors: [Color] = [Color(hex: 0xF3E56B), Color(hex: 0x8FE3F0), Color(hex: 0xCDB0FF),
                                  Color(hex: 0xF5A0A4), MacAheadInk.left, Color(hex: 0xD8F59A)]

    static func color(_ k: Int) -> Color { colors[k % colors.count] }

    /// Not paused, not stopped, not a paid-off loan's.
    static func active(_ L: Ledger) -> [Bill] {
        L.bills.filter { (b: Bill) -> Bool in
            guard b.sub, !(b.paused ?? false), !L.billEnded(b) else { return false }
            if let last = b.stopAfter, last.count >= 10, last < L.todayIso { return false }
            return true
        }
    }

    /// Weekly ones × 52 ÷ 12, yearly ones a twelfth.
    static func monthly(_ b: Bill) -> Double {
        switch b.cycle ?? "month" {
        case "week": return b.amt * 52 / 12
        case "year": return b.amt / 12
        default: return b.amt
        }
    }
}

/// Subscriptions: each one's share of the monthly total as a bar, "🔁 Subscriptions" and the
/// total a month.
@MainActor
private struct MacAheadSubsTile: View {
    var L: Ledger
    var action: () -> Void

    var body: some View {
        let subs = MacAheadSubs.active(L)
        let total: Double = subs.reduce(0.0) { $0 + MacAheadSubs.monthly($1) }
        let sub: String = subs.isEmpty ? "Add your subscriptions" : "\(L.money.f(total)) a month"
        let aria: String = subs.isEmpty ? "Subscriptions, none yet" : "Subscriptions, \(L.money.f(total)) a month"
        MacAheadTile(title: "🔁 Subscriptions", sub: sub, aria: aria, hint: "Opens Subscriptions", action: action) {
            MacAheadSliceBar(slices: slices(subs), height: 10)
        }
    }

    private func slices(_ subs: [Bill]) -> [MacAheadSlice] {
        subs.enumerated().map { pair -> MacAheadSlice in
            MacAheadSlice(id: pair.element.id, value: MacAheadSubs.monthly(pair.element),
                          fill: AnyShapeStyle(MacAheadSubs.color(pair.offset)))
        }
    }
}

// MARK: Slice bars

private struct MacAheadSlice: Identifiable {
    let id: String
    let value: Double
    let fill: AnyShapeStyle
}

/// Coloured slices 2 apart, each as wide as its share, rounded at the ends; the empty track
/// when there's nothing to show.
private struct MacAheadSliceBar: View {
    var slices: [MacAheadSlice]
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let shown: [MacAheadSlice] = slices.filter { $0.value > 0 }
        let total: Double = shown.reduce(0.0) { $0 + $1.value }
        GeometryReader { g in
            let gaps = CGFloat(max(0, shown.count - 1)) * 2
            let room = max(0, g.size.width - gaps)
            HStack(spacing: 2) {
                ForEach(shown) { s in
                    Rectangle().fill(s.fill)
                        .frame(width: total > 0 ? room * CGFloat(s.value / total) : 0)
                }
            }
        }
        .frame(height: height)
        .background { if shown.isEmpty { MacAheadInk.b8 } }
        .clipShape(Capsule())
        .animation(Motion.pick(reduce), value: total)
        .accessibilityHidden(true)
    }
}

// MARK: Planned buys

/// The numbers behind each planned buy (Plan ahead and the planned panel).
enum MacBuys {
    /// The rows' colours in turn.
    static let colors: [Color] = [Color.dyn(0xF3E56B, 0x7A5F00), Color(hex: 0x8FE3F0), Color.dyn(0xF5A0A4, 0xB0353F),
                                  Color(hex: 0xD7C6FF), Color.dyn(0x9FE8CF, 0x1B6B52)]
    /// A new buy's tile and icon.
    static let newColor = Color(hex: 0xD8F59A)
    static let newIcon = "🛍️"
    /// Icons to pick from.
    static let icons = ["🛍️", "🛋️", "💻", "📱", "🛞", "🚗", "🍰", "💍", "✈️", "🎁", "🏠", "👶", "🎮", "📺", "🧺", "🪴"]

    /// The month you expect to buy it ("yyyy-MM"), when it has one.
    static func month(_ p: Planned) -> String? {
        guard let m = p.month, m.count >= 7 else { return nil }
        return String(m.prefix(7))
    }

    static func saved(_ p: Planned) -> Double { max(0, p.saved ?? 0) }

    static func icon(_ p: Planned?) -> String {
        guard let i = p?.icon, !i.isEmpty else { return newIcon }
        return i
    }

    /// Whole months from this one to the buy's month, at least 1.
    static func monthsLeft(_ L: Ledger, _ month: String) -> Int {
        let (ya, ma) = DateKit.parts(L.calendarYm)
        let (yb, mb) = DateKit.parts(month)
        return max(1, (yb * 12 + mb) - (ya * 12 + ma))
    }

    /// What to set aside each month: (cost − saved) ÷ months left, rounded up to the next 10;
    /// 0 once it's all saved.
    static func perMonth(cost: Double, saved: Double, months: Int) -> Double {
        let rest: Double = max(0, cost - saved)
        let per: Double = rest / Double(max(1, months))
        return (per / 10).rounded(.up) * 10
    }

    /// A buy's monthly set-aside; nil while it has no cost or no month.
    static func perMonth(_ p: Planned, _ L: Ledger) -> Double? {
        guard p.cost > 0, let m = month(p) else { return nil }
        return perMonth(cost: p.cost, saved: saved(p), months: monthsLeft(L, m))
    }

    /// In month order (no month last), else as they were added.
    static func sorted(_ L: Ledger) -> [Planned] {
        let indexed = Array(L.planned.enumerated())
        let ordered = indexed.sorted { x, y in
            let a: String = month(x.element) ?? "9999-99"
            let b: String = month(y.element) ?? "9999-99"
            if a != b { return a < b }
            return x.offset < y.offset
        }
        return ordered.map { $0.element }
    }

    static func color(_ k: Int) -> Color { colors[max(0, k) % colors.count] }

    /// A buy's colour: its place in the list.
    static func color(of p: Planned, _ L: Ledger) -> Color {
        guard let k = sorted(L).firstIndex(where: { $0.id == p.id }) else { return newColor }
        return color(k)
    }

    /// `both` once you've both said yes, else "waiting on Eman" or "waiting on you both".
    static func voteNote(_ L: Ledger, _ p: Planned, both: String) -> String {
        if p.A && p.B { return both }
        if p.A { return "waiting on " + L.household.nameB }
        if p.B { return "waiting on " + L.household.nameA }
        return "waiting on you both"
    }

    /// The panel's months: the next 12, plus the buy's own when it's outside them.
    static func monthChoices(_ L: Ledger, keeping m: String) -> [String] {
        var out: [String] = (1...12).map { DateKit.addMonths(L.calendarYm, $0) }
        if !m.isEmpty && !out.contains(m) {
            out.append(m)
            out.sort()
        }
        return out
    }
}

/// A buy's slice of the month.
private struct MacBuyPart: Identifiable {
    let id: String
    let amount: Double
    let color: Color
}

/// A month of money for the bar: what comes in, the bills, the budget, the buys' set-asides
/// and what's left.
private struct MacBuyMonth {
    let income: Double
    let bills: Double
    let budget: Double
    let buys: Double

    var left: Double { income - bills - budget - buys }

    init(_ L: Ledger, buys: Double) {
        income = L.income
        bills = MacBuyMonth.bills(L)
        budget = MacBuyMonth.budget(L)
        self.buys = buys
    }

    /// As Budget's bills: each bill this month (what was paid, else its amount; a loan's bill
    /// counts with the debts), each debt's monthly payment (card plans post into a category)
    /// and the payoff plan's extra.
    static func bills(_ L: Ledger) -> Double {
        let loanIds = Set(L.debts.map(\.id))
        var sum = 0.0
        for r in L.billRows {
            if let id = r.bill.debtId, loanIds.contains(id) { continue }
            let key = "bill-\(r.bill.id)-\(r.paidKey)"
            let paid: Tx? = r.isPaid ? L.tx.first(where: { $0.id == key }) : nil
            sum += paid?.amt ?? r.bill.amt
        }
        let planIds = Set(L.plans.map(\.id))
        let debts: Double = L.allDebts.filter { !planIds.contains($0.id) }.reduce(0.0) { $0 + $1.min }
        return sum + debts + L.extraPayment
    }

    /// The spending jars' limits (categories that aren't bills), pocket money and the goals'
    /// monthly savings.
    static func budget(_ L: Ledger) -> Double {
        var sum = L.goalsMonthly
        for r in L.rows {
            if r.group == .personal {
                sum += r.limit
                continue
            }
            let j = L.jar(of: r)
            if j != "bill" { sum += r.limit }
        }
        return sum
    }
}

/// The month bar (16 tall): bills, budget, each buy in its colour and what's left; the key
/// under it.
@MainActor
private struct MacBuyMonthBar: View {
    var L: Ledger
    var month: MacBuyMonth
    var buys: [MacBuyPart]

    var body: some View {
        let over = month.left < 0
        let leftText: String = over ? "Over \(L.money.f(-month.left))" : "Left \(L.money.f(month.left))"
        VStack(alignment: .leading, spacing: 0) {
            MacAheadSliceBar(slices: slices, height: 16).padding(.top, 10)
            FlowRow(spacing: 12) {
                key("Bills", AnyShapeStyle(MacAheadInk.billSlice))
                key("Budget", AnyShapeStyle(MacAheadInk.budgetSlice))
                key("Buys", AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xF3E56B), Color(hex: 0xF5A0A4)],
                                                         startPoint: .leading, endPoint: .trailing)))
                key(leftText, AnyShapeStyle(MacAheadInk.left), color: over ? Tok.hot : Tok.sub)
            }
            .padding(.top, 8)
        }
        .help(aria)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    private var slices: [MacAheadSlice] {
        var out: [MacAheadSlice] = [
            MacAheadSlice(id: "bills", value: month.bills, fill: AnyShapeStyle(MacAheadInk.billSlice)),
            MacAheadSlice(id: "budget", value: month.budget, fill: AnyShapeStyle(MacAheadInk.budgetSlice)),
        ]
        for b in buys {
            out.append(MacAheadSlice(id: "buy-" + b.id, value: b.amount, fill: AnyShapeStyle(b.color)))
        }
        out.append(MacAheadSlice(id: "left", value: max(0, month.left), fill: AnyShapeStyle(MacAheadInk.left)))
        return out
    }

    /// "Each month: bills AED 17,987, budget AED 7,000, planned buys AED 2,750, left AED 3,763
    /// of AED 31,500 coming in"
    private var aria: String {
        let m = L.money
        let rest: String = month.left < 0 ? "over by \(m.f(-month.left))" : "left \(m.f(month.left))"
        let parts: String = "bills \(m.f(month.bills)), budget \(m.f(month.budget)), planned buys \(m.f(month.buys))"
        return "Each month: " + parts + ", " + rest + " of \(m.f(month.income)) coming in"
    }

    private func key(_ text: String, _ swatch: AnyShapeStyle, color: Color = Tok.sub) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3, style: .circular).fill(swatch).frame(width: 9, height: 9)
            Text(text).font(.geist(11)).foregroundStyle(color).lineLimit(1)
        }
    }
}

/// "Planned buys" with what they take a month, the month bar, a row per buy and "+ Plan a buy".
@MainActor
private struct MacAheadBuysCard: View {
    var L: Ledger
    @Environment(MacRouter.self) private var router

    var body: some View {
        let buys = MacBuys.sorted(L)
        let parts: [MacBuyPart] = buys.enumerated().map { pair -> MacBuyPart in
            let amount: Double = MacBuys.perMonth(pair.element, L) ?? 0
            return MacBuyPart(id: pair.element.id, amount: amount, color: MacBuys.color(pair.offset))
        }
        let total: Double = parts.reduce(0.0) { $0 + $1.amount }
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Planned buys").font(.geist(15)).foregroundStyle(Tok.sub2)
                    .accessibilityLabel("Planned buys, \(L.money.f(total)) a month to set aside")
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text("\(L.money.f(total))/mo").font(.geist(13)).foregroundStyle(Tok.sub)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .accessibilityHidden(true)
            }
            MacBuyMonthBar(L: L, month: MacBuyMonth(L, buys: total), buys: parts)
            ForEach(Array(buys.enumerated()), id: \.element.id) { k, p in
                MacBuyRow(item: p, ledger: L, color: MacBuys.color(k), first: k == 0)
            }
            if buys.isEmpty {
                MacAheadSoftNote("Nothing planned yet. Plan a buy to see what to set aside each month.").padding(.top, 8)
            }
            GlowButton("Plan a buy", icon: "plus", kind: .glass, full: true, height: 48, fontSize: 15) {
                router.open(.item(.planned, who: nil, id: nil))
            }
            .padding(.top, 10)
            .help("A big buy you both vote on, with what to set aside each month")
            .accessibilityHint("Opens a new planned buy")
        }
        .glassCard(padding: 22, radius: 34)
    }
}

/// A buy's tile (30% corners, the buy's colour, a 2pt light ring inside).
struct MacBuyIcon: View {
    var icon: String
    var color: Color
    var size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .circular)
        Text(icon).font(.system(size: size / 2))
            .frame(width: size, height: size)
            .background(shape.fill(color))
            .overlay(shape.strokeBorder(MacAheadInk.iconRing, lineWidth: 2))
    }
}

/// NEED or WANT (10/600, .04em, mint or lavender).
struct MacBuyKindBadge: View {
    var kind: String

    var body: some View {
        let need = kind == "need"
        Text(need ? "NEED" : "WANT").font(.geist(10, .semibold)).tracking(em: 0.04, size: 10)
            .foregroundStyle(MacAheadInk.badgeText)
            .padding(.vertical, 2).padding(.horizontal, 7)
            .background(Capsule().fill(need ? MacAheadInk.need : MacAheadInk.want))
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// Saved so far (6 tall, the buy's colour).
private struct MacBuySavedTrack: View {
    var ratio: Double
    var color: Color

    var body: some View {
        Capsule().fill(MacAheadInk.b8)
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule().fill(color).frame(width: g.size.width * CGFloat(Money.pct(ratio)))
                }
            }
            .clipShape(Capsule())
    }
}

/// A buy: its icon (42), the name with NEED or WANT, saved so far under it, and on the right
/// the set-aside over "/mo ·" and its month. Click to open the planned panel. Right-click for
/// whether it fits, both votes, Mark bought (once you've both said yes), Edit and Delete.
@MainActor
private struct MacBuyRow: View {
    var item: Planned
    var ledger: Ledger
    var color: Color
    var first: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var confirmBuy = false
    @State private var confirmDelete = false

    var body: some View {
        let L = ledger
        let p = item
        let a = L.household.nameA
        let b = L.household.nameB
        let both = p.A && p.B
        let me = store.me
        let mine: Bool = me == .a ? p.A : p.B
        Button(action: open) { content(L) }
            .buttonStyle(.press)
            .modifier(MacDebtHover())
            .help(L.verdict(p) + " · " + MacBuys.voteNote(L, p, both: "both said yes"))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(aria(L))
            .accessibilityHint("Opens it to change the cost, month or note")
            .accessibilityAddTraits(.isButton)
            .accessibilityActions {
                if me != .joint {
                    Button(mine ? "Take back your yes" : "Say yes") { store.vote(p, who: me) }
                }
                if both {
                    Button("Mark bought") { confirmBuy = true }
                }
            }
            .contextMenu {
                Section(L.verdict(p)) {
                    Button { store.vote(p, who: .a) } label: {
                        Label(p.A ? "\(a) takes back yes" : "\(a) says yes", systemImage: p.A ? "xmark" : "checkmark")
                    }
                    Button { store.vote(p, who: .b) } label: {
                        Label(p.B ? "\(b) takes back yes" : "\(b) says yes", systemImage: p.B ? "xmark" : "checkmark")
                    }
                    if both {
                        Button { confirmBuy = true } label: { Label("Mark bought", systemImage: "bag") }
                    }
                }
                Button(action: open) { Label("Edit", systemImage: "pencil") }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
            }
            .confirmationDialog("Mark \(p.name) bought?", isPresented: $confirmBuy, titleVisibility: .visible) {
                Button("Mark bought") { store.buyPlanned(p, account: L.mainAccountId ?? "") }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Logs \(L.money.f(p.cost)) as a Shopping expense today and takes it off the plan.")
            }
            .confirmationDialog("Delete \(p.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { store.deletePlanned(p.id) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("It comes off the plan.")
            }
    }

    private func open() { router.open(.item(.planned, who: nil, id: item.id)) }

    private func content(_ L: Ledger) -> some View {
        let p = item
        let ratio: Double = p.cost > 0 ? MacBuys.saved(p) / p.cost : 0
        let per: Double? = MacBuys.perMonth(p, L)
        let amount: String = per.map { L.money.num($0) } ?? "—"
        let when: String = MacBuys.month(p).map { DateKit.monthName($0, short: true) } ?? "no month"
        return HStack(spacing: 12) {
            MacBuyIcon(icon: MacBuys.icon(p), color: color, size: 42)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(p.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    if let k = p.kind, k == "need" || k == "want" { MacBuyKindBadge(kind: k) }
                    if p.A && p.B {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 12))
                            .foregroundStyle(Tok.cap)
                            .accessibilityHidden(true)
                    }
                }
                MacBuySavedTrack(ratio: ratio, color: color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                Text(amount).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text("/mo ·").font(.geist(11)).foregroundStyle(Tok.sub)
                    .padding(.top, 2)
                Text(when).font(.geist(11)).foregroundStyle(Tok.sub)
            }
            .fixedSize()
        }
        .padding(.vertical, 10)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if !first { Rectangle().fill(MacAheadInk.upLine).frame(height: 1) }
        }
    }

    /// "Stand mixer, want, AED 1,600 by January, AED 1,200 saved, set aside AED 400 a month,
    /// waiting on Bashar"
    private func aria(_ L: Ledger) -> String {
        let p = item
        let m = L.money
        let kind: String = p.kind == "need" ? ", need" : (p.kind == "want" ? ", want" : "")
        let cost: String = p.cost > 0 ? m.f(p.cost) : "no cost yet"
        let by: String = MacBuys.month(p).map { " by " + DateKit.monthName($0) } ?? ", no month yet"
        let per: String = MacBuys.perMonth(p, L).map { ", set aside \(m.f($0)) a month" } ?? ""
        let votes: String = ", " + MacBuys.voteNote(L, p, both: "both said yes")
        return p.name + kind + ", " + cost + by + ", \(m.f(MacBuys.saved(p))) saved" + per + votes
    }
}

/// The little jar (34 × 44): glass, the liquid at what's saved, the shine.
struct MacBuyJar: View {
    var level: Double

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 12, bottomTrailingRadius: 12,
                                           topTrailingRadius: 9, style: .circular)
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            ZStack {
                shape.fill(MacAheadInk.jarGlass)
                LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: h * CGFloat(Money.pct(level)))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                RoundedRectangle(cornerRadius: 8, style: .circular).fill(MacAheadInk.jarShine)
                    .frame(width: w * 0.12, height: h * 0.6)
                    .position(x: w * 0.24, y: h * 0.38)
                shape.stroke(MacAheadInk.jarEdge, lineWidth: 3)
            }
            .frame(width: w, height: h)
            .clipShape(shape)
        }
        .accessibilityHidden(true)
    }
}
