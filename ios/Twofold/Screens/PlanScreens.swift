import SwiftUI

// MARK: Plan ahead (tab)

/// The Plan ahead tab: ways in to Bills & subscriptions and Debt & cards, goals and trips as
/// picture cards, the 30-day cash forecast with the cushion, and planned buys with both votes.
/// Open Duo: the cards and pictures on the left half, the forecast and planned buys on the right.
@MainActor
struct PlanAheadView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        Page(title: "Plan ahead", route: nil) {
            addMenu
        } content: {
            if let L = store.ledger() {
                TwoUp {
                    entryCards(L).rise(0)
                    pictures(L).rise(1)
                } right: {
                    PlanForecastCard(L: L).rise(2)
                    plannedCard(L).rise(3)
                }
            }
        }
    }

    private var addMenu: some View {
        Menu {
            Button { router.form = .pot(nil) } label: { Label("New goal", systemImage: "target") }
            Button { router.form = .trip(nil) } label: { Label("New trip or event", systemImage: "airplane") }
            Button { router.form = .planned(nil) } label: { Label("Planned buy", systemImage: "cart") }
            Button { router.form = .bill(nil) } label: { Label("New bill", systemImage: "calendar") }
        } label: {
            Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(Tok.text)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Tok.glassGradient).overlay(Circle().strokeBorder(Tok.stroke, lineWidth: 1)))
                .contentShape(Circle())
        }
        .accessibilityLabel("Add a goal, trip, planned buy or bill")
    }

    // MARK: Ways in

    private func entryCards(_ L: Ledger) -> some View {
        let unpaid = L.unpaidBills
        let week: Double = unpaid.filter { L.daysUntil($0.due) <= 7 }.reduce(0.0) { $0 + $1.bill.amt }
        let billsSub: String
        if L.bills.isEmpty {
            billsSub = "Add your monthly bills · calendar"
        } else if unpaid.isEmpty {
            billsSub = "All paid this month · calendar"
        } else if week > 0 {
            billsSub = "\(L.money.f(week)) due this week · calendar"
        } else {
            billsSub = "\(L.money.f(L.unpaidTotal)) still due · calendar"
        }
        let free: String = L.debtFreeLabel
        let debtSub: String = L.allDebts.isEmpty || free == "Not at this rate"
            ? "Loans, card plans, debt-free date" : "Debt-free by \(free)"
        return HStack(alignment: .top, spacing: 12) {
            entry(icon: "📅", title: "Bills & subscriptions", sub: billsSub) { router.open(.bills) }
            entry(icon: "💳", title: "Debt & cards", sub: debtSub) { router.open(.debt) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func entry(icon: String, title: String, sub: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 0) {
                Text(icon).font(.system(size: 20)).accessibilityHidden(true)
                Text(title).font(.geist(16, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                    .multilineTextAlignment(.leading)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassCard(padding: 16, radius: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityHint("Opens \(title)")
    }

    // MARK: Goals and trips

    private func pictures(_ L: Ledger) -> some View {
        let columns: [GridItem] = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("For you two").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                link("New goal") { router.form = .pot(nil) }
                link("New trip") { router.form = .trip(nil) }
            }
            .padding(.horizontal, 4)
            if L.goals.isEmpty && L.trips.isEmpty {
                EmptyState(icon: "🎯", title: "Nothing planned yet",
                           text: "Add a goal you’re saving towards, or a trip or event with its own budget.",
                           action: (label: "New goal", run: { router.form = .pot(nil) }))
                    .glassCard()
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(L.goals) { g in PlanGoalCard(goal: g, ledger: L) }
                    ForEach(L.trips) { t in PlanTripCard(trip: t, ledger: L) }
                }
                if L.trips.isEmpty {
                    PlanSoftNote("No trips or events planned.").padding(.horizontal, 4)
                }
            }
        }
    }

    private func link(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                .padding(.horizontal, 6).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }

    // MARK: Planned buys

    private func plannedCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Planned buys · you both vote", action: (label: "Add", run: { router.form = .planned(nil) }))
            Text("Big buys wait until you’ve both said yes.").font(.geist(13)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)
            ForEach(Array(L.planned.enumerated()), id: \.element.id) { k, p in
                PlanBuyRow(item: p, ledger: L, first: k == 0)
            }
            if L.planned.isEmpty { PlanSoftNote("No planned purchases yet.") }
        }
        .glassCard()
    }
}

