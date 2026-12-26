import SwiftUI

// The drawn parts of Debts › Payoff timeline (Payoff10*): the bars, the calendar, "Paid each
// month" and a picked debt's story. The numbers are `PayoffTimeline`'s; this only draws them.

// MARK: Bars

/// The timeline (".tl": 44pt above the rows for Play and the flags, 20pt below for the
/// years). A row per debt, in the order they end when faster (52pt rows on the open Duo, 54
/// folded, 60 upright): its tile (32pt, 11pt corners) and name over "🏁 normal end" and
/// "⚡ faster end"; then its bar, solid to the faster end (each step as tall as what it pays,
/// 10 + 16 × pay ÷ the monthly amount), a dashed outline on to the normal end, a ringed check
/// where it ends, a dotted drop to the debt its payment moves to, and "+100" pills where money
/// moves in. Year lines, the normal finish (dashed, 🏁) and the faster one (lime, ⚡) run down
/// the plot. While Play runs, the bars light up to the playhead and the rest dims.
@MainActor
struct PayoffBars: View {
    enum Posture { case open, folded, upright }

    let tl: PayoffTimeline
    let ledger: Ledger
    let posture: Posture
    let selected: String?
    /// The playhead's month boundary, while Play runs.
    let t: Int?
    let canPlay: Bool
    var playToggle: () -> Void
    var pick: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    private let top: CGFloat = 44
    private let bottom: CGFloat = 20
    private var rowH: CGFloat { posture == .open ? 52 : posture == .folded ? 54 : 60 }
    private var colW: CGFloat { posture == .upright ? 146 : 134 }

