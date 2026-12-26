import SwiftUI

// Bills › Spending calendar (Heat25Duo, Heat25DuoDay, Heat25Fold, Heat25Up and their Paper twins).
//
// "Bills" over "Spending calendar", then the Bills | Spending switch (the same switch sits on
// Bills, `SpendSwitch`). The calendar card: what was spent in the window ("8,517 spent") with
// 5 weeks | last month | this month chips; a Sunday-first grid where each day is a tile coloured
// by what was spent from the jars that day (`SpendHeat`: steps at 60, 150, 320 and 480), and the
// tile carries its amount so colour is never the only signal; the average by weekday as seven
// bars (🔥 on the highest); the Quiet → Heavy key.
// Beside it (open Duo) or under it (folded, upright): Weekends — the Saturday and Sunday average
// against the weekday one as two blobs and "2.6×" — and the three hottest days. Tapping a day
// (on the grid or in Hottest days) shows that day instead: its total as a big tile and its
// entries (tap one to edit it); ✕ or tapping the day again goes back.
// Open Duo: the calendar pane ends on the hinge, the other pane runs to the rail, each scrolls
// on its own; folded and upright: one column. Upright shows Back beside the title (open and
// folded use the rail's). Reduce Motion: no breathing blob, quick fades only.

// MARK: Look

/// The heatmap's colours (Heat25's `.h1`…`.h5`, `--zw`, `--zl`, the blobs). The five tile
/// colours are the same in Night and Paper, as on the boards.
enum HeatLook {
    private static let fillHex: [UInt32] = [0xFBE6C8, 0xF9C48E, 0xF2946A, 0xC93F57, 0xA3246A]

    static func fill(_ level: Int) -> Color {
        let h = fillHex[max(1, min(5, level)) - 1]
        return Color.dyn(h, h)
    }

    /// Dark ink on the three light tiles, white on the two dark ones.
    static func ink(_ level: Int) -> Color {
        level >= 4 ? Color.dyn(0xFFFFFF, 0xFFFFFF) : Color.dyn(0x2A1206, 0x2A1206)
    }

    /// `--zw` / `--zl`: the empty cell and its edge.
    static let cell = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let cellLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    /// The picked day's ring (lime; Paper deep green).
    static let picked = Color.dyn(0xD8F59A, 0x1B6B52)
    /// The heaviest tile's glow.
    static let glow = Color.dyn(0xE2428C, 0xE2428C, night: 0.6, paper: 0.4)
    /// The light along a tile's top edge.
    static let shine = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.5, paper: 0.55)
    static let clear = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0, paper: 0)

    static let weekendColors: [Color] = [Color.dyn(0xF27FAE, 0xF27FAE), Color.dyn(0xC22E72, 0xC22E72), Color.dyn(0x7C1A55, 0x7C1A55)]
    static let weekdayColors: [Color] = [Color.dyn(0xFFF6E4, 0xFFF6E4), Color.dyn(0xFAD3A4, 0xFAD3A4), Color.dyn(0xEFA66E, 0xEFA66E)]
    static let weekendGlow = Color.dyn(0xE2428C, 0xE2428C, night: 0.5, paper: 0.35)
    static let weekdayShadow = Color.dyn(0x000000, 0x16201B, night: 0.35, paper: 0.18)

    static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// "587", "1.2k", "12k": a tile's figure.
    static func short(_ n: Double, _ money: Money) -> String {
        guard n >= 999.5 else { return money.num(n) }
        let v: Double = n / 1000
        var s: String = n >= 9950 ? String(format: "%.0f", v) : String(format: "%.1f", v)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return "\(s)k"
    }

    /// The level of an amount as the tile shows it (rounded to whole units).
    static func level(_ amount: Double) -> Int { SpendHeat.level(amount.rounded()) }

    static func weekdayName(_ iso: String) -> String { weekdayNames[SpendHeat.weekday(iso)] }

    /// "December 11"
    static func longDate(_ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        return "\(DateKit.monthName(String(iso.prefix(7)))) \(d)"
    }

    /// "Dec 11"
    static func monthDay(_ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        return "\(DateKit.monthName(String(iso.prefix(7)), short: true)) \(d)"
    }

    /// Geist at a fixed size, for the figures inside the grid (the cells don't grow).
    static func fixed(_ size: CGFloat, _ weight: GeistWeight = .semibold) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }
}

