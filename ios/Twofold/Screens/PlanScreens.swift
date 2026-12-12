import SwiftUI

// MARK: Plan ahead (tab)

/// Plan ahead (Duo5HomePlan): the ways in to Bills & subscriptions and Debt & cards, "For you
/// two" (goals and trips as picture cards: Add money / Log spending on each), the next 30 days
/// with the cushion dashed, and planned buys with each vote coloured.
/// Open Duo: the right half beside the still scene, no title, scrolling on its own. Folded: the
/// same column under the page title.
@MainActor
struct PlanAheadView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset

    var body: some View {
        if halfPane {
            // The board's pane: 18 top, 16 left, 8 right (the rail strip is beside it), 24 bottom.
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let L = store.ledger() { content(L) }
                }
                .padding(.leading, 16).padding(.trailing, 8)
                .padding(.top, 18).padding(.bottom, 24 + barInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .pageBackground()
            .foregroundStyle(Tok.text)
            .toolbar(.hidden, for: .navigationBar)
        } else {
            Page(title: "Plan ahead", route: nil) {
                if let L = store.ledger() { content(L) }
            }
        }
    }

    @ViewBuilder private func content(_ L: Ledger) -> some View {
        waysIn(L).rise(0)
        forYouTwo(L).rise(1)
        PlanForecastCard(L: L).rise(2)
        plannedCard(L).rise(3)
    }

    // MARK: Ways in

    private func waysIn(_ L: Ledger) -> some View {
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
            wayIn(icon: "📅", title: "Bills & subscriptions", sub: billsSub) { router.open(.bills) }
            wayIn(icon: "💳", title: "Debt & cards", sub: debtSub) { router.open(.debt) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A ".card" link: 16 × 18 padding, radius 34, emoji 20, title 16/600, line 13 grey.
    private func wayIn(icon: String, title: String, sub: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 0) {
                Text(icon).font(.system(size: 20)).frame(height: 26).accessibilityHidden(true)
                Text(title).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 2)
            .glassCard(padding: 16, radius: 34)
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(.press)
        .accessibilityHint("Opens \(title)")
    }

    // MARK: For you two

    private func forYouTwo(_ L: Ledger) -> some View {
        let items: [PlanPictureItem] = L.goals.map { PlanPictureItem.goal($0) } + L.trips.map { PlanPictureItem.trip($0) }
        return VStack(alignment: .leading, spacing: 14) {
            Text("For you two").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4).padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Not on the board: adding sits over the row's end, so it takes no room.
                .overlay(alignment: .trailing) { addPictureMenu.padding(.top, 4) }
            if items.isEmpty {
                EmptyState(icon: "🎯", title: "Nothing planned yet",
                           text: "Add a goal you’re saving towards, or a trip or event with its own budget.",
                           action: (label: "New goal", run: { router.form = .pot(nil) }))
                    .glassCard(padding: 22, radius: 34)
            } else {
                pictureGrid(items, L)
            }
        }
    }

    private var addPictureMenu: some View {
        Menu {
            Button { router.form = .pot(nil) } label: { Label("New goal", systemImage: "target") }
            Button { router.form = .trip(nil) } label: { Label("New trip or event", systemImage: "airplane") }
        } label: {
            Text("Add").font(.geist(14)).foregroundStyle(Tok.cap)
                .padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Add a goal, trip or event")
    }

    /// Two columns, 12 apart. Plain stacks (not lazy) so each card keeps its Added state.
    private func pictureGrid(_ items: [PlanPictureItem], _ L: Ledger) -> some View {
        let starts: [Int] = Array(stride(from: 0, to: items.count, by: 2))
        return VStack(spacing: 12) {
            ForEach(starts, id: \.self) { k in
                HStack(alignment: .top, spacing: 12) {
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

    // MARK: Planned buys

    private func plannedCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Planned buys · you both vote").font(.geist(16)).foregroundStyle(Tok.sub2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .trailing) {
                    Button { router.form = .planned(nil) } label: {
                        Text("Add").font(.geist(14)).foregroundStyle(Tok.cap)
                            .padding(.leading, 8).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("Add a planned buy")
                }
            ForEach(L.planned) { p in PlanBuyRow(item: p, ledger: L) }
            if L.planned.isEmpty {
                PlanSoftNote("No planned purchases yet. Big buys wait until you’ve both said yes.").padding(.top, 4)
            }
        }
        .glassCard(padding: 22, radius: 34)
    }
}

// MARK: Colours from the board

/// The board's values that have no shared token (Night first, Paper second).
private enum PlanInk {
    /// Picture card: the line under the name (--k33) and the name's shadow (--k32).
    static let coverSub = Color.dyn(0xE6F0EB, 0x1E2A24)
    static let nameShadow = Color.dyn(0x000000, 0x16201B, night: 0.5, paper: 0.14)
    static let coverBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.156)
    /// The ".gg" pill on a picture card.
    static let pillText = Color.dyn(0xF4FFF9, 0x16201B)
    static let pillTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.11, paper: 0.96)
    static let pillBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.72)
    static let pillBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.16)
    static let pillHighlight = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1)
    /// Paper only: the mint lift inside the bottom of the pill and its soft drop shadow.
    static let pillLift = Color.dyn(0x3CAA8C, 0x3CAA8C, night: 0, paper: 0.3)
    static let pillShadow = Color.dyn(0x000000, 0x16201B, night: 0, paper: 0.2)
    /// The burst (".burst" / ".paper .burst"): the ring and the glow.
    static let burstRing = Color.dyn(0xE6FFF3, 0x3CBE96, night: 0.95, paper: 0.7)
    static let burstGlow = Color.dyn(0x96F0C8, 0x46C8A0, night: 0.85, paper: 0.55)
    /// Planned buys: the row line (--k34), both said yes (--k40), waiting (--k39).
    static let rowLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.084)
    static let yes = Color.dyn(0xADFFA6, 0x2B7428)
    static let waiting = Color.dyn(0xF3E56B, 0x7A5F00)
    /// The forecast's cushion line (the same in both looks).
    static let cushion = Color(hex: 0xF5A0A4, opacity: 0.6)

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