    var body: some View {
        let height: CGFloat = top + CGFloat(tl.rows.count) * rowH + bottom
        GeometryReader { g in
            let x0: CGFloat = colW + 8
            let pw: CGFloat = Swift.max(40, g.size.width - x0)
            ZStack(alignment: .topLeading) {
                PayoffGrid(tl: tl, ledger: ledger, x0: x0, pw: pw, height: height)
                ForEach(Array(tl.rows.enumerated()), id: \.element.id) { k, r in
                    row(r, k, width: g.size.width, pw: pw)
                        .offset(y: top + CGFloat(k) * rowH)
                }
                if let t {
                    PayoffPlayhead(label: ledger.payoffLabel(Swift.max(0, t - 1)), height: height)
                        .offset(x: x0 + pw * CGFloat(tl.x(t)))
                        .allowsHitTesting(false)
                }
                if canPlay {
                    playButton.offset(x: -2, y: -4)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("When each debt ends. Normal end \(PayoffLook.when(tl.normal.months, ledger)), faster \(PayoffLook.when(tl.faster.months, ledger))")
    }

    private var playButton: some View {
        let playing = t != nil
        return Button(action: playToggle) {
            HStack(spacing: 7) {
                Image(systemName: playing ? "stop.fill" : "play.fill").font(.system(size: 12, weight: .bold))
                    .accessibilityHidden(true)
                Text(playing ? "Stop" : "Play").font(.geist(13, .semibold))
            }
            .foregroundStyle(Tok.text)
            .padding(.leading, 10).padding(.trailing, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(PayoffLook.tile).overlay(Capsule().strokeBorder(PayoffLook.b8, lineWidth: 1)))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityLabel(playing ? "Stop" : "Play the payoff month by month")
    }

    private func row(_ r: PayoffTimeline.Row, _ k: Int, width: CGFloat, pw: CGFloat) -> some View {
        let on = selected == r.id
        let c = PayoffLook.color(r.id, ledger)
        let target: Int? = r.movesTo.flatMap { to in tl.rows.firstIndex(where: { $0.id == to }) }
        return Button { pick(r.id) } label: {
            HStack(spacing: 8) {
                label(r, c).frame(width: colW, alignment: .leading)
                PayoffRowPlot(tl: tl, money: ledger.money, row: r, color: c, pw: pw, rowH: rowH, t: t,
                              drop: target.map { CGFloat($0 - k) * rowH })
                    .frame(width: pw, height: rowH)
            }
            .frame(width: width, height: rowH, alignment: .leading)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(PayoffLook.tile)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(PayoffLook.b8, lineWidth: 1.5))
                        .padding(.horizontal, -8).padding(.vertical, 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria(r))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .accessibilityHint("Shows where its money goes")
    }

    private func label(_ r: PayoffTimeline.Row, _ c: Color) -> some View {
        HStack(spacing: 8) {
            PayoffIcon(icon: PayoffLook.icon(r.id, ledger), color: c, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(PayoffLook.name(r.id, ledger)).font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                Text("🏁 " + PayoffLook.when(r.normalEnd, ledger)).font(.geist(12)).foregroundStyle(Tok.sub2)
                Text("⚡ " + PayoffLook.when(r.fasterEnd, ledger)).font(.geist(12, .semibold)).foregroundStyle(PayoffLook.fast)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
        }
    }

    private func aria(_ r: PayoffTimeline.Row) -> String {
        let L = ledger
        var s = PayoffLook.name(r.id, L) + ", " + L.money.f(r.balance) + " left. Normal end "
            + PayoffLook.when(r.normalEnd, L) + ", faster " + PayoffLook.when(r.fasterEnd, L)
        if let to = r.movesTo { s += ". Then its payment goes to " + PayoffLook.name(to, L) } else { s += ". The last one" }
        return s
    }
}

/// A debt's tile: its emoji on its colour at 20%, ringed in its colour (1.5pt).
struct PayoffIcon: View {
    var icon: String
    var color: Color
    var size: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 11 / 32, style: .continuous)
        Text(icon).font(.system(size: size / 2))
            .frame(width: size, height: size)
            .background(shape.fill(color.opacity(0.2)))
            .overlay(shape.strokeBorder(color, lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// One row's plot: the dashed outline to the normal end, the steps, the end check, the drop
/// and the pills. While Play runs a dim copy shows the whole bar and the lit one is clipped to
/// the playhead.
private struct PayoffRowPlot: View {
    let tl: PayoffTimeline
    let money: Money
    let row: PayoffTimeline.Row
    let color: Color
    let pw: CGFloat
    let rowH: CGFloat
    let t: Int?
    /// How far down the debt its payment moves to sits (nil: none).
    let drop: CGFloat?

    private var cy: CGFloat { rowH / 2 + 4 }
    private func px(_ b: Int) -> CGFloat { pw * CGFloat(tl.x(b)) }
    private var ends: Bool { row.fasterEnd < PayoffTimeline.never }
    private var endX: CGFloat { px(Swift.min(row.fasterEnd, tl.span - 1) + 1) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ghost
            if t != nil { steps.opacity(0.25) }
            lit
                .mask(alignment: .leading) {
                    Rectangle().frame(width: t.map { px($0) } ?? (pw + 80)).padding(.vertical, -60)
                }
        }
        .frame(width: pw, height: rowH, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    /// The normal end's dashed outline (12pt, open on the left), from the faster end on.
    @ViewBuilder private var ghost: some View {
        let to: CGFloat = row.normalEnd >= PayoffTimeline.never ? pw : px(Swift.min(row.normalEnd, tl.span - 1) + 1)
        if to - endX > 1 {
            PayoffGhostShape()
                .stroke(PayoffLook.norm, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .opacity(0.75)
                .frame(width: to - endX, height: 12)
                .offset(x: endX, y: cy - 6)
        }
    }

    private var steps: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(row.segments.enumerated()), id: \.offset) { q, g in
                let h: CGFloat = 10 + 16 * CGFloat(g.pay / Swift.max(1, tl.monthly))
                let x: CGFloat = px(g.from)
                let w: CGFloat = Swift.max(2, px(g.to) - x)
                let shape = UnevenRoundedRectangle(topLeadingRadius: q == 0 ? 6 : 3, bottomLeadingRadius: q == 0 ? 6 : 3,
                                                   bottomTrailingRadius: 3, topTrailingRadius: 3, style: .continuous)
                shape.fill(color)
                    .overlay(shape.fill(LinearGradient(stops: [.init(color: .black.opacity(0.28), location: 0),
                                                               .init(color: .clear, location: 0.6)],
                                                       startPoint: .leading, endPoint: .trailing)))
                    .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.35)).frame(height: 1).padding(.horizontal, 3) }
                    .frame(width: w, height: h)
                    .offset(x: x, y: cy - h / 2)
            }
        }
    }

    private var lit: some View {
        ZStack(alignment: .topLeading) {
            steps
            if let drop, drop > 0, ends {
                PayoffDrop(height: drop, color: color)
                    .offset(x: endX - 1, y: cy)
            }
            if ends {
                ZStack {
                    Circle().fill(PayoffLook.pbg)
                    Circle().strokeBorder(color, lineWidth: 2)
                    PayoffCheck().stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 12, height: 12)
                }
                .frame(width: 22, height: 22)
                .offset(x: endX - 11, y: cy - 11)
            }
            ForEach(Array(row.pills.enumerated()), id: \.offset) { _, p in
                Text("+" + money.num(p.amount)).font(.geist(11, .semibold)).foregroundStyle(PayoffLook.ink)
                    .padding(.horizontal, 7).frame(height: 18)
                    .background(Capsule().fill(PayoffLook.fastGradient))
                    .fixedSize()
                    .offset(x: p.at == 0 ? 0 : px(p.at) + 6, y: cy - 30)
            }
        }
    }
}

/// The dashed outline's shape: top, round right end, bottom (no left side).
private struct PayoffGhostShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = rect.height / 2
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: Swift.max(rect.minX, rect.maxX - r), y: rect.minY))
        p.addArc(center: CGPoint(x: Swift.max(rect.minX, rect.maxX - r), y: rect.midY), radius: r,
                 startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return p
    }
}

