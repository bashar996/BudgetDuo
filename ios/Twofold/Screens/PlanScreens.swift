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

/// Plan ahead › Debt & cards, as on Duo5MoreDebt / Duo5MoreDebtMany: the debt-free date with
/// avalanche / snowball and the extra each month; the loans (each opens its own page) with
/// "See … schedule" showing the next installments inline (and Hold to pay the next one); the
/// cards with their installment plans and a Pay pill (Pay in full, Minimum or Other amount,
/// each opening the keypad; cards keep the keypad, loans use hold to pay). With four or more cards each card folds to one line. The cards flow
/// in two balanced columns on the open Duo (".cols"), one folded.
@MainActor
struct DebtView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Cards whose fold was flipped from the start (the first card starts open, the rest folded).
    @State private var flipped: Set<String> = []
    /// "See car loan schedule" open.
    @State private var schedOpen = false

    var body: some View {
        Page(title: "Debt & cards", cap: "Plan ahead", route: .debt) {
            addMenu
        } content: {
            if let L = store.ledger() {
                if L.loans.isEmpty && L.cards.isEmpty {
                    ColumnFlow { emptyCard.rise(0) }
                } else {
                    let debts = L.allDebts
                    let plan = L.debtPlan()
                    ColumnFlow {
                        heroCard(L, debts: debts, plan: plan).rise(0)
                        if !L.loans.isEmpty { loansCard(L).rise(1) }
                        if !L.cards.isEmpty { cardsCard(L).rise(2) }
                    }
                }
            }
        }
    }

    // MARK: Add

    @ViewBuilder
    private var addItems: some View {
        Button { router.form = .debt(nil) } label: { Label("Loan", systemImage: "building.columns") }
        Button { router.form = .newCard } label: { Label("Credit card", systemImage: "creditcard") }
        Button { router.form = .cardPlan(nil, nil) } label: { Label("Installment plan", systemImage: "calendar.badge.plus") }
    }

    /// Not on the board (its header has nothing on the right): a round glass "+" beside the
    /// title, the same size as the header, so the cards below don't move.
    private var addMenu: some View {
        Menu { addItems } label: {
            LineGlyph(name: "plus", size: 18, weight: 2.4)
                .foregroundStyle(Tok.ggText)
                .frame(width: 44, height: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Circle())
        }
        .accessibilityLabel("Add a loan, card or installment plan")
    }

    /// Duo5StatesEmpty: "No debts or cards" (padding 18, 26pt emoji, 17pt title, 14pt text,
    /// a 44pt glass pill).
    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("💳").font(.system(size: 26)).accessibilityHidden(true)
            Text("No debts or cards").font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
            Text("Add a loan or card plan to see payments and a debt-free date.")
                .font(.geist(14)).foregroundStyle(DebtInk.soft).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Menu { addItems } label: {
                Text("Add a loan or card").font(.geist(14, .semibold)).foregroundStyle(Tok.ggText)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background { GlowFill(kind: .glass) }
                    .contentShape(Capsule())
            }
            .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    // MARK: Debt-free date

    private func heroCard(_ L: Ledger, debts: [DebtLine], plan: DebtPlan) -> some View {
        let none = debts.isEmpty
        let stuck = !none && plan.months >= 720
        let avalanche = L.strategy != "snowball"
        let line: String = none ? "Nothing owed. Enjoy it."
            : stuck ? "The payments don’t cover the interest. Add a bit more each month."
            : "\(L.money.f(plan.interest)) interest left to pay · \(leftText(L, debts))"
        return VStack(alignment: .leading, spacing: 0) {
            Text(none ? "No debt" : "Debt-free by").font(.geist(15)).foregroundStyle(Tok.sub2)
            Text(L.debtFreeLabel).font(.geist(36, .semibold)).tracking(em: -0.02, size: 36)
                .foregroundStyle(stuck ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.top, 2)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: L.extraPayment)
                .animation(Motion.pick(reduce), value: L.strategy)
            Text(line).font(.geist(13)).foregroundStyle(stuck ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            HStack(spacing: 8) {
                Chip("Avalanche", on: avalanche, height: 38, fontSize: 14, hPad: 16) { store.setStrategy("avalanche") }
                Chip("Snowball", on: !avalanche, height: 38, fontSize: 14, hPad: 16) { store.setStrategy("snowball") }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Payoff order")
            Text(avalanche ? "Highest interest first. Saves the most." : "Smallest balance first. Quick wins.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .padding(.top, 8)
            if let order = orderText(L, debts: debts, plan: plan) {
                // Not on the board: which debt the extra goes to first (the old Payoff order card).
                Text(order).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)
            }
            extraStepper(L).padding(.top, 14)
        }
        .glassCard()
    }

    /// "AED 90,400 left across 3 debts", or with four or more cards "… across 2 loans and 4 cards".
    private func leftText(_ L: Ledger, _ debts: [DebtLine]) -> String {
        let owed: Double = debts.reduce(0.0) { $0 + $1.balance }
        let loanN = L.loans.filter { L.loanState($0).balance > 0.005 }.count
        let cardN = L.cards.filter { L.cardState($0).owed > 0.005 }.count
        let across: String
        if L.cards.count >= 4 {
            across = "\(loanN) loan" + (loanN == 1 ? "" : "s") + " and \(cardN) card" + (cardN == 1 ? "" : "s")
        } else {
            let n = max(1, loanN + cardN)
            across = "\(n) debt" + (n == 1 ? "" : "s")
        }
        return "\(L.money.f(owed)) left across \(across)"
    }

    /// "Car loan first, clear by Mar 2027. Then Phone, Personal loan."
    private func orderText(_ L: Ledger, debts: [DebtLine], plan: DebtPlan) -> String? {
        guard debts.count > 1, plan.months < 720 else { return nil }
        let names: [String] = plan.order.compactMap { id in debts.first(where: { $0.id == id })?.name }
        guard names.count > 1, let firstId = plan.order.first, let first = names.first else { return nil }
        let clear: String = plan.done[firstId].map { (m: Int) -> String in
            ", clear by " + DateKit.monthLabel(DateKit.addMonths(L.calendarYm, m), short: true)
        } ?? ""
        let rest = names.dropFirst().prefix(3)
        let more: String = names.count > 4 ? " and \(names.count - 4) more" : ""
        return "\(first) first\(clear). Then \(rest.joined(separator: ", "))\(more)."
    }

    /// "Extra each month" with the 40pt round − and + (250 a step) around the amount (16pt, 76 wide).
    private func extraStepper(_ L: Ledger) -> some View {
        let extra = L.extraPayment
        return HStack(spacing: 10) {
            Text("Extra each month").font(.geist(15)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: "Pay 250 less", size: 40) { store.setExtra(max(0, extra - 250)) }
            Text(L.money.f(extra)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).fixedSize()
                .frame(minWidth: 76)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: extra)
                .accessibilityLabel("Extra each month, \(L.money.f(extra))")
            RoundButton(icon: "plus", label: "Pay 250 more", size: 40) { store.setExtra(extra + 250) }
        }
        .frame(minHeight: 40)
    }

    // MARK: Loans

    /// ".card" 12 × 18: the Loans caption, a row per loan (tap for its page), then the
    /// "See … schedule" pill that shows the next installments of the first loan still owing.
    private func loansCard(_ L: Ledger) -> some View {
        let loans = L.loans
        let target: Debt? = loans.first { (d: Debt) -> Bool in
            let st = L.loanState(d)
            return st.balance > 0.005 && !st.schedule.isEmpty
        }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Loans").padding(.vertical, 4)
            ForEach(Array(loans.enumerated()), id: \.element.id) { k, d in
                loanRow(d, L, first: k == 0)
            }
            if let t = target {
                DebtPill(schedOpen ? "Hide schedule" : "See \(DebtText.lowerFirst(t.name)) schedule") {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { schedOpen.toggle() }
                }
                .accessibilityValue(Text(schedOpen ? "Open" : "Closed"))
                .padding(.top, 6).padding(.bottom, 4)
                if schedOpen {
                    scheduleRows(t, L)
                        .transition(.opacity)
                }
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private func loanRow(_ d: Debt, _ L: Ledger, first: Bool) -> some View {
        let st = L.loanState(d)
        return Button { router.open(.loan(d.id)) } label: {
            ListRow(title: d.name, sub: DebtText.loanLine(d, st, L), first: first) {
                IconTile(icon: DebtText.loanEmoji(d))
            } trailing: {
                Text(L.money.num(max(0, st.balance))).font(.geist(15)).foregroundStyle(Tok.text)
                    .lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(.press)
        .accessibilityHint("Opens the loan: schedule, payments, extra payment and settle early")
    }

    /// The next three installments still to pay ("Jan 5 · 1,970 principal · AED 2,210"), then
    /// Hold to pay the next one (not on the board: the loan installment's hold lives here).
    private func scheduleRows(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        let next: [ScheduleRow] = Array(st.schedule.filter { !$0.paid }.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(next) { r in
                ListRow(title: DebtText.monthDay(r.date), sub: "\(L.money.num(r.principal)) principal", trailing: {
                    Text(L.money.f(r.payment)).font(.geist(15)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                })
            }
            LoanHoldPay(loan: d, ledger: L, compact: false, full: true)
                .padding(.top, 6).padding(.bottom, 10)
        }
    }

    // MARK: Cards

    /// ".card" 12 × 18: "1 card · 2 installment plans" (with four or more cards also the
    /// plans' monthly total), then each card: few cards show the card row, its plans and
    /// the Pay pill; with four or more each card is a folding group row.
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
        var title: String = "\(cards.count) \(cardWord) · \(planCount) \(planWord)"
        if many && monthly > 0.005 { title += " · \(L.money.f(monthly)) a month" }
        let header = title
        return VStack(alignment: .leading, spacing: 0) {
            Cap(header).padding(.vertical, 4)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(cards.enumerated()), id: \.element.id) { k, a in
                if many {
                    cardGroup(a, L, index: k)
                } else {
                    cardPanel(a, L, first: k == 0)
                }
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private func isOpen(_ id: String, index: Int) -> Bool {
        (index == 0) != flipped.contains(id)
    }

    /// ".grp": the 14pt chevron (turns 90° open), the card (owner · name ··last4) in 15pt
    /// semibold over "3 plans", what's on it in the warm colour (500). Open: its plans and the
    /// Pay pill. Touch and hold for the payment choices, Edit card and Add an installment plan.
    private func cardGroup(_ a: Account, _ L: Ledger, index: Int) -> some View {
        let open = isOpen(a.id, index: index)
        let cs = L.cardState(a)
        let n = L.plansOnCard(a.id).count
        let plansText: String = "\(n) plan" + (n == 1 ? "" : "s")
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.pick(reduce, Motion.quick)) {
                    if flipped.contains(a.id) { flipped.remove(a.id) } else { flipped.insert(a.id) }
                }
            } label: {
                HStack(spacing: 12) {
                    LineGlyph(name: "chevron.right", size: 14, weight: 2.6)
                        .foregroundStyle(Tok.text)
                        .rotationEffect(.degrees(open ? 90 : 0))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(DebtText.cardTitle(a, L, owner: true)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                            .lineLimit(2)
                        Text(plansText).font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(L.money.f(cs.owedOnCard)).font(.geist(15, .medium))
                        .foregroundStyle(cs.owedOnCard > 0.005 ? Tok.hot : Tok.text)
                        .lineLimit(1).fixedSize()
                }
                .padding(.vertical, 7)
                .frame(minHeight: 50)
                .overlay(alignment: .top) { if index > 0 { Hairline() } }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text(open ? "Open" : "Folded"))
            .accessibilityHint(open ? "Folds the card" : "Shows its plans and Pay")
            .contextMenu { cardMenu(a, cs, L) }
            .accessibilityAction(named: "Edit card") { router.form = .account(a) }
            .modifier(DebtCardActions(owes: cs.owedOnCard > 0.005, minimum: { payCard(a, cs.minDue, L) },
                                      other: { payCard(a, nil, L) }, addPlan: { router.form = .cardPlan(nil, a.id) }))
            if open {
                cardBody(a, cs, L)
                    .transition(.opacity)
            }
        }
    }

    /// Few cards: the card row ("Card ··0937", "Statement due Dec 25 · limit 15,000", what's on
    /// it), its plans and the Pay pill. Tap the card row to edit the card.
    private func cardPanel(_ a: Account, _ L: Ledger, first: Bool) -> some View {
        let cs = L.cardState(a)
        return VStack(alignment: .leading, spacing: 0) {
            Button { router.form = .account(a) } label: {
                ListRow(title: DebtText.cardTitle(a, L, owner: false), sub: DebtText.cardLine(a, cs, L), first: first) {
                    IconTile(icon: "💳")
                } trailing: {
                    Text(L.money.f(cs.owedOnCard)).font(.geist(15))
                        .foregroundStyle(cs.owedOnCard > 0.005 ? Tok.hot : Tok.text)
                        .lineLimit(1).fixedSize()
                }
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the card")
            .contextMenu { cardMenu(a, cs, L) }
            .modifier(DebtCardActions(owes: cs.owedOnCard > 0.005, minimum: { payCard(a, cs.minDue, L) },
                                      other: { payCard(a, nil, L) }, addPlan: { router.form = .cardPlan(nil, a.id) }))
            cardBody(a, cs, L)
        }
    }

    /// Touch and hold a card (not on the board): the same payment choices as the Pay pill,
    /// edit the card, add an installment plan.
    @ViewBuilder
    private func cardMenu(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        if cs.owedOnCard > 0.005 { payItems(a, cs, L) }
        Button { router.form = .account(a) } label: { Label("Edit card", systemImage: "pencil") }
        Button { router.form = .cardPlan(nil, a.id) } label: { Label("Add an installment plan", systemImage: "calendar.badge.plus") }
    }

    /// The plans (".lrow", 6pt in), then the card's pay pill where the board has its 46pt glass
    /// hold (6 above, 10 below). Cards keep the keypad (the owner's call): the pill opens Pay in
    /// full, Minimum and Other amount, each opening Add entry as a transfer to the card.
    private func cardBody(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        let plans = L.plansOnCard(a.id)
        let anyActive = plans.contains { !L.planState($0).done }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(plans) { p in
                PlanRowButton(plan: p, ledger: L, line: 0, topLine: true, indent: 6, showLeft: false)
            }
            if cs.owedOnCard > 0.005 {
                Menu {
                    payItems(a, cs, L)
                } label: {
                    Text("Pay \(L.money.f(cs.owedOnCard))").font(.geist(16, .medium)).foregroundStyle(Tok.ggText)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 26)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background { GlowFill(kind: .glass) }
                        .contentShape(Capsule())
                }
                .accessibilityLabel("Pay \(a.name), \(L.money.f(cs.owedOnCard)) on the card")
                .accessibilityHint("Pay in full, the minimum or another amount")
                .padding(.top, 6).padding(.bottom, 10)
            } else {
                Text(anyActive ? "Nothing on the card. The plans bill themselves each month." : "Nothing owed on this card.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6).padding(.bottom, 10)
            }
        }
    }

    /// Pay in full, Minimum and Other amount, under what paying only the minimum costs.
    @ViewBuilder
    private func payItems(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        Section(minimumNote(cs, L)) {
            Button { payCard(a, cs.owedOnCard, L) } label: {
                Label("Pay in full, \(L.money.f(cs.owedOnCard))", systemImage: "checkmark.circle")
            }
            Button { payCard(a, cs.minDue, L) } label: {
                Label("Minimum, \(L.money.f(cs.minDue))", systemImage: "arrow.right.circle")
            }
            Button { payCard(a, nil, L) } label: { Label("Other amount", systemImage: "number") }
        }
    }

    /// "Only the minimum: 14 months and AED 320 interest. Includes AED 700 of installments."
    private func minimumNote(_ cs: CardPlanState, _ L: Ledger) -> String {
        let months = cs.minOnly.months
        var s: String = cs.minOnly.never
            ? "Paying only the minimum, it’s never paid off."
            : "Only the minimum: \(months) month" + (months == 1 ? "" : "s") + " and \(L.money.f(cs.minOnly.interest)) interest."
        if cs.billedThisCycle > 0.005 {
            s += " The minimum includes \(L.money.f(cs.billedThisCycle)) of installments, due in full."
        }
        return s
    }

    /// Opens the entry keypad as a transfer from the main account to the card (the amount
    /// filled in for full and minimum, empty for another amount), as before.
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

/// VoiceOver's way to the card menu: Pay the minimum and Pay another amount (when something
/// is owed) and Add an installment plan.
private struct DebtCardActions: ViewModifier {
    var owes: Bool
    var minimum: () -> Void
    var other: () -> Void
    var addPlan: () -> Void

    func body(content: Content) -> some View {
        if owes {
            content
                .accessibilityAction(named: "Pay the minimum", minimum)
                .accessibilityAction(named: "Pay another amount", other)
                .accessibilityAction(named: "Add an installment plan", addPlan)
        } else {
            content
                .accessibilityAction(named: "Add an installment plan", addPlan)
        }
    }
}

/// Colours the Debt boards use that have no token.
private enum DebtInk {
    /// Duo5StatesEmpty's --k15: #BAC3BE / Paper #46504A.
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
}
