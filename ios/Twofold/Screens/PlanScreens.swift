import SwiftUI
import UIKit

// MARK: Plan ahead (tab)

/// Plan ahead (Plan7Duo, Plan7Fold, Plan7Up): a look ahead.
/// - The 30-day forecast (Fix28Plan): the lowest balance and its day against the cushion, the
///   line, a coin per payment. Folded and upright: first, under the title; open Duo: at the top
///   of the right column.
/// - Coming up: the money that moves, grouped by week (This week, Next week, Week after, Later),
///   over the next 3 weeks or through the end of the month after next, with the total going
///   out: the same payments the forecast counts (`MoneyAhead`): bills, subscriptions (yearly
///   ones in their renewal month, paused ones never), loans, card statements, the rent, parents'
///   and studio cheques, the payoff plan's extra and pay. A bill row opens Bills (a
///   subscription opens Subscriptions); a debt row opens Debts; a cheque the rent jar or Studio
///   cheques.
/// - Debt-free: both dates, 🏁 Normal end and ⚡ Faster, from the same plans as Debts, with
///   what's left, the monthly amount, cards and loans: opens Debts under More. Then two
///   tiles: Bills (a coin per bill this month, what's still to go) and Subscriptions (each
///   one's share of the monthly total), each opening its page.
/// - Cash, goals and buys: goals and trips as picture cards (Add 500 with the burst, Log
///   spending), then Planned buys: the month bar (bills, budget, each buy's set-aside and
///   what's left), a row per buy (icon, NEED or WANT,
///   saved so far, the monthly set-aside and its month) and Plan a buy. A buy opens its sheet.
///   Under them: the Wait list (Wait26, things not bought yet, waiting a few days) and Studio
///   cheques, each a link card opening its page.
/// Open Duo: two columns, the left one ending on the hinge, each scrolling on its own (the
/// shell gives this tab the whole width); the buy sheet slides in over the right column.
/// Folded and upright: one column in the same order; the buy sheet is a bottom sheet.
@MainActor
struct PlanAheadView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var range: PlanRange = .three
    /// The buy sheet on the open Duo (folded and upright use `router.form`).
    @State private var buySheet: PlanBuyTarget?

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        Group {
            if let L = store.ledger() {
                if wide { wideBody(L) } else { narrowBody(L) }
            }
        }
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
        // Folding the phone (or a half pane) drops the side sheet; the bottom sheet takes over.
        .onChange(of: wide) { _, now in if !now { buySheet = nil } }
    }

    // MARK: Layouts

    /// Plan7Duo: the left pane up to the hinge (18 top, 20 left, 14 right, 24 bottom), the
    /// right pane to the rail (18 top, 14 left, 12 right), each scrolling on its own.
    private func wideBody(_ L: Ledger) -> some View {
        let fc = L.forecast()
        return GeometryReader { g in
            // The left pane ends on the hinge: half the whole screen, minus the leading inset.
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { comingColumn(L, fc) }
                        .padding(.top, 18).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: left)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Coming up")
                .accessibilityHidden(buySheet != nil)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { lookingColumn(L, fc, header: true) }
                        .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Cash, goals and buys")
                .accessibilityHidden(buySheet != nil)
            }
            .overlay(alignment: .trailing) { buyPanel(width: g.size.width - left) }
            .animation(Motion.pick(reduce, Motion.settle), value: buySheet?.id)
        }
    }

    /// ".sheetbg.duo": the page dimmed and the sheet down the right half, full height, its
    /// left corners rounded 28. Tap the dimmed page to close.
    @ViewBuilder
    private func buyPanel(width: CGFloat) -> some View {
        if let t = buySheet {
            ZStack(alignment: .trailing) {
                PlanInk.scrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { closeBuy() }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                PlanBuyPanel(editing: t.buy, close: closeBuy)
                    .frame(width: max(320, width))
                    .frame(maxHeight: .infinity)
                    .id(t.id)
                    .transition(reduce ? .opacity : .move(edge: .trailing))
            }
        }
    }

    /// A buy, or a new one (nil): the side sheet on the open Duo, else the bottom sheet.
    private func openBuy(_ p: Planned?) {
        if wide {
            buySheet = PlanBuyTarget(buy: p)
        } else {
            router.form = .planned(p)
        }
    }

    private func closeBuy() { buySheet = nil }

    /// Plan7Fold (16 left, the rail on the right) and Plan7Up / ordinary iPhones (18 each side,
    /// the bottom bar under it): one column, Coming up first, then goals, cash and buys.
    private func narrowBody(_ L: Ledger) -> some View {
        let fc = L.forecast()
        let tight = railShown || halfPane
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                comingColumn(L, fc, forecast: true)
                lookingColumn(L, fc, header: false).padding(.top, 12)
            }
            .padding(.top, 18)
            .padding(.leading, tight ? 16 : 18)
            .padding(.trailing, tight ? 8 : 18)
            .padding(.bottom, (tight ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Coming up (left column)

    /// Folded and upright put the forecast first, under the title (Fix28Plan); the open Duo has
    /// it at the top of the right column.
    @ViewBuilder
    private func comingColumn(_ L: Ledger, _ fc: Ledger.Forecast, forecast: Bool = false) -> some View {
        let end = PlanAhead.end(L, range)
        let items = PlanAhead.items(L, fc, through: end)
        let weeks = PlanAhead.weeks(L, items)
        let out: Double = items.filter { $0.amt < 0 }.reduce(0.0) { $0 - $1.amt }
        PlanHead(cap: capLine(L), title: "Plan ahead", size: 28, sync: true)
        if forecast {
            PlanForecastCard(L: L, fc: fc).rise(0)
        }
        PlanLay(title: "Coming up") {
            PlanLayText("\(L.money.f(out)) going out")
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: out)
        }
        rangeChips(L).padding(.horizontal, 2).padding(.bottom, 10)
        VStack(alignment: .leading, spacing: 12) {
            if weeks.isEmpty {
                PlanSoftNote(range == .three ? "Nothing coming up in the next 3 weeks."
                                             : "Nothing coming up through \(PlanAhead.lastMonthName(L)).")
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

    /// Next 3 weeks / Through February (36 tall, 13pt, 14 sides, 8 apart).
    private func rangeChips(_ L: Ledger) -> some View {
        let last = PlanAhead.lastMonthName(L)
        return HStack(spacing: 8) {
            Chip("Next 3 weeks", on: range == .three, height: 36, fontSize: 13, hPad: 14) { pick(.three) }
            Chip("Through \(last)", on: range == .all, height: 36, fontSize: 13, hPad: 14) { pick(.all) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How far ahead")
    }

    private func pick(_ r: PlanRange) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { range = r }
    }

    /// A week (".card", 10 × 16 × 6): its caption (4 above and below), then its rows.
    private func weekCard(_ w: PlanWeek, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(w.title).padding(.vertical, 4)
            ForEach(Array(w.rows.enumerated()), id: \.element.id) { k, r in
                PlanUpRow(item: r, L: L, first: k == 0, open: opener(r))
            }
        }
        .padding(.top, 4)
        .glassCard(vertical: 6, horizontal: 16)
    }

    /// Bills open Bills (subscriptions open Subscriptions); loans, cards and the payoff plan
    /// open Debts; the rent and parents' cheques open the rent jar, the studio cheques their
    /// page. Pay is a note.
    private func opener(_ r: PlanItem) -> (() -> Void)? {
        switch r.kind {
        case .bill:
            if r.sub { return { router.openSubs() } }
            return { router.openBills() }
        case .debt: return { router.openDebts() }
        case .cheque:
            if r.source == .studio { return { router.open(.studio) } }
            return { router.open(.rentJar) }
        case .income: return nil
        }
    }

    /// "💳 Debt-free" and the chevron, then both dates side by side from the same plans as Debts
    /// (Fix28Plan): "🏁 Normal end" (`payoffNormal`) and "⚡ Faster" (`payoffFaster`, in the lime).
    /// Not on the board, kept from before: what's left, the monthly amount and the counts, under
    /// the title. Opens Debts under More.
    private func debtLine(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let none = debts.isEmpty
        let owed: Double = debts.reduce(0.0) { $0 + $1.balance }
        let monthly: Double = L.debtMonthly + L.extraPayment
        let normal: String = L.debtFreeLabel
        let faster: String = L.debtFreeFasterLabel
        let counts = PlanAhead.debtCounts(L)
        let money = "\(L.money.f(owed)) left · \(L.money.f(monthly)) a month"
        let sub: String = none ? (counts.isEmpty ? "Nothing owed" : "Nothing owed · " + counts)
            : (counts.isEmpty ? money : money + " · " + counts)
        let aria: String = none ? "Debt-free, nothing owed. Opens Debts in More"
            : "Debt-free: normal end \(normal), faster \(faster). \(L.money.f(owed)) left, \(L.money.f(monthly)) a month. Opens Debts in More"
        return Button { router.openDebts() } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text("💳 Debt-free").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LineGlyph(name: "chevron.right", size: 18, weight: 2.2).foregroundStyle(Tok.text).opacity(0.6)
                }
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
                if !none {
                    HStack(alignment: .top, spacing: 12) {
                        PlanDebtDate(label: "🏁 Normal end", value: normal,
                                     color: normal == "Not at this rate" ? Tok.hot : Tok.text)
                        PlanDebtDate(label: "⚡ Faster", value: faster,
                                     color: faster == "Not at this rate" ? Tok.hot : PayoffLook.fast)
                    }
                    .padding(.top, 10)
                }
            }
            .multilineTextAlignment(.leading)
            .glassCard(vertical: 16, horizontal: 18)
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Opens Debts")
        .accessibilityAddTraits(.isButton)
    }

    /// Two tiles side by side (10 apart, the same height): Bills and Subscriptions.
    private func billTiles(_ L: Ledger) -> some View {
        HStack(alignment: .top, spacing: 10) {
            PlanBillsTile(L: L) { router.openBills() }
            PlanSubsTile(L: L) { router.openSubs() }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Cash, goals and buys (right column)

    @ViewBuilder
    private func lookingColumn(_ L: Ledger, _ fc: Ledger.Forecast, header: Bool) -> some View {
        if header {
            PlanHead(cap: "Looking ahead", title: "Cash, goals and buys", size: 22)
            PlanForecastCard(L: L, fc: fc).rise(0)
        }
        forYouTwo(L)
        PlanBuysCard(L: L, open: openBuy).padding(.top, 12).rise(4)
        waitLine(L).padding(.top, 12).rise(5)
        studioLine(L).padding(.top, 12).rise(6)
    }

    /// Wait list (Wait26), beside the planned buys: how many things are waiting, the one ready
    /// to ask (or asking next) and how many are ready; opens the Wait list page.
    private func waitLine(_ L: Ledger) -> some View {
        let today = L.todayIso
        let list: [WaitItem] = WaitList.waiting(L.household)
        let ready: [WaitItem] = list.filter { WaitList.isReady($0, today: today) }
        let title: String = list.isEmpty ? "Wait list" : "Wait list · \(list.count) waiting"
        let sub: String
        if let r = ready.first {
            sub = "Ready: \(r.name). Still want it?"
        } else if let n = list.first {
            sub = "\(n.name) asks \(WaitList.dayWord(n.due, today: today))"
        } else {
            sub = "Want something? Park it for a few days before you buy it"
        }
        let label: String? = ready.isEmpty ? nil : "\(ready.count) ready"
        let readyWord: String = label.map { ". \($0)" } ?? ""
        return PlanLinkCard(icon: "❄️", title: title, sub: sub, label: label, aria: "\(title). \(sub)\(readyWord)",
                            hint: "Opens the wait list") { router.open(.waitList(nil)) }
    }

    /// Studio cheques (Chq25), beside the planned buys: the next cheque's date and amount, what
    /// to put away a month and what's in; opens the Studio cheques page.
    private func studioLine(_ L: Ledger) -> some View {
        let m = L.money
        let rows = StudioPlan.rows(L.household, today: L.todayIso)
        let next: StudioRow? = StudioPlan.next(rows)
        let title: String
        let sub: String
        if let n = next {
            title = "Studio cheques · \(RentJar.shortDay(n.cheque.due))"
            sub = "\(m.f(n.monthly)) a month · \(m.num(n.saved)) of \(m.num(n.cheque.amt)) in"
        } else if rows.isEmpty {
            title = "Studio cheques"
            sub = "Buying a place in cheques? See what to put away each month"
        } else {
            title = "Studio cheques"
            sub = "All \(rows.count) cleared"
        }
        let clearedCount: Int = rows.filter { $0.state == .cleared }.count
        let label: String? = rows.isEmpty ? nil : "\(clearedCount) of \(rows.count) cleared"
        let aria: String = "\(title). \(sub)"
        return PlanLinkCard(icon: "🏗️", title: title, sub: sub, label: label, aria: aria,
                            hint: "Opens Studio cheques") { router.open(.studio) }
    }

    /// "FOR YOU TWO … 4 GOALS · ADD", then the picture cards two across, 10 apart.
    @ViewBuilder
    private func forYouTwo(_ L: Ledger) -> some View {
        let items: [PlanPictureItem] = L.goals.map { PlanPictureItem.goal($0) } + L.trips.map { PlanPictureItem.trip($0) }
        PlanLay(title: "For you two") {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if !items.isEmpty { PlanLayText(PlanAhead.pictureCount(L)) }
                addPictureMenu
            }
        }
        if items.isEmpty {
            EmptyState(icon: "🎯", title: "Nothing planned yet",
                       text: "Add a goal you’re saving towards, or a trip or event with its own budget.",
                       action: (label: "New goal", run: { router.form = .pot(nil) }))
                .glassCard(padding: 22, radius: 34)
                .rise(2)
        } else {
            pictureGrid(items, L).rise(2)
        }
    }

    /// Not on the board: "Add" (in the caption green) after the count, taking no more room
    /// than the caption line; its tap area is 44 tall.
    private var addPictureMenu: some View {
        Menu {
            Button { router.form = .pot(nil) } label: { Label("New goal", systemImage: "target") }
            Button { router.form = .trip(nil) } label: { Label("New trip or event", systemImage: "airplane") }
        } label: {
            PlanLayText("Add", color: Tok.cap)
                .padding(.vertical, 16).padding(.horizontal, 8)
                .contentShape(Rectangle())
        }
        .padding(.vertical, -16).padding(.horizontal, -8)
        .accessibilityLabel("Add a goal, trip or event")
    }

    /// Two columns, 10 apart. Plain stacks (not lazy) so each card keeps its Added state.
    private func pictureGrid(_ items: [PlanPictureItem], _ L: Ledger) -> some View {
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

    @ViewBuilder private func picture(_ item: PlanPictureItem, _ k: Int, _ L: Ledger) -> some View {
        let fill = PlanInk.cover(k)
        switch item {
        case .goal(let g):
            PlanGoalCard(goal: g, ledger: L, fill: fill).id(item.id)
        case .trip(let t):
            PlanTripCard(trip: t, ledger: L, fill: fill).id(item.id)
        }
    }

}

// MARK: Headings

/// A pane's heading (4 in, 4 down, 12 under): the caption, then the title 2 under it
/// (28pt on the left, 22pt on the right; 600, -0.02em).
private struct PlanHead: View {
    var cap: String
    var title: String
    var size: CGFloat
    /// The page's main title: the sync line goes under it when sync needs a look.
    var sync = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(cap)
            Text(title).font(.geist(size, .semibold)).tracking(em: -0.02, size: size)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if sync { SyncIssueLine() }
        }
        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The ".lay" line: 11pt medium uppercase, .08em, grey; 16 above, 6 in, 10 below.
private struct PlanLay<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            PlanLayText(title).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.top, 16).padding(.horizontal, 6).padding(.bottom, 10)
    }
}

