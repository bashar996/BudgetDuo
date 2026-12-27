import SwiftUI

// Plan ahead › Studio cheques (Chq25Duo, Chq25Fold, Chq25Up and their Paper twins).
//
// The numbers are `StudioPlan` (Model/StudioCheques.swift): the cheques for a place you're
// buying, each cheque's paydays, its monthly part (what's left ÷ the paydays left) and whether
// it fits the month after bills, budget and planned buys (Plan ahead's `PlanMonth`).
//
// Open Duo: the left pane, up to the hinge, has the title and status pill, the crane with a
// cheque on its hook (it swings; still with Reduce Motion) and the tower: one floor per cheque,
// the first at the bottom. A cleared floor has its windows lit, the next one fills with what's
// put away, the later ones are dashed; the last (the handover) has a rounded top and "🔑 keys".
// Each floor shows its date and, on the right, its amount over "3,000 / mo" or "✓ cleared". Tap a
// floor to pick it. The right pane: the picked cheque as a cheque (CLEARED stamped once it has),
// its monthly part with what's in, the bar and a drop for each payday (✓ once put away), Fits
// your month (bills, budget, planned buys, this cheque and what's left), then Hold to put away
// when this month can still be put away. Folded (rail) and upright (bottom bar): one column; the
// cheque and the monthly card sit side by side upright.
// Not on the boards: + Add a cheque and tapping the cheque to edit it (name, amount, date, the
// handover), touch and hold a payday to take it back out, and the empty tower.

// MARK: Look

/// Chq25's own colours (Night, Paper).
private enum ChqInk {
    /// A cleared floor: #3E7F70 → #235549 (both looks).
    static let builtTop = Color.dyn(0x3E7F70, 0x3E7F70)
    static let builtBottom = Color.dyn(0x235549, 0x235549)
    /// Lit windows: #FFF3B8 → #F7C873, glowing rgba(255,220,130,.75).
    static let lightTop = Color.dyn(0xFFF3B8, 0xFFF3B8)
    static let lightBottom = Color.dyn(0xF7C873, 0xF7C873)
    static let lightGlow = Color.dyn(0xFFDC82, 0xFFDC82, night: 0.75, paper: 0.75)
    /// The next floor's edge: lime, Paper #4F8E2C; its fill rgba(216,245,154,.1).
    static let nextEdge = Color.dyn(0xD8F59A, 0x4F8E2C)
    static let nextFill = Color.dyn(0xD8F59A, 0xD8F59A, night: 0.1, paper: 0.1)
    /// The next floor's windows: white .55 edge on ink .18; Paper ink .45 edge on white .5.
    static let nextWinEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.55, paper: 0.45)
    static let nextWinFill = Color.dyn(0x08110D, 0xFFFFFF, night: 0.18, paper: 0.5)
    /// The crane (both looks).
    static let crane = Color.dyn(0xF3C86B, 0xF3C86B)
    static let hookCard = Color.dyn(0xEAF7EE, 0xEAF7EE)
    /// The ground under the tower: rgba(143,227,240,.5) in the middle.
    static let ground = Color.dyn(0x8FE3F0, 0x8FE3F0, night: 0.5, paper: 0.5)
    /// The cheque: #FBFFF9, #E2F4E8 52%, #CFE6F4; the guilloché lines #7FBFA8.
    static let chqA = Color.dyn(0xFBFFF9, 0xFBFFF9)
    static let chqB = Color.dyn(0xE2F4E8, 0xE2F4E8)
    static let chqC = Color.dyn(0xCFE6F4, 0xCFE6F4)
    static let guilloche = Color.dyn(0x7FBFA8, 0x7FBFA8, night: 0.28, paper: 0.28)
    static let boxEdge = Color.dyn(0x14231C, 0x14231C, night: 0.35, paper: 0.35)
    static let boxFill = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.6, paper: 0.6)
    static let mono = Color.dyn(0x4B5A52, 0x4B5A52)
    static let stamp = Color.dyn(0x1F7A5C, 0x1F7A5C)
    /// The cheque's shadow: black .75 with a mint glow; Paper ink .55.
    static let chqShadow = Color.dyn(0x000000, 0x163C32, night: 0.75, paper: 0.55)
    /// The bar: lime, #A9EDC4, #7FD9EA.
    static let barMid = Color.dyn(0xA9EDC4, 0xA9EDC4)
    static let barEnd = Color.dyn(0x7FD9EA, 0x7FD9EA)
    /// A drop: #FBFFE9 → lime → #7FD9EA.
    static let dropLight = Color.dyn(0xFBFFE9, 0xFBFFE9)
    /// Fits your month: bills, budget, buys, the cheque (both looks), the bills' emoji ink.
    static let bills = Color.dyn(0xCDB0FF, 0xCDB0FF)
    static let billsInk = Color.dyn(0x1B1030, 0x1B1030)
    static let budget = Color.dyn(0xD8F59A, 0xD8F59A)
    static let buys = Color.dyn(0xF3C86B, 0xF3C86B)
    static let cheque = Color.dyn(0x8FE3F0, 0x8FE3F0)
}