/// The check in a debt's end ring (`M5 13l5 5L19 7` on a 24pt grid).
struct PayoffCheck: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = rect.width / 24
        p.move(to: CGPoint(x: rect.minX + 5 * s, y: rect.minY + 13 * s))
        p.addLine(to: CGPoint(x: rect.minX + 10 * s, y: rect.minY + 18 * s))
        p.addLine(to: CGPoint(x: rect.minX + 19 * s, y: rect.minY + 7 * s))
        return p
    }
}

/// The dotted drop from a finished debt to the next one, with a dot falling down it (2.8s,
/// over and over). Reduce Motion: the dotted line only.
struct PayoffDrop: View {
    var height: CGFloat
    var color: Color
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack(alignment: .top) {
            Path { p in
                p.move(to: CGPoint(x: 1, y: 0))
                p.addLine(to: CGPoint(x: 1, y: height))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 4]))
            .frame(width: 2, height: height)
            if !reduce {
                TimelineView(.animation) { ctx in
                    let p: Double = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) / 2.8
                    let f: Double = Swift.min(1, p / 0.8)
                    let eased: Double = f * f * (3 - 2 * f)
                    let o: Double = p < 0.15 ? p / 0.15 : p > 0.8 ? Swift.max(0, (1 - p) / 0.2) : 1
                    Circle().fill(color)
                        .frame(width: 10, height: 10)
                        .shadow(color: color, radius: 6)
                        .opacity(o)
                        .offset(y: 6 + (height - 16) * eased)
                }
                .frame(width: 10, height: height, alignment: .top)
            }
        }
        .frame(width: 2, height: height, alignment: .top)
        .allowsHitTesting(false)
    }
}