/// The ".lay" type. Its box is 11pt tall, as on the board (`11px/1`).
private struct PlanLayText: View {
    var text: String
    var color: Color = Tok.sub
    /// Half of what Geist adds to an 11pt line, scaled with Dynamic Type like the text.
    @ScaledMetric(relativeTo: .body) private var trim: CGFloat = 1.65
    init(_ text: String, color: Color = Tok.sub) { self.text = text; self.color = color }

    var body: some View {
        Text(text.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.vertical, -trim)
    }
}

// MARK: Coming up rows

private enum PlanRange { case three, all }

/// What a row is; also its order on a day.
private enum PlanKind: Int { case debt = 0, bill, cheque, income }

private struct PlanItem: Identifiable {
    let id: String
    /// "yyyy-MM-dd"
    let iso: String
    let name: String
    let note: String
    /// Positive comes in, negative goes out.
    let amt: Double
    let kind: PlanKind
    /// Overdue: the note in the warm red.
    var hot: Bool = false
    /// A subscription's charge: opens Subscriptions instead of Bills.
    var sub: Bool = false
    /// What it is in the model (which page a cheque opens).
    var source: AheadKind = .bill
}

private struct PlanWeek: Identifiable {
    let index: Int
    let title: String
    var rows: [PlanItem]
    var id: Int { index }
}

/// A row (".urow", 10 above and below, 12 apart): the date (15/600 over the weekday 10pt,
/// 46 wide), the 8pt dot, the name (14) over its note (12, grey), the amount (14/500) and,
/// when it opens a page, the chevron (18, at 60%). The line above every row but the first.
@MainActor
private struct PlanUpRow: View {
    var item: PlanItem
    var L: Ledger
    var first: Bool
    var open: (() -> Void)?

