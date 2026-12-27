import SwiftUI

/// Bills' month calendar (Fix28Bill, Bill8Duo / Bill8Fold / Bill8Up): a Sunday-first grid of
/// the budget month's days ("S M T W T F S", 11pt grey, 4pt below), on the open Duo with a
/// column on the right for each week's weight, then the legend.
/// - A day (Fix28 ".dy": a tile taller than wide, 47pt open, 46 folded, 62 upright and on
///   iPhones; 14pt corners, 5pt apart, faint glass, its date 12pt in the top left: the text
///   colour, days gone by grey at 4.5:1 or better in Night and Paper) shows one coin in the
///   bottom right, 17 to 25pt (28 upright), bigger when more goes out that day (√ of the day's
///   total against the heaviest day), always with the biggest charge's emoji. Lavender glow:
///   still due; red with a slow pulse: late; faded with a small tick: all paid; grey and faint:
///   skipped this month (fix 16: every charge that day skipped); a rounded square: only
///   subscriptions. A count badge (".cx": 16pt, 11pt figure, 4pt in from the
///   tile's top right) when a day has more than one charge.
/// - Today has a 2pt ring, days gone by have a fainter box, a payday is dashed mint with a "+" (and a
///   mint 💰 coin when nothing goes out that day). The picked day has a 2pt lime ring outside a
///   2pt gap.
/// - The week column (".wk", open Duo only): the week's total (12pt semibold) over a 6pt bar,
///   paid part soft lime, still-to-pay part lavender. The week ahead with the most still to pay
///   turns amber. Folded and upright the tiles get the whole width and the picked week's total
///   shows under the tapped day instead (`week(containing:)`, `CalendarDayStrip.note`).
/// Every day is a button (`onPick` with the day of the month): the page shows that day above the
/// calendar (`CalendarDayStrip`), "Nothing due" when nothing goes out. A budget month that
/// doesn't start on the 1st runs across two months: the 1st of the next one says its month.
/// Reduce Motion: the late coins hold still.
@MainActor
struct BillCalendar: View {
    /// How a coin looks.
    enum Look { case due, paid, late, payday, skipped }

    /// One day of the budget month, as the page worked it out.
    struct Day: Identifiable {
        /// "yyyy-MM-dd"
        let iso: String
        /// Day of the month.
        let day: Int
        /// "Jan" on the 1st of a month after the period's first day, else nil.
        let monthMark: String?
        /// Charges that day.
        let count: Int
        let paidAmt: Double
        let dueAmt: Double
        /// The coin's look; nil when nothing goes out.
        let look: Look?
        /// Every charge that day is a subscription.
        let square: Bool
        /// The biggest charge's emoji.
        let emoji: String
        let today: Bool
        let past: Bool
        let payday: Bool
        /// VoiceOver: "December 18, 2 charges, AED 383, due".
        let aria: String
        var id: String { iso }
        var total: Double { paidAmt + dueAmt }
        var pickable: Bool { look != nil || payday }
    }

    /// Coin sizes, the tiles' height and the week column per posture (Fix28Bill: `--dh` and the
    /// coins' 17 + 8·√ sizes).
    struct Sizes {
        var coinMin: CGFloat
        var coinMax: CGFloat
        /// The day tiles' height (taller than wide where the row allows).
        var tile: CGFloat
        /// The week column's width; 0: none (the picked week shows under the tapped day).
        var week: CGFloat
        static let open = Sizes(coinMin: 17, coinMax: 25, tile: 47, week: 50)
        static let folded = Sizes(coinMin: 17, coinMax: 25, tile: 46, week: 0)
        static let upright = Sizes(coinMin: 18, coinMax: 28, tile: 62, week: 0)
        var hasWeeks: Bool { week > 0 }
    }

    var days: [Day]
    /// "yyyy-MM-dd" of today (which weeks are ahead).
    var todayIso: String
    /// The lit day (day of the month): the one shown above the calendar.
    var picked: Int?
    var sizes: Sizes = .open
    var money: Money
    var onPick: (Int) -> Void