// MARK: Picture cards

/// A gradient cover (from the name, so each card keeps its colours), fading into the page at
/// the bottom where the name, a line and the progress sit, with room for a pill under them.
private struct PlanCover: View {
    var key: String
    var tag: String?
    var title: String
    var sub: String
    var ratio: Double
    var hot = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(title).font(.geist(19, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(2).multilineTextAlignment(.center)
            Text(sub).font(.geist(12)).foregroundStyle(Tok.sub2)
                .lineLimit(2).multilineTextAlignment(.center).padding(.top, 4)
            GlowBar(ratio: ratio, hot: hot, height: 4).frame(maxWidth: 120).padding(.top, 10)
            // Room for the pill laid over the bottom of the card.
            Color.clear.frame(height: 60)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 214)
        .background {
            ZStack {
                LinearGradient(colors: [Tok.pastel(key), Tok.pastel(key + " ·"), Tok.bg],
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(stops: [.init(color: Tok.bg.opacity(0), location: 0.3), .init(color: Tok.bg.opacity(0.8), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .overlay(alignment: .topLeading) {
            if let tag, !tag.isEmpty { Tag(tag).padding(12) }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Tok.cardBorder, lineWidth: 1))
        .contentShape(shape)
    }
}

/// The outline pill on a picture card, with the burst ring when tapped.
private struct PlanPill: View {
    var title: String
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var bursts = 0
    @State private var burstOn = false

    var body: some View {
        Button {
            bursts += 1
            burstOn = false
            if !reduce { withAnimation(.easeOut(duration: 0.7)) { burstOn = true } }
            action()
        } label: {
            Text(title)
        }
        .buttonStyle(GlowStyle(kind: .outline, compact: true))
        .overlay {
            if !reduce {
                Capsule().stroke(Tok.glow, lineWidth: 2)
                    .scaleEffect(burstOn ? 1.3 : 1)
                    .opacity(bursts == 0 || burstOn ? 0 : 0.9)
                    .allowsHitTesting(false)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: bursts)
    }
}

/// A goal (a savings pot): tap to edit; the pill opens the keypad to move money in (its
/// monthly amount filled in when it has one).
@MainActor
private struct PlanGoalCard: View {
    var goal: Goal
    var ledger: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let L = ledger
        let g = goal
        let saved = L.saved(g)
        let ratio: Double = g.target > 0 ? saved / g.target : 0
        let pct = Int((min(1, ratio) * 100).rounded())
        let rem = max(0, g.target - saved)
        let n = g.monthly > 0 ? Int((rem / g.monthly).rounded(.up)) : 0
        let status: String = rem <= 0 ? "Reached" : (n > 0 ? "By \(DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true))" : "Paused")
        let sub: String = (g.auto ?? false) && g.monthly > 0
            ? "\(pct)% · auto-saves \(L.money.num(g.monthly))"
            : "\(L.money.f(saved)) of \(L.money.num(g.target))"
        let addTitle: String = g.monthly > 0 ? "Add \(L.money.num(g.monthly))" : "Add money"
        ZStack(alignment: .bottom) {
            Button { router.form = .pot(g) } label: {
                PlanCover(key: g.name, tag: status, title: g.name, sub: sub, ratio: ratio)
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the goal")
            PlanPill(title: addTitle) { deposit(L) }
                .accessibilityLabel("\(addTitle) to \(g.name)")
                .accessibilityHint("Opens the keypad to move money into this goal")
                .padding(.bottom, 14)
        }
    }

    /// As Savings › Deposit: a move into the pot's account, tagged with the pot.
    private func deposit(_ L: Ledger) {
        let g = goal
        let go = {
            router.add(store, L) { d in
                d.type = .transfer
                d.to = g.acct
                d.pot = g.id
                d.potDir = .into
                d.name = "Deposit · \(g.name)"
                if g.monthly > 0 { d.amt = EntryDraft.keypadAmount(g.monthly) }
            }
        }
        if reduce {
            go()
        } else {
            // Let the burst show before the keypad covers the screen.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 280_000_000)
                go()
            }
        }
    }
}

/// A trip or event with its own budget: tap to edit; the pill logs spending on it.
@MainActor
private struct PlanTripCard: View {
    var trip: Trip
    var ledger: Ledger
    @Environment(Router.self) private var router

    var body: some View {
        let L = ledger
        let t = trip
        let left = t.budget - t.spent
        let leftText: String = left < 0 ? "\(L.money.f(-left)) over" : "\(L.money.f(left)) to go"
        let sub: String = "\(L.money.f(t.spent)) of \(L.money.num(t.budget)) · \(leftText)"
        ZStack(alignment: .bottom) {
            Button { router.form = .trip(t) } label: {
                PlanCover(key: t.name, tag: t.when, title: t.name, sub: sub,
                          ratio: t.spent / max(t.budget, 1), hot: left < 0)
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the trip")
            PlanPill(title: "Log spending") { router.form = .tripSpend(t) }
                .accessibilityLabel("Log spending on \(t.name)")
                .padding(.bottom, 14)
        }
    }
}

// MARK: Forecast

/// Cash in current and cash accounts over the next 30 days: the line, the cushion dashed, the
/// lowest point, and what's coming in and out.
@MainActor
private struct PlanForecastCard: View {
    var L: Ledger
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drawn = false

    var body: some View {
        let fc = L.forecast()
        let series = fc.series
        let cushion = L.cushion
        let minV = series.min() ?? 0
        let minIdx = series.firstIndex(of: minV) ?? 0
        let low = minV < cushion
        let end = series.last ?? 0
        let noAccounts = L.accounts.isEmpty
        let lowest: String = "Lowest \(L.money.f(minV)) on \(dayLabel(minIdx)). Your cushion is \(L.money.f(cushion))."
        let headline: String = noAccounts ? "Add an account and your bills, and the next 30 days appear here."
            : (low ? "Dips to \(L.money.f(minV)) around \(dayLabel(minIdx)), below your \(L.money.f(cushion)) cushion."
               : "Stays above your \(L.money.f(cushion)) cushion all month.")
        let a11y: String = "Cash forecast: lowest point \(L.money.f(minV)) on \(dayLabel(minIdx)), "
            + (low ? "below" : "above") + " your \(L.money.f(cushion)) cushion"
        return VStack(alignment: .leading, spacing: 0) {
            Text("Next 30 days").font(.geist(16)).foregroundStyle(Tok.sub2)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BigAmount(currency: L.money.currency, value: L.money.num(end), size: 28,
                          color: low && !noAccounts ? Tok.hot : Tok.text)
                Text("cash in 30 days").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .padding(.top, 4)
            chart(series, cushion: cushion, minIdx: minIdx, low: low)
                .frame(height: 96)
                .padding(.top, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(a11y)
            HStack {
                Text("Today · \(L.money.f(fc.cash))")
                Spacer(minLength: 8)
                Text(dayLabel(30))
            }
            .font(.geist(11)).foregroundStyle(Tok.sub).padding(.top, 6)
            Text(noAccounts ? headline : lowest + " " + headline)
                .font(.geist(13)).foregroundStyle(low && !noAccounts ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            events(fc.events).padding(.top, 14)
        }
        .glassCard()
        .onAppear {
            guard !drawn else { return }
            withAnimation(reduce ? nil : .easeOut(duration: 1.0)) { drawn = true }
        }
    }

    private func chart(_ series: [Double], cushion: Double, minIdx: Int, low: Bool) -> some View {
        let lo0: Double = min(series.min() ?? 0, cushion)
        let hi0: Double = max(series.max() ?? 0, cushion)
        let pad: Double = max((hi0 - lo0) * 0.12, 1)
        let lo = lo0 - pad
        let hi = hi0 + pad
        return ZStack {
            PlanLevelLine(value: cushion, lo: lo, hi: hi)
                .stroke(Tok.hot.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
            PlanSeriesLine(values: series, lo: lo, hi: hi)
                .trim(from: 0, to: drawn || reduce ? 1 : 0)
                .stroke(Tok.accentGradient, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            GeometryReader { g in
                let p = PlanSeriesLine.point(minIdx, of: series, lo: lo, hi: hi, in: g.size)
                Circle().fill(low ? Tok.hot : Tok.cap).frame(width: 8, height: 8)
                    .position(x: p.x, y: p.y)
                    .opacity(drawn || reduce ? 1 : 0)
            }
        }
    }

    @ViewBuilder
    private func events(_ list: [ForecastEvent]) -> some View {
        let shown = Array(list.prefix(6))
        VStack(alignment: .leading, spacing: 0) {
            Cap("Coming in and out").padding(.bottom, 4)
            ForEach(Array(shown.enumerated()), id: \.element.id) { k, e in
                ListRow(title: e.name, sub: DateKit.dayLabel(DateKit.iso(e.date)), first: k == 0) {
                    DateTile(day: DateKit.day(e.date), month: DateKit.monthName(DateKit.ym(e.date), short: true))
                } trailing: {
                    AmountText(text: (e.amt > 0 ? "+" : "") + L.money.f(e.amt), color: e.amt > 0 ? Tok.cap : Tok.text)
                }
            }
            if shown.isEmpty { PlanSoftNote("Nothing scheduled in the next 30 days.") }
        }
    }

    private func dayLabel(_ offset: Int) -> String {
        DateKit.dayLabel(DateKit.iso(DateKit.cal.date(byAdding: .day, value: offset, to: L.today) ?? L.today))
    }
}

/// The forecast line, left to right over the card.
private struct PlanSeriesLine: Shape {
    var values: [Double]
    var lo: Double
    var hi: Double

    static func point(_ k: Int, of values: [Double], lo: Double, hi: Double, in size: CGSize) -> CGPoint {
        let n = max(values.count - 1, 1)
        let v = k < values.count ? values[k] : 0
        let span = max(hi - lo, 1)
        let x = size.width * CGFloat(k) / CGFloat(n)
        let y = size.height - CGFloat((v - lo) / span) * size.height
        return CGPoint(x: x, y: y)
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        for k in values.indices {
            let pt = PlanSeriesLine.point(k, of: values, lo: lo, hi: hi, in: rect.size)
            if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

/// A level across the chart (the cushion).
private struct PlanLevelLine: Shape {
    var value: Double
    var lo: Double
    var hi: Double

    func path(in rect: CGRect) -> Path {
        let span = max(hi - lo, 1)
        let y = rect.height - CGFloat((value - lo) / span) * rect.height
        var p = Path()
        p.move(to: CGPoint(x: 0, y: y))
        p.addLine(to: CGPoint(x: rect.width, y: y))
        return p
    }
}

// MARK: Planned buy row

/// A planned purchase: what it costs, whether it fits, each partner's yes, and Mark bought
/// once you've both agreed (logs a Shopping expense and takes it off).
@MainActor
private struct PlanBuyRow: View {
    var item: Planned
    var ledger: Ledger
    var first: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let L = ledger
        let p = item
        let a = L.household.nameA
        let b = L.household.nameB
        let status: String = p.A && p.B ? "Both said yes"
            : p.A ? "Waiting on \(b)" : p.B ? "Waiting on \(a)" : "Waiting on you both"
        VStack(alignment: .leading, spacing: 8) {
            Button { router.form = .planned(p) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(2)
                        Text(L.verdict(p)).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    AmountText(text: L.money.f(p.cost))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the planned purchase")
            FlowRow(spacing: 8) {
                vote(a, on: p.A) { store.vote(p, who: .a) }
                vote(b, on: p.B) { store.vote(p, who: .b) }
                if p.A && p.B {
                    GlowButton("Mark bought", kind: .primary, compact: true) {
                        store.buyPlanned(p, account: L.mainAccountId ?? "")
                    }
                    .accessibilityHint("Logs it as a Shopping expense and takes it off the plan")
                } else {
                    Tag(status).padding(.vertical, 10)
                }
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { Hairline() } }
    }

    private func vote(_ name: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Chip((on ? "✓ " : "") + name, on: on, compact: true, action: action)
            .accessibilityLabel("\(name) is in")
    }
}

// MARK: Debt & cards

/// Plan ahead › Debt & cards: the debt-free date with avalanche / snowball and the extra each
/// month, the payoff order, loans (hold to pay, See schedule) and credit cards with their
/// installment plans and payments (full, minimum or another amount on the keypad). With four
/// or more cards each folds. Open Duo: the list on the left, the picked loan or plan on the
/// right; folded, a loan or plan opens its own page.
@MainActor
struct DebtView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The loan or plan beside the list (open Duo).
    @State private var picked: String?
    @State private var openCards: Set<String> = []

    var body: some View {
        Page(title: "Debt & cards", cap: "Plan ahead", route: .debt) {
            addMenu
        } content: {
            if let L = store.ledger() {
                if router.isWide {
                    HStack(alignment: .top, spacing: 32) {
                        list(L).frame(maxWidth: .infinity, alignment: .topLeading)
                        detail(L).frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    list(L)
                }
            }
        }
    }

    private var addMenu: some View {
        Menu {
            Button { router.form = .debt(nil) } label: { Label("Loan", systemImage: "building.columns") }
            Button { router.form = .newCard } label: { Label("Credit card", systemImage: "creditcard") }
            Button { router.form = .cardPlan(nil, nil) } label: { Label("Installment plan", systemImage: "calendar.badge.plus") }
        } label: {
            Image(systemName: "plus").font(.system(size: 16, weight: .semibold)).foregroundStyle(Tok.text)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Tok.glassGradient).overlay(Circle().strokeBorder(Tok.stroke, lineWidth: 1)))
                .contentShape(Circle())
        }
        .accessibilityLabel("Add a loan, card or installment plan")
    }

    /// The loan or plan shown beside the list: the one picked, else the first.
    private func shownId(_ L: Ledger) -> String? {
        if let p = picked, L.debts.contains(where: { $0.id == p }) { return p }
        return (L.loans.first ?? L.plans.first)?.id
    }

    /// Open Duo: show it beside the list. Folded: its own page.
    private func show(_ id: String) {
        if router.isWide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { picked = id }
        } else {
            router.open(.loan(id))
        }
    }

    private func isShown(_ id: String, _ L: Ledger) -> Bool { router.isWide && shownId(L) == id }

    @ViewBuilder
    private func detail(_ L: Ledger) -> some View {
        if let id = shownId(L) {
            LoanDetailView(id: id, embedded: true).id(id)
        } else {
            EmptyState(icon: "creditcard", title: "No loans or plans yet",
                       text: "Add a loan or a card installment plan, and its schedule and payments show here.",
                       action: (label: "Add loan", run: { router.form = .debt(nil) }))
                .glassCard()
                .rise(0)
        }
    }

    private func list(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let plan = L.debtPlan()
        return VStack(alignment: .leading, spacing: 14) {
            summaryCard(L, debts: debts, plan: plan).rise(0)
            if !debts.isEmpty { payoffOrder(L, debts: debts, plan: plan).rise(1) }
            loansCard(L).rise(2)
            cardsCard(L).rise(3)
        }
    }

    // MARK: Debt-free date

    private func summaryCard(_ L: Ledger, debts: [DebtLine], plan: DebtPlan) -> some View {
        let owed: Double = debts.reduce(0.0) { $0 + $1.balance }
        let stuck = !debts.isEmpty && plan.months >= 720
        let interest: String = stuck ? "—" : L.money.f(debts.isEmpty ? 0 : plan.interest)
        let count: String = "\(debts.count) debt" + (debts.count == 1 ? "" : "s")
        let line: String = debts.isEmpty ? "Nothing owed. Enjoy it."
            : stuck ? "The payments don’t cover the interest — add a bit more each month."
            : "\(L.money.f(plan.interest)) interest left to pay · \(L.money.f(owed)) left across \(count)"
        let avalanche = L.strategy != "snowball"
        return VStack(alignment: .leading, spacing: 0) {
            Text(debts.isEmpty ? "No debt" : "Debt-free by").font(.geist(15)).foregroundStyle(Tok.sub2)
            Text(L.debtFreeLabel).font(.geist(36, .semibold)).tracking(em: -0.02, size: 36)
                .foregroundStyle(stuck ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5).padding(.top, 2)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: L.extraPayment)
            Text(line).font(.geist(13)).foregroundStyle(stuck ? Tok.hot : Tok.sub).padding(.top, 2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 8) {
                stat("Owed today", L.money.f(owed))
                stat("Monthly payments", L.money.f(L.debtMonthly))
                stat("Interest to go", interest)
            }
            .padding(.top, 14)
            HStack(spacing: 8) {
                Chip("Avalanche", on: avalanche, compact: true) { store.setStrategy("avalanche") }
                Chip("Snowball", on: !avalanche, compact: true) { store.setStrategy("snowball") }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Payoff order")
            Text(avalanche ? "Highest interest first. Saves the most." : "Smallest balance first. Quick wins.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
            extraStepper(L).padding(.top, 14)
        }
        .glassCard()
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func extraStepper(_ L: Ledger) -> some View {
        let extra = L.extraPayment
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Extra each month").font(.geist(15)).foregroundStyle(Tok.text)
                Text("On top of the installments and minimums").font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: "Pay 250 less", size: 44) { store.setExtra(extra - 250) }
                .disabled(extra <= 0)
                .opacity(extra <= 0 ? 0.42 : 1)
            Text(L.money.f(extra)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                .monospacedDigit().lineLimit(1).fixedSize()
                .frame(minWidth: 76)
                .contentTransition(.numericText())
                .accessibilityLabel("Extra each month, \(L.money.f(extra))")
            RoundButton(icon: "plus", label: "Pay 250 more", size: 44) { store.setExtra(extra + 250) }
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Hairline() }
    }

    // MARK: Payoff order

    private func payoffOrder(_ L: Ledger, debts: [DebtLine], plan: DebtPlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Payoff order").padding(.bottom, 4)
            ForEach(Array(plan.order.enumerated()), id: \.element) { k, id in
                if let x = debts.first(where: { $0.id == id }) {
                    orderRow(k, x, plan, L)
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func orderRow(_ k: Int, _ x: DebtLine, _ plan: DebtPlan, _ L: Ledger) -> some View {
        let clear: String = plan.done[x.id].map { (m: Int) -> String in
            "Clear by \(DateKit.monthLabel(DateKit.addMonths(L.calendarYm, m), short: true))"
        } ?? "Not cleared at this rate"
        let tile = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { openDebt(x.id, L) } label: {
            ListRow(title: x.name, sub: clear, first: k == 0, selected: isShown(x.id, L)) {
                Text("\(k + 1)").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .frame(width: 36, height: 36)
                    .background(tile.fill(Tok.glassGradient).overlay(tile.strokeBorder(Tok.stroke, lineWidth: 1)))
            } trailing: {
                AmountText(text: L.money.f(x.balance))
            }
        }
        .buttonStyle(.press)
    }

    /// A loan (or card installment plan) opens its detail; a card its account form.
    private func openDebt(_ id: String, _ L: Ledger) {
        if L.debts.contains(where: { $0.id == id }) { show(id) }
        else if let card = L.accounts.first(where: { $0.id == id }) { router.form = .account(card) }
    }

    // MARK: Loans

    private func loansCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Loans", action: (label: "Add loan", run: { router.form = .debt(nil) }))
            // Card installment plans show under their card, not here.
            ForEach(Array(L.loans.enumerated()), id: \.element.id) { k, d in
                loanRow(d, L, first: k == 0)
            }
            if L.loans.isEmpty {
                PlanSoftNote("No loans yet. Add one with its rate, term and first payment date for a full schedule.")
            }
        }
        .glassCard(padding: 18)
    }

    private func loanEmoji(_ d: Debt) -> String {
        switch d.kind ?? "" {
        case "car": return "🚗"
        case "mortgage": return "🏠"
        case "student": return "🎓"
        case "personal": return "🧾"
        default: return "💰"
        }
    }

    private func loanRow(_ d: Debt, _ L: Ledger, first: Bool) -> some View {
        let st = L.loanState(d)
        let done = st.balance <= 0.005
        let metaParts: [String?] = [d.lender, d.kindLabel]
        let meta: String = metaParts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let sub: String = done ? "\(meta) · paid off" : "\(meta) · \(L.money.f(st.installment)) / month · \(rateText(st))"
        return VStack(alignment: .leading, spacing: 8) {
            Button { show(d.id) } label: {
                ListRow(title: d.name, sub: sub, first: first, selected: isShown(d.id, L)) {
                    IconTile(icon: loanEmoji(d), tint: Tok.pastel(d.kind ?? d.name))
                } trailing: {
                    AmountText(text: L.money.f(st.balance))
                }
            }
            .buttonStyle(.press)
            .accessibilityHint("Shows the schedule and payments")
            GlowBar(ratio: st.progress, height: 4)
            Text(loanProgressText(st)).font(.geist(12)).foregroundStyle(Tok.sub)
            if st.simple {
                Button { router.form = .debt(d) } label: {
                    Text("Add the loan details for a full schedule").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
            if !done, let next = st.nextDue {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Next \(DateKit.dateLabel(next))").font(.geist(14, .medium)).foregroundStyle(Tok.text)
                        Text(L.dueStatus(next)).font(.geist(12))
                            .foregroundStyle(L.daysUntil(next) < 0 ? Tok.hot : Tok.sub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    LoanHoldPay(loan: d, ledger: L)
                }
            }
            Button { show(d.id) } label: {
                Text("See schedule").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("See \(d.name) schedule")
        }
        .padding(.bottom, 6)
    }

    // MARK: Credit cards

    private func cardsCard(_ L: Ledger) -> some View {
        let cards = L.cards
        let many = cards.count >= 4
        let planCount = cards.reduce(0) { $0 + L.plansOnCard($1.id).count }
        let monthly: Double = L.plans.reduce(0.0) { (sum: Double, p: Debt) -> Double in
            let ps = L.planState(p)
            return ps.done ? sum : sum + ps.st.installment
        }
        let cardWord: String = cards.count == 1 ? "card" : "cards"
        let planWord: String = planCount == 1 ? "installment plan" : "installment plans"
        var title: String = cards.isEmpty ? "Credit cards" : "\(cards.count) \(cardWord) · \(planCount) \(planWord)"
        if monthly > 0.005 { title += " · \(L.money.f(monthly)) a month" }
        let header = title
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: header, action: (label: "Add card", run: { router.form = .newCard }))
            ForEach(Array(cards.enumerated()), id: \.element.id) { k, a in
                if many {
                    cardGroup(a, L, first: k == 0)
                } else {
                    cardPanel(a, L, first: k == 0, grouped: false)
                }
            }
            if cards.isEmpty { PlanSoftNote("No credit cards yet.") }
        }
        .glassCard(padding: 18)
    }

    /// Four or more cards: each folds to one line (name, plans, owed); open it for the rest.
    private func cardGroup(_ a: Account, _ L: Ledger, first: Bool) -> some View {
        let isOpen = openCards.contains(a.id)
        let cs = L.cardState(a)
        let n = L.plansOnCard(a.id).count
        let plansText: String = "\(n) plan" + (n == 1 ? "" : "s")
        let meta: String = cardMeta(a, cs)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.pick(reduce, Motion.quick)) { flip(a.id) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.sub)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                        Text(meta.isEmpty ? plansText : "\(meta) · \(plansText)").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    AmountText(text: L.money.f(cs.owed), color: cs.owed > 0.005 ? Tok.hot : Tok.text)
                }
                .frame(minHeight: 54)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityValue(Text(isOpen ? "Open" : "Folded"))
            .accessibilityHint(isOpen ? "Folds the card" : "Shows the card, its plans and Pay")
            if isOpen {
                cardPanel(a, L, first: true, grouped: true)
                    .padding(.leading, 22)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { if !first { Hairline() } }
    }

    private func flip(_ id: String) {
        guard openCards.contains(id) else {
            openCards.insert(id)
            return
        }
        openCards.remove(id)
    }

    /// A card: what's owed (its installment plans' remaining amount included), the limit used,
    /// the minimum, its plans and the payment buttons (`Loans.cardWithPlans`).
    private func cardPanel(_ a: Account, _ L: Ledger, first: Bool, grouped: Bool) -> some View {
        let cs = L.cardState(a)
        let plans = L.plansOnCard(a.id)
        let anyActive = plans.contains { !L.planState($0).done }
        let inPlans: String = "incl. \(L.money.f(cs.planRemaining)) in plans, still to be billed"
        let nothing: String = anyActive ? "Nothing on the card’s balance. The plans bill themselves each month." : "Nothing owed on this card."
        return VStack(alignment: .leading, spacing: 0) {
            if !grouped {
                Button { router.form = .account(a) } label: {
                    ListRow(title: a.name, sub: cardMeta(a, cs), first: first) {
                        IconTile(icon: "💳", tint: Tok.pastel(a.name))
                    } trailing: {
                        AmountText(text: L.money.f(cs.owed), color: cs.owed > 0.005 ? Tok.hot : Tok.text)
                    }
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits the card")
            }
            if cs.planRemaining > 0.005 {
                Text(inPlans).font(.geist(12)).foregroundStyle(Tok.sub)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            utilisation(cs, L)
            if cs.owedOnCard > 0 {
                minimumInfo(a, cs, L).padding(.top, 10)
            } else {
                PlanSoftNote(nothing).padding(.top, 4)
            }
            cardPlans(a, plans, L, grouped: grouped)
            if cs.owedOnCard > 0 { payButtons(a, cs, L).padding(.top, 8) }
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private func utilisation(_ cs: CardPlanState, _ L: Ledger) -> some View {
        if let limit = cs.limit, limit > 0 {
            let used = cs.utilisation ?? 0
            let warn = used > 0.3
            GlowBar(ratio: used, hot: warn, height: 4).padding(.top, 10)
            Text("\(Int((used * 100).rounded()))% of \(L.money.f(limit)) used").font(.geist(12))
                .foregroundStyle(warn ? Tok.hot : Tok.sub).padding(.top, 6)
        }
    }

    private func minimumInfo(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        let months = cs.minOnly.months
        let minOnly: String = cs.minOnly.never
            ? "Paying only the minimum: never paid off"
            : "Paying only the minimum: \(months) month" + (months == 1 ? "" : "s") + ", \(L.money.f(cs.minOnly.interest)) interest"
        return VStack(alignment: .leading, spacing: 4) {
            if let due = cs.nextDue {
                Text("Minimum \(L.money.f(cs.minDue)) due \(DateKit.dayLabel(due))").font(.geist(14, .medium)).foregroundStyle(Tok.text)
            } else {
                Button { router.form = .account(a) } label: {
                    Text("Minimum \(L.money.f(cs.minDue)) · Set the due day").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
            Text(minOnly).font(.geist(12)).foregroundStyle(cs.minOnly.never ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
            Text("Interest next month if you pay only the minimum: \(L.money.f(cs.interestIfMin))")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            if cs.billedThisCycle > 0.005 {
                Text("The minimum includes \(L.money.f(cs.billedThisCycle)) of plan installments, due in full.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The card's installment plans (each opens its own screen), "+ Installment plan" and, when
    /// the card is folded into a group, Edit card.
    private func cardPlans(_ a: Account, _ plans: [Debt], _ L: Ledger, grouped: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !plans.isEmpty {
                Cap("Installment plans").padding(.top, 12)
                ForEach(plans) { p in
                    PlanRowButton(plan: p, ledger: L, selected: isShown(p.id, L), onOpen: { id in show(id) })
                }
            }
            HStack(spacing: 16) {
                Button { router.form = .cardPlan(nil, a.id) } label: {
                    Text("+ Installment plan").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHint("Adds a purchase on \(a.name) split into monthly installments")
                if grouped {
                    Button { router.form = .account(a) } label: {
                        Text("Edit card").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("Edit \(a.name)")
                }
            }
            .padding(.top, plans.isEmpty ? 4 : 2)
        }
    }

    private func payButtons(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        FlowRow(spacing: 8) {
            GlowButton("Pay in full", kind: .primary, compact: true) { payCard(a, cs.owedOnCard, L) }
                .accessibilityLabel("Pay \(a.name) in full, \(L.money.f(cs.owedOnCard))")
            GlowButton("Minimum", compact: true) { payCard(a, cs.minDue, L) }
                .accessibilityLabel("Pay the minimum on \(a.name), \(L.money.f(cs.minDue))")
            GlowButton("Other amount", compact: true) { payCard(a, nil, L) }
                .accessibilityLabel("Pay another amount on \(a.name)")
        }
        .accessibilityElement(children: .contain)
    }

    private func cardMeta(_ a: Account, _ cs: CardPlanState) -> String {
        let parts: [String?] = [a.bank, a.last4.map { "•• \($0)" }, "\(pctText(cs.apr))% APR"]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Opens the entry keypad as a transfer from the main account to the card (the amount
    /// filled in for full and minimum, empty for another amount).
    private func payCard(_ a: Account, _ amount: Double?, _ L: Ledger) {
        let from = L.mainAccountId == a.id ? L.accounts.first(where: { $0.type != .card })?.id : L.mainAccountId
        router.add(store, L) { d in
            d.type = .transfer
            d.acct = from ?? ""
            d.to = a.id
            if let amount { d.amt = EntryDraft.keypadAmount(amount) }
            d.name = "\(a.name) payment"
        }
    }
}