    var body: some View {
        if let open {
            Button(action: open) { content }
                .buttonStyle(.press)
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
        switch item.kind {
        case .bill: return item.sub ? "Opens Subscriptions" : "Opens Bills"
        case .cheque: return item.source == .studio ? "Opens Studio cheques" : "Opens the rent jar"
        default: return "Opens Debts"
        }
    }

    /// Paper draws the rows that open a page in the link green (".paper a"); Night in white.
    private var ink: Color { open == nil ? Tok.text : PlanInk.link }

    private var dot: Color {
        switch item.kind {
        case .debt: return PlanInk.debtDot
        case .bill: return Tok.text
        case .cheque: return PlanInk.chequeSlice
        case .income: return Tok.cap
        }
    }

    /// "−3,758", "+31,500", or nothing.
    private var amount: String? {
        if item.amt == 0 { return nil }
        return item.amt > 0 ? "+" + L.money.num(item.amt) : L.money.num(item.amt)
    }

    /// "Tue 15, Debt payments, out AED 3,758, From your payoff plan"
    private var aria: String {
        let date: String = PlanAhead.weekday(item.iso) + " " + PlanAhead.dayText(L, item.iso)
        let head: String = date + ", " + item.name
        let money: String = item.amt == 0 ? "" : (item.amt > 0 ? ", in " : ", out ") + L.money.f(abs(item.amt))
        return head + money + ", " + item.note
    }

    private var content: some View {
        HStack(spacing: 12) {
            VStack(spacing: 2) {
                Text(PlanAhead.dayText(L, item.iso)).font(.geist(15, .semibold)).foregroundStyle(ink)
                    .multilineTextAlignment(.center).lineLimit(2)
                Text(PlanAhead.weekday(item.iso).uppercased()).font(.geist(10)).tracking(em: 0.06, size: 10)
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
            if !first { Rectangle().fill(PlanInk.upLine).frame(height: 1) }
        }
    }
}

/// One of the debt-free dates (".ds"): its label (13, grey) over the month (22/600, -0.02em, 4 under).
private struct PlanDebtDate: View {
    var label: String
    var value: String
    var color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
            Text(value).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A ".card.icard" link (14 × 16, 12 apart): the 36pt tile, the title (15/500) over its line
/// (12/500 grey, 3 under), an optional grey word (12) and the chevron.
private struct PlanLinkCard: View {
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: Coming up: the numbers

/// Everything in Coming up, worked out from the ledger. Dates are "yyyy-MM-dd" strings in
/// calendar months (as bills are marked paid and loans fall due).
private enum PlanAhead {
    static let weekTitles = ["This week", "Next week", "Week after", "Later"]

    /// The last day shown: today and the next 20 days (3 weeks), or the last day of the month
    /// after next (in December: February).
    static func end(_ L: Ledger, _ r: PlanRange) -> String {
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

    /// Whole months from one "yyyy-MM" to another.
    static func monthsBetween(_ a: String, _ b: String) -> Int {
        let (ya, ma) = DateKit.parts(a)
        let (yb, mb) = DateKit.parts(b)
        return (yb * 12 + mb) - (ya * 12 + ma)
    }

    /// This month and each one up to the end ("yyyy-MM").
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

    /// "3 cards · 2 loans" (what Debts lists: every card, the loans still owing).
    static func debtCounts(_ L: Ledger) -> String {
        let c = L.cards.count
        let l = L.activeLoans.count
        var parts: [String] = []
        if c > 0 { parts.append("\(c) card" + (c == 1 ? "" : "s")) }
        if l > 0 { parts.append("\(l) loan" + (l == 1 ? "" : "s")) }
        return parts.joined(separator: " · ")
    }

    /// Every row up to `end`, by date: the money that moves, as the forecast counts it
    /// (`MoneyAhead`): bills, subscriptions (yearly ones in their renewal month only, paused ones
    /// never), loans, card statements, the cheques, the payoff plan's extra and pay. Goal targets,
    /// planned buys and the lowest balance aren't money that moves (the forecast card shows the
    /// lowest balance).
    static func items(_ L: Ledger, _ fc: Ledger.Forecast, through end: String) -> [PlanItem] {
        L.ahead(through: end).map(row)
    }

    private static func row(_ a: AheadItem) -> PlanItem {
        let kind: PlanKind
        if a.kind.isDebt {
            kind = .debt
        } else if a.kind.isCheque {
            kind = .cheque
        } else if a.kind == .pay {
            kind = .income
        } else {
            kind = .bill
        }
        return PlanItem(id: a.id, iso: a.iso, name: a.name, note: a.note, amt: a.amt, kind: kind,
                        hot: a.late, sub: a.kind == .sub, source: a.kind)
    }

    /// In 7-day blocks from today: This week, Next week, Week after, then Later.
    static func weeks(_ L: Ledger, _ items: [PlanItem]) -> [PlanWeek] {
        var out: [PlanWeek] = []
        for it in items {
            let k = min(3, max(0, L.daysUntil(it.iso)) / 7)
            if let i = out.firstIndex(where: { $0.index == k }) {
                out[i].rows.append(it)
            } else {
                out.append(PlanWeek(index: k, title: weekTitles[k], rows: [it]))
            }
        }
        return out
    }
}

// MARK: Colours from the board

/// The board's values that have no shared token (Night first, Paper second).
private enum PlanInk {
    /// A row that opens a page: Paper draws it in the link green (".paper a").
    static let link = Color.dyn(0xF2F5F3, 0x1B6B52)
    /// The line between rows in a week (--b9).
    static let upLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// Dots: debt (--k12), a goal, a planned buy (the last two the same in both looks).
    static let debtDot = Color.dyn(0xF3E56B, 0x7A5F00)
    static let goalDot = Color(hex: 0xD8F59A)
    static let buyDot = Color(hex: 0xD7C6FF)
    /// Picture card: the name, the line under it, the name's shadow (--k6), the border.
    static let coverName = Color(hex: 0xF7FAF8)
    static let coverSub = Color(hex: 0xE9F2ED)
    static let nameShadow = Color.dyn(0x000000, 0x16201B, night: 0.5, paper: 0.14)
    static let coverBorder = Color(hex: 0xFFFFFF, opacity: 0.14)
    /// The burst (".burst" / ".paper .burst"): the ring and the glow.
    static let burstRing = Color.dyn(0xE6FFF3, 0x3CBE96, night: 0.95, paper: 0.7)
    static let burstGlow = Color.dyn(0x96F0C8, 0x46C8A0, night: 0.85, paper: 0.55)
    // Fix28Plan: the forecast card.
    /// "N under" (".zwarn") and "N above" (".zok"): the same in both looks.
    static let warnText = Color(hex: 0x2A1206)
    static let okText = Color(hex: 0x08110D)
    static let warnGradient = LinearGradient(colors: [Color(hex: 0xFFE2A6), Color(hex: 0xF5A76B)],
                                             startPoint: .leading, endPoint: .trailing)
    static let okGradient = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
                                           startPoint: .leading, endPoint: .trailing)
    /// The area under the line, faded down.
    static let areaTop = Color(hex: 0x8FE3F0, opacity: 0.28)
    static let areaBottom = Color(hex: 0x8FE3F0, opacity: 0)
    /// The cushion: the dashed line and its "🛟 5,000" (--zy).
    static let cushionLine = Color(hex: 0xF3C86B)
    static let cushionText = Color.dyn(0xF3D98B, 0x7A5200)
    /// The lowest day's dot and halo.
    static let lowDot = Color(hex: 0xF5A76B)
    /// A picked coin's ring and glow.
    static let pickRing = Color.dyn(0xD8F59A, 0x1B6B52)
    static let pickGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.5, paper: 0.3)
    /// The picked payment's panel (--zw, --zl).
    static let well = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let wellEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)

    // Plan7* (planned buys, the month bar, the Bills and Subscriptions tiles, the buy sheet).
    /// --b8: tracks, the grab, the sheet's field and month borders.
    static let b8 = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    /// --b9: the sheet's fields, month buttons and the Need / Want track.
    static let b9 = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// --k6: what's left in the month bar (also a subscription colour).
    static let left = Color.dyn(0x9FE8CF, 0x2B8C6B)
    /// The month bar's bills slice and key (the board uses the same in both looks).
    static let billSlice = Color(hex: 0xF2F5F3, opacity: 0.55)
    static let budgetSlice = Color(hex: 0xCDB0FF)
    /// The studio cheques' slice (Chq25's 🏗️ colour, the same in both looks).
    static let chequeSlice = Color.dyn(0x8FE3F0, 0x8FE3F0)
    /// The ring inside a buy's icon (inset 0 0 0 2px): white .3, Paper .6.
    static let iconRing = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.3, paper: 0.6)
    /// NEED / WANT badges (the same in both looks), their text #08110D.
    static let need = Color(hex: 0x9FE8CF)
    static let want = Color(hex: 0xD7C6FF)
    static let badgeText = Color(hex: 0x08110D)
    /// The dimmed page behind the side sheet: rgba(0,0,0,.5), Paper rgba(22,32,27,.28).
    static let scrim = Color.dyn(0x000000, 0x16201B, night: 0.5, paper: 0.28)
    /// ".sheet8": rgba(18,24,21,.94), Paper rgba(250,248,242,.96).
    static let sheet = Color.dyn(0x121815, 0xFAF8F2, night: 0.94, paper: 0.96)
    /// Its shadow: 0 -10px 40px rgba(0,0,0,.5), Paper .18; and the top light (Night only).
    static let sheetShadow = Color.dyn(0x000000, 0x000000, night: 0.5, paper: 0.18)
    static let sheetEdge = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.12, paper: 0)
    /// ".res8": linear-gradient(135deg, rgba(216,245,154,.16), rgba(143,227,240,.12)).
    static let resA = Color(hex: 0xD8F59A, opacity: 0.16)
    static let resB = Color(hex: 0x8FE3F0, opacity: 0.12)
    /// The little jar: border white .3 / ink .28, glass white .04 / .5, the shine white .22.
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

private enum PlanPictureItem: Identifiable {
    case goal(Goal)
    case trip(Trip)
    var id: String {
        switch self {
        case .goal(let g): return "goal-" + g.id
        case .trip(let t): return "trip-" + t.id
        }
    }
}

/// The cover (".goal": 150 tall, 26 corners, 8 in, 12 under): the gradient darkened from a
/// quarter down to the bottom, the name (16/600) and its line (11, 3 under), with room under
/// them for the pill laid over the card (10 above it, 36 tall).
private struct PlanCover: View {
    var title: String
    var sub: String
    var fill: Gradient

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(title).font(.geist(16, .semibold)).foregroundStyle(PlanInk.coverName)
                .shadow(color: PlanInk.nameShadow, radius: 6, y: 2)
                .lineLimit(2).multilineTextAlignment(.center)
            Text(sub).font(.geist(11)).foregroundStyle(PlanInk.coverSub)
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

/// A picture card: tap the cover to edit; the pill sits over its bottom. Clipped like the
/// board's card (overflow hidden), so the burst stays inside it.
private struct PlanPicture<Pill: View>: View {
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
                PlanCover(title: title, sub: sub, fill: fill)
            }
            .buttonStyle(.press)
            .accessibilityLabel("\(title), \(sub)")
            .accessibilityHint(editHint)
            pill.padding(.bottom, 12)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(PlanInk.coverBorder, lineWidth: 1).allowsHitTesting(false))
    }
}

/// The ".gg" pill on a picture card (36 tall, 14 across, 13/600), with the burst behind it.
private struct PlanPill: View {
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
        .background { if !reduce { PlanBurst(trigger: bursts) } }
        .animation(Motion.pick(reduce, Motion.quick), value: title)
        .sensoryFeedback(.success, trigger: bursts)
    }
}

/// The board's burst: a ring that spreads 24pt out from the pill and a wide glow, both fading
/// over 0.8s (ease-out), drawn only outside the pill as a box-shadow is.
private struct PlanBurst: View {
    var trigger: Int