    /// "Dec 14", as the boards write dates.
    static func monthDay(_ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        return "\(DateKit.monthName(String(iso.prefix(7)), short: true)) \(d)"
    }

    /// Someone in the household is paid on this date.
    static func isPayday(_ iso: String, _ L: Ledger) -> Bool {
        let month = String(iso.prefix(7))
        let d = Int(iso.suffix(2)) ?? 0
        let dim = DateKit.daysIn(month)
        return L.household.incomes.contains { $0.amt > 0 && min($0.day, dim) == d }
    }

    /// "12k", "1.3k", "515" (the week column's figures).
    static func short(_ n: Double, _ money: Money) -> String {
        guard n >= 1000 else { return money.num(n) }
        let v: Double = n / 1000
        var s: String = n >= 10000 ? String(format: "%.0f", v) : String(format: "%.1f", v)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return s + "k"
    }

    /// Geist at a fixed size, for the small type inside the grid (the cells don't grow).
    nonisolated static func fixed(_ size: CGFloat, _ weight: GeistWeight = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }

    // MARK: Weeks

    /// One row of the grid: what goes out that week.
    struct WeekSum {
        var paid: Double = 0
        var due: Double = 0
        /// The week's first and last day in the budget month ("yyyy-MM-dd").
        var first: String = ""
        var last: String = ""
        /// The week ahead with the most still to pay.
        var hot = false
        var total: Double { paid + due }
    }

    /// The grid's rows: blanks before the first day (Sunday first) and after the last.
    static func grid(_ days: [Day]) -> [[Day?]] {
        guard let first = days.first else { return [] }
        let weekday: Int = DateKit.cal.component(.weekday, from: DateKit.date(first.iso))
        var cells: [Day?] = Array(repeating: nil, count: max(0, weekday - 1))
        for d in days { cells.append(d) }
        while cells.count % 7 != 0 { cells.append(nil) }
        var out: [[Day?]] = []
        var k = 0
        while k < cells.count {
            out.append(Array(cells[k..<(k + 7)]))
            k += 7
        }
        return out
    }

    /// Every row's sums, the heaviest week ahead marked `hot`.
    static func weeks(_ rows: [[Day?]], todayIso: String) -> [WeekSum] {
        var out: [WeekSum] = []
        for row in rows {
            var w = WeekSum()
            for case let d? in row {
                if w.first.isEmpty { w.first = d.iso }
                w.paid += d.paidAmt
                w.due += d.dueAmt
                w.last = d.iso
            }
            out.append(w)
        }
        // The week ahead (not over yet) with the most still to pay.
        var best: Int?
        var most: Double = 0
        for (i, w) in out.enumerated() where w.last >= todayIso && w.due > most {
            most = w.due
            best = i
        }
        if let best { out[best].hot = true }
        return out
    }

    /// The week (row of the grid) holding this day of the month, for the line under the tapped
    /// day when there's no week column.
    static func week(containing day: Int, in days: [Day], todayIso: String) -> WeekSum? {
        let rows: [[Day?]] = grid(days)
        let sums: [WeekSum] = weeks(rows, todayIso: todayIso)
        for (i, row) in rows.enumerated() where row.contains(where: { $0?.day == day }) {
            return sums[i]
        }
        return nil
    }

    // MARK: Body

