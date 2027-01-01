import SwiftUI

// Plan ahead (Round 29, board MacPlan), from the iPhone's Plan ahead (PlanScreens, Fix28Plan). Every
// payment comes from `MoneyAhead` (the same payments the iPhone counts: bills on their day, with a
// month skipped (`BillSkip`, PR #44) not coming and your parents' rent late only after its last day
// (`Ledger.isLate` / `payBy`, PR #43); subscriptions, loans, card statements, the rent, parents' and
// studio cheques, the payoff plan's extra and pay), so the chart and Coming up always agree, on both
// devices. The coins, the opening pick and "can wait" are `AheadPicks` (Model).
//
// The page:
// - Next 30 days: the lowest balance and its day ("Dec 22, before payday") against the cushion
//   ("337 under the cushion"), the cushion itself (− 3,000 +, shared with the phones), the balance as
//   steps (its area faded, the cushion dashed), and a coin per payment along the bottom, sized by
//   amount, pay included. It opens on the biggest payment by the lowest day (fix 23); click a coin
//   (or a Coming up row) for its name, day and amount on the line; click it again for today's cash and
//   the cash in 30 days. A rent or studio cheque picked says where its money waits (Money kept in).
// - Under it: Coming up (each payment with its icon and the total going out; the picked one lit;
//   "Through February" for the rest up to the end of the month after next; a row's › or right-click
//   opens its page), Want to buy (what waits and what's saved up for; "1,100 can wait for Feb 25"
//   while the forecast dips under the cushion), Studio cheques, Debt-free (both dates) and Goals.
// - Further down, kept from before: your month (bills, budget, the buys' coins, the studio cheques
//   and what's left), goals and trips as picture cards (Add 500, Log spending; click the cover to
//   edit), the Bills and Subscriptions tiles and the debts line.
// Small window: Coming up and Want to buy side by side, the three small cards in a row under them.

@MainActor
struct MacPlanPage: View {
    init() {}

    var body: some View {
        MacScreen(title: "Plan ahead", cap: "Next 30 days", glow: .green, fill: false) {
            MacPlanBoard()
        }
    }
}

/// Coming up's reach: the forecast's 30 days, or through the end of the month after next.
private enum MacAheadRange { case month, all }