// MARK: Page

/// Plan ahead › Studio cheques.
@MainActor
struct StudioChequesView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The picked cheque (nil: the next one, else the last).
    @State private var sel: String?
    /// The cheque sheet: a cheque, or a new one.
    @State private var sheet: StudioSheetTarget?

    private var wide: Bool { router.isWide && !halfPane }
    private var upright: Bool { !router.isWide && !railShown }

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
                    // Fix 27: Studio cheques' own light (on the page only, not the sheet).
                    .environment(\.pageGlow, .studio)
            } else {
                Color.clear
            }
        }
        .sheet(item: $sheet) { t in
            StudioChequeSheet(editing: t.cheque).environment(store).environment(router)
        }
    }

    private func page(_ L: Ledger) -> some View {
        let rows = StudioPlan.rows(L.household, today: L.todayIso)
        let picked: StudioRow? = pickedRow(rows)
        return Way25Panes(title: "Studio cheques", cap: "Plan ahead") {
            if !rows.isEmpty { statusPill(rows) }
        } left: {
            if rows.isEmpty {
                emptyTower.rise(0)
            } else {
                tower(L, rows, picked).rise(0)
                addButton.padding(.top, 14).rise(1)
            }
        } right: {
            if let r = picked {
                topCards(L, r).rise(1)
                fitsCard(L, r).rise(2)
                if StudioPlan.canPut(r, nowYm: L.calendarYm) {
                    holdToPut(L, r).rise(3)
                }
            }
        }
    }

    private func pickedRow(_ rows: [StudioRow]) -> StudioRow? {
        if let id = sel, let r = rows.first(where: { $0.id == id }) { return r }
        return StudioPlan.next(rows) ?? rows.last
    }

    private func pick(_ id: String) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { sel = id }
    }

    // MARK: Status

    private func statusPill(_ rows: [StudioRow]) -> some View {
        let next = StudioPlan.next(rows)
        let missed: Int = next?.missed ?? 0
        let text: String
        if next == nil {
            text = "All cleared"
        } else if missed == 0 {
            text = "On track"
        } else {
            text = missed == 1 ? "1 payday missed" : "\(missed) paydays missed"
        }
        return Way25Pill(text: text, ok: missed == 0)
    }

    // MARK: Tower

    /// The crane (82 tall) over the floors, newest on top, and the ground's glow.
    private func tower(_ L: Ledger, _ rows: [StudioRow], _ picked: StudioRow?) -> some View {
        let top: [StudioRow] = rows.reversed()
        return VStack(spacing: 0) {
            StudioCrane(still: reduce)
                .frame(height: 82)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(top) { r in
                    StudioFloor(row: r, money: L.money, picked: picked?.id == r.id) { pick(r.id) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Cheques, one floor each")
            Capsule()
                .fill(LinearGradient(colors: [ChqInk.ground.opacity(0), ChqInk.ground, ChqInk.ground.opacity(0)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 12)
                .padding(.horizontal, 60)
                .padding(.top, 2)
                .accessibilityHidden(true)
        }
    }

    private var addButton: some View {
        GlowButton("Add a cheque", icon: "plus", kind: .glass, height: 44, fontSize: 14, hPad: 18) {
            sheet = StudioSheetTarget(cheque: nil)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityHint("Adds a cheque: its amount and the date it's due")
    }

    private var emptyTower: some View {
        VStack(spacing: 12) {
            StudioCrane(still: reduce)
                .frame(height: 82)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            EmptyState(icon: "🏗️", title: "No cheques yet",
                       text: "Buying a place in cheques? Add each cheque and its date to see what to put away each month and whether it fits.",
                       action: (label: "Add a cheque", run: { sheet = StudioSheetTarget(cheque: nil) }))
                .glassCard(padding: 22, radius: 34)
        }
    }

    // MARK: Right pane

    /// The cheque and the monthly card: one above the other, side by side upright.
    @ViewBuilder
    private func topCards(_ L: Ledger, _ r: StudioRow) -> some View {
        if upright {
            HStack(alignment: .top, spacing: 12) {
                chequeCard(L, r)
                monthlyCard(L, r)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 12) {
                chequeCard(L, r)
                monthlyCard(L, r)
            }
        }
    }

    private func chequeCard(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let c = r.cheque
        let date = DateKit.date(c.due)
        let long: String = date.formatted(.dateTime.month(.abbreviated).day().year())
        let cleared: String = r.state == .cleared ? ", cleared" : ""
        let aria = "Cheque \(r.number) of \(r.count), \(long), \(m.f(c.amt))\(cleared)"
        return Button { sheet = StudioSheetTarget(cheque: c) } label: {
            StudioChequeFace(icon: c.keys == true ? "🔑" : "🏗️", name: c.name, date: long, amount: m.num(c.amt),
                             number: r.number, count: r.count, cleared: r.state == .cleared, tall: !upright)
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Opens the cheque to change it")
        .accessibilityAddTraits(.isButton)
    }

    /// The monthly part (40pt) over "AED a month to put away", what's in (19pt) over "of 12,000
    /// in", the bar (30 tall) and a drop for each payday.
    private func monthlyCard(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let mo: String = m.num(r.monthly)
        let inText: String = m.num(r.state == .cleared ? r.cheque.amt : r.saved)
        let ratio: CGFloat = CGFloat(r.ratio)
        let maxH: CGFloat? = upright ? CGFloat.infinity : nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(mo).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                    Text("\(m.currency) a month to put away").font(.geist(12)).foregroundStyle(Tok.sub)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(m.f(r.monthly)) a month to put away")
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(inText).font(.geist(19, .semibold)).tracking(em: -0.02, size: 19)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text("of \(m.num(r.cheque.amt)) in").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(m.f(r.state == .cleared ? r.cheque.amt : r.saved)) of \(m.f(r.cheque.amt)) in")
            }
            StudioBar(ratio: ratio)
                .padding(.top, 12).padding(.bottom, 14)
                .accessibilityHidden(true)
                .animation(Motion.pick(reduce, Motion.grow), value: r.ratio)
            drops(L, r)
        }
        .padding(.top, 16).padding(.horizontal, 16).padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: maxH, alignment: .topLeading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// A drop per payday (38, 8 apart): the tick once put away, else the payday's day in a
    /// dashed ring; the month under it (12pt). More than 6: two rows.
    @ViewBuilder
    private func drops(_ L: Ledger, _ r: StudioRow) -> some View {
        let day = StudioPlan.payday(L.household)
        if r.paydays.isEmpty {
            Text(r.state == .cleared ? "Cleared on its date." : "No payday before it's due: put it all away now.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let cols = min(6, r.paydays.count)
            let grid: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: cols)
            LazyVGrid(columns: grid, spacing: 10) {
                ForEach(r.paydays, id: \.self) { ym in
                    drop(L, r, ym, day: day)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Paydays until this cheque")
        }
    }

    @ViewBuilder
    private func drop(_ L: Ledger, _ r: StudioRow, _ ym: String, day: Int) -> some View {
        let done = r.cheque.isPut(ym)
        let amount: Double = (r.cheque.put ?? [:])[ym] ?? r.monthly
        let name = DateKit.monthName(ym)
        let word: String = done ? "put away" : (ym < L.calendarYm ? "missed" : "to come")
        let cell = StudioDrop(done: done, day: day, month: DateKit.monthName(ym, short: true))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name) \(day), \(L.money.f(amount)), \(word)")
        if done && r.state != .cleared {
            cell
                .contentShape(Rectangle())
                .contextMenu {
                    Button(role: .destructive) { takeOut(r, ym) } label: {
                        Label("Take \(name) back out", systemImage: "arrow.uturn.backward")
                    }
                }
                .accessibilityAction(named: "Take \(name) back out") { takeOut(r, ym) }
        } else {
            cell
        }
    }

    /// "Fits your month" (14 × 16): the bar (34 tall, 3 apart) of bills 📅, budget 🫙, planned
    /// buys 🛍️, this cheque 🏗️ and what's left (dashed); "🏗️ 3,000" and "763 left" under it.
    private func fitsCard(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let month = PlanMonth(L, buys: PlanMonth.buysTotal(L))
        let mo: Double = r.monthly
        let left: Double = month.income - month.bills - month.budget - month.buys - mo
        let over = left < -0.5
        let leftText: String = over ? "Over by \(m.num(-left))" : "\(m.num(left)) left"
        let rest: String = over ? "over by \(m.f(-left))" : "left \(m.f(left))"
        let aria = "Each month: bills \(m.f(month.bills)), budget \(m.f(month.budget)), planned buys \(m.f(month.buys)), studio cheque \(m.f(mo)), \(rest) of \(m.f(month.income))"
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Fits your month")
            if month.income <= 0 {
                Text("Set your pay to see whether it fits.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.top, 10)
            } else {
                StudioFitsBar(parts: [
                    StudioFitPart(id: "bills", value: month.bills, color: ChqInk.bills, icon: "📅"),
                    StudioFitPart(id: "budget", value: month.budget, color: ChqInk.budget, icon: "🫙"),
                    StudioFitPart(id: "buys", value: month.buys, color: ChqInk.buys, icon: "🛍️"),
                    StudioFitPart(id: "cheque", value: mo, color: ChqInk.cheque, icon: "🏗️"),
                ], left: max(0, left))
                .frame(height: 34)
                .padding(.top, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
                HStack {
                    HStack(spacing: 4) {
                        Text("🏗️").accessibilityHidden(true)
                        Text(m.num(mo)).font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                    }
                    Spacer(minLength: 8)
                    Text(leftText).font(.geist(13, over ? .semibold : .regular)).foregroundStyle(over ? Tok.hot : Tok.sub)
                }
                .font(.geist(13))
                .padding(.top, 10)
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 14).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    private func holdToPut(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let amount: Double = StudioPlan.putAmount(r)
        let ym = L.calendarYm
        let id = r.cheque.id
        return HoldButton("Hold to put away \(m.num(amount))", doneTitle: "Put away \(m.num(amount))", done: false,
                          kind: .primary, full: true, voiceLabel: "Put away \(DateKit.monthName(ym)), \(m.f(amount))",
                          height: 56) {
            // Fix28Undo: the one Undo bar takes it back out.
            PotUndo.set("studio.\(id).put.\(ym)", to: amount, was: r.cheque.put?[ym], back: false,
                        text: "\(m.num(amount)) put away for \(r.cheque.name)",
                        hint: "Takes it back out", store, router)
        }
    }

    /// Fix28Undo: the one Undo bar puts it back.
    private func takeOut(_ r: StudioRow, _ ym: String) {
        let was: Double? = r.cheque.put?[ym]
        let amount: String = Money(currency: store.household?.currency ?? "").num(was ?? 0)
        PotUndo.set("studio.\(r.cheque.id).put.\(ym)", to: 0.0, was: was, back: true,
                    text: "\(DateKit.monthName(ym)) taken back out", hint: "Puts the \(amount) back", store, router)
    }
}

/// What the cheque sheet shows: a cheque, or a new one (nil).
private struct StudioSheetTarget: Identifiable {
    let cheque: StudioCheque?
    var id: String { cheque?.id ?? "new" }
}

// MARK: Tower pieces

/// A floor (".fl", 49 tall, 84 · box · 84, 12 apart): the date (14pt semibold) over the year
/// (11pt), the floor with its 5 windows, the amount (14pt semibold) over "3,000 / mo", "✓
/// cleared" or "🔑 keys". Picked: a lime ring (Paper green) 3 out from the box.
private struct StudioFloor: View {
    var row: StudioRow
    var money: Money
    var picked: Bool
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let c = row.cheque
        let keys = c.keys == true
        let small: String = row.state == .cleared ? "✓ cleared" : (keys ? "🔑 keys" : "\(money.num(row.monthly)) / mo")
        let spokenState: String = row.state == .cleared ? "cleared" : "put away \(money.f(row.monthly)) a month"
        let aria = "Cheque \(row.number) of \(row.count), \(RentJar.shortDay(c.due)) \(c.due.prefix(4)), \(money.f(c.amt)), \(spokenState)"
        return Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(RentJar.shortDay(c.due)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    Text(String(c.due.prefix(4))).font(.geist(11)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 72, alignment: .trailing)
                StudioFloorBox(state: row.state, ratio: row.ratio, keys: keys, picked: picked)
                    .frame(height: 47)
                VStack(alignment: .leading, spacing: 2) {
                    Text(money.num(c.amt)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    Text(small).font(.geist(11)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 76, alignment: .leading)
            }
            .frame(height: 49)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .animation(Motion.pick(reduce, Motion.tint), value: picked)
    }
}

/// The floor itself: built (lit windows), next (filling with what's put away), later (dashed).
private struct StudioFloorBox: View {
    var state: StudioState
    var ratio: Double
    var keys: Bool
    var picked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: keys ? 18 : 7, bottomLeadingRadius: 7,
                                           bottomTrailingRadius: 7, topTrailingRadius: keys ? 18 : 7, style: .continuous)
        ZStack(alignment: .leading) {
            fill(shape)
            if state == .next {
                GeometryReader { g in
                    Rectangle()
                        .fill(LinearGradient(colors: [Way25Ink.lime, Way25Ink.cyan], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(max(0, min(1, ratio))))
                        .animation(Motion.pick(reduce, Motion.grow), value: ratio)
                }
            }
            HStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { _ in
                    Spacer(minLength: 0)
                    window
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
        }
        .clipShape(shape)
        .overlay { edge(shape) }
        .overlay {
            if picked {
                shape.stroke(Way25Ink.ring, lineWidth: 2.5).padding(-5.5)
            }
        }
        .background {
            if picked {
                shape.fill(Way25Ink.ringGlow).blur(radius: 13).padding(-4)
            }
        }
    }

    @ViewBuilder private func fill(_ shape: UnevenRoundedRectangle) -> some View {
        switch state {
        case .cleared:
            shape.fill(LinearGradient(colors: [ChqInk.builtTop, ChqInk.builtBottom], startPoint: .top, endPoint: .bottom))
        case .next:
            shape.fill(ChqInk.nextFill)
        case .later:
            shape.fill(Way25Ink.faint)
        }
    }

    @ViewBuilder private func edge(_ shape: UnevenRoundedRectangle) -> some View {
        switch state {
        case .cleared:
            EmptyView()
        case .next:
            shape.stroke(ChqInk.nextEdge, lineWidth: 2)
        case .later:
            shape.stroke(Way25Ink.edge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }

    /// A window (17 × 23, 4 / 2 corners).
    @ViewBuilder private var window: some View {
        let w = UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2,
                                       topTrailingRadius: 4, style: .continuous)
        switch state {
        case .cleared:
            w.fill(LinearGradient(colors: [ChqInk.lightTop, ChqInk.lightBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: 17, height: 23)
                .shadow(color: ChqInk.lightGlow, radius: 6)
        case .next:
            w.fill(ChqInk.nextWinFill)
                .overlay(w.stroke(ChqInk.nextWinEdge, lineWidth: 1.5))
                .frame(width: 17, height: 23)
        case .later:
            w.stroke(Way25Ink.edge, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                .frame(width: 17, height: 23)
        }
    }
}

/// The crane over the tower (Chq25's 416 × 84 drawing, fitted to the height and centred): the
/// mast and jib, the counterweight, and a cheque on the hook that swings ±5° over 5s.
private struct StudioCrane: View {
    var still: Bool

    var body: some View {
        GeometryReader { g in
            let s: CGFloat = min(g.size.width / 416, g.size.height / 84)
            let ox: CGFloat = (g.size.width - 416 * s) / 2
            let oy: CGFloat = g.size.height - 84 * s
            ZStack(alignment: .topLeading) {
                CraneFrame(s: s, ox: ox, oy: oy)
                    .stroke(ChqInk.crane, style: StrokeStyle(lineWidth: 3 * s, lineCap: .round, lineJoin: .round))
                Rectangle().fill(ChqInk.crane)
                    .frame(width: 22 * s, height: 16 * s)
                    .clipShape(RoundedRectangle(cornerRadius: 3 * s))
                    .offset(x: ox + 306 * s, y: oy + 16 * s)
                CraneHook(s: s, ox: ox, oy: oy, still: still)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
    }
}

/// The mast, its cross braces, the jib and its lattice.
private struct CraneFrame: Shape {
    var s: CGFloat
    var ox: CGFloat
    var oy: CGFloat

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let lines: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (262, 84, 262, 16), (276, 84, 276, 16), (262, 84, 276, 70), (276, 84, 262, 70),
            (262, 56, 276, 42), (276, 56, 262, 42), (262, 28, 276, 14), (120, 16, 330, 16),
        ]
        for l in lines {
            p.move(to: pt(l.0, l.1))
            p.addLine(to: pt(l.2, l.3))
        }
        p.move(to: pt(120, 16))
        p.addLine(to: pt(262, 4))
        p.addLine(to: pt(276, 4))
        p.addLine(to: pt(330, 16))
        let lattice: [(CGFloat, CGFloat)] = [(150, 13), (162, 16), (174, 11), (186, 16), (198, 9), (210, 16), (222, 8), (234, 16), (246, 7)]
        p.move(to: pt(lattice[0].0, lattice[0].1))
        for q in lattice.dropFirst() { p.addLine(to: pt(q.0, q.1)) }
        return p
    }
}

/// The hook's line and the little cheque hanging from it, swinging from the jib.
private struct CraneHook: View {
    var s: CGFloat
    var ox: CGFloat
    var oy: CGFloat
    var still: Bool

    var body: some View {
        if still {
            hook
        } else {
            CraneSwing(s: s, ox: ox, oy: oy) { hook }
        }
    }

    private var hook: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(ChqInk.crane)
                .frame(width: 2.5 * s, height: 25 * s)
                .offset(x: ox + 144.75 * s, y: oy + 17 * s)
            RoundedRectangle(cornerRadius: 5 * s, style: .continuous).fill(ChqInk.hookCard)
                .frame(width: 48 * s, height: 27 * s)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 4 * s) {
                        Capsule().fill(Way25Ink.chequeInk.opacity(0.55)).frame(width: 20 * s, height: 2.5 * s)
                        Capsule().fill(Way25Ink.chequeInk.opacity(0.55)).frame(width: 12 * s, height: 2.5 * s)
                    }
                    .padding(.leading, 12 * s).padding(.top, 8 * s)
                }
                .overlay(alignment: .leading) {
                    Way25Perforation()
                        .stroke(Way25Ink.chequeInk.opacity(0.4), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round, dash: [0.1, 4 * s]))
                        .frame(width: 2 * s)
                        .padding(.vertical, 4 * s)
                        .padding(.leading, 4 * s)
                }
                .offset(x: ox + 122 * s, y: oy + 42 * s)
        }
    }
}

/// Swings its content ±5° around the hook's top, 5s each way (only while Reduce Motion is off).
private struct CraneSwing<Content: View>: View {
    var s: CGFloat
    var ox: CGFloat
    var oy: CGFloat
    @ViewBuilder var content: Content
    @State private var right = false

    var body: some View {
        GeometryReader { g in
            let ax: CGFloat = g.size.width > 0 ? (ox + 146 * s) / g.size.width : 0.5
            let ay: CGFloat = g.size.height > 0 ? (oy + 17 * s) / g.size.height : 0
            content
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                .rotationEffect(.degrees(right ? 5 : -5), anchor: UnitPoint(x: ax, y: ay))
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) { right = true }
        }
    }
}

// MARK: Right pane pieces

/// The picked cheque as a cheque (".chq.big", 168 tall): the guilloché, the perforation, the
/// name with its icon (17pt semibold), the date in a box, the amount in a box (24pt), the
/// signature line, "3 OF 8" in mono, and CLEARED stamped once it has.
private struct StudioChequeFace: View {
    var icon: String
    var name: String
    var date: String
    var amount: String
    var number: Int
    var count: Int
    var cleared: Bool
    /// 168 tall (open and folded); upright it grows with the card beside it.
    var tall: Bool

    private var maxHeight: CGFloat { tall ? 168 : CGFloat.infinity }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(LinearGradient(stops: [Gradient.Stop(color: ChqInk.chqA, location: 0),
                                              Gradient.Stop(color: ChqInk.chqB, location: 0.52),
                                              Gradient.Stop(color: ChqInk.chqC, location: 1)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            ChequeGuilloche()
                .stroke(ChqInk.guilloche, lineWidth: 1)
            Way25Perforation()
                .stroke(Way25Ink.perf, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 5]))
                .frame(width: 3)
                .padding(.leading, 13)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    Text("\(icon) \(name)").font(.geist(17, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Text(date).font(.geist(14, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.vertical, 6).padding(.horizontal, 10)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ChqInk.boxFill))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(ChqInk.boxEdge, lineWidth: 1.5))
                }
                Spacer(minLength: 10)
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        Way25HLine().stroke(ChqInk.boxEdge, lineWidth: 1.5).frame(width: 92, height: 2)
                            .padding(.bottom, 26)
                        Text("\(number) OF \(count)").font(.geistMono(12)).tracking(1.7).foregroundStyle(ChqInk.mono)
                    }
                    Spacer(minLength: 4)
                    Text(amount).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.vertical, 8).padding(.horizontal, 12)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ChqInk.boxFill))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ChqInk.boxEdge, lineWidth: 1.5))
                        .padding(.bottom, 12)
                }
            }
            .foregroundStyle(Way25Ink.chequeInk)
            .padding(.top, 16).padding(.leading, 32).padding(.trailing, 18).padding(.bottom, 14)
            if cleared {
                Text("CLEARED").font(.geist(18, .semibold)).tracking(em: 0.08, size: 18)
                    .foregroundStyle(ChqInk.stamp)
                    .padding(.vertical, 5).padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(ChqInk.boxFill))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ChqInk.stamp, lineWidth: 3))
                    .rotationEffect(.degrees(-12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, 26).padding(.top, 52)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 168, maxHeight: maxHeight)
        .clipShape(shape)
        .shadow(color: ChqInk.chqShadow, radius: 18, x: 0, y: 18)
    }
}