    var body: some View {
        let rows: [[Day?]] = BillCalendar.grid(days)
        let weeks: [WeekSum] = BillCalendar.weeks(rows, todayIso: todayIso)
        let maxWk: Double = max(1, weeks.map(\.total).max() ?? 1)
        let maxDay: Double = max(1, days.map(\.total).max() ?? 1)
        let wk: CGFloat = sizes.week
        return VStack(alignment: .leading, spacing: 0) {
            weekdays(wk)
            VStack(spacing: 5) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 5) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, d in
                            cell(d, maxDay: maxDay)
                        }
                        if wk > 0 {
                            weekCell(weeks[i], index: i, maxWk: maxWk, hot: weeks[i].hot)
                                .frame(width: wk)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Bill calendar")
            legend
        }
        .glassCard(padding: 12)
    }

    /// ".cwh": the weekday letters over the columns, an empty slot over the week column.
    private func weekdays(_ wk: CGFloat) -> some View {
        HStack(spacing: 5) {
            ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, w in
                Text(w).font(.geist(11)).foregroundStyle(Tok.sub)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            if wk > 0 {
                Color.clear.frame(width: wk, height: 1)
            }
        }
        .frame(height: 14)
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cell(_ d: Day?, maxDay: Double) -> some View {
        if let d {
            let on: Bool = picked == d.day
            let ratio: CGFloat = CGFloat((d.total / maxDay).squareRoot())
            Button { onPick(d.day) } label: {
                DayFace(day: d, selected: on, ratio: d.look == nil ? 0 : ratio, sizes: sizes)
            }
            .buttonStyle(PressStyle(scale: 0.96))
            .accessibilityLabel(d.aria)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityHint(on ? "Shown above the calendar" : "Shows this day above the calendar")
        } else {
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: sizes.tile)
                .accessibilityHidden(true)
        }
    }

    /// ".wk": the total over its bar, 4pt in, 5pt apart, centred on the row.
    private func weekCell(_ w: WeekSum, index: Int, maxWk: Double, hot: Bool) -> some View {
        let pf: CGFloat = CGFloat(w.paid / maxWk)
        let uf: CGFloat = CGFloat(w.due / maxWk)
        var aria: String = "Week \(index + 1): \(money.f(w.total)), \(money.f(w.due)) still to pay"
        if hot { aria += ", the heaviest week ahead" }
        let hotText: Color = .dyn(0xF3E56B, 0x7A5F00)
        let warm = LinearGradient(colors: [Color(hex: 0xF6EE9A), Color(hex: 0xF3C86B)], startPoint: .leading, endPoint: .trailing)
        let cool = LinearGradient(colors: [Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)], startPoint: .leading, endPoint: .trailing)
        return VStack(alignment: .leading, spacing: 5) {
            Text(BillCalendar.short(w.total, money))
                .font(.geist(12, .semibold))
                .foregroundStyle(hot ? hotText : Tok.sub)
                .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { g in
                HStack(spacing: 0) {
                    Rectangle().fill(Color(hex: 0xD8F59A, opacity: 0.45))
                        .frame(width: g.size.width * min(1, pf))
                    Rectangle().fill(hot ? warm : cool)
                        .frame(width: g.size.width * min(1, uf))
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 6)
            .background(BillCalendar.track)
            .clipShape(Capsule())
        }
        .padding(.leading, 4)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    /// ".lg8": 14pt coins and 12pt grey names, 14 apart (6 between lines), 10 above, 4 in.
    private var legend: some View {
        Flow(spacing: 14, lineSpacing: 6) {
            legendItem(Coin(look: .paid, size: 14), "Paid")
            legendItem(Coin(look: .due, size: 14), "Due")
            legendItem(Coin(look: .late, size: 14, still: true), "Late")
            legendItem(Coin(look: .due, square: true, size: 14), "Subscription")
            legendItem(Coin(look: .payday, size: 14), "Payday")
            if days.contains(where: { $0.look == .skipped }) {
                legendItem(Coin(look: .skipped, size: 14), "Skipped")
            }
        }
        .padding(.top, 10)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    private func legendItem(_ coin: Coin, _ name: String) -> some View {
        HStack(spacing: 6) {
            coin
            Text(name).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
        }
    }

    /// var(--b8): bar and badge tracks.
    static let track = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
}

// MARK: - One day

/// Fix28 ".dy": the day tile (`Sizes.tile` high, the column's width, 14pt corners).
/// Night: rgba(255,255,255,.035) with a .06 edge (gone by: .015);
/// Paper: rgba(255,255,255,.55) with rgba(22,32,27,.08) (gone by: .3). Today: 2pt ring in the
/// text colour; payday: 1.5pt dashed mint on a mint tint (drawn over today's ring, as the CSS
/// cascade does). Picked: 2pt in the page colour, then 2pt lime (Paper: ink-green).
private struct DayFace: View {
    let day: BillCalendar.Day
    let selected: Bool
    /// √(day's total / heaviest day's total).
    let ratio: CGFloat
    let sizes: BillCalendar.Sizes

    private static let radius: CGFloat = 14

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: sizes.tile)
            .background { box }
            .overlay {
                // The coin in the bottom right (5pt in), clear of the date.
                GeometryReader { g in
                    coin(g.size)
                        .padding(.trailing, 5).padding(.bottom, 5)
                        .frame(width: g.size.width, height: g.size.height, alignment: .bottomTrailing)
                }
            }
            .overlay(alignment: .topLeading) { number }
            .overlay(alignment: .topTrailing) {
                if day.count > 1 {
                    countBadge
                } else if day.payday {
                    Text("+").font(BillCalendar.fixed(11, .semibold)).foregroundStyle(Tok.cap)
                        .padding(.top, 1).padding(.trailing, 5)
                }
            }
            .overlay {
                if selected { ring }
            }
            .contentShape(RoundedRectangle(cornerRadius: DayFace.radius, style: .continuous))
    }

    private var box: some View {
        let shape = RoundedRectangle(cornerRadius: DayFace.radius, style: .continuous)
        let fill: Color
        if day.payday {
            fill = .dyn(0x9FE8CF, 0x9FE8CF, night: 0.08, paper: 0.18)
        } else if day.past {
            fill = .dyn(0xFFFFFF, 0xFFFFFF, night: 0.015, paper: 0.3)
        } else {
            fill = .dyn(0xFFFFFF, 0xFFFFFF, night: 0.035, paper: 0.55)
        }
        return ZStack {
            shape.fill(fill)
            if day.payday {
                shape.strokeBorder(Color.dyn(0x9FE8CF, 0x2B8C6B, night: 0.75, paper: 0.7),
                                   style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            } else if day.today {
                shape.strokeBorder(Tok.text, lineWidth: 2)
            } else {
                shape.strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08), lineWidth: 1)
            }
        }
    }

    /// Fix28 ".dy .n": the date 12pt, 6pt in from the left and 4pt down; days to come and today in
    /// the text colour, days gone by grey (Tok.sub, no fading: 4.5:1 or better on the box in Night
    /// and Paper).
    private var number: some View {
        let label: String = day.monthMark.map { "\(day.day) \($0)" } ?? "\(day.day)"
        let ink: Color = day.past && !day.today ? Tok.sub : Tok.text
        return Text(label)
            .font(BillCalendar.fixed(12, day.today ? .semibold : .medium))
            .foregroundStyle(ink)
            .lineLimit(1)
            .padding(.leading, 6).padding(.top, 4)
    }

    /// ".cx": the number of charges that day, 16pt (11pt semibold figure in the page colour on
    /// the text colour), 4pt in from the tile's top right.
    private var countBadge: some View {
        Text("\(day.count)")
            .font(BillCalendar.fixed(11, .semibold))
            .foregroundStyle(Tok.bg)
            .lineLimit(1)
            .padding(.horizontal, 4)
            .frame(minWidth: 16, minHeight: 16)
            .background(Capsule().fill(Tok.text))
            .fixedSize()
            .padding(.top, 4).padding(.trailing, 4)
    }

    /// Fix 6: the coin always carries the biggest charge's emoji (52% of the coin).
    @ViewBuilder
    private func coin(_ s: CGSize) -> some View {
        if let look = day.look {
            // At most the tile less the date's corner (19pt across, 24 when it says its month;
            // 21pt down), so the two never meet.
            let across: CGFloat = s.width - (day.monthMark == nil ? 19 : 24)
            let down: CGFloat = s.height - 21
            let room: CGFloat = max(12, min(across, down).rounded())
            let hi: CGFloat = min(sizes.coinMax, room)
            let lo: CGFloat = min(sizes.coinMin, hi)
            let px: CGFloat = (lo + (hi - lo) * ratio).rounded()
            BillCalendar.Coin(look: look, square: day.square, size: px, emoji: day.emoji,
                              tick: look == .paid, tickSize: 11)
        } else if day.payday {
            let room: CGFloat = min(s.width - 19, s.height - 21)
            let px: CGFloat = min(24, max(12, room.rounded()))
            BillCalendar.Coin(look: .payday, size: px, emoji: "💰", emojiSize: (px * 0.54).rounded())
        }
    }

    /// box-shadow: 0 0 0 2px <page>, 0 0 0 4px #D8F59A (Paper #F4F1E8 and #2B8C6B).
    private var ring: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DayFace.radius + 2, style: .continuous)
                .strokeBorder(Tok.bg, lineWidth: 2)
                .padding(-2)
            RoundedRectangle(cornerRadius: DayFace.radius + 4, style: .continuous)
                .strokeBorder(Color.dyn(0xD8F59A, 0x2B8C6B), lineWidth: 2)
                .padding(-4)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Coin

