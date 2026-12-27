import SwiftUI

// Bills on the Mac (board MacDays): the one calendar with its Bills / Spending switch, and the
// pictures beside it. The page (Pages/MacBillsPage.swift) works out each day; this draws it.
// - Bills: each day a cell with its coins (bigger when more goes out; lavender due, pink late,
//   faded with a tick paid, grey skipped, mint payday), the week's bills beside each week.
// - Spending: each day gone by a tile coloured by what was spent from the jars that day
//   (`SpendHeat`: steps at 60, 150, 320 and 480) with its amount on it, so colour never carries
//   the meaning alone; days to come show their bills, faded; the week's spending beside it.
// - Under the grid, both: the average a day by weekday as seven bars, then the key (Bills: the
//   kinds of coin this month has; Spending: Quiet to Heavy). Bills also dims the days gone by,
//   keeps a payday's "+" when bills cover its coin, and badges a day of 3 or more charges.
// Every day is a button (Tab reaches it; Space picks it). Reduce Motion: nothing moves.

enum MacDaysMode: Equatable { case bills, spending }

/// The heat tiles' colours (the iPhone's `HeatLook`, the same in Night and Paper).
enum MacSpendHeat {
    private static let fillHex: [UInt32] = [0xFBE6C8, 0xF9C48E, 0xF2946A, 0xC93F57, 0xA3246A]

    static func fill(_ level: Int) -> Color { Color(hex: fillHex[max(1, min(5, level)) - 1]) }

    /// Dark ink on the three light tiles, white on the two dark ones.
    static func ink(_ level: Int) -> Color { level >= 4 ? Color.white : Color(hex: 0x2A1206) }

    /// The level of an amount as the tile shows it (rounded to whole units).
    static func level(_ amount: Double) -> Int { SpendHeat.level(amount.rounded()) }

    /// How far a level's tile sits in from the cell's edge.
    static func inset(_ level: Int) -> CGFloat {
        let k: [CGFloat] = [0.27, 0.19, 0.11, 0.03, 0.03]
        return k[max(1, min(5, level)) - 1]
    }

    static func radius(_ level: Int) -> CGFloat {
        let r: [CGFloat] = [9, 11, 13, 13, 13]
        return r[max(1, min(5, level)) - 1]
    }

    static func font(_ level: Int) -> CGFloat {
        let f: [CGFloat] = [12, 13, 16, 19, 21]
        return f[max(1, min(5, level)) - 1]
    }

    static let glow = Color(hex: 0xE2428C, opacity: 0.55)

    /// "587", "1.2k", "12k".
    static func short(_ n: Double, _ money: Money) -> String {
        guard n >= 999.5 else { return money.num(n) }
        let v: Double = n / 1000
        var s: String = n >= 9950 ? String(format: "%.0f", v) : String(format: "%.1f", v)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return s + "k"
    }

    static let weekdayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
}

/// A bill coin on a day.
struct MacDaysCoin: Identifiable {
    let id: String
    let look: MacBillCoin.Look
    let emoji: String
    let amount: Double
    let square: Bool
}

/// One day of the grid.
struct MacDaysCell: Identifiable {
    let iso: String
    let day: Int
    /// "Jan" on the 1st of a month inside the budget month.
    let mark: String?
    /// Biggest first (at most two drawn).
    let coins: [MacDaysCoin]
    /// Every charge that day (for the badge).
    let count: Int
    /// Everything due that day is paid.
    let paidAll: Bool
    let payday: Bool
    /// What was spent from the jars (nil: a day still to come).
    let spent: Double?
    let today: Bool
    let past: Bool
    let aria: String
    var id: String { iso }
}

/// A week's total beside its row.
struct MacDaysWeek {
    let total: Double
    /// The heaviest week ahead (bills).
    let hot: Bool
    let aria: String
}

@MainActor
struct MacDaysCalendar: View {
    let mode: MacDaysMode
    let cells: [MacDaysCell]
    let weeks: [MacDaysWeek]
    /// Average a day by weekday, Sunday first.
    let byWeekday: [Double]
    let picked: String?
    let money: Money
    let narrow: Bool
    var pick: (String) -> Void

    private var weekW: CGFloat { narrow ? 58 : 76 }
    private var gap: CGFloat { 6 }

    /// The rows, Sunday first: neighbouring days (faint) before the first day and after the last.
    private var rows: [[MacDaysCell?]] {
        guard let first = cells.first else { return [] }
        let lead: Int = SpendHeat.weekday(first.iso)
        var all: [MacDaysCell?] = Array(repeating: nil, count: lead)
        all.append(contentsOf: cells.map { Optional($0) })
        while all.count % 7 != 0 { all.append(nil) }
        var out: [[MacDaysCell?]] = []
        var k = 0
        while k < all.count {
            out.append(Array(all[k..<(k + 7)]))
            k += 7
        }
        return out
    }