    var body: some View {
        KeyframeAnimator(initialValue: 1.0, trigger: trigger) { (t: Double) in
            let s = CGFloat(t)
            ZStack {
                Capsule().fill(PlanInk.burstGlow)
                    .padding(-(8 + 14 * s))
                    .blur(radius: 14 + 16 * s)
                    .opacity(1 - t)
                Capsule().fill(PlanInk.burstRing)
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

/// A goal (a savings pot). The cover edits it; the pill opens the keypad to move money in (its
/// monthly amount filled in). Once that deposit lands the pill bursts and reads "Added 500"
/// until you leave; tapping it then opens that deposit (change or delete it).
@MainActor
private struct PlanGoalCard: View {
    var goal: Goal
    var ledger: Ledger
    var fill: Gradient
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The deposit made from this card.
    @State private var addedId: String?
    /// The pot's deposits when the keypad opened (nil when not waiting for one).
    @State private var before: Set<String>?
    /// Counts keypad openings, so a late "stop waiting" never cancels a newer one.
    @State private var asks = 0
    @State private var bursts = 0

    var body: some View {
        let L = ledger
        let g = goal
        let deposits: [Tx] = L.tx.filter { $0.pot == g.id && $0.potDir == .into }
        let ids: Set<String> = Set(deposits.map(\.id))
        let added: Tx? = addedId.flatMap { id in deposits.first { $0.id == id } }
        let addTitle: String = g.monthly > 0 ? "Add \(L.money.num(g.monthly))" : "Add money"
        let pillTitle: String = added.map { "Added \(L.money.num($0.amt))" } ?? addTitle
        let a11y: String = added.map { "Added \(L.money.f($0.amt)) to \(g.name)" } ?? "\(addTitle) to \(g.name)"
        let hint: String = added == nil ? "Opens the keypad to move money into this goal" : "Opens the deposit to change or delete it"
        PlanPicture(title: g.name, sub: sub(L), fill: fill, editHint: "Edits the goal", onEdit: { router.form = .pot(g) }) {
            PlanPill(title: pillTitle, bursts: bursts) {
                if let added { router.edit(added) } else { deposit(L, ids) }
            }
            .accessibilityLabel(a11y)
            .accessibilityHint(hint)
        }
        .onChange(of: ids) { _, new in
            guard let b = before, let id = new.subtracting(b).first else { return }
            before = nil
            addedId = id
            celebrate()
        }
        .onChange(of: router.entry == nil) { _, closed in
            // Keypad closed without saving: stop waiting (a save lands well within this).
            guard closed, before != nil else { return }
            let ask = asks
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                if asks == ask { before = nil }
            }
        }
    }

    /// "62% · auto-saves 3,000", "Mar 2027 · 3,200 of 9,000" (when it'll be reached at the
    /// monthly amount) or "AED 7,500 of 18,000".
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
    private func deposit(_ L: Ledger, _ ids: Set<String>) {
        let g = goal
        before = ids
        asks += 1
        router.add(store, L) { d in
            d.type = .transfer
            d.to = g.acct
            d.pot = g.id
            d.potDir = .into
            d.name = "Deposit · \(g.name)"
            if g.monthly > 0 { d.amt = EntryDraft.keypadAmount(g.monthly) }
        }
    }

    /// The burst waits for the keypad to slide away so it's seen.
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
private struct PlanTripCard: View {
    var trip: Trip
    var ledger: Ledger
    var fill: Gradient
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var waiting = false
    @State private var bursts = 0

    var body: some View {
        let L = ledger
        let t = trip
        PlanPicture(title: t.name, sub: sub(L), fill: fill, editHint: "Edits the trip", onEdit: { router.form = .trip(t) }) {
            PlanPill(title: "Log spending", bursts: bursts) {
                waiting = true
                router.form = .tripSpend(t)
            }
            .accessibilityLabel("Log spending on \(t.name)")
        }
        .onChange(of: t.spent) { old, new in
            guard waiting, new > old else { return }
            waiting = false
            Task { @MainActor in
                if !reduce { try? await Task.sleep(for: .milliseconds(350)) }
                bursts += 1
            }
        }
        .onChange(of: router.form == nil) { _, closed in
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

/// The 30-day forecast (Fix28Plan's ".card.fc", 18 · 18 · 16): "Lowest in 30 days" over the
/// lowest balance (46pt) and its day (14, grey), and "N under" (amber) or "N above" (green)
/// against the cushion; the balance day by day (a step line that draws once, its area faded,
/// the cushion dashed with "🛟 5,000", the lowest day ringed); then a coin per payment under it,
/// sized by amount; tap one for its name, day and amount, and a dotted line on the chart.
/// Not on the board: before a coin is tapped, the panel shows today's cash and the cash in 30
/// days (kept from the old card); on a rent or studio cheque it says where that money waits,
/// which decides whether the cheque comes off this balance (`MoneyAhead`).
@MainActor
private struct PlanForecastCard: View {
    var L: Ledger
    var fc: Ledger.Forecast
    @Environment(HouseholdStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drawn = false
    @State private var picked: String?

    var body: some View {
        let a: AheadForecast = fc.ahead ?? MoneyAhead.forecast(L)
        let pays: [PlanPayment] = PlanPayment.list(a.items, today: L.todayIso)
        let pick: PlanPayment? = pays.first { $0.id == picked }
        VStack(alignment: .leading, spacing: 0) {
            if L.accounts.isEmpty {
                Cap("Next 30 days")
                Text("Add an account and your bills, and the next 30 days appear here.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            } else {
                head(a)
                chart(a, mark: pick)
                    .frame(height: 168)
                    .padding(.top, 4)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(chartLabel(a))
                    .accessibilityAddTraits(.isImage)
                coins(pays, max: pays.map(\.amt).max() ?? 0)
                    .padding(.top, 6)
                panel(a, pick)
                    .padding(.top, 12)
            }
        }
        .padding(.top, 18).padding(.horizontal, 18).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 0, radius: 34)
        .onAppear {
            guard !drawn else { return }
            if reduce {
                drawn = true
            } else {
                withAnimation(.easeOut(duration: 1.6)) { drawn = true }
            }
        }
    }

    // MARK: The lowest day

    private func head(_ a: AheadForecast) -> some View {
        let m = L.money
        let low = a.low
        let gap: Double = low - L.cushion
        let under = gap < 0
        let badge: String = m.num(abs(gap)) + (under ? " under" : " above")
        let side: String = under ? "under" : "above"
        let aria: String = "Lowest in 30 days: \(m.f(low)) on \(longDay(a.lowIndex)). \(m.f(abs(gap))) \(side) your \(m.f(L.cushion)) cushion"
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Lowest in 30 days")
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(m.num(low)).font(.geist(46, .semibold)).tracking(em: -0.045, size: 46)
                        .foregroundStyle(Tok.text)
                        .contentTransition(.numericText())
                    Text(shortDay(a.lowIndex)).font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(badge).font(.geist(13, .semibold))
                .foregroundStyle(under ? PlanInk.warnText : PlanInk.okText)
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 12).frame(height: 30)
                .background(Capsule().fill(under ? PlanInk.warnGradient : PlanInk.okGradient))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    // MARK: The chart

    private func chart(_ a: AheadForecast, mark: PlanPayment?) -> some View {
        let cushion = L.cushion
        let lo: Double = min(a.series.min() ?? 0, cushion, a.cash)
        let hi: Double = max(a.series.max() ?? 0, cushion, a.cash)
        let scale = PlanChartScale(lo: lo, hi: hi, count: a.series.count)
        let lowIndex = a.lowIndex
        let low = a.low
        let label: String = "🛟 " + L.money.num(cushion)
        return GeometryReader { g in
            let size: CGSize = g.size
            let cy: CGFloat = scale.y(cushion, size.height)
            let lowPt = CGPoint(x: scale.x(lowIndex, size.width), y: scale.y(low, size.height))
            ZStack(alignment: .topLeading) {
                PlanStepLine(series: a.series, cash: a.cash, daily: a.daily, scale: scale, closed: true)
                    .fill(LinearGradient(colors: [PlanInk.areaTop, PlanInk.areaBottom], startPoint: .top, endPoint: .bottom))
                    .opacity(drawn ? 1 : 0)
                PlanLevel(y: cy)
                    .stroke(PlanInk.cushionLine, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                Text(label).font(.geist(11, .medium)).foregroundStyle(PlanInk.cushionText)
                    .fixedSize()
                    .offset(x: size.width * 14 / 360, y: max(0, cy - 20))
                PlanStepLine(series: a.series, cash: a.cash, daily: a.daily, scale: scale, closed: false)
                    .trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(Tok.accentGradient, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                if let mark {
                    PlanMark(x: scale.x(mark.offset, size.width))
                        .stroke(Tok.text, style: StrokeStyle(lineWidth: 1.5, dash: [2, 4]))
                }
                PlanLowDot(reduce: reduce)
                    .position(lowPt)
                    .opacity(drawn ? 1 : 0)
            }
        }
    }

    /// "Balance for the next 30 days. Lowest AED 1,892 on February 20, below the AED 5,000 cushion"
    private func chartLabel(_ a: AheadForecast) -> String {
        let m = L.money
        let side: String = a.low < L.cushion ? "below" : "at or above"
        return "Balance for the next 30 days. Lowest \(m.f(a.low)) on \(longDay(a.lowIndex)), \(side) the \(m.f(L.cushion)) cushion"
    }

    // MARK: The payments

    /// One coin per payment, spread across the card; when there are too many to fit at 44 wide,
    /// they scroll sideways.
    @ViewBuilder
    private func coins(_ pays: [PlanPayment], max top: Double) -> some View {
        if pays.isEmpty {
            Text("Nothing to pay in the next 30 days.").font(.geist(13)).foregroundStyle(Tok.sub)
                .padding(.vertical, 8)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(pays) { p in coin(p, top: top).frame(minWidth: 44, maxWidth: .infinity) }
                }
                ScrollView(.horizontal) {
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(pays) { p in coin(p, top: top).frame(width: 48) }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Everything counted")
        }
    }

    private func coin(_ p: PlanPayment, top: Double) -> some View {
        let on = picked == p.id
        let ratio: Double = top > 0 ? p.amt / top : 0
        let side: CGFloat = 22 + 20 * CGFloat(ratio.squareRoot())
        let day: String = String(Int(p.iso.suffix(2)) ?? 1)
        let lead: String = p.name + ", " + longDate(p.iso) + ", " + L.money.f(p.amt)
        let outside: String = p.counted ? "" : ", " + p.note + ", not in this balance"
        let aria: String = lead + outside
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { picked = on ? nil : p.id }
        } label: {
            VStack(spacing: 6) {
                PlanPayCoin(icon: p.icon, style: p.style, side: side, on: on)
                    .opacity(p.counted ? 1 : 0.55)
                Text(day).font(.geist(11, on ? .semibold : .medium))
                    .foregroundStyle(on ? Tok.text : Tok.sub)
                    .lineLimit(1)
            }
            .frame(minHeight: 62, alignment: .bottom)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(on ? "Hides it on the chart" : "Shows it on the chart")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// The picked payment (".pik": name 15/600 over its day and note, 12 grey; the amount 18/600),
    /// or today's cash and the cash in 30 days before anything is picked.
    @ViewBuilder
    private func panel(_ a: AheadForecast, _ p: PlanPayment?) -> some View {
        let m = L.money
        VStack(alignment: .leading, spacing: 0) {
            if let p {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.name).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                            .lineLimit(2)
                        Text(RentJar.shortDay(p.iso) + " · " + p.note).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(m.num(-p.amt)).font(.geist(18, .semibold)).foregroundStyle(p.counted ? Tok.text : Tok.sub)
                        .lineLimit(1).fixedSize()
                }
                .accessibilityElement(children: .combine)
                if let field = p.keptField {
                    keptMenu(field: field, cheque: field == "studioAcct" ? "studio" : "rent")
                        .padding(.top, 8)
                }
            } else {
                let end: Double = a.series.last ?? a.cash
                Text("Today \(m.f(a.cash)) · in 30 days \(m.f(end))").font(.geist(13, .medium)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Tap a payment to see it on the line").font(.geist(12)).foregroundStyle(Tok.sub)
                    .padding(.top, 3)
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(PlanInk.well))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PlanInk.wellEdge, lineWidth: 1))
    }

    /// "Kept in: With the everyday money ⌄": where the rent jar's (or studio) money waits.
    private func keptMenu(field: String, cheque: String) -> some View {
        let h = L.household
        let current: String? = field == "rentAcct" ? h.rentAcct : h.studioAcct
        let acct: Account? = L.accounts.first { $0.id == current && !(current ?? "").isEmpty }
        let name: String = acct?.name ?? "With the everyday money"
        let choices: [Account] = L.accounts.filter { $0.type != .card }
        return Menu {
            Button { store.updateHousehold([field: ""]) } label: {
                Label("With the everyday money", systemImage: acct == nil ? "checkmark" : "banknote")
            }
            ForEach(choices) { c in
                Button { store.updateHousehold([field: c.id]) } label: {
                    Label(c.name, systemImage: acct?.id == c.id ? "checkmark" : "building.columns")
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("Money kept in").font(.geist(12)).foregroundStyle(Tok.sub)
                Text(name).font(.geist(12, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                LineGlyph(name: "chevron.down", size: 12, weight: 2.2).foregroundStyle(Tok.sub)
            }
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Where the \(cheque) money waits: \(name)")
        .accessibilityHint("A cheque paid from an account this balance leaves out isn’t taken off it")
    }

    // MARK: Days

    private func date(_ offset: Int) -> Date {
        DateKit.cal.date(byAdding: .day, value: offset, to: L.today) ?? L.today
    }

    /// "Feb 20"
    private func shortDay(_ offset: Int) -> String {
        let d = date(offset)
        return "\(DateKit.monthName(DateKit.ym(d), short: true)) \(DateKit.day(d))"
    }

    /// "February 20"
    private func longDay(_ offset: Int) -> String {
        let d = date(offset)
        return "\(DateKit.monthName(DateKit.ym(d))) \(DateKit.day(d))"
    }

    /// "February 20" for a "yyyy-MM-dd".
    private func longDate(_ iso: String) -> String {
        "\(DateKit.monthName(String(iso.prefix(7)))) \(Int(iso.suffix(2)) ?? 1)"
    }
}

/// A payment's coin under the chart: bills purple, debts yellow, cheques a rounded square.
private enum PlanPayStyle { case bill, debt, cheque }

/// One coin under the chart: a payment, or a day's bills together ("Bills · Internet, Phone").
private struct PlanPayment: Identifiable {
    let id: String
    let iso: String
    /// Days from today.
    let offset: Int
    var name: String
    var note: String
    /// What goes out (positive).
    var amt: Double
    let icon: String
    let style: PlanPayStyle
    let counted: Bool
    let source: AheadKind
    var count: Int = 1

    /// The household field that says where a cheque's money waits (rent or studio), else nil.
    var keptField: String? {
        switch source {
        case .rent: return "rentAcct"
        case .studio: return "studioAcct"
        default: return nil
        }
    }

    /// Every payment going out, by date; a day's plain bills share one coin.
    static func list(_ items: [AheadItem], today: String) -> [PlanPayment] {
        var out: [PlanPayment] = []
        for it in items where it.amt < 0 {
            if it.kind == .bill, let i = out.firstIndex(where: { $0.iso == it.iso && $0.source == .bill }) {
                let names: String = out[i].count == 1 ? out[i].name : out[i].note
                out[i].note = names + ", " + it.name
                out[i].name = "Bills"
                out[i].amt += -it.amt
                out[i].count += 1
                continue
            }
            let style: PlanPayStyle = it.kind.isDebt ? .debt : (it.kind.isCheque ? .cheque : .bill)
            out.append(PlanPayment(id: it.id, iso: it.iso, offset: max(0, Period.daysBetween(today, it.iso)),
                                   name: it.name, note: it.note, amt: -it.amt, icon: it.icon, style: style,
                                   counted: it.counted, source: it.kind))
        }
        return out
    }
}

/// The coin (".dr i"): its radial fill by kind, the emoji at half its size; picked, a ring.
private struct PlanPayCoin: View {
    var icon: String
    var style: PlanPayStyle
    var side: CGFloat
    var on: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style == .cheque ? side * 0.34 : side / 2, style: .continuous)
        return Text(icon).font(.system(size: side * 0.5))
            .frame(width: side, height: side)
            .background(shape.fill(RadialGradient(colors: colors, center: UnitPoint(x: 0.35, y: 0.3),
                                                  startRadius: 0, endRadius: side * 0.75)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 2))
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: style == .cheque ? side * 0.34 + 5 : side / 2 + 5, style: .continuous)
                        .stroke(PlanInk.pickRing, lineWidth: 2)
                        .padding(-5)
                }
            }
            .shadow(color: on ? PlanInk.pickGlow : .clear, radius: 11)
    }

    private var colors: [Color] {
        switch style {
        case .bill: return [Color(hex: 0xF6EEFF), Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)]
        case .debt: return [Color(hex: 0xFFFBDD), Color(hex: 0xF3E56B), Color(hex: 0xC9A93A)]
        case .cheque: return [Color(hex: 0xFFFFFF), Color(hex: 0xD6F2E6), Color(hex: 0x8FD3E8)]
        }
    }
}

/// The lowest day: a 13pt halo that breathes (still with Reduce Motion) round a 6.5pt dot.
private struct PlanLowDot: View {
    var reduce: Bool
    @State private var dim = false

    var body: some View {
        ZStack {
            Circle().fill(PlanInk.lowDot.opacity(0.35)).frame(width: 26, height: 26)
                .opacity(dim ? 0.35 : 1)
            Circle().fill(PlanInk.lowDot).frame(width: 13, height: 13)
                .overlay(Circle().stroke(Color.white, lineWidth: 2))
        }
        .accessibilityHidden(true)
        .onAppear {
            guard !reduce else { return }
            withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { dim = true }
        }
        .onChange(of: reduce) { _, now in
            if now {
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { dim = false }
            }
        }
    }
}

/// Where days and balances sit on the chart (the board's 360 × 192: x from 12 to 348, the
/// highest value 14 down, the lowest 176 down, the area to 190).
private struct PlanChartScale {
    var lo: Double
    var hi: Double
    var count: Int

    func x(_ k: Int, _ w: CGFloat) -> CGFloat {
        let left = w * 12 / 360
        let right = w * 348 / 360
        let n = CGFloat(max(count - 1, 1))
        return left + (right - left) * CGFloat(k) / n
    }

    func y(_ v: Double, _ h: CGFloat) -> CGFloat {
        let top = h * 14 / 192
        let bottom = h * 176 / 192
        let span = hi - lo
        guard span > 0 else { return (top + bottom) / 2 }
        return top + CGFloat((hi - v) / span) * (bottom - top)
    }
}

/// The balance as steps: from today's cash, each day slopes by the everyday spending, then
/// drops (or jumps) by that day's payments. Closed, it is the faded area under the line.
private struct PlanStepLine: Shape {
    var series: [Double]
    var cash: Double
    var daily: Double
    var scale: PlanChartScale
    var closed: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard !series.isEmpty else { return p }
        let w = rect.width
        let h = rect.height
        p.move(to: CGPoint(x: scale.x(0, w), y: scale.y(cash, h)))
        p.addLine(to: CGPoint(x: scale.x(0, w), y: scale.y(series[0], h)))
        for k in 1..<series.count {
            let x = scale.x(k, w)
            let before: Double = series[k - 1] - daily
            p.addLine(to: CGPoint(x: x, y: scale.y(before, h)))
            p.addLine(to: CGPoint(x: x, y: scale.y(series[k], h)))
        }
        if closed {
            let base = h * 190 / 192
            p.addLine(to: CGPoint(x: scale.x(series.count - 1, w), y: base))
            p.addLine(to: CGPoint(x: scale.x(0, w), y: base))
            p.closeSubpath()
        }
        return p
    }
}

/// A level across the chart (the cushion), 12 in from each side.
private struct PlanLevel: Shape {
    var y: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 12 / 360, y: y))
        p.addLine(to: CGPoint(x: rect.width * 348 / 360, y: y))
        return p
    }
}

/// The picked payment's day: a dotted line down the chart (14 to 186 of 192).
private struct PlanMark: Shape {
    var x: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x, y: rect.height * 14 / 192))
        p.addLine(to: CGPoint(x: x, y: rect.height * 186 / 192))
        return p
    }
}