extension BillCalendar {
    /// ".cn": a glass coin lit from the top left (radial gradient at 35% 30%).
    /// - due: #F6EEFF → #CDB0FF 48% → #8C6BD8, glow 0 0 12px rgba(205,176,255,.55), a 2pt dark
    ///   lip at the bottom and a 2pt white inner ring (Paper: a softer violet glow, whiter ring).
    /// - paid: #F1FFD6 → #D8F59A → #8FE3F0 at 55% (Paper 70%), less saturated, with a tick.
    /// - late: #FFE4E5 → #F5A0A4 → #D35E67, glow 14pt that swells to 22pt every 2.4s.
    /// - payday: #E9FFF6 → #9FE8CF → #3FA889, mint glow.
    /// - skipped (fix 16): the due colours without their colour or glow, faint (40%, Paper 50%).
    /// A subscription is a rounded square (30% corners). Badge: 15pt, 9pt figure, 6pt out of
    /// the top right; tick: 14pt dark disc with a lime check, 5pt out of the bottom right.
    struct Coin: View {
        var look: Look
        var square = false
        var size: CGFloat
        var emoji = ""
        /// Nil: 52% of the coin.
        var emojiSize: CGFloat? = nil
        var count = 1
        var tick = false
        var tickSize: CGFloat = 14
        /// A 2pt ring in the page colour (the paid row's overlapping coins).
        var ringed = false
        /// No pulse (the legend).
        var still = false
        @Environment(\.colorScheme) private var scheme
        @Environment(\.accessibilityReduceMotion) private var reduce
        @State private var lit = false

