import SwiftUI

// Plan ahead › Want to buy (Round 28: Fix28Want and Fix28WantPaper; its pages are Fix28Wait for
// something waiting and Fix28Buy for something being saved up for, built once, here).
//
// One list in place of Planned buys and the Wait list, as three cards: ❄️ Waiting (the prices on
// hold), 🫙 Saving up ("1,680 put away") and ✅ Bought (this month's, with what they came to). Each
// thing is a tile: its picture (in colour from the bottom as it fills, for saving up), its price
// and a word under it ("Today", "2 days left", "Payday"; "1,200 in", "Ready"; "Dec 3"), a tick
// once it's ready or bought. Under the cards: what was let go this month and "stayed yours".
// The rules, and where each part is kept, are `WantList` (Model/WantList.swift).
//
// A thing's page: the stage (❄️ Waiting, 🫙 Saving, ✅ Bought), the big picture card with its price
// (or what's put away "of" the price), then
// - Waiting (Fix28Wait): Still want it and Let it go, then Edit, Bought it anyway and Remove, and
//   Wait 2 more days (Wait26). Still want it asks: buy now (Wait26's jar check: what's left in its
//   jar now and after; Hold when it's bought opens Log spending filled in) or save up (how many
//   months; too big for its jar starts at one, ready next month).
// - Saving up (Fix28Buy): a coin a month (tap a filled one to take it back out), Hold to set aside
//   the next coin, or Mark it bought once it's full; Edit, Bought already and Remove; both votes
//   (kept from Plan ahead's planned buys, which the Mac shows too).
// - Bought: See the entry.
// Every change but logging a spend offers the one Undo bar (Fix28Undo). Log spending never shows
// the list; Mark it bought, Bought already and Bought it anyway open it filled in, as Wait26's
// Hold when it's bought did, and saving the entry puts the thing on the Bought list.
//
// Open Duo: the list left (title, + Add), the picked thing right ("Want to buy" over its name).
// Folded and upright: the list; a tile opens the thing as its own page (`Route.wantItem`), and if
// it goes (let go, removed, here or on the other phone) the page goes back to the list. Reduce
// Motion: the snowflakes stay still and coins don't drop.

// MARK: Look

/// Fix28Want's own colours (Night, Paper).
enum WantInk {
    /// --zw, --zl, --zg
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    static let faintEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// --za: the accent (a done step's ring).
    static let accent = Color.dyn(0x9FE8CF, 0x1B6B52)
    /// A picked tile's ring: #D8F59A; Paper #1B6B52.
    static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    /// Lime to cyan (the ticks, the stage's step, Undo).
    static let lime = Color(hex: 0xD8F59A)
    static let cyan = Color(hex: 0x8FE3F0)
    /// The dark ink on the pastel buttons and coins.
    static let ink = Color(hex: 0x14231C)
    static let tickInk = Color(hex: 0x08110D)
    /// A waiting tile: rgba(205,240,255,.34) → rgba(120,190,230,.12), edge rgba(190,232,255,.45);
    /// Paper #F2FBFF → #CBE9F7, edge rgba(60,140,180,.3).
    static let iceTileA = Color.dyn(0xCDF0FF, 0xF2FBFF, night: 0.34, paper: 1)
    static let iceTileB = Color.dyn(0x78BEE6, 0xCBE9F7, night: 0.12, paper: 1)
    static let iceEdge = Color.dyn(0xBEE8FF, 0x3C8CB4, night: 0.45, paper: 0.3)
    /// The waiting card: rgba(205,240,255,.3) → rgba(90,160,205,.14) → rgba(20,40,55,.5);
    /// Paper #F7FDFF → #CFEAF7.
    static let iceCardA = Color.dyn(0xCDF0FF, 0xF7FDFF, night: 0.3, paper: 1)
    static let iceCardB = Color.dyn(0x5AA0CD, 0xE3F4FB, night: 0.14, paper: 1)
    static let iceCardC = Color.dyn(0x142837, 0xCFEAF7, night: 0.5, paper: 1)
    static let iceCardEdge = Color.dyn(0xBEE8FF, 0x3C8CB4, night: 0.4, paper: 0.3)
    /// Still want it: #E4FFC0 → #8FE3F0; Let it go: #FFE3E4 → #F5A0A4.
    static let yesA = Color(hex: 0xE4FFC0)
    static let noA = Color(hex: 0xFFE3E4)
    static let noB = Color(hex: 0xF5A0A4)
    /// A picked choice: #F2FFF9 → #BDEFD9, ink #0B120F.
    static let pickA = Color(hex: 0xF2FFF9)
    static let pickB = Color(hex: 0xBDEFD9)
    static let pickInk = Color(hex: 0x0B120F)
    /// A filled coin: #F1FFD6 → #D8F59A → #8FE3F0, glowing rgba(190,245,170,.4).
    static let coinA = Color(hex: 0xF1FFD6)
    static let coinGlow = Color(hex: 0xBEF5AA, opacity: 0.4)

    static var tick: LinearGradient { LinearGradient(colors: [lime, cyan], startPoint: .top, endPoint: .bottom) }
    static var picked: LinearGradient { LinearGradient(colors: [pickA, pickB], startPoint: .top, endPoint: .bottom) }
}

/// The three page sizes on the boards.
enum WantSize {
    case duo, fold, up

    /// A tile: 112 tall open, 104 folded, 128 upright; its picture 42, 38, 50.
    var tileHeight: CGFloat { self == .duo ? 112 : (self == .fold ? 104 : 128) }
    var tilePicture: CGFloat { self == .duo ? 42 : (self == .fold ? 38 : 50) }
    /// The big picture: 70 open, 88 folded, 130 upright.
    var bigPicture: CGFloat { self == .duo ? 70 : (self == .fold ? 88 : 130) }
    /// Still want it / Let it go: 92 (upright 104).
    var answerHeight: CGFloat { self == .up ? 104 : 92 }
}

/// One thing on the list, whichever part it's in.
struct WantThing: Identifiable, Equatable {
    let id: String
    let state: WantState
    let name: String
    let icon: String
    /// Its price.
    let price: Double
    /// Its jar (a budget category id).
    let cat: String
    var wait: WaitItem? = nil
    var plan: Planned? = nil
    var bought: BoughtWant? = nil

    static func waiting(_ w: WaitItem) -> WantThing {
        WantThing(id: w.id, state: .waiting, name: w.name, icon: w.icon, price: max(0, w.amt), cat: w.cat, wait: w)
    }

    static func saving(_ p: Planned, jar: String) -> WantThing {
        WantThing(id: p.id, state: .saving, name: p.name, icon: WantList.icon(p), price: max(0, p.cost),
                  cat: WantList.jar(p, fallback: jar), plan: p)
    }

    static func bought(_ b: BoughtWant) -> WantThing {
        WantThing(id: b.id, state: .bought, name: b.name, icon: b.icon, price: max(0, b.amt), cat: b.cat, bought: b)
    }
}

/// The list's three parts, from the ledger.
struct WantLists {
    let waiting: [WantThing]
    let saving: [WantThing]
    let bought: [WantThing]

    var all: [WantThing] { waiting + saving + bought }
    var isEmpty: Bool { waiting.isEmpty && saving.isEmpty && bought.isEmpty }

    init(_ L: Ledger) {
        let jar: String = L.catOr("shopping")
        waiting = WantList.waiting(L.household).map { WantThing.waiting($0) }
        saving = WantList.saving(L.planned).map { WantThing.saving($0, jar: jar) }
        bought = WantList.bought(L.household, ym: L.calendarYm).map { WantThing.bought($0) }
    }

