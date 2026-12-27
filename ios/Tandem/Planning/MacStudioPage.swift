import SwiftUI

// Plan ahead › Studio cheques (Round 29, board MacStudio), from the iPhone's StudioScreens (Chq25).
// The numbers are `StudioPlan` (Model/StudioCheques.swift): the cheques for a place you're buying,
// each cheque's paydays, its monthly part (what's left ÷ the paydays left) and whether it fits the
// month (`AheadMonth`, the iPhone's month maths).
//
// Left: the crane with a cheque on its hook (it swings; still with Reduce Motion) over the building,
// one floor per cheque, the first at the bottom. A cleared floor has its windows lit, the next one
// fills with what's put away, the later ones are dashed; the last (the handover) has a rounded top
// and "🔑 keys". Each floor shows its date and, on the right, its amount over "3,000 / mo", "✓
// cleared" or "🔑 keys". Click a floor to pick it. "+ Add a cheque" under the building.
// Right: the picked cheque as a cheque (click it to change it in the side panel; CLEARED stamped
// once it has), its monthly part with what's in, the bar and a drop for each payday (✓ once put
// away; right-click one to take it back out), Fits your month (bills, budget, the buys' coins, this
// cheque and what's left), then Hold to put away when this month can still be put away (Return
// works too). The toolbar says On track, how many paydays were missed, or All cleared.

@MainActor
struct MacStudioPage: View {
    @State private var undo: MacPlanUndo?

    var body: some View {
        MacScreen(glow: .studio, minHeight: 640) {
            MacStudioStatus()
        } content: {
            MacStudioBoard(undo: $undo)
        }
        .macPlanUndo($undo)
    }
}

/// "✓ On track", "1 payday missed" or "All cleared", in the toolbar.
@MainActor
private struct MacStudioStatus: View {
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let L = store.ledger() {
            let rows = StudioPlan.rows(L.household, today: L.todayIso)
            if !rows.isEmpty {
                let next = StudioPlan.next(rows)
                let missed: Int = next?.missed ?? 0
                let text: String = next == nil ? "All cleared" : (missed == 0 ? "✓ On track"
                    : (missed == 1 ? "1 payday missed" : "\(missed) paydays missed"))
                Text(text).font(.geist(13, .semibold))
                    .foregroundStyle(missed == 0 ? MacPlanInk.ink : MacPlanInk.warnText)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 12).frame(height: 28)
                    .background(Capsule().fill(missed == 0 ? MacPlanInk.okGradient : MacPlanInk.warnGradient))
                    .accessibilityLabel(text.replacingOccurrences(of: "✓ ", with: ""))
            }
        }
    }
}