        var body: some View {
            let paper = scheme == .light
            let shape: BoxShape = square ? .rounded(size * 0.3) : .circle
            let pulses: Bool = look == .late && !still && !reduce
            ZStack {
                if look == .late {
                    OuterShadows(shape: shape, shadows: [BoxShadow(Color(hex: 0xF5A0A4, opacity: 0.8), blur: 22, spread: 3)])
                        .opacity(pulses && lit ? 1 : 0)
                }
                BoxSurface(shape: shape, shadows: Coin.shadows(look, paper)) {
                    Coin.gradient(look, size)
                }
                if ringed {
                    BoxOutline(kind: shape, grow: -1).stroke(Tok.bg, lineWidth: 2)
                }
                if !emoji.isEmpty {
                    Text(emoji).font(.system(size: emojiSize ?? (size * 0.52).rounded()))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(width: size, height: size)
            .overlay(alignment: .topTrailing) {
                if count > 1 { badge(paper).offset(x: 6, y: -6) }
            }
            .overlay(alignment: .bottomTrailing) {
                if tick { tickMark.offset(x: 5, y: 5) }
            }
            .saturation(look == .paid ? 0.7 : (look == .skipped ? 0 : 1))
            .opacity(look == .paid ? (paper ? 0.7 : 0.55) : (look == .skipped ? (paper ? 0.5 : 0.4) : 1))
            .onAppear {
                guard pulses else { return }
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { lit = true }
            }
            .accessibilityHidden(true)
        }

        private func badge(_ paper: Bool) -> some View {
            Text("\(count)")
                .font(BillCalendar.fixed(9, .semibold))
                .foregroundStyle(paper ? Color.white : Color(hex: 0x08110D))
                .lineLimit(1)
                .padding(.horizontal, 3)
                .frame(minWidth: 15, minHeight: 15)
                .background(Capsule().fill(paper ? Color(hex: 0x16201B) : Color(hex: 0xF2F5F3)))
                .fixedSize()
        }

        private var tickMark: some View {
            Circle().fill(Color(hex: 0x08110D))
                .frame(width: tickSize, height: tickSize)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: tickSize * 0.45, weight: .heavy))
                        .foregroundStyle(Color(hex: 0xD8F59A))
                }
        }