    var body: some View {
        let rows = self.rows
        let lead: Int = cells.first.map { SpendHeat.weekday($0.iso) } ?? 0
        VStack(spacing: 0) {
            header
            GeometryReader { g in
                let barsH: CGFloat = narrow ? 34 : 50
                let gridH: CGFloat = max(1, g.size.height - barsH - 12 - 28)
                let rh: CGFloat = (gridH - gap * CGFloat(max(0, rows.count - 1))) / CGFloat(max(1, rows.count))
                let cw: CGFloat = (g.size.width - weekW - gap * 7) / 7
                VStack(spacing: gap) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        HStack(spacing: gap) {
                            ForEach(Array(row.enumerated()), id: \.offset) { j, c in
                                if let c {
                                    dayButton(c, w: cw, h: rh)
                                } else {
                                    filler(index: i * 7 + j, lead: lead, w: cw, h: rh)
                                }
                            }
                            weekCell(i < weeks.count ? weeks[i] : nil)
                                .frame(width: weekW, height: rh)
                        }
                    }
                    Spacer(minLength: 0)
                    bars(cw: cw)
                        .frame(height: barsH)
                    legend
                        .frame(height: 22)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(mode == .bills ? "Bill calendar" : "Spending calendar")
            }
        }
    }

    private var header: some View {
        HStack(spacing: gap) {
            ForEach(0..<7, id: \.self) { i in
                let weekend: Bool = i == 0 || i == 6
                Text(DateKit.weekdays[i]).font(.geist(13, weekend ? .semibold : .medium))
                    .foregroundStyle(weekend ? Tok.text : Tok.sub)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            Text("Week").font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                .frame(width: weekW, alignment: .trailing)
        }
        .padding(.bottom, 10)
        .accessibilityHidden(true)
    }

    /// A day outside the budget month: its number, faint, not a button.
    private func filler(index: Int, lead: Int, w: CGFloat, h: CGFloat) -> some View {
        let n: String = {
            guard let first = cells.first, let last = cells.last else { return "" }
            let iso: String = index < lead ? Period.addDays(first.iso, index - lead)
                                           : Period.addDays(last.iso, index - lead - cells.count + 1)
            return String(Int(iso.suffix(2)) ?? 0)
        }()
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return shape.fill(MKLook.fill.opacity(0.5))
            .overlay(shape.strokeBorder(MKLook.line.opacity(0.5), lineWidth: 1))
            .overlay(alignment: .topLeading) {
                Text(n).font(.geist(12, .semibold)).foregroundStyle(Tok.sub).opacity(0.5)
                    .padding(.leading, 9).padding(.top, 7)
            }
            .frame(width: max(0, w), height: max(0, h))
            .accessibilityHidden(true)
    }

    private func dayButton(_ c: MacDaysCell, w: CGFloat, h: CGFloat) -> some View {
        let on: Bool = picked == c.iso
        return Button { pick(c.iso) } label: {
            MacDaysFace(cell: c, mode: mode, picked: on, money: money, w: max(0, w), h: max(0, h))
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .macRingHover(radius: 14)
        .zIndex(on ? 2 : 0)
        .help(c.aria)
        .accessibilityLabel(c.aria)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "Click again for every day" : "Shows this day on the right")
    }

    private func weekCell(_ w: MacDaysWeek?) -> some View {
        Text(w.map { $0.total > 0.5 ? money.num($0.total) : "" } ?? "")
            .font(.geist(narrow ? 14 : 16, .semibold))
            .monospacedDigit()
            .foregroundStyle(w?.hot == true ? MKLook.amber : Tok.text)
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .help(w?.aria ?? "")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(w?.aria ?? "")
            .accessibilityHidden(w == nil || (w?.total ?? 0) < 0.5)
    }

    /// The key. Bills: Paid, Due, Late, Skipped, Subscription and Payday, the kinds this month
    /// has (as the old calendar did, Skipped only when there is one). Spending: Quiet to Heavy.
    @ViewBuilder
    private var legend: some View {
        if mode == .bills {
            let looks: [MacBillCoin.Look] = cells.flatMap { $0.coins.map(\.look) }
            let subs: Bool = cells.contains { $0.coins.contains { $0.square } }
            let payday: Bool = cells.contains { $0.payday }
            MacBillFlow(spacing: 14, lineSpacing: 6) {
                if looks.contains(.paid) { legendItem(MacBillCoin(look: .paid, size: 14), "Paid") }
                if looks.contains(.due) { legendItem(MacBillCoin(look: .due, size: 14), "Due") }
                if looks.contains(.late) { legendItem(MacBillCoin(look: .late, size: 14, still: true), "Late") }
                if looks.contains(.skipped) { legendItem(MacBillCoin(look: .skipped, size: 14), "Skipped") }
                if subs { legendItem(MacBillCoin(look: .due, square: true, size: 14), "Subscription") }
                if payday { legendItem(MacBillCoin(look: .payday, size: 14), "Payday") }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        } else {
            let sizes: [CGFloat] = [9, 12, 15, 18, 21]
            HStack(spacing: 8) {
                Text("Quiet")
                ForEach(0..<5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 5, style: .continuous).fill(MacSpendHeat.fill(i + 1))
                        .frame(width: sizes[i], height: sizes[i])
                }
                Text("Heavy")
                Spacer(minLength: 0)
            }
            .font(.geist(12)).foregroundStyle(Tok.sub)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Colour key, quiet to heavy: " + SpendHeat.rangeNames.joined(separator: ", ") + ". Each day also shows its amount")
        }
    }

    private func legendItem(_ coin: MacBillCoin, _ name: String) -> some View {
        HStack(spacing: 6) {
            coin
            Text(name).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
        }
    }

    /// The average a day for each weekday, under its column.
    private func bars(cw: CGFloat) -> some View {
        let mx: Double = byWeekday.max() ?? 0
        let top: Int? = mx > 0.005 ? byWeekday.firstIndex(of: mx) : nil
        let spoken: String = (0..<min(7, byWeekday.count)).map { "\(MacSpendHeat.weekdayNames[$0]) \(money.num(byWeekday[$0]))" }
            .joined(separator: ", ")
        return GeometryReader { g in
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(0..<7, id: \.self) { i in
                    let v: Double = i < byWeekday.count ? byWeekday[i] : 0
                    let h: CGFloat = mx > 0.005 ? max(8, CGFloat(v / mx) * g.size.height) : 8
                    UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 6, bottomTrailingRadius: 6,
                                           topTrailingRadius: 12, style: .continuous)
                        .fill(v > 0.005 ? MacSpendHeat.fill(MacSpendHeat.level(v)) : MKLook.fill)
                        .frame(width: max(0, cw), height: h)
                }
                Color.clear.frame(width: weekW, height: 1)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottomLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mx > 0.005 ? "Spending a day by weekday: \(spoken). \(MacSpendHeat.weekdayNames[top ?? 0]) is the heaviest"
                                       : "Nothing spent from the jars yet this month")
    }
}