/// Six wavy lines across the cheque (its guilloché).
private struct ChequeGuilloche: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let sx: CGFloat = rect.width / 340
        let sy: CGFloat = rect.height / 168
        for k in 0..<6 {
            let base: CGFloat = 40 + CGFloat(k) * 12
            p.move(to: CGPoint(x: 0, y: base * sy))
            var x: CGFloat = 0
            var up = true
            while x < 340 {
                let cy: CGFloat = up ? base - 30 : base + 30
                p.addQuadCurve(to: CGPoint(x: (x + 85) * sx, y: base * sy), control: CGPoint(x: (x + 42.5) * sx, y: cy * sy))
                x += 85
                up.toggle()
            }
        }
        return p
    }
}

/// ".hbar": 30 tall, 2pt edge, filled lime → mint → cyan.
private struct StudioBar: View {
    var ratio: CGFloat

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Way25Ink.faint)
                Capsule()
                    .fill(LinearGradient(colors: [Way25Ink.lime, ChqInk.barMid, ChqInk.barEnd], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, g.size.width * min(1, ratio)))
            }
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Way25Ink.edge, lineWidth: 2))
        }
        .frame(height: 30)
    }
}

/// A payday (".dp"): the 38pt drop with the tick once put away, else the day in a dashed ring;
/// the month under it.
private struct StudioDrop: View {
    var done: Bool
    var day: Int
    var month: String