        static func gradient(_ look: Look, _ size: CGFloat) -> RadialGradient {
            let c: (UInt32, UInt32, UInt32, CGFloat)
            switch look {
            case .due, .skipped: c = (0xF6EEFF, 0xCDB0FF, 0x8C6BD8, 0.48)
            case .paid: c = (0xF1FFD6, 0xD8F59A, 0x8FE3F0, 0.5)
            case .late: c = (0xFFE4E5, 0xF5A0A4, 0xD35E67, 0.5)
            case .payday: c = (0xE9FFF6, 0x9FE8CF, 0x3FA889, 0.5)
            }
            let stops: [Gradient.Stop] = [
                .init(color: Color(hex: c.0), location: 0),
                .init(color: Color(hex: c.1), location: c.3),
                .init(color: Color(hex: c.2), location: 1),
            ]
            // "circle at 35% 30%" reaches the farthest corner: √(.65² + .7²) of the size.
            return RadialGradient(stops: stops, center: UnitPoint(x: 0.35, y: 0.3),
                                  startRadius: 0, endRadius: max(1, size * 0.955))
        }

        static func shadows(_ look: Look, _ paper: Bool) -> [BoxShadow] {
            switch look {
            case .due:
                if paper {
                    return [BoxShadow(Color(hex: 0x8C6BD8, opacity: 0.35), blur: 10),
                            .inner(Color.black.opacity(0.15), y: -2),
                            .inner(Color.white.opacity(0.45), spread: 2)]
                }
                return [BoxShadow(Color(hex: 0xCDB0FF, opacity: 0.55), blur: 12),
                        .inner(Color.black.opacity(0.18), y: -2),
                        .inner(Color.white.opacity(0.35), spread: 2)]
            case .paid, .skipped:
                return []
            case .late:
                return [BoxShadow(Color(hex: 0xF5A0A4, opacity: 0.65), blur: 14)]
            case .payday:
                return [BoxShadow(Color(hex: 0x9FE8CF, opacity: 0.5), blur: 12)]
            }
        }
    }

    /// Wrapping row: items `spacing` apart, lines `lineSpacing` apart, optionally centred
    /// (the detail chips, the legend, the actions).
    struct Flow: Layout {
        var spacing: CGFloat = 6
        var lineSpacing: CGFloat = 6
        var center = false

        private struct Line {
            var items: [Int] = []
            var width: CGFloat = 0
            var height: CGFloat = 0
        }

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let maxW: CGFloat = proposal.width ?? .infinity
            let lines = Flow.lines(subviews, maxW, spacing)
            var h: CGFloat = 0
            var w: CGFloat = 0
            for (i, l) in lines.enumerated() {
                h += l.height + (i > 0 ? lineSpacing : 0)
                w = max(w, l.width)
            }
            let width: CGFloat = (center && maxW.isFinite) ? maxW : w
            return CGSize(width: width, height: h)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let lines = Flow.lines(subviews, bounds.width, spacing)
            var y: CGFloat = bounds.minY
            for l in lines {
                var x: CGFloat = center ? bounds.minX + (bounds.width - l.width) / 2 : bounds.minX
                for i in l.items {
                    let sz = subviews[i].sizeThatFits(.unspecified)
                    subviews[i].place(at: CGPoint(x: x, y: y + (l.height - sz.height) / 2), proposal: ProposedViewSize(sz))
                    x += sz.width + spacing
                }
                y += l.height + lineSpacing
            }
        }

        private static func lines(_ subviews: Subviews, _ maxW: CGFloat, _ spacing: CGFloat) -> [Line] {
            var out: [Line] = []
            var cur = Line()
            for i in subviews.indices {
                let sz = subviews[i].sizeThatFits(.unspecified)
                let grown: CGFloat = cur.items.isEmpty ? sz.width : cur.width + spacing + sz.width
                if !cur.items.isEmpty && grown > maxW {
                    out.append(cur)
                    cur = Line(items: [i], width: sz.width, height: sz.height)
                } else {
                    cur.items.append(i)
                    cur.width = grown
                    cur.height = max(cur.height, sz.height)
                }
            }
            if !cur.items.isEmpty { out.append(cur) }
            return out
        }
    }
}