/// One day's face: the faint cell, the number, then its coins (Bills, or a day to come) or its
/// heat tile (Spending); today's ring and the picked lime ring.
private struct MacDaysFace: View {
    let cell: MacDaysCell
    let mode: MacDaysMode
    let picked: Bool
    let money: Money
    let w: CGFloat
    let h: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let heat: Bool = mode == .spending && cell.spent != nil
        let level: Int = MacSpendHeat.level(cell.spent ?? 0)
        let fullTile: Bool = heat && (cell.spent ?? 0) > 0.5 && level >= 4
        // Bills: days gone by are dimmer (the old calendar's look); Spending keeps its tiles bright.
        let dim: Bool = mode == .bills && cell.past
        return ZStack {
            shape.fill(MKLook.fill.opacity(dim ? 0.45 : 1))
                .overlay(shape.strokeBorder(MKLook.line, lineWidth: 1))
            if heat {
                if let s = cell.spent, s > 0.5 { tile(s, level: level) }
            } else {
                coins
                    .opacity(mode == .spending ? 0.55 : 1)
            }
        }
        .overlay(alignment: .topLeading) {
            Text(cell.mark.map { "\(cell.day) \($0)" } ?? "\(cell.day)")
                .font(.geist(12, .semibold))
                .foregroundStyle(fullTile ? Color.white : Tok.text)
                .opacity(dim ? 0.55 : 1)
                .lineLimit(1)
                .padding(.leading, 9).padding(.top, 7)
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 3) {
                // A payday that also has bills keeps its "+" (the bills' coins cover the mint one).
                if mode == .bills && cell.payday && !cell.coins.isEmpty {
                    Text("+").font(.geist(13, .semibold)).foregroundStyle(Tok.cap)
                }
                if mode == .bills && cell.paidAll && !cell.coins.isEmpty {
                    MKCheck(size: 18)
                }
            }
            .padding(6)
        }
        .overlay {
            if cell.today {
                shape.strokeBorder(Tok.text, lineWidth: 2)
            }
        }
        .overlay {
            if picked {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Tok.bg, lineWidth: 2).padding(-2)
                    RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MKLook.pick, lineWidth: 2).padding(-4)
                }
                .shadow(color: MKLook.pick.opacity(0.4), radius: 10)
                .allowsHitTesting(false)
            }
        }
        .frame(width: w, height: h)
        .contentShape(shape)
    }

    private func tile(_ s: Double, level: Int) -> some View {
        let k: CGFloat = MacSpendHeat.inset(level)
        let tw: CGFloat = max(10, w * (1 - 2 * k))
        let th: CGFloat = max(10, h * (1 - 2 * k) - (level >= 4 ? 0 : 10))
        let shape = RoundedRectangle(cornerRadius: MacSpendHeat.radius(level), style: .continuous)
        return shape.fill(MacSpendHeat.fill(level))
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0)],
                                                       startPoint: .top, endPoint: .center), lineWidth: 1))
            .overlay {
                Text(MacSpendHeat.short(s, money))
                    .font(.geist(MacSpendHeat.font(level), .semibold))
                    .monospacedDigit()
                    .foregroundStyle(MacSpendHeat.ink(level))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 3)
            }
            .shadow(color: level == 5 ? MacSpendHeat.glow : .clear, radius: level == 5 ? 12 : 0)
            .frame(width: tw, height: th)
            .offset(y: level >= 4 ? 0 : 5)
    }

    /// Up to two coins, the biggest first, overlapping; a payday's mint coin when nothing else.
    @ViewBuilder
    private var coins: some View {
        let scale: CGFloat = max(0.55, min(1, w / 86))
        if !cell.coins.isEmpty {
            let shown: [MacDaysCoin] = Array(cell.coins.prefix(2))
            HStack(spacing: shown.count > 1 ? -10 * scale : 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { k, c in
                    let z: CGFloat = (30 + min(26, CGFloat(c.amount.squareRoot()) * 0.42)) * scale
                    // The count badge: one coin standing for several, or 3 and more on two coins.
                    let badge: Int = shown.count == 1 ? cell.count : (k == shown.count - 1 && cell.count >= 3 ? cell.count : 1)
                    MacBillCoin(look: c.look, square: c.square, size: min(z, w - 12), emoji: c.emoji, count: badge)
                }
            }
            .offset(y: 6)
        } else if cell.payday {
            MacBillCoin(look: .payday, size: 46 * scale, emoji: "💰").offset(y: 6)
        }
    }
}