// MARK: Bills and Subscriptions tiles

/// A tile (".card", 14 in, the grid's 10 apart): its picture on top, the title (15/600) 10
/// under it and its line (13, grey) 2 under that. Opens its page.
private struct PlanTile<Top: View>: View {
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
    }
}

private enum PlanCoinState { case paid, late, due }

private struct PlanCoinItem: Identifiable {
    let id: String
    let state: PlanCoinState
}

/// A bill's coin (".pc8", 16pt): lavender due, red late, faded mint paid.
private struct PlanCoin: View {
    var state: PlanCoinState

    var body: some View {
        Circle()
            .fill(RadialGradient(stops: stops, center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 15.3))
            .frame(width: 16, height: 16)
            .opacity(state == .paid ? 0.55 : 1)
    }

    /// radial-gradient(circle at 35% 30%, …) out to the farthest corner (15.3 on a 16pt coin).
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

/// Bills: a coin per bill this month (subscriptions have their own tile), "📅 Bills" and
/// what's still to go. Opens Bills under More.
@MainActor
private struct PlanBillsTile: View {
    var L: Ledger
    var action: () -> Void

    var body: some View {
        let rows: [BillRow] = L.billRows.filter { !$0.bill.sub }
        let toGo: Double = rows.filter { !$0.isPaid }.reduce(0.0) { $0 + $1.bill.amt }
        let sub: String = rows.isEmpty ? "Add your bills" : (toGo > 0 ? "\(L.money.f(toGo)) to go" : "All paid")
        let aria: String = rows.isEmpty ? "Bills, none yet"
            : (toGo > 0 ? "Bills, \(L.money.f(toGo)) still to go in \(L.monthName)" : "Bills, all paid in \(L.monthName)")
        PlanTile(title: "📅 Bills", sub: sub, aria: aria, hint: "Opens Bills", action: action) {
            HStack(spacing: 4) {
                ForEach(coins(rows)) { c in PlanCoin(state: c.state) }
            }
            .frame(height: 16)
        }
    }

