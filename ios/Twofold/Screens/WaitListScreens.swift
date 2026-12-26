import SwiftUI
import UserNotifications

// Plan ahead › Wait list (Wait26Duo, Wait26DuoYes, Wait26DuoGone, Wait26DuoPark, Wait26DuoShort,
// Wait26Fold, Wait26Up and their Paper twins).
//
// The rules are `WaitList` (Model/WaitList.swift): things not bought yet wait 2 days, a week or
// until payday, then ask "Still want it?"; Yes shows the jar it comes from, and what doesn't fit
// can become a planned buy for next month.
//
// Open Duo: the left pane, up to the hinge, has the title and "❄️ 3 waiting", the stage (the
// picked thing on its puddle: frozen in an ice cube while it waits, bobbing once it's ready; the
// puddle grows as it thaws), its name, when it was parked and its price, then a cube per thing
// waiting (bigger the longer it has to go, with "Today", "1 day", "2 days" under it) and + Park.
// The right pane: "Still want it?" (or "Not thawed yet") with Yes and Let it go, "Wait 2 more
// days" and what was let go this month; Yes: the jar it comes from (what's left now, striped, and
// what would be left after it), then Hold when it's bought (Add entry, prefilled) or, when it's
// too big, Plan it for January; Let go: what stayed yours and Undo; Park: name, picture, price
// and how long. Folded (rail) and upright (bottom bar): one column, the right pane under the left.
// Not on the boards: changing the category on the jar card, "All clear" when nothing waits, the
// second tap on "Wait 2 more days" taking it back, and "Enjoy it" after a buy is logged.

// MARK: Look

/// Wait26's own colours (Night, Paper).
private enum WaitInk {
    /// "❄️ 3 waiting": #E4F8FF → #9FDDF2 (both looks).
    static let pillA = Color.dyn(0xE4F8FF, 0xE4F8FF)
    static let pillB = Color.dyn(0x9FDDF2, 0x9FDDF2)
    /// The puddle: white .75, rgba(150,226,245,.55), rgba(90,170,215,.28); Paper #fff, #B5E6F3, #8CCBE6.
    static let pudA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.75, paper: 1)
    static let pudB = Color.dyn(0x96E2F5, 0xB5E6F3, night: 0.55, paper: 1)
    static let pudC = Color.dyn(0x5AAAD7, 0x8CCBE6, night: 0.28, paper: 1)
    static let pudGlow = Color.dyn(0x8CE1F5, 0x8CE1F5, night: 0.4, paper: 0.4)
    /// The ice: a white edge (.75 at night) over white → pale blue → blue → white.
    static let iceEdge = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.75, paper: 1)
    static let iceA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.62, paper: 1)
    static let iceB = Color.dyn(0x96DCF5, 0xCBEAF6, night: 0.3, paper: 1)
    static let iceC = Color.dyn(0x78BEEB, 0xA9D9EF, night: 0.36, paper: 1)
    static let iceD = Color.dyn(0xFFFFFF, 0xF2FBFF, night: 0.5, paper: 1)
    static let iceShine = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.85, paper: 0.85)
    static let iceLine = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.7, paper: 0.9)
    /// The light behind the stage: rgba(45,85,120,.42); Paper rgba(165,215,240,.5).
    static let stageGlow = Color.dyn(0x2D5578, 0xA5D7F0, night: 0.42, paper: 0.5)
    /// Yes: #F0FFC9 → #C9F3A8 → #8FE3F0; Let it go: #FFE9E6 → #F8B7AE → #EE8C93 (both looks).
    static let yesA = Color.dyn(0xF0FFC9, 0xF0FFC9)
    static let yesB = Color.dyn(0xC9F3A8, 0xC9F3A8)
    static let yesC = Color.dyn(0x8FE3F0, 0x8FE3F0)
    static let noA = Color.dyn(0xFFE9E6, 0xFFE9E6)
    static let noB = Color.dyn(0xF8B7AE, 0xF8B7AE)
    static let noC = Color.dyn(0xEE8C93, 0xEE8C93)
    static let yesGlow = Color.dyn(0xA0F0C8, 0xA0F0C8, night: 0.35, paper: 0.35)
    static let noGlow = Color.dyn(0xF58C93, 0xF58C93, night: 0.25, paper: 0.25)
    /// What's left now, striped: rgba(243,190,100,.95) and rgba(243,217,139,.4), 8 each.
    static let stripe = Color.dyn(0xF3BE64, 0xF3BE64, night: 0.95, paper: 0.95)
    static let stripeSoft = Color.dyn(0xF3D98B, 0xF3D98B, night: 0.4, paper: 0.4)
    /// What's left after: #DDF7A6 → #A9EDC4 → #7FD9EA.
    static let liquidA = Color.dyn(0xDDF7A6, 0xDDF7A6)
    static let liquidB = Color.dyn(0xA9EDC4, 0xA9EDC4)
    static let liquidC = Color.dyn(0x7FD9EA, 0x7FD9EA)
    /// The let-go pile: 3 cream, 6 mint, 2 teal, over and over.
    static let pileA = Color.dyn(0xF6FFDD, 0xF6FFDD)
    static let pileB = Color.dyn(0xB8EDB6, 0xB8EDB6)
    static let pileC = Color.dyn(0x6CCBC4, 0x6CCBC4)
    /// A picked picture: #F6FFFA → #C8F3E1, glowing rgba(150,240,200,.4).
    static let pickA = Color.dyn(0xF6FFFA, 0xF6FFFA)
    static let pickB = Color.dyn(0xC8F3E1, 0xC8F3E1)
    static let pickGlow = Color.dyn(0x96F0C8, 0x96F0C8, night: 0.4, paper: 0.4)
    /// The --zr minus figure: #F5A0A4; Paper #A92F39.
    static let red = Color.dyn(0xF5A0A4, 0xA92F39)
}

/// The three page sizes on the boards.
private enum WaitSize { case duo, fold, up }

/// What the right pane shows.
private enum WaitMode { case ask, yes, gone, got, park }

/// "Wait 2 more days" just tapped: the item, its day before and its new day (a second tap
/// puts it back).
private struct WaitAgain: Equatable {
    let id: String
    let was: String
    let now: String
}

private enum WaitField: Hashable { case name, price }

// MARK: Page