/// The cover: the gradient with the darkening at the bottom, the name (19/600) and its line
/// (12), with room under them for the pill laid over the card.
private struct PlanCover: View {
    var title: String
    var sub: String
    var fill: Gradient

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(title).font(.geist(19, .semibold)).foregroundStyle(Tok.text)
                .shadow(color: PlanInk.nameShadow, radius: 6, y: 2)
                .lineLimit(2).multilineTextAlignment(.center)
            Text(sub).font(.geist(12)).foregroundStyle(PlanInk.coverSub)
                .lineLimit(2).multilineTextAlignment(.center)
                .padding(.top, 4)
            // The pill: 12 above it, 40 tall.
            Color.clear.frame(height: 52)
        }
        .padding(.horizontal, 10).padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .frame(height: 214)
        .background {
            ZStack {
                LinearGradient(gradient: fill, startPoint: .top, endPoint: .bottom)
                LinearGradient(stops: [.init(color: Color.black.opacity(0), location: 0.3),
                                       .init(color: Color.black.opacity(0.45), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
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
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        ZStack(alignment: .bottom) {
            Button(action: onEdit) {
                PlanCover(title: title, sub: sub, fill: fill)
            }
            .buttonStyle(.press)
            .accessibilityLabel("\(title), \(sub)")
            .accessibilityHint(editHint)
            pill.padding(.bottom, 16)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(PlanInk.coverBorder, lineWidth: 1).allowsHitTesting(false))
    }
}

/// The ".gg" pill on a picture card (40 tall, 16 across, 14/600), with the burst behind it.
private struct PlanPill: View {
    var title: String
    var bursts: Int
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        Button(action: action) {
            Text(title).font(.geist(14, .semibold)).foregroundStyle(PlanInk.pillText)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background { PlanPillFill() }
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .background { if !reduce { PlanBurst(trigger: bursts) } }
        .animation(Motion.pick(reduce, Motion.quick), value: title)
        .sensoryFeedback(.success, trigger: bursts)
    }
}

private struct PlanPillFill: View {
    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [PlanInk.pillTop, PlanInk.pillBottom], startPoint: .top, endPoint: .bottom))
            .overlay {
                Capsule().fill(LinearGradient(stops: [.init(color: PlanInk.pillLift.opacity(0), location: 0.55),
                                                      .init(color: PlanInk.pillLift, location: 1)],
                                              startPoint: .top, endPoint: .bottom))
            }
            .overlay(Capsule().strokeBorder(PlanInk.pillBorder, lineWidth: 1))
            .overlay {
                Capsule().strokeBorder(LinearGradient(colors: [PlanInk.pillHighlight, .clear], startPoint: .top, endPoint: .center),
                                       lineWidth: 1)
            }
            .shadow(color: PlanInk.pillShadow, radius: 5, y: 6)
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

/// Cash in current and cash accounts over the next 30 days: the line, the cushion dashed and
/// the lowest point. "See what's coming" opens today's cash, the cash in 30 days and what's
/// coming in and out.
@MainActor
private struct PlanForecastCard: View {
    var L: Ledger
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var drawn = false
    @State private var showEvents = false

    var body: some View {
        let fc = L.forecast()
        let series = fc.series
        let cushion = L.cushion
        let minV = series.min() ?? 0
        let minIdx = series.firstIndex(of: minV) ?? 0
        let low = minV < cushion
        let noAccounts = L.accounts.isEmpty
        let lowest: String = "Lowest \(L.money.f(minV)) on \(shortDay(minIdx)). Your cushion is \(L.money.f(cushion))."
        let line: String = noAccounts ? "Add an account and your bills, and the next 30 days appear here."
            : (low ? lowest + " That’s below your cushion." : lowest)
        let a11y: String = "Cash forecast: lowest point \(L.money.f(minV)) on \(shortDay(minIdx)), "
            + (low ? "below" : "above") + " your \(L.money.f(cushion)) cushion"
        VStack(alignment: .leading, spacing: 0) {
            Text("Next 30 days").font(.geist(16)).foregroundStyle(Tok.sub2)
            chart(series, cushion: cushion)
                .frame(height: 96)
                .padding(.top, 10)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(a11y)
            Text(line).font(.geist(13)).foregroundStyle(low && !noAccounts ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if !noAccounts {
                if showEvents {
                    events(fc).padding(.top, 12).transition(.opacity)
                }
                // The board's card link (14, the caption green, 44 tall, centred).
                Button {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { showEvents.toggle() }
                } label: {
                    Text(showEvents ? "Hide what’s coming" : "See what’s coming")
                        .font(.geist(14)).foregroundStyle(Tok.cap)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.top, 6)
            }
        }
        .glassCard(padding: 22, radius: 34)
        .onAppear {
            guard !drawn else { return }
            withAnimation(reduce ? nil : .easeOut(duration: 1.0)) { drawn = true }
        }
    }

    /// As the board's 300 × 96 chart: the line between 20 and 78 down, the cushion on 78 when
    /// it's the lowest value.
    private func chart(_ series: [Double], cushion: Double) -> some View {
        let lo: Double = min(series.min() ?? 0, cushion)
        let hi: Double = max(series.max() ?? 0, cushion)
        return ZStack {
            PlanLevelLine(value: cushion, lo: lo, hi: hi)
                .stroke(PlanInk.cushion, style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
            PlanSeriesLine(values: series, lo: lo, hi: hi)
                .trim(from: 0, to: drawn || reduce ? 1 : 0)
                .stroke(Tok.accentGradient, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
    }

    @ViewBuilder
    private func events(_ fc: Ledger.Forecast) -> some View {
        let shown = Array(fc.events.prefix(6))
        let end = fc.series.last ?? fc.cash
        VStack(alignment: .leading, spacing: 0) {
            Text("Today \(L.money.f(fc.cash)) · in 30 days \(L.money.f(end))")
                .font(.geist(13)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 10)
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

    /// "Jan 2", as on the board.
    private func shortDay(_ offset: Int) -> String {
        let d = DateKit.cal.date(byAdding: .day, value: offset, to: L.today) ?? L.today
        return "\(DateKit.monthName(DateKit.ym(d), short: true)) \(DateKit.day(d))"
    }
}

/// Where a value sits on the chart: between 20/96 (the highest) and 78/96 (the lowest).
private enum PlanPlot {
    static func y(_ v: Double, lo: Double, hi: Double, height h: CGFloat) -> CGFloat {
        let top = h * 20 / 96
        let bottom = h * 78 / 96
        let span = hi - lo
        guard span > 0 else { return (top + bottom) / 2 }
        return top + CGFloat((hi - v) / span) * (bottom - top)
    }
}

/// The forecast line, left to right over the card.
private struct PlanSeriesLine: Shape {
    var values: [Double]
    var lo: Double
    var hi: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let n = max(values.count - 1, 1)
        for k in values.indices {
            let x = rect.width * CGFloat(k) / CGFloat(n)
            let pt = CGPoint(x: x, y: PlanPlot.y(values[k], lo: lo, hi: hi, height: rect.height))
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
        let y = PlanPlot.y(value, lo: lo, hi: hi, height: rect.height)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: y))
        p.addLine(to: CGPoint(x: rect.width, y: y))
        return p
    }
}

// MARK: Planned buy row

/// A planned purchase as the board's row: "name · cost" on the left, the vote on the right in
/// green (both said yes) or yellow (waiting). Tap the name to edit. Tap the vote to give or take
/// back your yes; once you've both said yes, to mark it bought (logs a Shopping expense and
/// takes it off). Touch and hold for both votes, Mark bought, Edit, and whether it fits.
@MainActor
private struct PlanBuyRow: View {
    var item: Planned
    var ledger: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @State private var confirmBuy = false

    var body: some View {
        let L = ledger
        let p = item
        let a = L.household.nameA
        let b = L.household.nameB
        let both = p.A && p.B
        let status: String = both ? "Both said yes"
            : p.A ? "Waiting on \(b)" : p.B ? "Waiting on \(a)" : "Waiting on you both"
        let me = store.me
        let mine: Bool = me == .a ? p.A : p.B
        let hint: String = both ? "Marks it bought" : (mine ? "Takes back your yes" : "Says yes from you")
        HStack(alignment: .center, spacing: 10) {
            Button { router.form = .planned(p) } label: {
                (Text(p.name).font(.geist(15)).foregroundStyle(Tok.text)
                    + Text(" · \(L.money.num(p.cost))").font(.geist(13)).foregroundStyle(Tok.sub))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("\(p.name), \(L.money.f(p.cost))")
            .accessibilityHint("Edits the planned purchase")
            Button {
                if both { confirmBuy = true } else if me != .joint { store.vote(p, who: me) }
            } label: {
                Text(status).font(.geist(13)).foregroundStyle(both ? PlanInk.yes : PlanInk.waiting)
                    .lineLimit(1)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(status)
            .accessibilityHint(hint)
        }
        .padding(.bottom, 1)
        .overlay(alignment: .bottom) { Rectangle().fill(PlanInk.rowLine).frame(height: 1) }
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
                Button { router.form = .planned(p) } label: { Label("Edit", systemImage: "pencil") }
            }
        }
        .confirmationDialog("Mark \(p.name) bought?", isPresented: $confirmBuy, titleVisibility: .visible) {
            Button("Mark bought") { store.buyPlanned(p, account: L.mainAccountId ?? "") }
        } message: {
            Text("Logs \(L.money.f(p.cost)) as a Shopping expense today and takes it off the plan.")
        }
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