    var body: some View {
        VStack(spacing: 6) {
            if done {
                Text("✓").font(.geist(16, .semibold)).foregroundStyle(Way25Ink.ink)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(RadialGradient(stops: [Gradient.Stop(color: ChqInk.dropLight, location: 0),
                                                                     Gradient.Stop(color: Way25Ink.lime, location: 0.42),
                                                                     Gradient.Stop(color: ChqInk.barEnd, location: 1)],
                                                             center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: 26)))
                    .background(Circle().fill(Way25Ink.ringGlow).blur(radius: 8))
            } else {
                Text("\(day)").font(.geist(16, .medium)).foregroundStyle(Tok.sub)
                    .frame(width: 38, height: 38)
                    .overlay(Circle().strokeBorder(Way25Ink.edge, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
            }
            Text(month).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One slice of Fits your month.
private struct StudioFitPart: Identifiable {
    let id: String
    let value: Double
    let color: Color
    let icon: String
}

/// ".mbar": the slices by what they take of the month (3 apart, the ends rounded 17), the left
/// part dashed; an icon in each slice wide enough for it.
private struct StudioFitsBar: View {
    var parts: [StudioFitPart]
    var left: Double

    var body: some View {
        let shown: [StudioFitPart] = parts.filter { $0.value >= 0.5 }
        let total: Double = max(1, shown.reduce(0.0) { $0 + $1.value } + left)
        GeometryReader { g in
            let gaps: CGFloat = CGFloat(shown.count) * 3
            let usable: CGFloat = max(0, g.size.width - gaps)
            HStack(spacing: 3) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { k, p in
                    slice(p, width: usable * CGFloat(p.value / total), first: k == 0)
                }
                leftSlice(first: shown.isEmpty)
            }
        }
    }

    private func slice(_ p: StudioFitPart, width: CGFloat, first: Bool) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? 17 : 7, bottomLeadingRadius: first ? 17 : 7,
                                           bottomTrailingRadius: 7, topTrailingRadius: 7, style: .continuous)
        return shape.fill(p.color)
            .overlay {
                if width >= 24 {
                    Text(p.icon).font(.system(size: p.id == "bills" ? 15 : 13))
                        .foregroundStyle(ChqInk.billsInk)
                }
            }
            .frame(width: max(2, width))
    }

    private func leftSlice(first: Bool) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? 17 : 7, bottomLeadingRadius: first ? 17 : 7,
                                           bottomTrailingRadius: 17, topTrailingRadius: 17, style: .continuous)
        return shape.stroke(Way25Ink.edge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .frame(maxWidth: .infinity)
    }
}