    /// One per bill in date order, at most 8 (what fits); paid ones make room first.
    private func coins(_ rows: [BillRow]) -> [PlanCoinItem] {
        var list = rows
        while list.count > 8, let k = list.firstIndex(where: { $0.isPaid }) {
            list.remove(at: k)
        }
        return list.prefix(8).map { (r: BillRow) -> PlanCoinItem in
            let state: PlanCoinState = r.isPaid ? .paid : (r.due < L.todayIso ? .late : .due)
            return PlanCoinItem(id: r.id, state: state)
        }
    }
}

/// Subscriptions still charging, and what each comes to a month.
private enum PlanSubs {
    /// The bar's colours in turn (--k6 for the fifth).
    static let colors: [Color] = [Color(hex: 0xF3E56B), Color(hex: 0x8FE3F0), Color(hex: 0xCDB0FF),
                                  Color(hex: 0xF5A0A4), PlanInk.left, Color(hex: 0xD8F59A)]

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

/// Subscriptions: each one's share of the monthly total as a bar (10 tall), "🔁 Subscriptions"
/// and the total a month. Opens Subscriptions under More.
@MainActor
private struct PlanSubsTile: View {
    var L: Ledger
    var action: () -> Void

    var body: some View {
        let subs = PlanSubs.active(L)
        let total: Double = subs.reduce(0.0) { $0 + PlanSubs.monthly($1) }
        let sub: String = subs.isEmpty ? "Add your subscriptions" : "\(L.money.f(total)) a month"
        let aria: String = subs.isEmpty ? "Subscriptions, none yet" : "Subscriptions, \(L.money.f(total)) a month"
        PlanTile(title: "🔁 Subscriptions", sub: sub, aria: aria, hint: "Opens Subscriptions", action: action) {
            PlanSliceBar(slices: slices(subs), height: 10)
        }
    }

    private func slices(_ subs: [Bill]) -> [PlanSlice] {
        subs.enumerated().map { pair -> PlanSlice in
            let fill = AnyShapeStyle(PlanSubs.color(pair.offset))
            return PlanSlice(id: pair.element.id, value: PlanSubs.monthly(pair.element), fill: fill)
        }
    }
}

// MARK: Slice bars

private struct PlanSlice: Identifiable {
    let id: String
    let value: Double
    let fill: AnyShapeStyle
}

/// Coloured slices 2 apart, each as wide as its share, rounded at the ends (".mbar"); the
/// empty track (--b8) when there's nothing to show.
private struct PlanSliceBar: View {
    var slices: [PlanSlice]
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let shown: [PlanSlice] = slices.filter { $0.value > 0 }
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
        .background { if shown.isEmpty { PlanInk.b8 } }
        .clipShape(Capsule())
        .animation(Motion.pick(reduce), value: total)
        .accessibilityHidden(true)
    }
}

// MARK: Planned buys

/// What the side sheet on the open Duo shows: a buy, or a new one (nil).
private struct PlanBuyTarget: Identifiable {
    let buy: Planned?
    var id: String { buy?.id ?? "new" }
}

/// The numbers behind each buy, from the ledger (also read by Studio cheques).
enum PlanBuys {
    /// The rows' colours in turn: --k13, #8FE3F0, --k11, #D7C6FF, --k10.
    static let colors: [Color] = [Color.dyn(0xF3E56B, 0x7A5F00), Color(hex: 0x8FE3F0), Color.dyn(0xF5A0A4, 0xB0353F),
                                  Color(hex: 0xD7C6FF), Color.dyn(0x9FE8CF, 0x1B6B52)]
    /// A new buy's tile and icon.
    static let newColor = Color(hex: 0xD8F59A)
    static let newIcon = "🛍️"
    /// Icons to pick from on the sheet.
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

    /// What to set aside each month: (cost − saved) ÷ months left, rounded up to the next 10
    /// (as the board); 0 once it's all saved.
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

    /// The sheet's months: the next 12, plus the buy's own when it's outside them.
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
private struct PlanBuyPart: Identifiable {
    let id: String
    let amount: Double
    let color: Color
}

/// A month of money for the bar: what comes in, the bills, the budget, the buys' set-asides,
/// the studio cheques' part this month and what's left (as Budget plans the month: income −
/// bills − savings − pocket money − spending jars − the rent jar is its buffer; the buys and the
/// cheques come out of that). Studio cheques reads it too.
struct PlanMonth {
    let income: Double
    let bills: Double
    let budget: Double
    let buys: Double
    /// What the studio cheques take this month (`StudioPlan.thisMonth`).
    let cheques: Double

    var left: Double { income - bills - budget - buys - cheques }

    init(_ L: Ledger, buys: Double) {
        income = L.income
        bills = PlanMonth.bills(L)
        budget = PlanMonth.budget(L)
        self.buys = buys
        cheques = StudioPlan.thisMonth(StudioPlan.rows(L.household, today: L.todayIso), nowYm: L.calendarYm)
    }

    /// Every planned buy's monthly set-aside together.
    static func buysTotal(_ L: Ledger) -> Double {
        PlanBuys.sorted(L).reduce(0.0) { (sum: Double, p: Planned) -> Double in sum + (PlanBuys.perMonth(p, L) ?? 0) }
    }

    /// As Budget's bills: each bill this month (what was paid, else its amount; a loan's bill
    /// counts with the debts), each debt's monthly payment (card plans post into a category,
    /// so they're left out) and the payoff plan's extra.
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

    /// The spending jars' limits (categories that aren't bills), pocket money, the goals'
    /// monthly savings and the rent jar's share each month (Rent25).
    static func budget(_ L: Ledger) -> Double {
        var sum = L.goalsMonthly + RentJar.monthly(L.household)
        for r in L.rows {
            if r.group == .personal {
                sum += r.limit
                continue
            }
            let j = Catalog.jar(r.id, group: r.group, variable: r.variable, L.household)
            if j != "bill" { sum += r.limit }
        }
        return sum
    }
}

/// The month bar (16 tall, 10 under the heading): bills, budget, each buy in its colour and
/// what's left; the key under it (11pt, 8 under, 9pt swatches).
@MainActor
private struct PlanMonthBar: View {
    var L: Ledger
    var month: PlanMonth
    var buys: [PlanBuyPart]

    var body: some View {
        let over = month.left < 0
        let leftText: String = over ? "Over \(L.money.f(-month.left))" : "Left \(L.money.f(month.left))"
        VStack(alignment: .leading, spacing: 0) {
            PlanSliceBar(slices: slices, height: 16).padding(.top, 10)
            FlowRow(spacing: 12) {
                key("Bills", AnyShapeStyle(PlanInk.billSlice))
                key("Budget", AnyShapeStyle(PlanInk.budgetSlice))
                key("Buys", AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xF3E56B), Color(hex: 0xF5A0A4)],
                                                         startPoint: .leading, endPoint: .trailing)))
                if month.cheques >= 0.5 {
                    key("Cheques", AnyShapeStyle(PlanInk.chequeSlice))
                }
                key(leftText, AnyShapeStyle(PlanInk.left), color: over ? Tok.hot : Tok.sub)
            }
            .padding(.top, 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    private var slices: [PlanSlice] {
        var out: [PlanSlice] = [
            PlanSlice(id: "bills", value: month.bills, fill: AnyShapeStyle(PlanInk.billSlice)),
            PlanSlice(id: "budget", value: month.budget, fill: AnyShapeStyle(PlanInk.budgetSlice)),
        ]
        for b in buys {
            out.append(PlanSlice(id: "buy-" + b.id, value: b.amount, fill: AnyShapeStyle(b.color)))
        }
        if month.cheques >= 0.5 {
            out.append(PlanSlice(id: "cheques", value: month.cheques, fill: AnyShapeStyle(PlanInk.chequeSlice)))
        }
        out.append(PlanSlice(id: "left", value: max(0, month.left), fill: AnyShapeStyle(PlanInk.left)))
        return out
    }

    /// "Each month: bills AED 17,987, budget AED 7,000, planned buys AED 2,750, left AED 3,763
    /// of AED 31,500 coming in"
    private var aria: String {
        let m = L.money
        let rest: String = month.left < 0 ? "over by \(m.f(-month.left))" : "left \(m.f(month.left))"
        let cheques: String = month.cheques >= 0.5 ? ", studio cheques \(m.f(month.cheques))" : ""
        let parts: String = "bills \(m.f(month.bills)), budget \(m.f(month.budget)), planned buys \(m.f(month.buys))\(cheques)"
        return "Each month: " + parts + ", " + rest + " of \(m.f(month.income)) coming in"
    }

    private func key(_ text: String, _ swatch: AnyShapeStyle, color: Color = Tok.sub) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3, style: .circular).fill(swatch).frame(width: 9, height: 9)
            Text(text).font(.geist(11)).foregroundStyle(color).lineLimit(1)
        }
    }
}

/// "Planned buys" (15, grey) with what they take a month (13) at its end, the month bar, a
/// row per buy and "+ Plan a buy" (48 tall, 10 above).
@MainActor
private struct PlanBuysCard: View {
    var L: Ledger
    var open: (Planned?) -> Void

    var body: some View {
        let buys = PlanBuys.sorted(L)
        let parts: [PlanBuyPart] = buys.enumerated().map { pair -> PlanBuyPart in
            let amount: Double = PlanBuys.perMonth(pair.element, L) ?? 0
            return PlanBuyPart(id: pair.element.id, amount: amount, color: PlanBuys.color(pair.offset))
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
            PlanMonthBar(L: L, month: PlanMonth(L, buys: total), buys: parts)
            ForEach(Array(buys.enumerated()), id: \.element.id) { k, p in
                PlanBuyRow(item: p, ledger: L, color: PlanBuys.color(k), first: k == 0) { open(p) }
            }
            if buys.isEmpty {
                PlanSoftNote("Nothing planned yet. Plan a buy to see what to set aside each month.").padding(.top, 8)
            }
            GlowButton("Plan a buy", icon: "plus", kind: .glass, full: true, height: 48, fontSize: 15) { open(nil) }
                .padding(.top, 10)
                .accessibilityHint("Opens a new planned buy")
        }
        .glassCard(padding: 22, radius: 34)
    }
}

/// A buy's tile (".pbi": 30% corners, the buy's colour, a 2pt light ring inside).
private struct PlanBuyIcon: View {
    var icon: String
    var color: Color
    var size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .circular)
        Text(icon).font(.system(size: size / 2))
            .frame(width: size, height: size)
            .background(shape.fill(color))
            .overlay(shape.strokeBorder(PlanInk.iconRing, lineWidth: 2))
    }
}

