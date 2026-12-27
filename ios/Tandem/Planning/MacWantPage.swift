import SwiftUI
import Observation

// Plan ahead › Want to buy (Round 29, board MacWant), from the iPhone's Want to buy (Round 28:
// WantScreens, WantAddScreen, WaitListScreens). The rules and where each thing is kept are
// `WantList` and `WaitList` (Model).
//
// Three columns: ❄️ Waiting (the prices on hold), 🫙 Saving up (what's put away) and ✅ Bought (this
// month's). Each thing is a card: its picture (in colour from the bottom as it fills, while it's
// saved up for), its price and a word ("Today", "2 days left", "1,200 in", "Dec 3"), a tick once it's
// ready or bought; the picked one ringed. "+ Something you want" under Waiting opens Add in the
// side panel.
// Drag a card across, or use its buttons (on the right, on the card's right-click menu, and as
// VoiceOver actions):
// - Waiting → Saving up: save up for it (two months, or one when it's too big for its jar).
// - Waiting or Saving up → Bought: Log spending, filled in; once it's saved, it's on the Bought list.
// - Nothing goes back: a drop that would is refused.
// The right column: the stage, the picked thing big, then
// - Waiting: Still want it? Yes, save up / Let it go, 🛍️ Buy it now (the iPhone's jar check: what's
//   left in its jar now and after, Hold when it's bought, or save up instead, Not now), then Wait 2
//   more days, Edit, Bought it anyway and Remove.
// - Saving up: a coin a month (click a filled one to take the newest back out), Hold to set aside
//   the next coin, Hold when it's bought once it's full; Edit, Bought already and Remove; both votes.
//   Right-click also opens the planned-buy panel (cost, month, saved so far), as Plan ahead did.
// - Bought: Logged in its jar, and See the entry.
// Then "Let go in December": what stayed yours. Every change but logging a spend offers the Undo bar.
// Reduce Motion: pictures and coins don't animate.

// MARK: Lists

/// One thing on the list, whichever part it's in.
struct MacWantThing: Identifiable, Equatable {
    let id: String
    let state: WantState
    let name: String
    let icon: String
    let price: Double
    let cat: String
    var wait: WaitItem? = nil
    var plan: Planned? = nil
    var bought: BoughtWant? = nil

    static func waiting(_ w: WaitItem) -> MacWantThing {
        MacWantThing(id: w.id, state: .waiting, name: w.name, icon: w.icon, price: max(0, w.amt), cat: w.cat, wait: w)
    }

    static func saving(_ p: Planned, jar: String) -> MacWantThing {
        MacWantThing(id: p.id, state: .saving, name: p.name, icon: WantList.icon(p), price: max(0, p.cost),
                     cat: WantList.jar(p, fallback: jar), plan: p)
    }

    static func bought(_ b: BoughtWant) -> MacWantThing {
        MacWantThing(id: b.id, state: .bought, name: b.name, icon: b.icon, price: max(0, b.amt), cat: b.cat, bought: b)
    }
}

/// The three parts, from the ledger.
struct MacWantLists {
    let waiting: [MacWantThing]
    let saving: [MacWantThing]
    let bought: [MacWantThing]

    var all: [MacWantThing] { waiting + saving + bought }
    var isEmpty: Bool { waiting.isEmpty && saving.isEmpty && bought.isEmpty }

    init(_ L: Ledger) {
        let jar: String = L.catOr("shopping")
        waiting = WantList.waiting(L.household).map { MacWantThing.waiting($0) }
        saving = WantList.saving(L.planned).map { MacWantThing.saving($0, jar: jar) }
        bought = WantList.bought(L.household, ym: L.calendarYm).map { MacWantThing.bought($0) }
    }

    func find(_ id: String) -> MacWantThing? { all.first { $0.id == id } }

    func list(_ s: WantState) -> [MacWantThing] {
        switch s {
        case .waiting: return waiting
        case .saving: return saving
        case .bought: return bought
        }
    }
}

// MARK: Page

@MainActor
struct MacWantPage: View {
    @Bindable private var desk: MacWantDesk = .shared

    var body: some View {
        MacScreen(glow: .want, minHeight: 600) {
            MacWantBoard()
        }
        .macPlanUndo($desk.undo)
    }
}

