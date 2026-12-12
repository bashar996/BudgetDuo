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
        // Duo5HomePlan: the Debt & cards card now leads to the debt jars (Debt5Blend).
        let debtSub = "Debt jars, one steady payment"
        return HStack(alignment: .top, spacing: 12) {
            wayIn(icon: "📅", title: "Bills & subscriptions", sub: billsSub) { router.open(.bills) }
            wayIn(icon: "💳", title: "Debt & cards", sub: debtSub) { router.open(.debtJars) }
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

/// Plan ahead › Debt & cards, the list-and-details page of Duo5SplitDebt / Duo5SplitDebtMany
/// (open Duo) and Fold5SplitDebt / Up5SplitDebt (folded, upright), on `SplitPage`.
/// List: the "Debt-free by" card (opens the payoff plan), the loans with their paid rings, the
/// credit cards drawn as payment cards, "+ Add a loan or card". Details: the payoff plan
/// (avalanche / snowball, extra each month) and the order, with the way to the Debt jars;
/// a loan (ring, what's left, Hold to pay the next installment, what's coming up, Pay extra,
/// Edit loan and its full page); a card (its big face, what's owed, the Pay pill — Pay in full,
/// Minimum or Other amount, each opening the keypad, never a one-tap payment — and its
/// installment plans). Folded and upright, picking an item opens its details in place of the
/// list, with Back to the list. The Debt jars (Debt5Blend) open here too (`jars`).
@MainActor
struct DebtView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    /// Whose details show: `DebtView.overview`, a loan's id or a card's account id.
    @State private var sel: String = DebtView.overview
    /// Folded / upright: the details are open in place of the list.
    @State private var narrowOpen = false
    /// The Debt jars are showing instead of the list.
    @State private var jars: Bool
    /// The picked loan's Pay extra panel.
    @State private var extraOpen = false

    static let overview = "overview"

    init(jars: Bool = false) {
        _jars = State(initialValue: jars)
    }

    private var wide: Bool { router.isWide && !halfPane }
    /// 12pt between detail cards, as on the folded boards (the open board has them touching, a board slip).
    private var detailGap: CGFloat { 12 }

    var body: some View {
        if jars {
            DebtJarsView {
                withAnimation(Motion.pick(reduce)) { jars = false }
            }
            .transition(.opacity)
        } else if let L = store.ledger() {
            if !wide && narrowOpen {
                narrowDetail(L)
                    .transition(.opacity)
            } else {
                page(L)
            }
        } else {
            SplitPage(title: "Debt & cards", cap: "Plan ahead", route: .debt) {
                EmptyView()
            } detail: {
                EmptyView()
            }
        }
    }

    private func page(_ L: Ledger) -> some View {
        SplitPage(title: "Debt & cards", cap: "Plan ahead", route: .debt, note: headNote(L), spacing: 0) {
            listPart(L)
        } detail: {
            if wide {
                VStack(alignment: .leading, spacing: detailGap) { detailPart(L) }
            }
        }
    }

    /// "2 loans · 1 card · 2 plans"
    private func headNote(_ L: Ledger) -> String? {
        let n = L.loans.count, c = L.cards.count, p = L.plans.count
        guard n + c > 0 else { return nil }
        var parts: [String] = []
        if n > 0 { parts.append("\(n) loan" + (n == 1 ? "" : "s")) }
        if c > 0 { parts.append("\(c) card" + (c == 1 ? "" : "s")) }
        if p > 0 { parts.append("\(p) plan" + (p == 1 ? "" : "s")) }
        return parts.joined(separator: " · ")
    }

    /// The picked item, or the overview when nothing (or something since deleted) is picked.
    private func current(_ L: Ledger) -> String {
        if sel == Self.overview { return sel }
        if L.loans.contains(where: { $0.id == sel }) || L.cards.contains(where: { $0.id == sel }) { return sel }
        return Self.overview
    }

    private func pick(_ id: String) {
        if id != sel { extraOpen = false }
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { sel = id }
        } else {
            sel = id
            withAnimation(Motion.pick(reduce)) { narrowOpen = true }
        }
    }

    // MARK: List

    @ViewBuilder
    private func listPart(_ L: Ledger) -> some View {
        if L.loans.isEmpty && L.cards.isEmpty {
            emptyCard.rise(0)
        } else {
            let on = wide ? current(L) : ""
            let many = L.cards.count >= 4
            let loanSum: Double = L.loans.reduce(0.0) { $0 + max(0, L.loanState($1).balance) }
            let cardSum: Double = L.cards.reduce(0.0) { $0 + L.cardState($1).owedOnCard }
            overviewItem(L, on: on == Self.overview)
                .padding(.bottom, 10)
                .rise(0)
            if !L.loans.isEmpty {
                groupHead("Loans", sum: L.money.f(loanSum))
                ForEach(L.loans) { d in
                    loanItem(d, L, on: on == d.id)
                        .padding(.bottom, 10)
                }
                .rise(1)
            }
            if !L.cards.isEmpty {
                groupHead(many ? "Cards · \(L.cards.count)" : "Cards", sum: L.money.f(cardSum))
                ForEach(Array(L.cards.enumerated()), id: \.element.id) { k, a in
                    cardItem(a, L, index: k, many: many, on: on == a.id)
                        .padding(.bottom, 10)
                }
                .rise(2)
            }
            addButton
                .padding(.top, 4)
        }
    }

    /// ".grph": the caption and the group's total (12pt soft), 6 above, 8 below, 4pt in.
    private func groupHead(_ title: String, sum: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Cap(title).lineLimit(1)
            Spacer(minLength: 8)
            Text(sum).font(.geist(12)).foregroundStyle(Color(hex: 0x9AA39F)).lineLimit(1).fixedSize()
        }
        .padding(.top, 6).padding(.bottom, 8).padding(.horizontal, 4)
    }

    /// The overview item (".card.icard", 14 × 16): "Debt-free by" (13pt), the month (28pt
    /// semibold), "AED 90,400 left · AED 4,930 interest to go" (13pt mint), 2pt apart.
    private func overviewItem(_ L: Ledger, on: Bool) -> some View {
        let debts = L.allDebts
        let plan = L.debtPlan()
        let none = debts.isEmpty
        let stuck = !none && plan.months >= 720
        let owed: Double = debts.reduce(0.0) { $0 + $1.balance }
        let note: String = none ? "Nothing owed. Enjoy it."
            : stuck ? "The payments don’t cover the interest. Add a bit more each month."
            : "\(L.money.f(owed)) left · \(L.money.f(plan.interest)) interest to go"
        return Button { pick(Self.overview) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(none ? "No debt" : "Debt-free by").font(.geist(13)).foregroundStyle(Tok.sub2)
                Text(L.debtFreeLabel).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
                    .foregroundStyle(stuck ? Tok.hot : Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(Motion.pick(reduce), value: L.extraPayment)
                    .animation(Motion.pick(reduce), value: L.strategy)
                Text(note).font(.geist(13)).foregroundStyle(stuck ? Tok.hot : Tok.cap)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { DebtItemGlass(radius: 34, on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .accessibilityHint("Shows the payoff plan")
    }

    /// A loan (".card.loan", 26pt corners, 14 × 16, 14pt gaps): the paid ring, the name (16pt)
    /// with LOAN over "31 of 60 paid · ends Dec 2029" (12pt), what's left (16pt medium) over
    /// "AED 2,210 a month" (11pt). Touch and hold: Edit loan, the loan's own page.
    private func loanItem(_ d: Debt, _ L: Ledger, on: Bool) -> some View {
        let st = L.loanState(d)
        let f = DebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let progress = loanProgressText(st)
        return Button { pick(d.id) } label: {
            HStack(spacing: 14) {
                DebtPaidRing(fraction: f)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(d.name).font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                        LoanTag()
                    }
                    Text(progress).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(L.money.f(max(0, st.balance))).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                    Text(done ? "Paid off" : "\(L.money.f(st.installment)) a month").font(.geist(11)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).fixedSize()
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { DebtItemGlass(radius: 26, on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(d.name), \(Int((f * 100).rounded())) percent paid, \(L.money.f(max(0, st.balance))) left, \(progress)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .contextMenu {
            Button { router.form = .debt(d) } label: { Label("Edit loan", systemImage: "pencil") }
            Button { router.open(.loan(d.id)) } label: { Label("Schedule and payments", systemImage: "list.bullet") }
        }
        .accessibilityAction(named: "Edit loan") { router.form = .debt(d) }
    }

    /// A card as a payment card: its name, "Owed AED 3,150", the chip, "•••• 0937", "Due Dec 28
    /// · 21% used" and the limit bar. Touch and hold: the payment choices, Edit card, Add an
    /// installment plan.
    private func cardItem(_ a: Account, _ L: Ledger, index: Int, many: Bool, on: Bool) -> some View {
        let cs = L.cardState(a)
        let name = DebtText.cardFaceName(a, L, owner: many)
        let last4 = a.last4 ?? ""
        let due = DebtText.cardDue(cs)
        let limited = (cs.limit ?? 0) > 0
        return Button { pick(a.id) } label: {
            PayCardFace(name: name, tagLabel: "Owed", tagValue: L.money.f(cs.owedOnCard), last4: last4, foot: due,
                        used: limited ? (cs.utilisation ?? 0) : nil, palette: index, selected: on)
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)" + (last4.isEmpty ? "" : " ending \(last4)") + ", \(L.money.f(cs.owedOnCard)) owed, \(due)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .contextMenu { cardMenu(a, cs, L) }
        .accessibilityAction(named: "Edit card") { router.form = .account(a) }
        .modifier(DebtCardActions(owes: cs.owedOnCard > 0.005, minimum: { payCard(a, cs.minDue, L) },
                                  other: { payCard(a, nil, L) }, addPlan: { router.form = .cardPlan(nil, a.id) }))
    }

    // MARK: Add

    @ViewBuilder
    private var addItems: some View {
        Button { router.form = .debt(nil) } label: { Label("Loan", systemImage: "building.columns") }
        Button { router.form = .newCard } label: { Label("Credit card", systemImage: "creditcard") }
        Button { router.form = .cardPlan(nil, nil) } label: { Label("Installment plan", systemImage: "calendar.badge.plus") }
    }

    /// "+ Add a loan or card" (".gg" 44pt, 14pt semibold, 18pt sides): a loan, a card or an
    /// installment plan.
    private var addButton: some View {
        Menu { addItems } label: {
            DebtGlassLabel(text: "+ Add a loan or card", height: 44, fontSize: 14, hPad: 18)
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
                DebtGlassLabel(text: "Add a loan or card", height: 44, fontSize: 14, hPad: 16)
            }
            .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    // MARK: Details

    @ViewBuilder
    private func detailPart(_ L: Ledger) -> some View {
        let id = current(L)
        if let d = L.loans.first(where: { $0.id == id }) {
            loanDetail(d, L)
        } else if let k = L.cards.firstIndex(where: { $0.id == id }) {
            cardDetail(L.cards[k], L, index: k)
        } else if !(L.loans.isEmpty && L.cards.isEmpty) {
            payoffCard(L).rise(0)
            orderCard(L).rise(1)
        }
    }

    /// Folded / upright: the details on their own (Fold5SplitDebt's detail view): Back, the page
    /// caption over what's open (15pt), then the cards 12pt apart.
    private func narrowDetail(_ L: Ledger) -> some View {
        let id = current(L)
        let what: String = L.loans.first(where: { $0.id == id })?.name
            ?? L.cards.first(where: { $0.id == id }).map { DebtText.cardTitle($0, L, owner: L.cards.count >= 4) }
            ?? "Overview"
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    Button { withAnimation(Motion.pick(reduce)) { narrowOpen = false } } label: {
                        LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                            .foregroundStyle(Tok.text)
                            .frame(width: 50, height: 50)
                            .navGlass(radius: 25)
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle(scale: 0.94))
                    .accessibilityLabel("Back to Debt & cards")
                    VStack(alignment: .leading, spacing: 2) {
                        Cap("Debt & cards")
                        Text(what).font(.geist(15)).foregroundStyle(Tok.sub2).lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 14)
                VStack(alignment: .leading, spacing: detailGap) { detailPart(L) }
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Payoff plan (overview)

    /// "Payoff plan" (".card", 22): the avalanche / snowball chips (38pt), what that means
    /// (12pt soft), and Extra each month.
    private func payoffCard(_ L: Ledger) -> some View {
        let avalanche = L.strategy != "snowball"
        let note: String = (avalanche ? "Highest interest first. Saves the most." : "Smallest balance first. Quick wins.")
            + " When one ends, its payment moves to the next, so the total stays steady."
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Payoff plan")
            HStack(spacing: 8) {
                Chip("Avalanche", on: avalanche, height: 38, fontSize: 14, hPad: 16) { store.setStrategy("avalanche") }
                Chip("Snowball", on: !avalanche, height: 38, fontSize: 14, hPad: 16) { store.setStrategy("snowball") }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Payoff order")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            extraStepper(L).padding(.top, 14)
        }
        .glassCard()
    }

    /// "Extra each month" (15pt) with the 40pt round − and + (250 a step) around the amount
    /// (16pt semibold, 76 wide).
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

    /// "Pay off in this order" (".card" 12 × 18): a numbered row per debt still owing, in the
    /// plan's order, with its rate and balance; then the way to the Debt jars.
    private func orderCard(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let plan = L.debtPlan()
        let many = L.cards.count >= 4
        let rows: [DebtLine] = plan.order.compactMap { id in debts.first(where: { $0.id == id }) }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pay off in this order").padding(.vertical, 4)
            if rows.isEmpty {
                PlanSoftNote("Nothing owed.")
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, line in
                let card = L.cards.first(where: { $0.id == line.id })
                let pl = L.plans.first(where: { $0.id == line.id })
                let title: String = card.map { DebtText.cardTitle($0, L, owner: many) }
                    ?? pl.map { DebtText.planTitle($0) } ?? line.name
                ListRow(title: title, sub: DebtText.aprLine(line.apr, card: card != nil), first: k == 0) {
                    DebtNumberTile(n: k + 1)
                } trailing: {
                    Text(L.money.num(line.balance)).font(.geist(15)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                }
            }
            if !rows.isEmpty {
                DebtPill("See the debt jars") {
                    withAnimation(Motion.pick(reduce)) { jars = true }
                }
                .accessibilityHint("One steady payment, and the debts emptying month by month")
                .padding(.top, 8).padding(.bottom, 4)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Loan details

    @ViewBuilder
    private func loanDetail(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        let done = st.balance <= 0.005
        loanHead(d, st, L).rise(0)
        if !done {
            // Where the board's details hold their pay (".gg.hold" 48pt, 14 below).
            LoanHoldPay(loan: d, ledger: L, compact: false, full: true, height: 48)
                .padding(.bottom, 14 - detailGap)
        }
        comingUp(d, st, L).rise(1)
        HStack(spacing: 8) {
            if !done {
                GlowButton(extraOpen ? "Hide extra" : "Pay extra", height: 44, fontSize: 14, hPad: 18) {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen.toggle() }
                }
                .accessibilityValue(Text(extraOpen ? "Open" : "Closed"))
            }
            GlowButton("Edit loan", height: 44, fontSize: 14, hPad: 18) { router.form = .debt(d) }
        }
        if extraOpen && !done {
            LoanExtraPanel(loan: d, ledger: L, topLine: false) {
                withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen = false }
            }
            .glassCard()
            .padding(.top, 14 - detailGap)
            .transition(.opacity)
        }
    }

    /// The loan's card (".card", 22): its tile, name (17pt semibold) over its rate and end
    /// (12pt), Edit; the big ring with "31 of 60 payments made / Paid off in Dec 2029" (13pt);
    /// "Left to pay" (13pt) and the amount (32pt semibold); Each month and Next payment.
    private func loanHead(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let f = DebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let l1: String = done ? "All repaid"
            : st.termMonths.map { "\(st.installmentsPaid) of \($0) payments made" } ?? "\(Int((st.progress * 100).rounded()))% repaid"
        let l2: String = done ? "Nothing more to pay"
            : st.endsYm.map { "Paid off in " + DateKit.monthLabel($0, short: true) } ?? "Not paid off at this rate"
        let next: String = st.nextDue.map { DebtText.monthDay($0) } ?? "—"
        return VStack(alignment: .leading, spacing: 0) {
            detailTitle(icon: DebtText.loanEmoji(d), title: d.name, sub: DebtText.loanHeadLine(st)) {
                router.form = .debt(d)
            }
            HStack(spacing: 18) {
                DebtPaidRing(fraction: f, size: 120)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Int((f * 100).rounded())) percent paid")
                (Text(l1) + Text("\n") + Text(l2))
                    .font(.geist(13)).foregroundStyle(Tok.sub2).lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 14)
            Text(done ? "Paid off" : "Left to pay").font(.geist(13)).foregroundStyle(Tok.sub2)
                .padding(.top, 16)
            Text(L.money.f(max(0, st.balance))).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: st.balance)
            factsRow([("Each month", L.money.f(st.installment)), ("Next payment", done ? "—" : next)])
                .padding(.top, 14)
            if st.simple {
                DebtPill("Add the loan details for a full schedule") { router.form = .debt(d) }
                    .padding(.top, 14)
            }
        }
        .glassCard()
    }

    /// "Coming up" (".card" 12 × 18): the next three installments ("Jan 5", "1,970 principal",
    /// the payment), then the loan's own page with the whole schedule, payments and settle early.
    private func comingUp(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let next: [ScheduleRow] = Array(st.schedule.filter { !$0.paid }.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Coming up").padding(.vertical, 4)
            if next.isEmpty {
                PlanSoftNote("Nothing left to pay.")
            }
            ForEach(Array(next.enumerated()), id: \.element.id) { k, r in
                ListRow(title: DebtText.monthDay(r.date), sub: "\(L.money.num(r.principal)) principal", first: k == 0) {
                    IconTile(icon: "📅")
                } trailing: {
                    Text(L.money.num(r.payment)).font(.geist(15)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                }
            }
            DebtPill("Schedule, payments and settle early") { router.open(.loan(d.id)) }
                .padding(.top, 8).padding(.bottom, 4)
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Card details

    @ViewBuilder
    private func cardDetail(_ a: Account, _ L: Ledger, index: Int) -> some View {
        let cs = L.cardState(a)
        cardHead(a, cs, L, index: index).rise(0)
        if cs.owedOnCard > 0.005 {
            // Cards keep the keypad (the owner's call): Pay in full, Minimum or Other amount,
            // each opening Add entry as a transfer to the card.
            Menu { payItems(a, cs, L) } label: {
                DebtGlassLabel(text: "Pay \(L.money.f(cs.owedOnCard))", height: 48, fontSize: 16, hPad: 26,
                               weight: .medium, full: true)
            }
            .accessibilityLabel("Pay \(a.name), \(L.money.f(cs.owedOnCard)) on the card")
            .accessibilityHint("Pay in full, the minimum or another amount")
            .padding(.bottom, 14 - detailGap)
        } else {
            let anyActive = L.plansOnCard(a.id).contains { !L.planState($0).done }
            Text(anyActive ? "Nothing on the card. The plans bill themselves each month." : "Nothing owed on this card.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4).padding(.vertical, 8)
                .padding(.bottom, 14 - detailGap)
        }
        plansCard(a, L).rise(1)
    }

    /// The card's card (".card", 22): tile, "Card ··0937" over "Credit card · limit AED 15,000",
    /// Edit; the big face (Limit, who holds it); "Owed on the card" and the amount (32pt, warm);
    /// the 8pt limit bar with its note; Statement due and Minimum.
    private func cardHead(_ a: Account, _ cs: CardPlanState, _ L: Ledger, index: Int) -> some View {
        let many = L.cards.count >= 4
        let limit: Double = cs.limit ?? 0
        let used: Double = cs.utilisation ?? 0
        let sub: String = limit > 0 ? "Credit card · limit \(L.money.f(limit))" : "Credit card · no limit set"
        let who: String = a.who == .joint ? "Shared card" : L.name(a.who)
        let owes = cs.owedOnCard > 0.005
        return VStack(alignment: .leading, spacing: 0) {
            detailTitle(icon: "💳", title: DebtText.cardTitle(a, L, owner: many), sub: sub) {
                router.form = .account(a)
            }
            PayCardFace(name: DebtText.cardFaceName(a, L, owner: many),
                        tagLabel: limit > 0 ? "Limit" : "Owed",
                        tagValue: L.money.f(limit > 0 ? limit : cs.owedOnCard),
                        last4: a.last4 ?? "", foot: who, used: limit > 0 ? used : nil,
                        palette: index, big: true)
                .padding(.top, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DebtText.cardFaceName(a, L, owner: many)
                                    + ((a.last4 ?? "").isEmpty ? "" : " ending \(a.last4 ?? "")")
                                    + (limit > 0 ? ", limit \(L.money.f(limit)), \(Int((used * 100).rounded()))% used" : ""))
            Text("Owed on the card").font(.geist(13)).foregroundStyle(Tok.sub2)
                .padding(.top, 16)
            Text(L.money.f(cs.owedOnCard)).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                .foregroundStyle(owes ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: cs.owedOnCard)
            if limit > 0 {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1))
                    GlowBar(ratio: used, height: 8)
                }
                .frame(height: 8)
                .padding(.top, 8)
                .accessibilityHidden(true)
                Text("\(Int((used * 100).rounded()))% of the \(L.money.f(limit)) limit used")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .padding(.top, 6)
            }
            factsRow([("Statement due", cs.nextDue.map { DebtText.monthDay($0) } ?? "Not set"),
                      ("Minimum", L.money.f(owes ? cs.minDue : 0))])
                .padding(.top, 14)
        }
        .glassCard()
    }

    /// "2 installment plans" (".card" 12 × 18): each plan (opens its page), then Add an
    /// installment plan.
    private func plansCard(_ a: Account, _ L: Ledger) -> some View {
        let plans = L.plansOnCard(a.id)
        let title: String = plans.isEmpty ? "No installment plans"
            : "\(plans.count) installment plan" + (plans.count == 1 ? "" : "s")
        return VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.vertical, 4)
            ForEach(Array(plans.enumerated()), id: \.element.id) { k, p in
                PlanRowButton(plan: p, ledger: L, line: 0, topLine: k > 0, showLeft: false)
            }
            DebtPill("Add an installment plan") { router.form = .cardPlan(nil, a.id) }
                .padding(.top, 8).padding(.bottom, 4)
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Detail pieces

    /// The top row of a detail card: the 36pt tile, the name (17pt semibold) over its line
    /// (12pt soft, 2 below), and Edit (".gg" 38pt, 13pt, 14pt sides).
    private func detailTitle(icon: String, title: String, sub: String, edit: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: 12) {
            IconTile(icon: icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            GlowButton("Edit", height: 38, fontSize: 13, hPad: 14, action: edit)
        }
    }

    /// Two facts side by side (".grid 1fr 1fr", 10 apart): label 12pt soft over the value 15pt.
    private func factsRow(_ facts: [(String, String)]) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(facts.enumerated()), id: \.offset) { _, f in
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.0).font(.geist(12)).foregroundStyle(Tok.sub)
                    Text(f.1).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Card payments (keypad)

    /// Touch and hold a card: the same payment choices as the Pay pill, edit the card, add an
    /// installment plan.
    @ViewBuilder
    private func cardMenu(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        if cs.owedOnCard > 0.005 { payItems(a, cs, L) }
        Button { router.form = .account(a) } label: { Label("Edit card", systemImage: "pencil") }
        Button { router.form = .cardPlan(nil, a.id) } label: { Label("Add an installment plan", systemImage: "calendar.badge.plus") }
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

/// A list item's glass (".card"), and when it's the picked one the 1.5pt ring in the text
/// colour (`box-shadow: inset 0 0 0 1.5px currentColor`).
private struct DebtItemGlass: View {
    var radius: CGFloat
    var on: Bool
    var body: some View {
        GlassCardBackground(radius: radius)
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: radius, style: .circular)
                        .strokeBorder(Tok.text, lineWidth: 1.5)
                }
            }
    }
}

/// The payoff order's number tile (".ti" 36pt, 12pt corners, the number 14pt semibold).
private struct DebtNumberTile: View {
    var n: Int
    var body: some View {
        let s = RoundedRectangle(cornerRadius: 12, style: .circular)
        Text("\(n)").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
            .frame(width: 36, height: 36)
            .background {
                s.fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1),
                                               Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)],
                                      startPoint: .top, endPoint: .bottom))
                    .overlay(s.strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1), lineWidth: 1))
            }
            .accessibilityHidden(true)
    }
}

/// A ".gg" glass pill as a menu's label (menus can't take a button style).
struct DebtGlassLabel: View {
    var text: String
    var height: CGFloat = 44
    var fontSize: CGFloat = 14
    var hPad: CGFloat = 18
    var weight: GeistWeight = .semibold
    var full = false
    var body: some View {
        Text(text).font(.geist(fontSize, weight)).foregroundStyle(Tok.ggText)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, hPad)
            .frame(maxWidth: full ? .infinity : nil, minHeight: height)
            .background { GlowFill(kind: .glass) }
            .contentShape(Capsule())
    }
}

/// Colours the Debt boards use that have no token.
private enum DebtInk {
    /// Duo5StatesEmpty's --k15: #BAC3BE / Paper #46504A.
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
}