/// NEED or WANT (".nw": 10/700, .04em, 2 × 7, mint or lavender).
private struct PlanKindBadge: View {
    var kind: String

    var body: some View {
        let need = kind == "need"
        Text(need ? "NEED" : "WANT").font(.geist(10, .semibold)).tracking(em: 0.04, size: 10)
            .foregroundStyle(PlanInk.badgeText)
            .padding(.vertical, 2).padding(.horizontal, 7)
            .background(Capsule().fill(need ? PlanInk.need : PlanInk.want))
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// Saved so far (".pbt": 6 tall, --b8 track, the buy's colour).
private struct PlanSavedTrack: View {
    var ratio: Double
    var color: Color

    var body: some View {
        Capsule().fill(PlanInk.b8)
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule().fill(color).frame(width: g.size.width * CGFloat(Money.pct(ratio)))
                }
            }
            .clipShape(Capsule())
    }
}

/// A buy (".pb", 10 above and below, at least 56, the line above all but the first): its
/// icon (42), the name (15/500) with NEED or WANT, saved so far under it (7 down), and on the
/// right the set-aside (15/600) over "/mo ·" and its month (11, grey), as the board stacks
/// them. Tap to open its sheet. Touch and hold for whether it fits, both votes, Mark bought
/// (once you've both said yes) and Edit; VoiceOver has the vote and Mark bought as actions.
@MainActor
private struct PlanBuyRow: View {
    var item: Planned
    var ledger: Ledger
    var color: Color
    var first: Bool
    var open: () -> Void
    @Environment(HouseholdStore.self) private var store
    @State private var confirmBuy = false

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
                    Button(action: open) { Label("Edit", systemImage: "pencil") }
                }
            }
            .confirmationDialog("Mark \(p.name) bought?", isPresented: $confirmBuy, titleVisibility: .visible) {
                Button("Mark bought") { store.buyPlanned(p, account: L.mainAccountId ?? "") }
            } message: {
                Text("Logs \(L.money.f(p.cost)) as a Shopping expense today and takes it off the plan.")
            }
    }

    private func content(_ L: Ledger) -> some View {
        let p = item
        let ratio: Double = p.cost > 0 ? PlanBuys.saved(p) / p.cost : 0
        let per: Double? = PlanBuys.perMonth(p, L)
        let amount: String = per.map { L.money.num($0) } ?? "—"
        let when: String = PlanBuys.month(p).map { DateKit.monthName($0, short: true) } ?? "no month"
        return HStack(spacing: 12) {
            PlanBuyIcon(icon: PlanBuys.icon(p), color: color, size: 42)
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(p.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    if let k = p.kind, k == "need" || k == "want" { PlanKindBadge(kind: k) }
                }
                PlanSavedTrack(ratio: ratio, color: color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                Text(amount).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .lineBox(1.15, size: 15)
                Text("/mo ·").font(.geist(11)).foregroundStyle(Tok.sub)
                    .lineBox(1.15, size: 11)
                    .padding(.top, 2)
                Text(when).font(.geist(11)).foregroundStyle(Tok.sub)
                    .lineBox(1.15, size: 11)
            }
            .fixedSize()
        }
        .padding(.vertical, 10)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .overlay(alignment: .top) {
            if !first { Rectangle().fill(PlanInk.upLine).frame(height: 1) }
        }
    }

    /// "Stand mixer, want, AED 1,600 by January, AED 1,200 saved, set aside AED 400 a month,
    /// waiting on Bashar"
    private func aria(_ L: Ledger) -> String {
        let p = item
        let m = L.money
        let kind: String = p.kind == "need" ? ", need" : (p.kind == "want" ? ", want" : "")
        let cost: String = p.cost > 0 ? m.f(p.cost) : "no cost yet"
        let by: String = PlanBuys.month(p).map { " by " + DateKit.monthName($0) } ?? ", no month yet"
        let per: String = PlanBuys.perMonth(p, L).map { ", set aside \(m.f($0)) a month" } ?? ""
        let votes: String = ", " + PlanBuys.voteNote(L, p, both: "both said yes")
        return p.name + kind + ", " + cost + by + ", \(m.f(PlanBuys.saved(p))) saved" + per + votes
    }
}

// MARK: The buy sheet

private enum PlanBuyField: Hashable { case name, cost, note }

/// A month or Need / Want choice: lit when picked; otherwise --b9 with a --b8 edge (months).
private struct PlanPick<S: InsettableShape>: View {
    var on: Bool
    var shape: S
    var border: Bool

    var body: some View {
        if on {
            shape.fill(Tok.litGradient)
        } else {
            shape.fill(border ? PlanInk.b9 : Color.clear)
                .overlay(shape.strokeBorder(border ? PlanInk.b8 : Color.clear, lineWidth: 1))
        }
    }
}

/// The little jar on the sheet (".jar", 34 × 44): glass, the liquid at what's saved, the shine.
private struct PlanJar: View {
    var level: Double

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 12, bottomTrailingRadius: 12,
                                           topTrailingRadius: 9, style: .circular)
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            ZStack {
                shape.fill(PlanInk.jarGlass)
                LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: h * CGFloat(Money.pct(level)))
                    .frame(maxHeight: .infinity, alignment: .bottom)
                RoundedRectangle(cornerRadius: 8, style: .circular).fill(PlanInk.jarShine)
                    .frame(width: w * 0.12, height: h * 0.6)
                    .position(x: w * 0.24, y: h * 0.38)
                // The 1.5pt edge, drawn inside the clip.
                shape.stroke(PlanInk.jarEdge, lineWidth: 3)
            }
            .frame(width: w, height: h)
            .clipShape(shape)
        }
        .accessibilityHidden(true)
    }
}