/// Plan ahead › Wait list.
@MainActor
struct WaitListView: View {
    /// The item to open on (its reminder); nil: the one asking soonest.
    var focus: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var mode: WaitMode = .ask
    @State private var sel: String?
    /// The thing that just left the list (let go or bought), still on the stage.
    @State private var last: WaitItem?
    /// Add entry was opened for it: once it's off the list, it was bought.
    @State private var buying: WaitItem?
    @State private var again: WaitAgain?
    @State private var tidied = false
    // Park something.
    @State private var parkName = ""
    @State private var parkIcon = "💡"
    @State private var parkPrice: Double = 200
    @State private var priceText = ""
    @State private var parkLength: WaitLength = .twoDays
    @FocusState private var field: WaitField?

    init(focus: String?) {
        self.focus = focus
        _sel = State(initialValue: focus)
    }

    private var size: WaitSize {
        if router.isWide && !halfPane { return .duo }
        return railShown ? .fold : .up
    }

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
            } else {
                Color.clear
            }
        }
        .onChange(of: boughtNow) { _, bought in
            guard bought, let b = buying else { return }
            withAnimation(reduce ? nil : Motion.settle) {
                last = b
                buying = nil
                sel = nil
                mode = .got
            }
        }
        .task { tidy() }
    }

    /// The item Add entry was opened for has come off the list (its entry was saved).
    private var boughtNow: Bool {
        guard let b = buying else { return false }
        return store.household?.waitList?[b.id] == nil
    }

    /// Let-go records from before last month go (once per visit).
    private func tidy() {
        guard !tidied, let h = store.household else { return }
        tidied = true
        let old: [String] = WaitList.stale(h, today: store.today)
        if !old.isEmpty { store.removeHouseholdFields(old.map { "waitList.\($0)" }) }
    }

    private func page(_ L: Ledger) -> some View {
        let list: [WaitItem] = WaitList.waiting(L.household)
        let cur: WaitItem? = current(list)
        return Way25Panes(title: "Wait list", cap: "Plan ahead") {
            countPill(list.count)
        } left: {
            stage(L, cur).rise(0)
            nameRow(L, cur).rise(1)
            cubes(L, list).rise(2)
        } right: {
            rightPane(L, list, cur)
        }
    }

    /// The picked item: none while parking; the one that just left after Let go or a buy;
    /// else the picked one, or the one asking soonest.
    private func current(_ list: [WaitItem]) -> WaitItem? {
        switch mode {
        case .park: return nil
        case .gone, .got: return last
        case .ask, .yes:
            if let id = sel, let it = list.first(where: { $0.id == id }) { return it }
            return list.first
        }
    }

    // MARK: Header

    /// "❄️ 3 waiting" (".zok" on #E4F8FF → #9FDDF2).
    private func countPill(_ n: Int) -> some View {
        HStack(spacing: 6) {
            Text("❄️").accessibilityHidden(true)
            Text("\(n) waiting").contentTransition(.numericText())
        }
        .font(.geist(13, .semibold))
        .foregroundStyle(Way25Ink.ink)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule().fill(LinearGradient(colors: [WaitInk.pillA, WaitInk.pillB], startPoint: .leading, endPoint: .trailing)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(n == 1 ? "1 thing waiting" : "\(n) things waiting")
    }

    // MARK: Stage

    /// What's on the stage: the picked item, the park draft or All clear.
    private struct Hero {
        let key: String
        let icon: String
        let name: String
        let sub: String
        let price: String
        let frozen: Bool
        let thaw: Double
        let aria: String
    }

    private func hero(_ L: Ledger, _ cur: WaitItem?) -> Hero {
        let m = L.money
        let today = L.todayIso
        if mode == .park {
            let name: String = parkName.trimmingCharacters(in: .whitespaces).isEmpty ? "Something" : parkName
            let due = WaitList.due(from: today, length: parkLength, payday: StudioPlan.payday(L.household))
            let sub = "Asks again \(WaitList.dayWord(due, today: today))"
            return Hero(key: "park", icon: parkIcon, name: name, sub: sub, price: m.num(parkPrice), frozen: true, thaw: 0,
                        aria: "\(name), \(m.f(parkPrice)), frozen until \(WaitList.dayWord(due, today: today))")
        }
        guard let it = cur else {
            return Hero(key: "none", icon: "🌤️", name: "All clear", sub: "Nothing waiting", price: "", frozen: false,
                        thaw: 1, aria: "All clear, nothing waiting")
        }
        if mode == .gone || mode == .got {
            let fit = WaitList.fit(amount: it.amt, cat: it.cat, rows: L.rows, household: L.household)
            let sub: String = mode == .got ? "Logged in \(fit.jar)" : "Off the list"
            return Hero(key: it.id, icon: it.icon, name: it.name, sub: sub, price: m.num(it.amt), frozen: false, thaw: 1,
                        aria: "\(it.name), \(m.f(it.amt)), \(sub)")
        }
        let ready = WaitList.isReady(it, today: today)
        let left = WaitList.daysLeft(it, today: today)
        let spoken: String = ready ? "thawed and ready" : "still frozen, \(left) \(left == 1 ? "day" : "days") to go"
        return Hero(key: it.id, icon: it.icon, name: it.name, sub: WaitList.parkedWord(it.from, today: today),
                    price: m.num(it.amt), frozen: !ready, thaw: WaitList.thaw(it, today: today),
                    aria: "\(it.name), \(m.f(it.amt)), \(spoken)")
    }

    /// ".stg": 326 tall open (158 folded, 196 upright): the puddle 12 up from the bottom, the
    /// thing over it, a little above the middle.
    private func stage(_ L: Ledger, _ cur: WaitItem?) -> some View {
        let h = hero(L, cur)
        let height: CGFloat = size == .duo ? 326 : (size == .fold ? 158 : 196)
        let pud: CGFloat = h.frozen ? 150 + 100 * CGFloat(h.thaw) : 270
        return ZStack(alignment: .bottom) {
            WaitPuddle()
                .frame(width: pud, height: 46)
                .padding(.bottom, 12)
                .animation(reduce ? nil : Motion.grow, value: pud)
            heroView(h)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .offset(y: -height * 0.04)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background {
            EllipticalGradient(colors: [WaitInk.stageGlow, WaitInk.stageGlow.opacity(0)], center: .top,
                               startRadiusFraction: 0, endRadiusFraction: 0.6)
                .padding(.horizontal, -40)
                .padding(.top, -60)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(h.aria)
        .accessibilityAddTraits(.isImage)
    }

    @ViewBuilder
    private func heroView(_ h: Hero) -> some View {
        if h.frozen {
            let box: CGFloat = size == .duo ? 196 : (size == .fold ? 120 : 160)
            let font: CGFloat = size == .duo ? 104 : (size == .fold ? 64 : 86)
            WaitIce(size: box, radius: size == .fold ? 32 : 44) {
                Text(h.icon).font(.system(size: font))
            }
            .id(h.key)
            .transition(.opacity)
        } else {
            let font: CGFloat = size == .duo ? 138 : (size == .fold ? 96 : 112)
            WaitBob(still: reduce) {
                Text(h.icon).font(.system(size: font))
            }
            .id(h.key)
            .transition(.opacity)
        }
    }

    /// The name (23/600) over when it was parked (14, grey); the price (40/600) on the right.
    private func nameRow(_ L: Ledger, _ cur: WaitItem?) -> some View {
        let h = hero(L, cur)
        return HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(h.name).font(.geist(23, .semibold)).tracking(em: -0.02, size: 23)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(h.sub).font(.geist(14)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(h.price).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(h.price.isEmpty ? "\(h.name), \(h.sub)" : "\(h.name), \(L.money.currency) \(h.price), \(h.sub)")
    }

    // MARK: Cubes

    /// A cube per thing waiting, 4 across (10 apart), then + Park.
    private func cubes(_ L: Ledger, _ list: [WaitItem]) -> some View {
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .bottom), count: 4)
        let picked: String? = mode == .ask || mode == .yes ? current(list)?.id : nil
        return LazyVGrid(columns: cols, alignment: .center, spacing: 14) {
            ForEach(list) { it in
                cube(L, it, on: it.id == picked)
            }
            addCube
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Waiting")
    }

    /// ".cb": the cube (46 ready, 58 a day to go, 72 longer) on its puddle (84, 70, 40 wide), the
    /// days under it (12, grey; the caption colour when picked).
    private func cube(_ L: Ledger, _ it: WaitItem, on: Bool) -> some View {
        let today = L.todayIso
        let left: Int = WaitList.daysLeft(it, today: today)
        let k: Int = min(2, left)
        let sides: [CGFloat] = [46, 58, 72]
        let puds: [CGFloat] = [84, 70, 40]
        let side: CGFloat = sides[k]
        let pud: CGFloat = puds[k]
        let word: String = left == 0 ? "Today" : (left == 1 ? "1 day" : "\(left) days")
        let state: String = left == 0 ? "ready to ask" : "\(word) to go"
        let aria = "\(it.name), \(L.money.f(it.amt)), \(state)"
        return Button { pick(it.id) } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .bottom) {
                    WaitPuddle(small: true)
                        .frame(width: pud, height: 18)
                    WaitIce(size: side, radius: 22, ring: on) {
                        Text(it.icon).font(.system(size: side * 0.5))
                    }
                    .padding(.bottom, 9)
                }
                .frame(width: 84, height: 92, alignment: .bottom)
                Text(word).font(.geist(12, .medium)).foregroundStyle(on ? Tok.cap : Tok.sub).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .animation(reduce ? nil : Motion.settle, value: side)
    }

    /// "+ Park": a dashed cube (58), the caption colour while parking.
    private var addCube: some View {
        let on = mode == .park
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { startPark() } label: {
            VStack(spacing: 8) {
                LineGlyph(name: "plus", size: 24, weight: 2.2)
                    .foregroundStyle(Tok.text)
                    .frame(width: 58, height: 58)
                    .overlay(shape.strokeBorder(on ? Way25Ink.ring : Way25Ink.edge, style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                    .padding(.bottom, 9)
                    .frame(width: 84, height: 92, alignment: .bottom)
                Text("Park").font(.geist(12, .medium)).foregroundStyle(on ? Tok.cap : Tok.sub)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel("Park something")
        .accessibilityHint("Adds something you'd like, to wait before buying it")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func pick(_ id: String) {
        withAnimation(reduce ? nil : Motion.quick) {
            sel = id
            mode = .ask
            last = nil
            buying = nil
            if again?.id != id { again = nil }
        }
    }

    private func startPark() {
        withAnimation(reduce ? nil : Motion.quick) {
            mode = .park
            last = nil
            buying = nil
        }
    }

    // MARK: Right pane

    @ViewBuilder
    private func rightPane(_ L: Ledger, _ list: [WaitItem], _ cur: WaitItem?) -> some View {
        switch mode {
        case .park:
            parkPane(L)
        case .gone:
            if let it = last { gonePane(L, it) } else { clearPane(L) }
        case .got:
            gotPane(L)
        case .yes:
            if let it = cur { yesPane(L, it) } else { clearPane(L) }
        case .ask:
            if let it = cur { askPane(L, it) } else { clearPane(L) }
        }
    }

    /// The 38pt question (-0.035em), 6 down and 4 in.
    private func bigTitle(_ text: String) -> some View {
        Text(text).font(.geist(38, .semibold)).tracking(em: -0.035, size: 38)
            .lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4).padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var answerHeight: CGFloat { size == .duo ? 190 : (size == .fold ? 136 : 150) }

    /// "Still want it?" (or "Not thawed yet"), Yes and Let it go side by side (12 apart, 18
    /// under the title), "Wait 2 more days", then what was let go this month.
    private func askPane(_ L: Ledger, _ it: WaitItem) -> some View {
        let today = L.todayIso
        let ready = WaitList.isReady(it, today: today)
        let m = L.money
        return VStack(alignment: .leading, spacing: 0) {
            bigTitle(ready ? "Still want it?" : "Not thawed yet")
            if !ready {
                Text("It asks again \(WaitList.dayWord(it.due, today: today)). You can answer now too.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4).padding(.top, 6)
            }
            HStack(spacing: 12) {
                WaitAnswer(kind: .yes, title: "Yes", small: "see the jar", height: answerHeight) {
                    withAnimation(reduce ? nil : Motion.quick) { mode = .yes }
                }
                .accessibilityLabel("Yes, see the jar")
                .accessibilityHint("Shows the jar \(it.name) would come from")
                WaitAnswer(kind: .no, title: "Let it go", small: "keep \(m.num(it.amt))", height: answerHeight) {
                    letGo(L, it)
                }
                .accessibilityLabel("Let it go, keep \(m.f(it.amt))")
                .accessibilityHint("Takes \(it.name) off the list")
            }
            .padding(.top, 18)
            .padding(.bottom, 12)
            againButton(L, it).padding(.bottom, 14)
            letGoCard(L)
        }
    }

    /// "❄️ Wait 2 more days", then "✓ Asking on Monday" (tap again to put it back).
    private func againButton(_ L: Ledger, _ it: WaitItem) -> some View {
        let done: WaitAgain? = again?.id == it.id ? again : nil
        let title: String = done.map { "✓ Asking on \(WaitList.dayWord($0.now, today: L.todayIso))" } ?? "❄️ Wait 2 more days"
        let spoken: String = done.map { "Asking on \(WaitList.dayWord($0.now, today: L.todayIso))" } ?? "Wait 2 more days"
        return GlowButton(title, kind: .glass, full: true, height: 50, fontSize: 15) { waitMore(L, it) }
            .accessibilityLabel(spoken)
            .accessibilityHint(done == nil ? "Asks about \(it.name) again in 2 days" : "Puts the day back")
    }

    /// ".card" "Let go in December": what stayed yours (30/600) over "stayed yours", and a
    /// striped block per thing let go (30 wide, 3 apart, up to 58 tall).
    private func letGoCard(_ L: Ledger) -> some View {
        let m = L.money
        let ym = L.calendarYm
        let gone: [WaitItem] = WaitList.letGo(L.household, ym: ym)
        let total: Double = WaitList.letGoTotal(L.household, ym: ym)
        let top: Double = max(1, gone.map(\.amt).max() ?? 1)
        let heights: [CGFloat] = gone.suffix(6).map { (i: WaitItem) -> CGFloat in 22 + 36 * CGFloat(max(0, i.amt) / top) }
        let month = DateKit.monthName(ym)
        let count: String = gone.count == 1 ? "1 thing" : "\(gone.count) things"
        let aria: String = gone.isEmpty ? "Let go in \(month): nothing yet"
            : "Let go in \(month): \(count), \(m.f(total)) stayed yours"
        return HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Let go in \(month)")
                Text(m.num(total)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .padding(.top, 12)
                Text(gone.isEmpty ? "nothing let go yet" : "stayed yours").font(.geist(12)).foregroundStyle(Tok.sub)
                    .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !heights.isEmpty {
                WaitPile(heights: heights)
                    .animation(reduce ? nil : Motion.settle, value: heights.count)
            }
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    // MARK: Yes

    /// The jar it comes from, then Hold when it's bought (it fits) or Plan it for next month
    /// (it doesn't), and Back.
    private func yesPane(_ L: Ledger, _ it: WaitItem) -> some View {
        let fit = WaitList.fit(amount: it.amt, cat: it.cat, rows: L.rows, household: L.household)
        let m = L.money
        let month = WaitList.planMonth(calendarYm: L.calendarYm)
        let monthName = DateKit.monthName(month)
        return VStack(alignment: .leading, spacing: 0) {
            jarCard(L, it, fit)
            if fit.fits {
                HoldButton("Hold when it’s bought", doneTitle: "Hold when it’s bought", done: false, kind: .primary,
                           full: true, voiceLabel: "Log \(it.name), \(m.f(it.amt)), in \(fit.jar)", height: 56) {
                    buy(L, it)
                }
                .padding(.top, 12)
                .accessibilityHint("Opens Log spending with it filled in")
            } else {
                GlowButton("🗓️ Plan it for \(monthName)", kind: .primary, full: true, height: 56) { plan(L, it) }
                    .padding(.top, 12)
                    .accessibilityLabel("Plan it for \(monthName)")
                    .accessibilityHint("Makes it a planned buy for \(monthName) and takes it off the wait list")
            }
            GlowButton("Back", kind: .glass, full: true, height: 48, fontSize: 15) {
                withAnimation(reduce ? nil : Motion.quick) { mode = .ask }
            }
            .padding(.top, 10)
        }
    }

    /// ".card" (20 × 18): "COMES FROM" over the jar's name (22/600, tap to pick the category),
    /// "✓ Fits" or "79 short", then the big jar: what's left now striped, what's left after it
    /// in the jar's green, "341 now" and "42 after" beside it.
    private func jarCard(_ L: Ledger, _ it: WaitItem, _ fit: WaitFit) -> some View {
        let m = L.money
        let now: Double = fit.hasLimit ? max(0, min(1, fit.left / fit.avail)) : 0
        let after: Double = fit.hasLimit ? max(0, min(1, fit.after / fit.avail)) : 0
        let afterText: String = m.num(fit.after)
        let aria: String = fit.fits
            ? "\(fit.jar) jar, \(m.f(fit.left)) now, \(m.f(fit.after)) after"
            : "\(fit.jar) jar, \(m.f(fit.left)) now, \(m.f(fit.short)) short"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    Cap("Comes from")
                    categoryMenu(L, it, fit)
                }
                Spacer(minLength: 8)
                fitPill(L, fit)
            }
            .padding(.bottom, 14)
            if fit.hasLimit {
                WaitJar(now: now, after: after, nowText: m.num(fit.left), afterText: afterText,
                        afterHot: fit.after < -0.005, still: reduce)
                    .frame(height: size == .duo ? 236 : 200)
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

    /// The jar's name, with a menu of categories to take it from instead.
    private func categoryMenu(_ L: Ledger, _ it: WaitItem, _ fit: WaitFit) -> some View {
        let rows: [BudgetRow] = L.rows
        return Menu {
            ForEach(rows) { r in
                Button { setCategory(it, r.id) } label: {
                    if r.id == it.cat {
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
        .accessibilityHint("Picks the category it comes from")
    }

    /// ".zok" "✓ Fits" (lime to cyan), ".zwarn" "79 short" (warm), or "No limit".
    private func fitPill(_ L: Ledger, _ fit: WaitFit) -> some View {
        let text: String
        if !fit.hasLimit {
            text = "No limit"
        } else if fit.fits {
            text = "✓ Fits"
        } else {
            text = "\(L.money.num(fit.short)) short"
        }
        let warm = !fit.fits
        let spoken: String = warm ? "\(L.money.f(fit.short)) short" : (fit.hasLimit ? "Fits" : "No limit")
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

    // MARK: Gone, got, all clear

    /// "Let go", what stayed yours this month, and Undo.
    private func gonePane(_ L: Ledger, _ it: WaitItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            bigTitle("Let go").padding(.bottom, 18)
            letGoCard(L)
            GlowButton("Undo", kind: .glass, full: true, height: 56) { undoLetGo(it) }
                .padding(.top, 12)
                .accessibilityHint("Puts \(it.name) back on the list")
        }
    }

    /// After a buy is logged: "Enjoy it", the month's let-go card and Back to the list.
    private func gotPane(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            bigTitle("Enjoy it").padding(.bottom, 18)
            letGoCard(L)
            GlowButton("Back to the list", kind: .glass, full: true, height: 56) {
                withAnimation(reduce ? nil : Motion.quick) {
                    last = nil
                    mode = .ask
                }
            }
            .padding(.top, 12)
        }
    }

    /// Nothing waiting: "All clear", the month's let-go card and Park something.
    private func clearPane(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            bigTitle("All clear")
            Text("Nothing waiting. Want something? Park it for a couple of days first, and see if you still want it.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4).padding(.top, 8).padding(.bottom, 18)
            letGoCard(L)
            GlowButton("❄️ Park something", kind: .primary, full: true, height: 56) { startPark() }
                .padding(.top, 12)
                .accessibilityLabel("Park something")
        }
    }

    // MARK: Park

    /// ".card" "NOT BOUGHT YET": the name (48 tall field), the six pictures (50 tall, 8 apart),
    /// − price + (52 round buttons, the price 40/600 over the currency) and 2 days | 1 week |
    /// Payday; then ❄️ Park it and Not now.
    private func parkPane(_ L: Ledger) -> some View {
        let until: String = parkLength == .payday ? "payday" : WaitList.dayWord(
            WaitList.due(from: L.todayIso, length: parkLength, payday: StudioPlan.payday(L.household)), today: L.todayIso)
        let hint: String = parkPrice > 0 ? "Freezes it until \(until)" : "Set a price first"
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Not bought yet")
                nameField.padding(.top, 12)
                pictures.padding(.top, 12).padding(.bottom, 16)
                priceRow(L).padding(.top, 6).padding(.bottom, 16)
                lengthRow
            }
            .padding(.vertical, 20).padding(.horizontal, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 34) }
            GlowButton("❄️ Park it", kind: .primary, full: true, height: 56) { park(L) }
                .padding(.top, 12)
                .accessibilityLabel("Park it")
                .accessibilityHint(hint)
            GlowButton("Not now", kind: .glass, full: true, height: 48, fontSize: 15) {
                field = nil
                withAnimation(reduce ? nil : Motion.quick) { mode = .ask }
            }
            .padding(.top, 10)
        }
    }

    private var nameField: some View {
        TextField("", text: $parkName, prompt: Text("What is it?").foregroundStyle(Tok.placeholder))
            .font(.geist(16, .medium))
            .foregroundStyle(Tok.text)
            .focused($field, equals: .name)
            .submitLabel(.done)
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .background(Capsule().fill(Way25Ink.faint))
            .overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1.5))
            .accessibilityLabel("What is it?")
    }

    /// ".pic": six across, 8 apart, 50 tall, 17 corners; the picked one lit.
    private var pictures: some View {
        HStack(spacing: 8) {
            ForEach(0..<WaitList.pictures.count, id: \.self) { k in
                pictureButton(icon: WaitList.pictures[k].icon, name: WaitList.pictures[k].name)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Picture")
    }

    private func pictureButton(icon: String, name: String) -> some View {
        let on = parkIcon == icon
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        return Button {
            withAnimation(reduce ? nil : Motion.quick) { parkIcon = icon }
        } label: {
            Text(icon).font(.system(size: 25))
                .frame(maxWidth: .infinity, minHeight: 50)
                .background {
                    if on {
                        shape.fill(LinearGradient(colors: [WaitInk.pickA, WaitInk.pickB], startPoint: .top, endPoint: .bottom))
                            .shadow(color: WaitInk.pickGlow, radius: 9)
                    } else {
                        shape.fill(Way25Ink.faint)
                            .overlay(shape.strokeBorder(Tok.stroke, lineWidth: 1.5))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// − 200 + : steps of 50; tap the price to type it.
    private func priceRow(_ L: Ledger) -> some View {
        let m = L.money
        return HStack(spacing: 12) {
            RoundButton(icon: "minus", label: "\(m.f(50)) less", size: 52) { step(-50) }
                .disabled(parkPrice <= 0)
                .opacity(parkPrice <= 0 ? 0.42 : 1)
            priceAmount(L).frame(maxWidth: .infinity)
            RoundButton(icon: "plus", label: "\(m.f(50)) more", size: 52) { step(50) }
        }
    }

    private func step(_ d: Double) {
        field = nil
        let next: Double = max(0, parkPrice + d)
        withAnimation(reduce ? nil : Motion.quick) { parkPrice = next }
    }

    private func priceAmount(_ L: Ledger) -> some View {
        let typing = field == .price
        let m = L.money
        return VStack(spacing: 4) {
            ZStack {
                TextField("", text: $priceText, prompt: Text("0").foregroundStyle(Tok.sub))
                    .font(.geist(40, .semibold))
                    .foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center)
                    .keyboardType(.decimalPad)
                    .focused($field, equals: .price)
                    .opacity(typing ? 1 : 0)
                    .accessibilityLabel("Price in \(m.currency)")
                    .accessibilityHidden(!typing)
                    .onChange(of: priceText) { _, t in
                        if typing { parkPrice = max(0, parseAmount(t) ?? 0) }
                    }
                if !typing {
                    Button {
                        priceText = parkPrice > 0 ? fmt(parkPrice) : ""
                        field = .price
                    } label: {
                        Text(m.num(parkPrice)).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                            .foregroundStyle(parkPrice > 0 ? Tok.text : Tok.sub)
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .contentTransition(.numericText())
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("Price, \(m.f(parkPrice))")
                    .accessibilityHint("Double-tap to type it, or swipe up or down to change it by 50")
                    .accessibilityAdjustableAction { dir in
                        if dir == .increment { step(50) } else if dir == .decrement { step(-50) }
                    }
                }
            }
            .frame(minHeight: 44)
            Text(m.currency).font(.geist(12)).foregroundStyle(Tok.sub).accessibilityHidden(true)
        }
    }

    /// ".zseg": 2 days | 1 week | Payday in a faint track (4 in, 4 apart, 40 tall, 14/500).
    private var lengthRow: some View {
        HStack(spacing: 4) {
            ForEach(WaitLength.allCases) { l in
                lengthButton(l)
            }
        }
        .padding(4)
        .background(Capsule().fill(Way25Ink.faint))
        .overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How long to wait")
    }

    private func lengthButton(_ l: WaitLength) -> some View {
        let on = parkLength == l
        return Button {
            withAnimation(reduce ? nil : Motion.quick) { parkLength = l }
        } label: {
            Text(l.label).font(.geist(14, on ? .semibold : .medium))
                .foregroundStyle(on ? Tok.onLit : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background {
                    if on { Capsule().fill(Tok.litGradient).shadow(color: WaitInk.pickGlow.opacity(0.7), radius: 9) }
                }
                // A 44pt target over the 40pt pill.
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .padding(.vertical, -2)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .accessibilityLabel(l == .payday ? "Until payday" : l.label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Actions

    private func park(_ L: Ledger) {
        guard parkPrice > 0 else {
            field = .price
            return
        }
        let trimmed = parkName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name: String = trimmed.isEmpty ? "Something" : trimmed
        let id = WaitListView.newId()
        let today = L.todayIso
        let due = WaitList.due(from: today, length: parkLength, payday: StudioPlan.payday(L.household))
        let cat = L.catOr(WaitList.category(for: parkIcon))
        let item: [String: Any] = [
            "id": id, "name": name, "icon": parkIcon, "amt": parkPrice, "cat": cat,
            "wait": parkLength.rawValue, "from": today, "due": due, "by": store.me.rawValue,
        ]
        store.updateHousehold(["waitList.\(id)": item])
        field = nil
        withAnimation(reduce ? nil : Motion.settle) {
            sel = id
            mode = .ask
        }
        parkName = ""
        priceText = ""
        parkLength = .twoDays
        AccessibilityNotification.Announcement("\(name) parked. It asks again \(WaitList.dayWord(due, today: today))").post()
        // The first thing parked asks for notifications ("Still want it?" on its day).
        Task { @MainActor in
            _ = await LocalReminders.requestIfNeeded()
            if let fresh = store.ledger() { await WaitReminders.refresh(fresh) }
        }
    }

    private func letGo(_ L: Ledger, _ it: WaitItem) {
        store.updateHousehold(["waitList.\(it.id).gone": L.todayIso])
        withAnimation(reduce ? nil : Motion.settle) {
            last = it
            sel = nil
            again = nil
            mode = .gone
        }
        AccessibilityNotification.Announcement("Let go. \(L.money.f(it.amt)) stayed yours").post()
    }

    private func undoLetGo(_ it: WaitItem) {
        store.removeHouseholdFields(["waitList.\(it.id).gone"])
        withAnimation(reduce ? nil : Motion.settle) {
            sel = it.id
            last = nil
            mode = .ask
        }
    }

    private func waitMore(_ L: Ledger, _ it: WaitItem) {
        if let a = again, a.id == it.id {
            store.updateHousehold(["waitList.\(it.id).due": a.was])
            again = nil
            return
        }
        let next: String = WaitList.again(it, today: L.todayIso)
        again = WaitAgain(id: it.id, was: it.due, now: next)
        store.updateHousehold(["waitList.\(it.id).due": next])
        AccessibilityNotification.Announcement("Asking on \(WaitList.dayWord(next, today: L.todayIso))").post()
    }

    private func setCategory(_ it: WaitItem, _ cat: String) {
        store.updateHousehold(["waitList.\(it.id).cat": cat])
    }

    /// Bought: Log spending opens with it filled in; saving the entry takes it off the list
    /// (AddEntryView), and the page says Enjoy it.
    private func buy(_ L: Ledger, _ it: WaitItem) {
        buying = it
        let cat: String = L.catOr(it.cat)
        router.add(store, L) { (d: inout EntryDraft) in
            d.type = .expense
            d.amt = EntryDraft.keypadAmount(it.amt)
            d.name = it.name
            d.cat = cat
            d.waitId = it.id
        }
    }

    /// Too big for its jar: a planned buy for next month (as Plan a buy makes one: a want, your
    /// vote in), off the wait list, then back to Plan ahead where it now shows.
    private func plan(_ L: Ledger, _ it: WaitItem) {
        let month: String = WaitList.planMonth(calendarYm: L.calendarYm)
        let me = store.me
        let p = Planned(id: "", name: it.name, cost: max(0, it.amt), A: me == .a, B: me == .b, createdAt: nil,
                        month: month, kind: "want", saved: nil, note: nil, icon: it.icon)
        store.save(p)
        store.removeHouseholdFields(["waitList.\(it.id)"])
        AccessibilityNotification.Announcement("\(it.name) planned for \(DateKit.monthName(month))").post()
        withAnimation(Motion.pick(reduce, Motion.spring)) { router.back() }
    }

    /// A short id that's safe in a field path (letters and digits only).
    private static func newId() -> String {
        let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return "w" + String(raw.prefix(15))
    }
}

// MARK: Pieces

/// The puddle (".pud"): an ellipse lit at 40% / 30%, with a soft blue glow.
private struct WaitPuddle: View {
    var small = false

    var body: some View {
        Ellipse()
            .fill(RadialGradient(stops: [Gradient.Stop(color: WaitInk.pudA, location: 0),
                                         Gradient.Stop(color: WaitInk.pudB, location: 0.45),
                                         Gradient.Stop(color: WaitInk.pudC, location: 1)],
                                 center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: small ? 40 : 130))
            .shadow(color: small ? Color.clear : WaitInk.pudGlow, radius: 22)
            .accessibilityHidden(true)
    }
}

/// An ice cube (".ice"): the white edge (2; the lime or green ring when picked), the frosty
/// gradient, the glow inside and out, a shine at the top left and a crack at the bottom right.
private struct WaitIce<Content: View>: View {
    var size: CGFloat
    var radius: CGFloat
    var ring = false
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        let shadows: [BoxShadow] = paper
            ? [.inner(Color.white, blur: 26), .inner(Color(hex: 0x468CC8, opacity: 0.35), x: -10, y: -14, blur: 26),
               BoxShadow(Color(hex: 0x285A82, opacity: 0.6), y: 14, blur: 24, spread: -14)]
            : [.inner(Color.white.opacity(0.55), blur: 26), .inner(Color(hex: 0x468CC8, opacity: 0.4), x: -10, y: -14, blur: 26),
               BoxShadow(Color(hex: 0x8CDCFA, opacity: 0.35), blur: 34)]
        let k: CGFloat = size / 196
        let fill = LinearGradient(stops: [Gradient.Stop(color: WaitInk.iceA, location: 0),
                                          Gradient.Stop(color: WaitInk.iceB, location: 0.38),
                                          Gradient.Stop(color: WaitInk.iceC, location: 0.7),
                                          Gradient.Stop(color: WaitInk.iceD, location: 1)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        return ZStack {
            BoxSurface(shape: .rounded(radius), shadows: shadows.map { $0.scaled(max(0.35, k)) },
                       border: ring ? Way25Ink.ring : WaitInk.iceEdge, borderWidth: 2) {
                fill
            }
            content
            // ::before: the shine, 12% in, 9% down, 32% × 11%, tilted −8°.
            RoundedRectangle(cornerRadius: size * 0.06, style: .continuous)
                .fill(WaitInk.iceShine)
                .frame(width: size * 0.32, height: size * 0.11)
                .rotationEffect(.degrees(-8))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, size * 0.12)
                .padding(.top, size * 0.09)
            // ::after: the crack, 15% from the right, 16% up, 22% × 34%.
            WaitCrack()
                .stroke(WaitInk.iceLine, style: StrokeStyle(lineWidth: max(1.2, 2.5 * k), lineCap: .round))
                .frame(width: size * 0.22, height: size * 0.34)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, size * 0.15)
                .padding(.bottom, size * 0.16)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Down the right side and round into the bottom.
private struct WaitCrack: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r: CGFloat = min(rect.width, rect.height) * 0.6
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.15, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - rect.width * 0.15 - r, y: rect.maxY),
                       control: CGPoint(x: rect.maxX - rect.width * 0.15, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return p
    }
}

/// Ready: the thing bobs up 8pt and back over 4s. Still with Reduce Motion.
private struct WaitBob<Content: View>: View {
    var still: Bool
    @ViewBuilder var content: Content

    var body: some View {
        if still {
            content
        } else {
            WaitBobbing { content }
        }
    }
}

private struct WaitBobbing<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var up = false

    var body: some View {
        content
            .offset(y: up ? -8 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { up = true }
            }
    }
}

/// Yes or Let it go (".qb"): 34 corners, a 1.5 edge, the emoji (50pt) over the word (22/600)
/// and a small line (13/500 at 85%), dark ink on the pastel gradient with its glow.
private struct WaitAnswer: View {
    enum Kind { case yes, no }
    var kind: Kind
    var title: String
    var small: String
    var height: CGFloat
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        let colors: [Color] = kind == .yes ? [WaitInk.yesA, WaitInk.yesB, WaitInk.yesC] : [WaitInk.noA, WaitInk.noB, WaitInk.noC]
        let glow: Color = kind == .yes ? WaitInk.yesGlow : WaitInk.noGlow
        let emojiSize: CGFloat = height >= 180 ? 50 : 40
        return Button(action: action) {
            VStack(spacing: 6) {
                Text(kind == .yes ? "🛍️" : "👋").font(.system(size: emojiSize)).accessibilityHidden(true)
                Text(title).font(.geist(22, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(small).font(.geist(13, .medium)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Way25Ink.ink)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                shape.fill(LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1)))
                    .shadow(color: glow, radius: 20)
            }
            .overlay(alignment: .top) {
                // inset 0 2px 0 rgba(255,255,255,.8)
                shape.strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5)
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
    }
}

/// The let-go pile: one striped block per thing let go this month.
private struct WaitPile: View {
    var heights: [CGFloat]

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                WaitPileBlock().frame(width: 30, height: h)
            }
        }
        .frame(height: 58, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

private struct WaitPileBlock: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 3)), with: .color(WaitInk.pileA))
                ctx.fill(Path(CGRect(x: 0, y: y + 3, width: size.width, height: 6)), with: .color(WaitInk.pileB))
                ctx.fill(Path(CGRect(x: 0, y: y + 9, width: size.width, height: 2)), with: .color(WaitInk.pileC))
                y += 11
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The big jar (".bj.wj", 210 wide): the neck over the glass body (34 / 54 corners), what's left
/// now striped amber, what would be left after in the jar's green, the shine, and the two
/// figures beside it ("341 now", "42 after"; the after figure in red when it would go over).
private struct WaitJar: View {
    var now: Double
    var after: Double
    var nowText: String
    var afterText: String
    var afterHot: Bool
    var still: Bool

    var body: some View {
        GeometryReader { g in
            let jarW: CGFloat = min(210, max(110, g.size.width - 92))
            let x0: CGFloat = max(0, (g.size.width - 84 - jarW) / 2)
            let bodyH: CGFloat = max(40, g.size.height - 14)
            let yNow: CGFloat = tagY(level: now, bodyH: bodyH, height: g.size.height)
            let yAfterRaw: CGFloat = tagY(level: after, bodyH: bodyH, height: g.size.height)
            let yAfter: CGFloat = abs(yAfterRaw - yNow) < 44 ? min(g.size.height - 20, yNow + 44) : yAfterRaw
            ZStack(alignment: .topLeading) {
                jar(width: jarW, bodyH: bodyH)
                    .offset(x: x0)
                tag(nowText, "now", color: Tok.text)
                    .position(x: x0 + jarW + 50, y: yNow)
                tag(afterText, "after", color: afterHot ? WaitInk.red : Tok.text)
                    .position(x: x0 + jarW + 50, y: yAfter)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .animation(still ? nil : Motion.grow, value: now)
        .animation(still ? nil : Motion.grow, value: after)
    }

    private func tagY(level: Double, bodyH: CGFloat, height: CGFloat) -> CGFloat {
        let y: CGFloat = height - bodyH * CGFloat(level)
        return max(20, min(height - 20, y))
    }

    private func tag(_ big: String, _ small: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(big).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(small).font(.geist(12)).foregroundStyle(Tok.sub)
        }
        .frame(width: 84, alignment: .leading)
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 54, bottomTrailingRadius: 54,
                               topTrailingRadius: 34, style: .continuous)
    }

    private func jar(width w: CGFloat, bodyH h: CGFloat) -> some View {
        let nowH: CGFloat = h * CGFloat(max(0, min(1, now)))
        let afterH: CGFloat = h * CGFloat(max(0, min(1, after)))
        let liquid = LinearGradient(stops: [Gradient.Stop(color: WaitInk.liquidA, location: 0),
                                            Gradient.Stop(color: WaitInk.liquidB, location: 0.45),
                                            Gradient.Stop(color: WaitInk.liquidC, location: 1)],
                                    startPoint: .top, endPoint: .bottom)
        return ZStack(alignment: .top) {
            ZStack(alignment: .bottom) {
                LinearGradient(stops: [Gradient.Stop(color: Way25Ink.glassA, location: 0),
                                       Gradient.Stop(color: Way25Ink.glassB, location: 0.4),
                                       Gradient.Stop(color: Way25Ink.glassC, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                WaitStripes().frame(height: nowH)
                Rectangle().fill(liquid).frame(height: afterH)
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.55, paper: 0.55),
                                                  Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.06, paper: 0.06)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.09, height: h * 0.62)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, w * 0.09)
                    .padding(.top, h * 0.09)
            }
            .frame(width: w, height: h)
            .clipShape(shape)
            .overlay(shape.stroke(Way25Ink.edge, lineWidth: 2.5))
            .shadow(color: Way25Ink.jarShadow, radius: 18, x: 0, y: 18)
            .padding(.top, 14)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.2, paper: 0.9),
                                              Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.05, paper: 0.6)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Way25Ink.edge, lineWidth: 2))
                .frame(width: w * 0.74, height: 18)
        }
        .frame(width: w, height: h + 14, alignment: .top)
    }
}

/// repeating-linear-gradient(135deg, amber 8px, soft amber 8px): diagonal bands.
private struct WaitStripes: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(WaitInk.stripeSoft))
            // 8pt across the band is 8·√2 along the bottom edge.
            let band: CGFloat = 8 * 1.4142
            let period: CGFloat = band * 2
            let h: CGFloat = size.height
            var x: CGFloat = -h
            while x < size.width {
                var p = Path()
                p.move(to: CGPoint(x: x, y: h))
                p.addLine(to: CGPoint(x: x + band, y: h))
                p.addLine(to: CGPoint(x: x + band + h, y: 0))
                p.addLine(to: CGPoint(x: x + h, y: 0))
                p.closeSubpath()
                ctx.fill(p, with: .color(WaitInk.stripe))
                x += period
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Reminders

/// "Still want it?" on each item's day at 9:00, on every phone that allows notifications
/// ("reminder.stillWant.<id>", opening twofold://wait/<id>). Items already asking get none (the
/// page asks); let-go and bought ones lose theirs.
@MainActor
enum WaitReminders {
    static let linkPrefix = "twofold://wait/"
    static let hour = 9

    static func reminderId(_ itemId: String) -> String { "\(LocalReminders.Kind.stillWant.rawValue).\(itemId)" }

    /// Schedules this phone's reminders, if notifications are already allowed (it never asks).
    static func refresh(_ L: Ledger, now: Date = Date()) async {
        guard await LocalReminders.allowed() else { return }
        let on: Bool = LocalReminders.isOn(.stillWant)
        let items: [WaitItem] = on ? WaitList.waiting(L.household) : []
        var plans: [(id: String, item: WaitItem, when: DateComponents)] = []
        for it in items {
            let when = components(it.due)
            guard let fire = DateKit.cal.date(from: when), fire > now else { continue }
            plans.append((id: reminderId(it.id), item: it, when: when))
        }
        let keep: Set<String> = Set(plans.map { $0.id })
        let prefix: String = LocalReminders.Kind.stillWant.rawValue + "."
        let center = UNUserNotificationCenter.current()
        let pending: [UNNotificationRequest] = await center.pendingNotificationRequests()
        let stale: [String] = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !keep.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        for p in plans {
            LocalReminders.schedule(.stillWant, id: p.id, title: title(p.item), body: body(p.item),
                                    when: p.when, repeats: false, link: linkPrefix + p.item.id,
                                    info: ["item": p.item.id, "due": p.item.due])
        }
    }

    /// Its day at 9:00.
    static func components(_ iso: String) -> DateComponents {
        let (y, m) = DateKit.parts(String(iso.prefix(7)))
        var when = DateComponents()
        when.year = y
        when.month = m
        when.day = Int(iso.suffix(2)) ?? 1
        when.hour = hour
        when.minute = 0
        return when
    }

    /// Note26All: "Still Want the Headphones?" (no "the" before a name that has its own: "a",
    /// "an", "the", "my", "our").
    static func title(_ it: WaitItem) -> String {
        let name: String = it.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let first: String = name.split(separator: " ").first.map { $0.lowercased() } ?? ""
        let own: Bool = ["a", "an", "the", "my", "our"].contains(first)
        return own ? "Still Want \(name)?" : "Still Want the \(name)?"
    }

    /// Note26All: "Two days are up.", "A week is up.", "It’s payday."; after Wait 2 More Days
    /// the days so far ("4 days are up.").
    static func body(_ it: WaitItem) -> String {
        if it.length == .payday { return "It’s payday." }
        let n: Int = max(1, Period.daysBetween(it.from, it.due))
        switch n {
        case 1: return "A day is up."
        case 2: return "Two days are up."
        case 7: return "A week is up."
        default: return "\(n) days are up."
        }
    }
}

/// Invisible: keeps this phone's "Still want it?" reminders in step with the wait list (when the
/// app opens or comes back and whenever an item is parked, moved, let go or bought).
@MainActor
struct WaitReminderHost: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: signature) { await refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refresh() } }
            }
    }

    private func refresh() async {
        guard let L = store.ledger() else { return }
        await WaitReminders.refresh(L)
    }

    private var signature: String {
        guard let h = store.household else { return store.today }
        let parts: [String] = WaitList.waiting(h).map { (i: WaitItem) -> String in "\(i.id),\(i.due),\(i.amt),\(i.name)" }
        return ([store.today] + parts).joined(separator: ";")
    }
}