/// Year lines and labels, and the two finish lines with their flags.
private struct PayoffGrid: View {
    let tl: PayoffTimeline
    let ledger: Ledger
    let x0: CGFloat
    let pw: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(tl.years(nowYm: ledger.calendarYm)) { y in
                let x: CGFloat = x0 + pw * CGFloat(tl.x(y.at))
                Rectangle().fill(PayoffLook.grid).frame(width: 1, height: Swift.max(0, height - 56))
                    .offset(x: x, y: 40)
                Text(String(y.year)).font(.geist(11)).foregroundStyle(Tok.sub)
                    .fixedSize()
                    .offset(x: x + 4, y: height - 15)
            }
            if tl.normalEnds {
                PayoffFinish(fast: false, height: height)
                    .offset(x: x0 + pw * CGFloat(tl.x(tl.normal.months + 1)))
            }
            if tl.fasterEnds {
                PayoffFinish(fast: true, height: height)
                    .offset(x: x0 + pw * CGFloat(tl.x(tl.faster.months + 1)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A finish line from 28pt down to 16pt above the foot, with its 25pt flag on top: the normal
/// one dashed with 🏁, the faster one lime with ⚡ and a slow glow (none with Reduce Motion).
private struct PayoffFinish: View {
    var fast: Bool
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack(alignment: .topLeading) {
            Path { p in
                p.move(to: CGPoint(x: 0, y: 28))
                p.addLine(to: CGPoint(x: 0, y: height - 16))
            }
            .stroke(fast ? PayoffLook.fast : PayoffLook.norm,
                    style: StrokeStyle(lineWidth: fast ? 2 : 1.5, dash: fast ? [] : [4, 3]))
            flag.offset(x: -13, y: 2)
        }
        .frame(width: 1, height: height, alignment: .topLeading)
    }

    @ViewBuilder private var flag: some View {
        if fast {
            if reduce {
                flagFace(glow: 0)
            } else {
                TimelineView(.animation) { ctx in
                    let p: Double = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3
                    flagFace(glow: 0.5 - 0.5 * cos(2 * Double.pi * p))
                }
            }
        } else {
            Text("🏁").font(.system(size: 13))
                .frame(width: 25, height: 25)
                .background(Circle().fill(PayoffLook.pbg))
                .overlay(Circle().stroke(PayoffLook.norm, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])))
        }
    }

    private func flagFace(glow: Double) -> some View {
        Text("⚡").font(.system(size: 13))
            .frame(width: 25, height: 25)
            .background(Circle().fill(LinearGradient(colors: [PayoffLook.fast, PayoffLook.fast2], startPoint: .top, endPoint: .bottom)))
            .shadow(color: PayoffLook.glow.opacity(glow), radius: 9 * glow + 0.01)
    }
}

/// The playhead: a 2pt line with the month in a lime capsule (66 × 24) above it.
private struct PayoffPlayhead: View {
    var label: String
    var height: CGFloat
    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Tok.text).frame(width: 2, height: Swift.max(0, height - 44)).offset(y: 28)
            Text(label).font(.geist(12, .semibold)).foregroundStyle(PayoffLook.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 66, height: 24)
                .background(Capsule().fill(PayoffLook.fastGradient))
                .offset(x: -33, y: 4)
        }
        .frame(width: 2, height: height, alignment: .topLeading)
    }
}

// MARK: Calendar

/// The calendar view: a row per year, a tile per month (66pt, 9pt corners, 3 apart) with the
/// emoji of what ends there: bright when it ends there in the faster plan, faded at its normal
/// end. Months before the faster finish are lit, the finish month glows, the months the faster
/// plan saves are dashed.
@MainActor
struct PayoffCalendarView: View {
    let tl: PayoffTimeline
    let ledger: Ledger

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FlowRow(spacing: 14) {
                Text("⚡ Bright: ends here when faster")
                Text("🏁 Faded: normal end")
            }
            .font(.geist(12)).foregroundStyle(Tok.sub2)
            .padding(.top, 2)
            .accessibilityHidden(true)
            ForEach(tl.calendar(nowYm: ledger.calendarYm), id: \.year) { y in
                HStack(spacing: 8) {
                    Text(String(y.year)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                        .frame(width: 36, alignment: .leading)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 10), spacing: 3), count: 12), spacing: 3) {
                        ForEach(y.months, id: \.ym) { m in
                            PayoffMonthTile(month: m, ledger: ledger)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("When each debt ends, month by month. Normal end \(PayoffLook.when(tl.normal.months, ledger)), faster \(PayoffLook.when(tl.faster.months, ledger))")
    }
}

private struct PayoffMonthTile: View {
    let month: PayoffTimeline.CalMonth
    let ledger: Ledger

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let initial: String = String(DateKit.monthName(month.ym, short: true).prefix(1))
        let icons: [String] = Array(month.fasterIds.prefix(2)).map { PayoffLook.icon($0, ledger) }
        let faded: [String] = Array(month.normalIds.prefix(Swift.max(0, 2 - icons.count))).map { PayoffLook.icon($0, ledger) }
        VStack(spacing: 5) {
            Text(initial).font(.geist(11)).foregroundStyle(textColor)
            ForEach(Array(icons.enumerated()), id: \.offset) { _, e in Text(e).font(.system(size: 15)) }
            ForEach(Array(faded.enumerated()), id: \.offset) { _, e in
                Text(e).font(.system(size: 15)).opacity(0.42).saturation(0.4)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 7)
        .frame(maxWidth: .infinity, minHeight: 66, maxHeight: 66)
        .background { fill(shape) }
        .opacity(month.kind == .past ? 0.45 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tip)
    }