/// The page inside `MacScreen`, so it can read the room it has.
@MainActor
private struct MacWantBoard: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.macNarrow) private var narrow
    @State private var selected: String?
    /// Buy it now was asked on this thing: the jar check shows.
    @State private var asking: String?
    @State private var saveMonths = 2
    /// The column a card is dragged over.
    @State private var over: WantState?
    @State private var tidied = false

    var body: some View {
        if let L = store.ledger() {
            let lists = MacWantLists(L)
            let cur: MacWantThing? = current(lists)
            MacColumns([.flex(1, min: 150), .flex(1, min: 150), .flex(1, min: 150), .fixed(narrow ? 272 : 330)],
                       spacing: narrow ? 14 : MacScreenMetrics.gap) {
                column(.waiting, L, lists, picked: cur?.id)
                column(.saving, L, lists, picked: cur?.id)
                column(.bought, L, lists, picked: cur?.id)
                side(L, lists, cur)
            }
            .onAppear {
                if let id = MacPlanPick.take(&MacPlanPick.want) { selected = id }
                tidy(L)
                MacWantMoves.landed(store)
            }
            .onChange(of: Set(store.tx.map(\.id))) { _, _ in MacWantMoves.landed(store) }
            .onChange(of: MacWantDesk.shared.pick) { _, id in
                guard let id else { return }
                MacWantDesk.shared.pick = nil
                pick(id)
            }
            .onChange(of: router.panel == nil) { _, closed in
                // Log spending closed without saving: stop waiting (a save lands well within this).
                guard closed, MacWantDesk.shared.buying != nil else { return }
                let ask = MacWantDesk.shared.asks
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(2))
                    MacWantMoves.landed(store)
                    if MacWantDesk.shared.asks == ask { MacWantDesk.shared.buying = nil }
                }
            }
        }
    }

    private func current(_ lists: MacWantLists) -> MacWantThing? {
        if let id = selected, let x = lists.find(id) { return x }
        return lists.all.first
    }

    private func pick(_ id: String) {
        MacMotion.run(reduce, Motion.quick) {
            selected = id
            asking = nil
        }
    }

    /// Let-go and bought records from before last month go (once per visit).
    private func tidy(_ L: Ledger) {
        guard !tidied else { return }
        tidied = true
        let old: [String] = WaitList.stale(L.household, today: L.todayIso).map { "waitList.\($0)" }
            + WantList.staleBought(L.household, today: L.todayIso).map { "wantBought.\($0)" }
        if !old.isEmpty { store.removeHouseholdFields(old) }
    }

    // MARK: Columns

    private func column(_ s: WantState, _ L: Ledger, _ lists: MacWantLists, picked: String?) -> some View {
        let m = L.money
        let things: [MacWantThing] = lists.list(s)
        let icon: String = s == .waiting ? "❄️" : (s == .saving ? "🫙" : "✅")
        let total: Double
        let spoken: String
        switch s {
        case .waiting:
            total = WantList.waitingTotal(things.compactMap(\.wait))
            spoken = m.f(total) + " on hold"
        case .saving:
            total = WantList.savedTotal(things.compactMap(\.plan))
            spoken = m.f(total) + " put away"
        case .bought:
            total = WantList.boughtTotal(things.compactMap(\.bought))
            spoken = m.f(total) + " this month"
        }
        let count: String = things.count == 1 ? "1 thing" : "\(things.count) things"
        let lit: Bool = over == s
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(icon).font(.system(size: 19)).accessibilityHidden(true)
                Text(s.title).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                Spacer(minLength: 6)
                Text(m.num(total)).font(.geist(13, .medium)).monospacedDigit().foregroundStyle(Tok.sub).lineLimit(1)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(s.title), \(count), \(spoken)")
            .accessibilityAddTraits(.isHeader)
            ScrollView(.vertical) {
                VStack(spacing: 12) {
                    ForEach(things) { t in
                        card(t, L, on: t.id == picked)
                    }
                    if things.isEmpty {
                        Text(emptyLine(s)).font(.geist(13)).foregroundStyle(Tok.sub)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 90)
                            .padding(.horizontal, 8)
                    }
                }
                .padding(2)
            }
            .scrollIndicators(.never)
            .frame(maxHeight: .infinity)
            if s == .waiting {
                addButton
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { GlassCardBackground(radius: 24) }
        .overlay {
            if lit {
                shape.strokeBorder(MacPlanInk.ring, lineWidth: 2).shadow(color: MacPlanInk.ringGlow, radius: 12)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: String.self) { ids, _ in
            over = nil
            return drop(ids, to: s, L, lists)
        } isTargeted: { t in
            if t { over = s } else if over == s { over = nil }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(s.title)
    }

    private func emptyLine(_ s: WantState) -> String {
        switch s {
        case .waiting: return "Something you'd like? Put it on ice for a few days first."
        case .saving: return "Drag something here to save up for it, a coin a month."
        case .bought: return "What you buy from the list this month shows here."
        }
    }

    /// "+ Something you want": Add, in the side panel.
    private var addButton: some View {
        Button { router.open(.plan(.wantAdd)) } label: {
            Text("+ Something you want").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.press)
        .macPlanHover()
        .help("Add something you'd like: wait first, save up, or buy now")
        .accessibilityLabel("Add something you want")
        .accessibilityHint("Opens Add in the side panel")
    }

    /// A card: its picture, the price and its word; ice glass while it waits, what's put away
    /// rising from the bottom while it's saved up for; the tick once ready or bought.
    private func card(_ t: MacWantThing, _ L: Ledger, on: Bool) -> some View {
        let m = L.money
        let info = tileInfo(L, t)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let h: CGFloat = narrow ? 176 : 190
        let aria: String = "\(t.name), \(m.f(t.price)), \(t.state.title.lowercased()), \(info.spoken)"
        return Button { pick(t.id) } label: {
            VStack(spacing: 4) {
                Spacer(minLength: 0)
                MacWantPicture(icon: t.icon, fill: info.fill, size: narrow ? 46 : 52)
                    .opacity(t.state == .bought ? 0.85 : 1)
                Text(m.num(t.price)).font(.geist(19, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(info.word).font(.geist(12, .medium)).foregroundStyle(Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.bottom, 16).padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: h)
            .background { cardBackground(t, shape: shape, fill: info.save) }
            .overlay(alignment: .topLeading) {
                if t.state == .waiting {
                    Capsule().fill(Color.white.opacity(0.5)).frame(width: 66, height: 18)
                        .rotationEffect(.degrees(-6))
                        .padding(.leading, 20).padding(.top, 16)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) {
                if info.tick { MacWantTick().padding(10) }
            }
            .clipShape(shape)
            .overlay {
                if on {
                    shape.strokeBorder(MacPlanInk.ring, lineWidth: 2.5)
                }
            }
            .shadow(color: on ? MacPlanInk.ringGlow : .clear, radius: 14)
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.97, animation: Motion.bounce))
        .macPlanHover()
        .draggable(t.id) {
            VStack(spacing: 2) {
                Text(t.icon).font(.system(size: 34))
                Text(m.num(t.price)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Tok.cardSolid))
        }
        .contextMenu { cardMenu(t, L) }
        .help(t.name + " · drag it to another column, or right-click for what you can do")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Shows it on the right. Drag it to another column, or use its actions")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityActions { cardActions(t, L) }
    }

    /// The word under a card, what VoiceOver says for it, the tick, the picture's colour and how
    /// much of the card is filled (saving up).
    private func tileInfo(_ L: Ledger, _ t: MacWantThing) -> (word: String, spoken: String, tick: Bool, fill: Double, save: Double) {
        let m = L.money
        switch t.state {
        case .waiting:
            let w: String = t.wait.map { WantList.waitWord($0, today: L.todayIso) } ?? ""
            let spoken: String = w == "Today" ? "the wait is over" : (w == "Payday" ? "until payday" : w)
            return (w, spoken, false, 1, 0)
        case .saving:
            let saved: Double = max(0, t.plan?.saved ?? 0)
            let full: Bool = t.price >= 0.005 && saved >= t.price - 0.005
            let fill: Double = WantList.pictureFill(saved: saved, cost: t.price)
            let part: Double = t.price >= 0.005 ? min(1, saved / t.price) : 0
            if full { return ("Ready", "all of it put away, ready to buy", true, fill, 1) }
            return ("\(m.num(saved)) in", "\(m.f(saved)) put away", false, fill, part)
        case .bought:
            let day: String = t.bought.map { WaitList.shortDate($0.on) } ?? ""
            return (day, "bought \(day)", true, 1, 0)
        }
    }

    @ViewBuilder
    private func cardBackground(_ t: MacWantThing, shape: RoundedRectangle, fill: Double) -> some View {
        switch t.state {
        case .waiting:
            shape.fill(LinearGradient(colors: [MacPlanInk.iceA, MacPlanInk.iceB], startPoint: UnitPoint(x: 0.2, y: 0),
                                      endPoint: UnitPoint(x: 0.8, y: 1)))
                .overlay(shape.strokeBorder(MacPlanInk.iceEdge, lineWidth: 1))
        case .saving:
            ZStack(alignment: .bottom) {
                shape.fill(MacPlanInk.saveTop)
                GeometryReader { g in
                    LinearGradient(colors: [MacPlanInk.saveA, MacPlanInk.saveB], startPoint: .top, endPoint: .bottom)
                        .frame(height: g.size.height * CGFloat(max(0.04, fill)))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .macAnimation(Motion.grow, value: fill)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(MacPlanInk.line, lineWidth: 1))
        case .bought:
            shape.fill(MacPlanInk.wash).overlay(shape.strokeBorder(MacPlanInk.line, lineWidth: 1))
        }
    }

    // MARK: Moves

    /// A card dropped on a column: forward only.
    private func drop(_ ids: [String], to target: WantState, _ L: Ledger, _ lists: MacWantLists) -> Bool {
        guard let id = ids.first, let t = lists.find(id), t.state != target else { return false }
        switch (t.state, target) {
        case (.waiting, .saving):
            guard let w = t.wait else { return false }
            selected = id
            asking = nil
            MacWantMoves.saveUp(w, months: defaultMonths(w, L), L, store)
            return true
        case (.waiting, .bought):
            guard let w = t.wait else { return false }
            selected = id
            MacWantMoves.buy(.waiting(w), L, store, router)
            return true
        case (.saving, .bought):
            guard let p = t.plan else { return false }
            selected = id
            MacWantMoves.buy(.saving(p, cat: L.catOr("shopping")), L, store, router)
            return true
        default:
            AccessibilityNotification.Announcement("\(t.name) can't go back to \(target.title)").post()
            return false
        }
    }

    /// Save up's months: two, or one when it's too big for what's left in its jar.
    private func defaultMonths(_ w: WaitItem, _ L: Ledger) -> Int {
        WantList.saveMonths(fits: fit(w, L).fits)
    }

    private func fit(_ w: WaitItem, _ L: Ledger) -> WaitFit {
        WaitList.fit(amount: w.amt, cat: w.cat, rows: L.jarRows, household: L.household, billCat: L.parentsBillCat)
    }

    private func askBuy(_ w: WaitItem, _ L: Ledger) {
        MacMotion.run(reduce, Motion.quick) {
            selected = w.id
            saveMonths = defaultMonths(w, L)
            asking = w.id
        }
    }

    @ViewBuilder
    private func cardMenu(_ t: MacWantThing, _ L: Ledger) -> some View {
        let m = L.money
        switch t.state {
        case .waiting:
            if let w = t.wait {
                Button("Save up for it") { selected = w.id; MacWantMoves.saveUp(w, months: defaultMonths(w, L), L, store) }
                Button("Buy it now…") { askBuy(w, L) }
                Button("Let it go") { MacWantMoves.letGo(w, L, store) }
                Button("Wait 2 more days") { MacWantMoves.waitMore(w, L, store) }
                Divider()
                Button("Edit…") { router.open(.plan(.wantEdit(w.id))) }
                Button("Bought it anyway") { MacWantMoves.buy(.waiting(w), L, store, router) }
                Button("Remove", role: .destructive) { MacWantMoves.remove(waiting: w, store) }
            }
        case .saving:
            if let p = t.plan {
                let c: WantCoins = WantList.coins(p, nowYm: L.calendarYm)
                if c.nextAside >= 0.005 {
                    Button("Set aside \(m.num(c.nextAside))") { MacWantMoves.aside(p, L, store) }
                }
                if c.takeBack >= 0.005 {
                    Button("Take \(m.num(c.takeBack)) back out") { MacWantMoves.takeBack(p, L, store) }
                }
                Button(c.isFull ? "Mark it bought" : "Bought already") {
                    MacWantMoves.buy(.saving(p, cat: L.catOr("shopping")), L, store, router)
                }
                Divider()
                Button { store.vote(p, who: .a) } label: {
                    Label(p.A ? "\(L.household.nameA) takes back yes" : "\(L.household.nameA) says yes",
                          systemImage: p.A ? "xmark" : "checkmark")
                }
                Button { store.vote(p, who: .b) } label: {
                    Label(p.B ? "\(L.household.nameB) takes back yes" : "\(L.household.nameB) says yes",
                          systemImage: p.B ? "xmark" : "checkmark")
                }
                Divider()
                Button("Edit…") { router.open(.plan(.wantEdit(p.id))) }
                Button("Cost, month and saved so far…") { router.open(.item(.planned, who: nil, id: p.id)) }
                Button("Remove", role: .destructive) { MacWantMoves.remove(saving: p, store) }
            }
        case .bought:
            if let b = t.bought, let id = b.tx, let tx = L.tx.first(where: { $0.id == id }) {
                Button("See the entry") { router.edit(tx) }
            }
        }
    }

    @ViewBuilder
    private func cardActions(_ t: MacWantThing, _ L: Ledger) -> some View {
        switch t.state {
        case .waiting:
            if let w = t.wait {
                Button("Save up") { MacWantMoves.saveUp(w, months: defaultMonths(w, L), L, store) }
                Button("Buy it now") { askBuy(w, L) }
                Button("Let it go") { MacWantMoves.letGo(w, L, store) }
                Button("Wait 2 more days") { MacWantMoves.waitMore(w, L, store) }
            }
        case .saving:
            if let p = t.plan {
                let c: WantCoins = WantList.coins(p, nowYm: L.calendarYm)
                if c.nextAside >= 0.005 {
                    Button("Set aside \(L.money.f(c.nextAside))") { MacWantMoves.aside(p, L, store) }
                }
                Button(c.isFull ? "Mark it bought" : "Bought already") {
                    MacWantMoves.buy(.saving(p, cat: L.catOr("shopping")), L, store, router)
                }
            }
        case .bought:
            EmptyView()
        }
    }

    // MARK: The right column

    private func side(_ L: Ledger, _ lists: MacWantLists, _ cur: MacWantThing?) -> some View {
        ScrollView(.vertical) {
            VStack(spacing: 14) {
                if let x = cur {
                    if x.state == .waiting, asking == x.id, let w = x.wait {
                        askCard(L, w)
                    } else {
                        heroCard(L, x)
                        switch x.state {
                        case .waiting:
                            if let w = x.wait { waitingCard(L, w) }
                        case .saving:
                            if let p = x.plan { savingCard(L, p) }
                        case .bought:
                            if let b = x.bought { boughtCard(L, b) }
                        }
                    }
                } else {
                    EmptyState(icon: "🛍️", title: "Nothing on your list yet",
                               text: "Something you'd like? Put it on ice for a few days first, save up for it a coin a month, or buy it now.",
                               action: (label: "Add something", run: { router.open(.plan(.wantAdd)) }))
                        .macPlanCard(vertical: 20, horizontal: 20)
                }
                stayedCard(L)
            }
            .padding(.bottom, 70)
        }
        .scrollIndicators(.never)
        .frame(maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("The thing you picked")
    }

    /// The stage, the picture big, the name, the price (saving up: what's in) and its line.
    private func heroCard(_ L: Ledger, _ x: MacWantThing) -> some View {
        let m = L.money
        let jar: String = L.categoryName(x.cat)
        var big: String = m.num(x.price)
        var line: String = ""
        var spoken: String = "\(x.name), \(m.f(x.price))"
        var fill: Double = 1
        switch x.state {
        case .waiting:
            let w: String = x.wait.map { WantList.waitLine($0, today: L.todayIso) } ?? ""
            line = "\(w) · \(jar)"
            spoken += ", waiting, \(w.lowercased()), from \(jar)"
        case .saving:
            let p: Planned? = x.plan
            let saved: Double = max(0, p?.saved ?? 0)
            let c: WantCoins? = p.map { WantList.coins($0, nowYm: L.calendarYm) }
            fill = WantList.pictureFill(saved: saved, cost: x.price)
            big = m.num(saved)
            if x.price < 0.005 {
                line = "Add a price to start saving"
            } else if c?.isFull == true {
                line = "of \(m.num(x.price)), ready to buy"
            } else if let c, let ready = c.readyMonth {
                line = "of \(m.num(x.price)), \(m.num(c.per)) a month, ready in \(DateKit.monthName(ready, short: true))"
            } else {
                line = "of \(m.num(x.price))"
            }
            spoken = "\(x.name), \(m.f(saved)) put away. \(line)"
        case .bought:
            let day: String = x.bought.map { WaitList.shortDate($0.on) } ?? ""
            line = "Bought \(day) · \(jar)"
            spoken += ", bought \(day), in \(jar)"
        }
        return VStack(spacing: 0) {
            MacWantStage(state: x.state, circle: narrow ? 36 : 40)
            MacWantPicture(icon: x.icon, fill: fill, size: narrow ? 78 : 96)
                .shadow(color: Color.black.opacity(0.35), radius: 14, y: 14)
                .padding(.top, 10)
            Text(x.name).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(2).multilineTextAlignment(.center)
            Text(big).font(.geist(narrow ? 40 : 46, .semibold)).tracking(em: -0.04, size: narrow ? 40 : 46)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.top, 6)
            Text(line).font(.geist(13)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .macPlanCard(vertical: 18, horizontal: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isImage)
    }

    /// Still want it? Yes, save up / Let it go, Buy it now; then Wait 2 more days, Edit, Bought it
    /// anyway and Remove.
    private func waitingCard(_ L: Ledger, _ w: WaitItem) -> some View {
        let m = L.money
        return VStack(spacing: 10) {
            Text("Still want it?").font(.geist(19, .semibold)).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            HStack(spacing: 10) {
                MacWantAnswer(yes: true, icon: "🫙", title: "Yes, save up", height: narrow ? 92 : 102) {
                    MacWantMoves.saveUp(w, months: defaultMonths(w, L), L, store)
                }
                .help("Save up for it, a coin a month")
                .accessibilityHint("Moves \(w.name) to saving up, a coin a month")
                MacWantAnswer(yes: false, icon: "👋", title: "Let it go", height: narrow ? 92 : 102) {
                    MacWantMoves.letGo(w, L, store)
                }
                .help("Take it off the list: what it costs stays yours")
                .accessibilityLabel("Let it go, keep \(m.f(w.amt))")
                .accessibilityHint("Takes \(w.name) off the list. What it costs counts as stayed yours")
            }
            GlowButton("🛍️ Buy it now", kind: .glass, full: true, height: 42, fontSize: 15) { askBuy(w, L) }
                .help("See what's left in its jar, then log it")
                .accessibilityLabel("Buy it now")
                .accessibilityHint("Shows what's left in \(L.categoryName(w.cat)) before and after")
            FlowRow(spacing: 8) {
                GlowButton("❄️ Wait 2 more days", kind: .outline, height: 36, fontSize: 13, hPad: 12) {
                    MacWantMoves.waitMore(w, L, store)
                }
                .accessibilityLabel("Wait 2 more days")
                .accessibilityHint("Asks about \(w.name) again in 2 days")
                GlowButton("Edit", kind: .outline, height: 36, fontSize: 13, hPad: 12) {
                    router.open(.plan(.wantEdit(w.id)))
                }
                .accessibilityHint("Changes the name, price, wait or jar, in the side panel")
                GlowButton("Bought it anyway", kind: .outline, height: 36, fontSize: 13, hPad: 12) {
                    MacWantMoves.buy(.waiting(w), L, store, router)
                }
                .accessibilityHint("Opens Log spending with it filled in. It doesn't count as kept")
                GlowButton("Remove", kind: .outline, height: 36, fontSize: 13, hPad: 12) {
                    MacWantMoves.remove(waiting: w, store)
                }
                .accessibilityHint("Takes it off the list. It doesn't count as kept")
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .macPlanCard(vertical: 18, horizontal: 18)
    }

    /// Buy it now: the jar it comes from, what's left now and after, Hold when it's bought (or why
    /// not); save up instead; Not now.
    private func askCard(_ L: Ledger, _ w: WaitItem) -> some View {
        let m = L.money
        let f: WaitFit = fit(w, L)
        return VStack(spacing: 14) {
            MacWantJarCard(L: L, item: w, fit: f) { cat in
                store.updateHousehold(["waitList.\(w.id).cat": cat])
            }
            if f.fits {
                HoldButton("Hold when it’s bought", doneTitle: "Hold when it’s bought", done: false, kind: .primary,
                           full: true, voiceLabel: "Log \(w.name), \(m.f(w.amt)), in \(f.jar)", height: 52) {
                    asking = nil
                    MacWantMoves.buy(.waiting(w), L, store, router)
                }
                .help("Hold, or press Return: opens Log spending with it filled in")
            } else {
                Text("It's \(m.f(f.short)) more than what's left in \(f.jar). Save up for it instead.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 10) {
                Cap(f.fits ? "Or save up" : "Save up")
                MacWantMonthsRow(amount: w.amt, months: $saveMonths, nowYm: L.calendarYm, money: m)
                GlowButton(f.fits ? "🫙 Save up instead" : "🫙 Start saving", kind: f.fits ? .glass : .primary,
                           full: true, height: 46, fontSize: 15) {
                    let months: Int = saveMonths
                    asking = nil
                    MacWantMoves.saveUp(w, months: months, L, store)
                }
                .accessibilityLabel(f.fits ? "Save up instead" : "Start saving")
                .accessibilityHint("Moves \(w.name) to saving up, a coin a month")
            }
            .macPlanCard(vertical: 14, horizontal: 14)
            GlowButton("Not now", kind: .glass, full: true, height: 42, fontSize: 14) {
                MacMotion.run(reduce, Motion.quick) { asking = nil }
            }
            .accessibilityHint("Keeps \(w.name) waiting")
        }
    }

    /// A coin a month, Hold to set aside (Hold when it's bought once it's full), then Edit, Bought
    /// already and Remove, and both votes.
    private func savingCard(_ L: Ledger, _ p: Planned) -> some View {
        let m = L.money
        let c: WantCoins = WantList.coins(p, nowYm: L.calendarYm)
        return VStack(spacing: 14) {
            if c.count > 0 {
                MacWantCoinRow(coins: c, money: m, max: narrow ? 4 : 5) {
                    MacWantMoves.takeBack(p, L, store)
                }
            } else {
                Text("Add a price to start saving.").font(.geist(13)).foregroundStyle(Tok.sub)
            }
            if c.isFull {
                HoldButton("Hold when it’s bought", doneTitle: "Hold when it’s bought", done: false, kind: .primary,
                           full: true, voiceLabel: "Mark \(p.name) bought, \(m.f(p.cost))", height: 52) {
                    MacWantMoves.buy(.saving(p, cat: L.catOr("shopping")), L, store, router)
                }
                .help("Hold, or press Return: opens Log spending with it filled in")
            } else if c.nextAside >= 0.005 {
                let put: Double = c.nextAside
                HoldButton("Hold to set aside \(m.num(put))", doneTitle: "Hold to set aside \(m.num(put))", done: false,
                           kind: .primary, full: true, voiceLabel: "Set aside \(m.f(put)) for \(p.name)", height: 52) {
                    MacWantMoves.aside(p, L, store)
                }
                .help("Hold, or press Return")
            }
            FlowRow(spacing: 8) {
                GlowButton("Edit", kind: .outline, height: 36, fontSize: 13, hPad: 12) {
                    router.open(.plan(.wantEdit(p.id)))
                }
                .accessibilityHint("Changes the name, price, months, need or want, note or jar, in the side panel")
                if !c.isFull {
                    GlowButton("Bought already", kind: .outline, height: 36, fontSize: 13, hPad: 12) {
                        MacWantMoves.buy(.saving(p, cat: L.catOr("shopping")), L, store, router)
                    }
                    .accessibilityHint("Opens Log spending with it filled in")
                }
                GlowButton("Remove", kind: .outline, height: 36, fontSize: 13, hPad: 12) {
                    MacWantMoves.remove(saving: p, store)
                }
                .accessibilityHint("Takes it off the list")
            }
            HStack(spacing: 8) {
                Text("You both vote").font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MacWantVote(name: L.household.nameA, yes: p.A) { store.vote(p, who: .a) }
                MacWantVote(name: L.household.nameB, yes: p.B) { store.vote(p, who: .b) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("You both vote")
        }
        .frame(maxWidth: .infinity)
        .macPlanCard(vertical: 16, horizontal: 16)
    }

    private func boughtCard(_ L: Ledger, _ b: BoughtWant) -> some View {
        let tx: Tx? = b.tx.flatMap { id in L.tx.first { $0.id == id } }
        return VStack(spacing: 12) {
            Text("✓ Logged in \(L.categoryName(b.cat))").font(.geist(15, .semibold)).foregroundStyle(MacPlanInk.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(Capsule().fill(MacPlanInk.okGradient))
            if let tx {
                GlowButton("See the entry", kind: .glass, full: true, height: 44, fontSize: 14) { router.edit(tx) }
                    .accessibilityHint("Opens the entry to change or delete it")
            }
        }
        .frame(maxWidth: .infinity)
        .macPlanCard(vertical: 16, horizontal: 16)
    }

    /// "Let go in December": what stayed yours over "stayed yours", and a striped block per thing
    /// let go. Only letting go counts.
    private func stayedCard(_ L: Ledger) -> some View {
        let m = L.money
        let ym = L.calendarYm
        let gone: [WaitItem] = WaitList.letGo(L.household, ym: ym)
        let total: Double = WantList.stayedYours(L.household, ym: ym)
        let top: Double = max(1, gone.map(\.amt).max() ?? 1)
        let heights: [CGFloat] = gone.suffix(6).map { (i: WaitItem) -> CGFloat in 20 + 30 * CGFloat(max(0, i.amt) / top) }
        let month: String = DateKit.monthName(ym)
        let count: String = gone.count == 1 ? "1 thing" : "\(gone.count) things"
        let aria: String = gone.isEmpty ? "Let go in \(month): nothing yet" : "Let go in \(month): \(count), \(m.f(total)) stayed yours"
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Let go in \(month)")
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(m.num(total)).font(.geist(32, .semibold)).tracking(em: -0.03, size: 32)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text(gone.isEmpty ? "nothing let go yet" : "stayed yours").font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                        MacWantPileBlock().frame(width: 28, height: h)
                    }
                }
                .macAnimation(Motion.settle, value: heights.count)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macPlanCard(vertical: 18, horizontal: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }
}

// MARK: Pieces

/// Still want it (lime to cyan) or Let it go (pink): the emoji over the words, dark on both.
struct MacWantAnswer: View {
    var yes: Bool
    var icon: String
    var title: String
    var height: CGFloat
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let colors: [Color] = yes ? [MacPlanInk.yesA, MacPlanInk.cyan] : [MacPlanInk.noA, MacPlanInk.noB]
        Button(action: action) {
            VStack(spacing: 8) {
                Text(icon).font(.system(size: 28)).accessibilityHidden(true)
                Text(title).font(.geist(15, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(MacPlanInk.chequeInk)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(shape.fill(LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1))))
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .accessibilityLabel(title)
    }
}

/// A vote: the name, lit with a tick once they've said yes.
struct MacWantVote: View {
    var name: String
    var yes: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if yes { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)) }
                Text(name).font(.geist(13, .medium)).lineLimit(1)
            }
            .foregroundStyle(yes ? MacPlanInk.pickInk : Tok.text)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background {
                if yes {
                    Capsule().fill(MacPlanInk.picked)
                } else {
                    Capsule().fill(MacPlanInk.wash).overlay(Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(yes ? "\(name) said yes" : "\(name) hasn’t said yes")
        .accessibilityHint(yes ? "Takes back the yes" : "Says yes")
        .accessibilityAddTraits(yes ? .isSelected : [])
    }
}

/// − "300 a month" over "Ready in Mar" +.
struct MacWantMonthsRow: View {
    var amount: Double
    @Binding var months: Int
    var nowYm: String
    var money: Money
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let plan = WantList.plan(amount: amount, months: months, nowYm: nowYm)
        let per: String = amount >= 0.005 ? "\(money.num(plan.monthly)) a month" : "Set a price first"
        let ready: String = "Ready in \(DateKit.monthName(plan.month, short: true))"
        let spoken: String = amount >= 0.005
            ? "\(money.f(plan.monthly)) a month, ready in \(DateKit.monthName(plan.month))"
            : "Set a price first, ready in \(DateKit.monthName(plan.month))"
        HStack(spacing: 10) {
            RoundButton(icon: "minus", label: "One month less", size: 38) { step(-1) }
                .disabled(months <= WantList.monthRange.lowerBound)
                .opacity(months <= WantList.monthRange.lowerBound ? 0.42 : 1)
            VStack(spacing: 3) {
                Text(per).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.numericText())
                Text(ready).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityAdjustableAction { dir in
                if dir == .increment { step(1) } else if dir == .decrement { step(-1) }
            }
            RoundButton(icon: "plus", label: "One month more", size: 38) { step(1) }
                .disabled(months >= WantList.monthRange.upperBound)
                .opacity(months >= WantList.monthRange.upperBound ? 0.42 : 1)
        }
    }

    private func step(_ d: Int) {
        let next: Int = min(WantList.monthRange.upperBound, max(WantList.monthRange.lowerBound, months + d))
        MacMotion.run(reduce, Motion.quick) { months = next }
    }
}

/// A coin a month over its month: filled (lime to cyan, a tick; click to take the newest back out)
/// or to go (dashed, with what goes in). More than fit: the newest filled and the next ones, with
/// how many more on each side.
struct MacWantCoinRow: View {
    var coins: WantCoins
    var money: Money
    var most: Int
    var takeBack: () -> Void

    init(coins: WantCoins, money: Money, max most: Int, takeBack: @escaping () -> Void) {
        self.coins = coins; self.money = money; self.most = most; self.takeBack = takeBack
    }

    var body: some View {
        let w = coins.window(most)
        HStack(alignment: .top, spacing: 10) {
            if w.before > 0 { more("+\(w.before)", "\(w.before) more set aside before") }
            ForEach(w.coins) { (c: WantCoin) in
                coin(c).id("\(c.id)-\(c.filled)")
                    .macTransition(.asymmetric(insertion: .offset(y: -30).combined(with: .opacity), removal: .opacity))
            }
            if w.after > 0 { more("+\(w.after)", "\(w.after) more to go") }
        }
        .frame(maxWidth: .infinity)
        .macAnimation(Motion.bounce, value: coins.filled)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Months set aside, \(coins.filled) of \(coins.count)")
    }

    @ViewBuilder
    private func coin(_ c: WantCoin) -> some View {
        let month: String = DateKit.monthName(c.month, short: true)
        let spoken: String = c.filled
            ? "\(DateKit.monthName(c.month)), \(money.f(c.amount)) set aside"
            : "\(DateKit.monthName(c.month)), \(money.f(c.amount)) still to set aside"
        if c.filled {
            Button(action: takeBack) { face(c, month: month) }
                .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
                .help("Take the newest coin back out")
                .accessibilityLabel(spoken)
                .accessibilityHint("Takes the newest coin back out")
        } else {
            face(c, month: month)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private func face(_ c: WantCoin, month: String) -> some View {
        VStack(spacing: 6) {
            ZStack {
                if c.filled {
                    Circle().fill(RadialGradient(stops: [Gradient.Stop(color: Color(hex: 0xF1FFD6), location: 0),
                                                         Gradient.Stop(color: MacPlanInk.lime, location: 0.5),
                                                         Gradient.Stop(color: MacPlanInk.cyan, location: 1)],
                                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 2))
                        .shadow(color: MacPlanInk.ringGlow, radius: 7)
                    Text("✓").font(.geist(14, .semibold)).foregroundStyle(MacPlanInk.chequeInk)
                } else {
                    Circle().strokeBorder(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    Text(money.num(c.amount)).font(.geist(11, .semibold)).foregroundStyle(Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                }
            }
            .frame(width: 42, height: 42)
            Text(month).font(.geist(12, .medium)).foregroundStyle(c.filled ? Tok.text : Tok.sub)
        }
        .frame(minWidth: 42)
        .contentShape(Rectangle())
    }

    private func more(_ text: String, _ spoken: String) -> some View {
        Text(text).font(.geist(12, .medium)).foregroundStyle(Tok.sub)
            .frame(minWidth: 24, minHeight: 42)
            .accessibilityLabel(spoken)
    }
}

/// Buy it now's jar check: "Comes from" over the jar (pick another), "✓ Fits" or "79 short", and
/// what's left now and after on one bar.
struct MacWantJarCard: View {
    var L: Ledger
    var item: WaitItem
    var fit: WaitFit
    var setCategory: (String) -> Void

    var body: some View {
        let m = L.money
        let now: Double = fit.hasLimit ? max(0, min(1, fit.left / fit.avail)) : 0
        let after: Double = fit.hasLimit ? max(0, min(1, fit.after / fit.avail)) : 0
        let aria: String = fit.fits
            ? "\(fit.jar) jar, \(m.f(fit.left)) now, \(m.f(fit.after)) after"
            : "\(fit.jar) jar, \(m.f(fit.left)) now, \(m.f(fit.short)) short"
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    Cap("Comes from")
                    categoryMenu
                }
                Spacer(minLength: 8)
                pill
            }
            if fit.hasLimit {
                VStack(alignment: .leading, spacing: 8) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(MacPlanInk.wash).overlay(Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1))
                            Capsule().fill(Color(hex: 0xF3BE64, opacity: 0.55))
                                .frame(width: g.size.width * CGFloat(now))
                            Capsule().fill(LinearGradient(colors: [Color(hex: 0xDDF7A6), Color(hex: 0x7FD9EA)],
                                                          startPoint: .leading, endPoint: .trailing))
                                .frame(width: g.size.width * CGFloat(after))
                        }
                    }
                    .frame(height: 22)
                    .macAnimation(Motion.grow, value: after)
                    HStack {
                        tag(m.num(fit.left), "now", color: Tok.text)
                        Spacer(minLength: 8)
                        tag(m.num(fit.after), "after", color: fit.after < -0.005 ? Tok.hot : Tok.text)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
            } else {
                Text("No limit on \(fit.jar) this month, so there's nothing to go over.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macPlanCard(vertical: 18, horizontal: 18)
    }

    private func tag(_ big: String, _ small: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(big).font(.geist(20, .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
            Text(small).font(.geist(12)).foregroundStyle(Tok.sub)
        }
    }

    private var categoryMenu: some View {
        Menu {
            ForEach(L.rows) { (r: BudgetRow) in
                Button { setCategory(r.id) } label: {
                    if r.id == item.cat {
                        Label(r.name, systemImage: "checkmark")
                    } else {
                        Text("\(Catalog.emoji(r.id)) \(r.name)")
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(fit.icon).font(.system(size: 18))
                Text(fit.jar).font(.geist(19, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                LineGlyph(name: "chevron.down", size: 13, weight: 2.4).foregroundStyle(Tok.sub)
            }
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Pick the jar it comes from")
        .accessibilityLabel("Comes from \(fit.jar)")
        .accessibilityHint("Picks the jar it comes from")
    }

    private var pill: some View {
        let m = L.money
        let text: String = !fit.hasLimit ? "No limit" : (fit.fits ? "✓ Fits" : "\(m.num(fit.short)) short")
        let warm: Bool = !fit.fits
        return Text(text)
            .font(.geist(13, .semibold))
            .foregroundStyle(warm ? MacPlanInk.warnText : MacPlanInk.ink)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 12).frame(height: 28)
            .background(Capsule().fill(warm ? MacPlanInk.warnGradient : MacPlanInk.okGradient))
            .accessibilityLabel(warm ? "\(m.f(fit.short)) short" : (fit.hasLimit ? "Fits" : "No limit"))
    }
}

/// A block of the let-go pile: mint stripes.
struct MacWantPileBlock: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 6)), with: .color(MacPlanInk.pileA))
                ctx.fill(Path(CGRect(x: 0, y: y + 6, width: size.width, height: 2)), with: .color(MacPlanInk.pileB))
                y += 8
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: Moves

/// What Want to buy shares with its side panels: the Undo bar and the buy waiting on Log spending.
@MainActor
@Observable
final class MacWantDesk {
    static let shared = MacWantDesk()
    var undo: MacPlanUndo?
    /// What Log spending is buying from the list (saving the entry puts it on the Bought list).
    var buying: WantBuy?
    /// The entries there were when Log spending opened for it.
    var before: Set<String> = []
    var asks = 0
    /// A thing to show on the right (one just added).
    var pick: String?
}

/// What the buttons on Want to buy do: the writes (`HouseholdStore.writeWants` and friends, field
/// by field) and the Undo bar. Logging a spend never offers Undo (the entry has its own).
@MainActor
enum MacWantMoves {
    private static var desk: MacWantDesk { MacWantDesk.shared }

    private static func offer(_ text: String, hint: String, _ run: @escaping () -> Void) {
        desk.undo = MacPlanUndo(text: text, hint: hint, run: run)
    }

    /// Log spending, filled in with the thing (its price, name and jar); saving it puts the thing on
    /// the Bought list (`landed`).
    static func buy(_ w: WantBuy, _ L: Ledger, _ store: HouseholdStore, _ router: MacRouter) {
        let cat: String = L.catOr(w.cat)
        var item: WantBuy = w
        item.cat = cat
        desk.buying = item
        desk.before = Set(store.tx.map(\.id))
        desk.asks += 1
        router.add(TxPreset(type: .expense, name: w.name, amt: w.amt >= 0.005 ? w.amt : nil, cat: cat))
    }

    /// The entry Log spending saved for the thing it's buying, once it's here: the Bought record.
    static func landed(_ store: HouseholdStore) {
        guard let w = desk.buying else { return }
        let fresh: [Tx] = store.tx.filter { !desk.before.contains($0.id) && $0.type == .expense }
        guard !fresh.isEmpty else { return }
        let t: Tx? = fresh.first { $0.name == w.name } ?? (fresh.count == 1 ? fresh.first : nil)
        guard let t else { return }
        desk.buying = nil
        bought(w, entry: t, store)
    }

    /// The Bought record (what was logged, on the entry's day); it comes off Waiting or Saving up.
    static func bought(_ w: WantBuy, entry t: Tx, _ store: HouseholdStore) {
        let rec: BoughtWant = w.bought(entry: t, by: store.me)
        store.writeWants(fields: ["wantBought.\(w.id)": rec.fields],
                         remove: w.source == .waiting ? ["waitList.\(w.id)"] : [],
                         deletePlanned: w.source == .saving ? w.id : nil)
        AccessibilityNotification.Announcement("\(w.name) is on the Bought list").post()
    }

    /// Let it go: on record for the month (stayed yours); Undo puts it back.
    static func letGo(_ w: WaitItem, _ L: Ledger, _ store: HouseholdStore) {
        let id: String = w.id
        store.updateHousehold(["waitList.\(id).gone": L.todayIso])
        offer("Let go, \(L.money.num(w.amt)) stays yours", hint: "Puts \(w.name) back on the list") {
            store.removeHouseholdFields(["waitList.\(id).gone"])
        }
    }

    /// "Wait 2 more days": two days from today, or from its day if that's still ahead.
    static func waitMore(_ w: WaitItem, _ L: Ledger, _ store: HouseholdStore) {
        let id: String = w.id
        let was: String = w.due
        let next: String = WaitList.again(w, today: L.todayIso)
        store.updateHousehold(["waitList.\(id).due": next])
        let day: String = WaitList.dayWord(next, today: L.todayIso)
        offer("Asking \(day == "today" ? "today" : "on " + day)", hint: "Puts its day back") {
            store.updateHousehold(["waitList.\(id).due": was])
        }
    }

    /// Remove something waiting: gone, never counted as kept. Undo puts it back as it was.
    static func remove(waiting w: WaitItem, _ store: HouseholdStore) {
        let id: String = w.id
        let back: [String: Any] = WantList.fields(w)
        store.removeHouseholdFields(["waitList.\(id)"])
        offer("\(w.name) removed", hint: "Puts \(w.name) back on the list") {
            store.updateHousehold(["waitList.\(id)": back])
        }
    }

    /// Remove something being saved up for. Undo writes it back (same id, what's put away), merged
    /// into it if it's somehow there again.
    static func remove(saving p: Planned, _ store: HouseholdStore) {
        let keep: Planned = p
        store.deletePlanned(p.id)
        offer("\(p.name) removed", hint: "Puts \(p.name) back on the list") {
            store.writeWants(save: keep, merge: true)
        }
    }

    /// Save up: the same thing (id, picture, price, jar) saved up for over `months`. Undo puts it back
    /// on the wait list.
    static func saveUp(_ w: WaitItem, months: Int, _ L: Ledger, _ store: HouseholdStore) {
        let p: Planned = WantList.saving(from: w, months: months, nowYm: L.calendarYm, me: store.me)
        let id: String = w.id
        let back: [String: Any] = WantList.fields(w)
        store.writeWants(remove: ["waitList.\(id)"], save: p)
        offer("Moved to saving up", hint: "Puts \(w.name) back on the wait list") {
            store.writeWants(fields: ["waitList.\(id)": back], deletePlanned: id)
        }
    }

    /// Hold to set aside: the next coin in. Undo takes it back out.
    static func aside(_ p: Planned, _ L: Ledger, _ store: HouseholdStore) {
        guard let q = WantList.afterAside(p, nowYm: L.calendarYm) else { return }
        let put: Double = max(0, (q.saved ?? 0) - max(0, p.saved ?? 0))
        let money = L.money
        store.writeWants(update: (id: p.id, fields: coinFields(q, L)))
        let undo: [String: Any] = undoFields(p, q, L)
        let id: String = p.id
        offer("\(money.num(put)) set aside", hint: "Takes the \(money.f(put)) back out") {
            guard stillSaving(id, store) else { return }
            store.writeWants(update: (id: id, fields: undo))
        }
    }

    /// A filled coin clicked: the newest coin back out. Undo puts it back in.
    static func takeBack(_ p: Planned, _ L: Ledger, _ store: HouseholdStore) {
        guard let q = WantList.afterTakeBack(p, nowYm: L.calendarYm) else { return }
        let out: Double = max(0, max(0, p.saved ?? 0) - (q.saved ?? 0))
        let money = L.money
        store.writeWants(update: (id: p.id, fields: coinFields(q, L)))
        let undo: [String: Any] = undoFields(p, q, L)
        let id: String = p.id
        offer("\(money.num(out)) taken back out", hint: "Puts the \(money.f(out)) back") {
            guard stillSaving(id, store) else { return }
            store.writeWants(update: (id: id, fields: undo))
        }
    }

    /// Still being saved up for (not bought or removed, here or on the other phone).
    private static func stillSaving(_ id: String, _ store: HouseholdStore) -> Bool {
        store.planned.contains { $0.id == id }
    }

    private static func coinFields(_ q: Planned, _ L: Ledger) -> [String: Any] {
        ["saved": q.saved ?? 0, "monthly": q.monthly ?? 0, "month": q.month ?? L.calendarYm]
    }

    private static func undoFields(_ p: Planned, _ q: Planned, _ L: Ledger) -> [String: Any] {
        ["saved": max(0, p.saved ?? 0), "month": p.month ?? q.month ?? L.calendarYm]
    }

    /// Edit on something waiting. Undo puts back what it was.
    static func edit(waiting w: WaitItem, name: String, icon: String, price: Double, length: WaitLength, cat: String,
                     _ L: Ledger, _ store: HouseholdStore) {
        var e: WaitItem = WantList.edited(w, name: name, amt: price, length: length, cat: cat,
                                          payday: StudioPlan.payday(L.household))
        e.icon = icon
        guard e != w else { return }
        let id: String = w.id
        let back: [String: Any] = WantList.fields(w)
        store.updateHousehold(["waitList.\(id)": WantList.fields(e)])
        offer("Saved", hint: "Puts \(w.name) back as it was") {
            store.updateHousehold(["waitList.\(id)": back])
        }
    }

    /// Edit on something being saved up for: a new price or months replan its coin. Only what
    /// changed is written, so a partner's newer vote or coin is never written over. Undo puts back
    /// what it was.
    static func edit(saving p: Planned, name: String, icon: String, price: Double, months: Int, kind: String?, note: String,
                     cat: String, _ L: Ledger, _ store: HouseholdStore) {
        let start: Int = WantList.monthsToGo(p, nowYm: L.calendarYm)
        var q: Planned = p
        if abs(price - p.cost) >= 0.005 || months != start {
            q = WantList.replanned(p, cost: price, months: months, nowYm: L.calendarYm)
        }
        let n: String = name.trimmingCharacters(in: .whitespacesAndNewlines)
        q.name = n.isEmpty ? p.name : n
        q.icon = icon
        q.cat = cat
        if let k = kind { q.kind = k }
        let trimmed: String = note.trimmingCharacters(in: .whitespacesAndNewlines)
        q.note = trimmed.isEmpty ? nil : trimmed
        guard q != p else { return }
        let id: String = p.id
        let forward = WantList.changes(from: p, to: q)
        let back = WantList.changes(from: q, to: p)
        store.writeWants(update: (id: id, fields: forward.set), clear: forward.clear)
        offer("Saved", hint: "Puts \(p.name) back as it was") {
            guard stillSaving(id, store) else { return }
            store.writeWants(update: (id: id, fields: back.set), clear: back.clear)
        }
    }

    /// Add › Wait first: parked today.
    static func addWaiting(name: String, icon: String, price: Double, cat: String, length: WaitLength,
                           _ L: Ledger, _ store: HouseholdStore) {
        let id: String = WantList.newId("w")
        let w: WaitItem = WantList.newWaiting(id: id, name: name, icon: icon, amt: price, cat: cat, length: length,
                                              today: L.todayIso, payday: StudioPlan.payday(L.household), me: store.me)
        store.updateHousehold(["waitList.\(id)": WantList.fields(w)])
        MacWantDesk.shared.pick = id
        AccessibilityNotification.Announcement("\(name) is on ice. It asks again \(WaitList.dayWord(w.due, today: L.todayIso))").post()
    }

    /// Add › Save up.
    static func addSaving(name: String, icon: String, price: Double, cat: String, months: Int,
                          _ L: Ledger, _ store: HouseholdStore) {
        let p: Planned = WantList.newSaving(name: name, icon: icon, amt: price, cat: cat, months: months,
                                            nowYm: L.calendarYm, me: store.me)
        store.writeWants(save: p)
        AccessibilityNotification.Announcement("Saving up for \(name)").post()
    }
}