/// Which layout the page is in.
enum HeatPosture { case open, folded, upright }

/// Cell height, corners and figure sizes (Heat25's `.hc`, `.s-fold .hc`, `.s-up .hc`).
struct HeatSizes {
    var cellH: CGFloat
    var radius: CGFloat
    /// The upright board's bigger figures.
    var big: Bool

    func font(_ level: Int) -> CGFloat {
        let small: [CGFloat] = [9, 11, 13, 14, 16]
        let large: [CGFloat] = [11, 14, 17, 17, 20]
        let i = max(1, min(5, level)) - 1
        return big ? large[i] : small[i]
    }

    /// How far a level's tile sits in from the cell's edge (`.h1` 29% … `.h5` −3%).
    static func inset(_ level: Int) -> CGFloat {
        let k: [CGFloat] = [0.29, 0.19, 0.11, 0.04, -0.03]
        return k[max(1, min(5, level)) - 1]
    }

    static func tileRadius(_ level: Int) -> CGFloat {
        let r: [CGFloat] = [7, 9, 12, 12, 15]
        return r[max(1, min(5, level)) - 1]
    }
}

// MARK: Bills | Spending

/// The Bills | Spending switch (".zseg"): a glass track, 4pt inside, two halves; the picked one
/// lit (mint in Night, ink in Paper). On Bills and on the spending calendar.
@MainActor
struct SpendSwitch: View {
    /// 0: Bills, 1: Spending.
    var picked: Int
    var pick: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            segment(0, icon: "📅", title: "Bills", hint: "Shows the bill calendar")
            segment(1, icon: "🔥", title: "Spending", hint: "Shows the spending calendar")
        }
        .padding(4)
        .background(Capsule().fill(HeatLook.cell).overlay(Capsule().strokeBorder(HeatLook.cellLine, lineWidth: 1)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bills or spending")
    }

    private func segment(_ i: Int, icon: String, title: String, hint: String) -> some View {
        let on: Bool = i == picked
        return Button { if !on { pick(i) } } label: {
            HStack(spacing: 7) {
                Text(icon).font(.system(size: 14)).accessibilityHidden(true)
                Text(title).font(.geist(14, on ? .semibold : .medium))
            }
            .foregroundStyle(on ? Tok.onLit : Tok.text)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                if on {
                    Capsule().fill(Tok.litGradient)
                        .shadow(color: Color.dyn(0x96F0C8, 0x16201B, night: 0.28, paper: 0), radius: 9)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "" : hint)
    }
}

// MARK: Tiles

/// A day's tile inside its cell: bigger and darker the more was spent, its amount on it.
struct HeatTile: View {
    let amount: Double
    let sizes: HeatSizes
    let money: Money

    var body: some View {
        let l: Int = HeatLook.level(amount)
        let k: CGFloat = HeatSizes.inset(l)
        let shape = RoundedRectangle(cornerRadius: HeatSizes.tileRadius(l), style: .continuous)
        GeometryReader { g in
            shape.fill(HeatLook.fill(l))
                .overlay(shape.strokeBorder(LinearGradient(colors: [HeatLook.shine, HeatLook.clear],
                                                           startPoint: .top, endPoint: .center), lineWidth: 1))
                .overlay {
                    Text(HeatLook.short(amount, money))
                        .font(HeatLook.fixed(sizes.font(l)))
                        .monospacedDigit()
                        .foregroundStyle(HeatLook.ink(l))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 2)
                }
                .shadow(color: l == 5 ? HeatLook.glow : HeatLook.clear, radius: l == 5 ? 11 : 0)
                .frame(width: max(0, g.size.width * (1 - 2 * k)), height: max(0, g.size.height * (1 - 2 * k)))
                .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .accessibilityHidden(true)
    }
}

/// One day of the grid: the faint cell, its tile, the month on a 1st, today's ring, the
/// picked ring. Days after today read out but can't be picked.
@MainActor
struct HeatCell: View {
    let iso: String
    let amount: Double
    let future: Bool
    let today: Bool
    let picked: Bool
    /// "DEC" on the 1st of a month inside the window.
    let mark: String?
    let sizes: HeatSizes
    let money: Money
    var pick: () -> Void

    private var aria: String {
        let base = "\(HeatLook.weekdayName(iso)) \(Int(iso.suffix(2)) ?? 1) \(DateKit.monthName(String(iso.prefix(7))))"
        if future { return "\(base), still to come" }
        if amount < 0.005 { return "\(base), nothing spent" }
        return "\(base), \(money.f(amount)), \(SpendHeat.levelName(HeatLook.level(amount)))"
    }

    var body: some View {
        if future {
            face
                .opacity(0.45)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
        } else {
            Button(action: pick) { face }
                .buttonStyle(PressStyle(scale: 0.94))
                .zIndex(picked ? 3 : (HeatLook.level(amount) == 5 ? 1 : 0))
                .accessibilityLabel(aria)
                .accessibilityAddTraits(picked ? .isSelected : [])
                .accessibilityHint(picked ? "Shows the summary again" : "Shows what was spent that day")
        }
    }

    private var face: some View {
        let r: CGFloat = sizes.radius
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        return ZStack {
            shape.fill(HeatLook.cell).overlay(shape.strokeBorder(HeatLook.cellLine, lineWidth: 1))
            if !future && amount >= 0.005 {
                HeatTile(amount: amount, sizes: sizes, money: money)
            }
        }
        .overlay(alignment: .top) {
            if let mark {
                Text(mark).font(HeatLook.fixed(10)).foregroundStyle(Tok.cap)
                    .offset(y: -6)
                    .accessibilityHidden(true)
            }
        }
        .overlay {
            if today {
                RoundedRectangle(cornerRadius: r + 1, style: .continuous).stroke(Tok.text, lineWidth: 2).padding(-1)
            }
        }
        .overlay {
            if picked {
                RoundedRectangle(cornerRadius: r + 4, style: .continuous).stroke(HeatLook.picked, lineWidth: 2.5).padding(-4.25)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: sizes.cellH)
        .contentShape(shape)
    }
}

// MARK: Calendar card

/// The grid, Sunday first: the weekday letters (Saturday and Sunday in bold), then the days.
@MainActor
struct HeatGrid: View {
    let days: [String]
    let totals: [String: Double]
    let todayIso: String
    let picked: String?
    let posture: HeatPosture
    let money: Money
    var pick: (String) -> Void
    @State private var width: CGFloat = 0

    var sizes: HeatSizes {
        switch posture {
        case .open: return HeatSizes(cellH: 48, radius: 14, big: false)
        case .folded: return HeatSizes(cellH: 45, radius: 12, big: false)
        case .upright:
            let col: CGFloat = (width - 30) / 7
            if width < 1 || col >= 60 { return HeatSizes(cellH: 62, radius: 14, big: true) }
            return HeatSizes(cellH: max(40, col), radius: 13, big: false)
        }
    }

    private var rows: [[String?]] {
        var cells: [String?] = Array(repeating: nil, count: SpendHeat.leadingBlanks(days))
        for d in days { cells.append(d) }
        while cells.count % 7 != 0 { cells.append(nil) }
        var out: [[String?]] = []
        var k = 0
        while k < cells.count {
            out.append(Array(cells[k..<(k + 7)]))
            k += 7
        }
        return out
    }

    var body: some View {
        let s: HeatSizes = sizes
        let first: String = days.first ?? ""
        return VStack(spacing: 0) {
            letters
            VStack(spacing: 5) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 5) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, iso in
                            cell(iso, first: first, sizes: s)
                        }
                    }
                    .zIndex(row.contains(where: { $0 != nil && $0 == picked }) ? 2 : 0)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Spending by day")
        }
        .background {
            GeometryReader { g in
                Color.clear
                    .onAppear { width = g.size.width }
                    .onChange(of: g.size.width) { _, w in width = w }
            }
        }
    }

    private var letters: some View {
        HStack(spacing: 5) {
            ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { i, w in
                let weekend: Bool = i == 0 || i == 6
                Text(w).font(.geist(12, weekend ? .semibold : .medium))
                    .foregroundStyle(weekend ? Tok.text : Tok.sub)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cell(_ iso: String?, first: String, sizes: HeatSizes) -> some View {
        if let iso {
            let firstOfMonth: Bool = iso.hasSuffix("-01") && iso != first
            let mark: String? = firstOfMonth ? DateKit.monthName(String(iso.prefix(7)), short: true).uppercased() : nil
            HeatCell(iso: iso, amount: totals[iso] ?? 0, future: iso > todayIso, today: iso == todayIso,
                     picked: iso == picked, mark: mark, sizes: sizes, money: money) { pick(iso) }
        } else {
            Color.clear.frame(maxWidth: .infinity).frame(height: sizes.cellH).accessibilityHidden(true)
        }
    }
}

/// The average a day for each weekday (".wd"): seven bars up to 34pt, coloured by level, 🔥 over
/// the highest.
struct HeatWeekBars: View {
    let byWeekday: [Double]
    let money: Money

    var body: some View {
        let mx: Double = byWeekday.max() ?? 0
        let top: Int? = mx > 0.005 ? byWeekday.firstIndex(of: mx) : nil
        let spoken: String = byWeekday.map { money.num($0) }.joined(separator: ", ")
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(0..<7, id: \.self) { i in
                bar(i, mx: mx, top: top == i)
            }
        }
        .frame(height: 52, alignment: .bottom)
        .padding(.top, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Average a day by weekday, Sunday to Saturday: \(spoken)")
    }

    private func bar(_ i: Int, mx: Double, top: Bool) -> some View {
        let v: Double = i < byWeekday.count ? byWeekday[i] : 0
        let h: CGFloat = mx > 0.005 ? max(6, CGFloat(v / mx) * 34) : 6
        return UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 4, bottomTrailingRadius: 4,
                                      topTrailingRadius: 8, style: .continuous)
            .fill(HeatLook.fill(HeatLook.level(v)))
            .frame(maxWidth: .infinity)
            .frame(height: h)
            .overlay(alignment: .top) {
                if top {
                    Text("🔥").font(.system(size: 14)).fixedSize().offset(y: -20)
                }
            }
    }
}

/// "Quiet ● ● ● ● ● Heavy": the five colours, growing.
struct HeatLegend: View {
    var body: some View {
        let sizes: [CGFloat] = [9, 13, 17, 21, 25]
        let ranges: String = SpendHeat.rangeNames.joined(separator: ", ")
        return HStack(spacing: 9) {
            Text("Quiet")
            ForEach(0..<5, id: \.self) { i in
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(HeatLook.fill(i + 1))
                    .frame(width: sizes[i], height: sizes[i])
            }
            Text("Heavy")
        }
        .font(.geist(12))
        .foregroundStyle(Tok.sub)
        .frame(maxWidth: .infinity)
        .padding(.top, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Colour key, quiet to heavy: \(ranges). Each day also shows its amount")
    }
}

// MARK: Page

/// Which days the calendar shows.
enum HeatRange: Hashable { case fiveWeeks, lastMonth, thisMonth }

@MainActor
struct SpendingCalendarView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var range: HeatRange = .fiveWeeks
    /// The day picked ("yyyy-MM-dd"): its spending shows in place of the summary.
    @State private var day: String?

    private var wide: Bool { router.isWide && !halfPane }
    private var tight: Bool { railShown || halfPane }
    /// Back beside the title: upright only (open and folded have it on the rail).
    private var showsBack: Bool { !router.isWide && !railShown && router.canGoBack }
    private var posture: HeatPosture { wide ? .open : (railShown ? .folded : .upright) }

    /// The window's days, what was spent each day, and the summary.
    private struct Window {
        let days: [String]
        let totals: [String: Double]
        let summary: SpendHeat.Summary
    }

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L, window(L))
            } else {
                Color.clear
            }
        }
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func window(_ L: Ledger) -> Window {
        let days: [String]
        switch range {
        case .fiveWeeks: days = SpendHeat.fiveWeeks(today: L.todayIso)
        case .lastMonth: days = L.period.previous.dates
        case .thisMonth: days = L.period.dates
        }
        let totals: [String: Double] = SpendHeat.dailyTotals(L.tx)
        return Window(days: days, totals: totals, summary: SpendHeat.summary(days: days, totals: totals, today: L.todayIso))
    }

    @ViewBuilder
    private func page(_ L: Ledger, _ w: Window) -> some View {
        if wide {
            wideBody(L, w)
        } else {
            narrowBody(L, w)
        }
    }

    /// Heat25Duo: the calendar pane up to the hinge (18 top, 20 left, 14 right), the summary or
    /// the day to the rail (18 top, 14 left, 12 right), each scrolling on its own.
    private func wideBody(_ L: Ledger, _ w: Window) -> some View {
        GeometryReader { g in
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    calendarColumn(L, w)
                        .padding(.top, 18).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: left)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Spending calendar")
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { details(L, w) }
                        .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(day == nil ? "Summary" : "The day")
            }
        }
    }

    /// Heat25Fold (16 left, 8 before the rail) and Heat25Up / ordinary iPhones (18 each side,
    /// the bottom bar under it): one column.
    private func narrowBody(_ L: Ledger, _ w: Window) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                calendarColumn(L, w)
                details(L, w)
            }
            .padding(.top, 18)
            .padding(.leading, tight ? 16 : 18)
            .padding(.trailing, tight ? 8 : 18)
            .padding(.bottom, (tight ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    private func calendarColumn(_ L: Ledger, _ w: Window) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            head
            SpendSwitch(picked: 1) { i in
                if i == 0 { toBills() }
            }
            calendarCard(L, w).rise(0)
        }
    }

    /// "Bills" (where Back goes) over "Spending calendar"; upright, Back first.
    private var head: some View {
        HStack(alignment: .center, spacing: 12) {
            if showsBack {
                Button { withAnimation(Motion.pick(reduce, Motion.spring)) { router.back() } } label: {
                    LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                        .foregroundStyle(Tok.text)
                        .frame(width: 50, height: 50)
                        .navGlass(radius: 25)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityHint("Back to \(router.backTitle)")
            }
            VStack(alignment: .leading, spacing: 4) {
                PageTitle(cap: "Bills", title: "Spending calendar")
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: showsBack ? 50 : 0)
        }
        .padding(.horizontal, 4).padding(.top, 4)
    }

    /// Bills: back to it when it's the page underneath (it always is from the switch), else in place.
    private func toBills() {
        withAnimation(Motion.pick(reduce, Motion.spring)) {
            let p = router.path
            if p.count >= 2, p[p.count - 2] == .bills {
                router.back()
            } else {
                router.swap(.bills)
            }
        }
    }

    private func setRange(_ r: HeatRange) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            range = r
            day = nil
        }
    }

    private func pick(_ iso: String, _ L: Ledger, _ w: Window) {
        let closing: Bool = day == iso
        withAnimation(Motion.pick(reduce, Motion.quick)) { day = closing ? nil : iso }
        guard !closing else { return }
        let amt: Double = w.totals[iso] ?? 0
        let n: Int = SpendHeat.entries(on: iso, L.tx).count
        let where_: String = wide ? "on the right" : "below"
        let what: String = n == 0 ? "nothing spent" : "\(L.money.f(amt)), \(n) \(n == 1 ? "entry" : "entries") \(where_)"
        AccessibilityNotification.Announcement("\(HeatLook.weekdayName(iso)) \(HeatLook.longDate(iso)), \(what)").post()
    }

    // MARK: Calendar card

    /// ".card" 12 · 14 · 10: "8,517 spent" (24pt) with the range chips, the grid, the weekday
    /// bars, the key.
    private func calendarCard(_ L: Ledger, _ w: Window) -> some View {
        let label: String = rangeName(range, L)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(L.money.num(w.summary.total)).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("spent").font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(L.money.f(w.summary.total)) spent from the jars, \(label). Bills left out")
                .frame(maxWidth: .infinity, alignment: .leading)
                rangeChips(L)
            }
            .padding(.bottom, 9)
            HeatGrid(days: w.days, totals: w.totals, todayIso: L.todayIso, picked: day, posture: posture,
                     money: L.money) { iso in pick(iso, L, w) }
            HeatWeekBars(byWeekday: w.summary.byWeekday, money: L.money)
            HeatLegend()
        }
        .padding(.top, 12).padding(.horizontal, 14).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
        .animation(Motion.pick(reduce, Motion.quick), value: range)
    }

    private func rangeName(_ r: HeatRange, _ L: Ledger) -> String {
        switch r {
        case .fiveWeeks: return "the last 5 weeks"
        case .lastMonth: return DateKit.monthName(L.period.previous.key)
        case .thisMonth: return DateKit.monthName(L.period.key)
        }
    }

    private func rangeChips(_ L: Ledger) -> some View {
        let options: [(HeatRange, String)] = [(.fiveWeeks, "5 weeks"),
                                              (.lastMonth, DateKit.monthName(L.period.previous.key, short: true)),
                                              (.thisMonth, DateKit.monthName(L.period.key, short: true))]
        return HStack(spacing: 6) {
            ForEach(0..<options.count, id: \.self) { (i: Int) in
                let r: HeatRange = options[i].0
                Chip(options[i].1, on: range == r, compact: true, fontSize: 13, hPad: 11) { setRange(r) }
                    .accessibilityLabel(rangeName(r, L))
                    .accessibilityHint("Shows these days on the calendar")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Which weeks")
    }

    // MARK: Beside the calendar

    @ViewBuilder
    private func details(_ L: Ledger, _ w: Window) -> some View {
        if let d = day {
            dayCard(d, w.totals[d] ?? 0, L).rise(1)
            entriesCard(d, L).rise(2)
        } else if w.summary.total < 0.005 {
            emptyCard.rise(1)
        } else {
            weekendsCard(w.summary, L).rise(1)
            hottestCard(w.summary, L, w).rise(2)
        }
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Cap("Nothing yet")
            Text("Nothing was spent from the jars on these days. They fill in as you log spending.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(vertical: 16, horizontal: 16)
        .accessibilityElement(children: .combine)
    }

    /// Weekends: "2.6×" (40pt) on the right of the caption; the two blobs; "AED a day".
    private func weekendsCard(_ s: SpendHeat.Summary, _ L: Ledger) -> some View {
        let ratio: String = s.ratio.map { String(format: "%.1f×", $0) } ?? "—"
        let aria: String = "Weekends average \(L.money.f(s.weekendAvg)) a day, weekdays \(L.money.f(s.weekdayAvg))"
        let spokenRatio: String = s.ratio.map { String(format: "Weekends are %.1f times weekdays", $0) } ?? ""
        return VStack(spacing: 0) {
            HStack(alignment: .center) {
                Cap("Weekends")
                Spacer(minLength: 8)
                Text(ratio).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityLabel(spokenRatio.isEmpty ? "No weekday spending to compare" : spokenRatio)
            }
            HeatBlobs(weekend: s.weekendAvg, weekday: s.weekdayAvg, money: L.money)
                .frame(height: 216)
                .padding(.top, 4)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
            Text("\(L.money.currency) a day").font(.geist(12)).foregroundStyle(Tok.sub)
                .padding(.top, 10)
                .accessibilityHidden(true)
        }
        .padding(.top, 18).padding(.horizontal, 16).padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background { GlassCardBackground(radius: 34) }
    }

    /// Hottest days: the three days with the most spent, each opening its day.
    private func hottestCard(_ s: SpendHeat.Summary, _ L: Ledger, _ w: Window) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Hottest days")
            VStack(spacing: 10) {
                ForEach(s.hottest, id: \.iso) { d in
                    hotRow(d, L, w)
                }
            }
            .padding(.top, 14)
        }
        .glassCard(vertical: 16, horizontal: 16)
    }

    private func hotRow(_ d: SpendHeat.Day, _ L: Ledger, _ w: Window) -> some View {
        let l: Int = HeatLook.level(d.amount)
        let icons: String = SpendHeat.entries(on: d.iso, L.tx).prefix(3).map { Catalog.emoji($0.cat) }.joined()
        return Button { pick(d.iso, L, w) } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(HeatLook.fill(l))
                    .frame(width: 48, height: 48)
                    .overlay {
                        Text(HeatLook.short(d.amount, L.money)).font(HeatLook.fixed(15))
                            .monospacedDigit()
                            .foregroundStyle(HeatLook.ink(l))
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .padding(.horizontal, 3)
                    }
                    .shadow(color: l == 5 ? HeatLook.glow : HeatLook.clear, radius: l == 5 ? 9 : 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(HeatLook.weekdayName(d.iso)).font(.geist(15, .semibold))
                    Text(HeatLook.monthDay(d.iso)).font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(icons).font(.system(size: 22)).tracking(2).lineLimit(1).fixedSize()
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(HeatLook.weekdayName(d.iso)) \(HeatLook.monthDay(d.iso)), \(L.money.f(d.amount))")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the day")
    }

    // MARK: The day (Heat25DuoDay)

    /// "Friday" (20pt) over "December 11", ✕ on the right; the day's total as a 132pt tile.
    private func dayCard(_ iso: String, _ amount: Double, _ L: Ledger) -> some View {
        let l: Int = HeatLook.level(amount)
        let none: Bool = amount < 0.005
        let spoken: String = none ? "Nothing spent from the jars" : "\(L.money.f(amount)) spent, \(SpendHeat.levelName(l))"
        return VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(HeatLook.weekdayName(iso)).font(.geist(20, .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(HeatLook.longDate(iso)).font(.geist(13)).foregroundStyle(Tok.sub)
                }
                .accessibilityElement(children: .combine)
                .frame(maxWidth: .infinity, alignment: .leading)
                RoundButton(icon: "xmark", label: "Close this day", size: 44) {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { day = nil }
                }
                .accessibilityHint("Shows the weekends and the hottest days again")
            }
            .padding(.bottom, 8)
            dayTile(amount, none: none, L)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
        .glassCard(vertical: 18, horizontal: 16)
    }

    private func dayTile(_ amount: Double, none: Bool, _ L: Ledger) -> some View {
        let l: Int = HeatLook.level(amount)
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        return ZStack {
            if none {
                shape.fill(HeatLook.cell).overlay(shape.strokeBorder(HeatLook.cellLine, lineWidth: 1))
                Text("0").font(.geist(36, .semibold)).foregroundStyle(Tok.sub)
            } else {
                shape.fill(HeatLook.fill(l))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [HeatLook.shine, HeatLook.clear],
                                                               startPoint: .top, endPoint: .center), lineWidth: 1))
                    .shadow(color: l == 5 ? HeatLook.glow : HeatLook.clear, radius: l == 5 ? 22 : 0)
                Text(HeatLook.short(amount, L.money)).font(.geist(36, .semibold))
                    .monospacedDigit()
                    .foregroundStyle(HeatLook.ink(l))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 10)
            }
        }
        .frame(width: 132, height: 132)
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
    }

    /// The day's entries (".er": 42pt tile, name over who, the amount on the right), each opening
    /// the entry to edit.
    private func entriesCard(_ iso: String, _ L: Ledger) -> some View {
        let list: [Tx] = SpendHeat.entries(on: iso, L.tx)
        return VStack(alignment: .leading, spacing: 0) {
            if list.isEmpty {
                Text("Nothing was spent from the jars this day.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .frame(minHeight: 56, alignment: .leading)
            } else {
                ForEach(Array(list.enumerated()), id: \.element.id) { k, t in
                    if k > 0 {
                        Rectangle().fill(HeatLook.cellLine).frame(height: 1).accessibilityHidden(true)
                    }
                    entryRow(t, L)
                }
            }
        }
        .glassCard(vertical: 4, horizontal: 16)
    }

    private func entryRow(_ t: Tx, _ L: Ledger) -> some View {
        let who: String = L.name(t.who)
        return Button { router.edit(t) } label: {
            HStack(spacing: 12) {
                Text(Catalog.emoji(t.cat)).font(.system(size: 21))
                    .frame(width: 42, height: 42)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(HeatLook.cell)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(HeatLook.cellLine, lineWidth: 1))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(.geist(15, .medium)).lineLimit(1)
                    Text(who).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L.money.num(t.amt)).font(.geist(17, .semibold)).monospacedDigit()
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(t.name), \(L.categoryName(t.cat)), \(who), \(L.money.f(t.amt))")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the entry to edit")
    }
}