    private var textColor: Color {
        switch month.kind {
        case .finish: return PayoffLook.ink
        case .faster: return Tok.text
        default: return Tok.sub
        }
    }

    @ViewBuilder private func fill(_ shape: RoundedRectangle) -> some View {
        switch month.kind {
        case .finish:
            shape.fill(LinearGradient(colors: [PayoffLook.fast, PayoffLook.fast2], startPoint: .top, endPoint: .bottom))
                .shadow(color: PayoffLook.glow, radius: 8)
        case .faster:
            shape.fill(LinearGradient(colors: [PayoffLook.calOnTop, PayoffLook.calOnBottom], startPoint: .top, endPoint: .bottom))
        case .saved:
            shape.stroke(PayoffLook.norm, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        case .past, .after:
            shape.fill(PayoffLook.tile)
        }
    }

    private var tip: String {
        var s = DateKit.monthLabel(month.ym, short: false)
        let names = month.fasterIds.map { PayoffLook.name($0, ledger) }
        let normal = month.normalIds.map { PayoffLook.name($0, ledger) }
        if !names.isEmpty { s += ": " + names.joined(separator: " and ") + " paid off" }
        if !normal.isEmpty { s += (names.isEmpty ? ": " : ", ") + "normal end of " + normal.joined(separator: " and ") }
        if month.kind == .finish { s += ". Debt-free, faster" }
        return s
    }
}

// MARK: Paid each month

/// "Paid each month" (".area", 92pt): the normal plan's payments stacked a block per debt (the
/// longest at the bottom) under a dashed step line that falls as each ends; the faster plan's
/// level lime line, with what it adds shaded under it. "Debt payments in Budget" on the right.
/// Fix 33l: the lime line, its shading and "stays at" glide with the extra slider (the
/// slider's change is animated); with Reduce Motion they jump.
@MainActor
struct PayoffPaidCard: View {
    let tl: PayoffTimeline
    let ledger: Ledger
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let L = ledger
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Paid each month").font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                Spacer(minLength: 8)
                Text("Debt payments in Budget").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            chart.padding(.top, 10)
            axis.padding(.top, 5)
            FlowRow(spacing: 14) {
                HStack(spacing: 6) {
                    Path { p in p.move(to: CGPoint(x: 0, y: 1)); p.addLine(to: CGPoint(x: 18, y: 1)) }
                        .stroke(PayoffLook.norm, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        .frame(width: 18, height: 2)
                    Text("🏁 falls to " + L.money.num(tl.fallsTo))
                }
                HStack(spacing: 6) {
                    Capsule().fill(PayoffLook.fast).frame(width: 18, height: 3)
                    Text("⚡ stays at " + L.money.num(tl.monthly))
                        .contentTransition(.numericText(value: tl.monthly))
                }
            }
            .font(.geist(12)).foregroundStyle(Tok.sub2)
            .padding(.top, 10)
            .transaction { t in if reduce { t.animation = nil } }
            .accessibilityHidden(true)
        }
        .padding(.vertical, 14).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
        .accessibilityElement(children: .contain)
    }

    private var chart: some View {
        let L = ledger
        let nEnd: String = PayoffLook.when(tl.normal.months, L)
        let fEnd: String = PayoffLook.when(tl.faster.months, L)
        let aria: String = "Paid each month. Normal: starts at \(L.money.f(tl.setPay)) and falls to \(L.money.f(tl.fallsTo)), ends \(nEnd). Faster: stays at \(L.money.f(tl.monthly)), ends \(fEnd)"
        let end: Int = Swift.min(tl.faster.months, tl.span - 1) + 1
        return PayoffPaidChart(tl: tl, colors: tl.chartBlocks.map { PayoffLook.color($0.id, L) },
                               level: tl.monthly, endX: tl.x(end))
            .frame(height: 92)
            .transaction { t in if reduce { t.animation = nil } }
            .accessibilityElement()
            .accessibilityLabel(aria)
            .accessibilityAddTraits(.isImage)
    }