@MainActor
private struct MacStudioBoard: View {
    @Binding var undo: MacPlanUndo?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.macNarrow) private var narrow
    @Environment(\.macScreenSize) private var size
    /// The picked cheque (nil: the next one, else the last).
    @State private var sel: String?

    var body: some View {
        if let L = store.ledger() {
            let rows = StudioPlan.rows(L.household, today: L.todayIso)
            let picked: StudioRow? = pickedRow(rows)
            MacColumns([.flex(1, min: 330), .fixed(narrow ? 400 : 506)], spacing: narrow ? 16 : 24) {
                if rows.isEmpty {
                    emptyTower
                } else {
                    tower(L, rows, picked)
                }
                right(L, picked)
            }
            .onAppear {
                if let id = MacPlanPick.take(&MacPlanPick.cheque) { sel = id }
            }
            .onChange(of: router.panel == nil) { _, closed in
                if closed, let id = MacPlanPick.take(&MacPlanPick.cheque) { pick(id) }
            }
        }
    }

    private func pickedRow(_ rows: [StudioRow]) -> StudioRow? {
        if let id = sel, let r = rows.first(where: { $0.id == id }) { return r }
        return StudioPlan.next(rows) ?? rows.last
    }

    private func pick(_ id: String) {
        MacMotion.run(reduce, Motion.quick) { sel = id }
    }

    // MARK: The building

    private var craneHeight: CGFloat { narrow ? 92 : 112 }

    /// The crane over the floors (newest on top), the ground's glow and "+ Add a cheque".
    private func tower(_ L: Ledger, _ rows: [StudioRow], _ picked: StudioRow?) -> some View {
        let top: [StudioRow] = rows.reversed()
        let room: CGFloat = max(0, size.height - craneHeight - 14 - 52)
        let floor: CGFloat = max(46, min(80, room / CGFloat(max(1, rows.count)) - 4))
        return ScrollView(.vertical) {
            VStack(spacing: 0) {
                MacStudioCrane()
                    .frame(height: craneHeight)
                    .frame(maxWidth: 380)
                    .padding(.leading, 40)
                    .accessibilityHidden(true)
                VStack(spacing: 4) {
                    ForEach(top) { r in
                        MacStudioFloor(row: r, money: L.money, picked: picked?.id == r.id, height: floor) { pick(r.id) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Cheques, one floor each")
                Capsule()
                    .fill(LinearGradient(colors: [MacPlanInk.cyan.opacity(0), MacPlanInk.cyan.opacity(0.5), MacPlanInk.cyan.opacity(0)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(height: 10)
                    .padding(.horizontal, 40)
                    .padding(.top, 6)
                    .accessibilityHidden(true)
                GlowButton("Add a cheque", icon: "plus", kind: .glass, height: 40, fontSize: 14, hPad: 18) {
                    router.open(.plan(.cheque(nil)))
                }
                .padding(.top, 8)
                .help("Add a cheque: its amount and the date it's due")
                .accessibilityHint("Opens a new cheque in the side panel")
            }
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.never)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var emptyTower: some View {
        VStack(spacing: 14) {
            MacStudioCrane()
                .frame(height: craneHeight)
                .frame(maxWidth: 380)
                .accessibilityHidden(true)
            EmptyState(icon: "🏗️", title: "No cheques yet",
                       text: "Buying a place in cheques? Add each cheque and its date to see what to put away each month and whether it fits.",
                       action: (label: "Add a cheque", run: { router.open(.plan(.cheque(nil))) }))
                .macPlanCard(vertical: 22, horizontal: 22)
                .frame(maxWidth: 460)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    // MARK: The right column

    @ViewBuilder
    private func right(_ L: Ledger, _ picked: StudioRow?) -> some View {
        if let r = picked {
            VStack(spacing: 14) {
                chequeCard(L, r)
                monthlyCard(L, r)
                    .frame(maxHeight: .infinity)
                fitsCard(L, r)
                if StudioPlan.canPut(r, nowYm: L.calendarYm) {
                    holdToPut(L, r)
                } else {
                    Text(putNote(L, r)).font(.geist(13)).foregroundStyle(Tok.sub)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } else {
            Color.clear
        }
    }

    /// Why there's no hold this month.
    private func putNote(_ L: Ledger, _ r: StudioRow) -> String {
        if r.state == .cleared { return "This cheque has cleared." }
        if r.left < 0.5 { return "All of it is put away." }
        if r.cheque.isPut(L.calendarYm) { return "\(DateKit.monthName(L.calendarYm)) is put away." }
        return "Nothing to put away for it this month."
    }

    private func chequeCard(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let c = r.cheque
        let long: String = DateKit.date(c.due).formatted(.dateTime.month(.abbreviated).day().year())
        let cleared: String = r.state == .cleared ? ", cleared" : ""
        return Button { router.open(.plan(.cheque(c.id))) } label: {
            MacStudioChequeFace(icon: c.keys == true ? "🔑" : "🏗️", name: c.name, date: long, amount: m.num(c.amt),
                                number: r.number, count: r.count, cleared: r.state == .cleared, height: narrow ? 150 : 178)
        }
        .buttonStyle(.press)
        .macPlanHover()
        .help("Change this cheque")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cheque \(r.number) of \(r.count), \(long), \(m.f(c.amt))\(cleared)")
        .accessibilityHint("Opens the cheque in the side panel to change it")
        .accessibilityAddTraits(.isButton)
    }

    /// The monthly part (big) over "a month", what's in over "of 12,000 in", the bar and a drop
    /// for each payday.
    private func monthlyCard(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let inAmount: Double = r.state == .cleared ? r.cheque.amt : r.saved
        return VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.num(r.monthly)).font(.geist(narrow ? 38 : 46, .semibold)).tracking(em: -0.04, size: narrow ? 38 : 46)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                    Text("a month").font(.geist(13)).foregroundStyle(Tok.sub)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(m.f(r.monthly)) a month to put away")
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(m.num(inAmount)).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text("of \(m.num(r.cheque.amt)) in").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(m.f(inAmount)) of \(m.f(r.cheque.amt)) in")
            }
            MacStudioBar(ratio: r.ratio)
                .padding(.top, 14).padding(.bottom, 16)
                .accessibilityHidden(true)
            drops(L, r)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Tok.text)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .macPlanCard(vertical: 18, horizontal: 18)
    }

    @ViewBuilder
    private func drops(_ L: Ledger, _ r: StudioRow) -> some View {
        let day = StudioPlan.payday(L.household)
        if r.paydays.isEmpty {
            Text(r.state == .cleared ? "Cleared on its date." : "No payday before it's due: put it all away now.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let cols: Int = min(6, r.paydays.count)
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
        let cell = MacStudioDrop(done: done, day: min(day, DateKit.daysIn(ym)), month: DateKit.monthName(ym, short: true),
                                 big: !narrow)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name) \(day), \(L.money.f(amount)), \(word)")
        if done && r.state != .cleared {
            cell
                .contentShape(Rectangle())
                .help("Right-click to take \(name) back out")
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

    /// "Fits your month": bills 📅, budget 🫙, the buys' coins 🛍️, this cheque 🏗️ and what's left
    /// (dashed), and what's left.
    private func fitsCard(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let month = AheadMonth(L)
        let mo: Double = r.monthly
        let left: Double = month.income - month.bills - month.budget - month.buys - mo
        let over = left < -0.5
        let leftWord: String = over ? "over" : "left"
        let rest: String = over ? "over by \(m.f(-left))" : "left \(m.f(left))"
        let aria = "Fits your month: bills \(m.f(month.bills)), budget \(m.f(month.budget)), planned buys \(m.f(month.buys)), studio cheque \(m.f(mo)), \(rest) of \(m.f(month.income))"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Cap("Fits your month")
                Spacer(minLength: 8)
                if month.income > 0 {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(m.num(abs(left))).font(.geist(18, .semibold)).foregroundStyle(over ? Tok.hot : Tok.text)
                        Text(leftWord).font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                    .accessibilityHidden(true)
                }
            }
            if month.income <= 0 {
                Text("Set your pay to see whether it fits.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.top, 10)
            } else {
                MacStudioFitsBar(parts: [
                    MacStudioFitPart(id: "bills", value: month.bills, color: Color(hex: 0xCDB0FF), icon: "📅"),
                    MacStudioFitPart(id: "budget", value: month.budget, color: Color(hex: 0xD8F59A), icon: "🫙"),
                    MacStudioFitPart(id: "buys", value: month.buys, color: Color(hex: 0xF3C86B), icon: "🛍️"),
                    MacStudioFitPart(id: "cheque", value: mo, color: Color(hex: 0x8FE3F0), icon: "🏗️"),
                ], left: max(0, left))
                .frame(height: 46)
                .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macPlanCard(vertical: 16, horizontal: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(month.income > 0 ? aria : "Fits your month: set your pay to see whether it fits")
    }

    private func holdToPut(_ L: Ledger, _ r: StudioRow) -> some View {
        let m = L.money
        let amount: Double = StudioPlan.putAmount(r)
        let ym = L.calendarYm
        let id = r.cheque.id
        let was: Double? = r.cheque.put?[ym]
        let name: String = r.cheque.name
        return HoldButton("Hold to put away \(m.num(amount))", doneTitle: "Put away \(m.num(amount))", done: false,
                          kind: .primary, full: true, voiceLabel: "Put away \(DateKit.monthName(ym)), \(m.f(amount))",
                          height: 56) {
            set(id, ym, to: amount, was: was, text: "\(m.num(amount)) put away for \(name)", hint: "Takes it back out")
        }
        .help("Hold, or press Return")
    }

    /// Right-click a payday: back out. Undo puts it back.
    private func takeOut(_ r: StudioRow, _ ym: String) {
        let was: Double? = r.cheque.put?[ym]
        let amount: String = Money(currency: store.household?.currency ?? "").num(was ?? 0)
        set(r.cheque.id, ym, to: 0, was: was, text: "\(DateKit.monthName(ym)) taken back out", hint: "Puts the \(amount) back")
    }

    /// One month's figure for one cheque, field by field (`studio.<id>.put.<yyyy-MM>`); Undo writes
    /// back what was there (or takes the field off when nothing was).
    private func set(_ id: String, _ ym: String, to amount: Double, was: Double?, text: String, hint: String) {
        let path = "studio.\(id).put.\(ym)"
        store.updateHousehold([path: amount])
        let s = store
        undo = MacPlanUndo(text: text, hint: hint) {
            if let was {
                s.updateHousehold([path: was])
            } else {
                s.removeHouseholdFields([path])
            }
        }
    }
}

// MARK: Building pieces

/// A floor: the date over the year, the floor with its six windows, the amount over "3,000 / mo",
/// "✓ cleared" or "🔑 keys". Picked: the ring 5 out from the floor.
private struct MacStudioFloor: View {
    var row: StudioRow
    var money: Money
    var picked: Bool
    var height: CGFloat
    var action: () -> Void

    var body: some View {
        let c = row.cheque
        let keys = c.keys == true
        let small: String = row.state == .cleared ? "✓ cleared" : (keys ? "🔑 keys" : "\(money.num(row.monthly)) / mo")
        let spokenState: String = row.state == .cleared ? "cleared" : "put away \(money.f(row.monthly)) a month"
        let aria = "Cheque \(row.number) of \(row.count), \(RentJar.shortDay(c.due)) \(c.due.prefix(4)), \(money.f(c.amt)), \(spokenState)"
        return Button(action: action) {
            HStack(spacing: 14) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(RentJar.shortDay(c.due)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    Text(String(c.due.prefix(4))).font(.geist(11)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 70, alignment: .trailing)
                MacStudioFloorBox(state: row.state, ratio: row.ratio, keys: keys, picked: picked)
                    .frame(maxWidth: 340)
                    .frame(height: height)
                VStack(alignment: .leading, spacing: 2) {
                    Text(money.num(c.amt)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    Text(small).font(.geist(11)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 84, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .help(aria)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .macAnimation(Motion.tint, value: picked)
    }
}

/// The floor itself: built (lit windows), next (filling with what's put away), later (dashed).
private struct MacStudioFloorBox: View {
    var state: StudioState
    var ratio: Double
    var keys: Bool
    var picked: Bool

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: keys ? 22 : 10, bottomLeadingRadius: 10,
                                           bottomTrailingRadius: 10, topTrailingRadius: keys ? 22 : 10, style: .continuous)
        GeometryReader { g in
            let h: CGFloat = g.size.height
            let winH: CGFloat = max(16, h * 0.46)
            let winW: CGFloat = max(11, winH * 0.6)
            ZStack(alignment: .leading) {
                fill(shape)
                if state == .next {
                    Rectangle()
                        .fill(LinearGradient(colors: [MacPlanInk.lime, MacPlanInk.cyan], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(max(0, min(1, ratio))))
                        .macAnimation(Motion.grow, value: ratio)
                }
                HStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { k in
                        Spacer(minLength: 0)
                        window(width: winW, height: winH, lit: state == .next && (CGFloat(k) + 0.5) / 6 <= CGFloat(ratio))
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
            }
            .frame(width: g.size.width, height: h)
        }
        .clipShape(shape)
        .overlay { edge(shape) }
        .overlay {
            if picked {
                shape.stroke(MacPlanInk.ring, lineWidth: 2.5).padding(-5)
            }
        }
        .background {
            if picked {
                shape.fill(MacPlanInk.ringGlow).blur(radius: 13).padding(-4)
            }
        }
    }

    @ViewBuilder private func fill(_ shape: UnevenRoundedRectangle) -> some View {
        switch state {
        case .cleared:
            shape.fill(LinearGradient(colors: [Color(hex: 0x3E7F70), Color(hex: 0x235549)], startPoint: .top, endPoint: .bottom))
        case .next:
            shape.fill(Color.dyn(0x08110D, 0xF4F1E8, night: 0.85, paper: 1))
        case .later:
            shape.fill(MacPlanInk.wash)
        }
    }

    @ViewBuilder private func edge(_ shape: UnevenRoundedRectangle) -> some View {
        switch state {
        case .cleared:
            EmptyView()
        case .next:
            shape.stroke(Color.dyn(0xD8F59A, 0x4F8E2C), lineWidth: 2)
        case .later:
            shape.stroke(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }

    /// A window: lit on a cleared floor, framed on the next one (tinted where it's put away),
    /// dashed on a later one.
    @ViewBuilder private func window(width: CGFloat, height: CGFloat, lit: Bool) -> some View {
        let w = UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 3, bottomTrailingRadius: 3,
                                       topTrailingRadius: 5, style: .continuous)
        switch state {
        case .cleared:
            w.fill(LinearGradient(colors: [Color(hex: 0xFFF3B8), Color(hex: 0xF7C873)], startPoint: .top, endPoint: .bottom))
                .frame(width: width, height: height)
                .shadow(color: Color(hex: 0xFFDC82, opacity: 0.75), radius: 6)
        case .next:
            w.fill(lit ? Color(hex: 0x3E7F70, opacity: 0.35) : Color.clear)
                .overlay(w.stroke(lit ? Color(hex: 0x3E7F70, opacity: 0.5) : Color.dyn(0xFFFFFF, 0x16201B, night: 0.8, paper: 0.35),
                                  lineWidth: 1.5))
                .frame(width: width, height: height)
        case .later:
            w.stroke(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                .frame(width: width, height: height)
        }
    }
}

/// The crane (the iPhone's 416 × 84 drawing, fitted and centred): the mast and jib, the
/// counterweight, and a cheque on the hook that swings ±5° over 10s (still with Reduce Motion).
private struct MacStudioCrane: View {
    var body: some View {
        GeometryReader { g in
            let s: CGFloat = min(g.size.width / 416, g.size.height / 104)
            let ox: CGFloat = (g.size.width - 416 * s) / 2
            let oy: CGFloat = g.size.height - 104 * s
            ZStack(alignment: .topLeading) {
                MacCraneFrame(s: s, ox: ox, oy: oy)
                    .stroke(Color(hex: 0xF3C86B), style: StrokeStyle(lineWidth: 4 * s, lineCap: .round, lineJoin: .round))
                RoundedRectangle(cornerRadius: 3 * s).fill(Color(hex: 0xF3C86B))
                    .frame(width: 26 * s, height: 20 * s)
                    .offset(x: ox + 304 * s, y: oy + 18 * s)
                MacClock(still: 0) { t in
                    hook(s: s, ox: ox, oy: oy)
                        .rotationEffect(.degrees(sin(t * 2 * .pi / 10) * 5),
                                        anchor: UnitPoint(x: g.size.width > 0 ? (ox + 146 * s) / g.size.width : 0.5,
                                                          y: g.size.height > 0 ? (oy + 20 * s) / g.size.height : 0))
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
    }

    private func hook(s: CGFloat, ox: CGFloat, oy: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color(hex: 0xF3C86B))
                .frame(width: 2.5 * s, height: 30 * s)
                .offset(x: ox + 144.75 * s, y: oy + 20 * s)
            RoundedRectangle(cornerRadius: 6 * s, style: .continuous).fill(Color(hex: 0xEAF7EE))
                .frame(width: 60 * s, height: 34 * s)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 5 * s) {
                        Capsule().fill(MacPlanInk.chequeInk.opacity(0.55)).frame(width: 26 * s, height: 3 * s)
                        Capsule().fill(MacPlanInk.chequeInk.opacity(0.55)).frame(width: 16 * s, height: 3 * s)
                    }
                    .padding(.leading, 14 * s).padding(.top, 10 * s)
                }
                .offset(x: ox + 116 * s, y: oy + 50 * s)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The mast with its braces, the jib and its lattice.
private struct MacCraneFrame: Shape {
    var s: CGFloat
    var ox: CGFloat
    var oy: CGFloat

    private func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let lines: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (262, 104, 262, 18), (278, 104, 278, 18), (262, 104, 278, 86), (278, 104, 262, 86),
            (262, 70, 278, 52), (278, 70, 262, 52), (262, 36, 278, 18), (100, 18, 332, 18),
        ]
        for l in lines {
            p.move(to: pt(l.0, l.1))
            p.addLine(to: pt(l.2, l.3))
        }
        p.move(to: pt(100, 18))
        p.addLine(to: pt(262, 4))
        p.addLine(to: pt(278, 4))
        p.addLine(to: pt(332, 18))
        let lattice: [(CGFloat, CGFloat)] = [(120, 16), (136, 18), (152, 14), (168, 18), (184, 12), (200, 18), (216, 10),
                                             (232, 18), (248, 8)]
        p.move(to: pt(lattice[0].0, lattice[0].1))
        for q in lattice.dropFirst() { p.addLine(to: pt(q.0, q.1)) }
        return p
    }
}

// MARK: Right column pieces

/// The picked cheque as a cheque: the guilloché, the perforation, the name with its icon, the date
/// in a box, the amount in a box, "3 OF 8" in mono, and CLEARED stamped once it has.
private struct MacStudioChequeFace: View {
    var icon: String
    var name: String
    var date: String
    var amount: String
    var number: Int
    var count: Int
    var cleared: Bool
    var height: CGFloat

    private let box = Color(hex: 0xFFFFFF, opacity: 0.6)
    private let boxEdge = Color(hex: 0x14231C, opacity: 0.35)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(LinearGradient(stops: [Gradient.Stop(color: Color(hex: 0xFBFFF9), location: 0),
                                              Gradient.Stop(color: Color(hex: 0xE2F4E8), location: 0.52),
                                              Gradient.Stop(color: Color(hex: 0xCFE6F4), location: 1)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            MacChequeGuilloche().stroke(Color(hex: 0x7FBFA8, opacity: 0.28), lineWidth: 1)
            Rectangle().fill(Color.clear)
                .frame(width: 3)
                .overlay(MacChequePerforation().stroke(Color(hex: 0x14231C, opacity: 0.3),
                                                       style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 6])))
                .padding(.leading, 13)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    Text("\(icon) \(name)").font(.geist(17, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Text(date).font(.geist(14, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.vertical, 6).padding(.horizontal, 10)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(box))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(boxEdge, lineWidth: 1.5))
                }
                Spacer(minLength: 10)
                HStack(alignment: .bottom, spacing: 8) {
                    Text("\(number) OF \(count)").font(.geistMono(12)).tracking(1.7).foregroundStyle(Color(hex: 0x4B5A52))
                    Spacer(minLength: 4)
                    Text(amount).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.vertical, 8).padding(.horizontal, 12)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(box))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(boxEdge, lineWidth: 1.5))
                }
            }
            .foregroundStyle(MacPlanInk.chequeInk)
            .padding(.top, 16).padding(.leading, 34).padding(.trailing, 18).padding(.bottom, 16)
            if cleared {
                Text("CLEARED").font(.geist(18, .semibold)).tracking(em: 0.08, size: 18)
                    .foregroundStyle(Color(hex: 0x1F7A5C))
                    .padding(.vertical, 5).padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(box))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: 0x1F7A5C), lineWidth: 3))
                    .rotationEffect(.degrees(-12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .shadow(color: Color.dyn(0x000000, 0x163C32, night: 0.6, paper: 0.35), radius: 16, x: 0, y: 14)
    }
}

/// Wavy lines across the cheque (its guilloché).
private struct MacChequeGuilloche: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let sx: CGFloat = rect.width / 340
        let sy: CGFloat = rect.height / 168
        for k in 0..<7 {
            let base: CGFloat = 34 + CGFloat(k) * 14
            p.move(to: CGPoint(x: 0, y: base * sy))
            var x: CGFloat = 0
            var up = true
            while x < 340 {
                let cy: CGFloat = up ? base - 28 : base + 28
                p.addQuadCurve(to: CGPoint(x: (x + 85) * sx, y: base * sy), control: CGPoint(x: (x + 42.5) * sx, y: cy * sy))
                x += 85
                up.toggle()
            }
        }
        return p
    }
}

/// The perforation: a line down its frame (drawn dotted).
private struct MacChequePerforation: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY + 4))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - 4))
        return p
    }
}

/// The bar: 30 tall, lime → mint → cyan over the faint track.
private struct MacStudioBar: View {
    var ratio: Double

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(MacPlanInk.wash)
                Capsule()
                    .fill(LinearGradient(colors: [MacPlanInk.lime, Color(hex: 0xA9EDC4), Color(hex: 0x7FD9EA)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, g.size.width * CGFloat(min(1, max(0, ratio)))))
                    .macAnimation(Motion.grow, value: ratio)
            }
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1.5))
        }
        .frame(height: 30)
    }
}

/// A payday: the drop with the tick once put away, else the day in a dashed ring; the month under it.
private struct MacStudioDrop: View {
    var done: Bool
    var day: Int
    var month: String
    var big: Bool

    var body: some View {
        let d: CGFloat = big ? 54 : 42
        VStack(spacing: 7) {
            if done {
                Text("✓").font(.geist(big ? 18 : 16, .semibold)).foregroundStyle(MacPlanInk.chequeInk)
                    .frame(width: d, height: d)
                    .background(Circle().fill(RadialGradient(stops: [Gradient.Stop(color: Color(hex: 0xFBFFE9), location: 0),
                                                                     Gradient.Stop(color: MacPlanInk.lime, location: 0.42),
                                                                     Gradient.Stop(color: Color(hex: 0x7FD9EA), location: 1)],
                                                             center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: d * 0.7)))
                    .background(Circle().fill(MacPlanInk.ringGlow).blur(radius: 8))
            } else {
                Text("\(day)").font(.geist(big ? 16 : 15, .medium)).foregroundStyle(Tok.sub)
                    .frame(width: d, height: d)
                    .overlay(Circle().strokeBorder(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
            }
            Text(month).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One slice of Fits your month.
private struct MacStudioFitPart: Identifiable {
    let id: String
    let value: Double
    let color: Color
    let icon: String
}

/// The slices by what they take of the month (3 apart, the ends rounded), what's left dashed; an
/// icon in each slice wide enough for it.
private struct MacStudioFitsBar: View {
    var parts: [MacStudioFitPart]
    var left: Double

    var body: some View {
        let shown: [MacStudioFitPart] = parts.filter { $0.value >= 0.5 }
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

    private func slice(_ p: MacStudioFitPart, width: CGFloat, first: Bool) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? 23 : 8, bottomLeadingRadius: first ? 23 : 8,
                                           bottomTrailingRadius: 8, topTrailingRadius: 8, style: .continuous)
        return shape.fill(p.color)
            .overlay {
                if width >= 26 {
                    Text(p.icon).font(.system(size: 17))
                }
            }
            .frame(width: max(2, width))
    }

    private func leftSlice(first: Bool) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? 23 : 8, bottomLeadingRadius: first ? 23 : 8,
                                           bottomTrailingRadius: 23, topTrailingRadius: 23, style: .continuous)
        return shape.stroke(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .frame(maxWidth: .infinity)
    }
}