// MARK: Weekend blobs

/// Two blobs, their areas in proportion: Saturday and Sunday's average a day (pink, breathing
/// slowly) and the weekday one (peach). The bigger one is 196pt (less on a narrow card).
/// Reduce Motion: still.
struct HeatBlobs: View {
    let weekend: Double
    let weekday: Double
    let money: Money
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var breathe = false

    var body: some View {
        GeometryReader { g in
            let base: CGFloat = min(196, g.size.width * 0.6, g.size.height)
            let top: Double = max(weekend, weekday, 0.01)
            let dWe: CGFloat = base * CGFloat((max(0, weekend) / top).squareRoot())
            let dWk: CGFloat = base * CGFloat((max(0, weekday) / top).squareRoot())
            ZStack(alignment: .bottom) {
                if dWe > 1 {
                    blob(dWe, colors: HeatLook.weekendColors, value: weekend, label: "Sat, Sun", ink: Color.dyn(0xFFFFFF, 0xFFFFFF),
                         numberSize: 34, glow: HeatLook.weekendGlow)
                        .scaleEffect(breathe && !reduce ? 1.035 : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if dWk > 1 {
                    blob(dWk, colors: HeatLook.weekdayColors, value: weekday, label: "weekday", ink: Color.dyn(0x2A1206, 0x2A1206),
                         numberSize: 25, glow: HeatLook.weekdayShadow)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
        }
        .onAppear { startBreathing() }
        .onChange(of: reduce) { _, r in
            if r {
                withAnimation(Motion.fade) { breathe = false }
            } else {
                startBreathing()
            }
        }
    }

    private func startBreathing() {
        guard !reduce, !breathe else { return }
        withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { breathe = true }
    }

    private func blob(_ d: CGFloat, colors: [Color], value: Double, label: String, ink: Color, numberSize: CGFloat,
                      glow: Color) -> some View {
        Circle()
            .fill(RadialGradient(colors: colors, center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: d * 0.72))
            .overlay {
                VStack(spacing: 5) {
                    Text(money.num(value)).font(.geist(numberSize, .semibold)).tracking(em: -0.03, size: numberSize)
                        .monospacedDigit()
                    Text(label).font(.geist(12, .medium)).opacity(0.95)
                }
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(d * 0.14)
            }
            .shadow(color: glow, radius: 27)
            .frame(width: d, height: d)
    }
}