@MainActor
private struct MacPlanBoard: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.macNarrow) private var narrow
    @Environment(\.macScreenSize) private var size
    /// The coin picked (nil: none, once one has been clicked).
    @State private var picked: String?
    /// A coin or row has been clicked: from then on `picked` is what shows; before that the chart
    /// opens on the biggest payment by the lowest day.
    @State private var touched = false
    @State private var range: MacAheadRange = .month

    private var gap: CGFloat { narrow ? 14 : MacScreenMetrics.gap }

    var body: some View {
        if let L = store.ledger() {
            let a: AheadForecast = L.forecast().ahead ?? MoneyAhead.forecast(L)
            let pays: [AheadPayment] = AheadPicks.payments(a.items, today: L.todayIso)
            let shown: String? = touched ? picked : AheadPicks.opening(pays, lowIndex: a.lowIndex)?.id
            let chartH: CGFloat = narrow ? 300 : 366
            let rowH: CGFloat = max(narrow ? 330 : 360, size.height - chartH - gap)
            VStack(alignment: .leading, spacing: gap) {
                MacPlanChartCard(L: L, a: a, pays: pays, shown: shown) { id in pick(id) }
                    .frame(height: chartH)
                if narrow {
                    HStack(alignment: .top, spacing: gap) {
                        coming(L, a, pays, shown)
                        MacPlanWantCard(L: L, a: a)
                    }
                    .frame(height: rowH)
                    HStack(alignment: .top, spacing: gap) {
                        MacPlanStudioCard(L: L)
                        MacPlanDebtCard(L: L)
                        MacPlanGoalsCard(L: L)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    MacColumns([.flex(1.06, min: 260), .flex(1.2, min: 280), .flex(0.94, min: 240)], spacing: gap) {
                        coming(L, a, pays, shown)
                        MacPlanWantCard(L: L, a: a)
                        VStack(spacing: 14) {
                            MacPlanStudioCard(L: L).frame(maxHeight: .infinity)
                            MacPlanDebtCard(L: L).frame(maxHeight: .infinity)
                            MacPlanGoalsCard(L: L).frame(maxHeight: .infinity)
                        }
                    }
                    .frame(height: rowH)
                }
                more(L)
            }
        }
    }

    /// A coin or row clicked: shows it on the line, or (clicked again) nothing.
    private func pick(_ id: String?) {
        MacMotion.run(reduce, Motion.quick) {
            touched = true
            picked = id
        }
    }

    // MARK: Coming up

    private func coming(_ L: Ledger, _ a: AheadForecast, _ pays: [AheadPayment], _ shown: String?) -> some View {
        let items: [AheadItem] = range == .all ? L.ahead(through: MacPlanAhead.end(L)) : a.items
        let rows: [AheadItem] = items.filter { $0.amt < 0 || ($0.kind == .pay && $0.amt > 0) }
        let out: Double = MoneyAhead.goingOut(items)
        let m = L.money
        return VStack(alignment: .leading, spacing: 0) {
            MacPlanHead(title: "Coming up") {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(m.num(out)).font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                        .contentTransition(.numericText())
                        .macAnimation(Motion.spring, value: out)
                    Text("going out").font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    if rows.isEmpty {
                        Text(range == .all ? "Nothing coming up through \(MacPlanAhead.lastMonthName(L))."
                                           : "Nothing coming up in the next 30 days.")
                            .font(.geist(13)).foregroundStyle(Tok.sub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { k, it in
                        let coin: String? = AheadPicks.coin(for: it.id, in: pays)?.id
                        MacPlanUpRow(item: it, L: L, first: k == 0, on: coin != nil && coin == shown,
                                     open: opener(it), onChart: coin != nil) {
                            if let coin { pick(coin == shown ? nil : coin) }
                        }
                    }
                    rangeLink(L).padding(.top, 4)
                }
                .padding(.horizontal, 8)
            }
            .scrollIndicators(.never)
            .padding(.horizontal, -8)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .macPlanCard()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Coming up")
    }

    /// One quiet link at the end of the list: "Through February ›", and back.
    private func rangeLink(_ L: Ledger) -> some View {
        let all = range == .all
        let text: String = all ? "Just the next 30 days" : "Through \(MacPlanAhead.lastMonthName(L))"
        return Button {
            MacMotion.run(reduce, Motion.quick) { range = all ? .month : .all }
        } label: {
            HStack(spacing: 4) {
                Text(text).font(.geist(13, .medium))
                LineGlyph(name: "chevron.right", size: 13, weight: 2.2).opacity(0.7)
            }
            .foregroundStyle(Tok.sub)
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(all ? "Show just the next 30 days" : "Show everything through \(MacPlanAhead.lastMonthName(L))")
    }

    /// Bills open Bills (subscriptions Subscriptions); loans, cards and the payoff plan open Debts;
    /// your rent cheque the Rent jar, your parents' cheque Parents' rent, the studio cheques their
    /// page. Pay is a note.
    private func opener(_ it: AheadItem) -> (label: String, run: () -> Void)? {
        switch it.kind {
        case .bill: return ("Open Bills", { router.go(.bills) })
        case .sub: return ("Open Subscriptions", { router.go(.subs) })
        case .loan, .card, .extra:
            let ref: String? = it.kind == .extra ? nil : it.ref
            return ("Open Debts", { macOpenDebts(router, pick: ref) })
        case .studio: return ("Open Studio cheques", { router.open(.studio) })
        case .rent: return ("Open the Rent jar", { router.open(.rentJar) })
        case .parents: return ("Open Parents’ rent", { router.open(.parentsRent) })
        case .pay: return nil
        }
    }

    // MARK: Further down (kept from before)

    @ViewBuilder
    private func more(_ L: Ledger) -> some View {
        MacPlanMonthCard(L: L).padding(.top, 6)
        forYouTwo(L)
        HStack(alignment: .top, spacing: gap) {
            MacAheadBillsTile(L: L) { router.go(.bills) }
            MacAheadSubsTile(L: L) { router.go(.subs) }
            debtLine(L)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 6)
    }

    /// "Debt-free by Mar 2029" over "AED 92,860 left · AED 3,758 a month · 3 cards · 2 loans": opens Debts.
    private func debtLine(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let none = debts.isEmpty
        let owed: Double = debts.reduce(0.0) { $0 + $1.balance }
        let monthly: Double = L.debtMonthly + L.extraPayment
        let free = L.debtFreeLabel
        let stuck = !none && free == "Not at this rate"
        let title: String = none ? "No debts" : stuck ? "Not debt-free at this rate" : "Debt-free by \(free)"
        let counts = MacPlanAhead.debtCounts(L)
        let money = "\(L.money.f(owed)) left · \(L.money.f(monthly)) a month"
        let sub: String = none ? (counts.isEmpty ? "Nothing owed" : "Nothing owed · " + counts)
            : (counts.isEmpty ? money : money + " · " + counts)
        let what: String = none ? "nothing owed" : stuck ? "not debt-free at this rate" : "debt-free by \(free)"
        let aria: String = none ? "Debts, \(what). Opens Debts"
            : "Debts, \(what), \(L.money.f(owed)) left, \(L.money.f(monthly)) a month. Opens Debts"
        return MacAheadLinkCard(icon: "💳", title: title, sub: sub, label: "Debts", titleColor: stuck ? Tok.hot : Tok.text,
                                aria: aria, hint: "Opens Debts") { macOpenDebts(router) }
    }

    /// "FOR YOU TWO … 4 GOALS · ADD", then the picture cards, as many across as fit.
    @ViewBuilder
    private func forYouTwo(_ L: Ledger) -> some View {
        let items: [MacAheadPicture] = L.goals.map { MacAheadPicture.goal($0) } + L.trips.map { MacAheadPicture.trip($0) }
        MacAheadLay(title: "For you two") {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if !items.isEmpty { MacAheadLayText(MacPlanAhead.pictureCount(L)) }
                addPictureMenu
            }
        }
        if items.isEmpty {
            EmptyState(icon: "🎯", title: "Nothing planned yet",
                       text: "Add a goal you’re saving towards, or a trip or event with its own budget.",
                       action: (label: "New goal", run: { router.open(.pot(nil)) }))
                .macPlanCard(vertical: 20, horizontal: 20)
        } else {
            let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: narrow ? 3 : 4)
            LazyVGrid(columns: cols, alignment: .leading, spacing: 12) {
                ForEach(Array(items.enumerated()), id: \.element.id) { k, item in
                    picture(item, k, L)
                }
            }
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

/// Days and words for Plan ahead.
private enum MacPlanAhead {
    /// The last day "Through February" shows: the last day of the month after next.
    static func end(_ L: Ledger) -> String {
        MoneyAhead.day(DateKit.addMonths(L.calendarYm, 2), 31)
    }

    /// "February": the month after next.
    static func lastMonthName(_ L: Ledger) -> String {
        DateKit.monthName(DateKit.addMonths(L.calendarYm, 2))
    }

    /// "Dec 15"
    static func shortDate(_ iso: String) -> String { RentJar.shortDay(iso) }

    /// "December 15", for VoiceOver.
    static func longDate(_ iso: String) -> String {
        DateKit.monthName(String(iso.prefix(7))) + " \(Int(iso.suffix(2)) ?? 1)"
    }

    /// The day `offset` days from today, "yyyy-MM-dd".
    static func iso(_ L: Ledger, _ offset: Int) -> String { Period.addDays(L.todayIso, offset) }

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
}

// MARK: Next 30 days

/// The 30-day card: the lowest day against the cushion and the cushion stepper; the balance as
/// steps with the cushion dashed; the picked payment pinned with its tooltip; a coin per payment.
@MainActor
private struct MacPlanChartCard: View {
    var L: Ledger
    var a: AheadForecast
    var pays: [AheadPayment]
    var shown: String?
    var pick: (String?) -> Void
    @Environment(HouseholdStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.macNarrow) private var narrow
    @State private var drawn = false

    var body: some View {
        let pay: AheadPayment? = pays.first { $0.id == shown }
        VStack(alignment: .leading, spacing: 0) {
            if L.accounts.isEmpty {
                Cap("Next 30 days")
                Text("Add an account and your bills, and the next 30 days appear here.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.top, 10)
                Spacer(minLength: 0)
            } else {
                head(pay)
                chart(pay)
                    .padding(.top, 8)
            }
        }
        .padding(.top, 16).padding(.horizontal, 22).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { GlassCardBackground(radius: 24) }
        .onAppear {
            guard !drawn else { return }
            if reduce { drawn = true } else { withAnimation(.easeOut(duration: 1.4)) { drawn = true } }
        }
    }

    // MARK: The lowest day and the cushion

    private func head(_ pay: AheadPayment?) -> some View {
        let m = L.money
        let low: Double = a.low
        let gap: Double = low - L.cushion
        let under = gap < 0
        let badge: String = m.num(abs(gap)) + (under ? " under the cushion" : " above the cushion")
        let lowIso: String = MacPlanAhead.iso(L, a.lowIndex)
        let day: String = MacPlanAhead.shortDate(lowIso) + (AheadPicks.beforePayday(a, today: L.todayIso) ? ", before payday" : "")
        let aria: String = "Lowest in the next 30 days: \(m.f(low)) on \(MacPlanAhead.longDate(lowIso)). "
            + "\(m.f(abs(gap))) \(under ? "under" : "above") your \(m.f(L.cushion)) cushion"
        return HStack(alignment: .top, spacing: 16) {
            HStack(alignment: .top, spacing: narrow ? 18 : 28) {
                VStack(alignment: .leading, spacing: 7) {
                    Cap("Lowest")
                    Text(m.num(low)).font(.geist(narrow ? 28 : 32, .semibold)).tracking(em: -0.03, size: 32)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(badge).font(.geist(13, .semibold))
                        .foregroundStyle(under ? MacPlanInk.warnText : MacPlanInk.ink)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 12).frame(height: 28)
                        .background(Capsule().fill(under ? MacPlanInk.warnGradient : MacPlanInk.okGradient))
                    Text(day).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(aria)
            Spacer(minLength: 8)
            if let pay, let field = pay.keptField {
                keptMenu(field: field, cheque: field == "studioAcct" ? "studio" : "rent")
            }
            cushion
        }
    }

    /// "Cushion − 3,000 +": the cushion the forecast warns about, shared with the phones.
    private var cushion: some View {
        let m = L.money
        let value: Double = L.cushion
        return HStack(spacing: 10) {
            Text("Cushion").font(.geist(12)).foregroundStyle(Tok.sub)
            RoundButton(icon: "minus", label: "Lower the cushion", size: 30) { setCushion(value - 500) }
                .disabled(value <= 0)
            Text(m.num(value)).font(.geist(15, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                .frame(minWidth: 48)
                .contentTransition(.numericText())
                .accessibilityLabel("Cushion, \(m.f(value))")
                .accessibilityAdjustableAction { dir in
                    if dir == .increment { setCushion(value + 500) }
                    if dir == .decrement { setCushion(value - 500) }
                }
            RoundButton(icon: "plus", label: "Raise the cushion", size: 30) { setCushion(value + 500) }
        }
        .help("The balance you'd rather not go under. 500 a step")
    }

    private func setCushion(_ v: Double) {
        store.updateHousehold(["cushion": max(0, v)])
    }

    /// "Money kept in: With the everyday money ⌄": where the rent jar's (or studio) money waits.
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
                Text("Kept in").font(.geist(12)).foregroundStyle(Tok.sub)
                Text(name).font(.geist(12, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                LineGlyph(name: "chevron.down", size: 11, weight: 2.2).foregroundStyle(Tok.sub)
            }
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(MacPlanInk.wash).overlay(Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1)))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("A cheque paid from an account this balance leaves out isn’t taken off it")
        .accessibilityLabel("Where the \(cheque) money waits: \(name)")
    }

    // MARK: The chart

    /// Where days sit across (2% to 98%) and balances up and down the line's part.
    private func x(_ k: Int, _ w: CGFloat) -> CGFloat {
        w * (0.02 + 0.96 * CGFloat(k) / CGFloat(MoneyAhead.days))
    }

    private func chart(_ pay: AheadPayment?) -> some View {
        let m = L.money
        let lo: Double = min(a.series.min() ?? 0, L.cushion, a.cash)
        let hi: Double = max(a.series.max() ?? 0, L.cushion, a.cash)
        let top: Double = pays.map(\.amount).max() ?? 1
        let side = { (amt: Double) -> CGFloat in
            let z: CGFloat = 26 + CGFloat(amt.squareRoot()) * 0.17
            return min(narrow ? 50 : 58, max(24, z))
        }
        let lowDay: String = MacPlanAhead.longDate(MacPlanAhead.iso(L, a.lowIndex))
        let side30: String = a.low < L.cushion ? "below" : "at or above"
        let end30: Double = a.series.last ?? a.cash
        let label: String = "Money for the next 30 days. Lowest \(m.f(a.low)) on \(lowDay), \(side30) the \(m.f(L.cushion)) cushion. Today \(m.f(a.cash)), in 30 days \(m.f(end30))"
        return GeometryReader { g in
            let w: CGFloat = g.size.width
            let lineTop: CGFloat = 6
            let lineBottom: CGFloat = max(lineTop + 40, g.size.height - 74)
            let y = { (v: Double) -> CGFloat in
                let span: Double = hi - lo
                guard span > 0 else { return (lineTop + lineBottom) / 2 }
                return lineTop + 24 + CGFloat((hi - v) / span) * (lineBottom - lineTop - 30)
            }
            let coinMid: CGFloat = g.size.height - 43
            ZStack(alignment: .topLeading) {
                MacPlanSteps(series: a.series, cash: a.cash, daily: a.daily, x: { x($0, w) }, y: y, base: lineBottom, closed: true)
                    .fill(LinearGradient(colors: [MacPlanInk.areaTop, MacPlanInk.areaBottom], startPoint: .top, endPoint: .bottom))
                    .opacity(drawn ? 1 : 0)
                MacPlanLevel(y: y(L.cushion))
                    .stroke(MacPlanInk.amber, style: StrokeStyle(lineWidth: 2, dash: [7, 6]))
                MacPlanSteps(series: a.series, cash: a.cash, daily: a.daily, x: { x($0, w) }, y: y, base: lineBottom, closed: false)
                    .trim(from: 0, to: drawn ? 1 : 0)
                    .stroke(MacPlanInk.line30, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                if let pay {
                    let px: CGFloat = x(pay.offset, w)
                    Rectangle().fill(Tok.text.opacity(0.8))
                        .frame(width: 2, height: max(0, coinMid - side(pay.amount) / 2 - 30))
                        .position(x: px, y: 30 + max(0, coinMid - side(pay.amount) / 2 - 30) / 2)
                    tip(pay.name + " · " + MacPlanAhead.shortDate(pay.iso), (pay.comesIn ? "+" : "") + m.num(pay.amount))
                        .position(x: min(w * 0.9, max(w * 0.1, px)), y: 22)
                } else {
                    tip("Today · in 30 days", m.num(a.cash) + " → " + m.num(a.series.last ?? a.cash))
                        .position(x: max(w * 0.1, x(0, w) + 60), y: 22)
                }
                ForEach(pays.sorted { ($0.id == shown ? 1 : 0) < ($1.id == shown ? 1 : 0) }) { p in
                    let s: CGFloat = side(p.amount)
                    coin(p, side: s, on: p.id == shown, top: top)
                        .position(x: x(p.offset, w), y: coinMid)
                }
                ForEach([0, 5, 10, 15, 20, 25, 30], id: \.self) { k in
                    Text(k == 0 ? "Today" : MacPlanAhead.shortDate(MacPlanAhead.iso(L, k)))
                        .font(.geist(11.5)).foregroundStyle(Tok.sub).lineLimit(1).fixedSize()
                        .position(x: x(k, w), y: g.size.height - 7)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: w, height: g.size.height)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    /// The tooltip: the name and day over the amount, ink on the page colour.
    private func tip(_ top: String, _ big: String) -> some View {
        VStack(spacing: 2) {
            Text(top).font(.geist(12)).lineLimit(1)
            Text(big).font(.geist(17, .semibold)).lineLimit(1)
        }
        .foregroundStyle(MacPlanInk.tipText)
        .padding(.vertical, 8).padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(MacPlanInk.tipFill))
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func coin(_ p: AheadPayment, side: CGFloat, on: Bool, top: Double) -> some View {
        let m = L.money
        let lead: String = p.name + ", " + MacPlanAhead.longDate(p.iso) + ", " + m.f(p.amount) + (p.comesIn ? " coming in" : "")
        let outside: String = p.counted ? "" : ", " + p.note + ", not in this balance"
        return Button { pick(on ? nil : p.id) } label: {
            MacPayCoin(icon: p.icon, kind: p.kind, side: side, on: on)
                .opacity(p.counted ? 1 : 0.55)
                .frame(width: max(side, 30), height: max(side, 30))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.92, animation: Motion.bounce))
        .help(p.name + " · " + MacPlanAhead.shortDate(p.iso) + " · " + m.num(p.amount))
        .accessibilityLabel(lead + outside)
        .accessibilityHint(on ? "Hides it on the line" : "Shows it on the line")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The balance as steps: from today's cash, each day slopes by the everyday spending, then drops (or
/// jumps) by that day's payments. Closed, it is the faded area under the line.
private struct MacPlanSteps: Shape {
    /// Worked out when it's made, so the shape keeps no closures (shapes draw off the main actor).
    private let steps: Path

    init(series: [Double], cash: Double, daily: Double, x: (Int) -> CGFloat, y: (Double) -> CGFloat,
         base: CGFloat, closed: Bool) {
        var p = Path()
        if !series.isEmpty {
            p.move(to: CGPoint(x: x(0), y: y(cash)))
            p.addLine(to: CGPoint(x: x(0), y: y(series[0])))
            for k in 1..<series.count {
                let before: Double = series[k - 1] - daily
                p.addLine(to: CGPoint(x: x(k), y: y(before)))
                p.addLine(to: CGPoint(x: x(k), y: y(series[k])))
            }
            if closed {
                p.addLine(to: CGPoint(x: x(series.count - 1), y: base))
                p.addLine(to: CGPoint(x: x(0), y: base))
                p.closeSubpath()
            }
        }
        steps = p
    }

    func path(in rect: CGRect) -> Path { steps }
}

/// A level across the chart (the cushion).
private struct MacPlanLevel: Shape {
    var y: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: y))
        p.addLine(to: CGPoint(x: rect.maxX, y: y))
        return p
    }
}

/// A Coming up row: the payment's coin, its name over its day (and "Overdue" or "cheque"), the
/// amount; lit while its coin is picked, with › to open its page. Click it to pick its coin.
@MainActor
private struct MacPlanUpRow: View {
    var item: AheadItem
    var L: Ledger
    var first: Bool
    var on: Bool
    var open: (label: String, run: () -> Void)?
    /// It's on the 30-day chart (a row further out, "Through February", isn't): a click picks its
    /// coin; otherwise a click opens its page, and pay further out is only a note.
    var onChart: Bool = true
    var action: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            if onChart {
                Button(action: action) { content }
                    .buttonStyle(.press)
                    .help(item.note)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(aria)
                    .accessibilityHint(on ? "Hides it on the line" : "Shows it on the line")
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    .accessibilityActions {
                        if let open { Button(open.label, action: open.run) }
                    }
            } else if let open {
                Button(action: open.run) { content }
                    .buttonStyle(.press)
                    .help(item.note + " · " + open.label)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(aria)
                    .accessibilityHint(open.label)
                    .accessibilityAddTraits(.isButton)
            } else {
                content
                    .help(item.note)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(aria)
            }
            if on, let open {
                Button(action: open.run) {
                    LineGlyph(name: "chevron.right", size: 15, weight: 2.4).foregroundStyle(Tok.sub)
                        .frame(width: 28, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help(open.label)
                .accessibilityLabel(open.label)
            }
        }
        .padding(.horizontal, 8)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? MacPlanInk.wash : Color.clear)
        }
        .overlay(alignment: .top) {
            if !first && !on { Rectangle().fill(MacPlanInk.line).frame(height: 1).padding(.horizontal, 8) }
        }
        .padding(.horizontal, -8)
        .contextMenu {
            if let open { Button(open.label, action: open.run) }
        }
    }

    private var amount: String {
        item.amt > 0 ? "+" + L.money.num(item.amt) : L.money.num(-item.amt)
    }

    private var day: String {
        let d: String = MacPlanAhead.shortDate(item.iso)
        if item.late { return d + " · Overdue" }
        if item.kind.isCheque { return d + " · cheque" }
        return d
    }

    /// "Tuesday, December 15, Debt payments, out AED 3,758, From your payoff plan"
    private var aria: String {
        let head: String = WaitList.weekdayName(item.iso) + ", " + MacPlanAhead.longDate(item.iso) + ", " + item.name
        let money: String = (item.amt > 0 ? ", in " : ", out ") + L.money.f(abs(item.amt))
        let outside: String = item.counted ? "" : ", not in the balance"
        return head + money + ", " + item.note + outside
    }

    private var content: some View {
        HStack(spacing: 12) {
            MacPayCoin(icon: item.icon, kind: item.kind, side: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.geist(14, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                Text(day).font(.geist(12)).foregroundStyle(item.late ? Tok.hot : Tok.sub).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(amount).font(.geist(14, .semibold)).monospacedDigit()
                .foregroundStyle(item.amt > 0 ? Tok.cap : (item.counted ? Tok.text : Tok.sub))
                .lineLimit(1).fixedSize()
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .contentShape(Rectangle())
    }
}

// MARK: The small cards

/// Want to buy: ❄️ what waits and 🫙 what's saved up for, three of each; Open. A tile opens the page on
/// that thing.
@MainActor
private struct MacPlanWantCard: View {
    var L: Ledger
    var a: AheadForecast
    @Environment(MacRouter.self) private var router
    @Environment(\.macNarrow) private var narrow

    var body: some View {
        let m = L.money
        let waiting: [WaitItem] = WantList.waiting(L.household)
        let saving: [Planned] = WantList.saving(L.planned)
        let wait: (amount: Double, until: String)? = AheadPicks.canWait(L, a)
        VStack(alignment: .leading, spacing: 0) {
            MacPlanHead(title: "Want to buy") {
                GlowButton("Open", kind: .glass, compact: true, height: 30, fontSize: 13, hPad: 13) { router.open(.want) }
                    .accessibilityLabel("Open Want to buy")
            }
            if let wait {
                Text("\(m.num(wait.amount)) can wait for \(RentJar.shortDay(wait.until))")
                    .font(.geist(12, .medium)).foregroundStyle(MacPlanInk.amber)
                    .padding(.top, 6)
                    .accessibilityLabel("\(m.f(wait.amount)) can wait for \(MacPlanAhead.longDate(wait.until)), while the next 30 days dip under the cushion")
            }
            if waiting.isEmpty && saving.isEmpty {
                Spacer(minLength: 0)
                Text("Something you'd like? Wait first, save up, or buy now.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                GlowButton("Add something", icon: "plus", kind: .glass, compact: true, height: 38, fontSize: 13, hPad: 14) {
                    router.open(.want)
                    router.open(.plan(.wantAdd))
                }
                .padding(.top, 10)
                Spacer(minLength: 0)
            } else {
                section("❄️", "Waiting", more: waiting.count - 3)
                    .padding(.top, 10)
                HStack(spacing: 8) {
                    ForEach(waiting.prefix(3)) { w in
                        tile(w.id, icon: w.icon, price: m.num(w.amt), word: WantList.waitWord(w, today: L.todayIso),
                             ice: true, ratio: nil,
                             aria: "\(w.name), \(m.f(w.amt)), waiting, \(WantList.waitWord(w, today: L.todayIso))")
                    }
                    if waiting.isEmpty { emptySlot("Nothing waiting") }
                }
                .frame(maxHeight: .infinity)
                .padding(.top, 8)
                section("🫙", "Saving up", more: saving.count - 3)
                    .padding(.top, 12)
                HStack(spacing: 8) {
                    ForEach(saving.prefix(3)) { p in
                        let saved: Double = max(0, p.saved ?? 0)
                        let ratio: Double = p.cost > 0 ? min(1, saved / p.cost) : 0
                        tile(p.id, icon: WantList.icon(p), price: m.num(p.cost), word: nil, ice: false, ratio: ratio,
                             aria: "\(p.name), \(m.f(saved)) of \(m.f(p.cost)) put away")
                    }
                    if saving.isEmpty { emptySlot("Nothing saved up for") }
                }
                .frame(maxHeight: .infinity)
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .macPlanCard()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Want to buy")
    }

    private func section(_ icon: String, _ title: String, more: Int) -> some View {
        HStack(spacing: 6) {
            Text(icon).accessibilityHidden(true)
            Text(title)
            if more > 0 { Text("· \(more) more") }
        }
        .font(.geist(12)).foregroundStyle(Tok.sub)
        .accessibilityAddTraits(.isHeader)
    }

    private func emptySlot(_ text: String) -> some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(MacPlanInk.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }

    private func tile(_ id: String, icon: String, price: String, word: String?, ice: Bool, ratio: Double?, aria: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            MacPlanPick.want = id
            router.open(.want)
        } label: {
            VStack(spacing: 3) {
                Text(icon).font(.system(size: narrow ? 30 : 38))
                Text(price).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.7)
                if let word {
                    Text(word).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
                }
                if let ratio {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(MacPlanInk.wash).overlay(Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1))
                            Capsule().fill(MacPlanInk.okGradient).frame(width: g.size.width * CGFloat(ratio))
                        }
                    }
                    .frame(height: 6)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if ice {
                    shape.fill(LinearGradient(colors: [MacPlanInk.iceA, MacPlanInk.iceB], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(shape.strokeBorder(MacPlanInk.iceEdge, lineWidth: 1))
                } else {
                    shape.fill(MacPlanInk.wash).overlay(shape.strokeBorder(MacPlanInk.line, lineWidth: 1))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .macPlanHover()
        .accessibilityLabel(aria)
        .accessibilityHint("Opens Want to buy on it")
    }
}

/// Studio cheques: a floor per cheque in a row, the next cheque's date and what's in; opens the page.
@MainActor
private struct MacPlanStudioCard: View {
    var L: Ledger
    @Environment(MacRouter.self) private var router

    var body: some View {
        let m = L.money
        let rows = StudioPlan.rows(L.household, today: L.todayIso)
        let next: StudioRow? = StudioPlan.next(rows)
        let cleared: Int = rows.filter { $0.state == .cleared }.count
        let aria: String = cardLabel(rows, next, cleared: cleared, m)
        Button { router.open(.studio) } label: {
            VStack(alignment: .leading, spacing: 10) {
                MacPlanHead(title: "Studio cheques") { Text("🏗️").font(.system(size: 22)) }
                if rows.isEmpty {
                    Text("Buying a place in cheques? See what to put away each month.")
                        .font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 4) {
                        ForEach(rows.prefix(10)) { r in floor(r) }
                    }
                    .frame(height: 26)
                    HStack(alignment: .firstTextBaseline) {
                        Text(next.map { DateKit.date($0.cheque.due).formatted(.dateTime.month(.abbreviated).day().year()) } ?? "All cleared")
                            .font(.geist(12)).foregroundStyle(Tok.sub)
                        Spacer(minLength: 6)
                        if let n = next {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(m.num(n.saved)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                                Text("of \(m.num(n.cheque.amt))").font(.geist(12)).foregroundStyle(Tok.sub)
                            }
                        }
                    }
                    .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .macPlanCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macPlanHover()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isButton)
    }

    private func cardLabel(_ rows: [StudioRow], _ next: StudioRow?, cleared: Int, _ m: Money) -> String {
        if rows.isEmpty { return "Studio cheques, none yet. Opens Studio cheques" }
        guard let n = next else { return "Studio cheques, all \(rows.count) cleared. Opens Studio cheques" }
        let day: String = MacPlanAhead.longDate(n.cheque.due)
        return "Studio cheques, next on \(day), \(m.f(n.saved)) of \(m.f(n.cheque.amt)) in, \(cleared) of \(rows.count) cleared. Opens Studio cheques"
    }

    @ViewBuilder
    private func floor(_ r: StudioRow) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        switch r.state {
        case .cleared:
            shape.fill(LinearGradient(colors: [Color(hex: 0x3E7F70), Color(hex: 0x235549)], startPoint: .top, endPoint: .bottom))
        case .next:
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    shape.fill(MacPlanInk.wash)
                    Rectangle().fill(LinearGradient(colors: [MacPlanInk.lime, MacPlanInk.cyan], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(r.ratio))
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(MacPlanInk.ring, lineWidth: 2))
            }
        case .later:
            shape.strokeBorder(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }
}

/// Debt-free: ⚡ Faster and 🏁 Normal end, from the same plans as Debts; opens the Payoff timeline.
@MainActor
private struct MacPlanDebtCard: View {
    var L: Ledger
    @Environment(MacRouter.self) private var router

    var body: some View {
        let none: Bool = L.allDebts.isEmpty
        let normal: String = L.debtFreeLabel
        let faster: String = L.debtFreeFasterLabel
        let owed: Double = L.allDebts.reduce(0.0) { $0 + $1.balance }
        let aria: String = none ? "Debt-free, nothing owed. Opens the Payoff timeline"
            : "Debt-free: faster \(faster), normal end \(normal), \(L.money.f(owed)) left. Opens the Payoff timeline"
        Button { router.open(.payoff) } label: {
            VStack(alignment: .leading, spacing: 10) {
                MacPlanHead(title: "Debt-free") { Text("🎉").font(.system(size: 22)) }
                if none {
                    Text("Nothing owed").font(.geist(21, .semibold)).foregroundStyle(Tok.text)
                } else {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("⚡ Faster").font(.geist(12)).foregroundStyle(Tok.sub)
                            Text(faster).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                                .foregroundStyle(faster == "Not at this rate" ? Tok.hot : Tok.text)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("🏁 Normal end").font(.geist(12)).foregroundStyle(Tok.sub)
                            Text(normal).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                                .foregroundStyle(normal == "Not at this rate" ? Tok.hot : Tok.sub)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .macPlanCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macPlanHover()
        .help(none ? "Nothing owed" : "\(L.money.f(owed)) left · \(L.money.f(L.debtMonthly + L.extraPayment)) a month")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isButton)
    }
}

/// Goals: what's in them all, and each goal's picture with how full it is; opens Goals.
@MainActor
private struct MacPlanGoalsCard: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        let m = L.money
        let goals: [Goal] = Array(L.goals.prefix(5))
        let parts: [String] = goals.map { "\($0.name) \(GoalArt.percent(saved: L.saved($0), target: $0.target))%" }
        let aria: String = L.goals.isEmpty ? "Goals, none yet. Opens Goals"
            : "Goals, \(m.f(L.inPots)) saved: " + parts.joined(separator: ", ") + ". Opens Goals"
        Button { router.go(.goals) } label: {
            VStack(alignment: .leading, spacing: 10) {
                MacPlanHead(title: "Goals") {
                    Text(m.num(L.inPots)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                }
                if goals.isEmpty {
                    Text("What are you saving towards? Each goal is a picture that fills with colour.")
                        .font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 8) {
                        ForEach(goals) { g in
                            let ratio: Double = GoalArt.fill(saved: L.saved(g), target: g.target)
                            VStack(spacing: 6) {
                                Text(MacGoalPhotos.picture(g, store).emoji).font(.system(size: 22))
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(MacPlanInk.wash).overlay(Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1))
                                        Capsule().fill(MacPlanInk.okGradient).frame(width: geo.size.width * CGFloat(ratio))
                                    }
                                }
                                .frame(height: 6)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .macPlanCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macPlanHover()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isButton)
    }
}

/// Your month (kept from Plan ahead's planned buys, now the iPhone's month): what comes in, the bills,
/// the budget, what the buys being saved up for need this month, the studio cheques' part, and what's
/// left, as one bar with its key.
@MainActor
private struct MacPlanMonthCard: View {
    var L: Ledger
    @Environment(MacRouter.self) private var router

    var body: some View {
        let month = AheadMonth(L)
        let m = L.money
        let over = month.left < 0
        let leftText: String = over ? "Over \(m.f(-month.left))" : "Left \(m.f(month.left))"
        let rest: String = over ? "over by \(m.f(-month.left))" : "left \(m.f(month.left))"
        let aria: String = "Your month: bills \(m.f(month.bills)), budget \(m.f(month.budget)), buys saved up for \(m.f(month.buys)), "
            + "studio cheques \(m.f(month.cheques)), \(rest) of \(m.f(month.income)) coming in"
        VStack(alignment: .leading, spacing: 10) {
            MacPlanHead(title: "Your month") {
                Text("\(m.num(month.income)) coming in").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            MacAheadSliceBar(slices: [
                MacAheadSlice(id: "bills", value: month.bills, fill: AnyShapeStyle(MacAheadInk.billSlice)),
                MacAheadSlice(id: "budget", value: month.budget, fill: AnyShapeStyle(MacAheadInk.budgetSlice)),
                MacAheadSlice(id: "buys", value: month.buys, fill: AnyShapeStyle(Color(hex: 0xF3C86B))),
                MacAheadSlice(id: "cheques", value: month.cheques, fill: AnyShapeStyle(Color(hex: 0x8FE3F0))),
                MacAheadSlice(id: "left", value: max(0, month.left), fill: AnyShapeStyle(MacAheadInk.left)),
            ], height: 16)
            FlowRow(spacing: 14) {
                key("Bills \(m.num(month.bills))", AnyShapeStyle(MacAheadInk.billSlice))
                key("Budget \(m.num(month.budget))", AnyShapeStyle(MacAheadInk.budgetSlice))
                key("Buys \(m.num(month.buys))", AnyShapeStyle(Color(hex: 0xF3C86B)))
                if month.cheques >= 0.5 { key("Studio \(m.num(month.cheques))", AnyShapeStyle(Color(hex: 0x8FE3F0))) }
                key(leftText, AnyShapeStyle(MacAheadInk.left), color: over ? Tok.hot : Tok.sub)
                Button { router.open(.item(.planned, who: nil, id: nil)) } label: {
                    Text("Plan a buy").font(.geist(12, .medium)).foregroundStyle(Tok.cap)
                }
                .buttonStyle(.plain)
                .help("A big buy you both vote on, with what to set aside each month")
                .accessibilityHint("Opens a new planned buy")
            }
        }
        .macPlanCard()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(aria)
    }

    private func key(_ text: String, _ swatch: AnyShapeStyle, color: Color = Tok.sub) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3, style: .circular).fill(swatch).frame(width: 9, height: 9)
            Text(text).font(.geist(11)).foregroundStyle(color).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Headings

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
        .macPlanHover()
        .help(hint)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isButton)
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
        .macPlanHover()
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
        .macPlanHover()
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