/// The planned-buy sheet (Plan7*, ".sheet8"): the icon and name with Close, Cost (− amount +,
/// 100 a step), When (the next 12 months), Need or Want, an optional note, the monthly
/// set-aside with its little jar (it updates as you change them), then Remove and Save (the
/// burst, then it closes). Not on the board, kept from before: typing the name and the exact
/// cost (tap the amount), picking the icon (tap it), both votes, and Bought it once you've
/// both said yes. `PlannedForm` shows it as a bottom sheet; the open Duo down the right side.
@MainActor
struct PlanBuySheet: View {
    var editing: Planned?
    var close: () -> Void
    @Environment(HouseholdStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var loaded = false
    @State private var name = ""
    @State private var cost: Double = 1000
    @State private var costText = ""
    @State private var month = ""
    @State private var kind = "want"
    @State private var note = ""
    @State private var icon = "🛍️"
    @State private var a = false
    @State private var b = false
    @State private var done = false
    @State private var bursts = 0
    @State private var confirmRemove = false
    @State private var confirmBuy = false
    @FocusState private var focus: PlanBuyField?

    init(editing: Planned?, close: @escaping () -> Void) {
        self.editing = editing
        self.close = close
    }

    var body: some View {
        if let L = store.ledger() {
            form(L)
                .onAppear { load(L) }
        }
    }

    private func load(_ L: Ledger) {
        guard !loaded else { return }
        let fallback = DateKit.addMonths(L.calendarYm, 3)
        if let p = editing {
            name = p.name
            cost = max(0, p.cost)
            month = PlanBuys.month(p) ?? fallback
            kind = p.kind == "need" ? "need" : "want"
            note = p.note ?? ""
            icon = PlanBuys.icon(p)
            a = p.A
            b = p.B
        } else {
            month = fallback
            a = store.me == .a
            b = store.me == .b
        }
        loaded = true
    }

    /// The buy as it's stored now (votes can change while the sheet is open).
    private func latest(_ L: Ledger) -> Planned? {
        guard let e = editing else { return nil }
        return L.planned.first(where: { $0.id == e.id }) ?? e
    }

    private func form(_ L: Ledger) -> some View {
        let cur = latest(L)
        let saved: Double = cur.map { PlanBuys.saved($0) } ?? 0
        let months: Int = PlanBuys.monthsLeft(L, month.isEmpty ? L.calendarYm : month)
        let per: Double = PlanBuys.perMonth(cost: cost, saved: saved, months: months)
        let storedCost: Double = cur?.cost ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            header(L, cur)
            Group {
                Cap("Cost").padding(.top, 16)
                costRow(L).padding(.top, 8)
                Cap("When").padding(.top, 14)
                monthRow(L)
                kindRow.padding(.top, 12)
            }
            Group {
                Cap("Note · optional").padding(.top, 14)
                noteField.padding(.top, 6)
            }
            result(L, per: per, saved: saved).padding(.top, 14)
            votes(L, cur).padding(.top, 14)
            buttons(L, cur).padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Tok.text)
        .onChange(of: costText) { _, t in
            guard focus == .cost else { return }
            cost = max(0, parseAmount(t) ?? 0)
        }
        .onChange(of: per) { _, new in
            guard UIAccessibility.isVoiceOverRunning, cost > 0 else { return }
            AccessibilityNotification.Announcement("\(L.money.f(new)) a month").post()
        }
        .sensoryFeedback(.success, trigger: bursts)
        .confirmationDialog("Remove \(name)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let p = editing { store.deletePlanned(p.id) }
                close()
            }
        } message: {
            Text("It comes off the plan.")
        }
        .confirmationDialog("Mark \(name) bought?", isPresented: $confirmBuy, titleVisibility: .visible) {
            Button("Mark bought") { buy(L) }
        } message: {
            Text("Logs \(L.money.f(storedCost)) as a Shopping expense today and takes it off the plan.")
        }
    }

    // MARK: Parts

    /// The 52pt icon (tap to pick another), the caption over the name (20/600, typed here)
    /// and the 44pt round Close.
    private func header(_ L: Ledger, _ cur: Planned?) -> some View {
        let color: Color = cur.map { PlanBuys.color(of: $0, L) } ?? PlanBuys.newColor
        return HStack(spacing: 12) {
            Menu {
                ForEach(PlanBuys.icons, id: \.self) { e in
                    Button(e) { icon = e }
                }
            } label: {
                PlanBuyIcon(icon: icon, color: color, size: 52)
            }
            .accessibilityLabel("Icon, \(icon)")
            .accessibilityHint("Picks another icon")
            VStack(alignment: .leading, spacing: 2) {
                Cap(cur == nil ? "New planned buy" : "Planned buy")
                TextField("", text: $name, prompt: Text("Something to buy").foregroundStyle(Tok.sub2))
                    .font(.geist(20, .semibold))
                    .foregroundStyle(Tok.text)
                    .focused($focus, equals: .name)
                    .submitLabel(.done)
                    .accessibilityLabel("What it is")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "xmark", label: "Close", size: 44) { close() }
        }
    }

    /// − amount + (".stp": 44pt round buttons, the amount 26/600). Tap the amount to type it.
    private func costRow(_ L: Ledger) -> some View {
        HStack(spacing: 8) {
            RoundButton(icon: "minus", label: "\(L.money.f(100)) less", size: 44) { step(-100) }
                .disabled(cost <= 0)
                .opacity(cost <= 0 ? 0.42 : 1)
            costAmount(L).frame(maxWidth: .infinity)
            RoundButton(icon: "plus", label: "\(L.money.f(100)) more", size: 44) { step(100) }
        }
    }

    private func step(_ d: Double) {
        focus = nil
        let next: Double = max(0, cost + d)
        withAnimation(Motion.pick(reduce, Motion.quick)) { cost = next }
    }

    private func costAmount(_ L: Ledger) -> some View {
        let typing = focus == .cost
        let label: String = cost > 0 ? L.money.f(cost) : "No cost yet"
        let spoken: String = cost > 0 ? L.money.f(cost) : "not set yet"
        return ZStack {
            TextField("", text: $costText, prompt: Text("0").foregroundStyle(Tok.sub))
                .font(.geist(26, .semibold))
                .foregroundStyle(Tok.text)
                .multilineTextAlignment(.center)
                .keyboardType(.decimalPad)
                .focused($focus, equals: .cost)
                .opacity(typing ? 1 : 0)
                .accessibilityLabel("Cost in \(L.money.currency)")
                .accessibilityHidden(!typing)
            if !typing {
                Button {
                    costText = cost > 0 ? fmt(cost) : ""
                    focus = .cost
                } label: {
                    Text(label).font(.geist(cost > 0 ? 26 : 20, .semibold))
                        .foregroundStyle(cost > 0 ? Tok.text : Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("Cost, \(spoken)")
                .accessibilityHint("Double-tap to type it, or swipe up or down to change it by 100")
                .accessibilityAdjustableAction { dir in
                    if dir == .increment { step(100) } else if dir == .decrement { step(-100) }
                }
            }
        }
        .frame(minHeight: 44)
    }

    /// ".mrow8": the months 6 apart (at least 54 × 44, 14 corners), scrolling sideways.
    private func monthRow(_ L: Ledger) -> some View {
        let choices = PlanBuys.monthChoices(L, keeping: month)
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(choices, id: \.self) { m in
                        monthButton(m).id(m)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .onChange(of: loaded) { _, _ in proxy.scrollTo(month, anchor: .center) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Month you expect to buy it")
    }

    private func monthButton(_ m: String) -> some View {
        let on = m == month
        let shape = RoundedRectangle(cornerRadius: 14, style: .circular)
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { month = m }
        } label: {
            Text(DateKit.monthName(m, short: true)).font(.geist(14, .medium))
                .foregroundStyle(on ? Tok.onLit : Tok.text)
                .padding(.horizontal, 6)
                .frame(minWidth: 54, minHeight: 44)
                .background { PlanPick(on: on, shape: shape, border: true) }
                .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(DateKit.monthLabel(m))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// ".seg3": Need | Want in a --b9 track (4 in, 4 apart, 40 tall, 13/500).
    private var kindRow: some View {
        HStack(spacing: 4) {
            kindButton("need", "Need")
            kindButton("want", "Want")
        }
        .padding(4)
        .background(Capsule().fill(PlanInk.b9))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Need or want")
    }

    private func kindButton(_ k: String, _ label: String) -> some View {
        let on = kind == k
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { kind = k }
        } label: {
            Text(label).font(.geist(13, .medium))
                .foregroundStyle(on ? Tok.onLit : Tok.text)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background { PlanPick(on: on, shape: Capsule(), border: false) }
                // A 44pt target over the 40pt pill.
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .padding(.vertical, -2)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// ".fld": 44 tall, 14 in, 14 corners, --b9 with a --b8 edge. The board's typed note takes
    /// the caption colour from its label; copied.
    private var noteField: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .circular)
        return TextField("", text: $note, prompt: Text("Colour, size, where to buy").foregroundStyle(Tok.placeholder))
            .font(.geist(15))
            .foregroundStyle(Tok.cap)
            .focused($focus, equals: .note)
            .submitLabel(.done)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(shape.fill(PlanInk.b9))
            .overlay(shape.strokeBorder(PlanInk.b8, lineWidth: 1))
            .accessibilityLabel("Note, optional")
    }

    /// ".res8": the jar, "AED 400 a month" (24/600 + 14/500) over "until January · AED 1,200
    /// saved" (13, 2 under), on the soft lime-to-cyan wash (20 corners, 14 × 16).
    private func result(_ L: Ledger, per: Double, saved: Double) -> some View {
        let until: String = month.isEmpty ? "" : DateKit.monthName(month)
        let fill: Double = cost > 0 ? saved / cost : 0
        let big: String = cost > 0 ? L.money.f(per) : "Add a cost"
        let line: String = "until \(until) · \(L.money.f(saved)) saved"
        let aria: String = cost > 0 ? "Set aside \(L.money.f(per)) a month, \(line)"
            : "Add a cost to see what to set aside each month"
        let wash = LinearGradient(colors: [PlanInk.resA, PlanInk.resB], startPoint: .topLeading, endPoint: .bottomTrailing)
        return HStack(spacing: 14) {
            PlanJar(level: fill).frame(width: 34, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(big).font(.geist(24, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                    if cost > 0 {
                        Text(" a month").font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                    }
                }
                Text(line).font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14).padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 20, style: .circular).fill(wash))
        .animation(Motion.pick(reduce, Motion.quick), value: per)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// Not on the board (kept from before): each of you says yes; once you both have, Bought it.
    private func votes(_ L: Ledger, _ cur: Planned?) -> some View {
        let yesA: Bool = cur?.A ?? a
        let yesB: Bool = cur?.B ?? b
        let canBuy: Bool = cur != nil && yesA && yesB && (cur?.cost ?? 0) > 0
        return VStack(alignment: .leading, spacing: 0) {
            Cap("You both vote")
            HStack(spacing: 6) {
                voteButton(L.household.nameA, yes: yesA) { vote(.a, cur) }
                voteButton(L.household.nameB, yes: yesB) { vote(.b, cur) }
                if canBuy {
                    GlowButton("Bought it", kind: .glass, compact: true, fontSize: 14, hPad: 14) { confirmBuy = true }
                        .accessibilityHint("Logs it as a Shopping expense today and takes it off the plan")
                }
            }
            .padding(.top, 8)
        }
    }

    /// A stored buy's vote goes straight in (as on the row); a new one's is saved with it.
    private func vote(_ who: Who, _ cur: Planned?) {
        if let p = cur {
            store.vote(p, who: who)
            return
        }
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if who == .a { a.toggle() } else { b.toggle() }
        }
    }

    private func voteButton(_ name: String, yes: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .circular)
        return Button(action: action) {
            HStack(spacing: 6) {
                if yes { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                Text(name).font(.geist(14, .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(yes ? Tok.onLit : Tok.text)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background { PlanPick(on: yes, shape: shape, border: true) }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(yes ? "\(name) said yes" : "\(name) hasn’t said yes")
        .accessibilityHint(yes ? "Takes back the yes" : "Says yes")
        .accessibilityAddTraits(yes ? .isSelected : [])
    }

    /// "🗑️ Remove" (glass, 48 tall, 14pt, 16 sides) when it's stored, and Save (48, 15pt).
    private func buttons(_ L: Ledger, _ cur: Planned?) -> some View {
        let unnamed = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 8) {
            if cur != nil {
                GlowButton("🗑️ Remove", kind: .glass, height: 48, fontSize: 14, hPad: 16) { confirmRemove = true }
                    .accessibilityLabel("Remove")
            }
            GlowButton("Save", kind: .primary, full: true, height: 48, fontSize: 15) { save(L) }
                .background { if !reduce { PlanBurst(trigger: bursts) } }
                .accessibilityHint(unnamed ? "Type what it is first" : "")
        }
    }

    // MARK: Actions

    /// Writes the whole buy (votes and what's saved as stored now), bursts, then closes.
    private func save(_ L: Ledger) {
        guard !done else { return }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else {
            focus = .name
            return
        }
        var p: Planned = latest(L) ?? Planned(id: "", name: n, cost: 0, A: a, B: b, createdAt: nil)
        p.name = n
        p.cost = max(0, cost)
        p.month = month.isEmpty ? nil : month
        p.kind = kind
        let t = note.trimmingCharacters(in: .whitespacesAndNewlines)
        p.note = t.isEmpty ? nil : t
        p.icon = icon
        store.save(p)
        done = true
        focus = nil
        bursts += 1
        let wait: Int = reduce ? 250 : 700
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(wait))
            close()
        }
    }

    private func buy(_ L: Ledger) {
        if let p = latest(L) { store.buyPlanned(p, account: L.mainAccountId ?? "") }
        close()
    }
}

/// The open Duo's side sheet (".sheetbg.duo .sheet8"): down the right half, full height, its
/// left corners rounded 28, the grab on top (40 × 5, 10 under), 10 × 18 × 24 in, frosted.
@MainActor
private struct PlanBuyPanel: View {
    var editing: Planned?
    var close: () -> Void

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 28, bottomTrailingRadius: 0,
                                           topTrailingRadius: 0, style: .circular)
        ScrollView {
            VStack(spacing: 0) {
                Capsule().fill(PlanInk.b8).frame(width: 40, height: 5)
                    .padding(.bottom, 10)
                    .accessibilityHidden(true)
                PlanBuySheet(editing: editing, close: close)
            }
            .padding(.top, 10).padding(.horizontal, 18).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background {
            ZStack(alignment: .top) {
                Rectangle().fill(.ultraThinMaterial)
                PlanInk.sheet
                // inset 0 1px 0 rgba(255,255,255,.12)
                Rectangle().fill(PlanInk.sheetEdge).frame(height: 1)
            }
            .clipShape(shape)
            .shadow(color: PlanInk.sheetShadow, radius: 20, x: 0, y: -10)
            .ignoresSafeArea()
        }
        .keyboardDoneBar()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close() }
    }
}