    private var axis: some View {
        GeometryReader { g in
            ForEach(tl.years(nowYm: ledger.calendarYm)) { y in
                Text(String(y.year)).font(.geist(11)).foregroundStyle(Tok.sub)
                    .fixedSize()
                    .offset(x: g.size.width * CGFloat(tl.x(y.at)))
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// The "Paid each month" drawing: the normal plan's blocks and dashed step line, the faster
/// plan's level line at `level` up to `endX` (0…1 across) with its shading. `level` and `endX`
/// animate, so the line glides as the slider moves (fix 33l).
private struct PayoffPaidChart: View, Animatable {
    let tl: PayoffTimeline
    let colors: [Color]
    var level: Double
    var endX: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(level, endX) }
        set {
            level = newValue.first
            endX = newValue.second
        }
    }

    var body: some View {
        let tl = tl
        let colors = colors
        let level: Double = level
        let endX: Double = endX
        return Canvas { ctx, size in
            let W = size.width, H = size.height
            let blocks = tl.chartBlocks
            let topV: Double = Swift.max(level, tl.setPay) * 1.08
            let px = { (b: Int) -> CGFloat in W * CGFloat(tl.x(b)) }
            let py = { (v: Double) -> CGFloat in H - CGFloat(v / Swift.max(1, topV)) * H }
            let fx: CGFloat = W * CGFloat(endX)
            if tl.fasterEnds {
                ctx.fill(Path(CGRect(x: 0, y: py(level), width: fx, height: H - py(level))),
                         with: .color(PayoffLook.fast.opacity(0.2)))
            }
            for (k, b) in blocks.enumerated() where k < colors.count {
                let r = CGRect(x: 0, y: py(b.base + b.min), width: px(b.to), height: py(b.base) - py(b.base + b.min))
                ctx.fill(Path(r), with: .color(colors[k].opacity(0.85)))
            }
            var stairs = Path()
            var v: Double = tl.setPay
            stairs.move(to: CGPoint(x: 0, y: py(v)))
            for b in blocks.reversed() {
                stairs.addLine(to: CGPoint(x: px(b.to), y: py(v)))
                v -= b.min
                stairs.addLine(to: CGPoint(x: px(b.to), y: py(Swift.max(0, v))))
            }
            ctx.stroke(stairs, with: .color(PayoffLook.norm), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
            if tl.fasterEnds {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: py(level)))
                line.addLine(to: CGPoint(x: fx, y: py(level)))
                line.addLine(to: CGPoint(x: fx, y: H))
                ctx.stroke(line, with: .color(PayoffLook.fast), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
            }
        }
    }
}

// MARK: A debt's story

/// One debt picked on the timeline: its tile, name and "AED 3,150 left · 36% a year"; its
/// normal and faster ends with how much sooner; "Where the money moves" (what moves in and
/// when, the extra, what it pays at the end, then where its payment goes); "Open …".
@MainActor
struct PayoffDebtStory: View {
    let tl: PayoffTimeline
    let ledger: Ledger
    let id: String
    @Environment(Router.self) private var router

    private struct Step: Identifiable {
        let id: Int
        let icons: [(String, Color)]
        let value: String
        let sub: String
    }

    var body: some View {
        let L = ledger
        if let r = tl.rows.first(where: { $0.id == id }) {
            let c = PayoffLook.color(id, L)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    PayoffIcon(icon: PayoffLook.icon(id, L), color: c, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(PayoffLook.name(id, L)).font(.geist(18, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                        Text(L.money.f(r.balance) + " left · " + DebtText.aprLine(r.apr))
                            .font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .padding(.bottom, 14)
                HStack(alignment: .top, spacing: 14) {
                    dateColumn("🏁", "Normal end", PayoffLook.when(r.normalEnd, L), fast: false)
                    dateColumn("⚡", "Faster", PayoffLook.when(r.fasterEnd, L), fast: true)
                }
                .accessibilityElement(children: .combine)
                PayoffWin(text: r.normalEnd > r.fasterEnd && r.normalEnd < PayoffTimeline.never
                          ? PayoffLook.months(r.normalEnd - r.fasterEnd) + " sooner" : "Same month", lit: true)
                    .padding(.top, 12)
            }
            .padding(.vertical, 16).padding(.horizontal, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 34) }
            moves(r)
            GlowButton("Open " + PayoffLook.name(id, L), height: 44, fontSize: 14, hPad: 18) { openIt() }
                .padding(.bottom, 2)
        }
    }

    private func dateColumn(_ icon: String, _ label: String, _ value: String, fast: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(icon).font(.system(size: 12)).accessibilityHidden(true)
                Text(label).font(.geist(13, .medium))
            }
            .foregroundStyle(fast ? PayoffLook.fast : Tok.sub2)
            Text(value).font(.geist(27, .semibold)).tracking(em: -0.025, size: 27)
                .foregroundStyle(fast ? PayoffLook.fast : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func steps(_ r: PayoffTimeline.Row) -> [Step] {
        let L = ledger
        var out: [(icons: [(String, Color)], value: String, sub: String)] = []
        if tl.extra > 0.005 && tl.firstTarget == id {
            out.append((icons: [("➕", PayoffLook.fast)], value: "+" + L.money.f(tl.extra), sub: "your extra, from now"))
        }
        for m in tl.moves where m.to == id {
            let icons: [(String, Color)] = m.from.map { (PayoffLook.icon($0, L), PayoffLook.color($0, L)) }
            out.append((icons: icons, value: "+" + L.money.f(m.amount), sub: "moves in, " + L.payoffLabel(m.at)))
        }
        let last: Int = Swift.min(r.fasterEnd, PayoffTimeline.never - 1)
        let top: Double = tl.fasterPay(id, month: last)
        out.append((icons: [(PayoffLook.icon(id, L), PayoffLook.color(id, L))], value: L.money.f(top) + " a month",
                    sub: top > r.min + 0.5 ? "up from " + L.money.f(r.min) : "its normal payment"))
        if let to = r.movesTo {
            out.append((icons: [(PayoffLook.icon(to, L), PayoffLook.color(to, L))], value: "Then to " + PayoffLook.name(to, L),
                        sub: "from " + L.payoffLabel(r.fasterEnd + 1)))
        } else if r.fasterEnd < PayoffTimeline.never {
            out.append((icons: [("🎉", PayoffLook.fast)], value: "Debt-free", sub: L.payoffLabel(r.fasterEnd)))
        }
        return out.enumerated().map { Step(id: $0.offset, icons: $0.element.icons, value: $0.element.value, sub: $0.element.sub) }
    }

    private func moves(_ r: PayoffTimeline.Row) -> some View {
        let list = steps(r)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Where the money moves").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                .padding(.top, 2).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(list) { s in
                if s.id > 0 {
                    Path { p in p.move(to: CGPoint(x: 1, y: 0)); p.addLine(to: CGPoint(x: 1, y: 16)) }
                        .stroke(PayoffLook.fast, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 4]))
                        .frame(width: 2, height: 16)
                        .padding(.leading, 28)
                        .padding(.vertical, -4)
                        .accessibilityHidden(true)
                }
                HStack(spacing: 12) {
                    HStack(spacing: -14) {
                        ForEach(Array(s.icons.enumerated()), id: \.offset) { _, ic in
                            Text(ic.0).font(.system(size: 16))
                                .frame(width: 32, height: 32)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(PayoffLook.pbg))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(ic.1, lineWidth: 1.5))
                        }
                    }
                    .frame(width: 58)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.value).font(.geist(18, .semibold)).tracking(em: -0.01, size: 18).foregroundStyle(Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(s.sub).font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                }
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// A card or loan opens on Debts (beside the list on the open Duo); a card plan on its own page.
    private func openIt() {
        if store_isPlan() {
            router.open(.loan(id))
        } else {
            router.open(.debtItem(id))
        }
    }

    private func store_isPlan() -> Bool { ledger.plans.contains(where: { $0.id == id }) }
}