// MARK: Beside the calendar

/// The picked day's spending as one big tile (".big5": 148pt, its level's colour, the amount).
struct MacDaysBigTile: View {
    let amount: Double
    let money: Money
    var size: CGFloat = 148

    var body: some View {
        let l: Int = MacSpendHeat.level(amount)
        RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
            .fill(amount > 0.5 ? MacSpendHeat.fill(l) : MKLook.fill)
            .overlay(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.5), Color.white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1))
            .overlay {
                Text(money.num(amount)).font(.geist(size * 0.31, .semibold)).tracking(em: -0.03, size: size * 0.31)
                    .monospacedDigit()
                    .foregroundStyle(amount > 0.5 ? MacSpendHeat.ink(l) : Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 10)
            }
            .shadow(color: l >= 5 ? MacSpendHeat.glow : .clear, radius: 22)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Weekends: Saturday and Sunday's average a day (pink) against the weekday one (peach), the
/// circles' areas in proportion.
struct MacDaysBlobs: View {
    let weekend: Double
    let weekday: Double
    let money: Money

    var body: some View {
        GeometryReader { g in
            let base: CGFloat = min(150, g.size.height, g.size.width * 0.58)
            let top: Double = max(weekend, weekday, 0.01)
            let dWe: CGFloat = base * CGFloat((max(0, weekend) / top).squareRoot())
            let dWk: CGFloat = base * CGFloat((max(0, weekday) / top).squareRoot())
            ZStack(alignment: .bottom) {
                if dWe > 1 {
                    blob(dWe, colors: [0xF27FAE, 0xC22E72, 0x7C1A55], value: weekend, label: "Sat, Sun", ink: .white, size: 32,
                         glow: Color(hex: 0xE2428C, opacity: 0.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if dWk > 1 {
                    blob(dWk, colors: [0xFFF6E4, 0xFAD3A4, 0xEFA66E], value: weekday, label: "weekday", ink: Color(hex: 0x2A1206),
                         size: 22, glow: Color.black.opacity(0.3))
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 6)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .bottom)
        }
    }

    private func blob(_ d: CGFloat, colors: [UInt32], value: Double, label: String, ink: Color, size: CGFloat,
                      glow: Color) -> some View {
        Circle()
            .fill(RadialGradient(colors: colors.map { Color(hex: $0) }, center: UnitPoint(x: 0.34, y: 0.28),
                                 startRadius: 0, endRadius: d * 0.72))
            .overlay {
                VStack(spacing: 3) {
                    Text(money.num(value)).font(.geist(size, .semibold)).monospacedDigit()
                    Text(label).font(.geist(12, .medium))
                }
                .foregroundStyle(ink)
                .lineLimit(1).minimumScaleFactor(0.4)
                .padding(d * 0.14)
            }
            .shadow(color: glow, radius: 22)
            .frame(width: d, height: d)
    }
}