// MARK: Cheque sheet

/// A cheque (not on the boards): its name, amount, the date it's due and whether it's the
/// handover cheque. Delete takes it off the tower (what was put away for it goes with it).
@MainActor
struct StudioChequeSheet: View {
    var editing: StudioCheque?
    @Environment(HouseholdStore.self) private var store
    @State private var name = "Studio"
    @State private var amt = ""
    @State private var date = Date()
    @State private var keys = false
    @State private var loaded = false

    var body: some View {
        let L = store.ledger()
        let cur: String = L?.money.currency ?? ""
        let del: (() -> Void)? = editing.map { c in { store.removeHouseholdFields(["studio.\(c.id)"]) } }
        FormSheetFrame(kicker: editing == nil ? "New cheque" : "Edit cheque", title: name.isEmpty ? "Cheque" : name,
                       canSave: (parseAmount(amt) ?? 0) > 0, onSave: save, onDelete: del,
                       deleteMessage: "It comes off the tower, with what was put away for it.") {
            FormLabel("Name")
            CreamField(placeholder: "e.g. Studio", text: $name)
            FormLabel("Amount (\(cur))").padding(.top, 16)
            CreamField(placeholder: "0", text: $amt, keyboard: .decimalPad)
            DatePicker(selection: $date, displayedComponents: .date) {
                Text("Due on").font(.geist(15)).foregroundStyle(Tok.text)
            }
            .tint(Tok.cap)
            .frame(minHeight: 44)
            .padding(.top, 12)
            SwitchRow(title: "Handover cheque", sub: "The last one, when you get the keys", isOn: $keys, first: true)
                .padding(.top, 12)
        }
        .presentationDetents([.large])
        .onAppear { load() }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let c = editing else { return }
        name = c.name
        amt = fmt(c.amt)
        date = DateKit.date(c.due)
        keys = c.keys ?? false
    }

    private func save() {
        let id: String = editing?.id ?? StudioChequeSheet.newId()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let fields: [AnyHashable: Any] = [
            "studio.\(id).id": id,
            "studio.\(id).name": trimmed.isEmpty ? "Studio" : trimmed,
            "studio.\(id).amt": parseAmount(amt) ?? 0,
            "studio.\(id).due": DateKit.iso(date),
            "studio.\(id).keys": keys,
        ]
        store.updateHousehold(fields)
    }

    /// A short id that's safe in a field path (letters and digits only).
    private static func newId() -> String {
        let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return "c" + String(raw.prefix(15))
    }
}