    func find(_ id: String) -> WantThing? { all.first { $0.id == id } }
}

/// Edit's draft (Fix28Want's ".ef" card).
struct WantDraft: Equatable {
    var name = ""
    var priceText = ""
    var icon = "🛍️"
    var length: WaitLength = .twoDays
    var months = 2
    var cat = "shopping"
    /// Saving up (kept from Plan ahead's planned buys): "need" or "want" (nil: never set, shown
    /// as want and kept as it was unless picked), and the note.
    var kind: String?
    var note = ""

    var price: Double { max(0, parseAmount(priceText) ?? 0) }
}

// MARK: Page

/// Plan ahead › Want to buy, and one thing on its own page (`item`, folded and upright).
@MainActor
struct WantListView: View {
    /// `Route.wantItem`: this thing on its own page (folded and upright; picked on the open Duo).
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The picked thing on the open Duo (nil: the first).
    @State private var selected: String?
    /// "Still want it" was tapped on this thing: the page asks buy now or save up.
    @State private var asking: String?
    /// Save up's months while it asks.
    @State private var saveMonths = 2
    /// Edit is open on this thing.
    @State private var editing: String?
    @State private var draft = WantDraft()
    @State private var tidied = false
    @FocusState private var typing: WantEditField?

    init(item: String? = nil) {
        self.item = item
        _selected = State(initialValue: item)
    }

    private var wide: Bool { router.isWide && !halfPane }
    private var size: WantSize { wide ? .duo : (railShown ? .fold : .up) }

    var body: some View {
        if let L = store.ledger() {
            let lists = WantLists(L)
            // This thing's page while it's gone (folded or upright): back to the list.
            let gone: Bool = !wide && item.map { lists.find($0) == nil } == true
            ZStack {
                if let id = item, !wide, let x = lists.find(id) {
                    ItemPage(cap: "Want to buy", title: x.name, spacing: 12) {
                        detail(L, x)
                    }
                } else {
                    page(L, lists)
                }
            }
            // Fix 27: Want to buy's own light, on the list and a thing's page.
            .environment(\.pageGlow, .want)
            .onAppear {
                if gone { leaveItem() }
                tidy(L)
            }
            .onChange(of: gone) { _, now in
                if now { leaveItem() }
            }
        }
    }

    /// Off this thing's page, once (only when it's the page on top).
    private func leaveItem() {
        if let item, router.path.last == Route.wantItem(item) { router.back() }
    }

    /// Let-go and bought records from before last month go (once per visit).
    private func tidy(_ L: Ledger) {
        guard !tidied else { return }
        tidied = true
        let old: [String] = WaitList.stale(L.household, today: L.todayIso).map { "waitList.\($0)" }
            + WantList.staleBought(L.household, today: L.todayIso).map { "wantBought.\($0)" }
        if !old.isEmpty { store.removeHouseholdFields(old) }
    }

    // MARK: Layout

    private func page(_ L: Ledger, _ lists: WantLists) -> some View {
        let cur: WantThing? = wide ? current(lists) : nil
        return Way25Panes(title: "Want to buy", cap: "Plan ahead") {
            GlowButton("Add", icon: "plus", kind: .glass, compact: true, height: 44, fontSize: 14, hPad: 16) { openAdd() }
                .accessibilityLabel("Add something")
                .accessibilityHint("Opens a new thing to want: wait first, save up, or buy now")
        } left: {
            listColumn(L, lists, picked: cur?.id)
        } right: {
            if wide {
                rightPane(L, cur)
            }
        }
    }

    private func current(_ lists: WantLists) -> WantThing? {
        if let id = selected, let x = lists.find(id) { return x }
        return lists.all.first
    }

    private func openAdd() {
        withAnimation(Motion.pick(reduce)) { router.open(.wantAdd) }
    }