// MARK: - The tapped day

/// Fix28Bill ".dstp": the tapped day, above a calendar (Bills and the spending calendar). A 58pt
/// mint tile with the weekday (12pt medium) over the date (24pt semibold) and, on a day with
/// something, the day's total (12pt medium) under it; then the day's items as buttons (".dit":
/// at least 60pt tall, 20pt corners, faint glass with a 1pt edge; a 32pt coin or emoji tile, the
/// name 14pt semibold over the amount 12pt grey) in one row, so the calendar under it never
/// moves (fix 33f): two where they fit, else one, and a busy day's others as a "+6" tile (52
/// wide) that opens them all, two to a row, until another day is shown. The picked one has a
/// 2pt mint ring inside. "Nothing due" (or the page's words) in a dashed box when the day has
/// none. 8 apart. An optional `note` (12pt grey) sits under the items: Bills' picked week when
/// the calendar has no week column (fix 6).
@MainActor
struct CalendarDayStrip: View {
    struct Item: Identifiable {
        let id: String
        let emoji: String
        /// A bill coin's look; nil: the emoji on a glass tile (spending).
        var look: BillCalendar.Look? = nil
        /// A subscription's square coin.
        var square = false
        let name: String
        /// "350"
        let amount: String
        /// VoiceOver: "Phone bills, AED 350, due".
        let aria: String
        /// Nil: it only reads out (the salaries on a payday).
        var hint: String? = "Opens its page"
        var selected = false
    }

    /// "Fri"
    let weekday: String
    let day: Int
    /// VoiceOver: "Friday, December 18".
    let aria: String
    let items: [Item]
    /// "Nothing due"
    let empty: String
    /// A line under the items ("Dec 13 – 19 · 3,641 going out, 3,291 still to pay"); nil: none.
    var note: String? = nil
    /// The day's total under the date ("383"); nil: none.
    var total: String? = nil
    /// "yyyy-MM-dd" of the day shown: a busy day folds back to one row when it changes.
    var iso: String = ""
    var onTap: (String) -> Void