    /// Open Duo: shows it on the right. Folded and upright: opens it as its own page.
    private func pick(_ id: String) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                selected = id
                asking = nil
                editing = nil
            }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.wantItem(id)) }
        }
    }

    /// The Undo bar belongs to the list (and the pages opened over it), so it stays when a thing
    /// that was let go or removed takes its page away.
    private var listScope: [Route] {
        var p: [Route] = router.path
        while case .wantItem? = p.last { p.removeLast() }
        return p
    }

    // MARK: The list

    @ViewBuilder
    private func listColumn(_ L: Ledger, _ lists: WantLists, picked: String?) -> some View {
        let m = L.money
        let gone: [WaitItem] = WaitList.letGo(L.household, ym: L.calendarYm)
        VStack(alignment: .leading, spacing: 14) {
            if lists.isEmpty {
                emptyCard.rise(0)
            }
            if !lists.waiting.isEmpty {
                let total: Double = WantList.waitingTotal(lists.waiting.compactMap(\.wait))
                section(L, icon: "❄️", title: "Waiting", sum: m.num(total), spokenSum: m.f(total) + " on hold",
                        things: lists.waiting, picked: picked)
                    .rise(0)
            }
            if !lists.saving.isEmpty {
                let put: Double = WantList.savedTotal(lists.saving.compactMap(\.plan))
                section(L, icon: "🫙", title: "Saving up", sum: "\(m.num(put)) put away", spokenSum: m.f(put) + " put away",
                        things: lists.saving, picked: picked)
                    .rise(1)
            }
            if !lists.bought.isEmpty {
                let total: Double = WantList.boughtTotal(lists.bought.compactMap(\.bought))
                section(L, icon: "✅", title: "Bought", sum: m.num(total), spokenSum: m.f(total) + " this month",
                        things: lists.bought, picked: picked)
                    .rise(2)
            }
            if !lists.waiting.isEmpty || !gone.isEmpty {
                stayedCard(L, gone).rise(3)
            }
        }
    }

    /// Nothing on the list yet.
    private var emptyCard: some View {
        EmptyState(icon: "🛍️", title: "Nothing on your list yet",
                   text: "Something you'd like? Put it on ice for a few days first, save up for it a coin a month, or buy it now.",
                   action: (label: "Add something", run: { openAdd() }))
            .glassCard(padding: 22, radius: 34)
    }

    /// ".card.sec": the emoji and title (15/600) with the total at the end (13/500, grey), then
    /// the tiles three across, 9 apart.
    private func section(_ L: Ledger, icon: String, title: String, sum: String, spokenSum: String,
                         things: [WantThing], picked: String?) -> some View {
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 9), count: 3)
        let count: String = things.count == 1 ? "1 thing" : "\(things.count) things"
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(icon).font(.system(size: 18)).accessibilityHidden(true)
                Text(title).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                Text(sum).font(.geist(13, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(count), \(spokenSum)")
            .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: cols, spacing: 9) {
                ForEach(things) { t in
                    tile(L, t, on: t.id == picked)
                }
            }
        }
        .padding(.top, 14).padding(.horizontal, 14).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
        .accessibilityElement(children: .contain)
    }

    /// ".wt": 24 corners; the picture, the price (15/600) and the word under it (12/500, grey),
    /// the tick top right once it's ready or bought; picked: the lime ring.
    private func tile(_ L: Ledger, _ t: WantThing, on: Bool) -> some View {
        let m = L.money
        let info: (word: String, spoken: String, tick: Bool, fill: Double) = tileInfo(L, t)
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let aria: String = "\(t.name), \(m.f(t.price)), \(t.state.title.lowercased()), \(info.spoken)"
        return Button { pick(t.id) } label: {
            VStack(spacing: 5) {
                Spacer(minLength: 0)
                WantPicture(icon: t.icon, fill: info.fill, size: size.tilePicture, still: reduce)
                    .opacity(t.state == .bought ? 0.8 : 1)
                Text(m.num(t.price)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(info.word).font(.geist(12, .medium)).foregroundStyle(Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.bottom, 11).padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: size.tileHeight)
            .background { tileBackground(t.state, shape) }
            .overlay(alignment: .topTrailing) {
                if info.tick { WantTick().padding(8) }
            }
            .overlay {
                if on {
                    shape.strokeBorder(WantInk.ring, lineWidth: 2.5)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint(wide ? "Shows it on the right" : "Opens it")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// The word under a tile, what VoiceOver says for it, whether it has the tick, and how much
    /// of its picture is in colour.
    private func tileInfo(_ L: Ledger, _ t: WantThing) -> (word: String, spoken: String, tick: Bool, fill: Double) {
        let m = L.money
        switch t.state {
        case .waiting:
            let w: String = t.wait.map { WantList.waitWord($0, today: L.todayIso) } ?? ""
            let spoken: String = w == "Today" ? "the wait is over" : (w == "Payday" ? "until payday" : w)
            return (w, spoken, false, 1)
        case .saving:
            let p: Planned? = t.plan
            let saved: Double = max(0, p?.saved ?? 0)
            let full: Bool = t.price >= 0.005 && saved >= t.price - 0.005
            let fill: Double = WantList.pictureFill(saved: saved, cost: t.price)
            if full { return ("Ready", "all of it put away, ready to buy", true, fill) }
            return ("\(m.num(saved)) in", "\(m.f(saved)) put away", false, fill)
        case .bought:
            let day: String = t.bought.map { WaitList.shortDate($0.on) } ?? ""
            return (day, "bought \(day)", true, 1)
        }
    }

    @ViewBuilder
    private func tileBackground(_ state: WantState, _ shape: RoundedRectangle) -> some View {
        if state == .waiting {
            shape.fill(LinearGradient(colors: [WantInk.iceTileA, WantInk.iceTileB],
                                      startPoint: UnitPoint(x: 0.33, y: 0), endPoint: UnitPoint(x: 0.67, y: 1)))
                .overlay(shape.strokeBorder(WantInk.iceEdge, lineWidth: 1))
        } else {
            shape.fill(WantInk.wash)
                .overlay(shape.strokeBorder(WantInk.line, lineWidth: 1))
        }
    }

    /// The Wait board's ".card": "Let go in December", what stayed yours (30/600) over "stayed
    /// yours", and a striped block per thing let go. Only letting go counts.
    private func stayedCard(_ L: Ledger, _ gone: [WaitItem]) -> some View {
        let m = L.money
        let ym = L.calendarYm
        let total: Double = WantList.stayedYours(L.household, ym: ym)
        let top: Double = max(1, gone.map(\.amt).max() ?? 1)
        let heights: [CGFloat] = gone.suffix(6).map { (i: WaitItem) -> CGFloat in 22 + 36 * CGFloat(max(0, i.amt) / top) }
        let month: String = DateKit.monthName(ym)
        let count: String = gone.count == 1 ? "1 thing" : "\(gone.count) things"
        let aria: String = gone.isEmpty ? "Let go in \(month): nothing yet"
            : "Let go in \(month): \(count), \(m.f(total)) stayed yours"
        return HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Let go in \(month)")
                Text(m.num(total)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .padding(.top, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 6) {
                if !heights.isEmpty {
                    WaitPile(heights: heights)
                        .animation(reduce ? nil : Motion.settle, value: heights.count)
                }
                Text(gone.isEmpty ? "nothing let go yet" : "stayed yours").font(.geist(13)).foregroundStyle(Tok.sub)
            }
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    // MARK: A thing

    /// Open Duo's right pane: "Want to buy" over the thing's name, then the thing.
    @ViewBuilder
    private func rightPane(_ L: Ledger, _ cur: WantThing?) -> some View {
        if let x = cur {
            PageTitle(cap: "Want to buy", title: x.name)
                .padding(.horizontal, 4)
            detail(L, x)
        } else {
            PageTitle(cap: "Want to buy", title: "Nothing yet")
                .padding(.horizontal, 4)
            Text("Add something you'd like and choose: wait first, save up, or buy now.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    /// One thing: the open Duo's right pane, or its own page folded and upright.
    @ViewBuilder
    private func detail(_ L: Ledger, _ x: WantThing) -> some View {
        if editing == x.id {
            editCard(L, x)
            editButtons(L, x)
        } else if x.state == .waiting, asking == x.id, let w = x.wait {
            // Fix 21 (Wait26DuoYes, Wait26DuoShort): while it asks, the stage and the picture give
            // way to the jar card at the top, Hold when it's bought right under it.
            askPart(L, w)
        } else {
            WantStage(state: x.state)
            hero(L, x)
            switch x.state {
            case .waiting:
                if let w = x.wait { waitingPart(L, w) }
            case .saving:
                if let p = x.plan { savingPart(L, p, x) }
            case .bought:
                if let b = x.bought { boughtPart(L, b) }
            }
        }
    }

    /// ".card.ih": the picture (in colour from the bottom while it's saved up for), the price
    /// (44/600; saving up: what's in, "of" the price), and the line under it (14, grey). Waiting:
    /// the ice card with two snowflakes drifting (still with Reduce Motion).
    private func hero(_ L: Ledger, _ x: WantThing) -> some View {
        let m = L.money
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        let jar: String = L.categoryName(x.cat)
        var big: String = m.num(x.price)
        var of: String = ""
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
            of = "of \(m.num(x.price))"
            if x.price < 0.005 {
                line = "Add a price to start saving"
            } else if c?.isFull == true {
                line = "Ready to buy"
            } else if let c, let ready = c.readyMonth {
                line = "\(m.num(c.per)) a month, ready in \(DateKit.monthName(ready, short: true))"
            }
            spoken = "\(x.name), \(m.f(saved)) put away of \(m.f(x.price)). \(line)"
        case .bought:
            let day: String = x.bought.map { WaitList.shortDate($0.on) } ?? ""
            line = "Bought \(day) · \(jar)"
            spoken += ", bought \(day), in \(jar)"
        }
        let pad: (top: CGFloat, bottom: CGFloat) = size == .duo ? (16, 14) : (22, 18)
        return VStack(spacing: 0) {
            WantPicture(icon: x.icon, fill: fill, size: size.bigPicture, still: reduce)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(big).font(.geist(44, .semibold)).tracking(em: -0.045, size: 44)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                if !of.isEmpty {
                    Text(of).font(.geist(16, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
                }
            }
            .padding(.top, size == .duo ? 8 : 14)
            Text(line).font(.geist(14)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .padding(.top, pad.top).padding(.horizontal, 18).padding(.bottom, pad.bottom)
        .frame(maxWidth: .infinity)
        .background {
            if x.state == .waiting {
                shape.fill(LinearGradient(stops: [Gradient.Stop(color: WantInk.iceCardA, location: 0),
                                                  Gradient.Stop(color: WantInk.iceCardB, location: 0.6),
                                                  Gradient.Stop(color: WantInk.iceCardC, location: 1)],
                                          startPoint: UnitPoint(x: 0.33, y: 0), endPoint: UnitPoint(x: 0.67, y: 1)))
                    .overlay(shape.strokeBorder(WantInk.iceCardEdge, lineWidth: 1))
            } else {
                GlassCardBackground(radius: 34)
            }
        }
        .overlay {
            if x.state == .waiting {
                GeometryReader { g in
                    WantFlake(still: reduce, late: false)
                        .position(x: g.size.width * 0.12 + 10, y: g.size.height * 0.18 + 10)
                    WantFlake(still: reduce, late: true)
                        .position(x: g.size.width * 0.87 - 10, y: g.size.height * 0.40 + 10)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .animation(reduce ? nil : Motion.grow, value: fill)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isImage)
    }

    // MARK: Waiting (Fix28Wait)

    /// Still want it and Let it go (".yn"), then Edit, Bought it anyway and Remove (".act3"), and
    /// Wait 2 more days (Wait26).
    @ViewBuilder
    private func waitingPart(_ L: Ledger, _ w: WaitItem) -> some View {
        let m = L.money
        HStack(spacing: 10) {
            WantAnswer(yes: true, icon: "🛍️", title: "Still want it", height: size.answerHeight) {
                withAnimation(Motion.pick(reduce, Motion.quick)) {
                    let fit = WaitList.fit(amount: w.amt, cat: w.cat, rows: L.jarRows, household: L.household, billCat: L.parentsBillCat)
                    saveMonths = WantList.saveMonths(fits: fit.fits)
                    asking = w.id
                }
            }
            .accessibilityHint("Asks whether to buy \(w.name) now or save up for it")
            WantAnswer(yes: false, icon: "👋", title: "Let it go", height: size.answerHeight) {
                WantMoves.letGo(w, L, store, router, scope: listScope)
            }
            .accessibilityLabel("Let it go, keep \(m.f(w.amt))")
            .accessibilityHint("Takes \(w.name) off the list. What it costs counts as stayed yours")
        }
        WantActions {
            WantActionButton(icon: "✎", title: "Edit") { startEdit(L, WantThing.waiting(w)) }
                .accessibilityHint("Changes the name, price, wait or jar")
            WantActionButton(icon: "🧾", title: "Bought it anyway") { WantMoves.buy(.waiting(w), L, store, router) }
                .accessibilityHint("Opens Log spending with it filled in. It doesn't count as kept")
            WantActionButton(icon: "🗑", title: "Remove") { WantMoves.remove(waiting: w, store, router, scope: listScope) }
                .accessibilityHint("Takes it off the list. It doesn't count as kept")
        }
        GlowButton("❄️ Wait 2 more days", kind: .glass, full: true, height: 50, fontSize: 15) {
            WantMoves.waitMore(w, L, store, router, scope: listScope)
        }
        .accessibilityLabel("Wait 2 more days")
        .accessibilityHint("Asks about \(w.name) again in 2 days")
    }

    /// After Still want it: the jar card first (the jar it comes from, what's left now and after),
    /// Hold when it's bought right under it, then save up (how many months; Start saving) and Not
    /// now. Too big for what's left: saving up comes first, ready next month to start with.
    @ViewBuilder
    private func askPart(_ L: Ledger, _ w: WaitItem) -> some View {
        let fit = WaitList.fit(amount: w.amt, cat: w.cat, rows: L.jarRows, household: L.household, billCat: L.parentsBillCat)
        let m = L.money
        WantJarCard(L: L, item: w, fit: fit, tall: size == .duo, still: reduce) { cat in
            store.updateHousehold(["waitList.\(w.id).cat": cat])
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Buy \(w.name) now for \(m.f(w.amt)), or save up?")
        if fit.fits {
            HoldButton("Hold when it’s bought", doneTitle: "Hold when it’s bought", done: false, kind: .primary,
                       full: true, voiceLabel: "Log \(w.name), \(m.f(w.amt)), in \(fit.jar)", height: 56) {
                asking = nil
                WantMoves.buy(.waiting(w), L, store, router)
            }
            .accessibilityHint("Opens Log spending with it filled in")
        } else {
            Text("It's \(m.f(fit.short)) more than what's left in \(fit.jar). Save up for it instead.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
        VStack(alignment: .leading, spacing: 10) {
            Cap(fit.fits ? "Or save up" : "Save up")
            WantMonthsRow(amount: w.amt, months: $saveMonths, nowYm: L.calendarYm, money: m)
            GlowButton(fit.fits ? "🫙 Save up instead" : "🫙 Start saving", kind: fit.fits ? .glass : .primary,
                       full: true, height: 52, fontSize: 15) {
                let months: Int = saveMonths
                asking = nil
                WantMoves.saveUp(w, months: months, L, store, router, scope: listScope)
            }
            .accessibilityLabel(fit.fits ? "Save up instead" : "Start saving")
            .accessibilityHint("Moves \(w.name) to saving up, a coin a month")
        }
        .padding(.vertical, 16).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 30) }
        GlowButton("Not now", kind: .glass, full: true, height: 48, fontSize: 15) {
            withAnimation(Motion.pick(reduce, Motion.quick)) { asking = nil }
        }
        .accessibilityHint("Keeps \(w.name) waiting and shows Still want it and Let it go again")
    }

    // MARK: Saving up (Fix28Buy)

    /// The coins, Hold to set aside (or Mark it bought once it's full), then Edit, Bought already
    /// and Remove, and both votes.
    @ViewBuilder
    private func savingPart(_ L: Ledger, _ p: Planned, _ x: WantThing) -> some View {
        let m = L.money
        let c: WantCoins = WantList.coins(p, nowYm: L.calendarYm)
        if c.count > 0 {
            WantCoinRow(coins: c, money: m, still: reduce) {
                WantMoves.takeBack(p, L, store, router, scope: listScope)
            }
        }
        if c.isFull {
            GlowButton("Mark it bought", kind: .primary, full: true, height: 56) {
                WantMoves.buy(.saving(p, cat: L.catOr("shopping")), L, store, router)
            }
            .accessibilityHint("Opens Log spending with it filled in")
        } else if c.nextAside >= 0.005 {
            let put: Double = c.nextAside
            HoldButton("Hold to set aside \(m.num(put))", doneTitle: "Hold to set aside \(m.num(put))", done: false,
                       kind: .primary, full: true, pulse: false,
                       voiceLabel: "Set aside \(m.f(put)) for \(p.name)", height: 56) {
                WantMoves.aside(p, L, store, router, scope: listScope)
            }
        }
        WantActions {
            WantActionButton(icon: "✎", title: "Edit") { startEdit(L, x) }
                .accessibilityHint("Changes the name, price, months or jar")
            if !c.isFull {
                WantActionButton(icon: "🧾", title: "Bought already") {
                    WantMoves.buy(.saving(p, cat: L.catOr("shopping")), L, store, router)
                }
                .accessibilityHint("Opens Log spending with it filled in")
            }
            WantActionButton(icon: "🗑", title: "Remove") { WantMoves.remove(saving: p, store, router, scope: listScope) }
                .accessibilityHint("Takes it off the list")
        }
        votes(L, p)
    }

    /// Kept from Plan ahead's planned buys (the Mac shows them too): each of you says yes.
    private func votes(_ L: Ledger, _ p: Planned) -> some View {
        HStack(spacing: 8) {
            Text("You both vote").font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity, alignment: .leading)
            WantVote(name: L.household.nameA, yes: p.A) { store.vote(p, who: .a) }
            WantVote(name: L.household.nameB, yes: p.B) { store.vote(p, who: .b) }
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("You both vote")
    }

    // MARK: Bought

    @ViewBuilder
    private func boughtPart(_ L: Ledger, _ b: BoughtWant) -> some View {
        if let id = b.tx, let t = L.tx.first(where: { $0.id == id }) {
            GlowButton("See the entry", kind: .glass, full: true, height: 52, fontSize: 16) {
                let month: String = Period.key(t.date, start: L.cycleStart)
                withAnimation(Motion.pick(reduce)) { router.open(.activityItem(account: nil, month: month, tx: t.id)) }
            }
            .accessibilityHint("Opens the entry in Activity")
        }
    }

    // MARK: Edit

    private func startEdit(_ L: Ledger, _ x: WantThing) {
        var d = WantDraft()
        d.name = x.name
        d.priceText = x.price >= 0.005 ? fmt(x.price) : ""
        d.icon = x.icon
        d.cat = x.cat
        if let w = x.wait { d.length = w.length }
        if let p = x.plan {
            d.months = WantList.monthsToGo(p, nowYm: L.calendarYm)
            d.kind = p.kind == "need" || p.kind == "want" ? p.kind : nil
            d.note = p.note ?? ""
        }
        draft = d
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            asking = nil
            editing = x.id
        }
    }

    /// The board's edit card: the picture (tap for another), the name, the price (− 10 +, or type
    /// it), how long it waits (waiting) or the months to go, need or want and the note (saving
    /// up; the last two kept from Plan ahead's planned buys), and its jar.
    private func editCard(_ L: Ledger, _ x: WantThing) -> some View {
        let m = L.money
        return VStack(alignment: .leading, spacing: 0) {
            Menu {
                ForEach(WantList.pictures.map { $0.icon } + WantList.morePictures, id: \.self) { (e: String) in
                    Button(e) { draft.icon = e }
                }
            } label: {
                Text(draft.icon).font(.system(size: 64))
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .contentShape(Rectangle())
            }
            .padding(.bottom, 12)
            .accessibilityLabel("Picture, \(draft.icon)")
            .accessibilityHint("Picks another picture")
            TextField("", text: $draft.name, prompt: Text("What is it?").foregroundStyle(Tok.placeholder))
                .font(.geist(17, .semibold))
                .foregroundStyle(Tok.text)
                .focused($typing, equals: .name)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WantInk.wash))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(WantInk.line, lineWidth: 1))
                .padding(.bottom, 8)
                .accessibilityLabel("Name")
            priceRow(m)
            if x.state == .waiting {
                Cap("Wait for").padding(.horizontal, 4).padding(.top, 14).padding(.bottom, 10)
                HStack(spacing: 8) {
                    ForEach(WaitLength.allCases) { (l: WaitLength) in
                        WantChoice(title: l.label, on: draft.length == l) { draft.length = l }
                            .accessibilityLabel(l == .payday ? "Until payday" : l.label)
                    }
                }
            } else if x.state == .saving {
                Cap("Ready in").padding(.horizontal, 4).padding(.top, 14).padding(.bottom, 10)
                WantMonthsRow(amount: max(0, draft.price - max(0, x.plan?.saved ?? 0)), months: $draft.months,
                              nowYm: L.calendarYm, money: m)
                Cap("Need or want").padding(.horizontal, 4).padding(.top, 14).padding(.bottom, 10)
                HStack(spacing: 8) {
                    WantChoice(title: "Need", on: draft.kind == "need") { draft.kind = "need" }
                    WantChoice(title: "Want", on: draft.kind != "need") { draft.kind = "want" }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Need or want")
                Cap("Note · optional").padding(.horizontal, 4).padding(.top, 14).padding(.bottom, 10)
                TextField("", text: $draft.note, prompt: Text("Colour, size, where to buy").foregroundStyle(Tok.placeholder))
                    .font(.geist(15))
                    .foregroundStyle(Tok.text)
                    .focused($typing, equals: .note)
                    .submitLabel(.done)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(WantInk.wash))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(WantInk.line, lineWidth: 1))
                    .accessibilityLabel("Note, optional")
            }
            Cap("Jar").padding(.horizontal, 4).padding(.top, 14).padding(.bottom, 10)
            jarChoices(L)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 30) }
    }

    /// ".ef": "Price", − the price +, 10 a step; tap the price to type it.
    private func priceRow(_ m: Money) -> some View {
        HStack(spacing: 10) {
            Text("Price").font(.geist(14)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: "\(m.f(10)) less", size: 44) { stepPrice(-10) }
            TextField("", text: $draft.priceText, prompt: Text("0").foregroundStyle(Tok.sub))
                .font(.geist(19, .semibold))
                .foregroundStyle(Tok.text)
                .multilineTextAlignment(.center)
                .keyboardType(.decimalPad)
                .focused($typing, equals: .price)
                .frame(width: 84, height: 44)
                .accessibilityLabel("Price in \(m.currency)")
            RoundButton(icon: "plus", label: "\(m.f(10)) more", size: 44) { stepPrice(10) }
        }
        .padding(.leading, 14).padding(.trailing, 6)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WantInk.wash))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(WantInk.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Price")
    }

    private func stepPrice(_ d: Double) {
        typing = nil
        let next: Double = max(10, draft.price + d)
        draft.priceText = fmt(next)
    }

    /// The jar: Shopping and your own pocket money as chips (the board's two), the jar it's in
    /// when that's another, and More for every other jar.
    private func jarChoices(_ L: Ledger) -> some View {
        let shopping: String = L.catOr("shopping")
        let pocket: String = store.me == .b ? "allowB" : "allowA"
        var quick: [String] = [shopping]
        if L.rows.contains(where: { $0.id == pocket }) { quick.append(pocket) }
        if !quick.contains(draft.cat) { quick.append(draft.cat) }
        return HStack(spacing: 8) {
            ForEach(quick, id: \.self) { (c: String) in
                WantChoice(title: "\(Catalog.emoji(c)) \(c == pocket ? "Pocket" : L.categoryName(c))", on: draft.cat == c) {
                    draft.cat = c
                }
                .accessibilityLabel(L.categoryName(c))
            }
            Menu {
                ForEach(L.rows) { (r: BudgetRow) in
                    Button("\(Catalog.emoji(r.id)) \(r.name)") { draft.cat = r.id }
                }
            } label: {
                Text("More").font(.geist(14, .medium)).foregroundStyle(Tok.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(WantInk.wash))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(WantInk.line, lineWidth: 1))
            }
            .accessibilityLabel("Another jar")
        }
    }

    /// Cancel (104 wide) and Save.
    private func editButtons(_ L: Ledger, _ x: WantThing) -> some View {
        HStack(spacing: 8) {
            GlowButton("Cancel", kind: .glass, height: 52, fontSize: 15) {
                typing = nil
                withAnimation(Motion.pick(reduce, Motion.quick)) { editing = nil }
            }
            .frame(width: 104)
            GlowButton("Save", kind: .primary, full: true, height: 52, fontSize: 15) { saveEdit(L, x) }
                .accessibilityHint(draft.price < 0.005 ? "Set a price first" : "")
        }
    }

    private func saveEdit(_ L: Ledger, _ x: WantThing) {
        guard draft.price >= 0.005 else {
            typing = .price
            return
        }
        typing = nil
        let d: WantDraft = draft
        switch x.state {
        case .waiting:
            if let w = x.wait { WantMoves.edit(waiting: w, d, L, store, router, scope: listScope) }
        case .saving:
            if let p = x.plan { WantMoves.edit(saving: p, d, L, store, router, scope: listScope) }
        case .bought:
            break
        }
        withAnimation(Motion.pick(reduce, Motion.quick)) { editing = nil }
    }
}

enum WantEditField: Hashable { case name, price, note }

// MARK: Moves

/// What the buttons on Want to buy do: the writes (`HouseholdStore.writeWants` and friends) and
/// the one Undo bar. Logging a spend never offers Undo (it's the saved bar's job).
@MainActor
enum WantMoves {
    /// Log spending, filled in with the thing (its price, name and jar); saving it puts the thing
    /// on the Bought list (`bought`).
    static func buy(_ w: WantBuy, _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        let cat: String = L.catOr(w.cat)
        var item: WantBuy = w
        item.cat = cat
        router.add(store, L) { (d: inout EntryDraft) in
            d.type = .expense
            d.amt = EntryDraft.keypadAmount(w.amt)
            d.name = w.name
            d.cat = cat
            d.want = item
        }
    }

    /// Log spending saved `t` for `w`: the Bought record (what was logged, on the entry's day),
    /// and it comes off Waiting or Saving up.
    static func bought(_ w: WantBuy, entry t: Tx, _ store: HouseholdStore) {
        let rec: BoughtWant = w.bought(entry: t, by: store.me)
        store.writeWants(fields: ["wantBought.\(w.id)": rec.fields],
                         remove: w.source == .waiting ? ["waitList.\(w.id)"] : [],
                         deletePlanned: w.source == .saving ? w.id : nil)
    }

    /// Let it go: on record for the month (stayed yours); Undo puts it back.
    static func letGo(_ w: WaitItem, _ L: Ledger, _ store: HouseholdStore, _ router: Router, scope: [Route]) {
        let id: String = w.id
        let money: String = L.money.num(w.amt)
        store.updateHousehold(["waitList.\(id).gone": L.todayIso])
        router.offerUndo(text: "Let go, \(money) stays yours", hint: "Puts \(w.name) back on the list",
                         scope: scope, deeper: true) {
            store.removeHouseholdFields(["waitList.\(id).gone"])
        }
    }

    /// "Wait 2 more days": two days from today, or from its day if that's still ahead.
    static func waitMore(_ w: WaitItem, _ L: Ledger, _ store: HouseholdStore, _ router: Router, scope: [Route]) {
        let id: String = w.id
        let was: String = w.due
        let next: String = WaitList.again(w, today: L.todayIso)
        store.updateHousehold(["waitList.\(id).due": next])
        let day: String = WaitList.dayWord(next, today: L.todayIso)
        router.offerUndo(text: "Asking \(day == "today" ? "today" : "on " + day)", hint: "Puts its day back",
                         scope: scope, deeper: true) {
            store.updateHousehold(["waitList.\(id).due": was])
        }
    }

    /// Remove something waiting: gone, never counted as kept. Undo puts it back as it was.
    static func remove(waiting w: WaitItem, _ store: HouseholdStore, _ router: Router, scope: [Route]) {
        let id: String = w.id
        let back: [String: Any] = WantList.fields(w)
        store.removeHouseholdFields(["waitList.\(id)"])
        router.offerUndo(.back, text: "\(w.name) removed", hint: "Puts \(w.name) back on the list",
                         scope: scope, deeper: true) {
            store.updateHousehold(["waitList.\(id)": back])
        }
    }

    /// Remove something being saved up for. Undo writes it back (same id, what's put away),
    /// merged into it if it's somehow there again rather than over it.
    static func remove(saving p: Planned, _ store: HouseholdStore, _ router: Router, scope: [Route]) {
        let keep: Planned = p
        store.deletePlanned(p.id)
        router.offerUndo(.back, text: "\(p.name) removed", hint: "Puts \(p.name) back on the list",
                         scope: scope, deeper: true) {
            store.writeWants(save: keep, merge: true)
        }
    }

    /// Still want it › Save up: the same thing (id, picture, price, jar) saved up for over
    /// `months`. Undo puts it back on the wait list.
    static func saveUp(_ w: WaitItem, months: Int, _ L: Ledger, _ store: HouseholdStore, _ router: Router, scope: [Route]) {
        let p: Planned = WantList.saving(from: w, months: months, nowYm: L.calendarYm, me: store.me)
        let id: String = w.id
        let back: [String: Any] = WantList.fields(w)
        store.writeWants(remove: ["waitList.\(id)"], save: p)
        router.offerUndo(text: "Moved to saving up", hint: "Puts \(w.name) back on the wait list",
                         scope: scope, deeper: true) {
            store.writeWants(fields: ["waitList.\(id)": back], deletePlanned: id)
        }
        AccessibilityNotification.Announcement("\(w.name) moved to saving up").post()
    }

    /// Hold to set aside: the next coin in. Undo takes it back out.
    static func aside(_ p: Planned, _ L: Ledger, _ store: HouseholdStore, _ router: Router, scope: [Route]) {
        guard let q = WantList.afterAside(p, nowYm: L.calendarYm) else { return }
        let put: Double = max(0, (q.saved ?? 0) - max(0, p.saved ?? 0))
        let money = L.money
        store.writeWants(update: (id: p.id, fields: coinFields(q, L)))
        let undo: [String: Any] = undoFields(p, q, L)
        let id: String = p.id
        router.offerUndo(text: "\(money.num(put)) set aside", hint: "Takes the \(money.f(put)) back out",
                         scope: scope, deeper: true) {
            // Bought or removed since: nothing to put back.
            guard stillSaving(id, store) else { return }
            store.writeWants(update: (id: id, fields: undo))
        }
        if (q.saved ?? 0) >= p.cost - 0.005 {
            AccessibilityNotification.Announcement("\(money.f(put)) set aside. All of \(p.name) is put away").post()
        }
    }

    /// A filled coin tapped: the newest coin back out. Undo puts it back in.
    static func takeBack(_ p: Planned, _ L: Ledger, _ store: HouseholdStore, _ router: Router, scope: [Route]) {
        guard let q = WantList.afterTakeBack(p, nowYm: L.calendarYm) else { return }
        let out: Double = max(0, max(0, p.saved ?? 0) - (q.saved ?? 0))
        let money = L.money
        store.writeWants(update: (id: p.id, fields: coinFields(q, L)))
        let undo: [String: Any] = undoFields(p, q, L)
        let id: String = p.id
        router.offerUndo(.back, text: "\(money.num(out)) taken back out", hint: "Puts the \(money.f(out)) back",
                         scope: scope, deeper: true) {
            guard stillSaving(id, store) else { return }
            store.writeWants(update: (id: id, fields: undo))
        }
    }

    /// It's still being saved up for (not bought or removed, here or on the other phone): a
    /// part-write to it can't fail on a missing document.
    private static func stillSaving(_ id: String, _ store: HouseholdStore) -> Bool {
        store.planned.contains { $0.id == id }
    }

    /// What a coin changes on the buy: what's put away, its coin and its month.
    private static func coinFields(_ q: Planned, _ L: Ledger) -> [String: Any] {
        ["saved": q.saved ?? 0, "monthly": q.monthly ?? 0, "month": q.month ?? L.calendarYm]
    }

    /// Undo puts back what was put away and the month (the coin stays, as it was used).
    private static func undoFields(_ p: Planned, _ q: Planned, _ L: Ledger) -> [String: Any] {
        ["saved": max(0, p.saved ?? 0), "month": p.month ?? q.month ?? L.calendarYm]
    }

    /// Edit on something waiting. Undo puts back what it was.
    static func edit(waiting w: WaitItem, _ d: WantDraft, _ L: Ledger, _ store: HouseholdStore, _ router: Router,
                     scope: [Route]) {
        var e: WaitItem = WantList.edited(w, name: d.name, amt: d.price, length: d.length, cat: d.cat,
                                          payday: StudioPlan.payday(L.household))
        e.icon = d.icon
        guard e != w else { return }
        let id: String = w.id
        let back: [String: Any] = WantList.fields(w)
        store.updateHousehold(["waitList.\(id)": WantList.fields(e)])
        router.offerUndo(text: "Saved", hint: "Puts \(w.name) back as it was", scope: scope, deeper: true) {
            store.updateHousehold(["waitList.\(id)": back])
        }
    }

    /// Edit on something being saved up for: a new price or months replan its coin. Undo puts
    /// back what it was.
    static func edit(saving p: Planned, _ d: WantDraft, _ L: Ledger, _ store: HouseholdStore, _ router: Router,
                     scope: [Route]) {
        let start: Int = WantList.monthsToGo(p, nowYm: L.calendarYm)
        var q: Planned = p
        if abs(d.price - p.cost) >= 0.005 || d.months != start {
            q = WantList.replanned(p, cost: d.price, months: d.months, nowYm: L.calendarYm)
        }
        let n: String = d.name.trimmingCharacters(in: .whitespacesAndNewlines)
        q.name = n.isEmpty ? p.name : n
        q.icon = d.icon
        q.cat = d.cat
        if let k = d.kind { q.kind = k }
        let note: String = d.note.trimmingCharacters(in: .whitespacesAndNewlines)
        q.note = note.isEmpty ? nil : note
        guard q != p else { return }
        // Only what Edit changed, so a partner's newer vote or coin is never written over.
        let id: String = p.id
        let forward = WantList.changes(from: p, to: q)
        let back = WantList.changes(from: q, to: p)
        store.writeWants(update: (id: id, fields: forward.set), clear: forward.clear)
        router.offerUndo(text: "Saved", hint: "Puts \(p.name) back as it was", scope: scope, deeper: true) {
            guard stillSaving(id, store) else { return }
            store.writeWants(update: (id: id, fields: back.set), clear: back.clear)
        }
    }
}

// MARK: Pieces

/// ".px": the picture twice, a faint grey one under the one in colour, which shows from the
/// bottom up to `fill` (a waiting or bought thing is all colour).
struct WantPicture: View {
    var icon: String
    var fill: Double
    var size: CGFloat
    var still: Bool

    var body: some View {
        let h: CGFloat = size * 1.2
        let shown: CGFloat = h * CGFloat(max(0, min(1, fill)))
        ZStack(alignment: .bottom) {
            Text(icon).font(.system(size: size))
                .grayscale(1)
                .opacity(0.35)
                .frame(width: size * 1.3, height: h)
            Text(icon).font(.system(size: size))
                .frame(width: size * 1.3, height: h)
                .mask(alignment: .bottom) {
                    Rectangle().frame(height: shown)
                }
        }
        .frame(width: size * 1.3, height: h)
        .animation(still ? nil : Motion.grow, value: fill)
        .accessibilityHidden(true)
    }
}

/// ".ok2": the tick (22, lime to cyan, 12/700 dark).
struct WantTick: View {
    var body: some View {
        Text("✓").font(.geist(12, .semibold)).foregroundStyle(WantInk.tickInk)
            .frame(width: 22, height: 22)
            .background(Circle().fill(WantInk.tick))
            .accessibilityHidden(true)
    }
}

/// ".fl": a snowflake drifting down 10 and turning 30° and back, 6s (still with Reduce Motion).
struct WantFlake: View {
    var still: Bool
    /// Half a cycle behind the first.
    var late: Bool
    @State private var down = false

    var body: some View {
        let moved: Bool = still ? false : (late ? !down : down)
        Text("❄️").font(.system(size: 20))
            .opacity(0.6)
            .offset(y: moved ? 10 : 0)
            .rotationEffect(.degrees(moved ? 30 : 0))
            .onAppear {
                guard !still else { return }
                withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { down = true }
            }
    }
}

/// ".stg": ❄️ Waiting, 🫙 Saving, ✅ Bought: 42pt circles over their names (12), the lines
/// between them (3 tall). The step it's on is lit (lime to cyan); the steps before it ringed.
struct WantStage: View {
    var state: WantState

    var body: some View {
        let k: Int = state.step
        HStack(alignment: .center, spacing: 0) {
            step("❄️", "Waiting", 0, k)
            line(done: k > 0)
            step("🫙", "Saving", 1, k)
            line(done: k > 1)
            step("✅", "Bought", 2, k)
        }
        .padding(.horizontal, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.title), step \(k + 1) of 3: Waiting, Saving up, Bought")
    }

    private func step(_ icon: String, _ name: String, _ i: Int, _ k: Int) -> some View {
        let on: Bool = i == k
        let done: Bool = i < k
        return VStack(spacing: 6) {
            Text(icon).font(.system(size: 20))
                .frame(width: 42, height: 42)
                .background {
                    if on {
                        Circle().fill(WantInk.tick).shadow(color: WantInk.coinGlow, radius: 10)
                    } else {
                        Circle().fill(WantInk.wash)
                            .overlay(Circle().strokeBorder(done ? WantInk.accent : WantInk.faintEdge, lineWidth: 1.5))
                    }
                }
            Text(name).font(.geist(12, on ? .semibold : .medium))
                .foregroundStyle(on ? Tok.text : Tok.sub)
                .lineLimit(1)
        }
        .frame(width: 64)
    }

    private func line(done: Bool) -> some View {
        Capsule().fill(done ? WantInk.accent : WantInk.line)
            .frame(height: 3)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 20)
    }
}

/// ".yn": Still want it (lime to cyan) or Let it go (pink): 26 corners, the emoji (28) over the
/// words (17/600, dark).
struct WantAnswer: View {
    var yes: Bool
    var icon: String
    var title: String
    var height: CGFloat
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let colors: [Color] = yes ? [WantInk.yesA, WantInk.cyan] : [WantInk.noA, WantInk.noB]
        Button(action: action) {
            VStack(spacing: 8) {
                Text(icon).font(.system(size: 28)).accessibilityHidden(true)
                Text(title).font(.geist(17, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(WantInk.ink)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(shape.fill(LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.33, y: 0),
                                                  endPoint: UnitPoint(x: 0.67, y: 1))))
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
    }
}

/// ".act3": three buttons side by side, 8 apart.
struct WantActions<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 8) { content }
    }
}

/// One of ".act3": 68 tall, 22 corners, the emoji (20) over the words (13/600).
struct WantActionButton: View {
    var icon: String
    var title: String
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: action) {
            VStack(spacing: 6) {
                Text(icon).font(.system(size: 20)).accessibilityHidden(true)
                Text(title).font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(shape.fill(WantInk.wash))
            .overlay(shape.strokeBorder(WantInk.line, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .accessibilityLabel(title)
    }
}

/// ".chs": a choice (48 tall, 18 corners, 14/500); picked: light (#F2FFF9 to #BDEFD9, 600).
struct WantChoice: View {
    var title: String
    var on: Bool
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            Text(title).font(.geist(14, on ? .semibold : .medium))
                .foregroundStyle(on ? WantInk.pickInk : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background {
                    if on {
                        shape.fill(WantInk.picked)
                    } else {
                        shape.fill(WantInk.wash).overlay(shape.strokeBorder(WantInk.line, lineWidth: 1))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A vote: the name, lit with a tick once they've said yes (44 tall).
struct WantVote: View {
    var name: String
    var yes: Bool
    var action: () -> Void

    var body: some View {
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: 6) {
                if yes { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)) }
                Text(name).font(.geist(13, .medium)).lineLimit(1)
            }
            .foregroundStyle(yes ? WantInk.pickInk : Tok.text)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background {
                if yes {
                    shape.fill(WantInk.picked)
                } else {
                    shape.fill(WantInk.wash).overlay(shape.strokeBorder(WantInk.line, lineWidth: 1))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(yes ? "\(name) said yes" : "\(name) hasn’t said yes")
        .accessibilityHint(yes ? "Takes back the yes" : "Says yes")
        .accessibilityAddTraits(yes ? .isSelected : [])
    }
}

/// ".pmo": − "300 a month" over "Ready in Mar" + (44pt round buttons). Swipe up or down with
/// VoiceOver for a month more or less.
struct WantMonthsRow: View {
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
            RoundButton(icon: "minus", label: "One month less", size: 44) { step(-1) }
                .disabled(months <= WantList.monthRange.lowerBound)
                .opacity(months <= WantList.monthRange.lowerBound ? 0.42 : 1)
            VStack(spacing: 3) {
                Text(per).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .contentTransition(.numericText())
                Text(ready).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityAdjustableAction { dir in
                if dir == .increment { step(1) } else if dir == .decrement { step(-1) }
            }
            RoundButton(icon: "plus", label: "One month more", size: 44) { step(1) }
                .disabled(months >= WantList.monthRange.upperBound)
                .opacity(months >= WantList.monthRange.upperBound ? 0.42 : 1)
        }
    }

    private func step(_ d: Int) {
        let next: Int = min(WantList.monthRange.upperBound, max(WantList.monthRange.lowerBound, months + d))
        withAnimation(Motion.pick(reduce, Motion.quick)) { months = next }
    }
}

/// ".cns": a coin a month (48, 12 apart) over its month (12/500). Filled: lime to cyan with a tick
/// (tap one to take the newest coin back out); to go: dashed, with what goes in. A coin that's
/// just filled drops in (not with Reduce Motion). More than six: the newest two filled and the
/// next ones, with how many more on each side.
struct WantCoinRow: View {
    var coins: WantCoins
    var money: Money
    var still: Bool
    var takeBack: () -> Void

    var body: some View {
        let w = coins.window(6)
        HStack(alignment: .top, spacing: 12) {
            if w.before > 0 { more("+\(w.before)", "\(w.before) more set aside before") }
            ForEach(w.coins) { (c: WantCoin) in
                coin(c).id("\(c.id)-\(c.filled)")
                    .transition(still ? .opacity : .asymmetric(insertion: .offset(y: -36).combined(with: .opacity),
                                                               removal: .opacity))
            }
            if w.after > 0 { more("+\(w.after)", "\(w.after) more to go") }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16).padding(.horizontal, 14)
        .background { GlassCardBackground(radius: 30) }
        .animation(still ? nil : Motion.bounce, value: coins.filled)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Months set aside, \(coins.filled) of \(coins.count)")
    }

    private func coin(_ c: WantCoin) -> some View {
        let month: String = DateKit.monthName(c.month, short: true)
        let spoken: String = c.filled
            ? "\(DateKit.monthName(c.month)), \(money.f(c.amount)) set aside"
            : "\(DateKit.monthName(c.month)), \(money.f(c.amount)) still to set aside"
        return Group {
            if c.filled {
                Button(action: takeBack) { coinFace(c, month: month) }
                    .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
                    .accessibilityLabel(spoken)
                    .accessibilityHint("Takes the newest coin back out")
            } else {
                coinFace(c, month: month)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken)
            }
        }
    }

    private func coinFace(_ c: WantCoin, month: String) -> some View {
        VStack(spacing: 7) {
            ZStack {
                if c.filled {
                    Circle().fill(RadialGradient(stops: [Gradient.Stop(color: WantInk.coinA, location: 0),
                                                         Gradient.Stop(color: WantInk.lime, location: 0.5),
                                                         Gradient.Stop(color: WantInk.cyan, location: 1)],
                                                 center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 34))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 2))
                        .shadow(color: WantInk.coinGlow, radius: 8)
                    Text("✓").font(.geist(14, .semibold)).foregroundStyle(WantInk.ink)
                } else {
                    Circle().strokeBorder(WantInk.faintEdge, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    Text(money.num(c.amount)).font(.geist(12, .semibold)).foregroundStyle(Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 4)
                }
            }
            .frame(width: 48, height: 48)
            Text(month).font(.geist(12, .medium)).foregroundStyle(c.filled ? Tok.text : Tok.sub)
        }
        .frame(minWidth: 48)
        .contentShape(Rectangle())
    }

    private func more(_ text: String, _ spoken: String) -> some View {
        Text(text).font(.geist(12, .medium)).foregroundStyle(Tok.sub)
            .frame(minWidth: 28, minHeight: 48)
            .accessibilityLabel(spoken)
    }
}

/// Wait26's jar card for "Still want it › Buy now": "Comes from" over the jar (tap to pick
/// another), "✓ Fits" or "79 short", and the big jar: what's left now striped, what would be left
/// after it.
struct WantJarCard: View {
    var L: Ledger
    var item: WaitItem
    var fit: WaitFit
    var tall: Bool
    var still: Bool
    var setCategory: (String) -> Void

    var body: some View {
        let m = L.money
        let now: Double = fit.hasLimit ? max(0, min(1, fit.left / fit.avail)) : 0
        let after: Double = fit.hasLimit ? max(0, min(1, fit.after / fit.avail)) : 0
        let aria: String = fit.fits
            ? "\(fit.jar) jar, \(m.f(fit.left)) now, \(m.f(fit.after)) after"
            : "\(fit.jar) jar, \(m.f(fit.left)) now, \(m.f(fit.short)) short"
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    Cap("Comes from")
                    categoryMenu
                }
                Spacer(minLength: 8)
                pill
            }
            .padding(.bottom, 14)
            if fit.hasLimit {
                WaitJar(now: now, after: after, nowText: m.num(fit.left), afterText: m.num(fit.after),
                        afterHot: fit.after < -0.005, still: still)
                    .frame(height: tall ? 236 : 200)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(aria)
            } else {
                Text("No limit on \(fit.jar) this month, so there's nothing to go over.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 20).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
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
                Text(fit.icon).font(.system(size: 20))
                Text(fit.jar).font(.geist(22, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                LineGlyph(name: "chevron.down", size: 14, weight: 2.4).foregroundStyle(Tok.sub)
            }
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Comes from \(fit.jar)")
        .accessibilityHint("Picks the jar it comes from")
    }

    private var pill: some View {
        let m = L.money
        let text: String = !fit.hasLimit ? "No limit" : (fit.fits ? "✓ Fits" : "\(m.num(fit.short)) short")
        let warm: Bool = !fit.fits
        let spoken: String = warm ? "\(m.f(fit.short)) short" : (fit.hasLimit ? "Fits" : "No limit")
        return Text(text)
            .font(.geist(13, .semibold))
            .foregroundStyle(warm ? Way25Ink.warnText : Way25Ink.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(warm ? Way25Ink.warnGradient : Way25Ink.okGradient))
            .accessibilityLabel(spoken)
    }
}