    /// A busy day's items all shown ("+6" tapped), until another day is shown.
    @State private var all = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    /// var(--zl): the boxes' edge.
    private static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    private static let glassTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 0.8)
    private static let glassBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.8)
    /// var(--za): the picked item's ring.
    private static let ring = Color.dyn(0x9FE8CF, 0x1B6B52)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            strip
            if let note {
                // Under the items, clear of the day tile (58 + 8).
                Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 70).padding(.trailing, 4)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("The day you tapped")
    }

    private var strip: some View {
        HStack(alignment: .top, spacing: 8) {
            dayTile
                .frame(maxHeight: .infinity)
            if items.isEmpty {
                Text(empty).font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 60, maxHeight: .infinity, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(CalendarDayStrip.edge, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
            } else if all && items.count > 2 {
                VStack(spacing: 8) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 8) {
                            ForEach(row) { it in button(it) }
                        }
                    }
                    fewerButton
                }
                .frame(maxWidth: .infinity)
            } else {
                oneRow
                    .frame(maxWidth: .infinity)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: iso.isEmpty ? "\(weekday) \(day)" : iso) { all = false }
    }

    /// The items in one row: both of two; on a busy day two (or one, when two don't fit at
    /// 118pt each) and the "+N" tile for the rest.
    @ViewBuilder
    private var oneRow: some View {
        if items.count <= 2 {
            HStack(spacing: 8) {
                ForEach(items) { it in button(it) }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                busyRow(2)
                busyRow(1)
            }
        }
    }

    /// The busy day's first `shown` items, the picked one always among them (moved to the front
    /// when it would sit inside "+N"), so its ring shows.
    private func visible(_ shown: Int) -> [Item] {
        var out: [Item] = Array(items.prefix(shown))
        if !out.contains(where: { $0.selected }), let picked = items.first(where: { $0.selected }) {
            out.removeLast()
            out.insert(picked, at: 0)
        }
        return out
    }

    private func busyRow(_ shown: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(visible(shown)) { it in
                button(it)
                    .frame(minWidth: 118, idealWidth: 118, maxWidth: .infinity)
            }
            moreButton(items.count - shown)
        }
    }

    /// "+6": the busy day's other items; tap to see them all.
    private func moreButton(_ n: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { all = true }
        } label: {
            Text("+\(n)").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                .monospacedDigit()
                .lineLimit(1).fixedSize()
                .frame(width: 52)
                .frame(maxHeight: .infinity)
                .frame(minHeight: 60)
                .background {
                    shape.fill(LinearGradient(colors: [CalendarDayStrip.glassTop, CalendarDayStrip.glassBottom],
                                              startPoint: .top, endPoint: .bottom))
                    shape.strokeBorder(CalendarDayStrip.edge, lineWidth: 1)
                }
                .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .accessibilityLabel("\(n) more")
        .accessibilityHint("Shows all of them")
    }

    /// Under all of a busy day's items: back to one row.
    private var fewerButton: some View {
        Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { all = false }
        } label: {
            Text("Show fewer").font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityHint("Shows the day in one row")
    }

    /// The items two by two.
    private var rows: [[Item]] {
        var out: [[Item]] = []
        var k = 0
        while k < items.count {
            out.append(Array(items[k..<min(k + 2, items.count)]))
            k += 2
        }
        return out
    }

    /// ".wh": #F2FFF9 → #BDEFD9 in Night and Paper, ink #0B120F.
    private var dayTile: some View {
        VStack(spacing: total == nil ? 4 : 2) {
            Text(weekday).font(.geist(12, .medium))
                .lineBox(total == nil ? 1.3 : 1.15, size: 12)
            Text("\(day)").font(.geist(24, .semibold)).tracking(em: -0.03, size: 24)
                .lineBox(1, size: 24)
            if let total {
                // Fix 33f: the day's total under the date.
                Text(total).font(.geist(12, .medium)).monospacedDigit()
                    .lineBox(1.15, size: 12)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(Color(hex: 0x0B120F))
        .frame(width: 58)
        .frame(minHeight: 60, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xF2FFF9), Color(hex: 0xBDEFD9)], startPoint: .top, endPoint: .bottom))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func button(_ it: Item) -> some View {
        if let hint = it.hint {
            Button { onTap(it.id) } label: { face(it) }
                .buttonStyle(PressStyle(scale: 0.97))
                .accessibilityLabel(it.aria)
                .accessibilityAddTraits(it.selected ? .isSelected : [])
                .accessibilityHint(hint)
        } else {
            face(it)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(it.aria)
        }
    }

    private func face(_ it: Item) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return HStack(spacing: 8) {
            icon(it)
            VStack(alignment: .leading, spacing: 2) {
                Text(it.name).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                Text(it.amount).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .background {
            shape.fill(LinearGradient(colors: [CalendarDayStrip.glassTop, CalendarDayStrip.glassBottom],
                                      startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(CalendarDayStrip.edge, lineWidth: 1)
            if it.selected {
                shape.strokeBorder(CalendarDayStrip.ring, lineWidth: 2)
            }
        }
        .contentShape(shape)
    }

    @ViewBuilder
    private func icon(_ it: Item) -> some View {
        if let look = it.look {
            BillCalendar.Coin(look: look, square: it.square, size: 32, emoji: it.emoji, emojiSize: 16, still: true)
        } else {
            Text(it.emoji).font(.system(size: 16))
                .frame(width: 32, height: 32)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(HeatLook.cell)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(HeatLook.cellLine, lineWidth: 1))
                }
                .accessibilityHidden(true)
        }
    }
}
