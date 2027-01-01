import SwiftUI

// The pieces Budget and its three sub-pages share on the Mac (Round 29: MacBudget, MacPayday,
// MacRent, MacParents). Mac versions of the iPhone's glass jars, payday coin, rent jar, cheque
// leaves and steppers (Twofold/Screens isn't compiled into Tandem), and the writes the pages and
// their set-up panels share. Everything is prefixed `MacBK` so it can't clash with another page.
//
// Every write is field by field through HouseholdStore (`updateHousehold`,
// `removeHouseholdFields`, `setBillDay`, `togglePaid`, `moveBudget`), so the other phone's
// changes stay.

// MARK: - Colours

/// The Rent25 / Pay26 / Fix28Jar colours that have no shared token (Night, Paper).
enum MacBKInk {
    /// Dashed edges, the jar's glass edge.
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// Faint fills.
    static let faint = Color.dyn(0xFFFFFF, 0x16201B, night: 0.055, paper: 0.05)
    /// Hairlines.
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.12)
    /// The page colour.
    static let page = Color.dyn(0x030504, 0xF4F1E8)
    static let lime = Color(hex: 0xD8F59A)
    static let cyan = Color(hex: 0x8FE3F0)
    /// Dark ink on lit things (the same in both looks).
    static let ink = Color(hex: 0x08110D)
    /// The cheque paper's ink.
    static let chequeInk = Color(hex: 0x14231C)
    /// The picked or next ring: lime, Paper green.
    static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    static let ringGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.42, paper: 0.28)
    /// Behind: the missed ring and the "Should be here" line.
    static let late = Color(hex: 0xF5A76B)
    static let warnA = Color(hex: 0xFFE2A6)
    static let warnB = Color(hex: 0xF5A76B)
    static let warnText = Color(hex: 0x2A1206)
    /// A cleared or paid leaf.
    static let doneA = Color.dyn(0x9FE8CF, 0x9FE8CF, night: 0.3, paper: 0.3)
    static let doneB = Color.dyn(0x8FE3F0, 0x8FE3F0, night: 0.18, paper: 0.18)
    /// The cheque paper.
    static let paperA = Color(hex: 0xFBFFF9)
    static let paperB = Color(hex: 0xDDF1E5)
    static let paperC = Color(hex: 0xCFE6F4)
    static let perf = Color(hex: 0x14231C, opacity: 0.35)
    /// The ".ice" pill: #F1FBFF to #A9DDF2.
    static let iceA = Color(hex: 0xF1FBFF)
    static let iceB = Color(hex: 0xA9DDF2)
    /// The lit choice (".lo [aria-pressed=true]", ".seg [aria-pressed=true]" in Night).
    static let litA = Color(hex: 0xF6FFFA)
    static let litB = Color(hex: 0xC8F3E1)
    /// A share line under the liquid.
    static let wetLine = Color(hex: 0x08110D, opacity: 0.28)
    /// The rent jar's shadow.
    static let jarShadow = Color.dyn(0x78E6BE, 0x163C32, night: 0.4, paper: 0.45)

    static var okGradient: LinearGradient { LinearGradient(colors: [lime, cyan], startPoint: .leading, endPoint: .trailing) }
    static var warnGradient: LinearGradient { LinearGradient(colors: [warnA, warnB], startPoint: .leading, endPoint: .trailing) }
    static var iceGradient: LinearGradient { LinearGradient(colors: [iceA, iceB], startPoint: .leading, endPoint: .trailing) }
    static var tickGradient: LinearGradient { LinearGradient(colors: [lime, cyan], startPoint: .top, endPoint: .bottom) }
    static var chequePaper: LinearGradient {
        LinearGradient(stops: [Gradient.Stop(color: paperA, location: 0), Gradient.Stop(color: paperB, location: 0.6),
                               Gradient.Stop(color: paperC, location: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Small pieces

/// ".ok" / ".warn" / ".ice": a 28pt pill, 13pt semibold, dark ink on lime to cyan, the warm
/// gradient or ice. The text carries the meaning (never the colour alone).
struct MacBKPill: View {
    enum Kind { case ok, warn, ice }
    var text: String
    var kind: Kind = .ok
    /// What VoiceOver says (the text when nil).
    var say: String? = nil

    var body: some View {
        Text(text)
            .font(.geist(13, .semibold))
            .foregroundStyle(kind == .warn ? MacBKInk.warnText : MacBKInk.ink)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(fill))
            .contentTransition(.opacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say ?? text)
    }

    private var fill: LinearGradient {
        switch kind {
        case .ok: return MacBKInk.okGradient
        case .warn: return MacBKInk.warnGradient
        case .ice: return MacBKInk.iceGradient
        }
    }
}

/// The round lime-to-cyan tick (".tk": 20pt).
struct MacBKTick: View {
    var size: CGFloat = 20
    var body: some View {
        Text("✓").font(.geist(size * 0.6, .semibold)).foregroundStyle(MacBKInk.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(MacBKInk.tickGradient))
            .accessibilityHidden(true)
    }
}

/// A card's row (".sr"): the label on the left, its control or value on the right, 46–52 tall,
/// a hairline above all but the first.
struct MacBKRow<Trailing: View>: View {
    var label: String
    var first = false
    var compact = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(.geist(compact ? 13 : 14, .medium)).foregroundStyle(Tok.text)
                .lineLimit(2).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .frame(minHeight: compact ? 46 : 52)
        .overlay(alignment: .top) {
            if !first { Rectangle().fill(MacBKInk.line).frame(height: 1) }
        }
    }
}

/// ".stp": − value + with 30pt round buttons. VoiceOver hears one adjustable control.
struct MacBKStepper: View {
    var label: String
    var value: String
    /// What VoiceOver says for the value ("the 10th", "3 months").
    var say: String
    var less: String = "Less"
    var more: String = "More"
    var canLess = true
    var canMore = true
    var minus: () -> Void
    var plus: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            stepButton("minus", less, enabled: canLess, action: minus)
            Text(value).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                .monospacedDigit()
                .lineLimit(1).fixedSize()
                .frame(minWidth: 44)
                .contentTransition(.numericText())
            stepButton("plus", more, enabled: canMore, action: plus)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue(say)
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: if canMore { plus() }
            case .decrement: if canLess { minus() }
            @unknown default: break
            }
        }
    }

    private func stepButton(_ icon: String, _ help: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            LineGlyph(name: icon, size: 13, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 30, height: 30)
                .background(Circle().fill(MacBKInk.faint))
                .overlay(Circle().strokeBorder(MacBKInk.line, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// ".seg": two choices in a faint capsule; the picked one lit (Night: mint glass, Paper: ink).
struct MacBKSeg: View {
    var options: [String]
    var picked: Int
    var label: String
    var pick: (Int) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let on = i == picked
                Button { pick(i) } label: {
                    Text(options[i]).font(.geist(13, on ? .semibold : .medium))
                        .foregroundStyle(on ? (paper ? Color.white : MacBKInk.ink) : Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background {
                            if on {
                                Capsule().fill(paper ? AnyShapeStyle(Color(hex: 0x18211D))
                                                     : AnyShapeStyle(LinearGradient(colors: [MacBKInk.litA, MacBKInk.litB],
                                                                                    startPoint: .top, endPoint: .bottom)))
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(MacBKInk.faint))
        .overlay(Capsule().strokeBorder(MacBKInk.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A short line saying what just happened, with Undo (the page's own, for writes the window's
/// delete toast doesn't cover: a rent share put in or taken out). Goes after 6 seconds.
struct MacBKUndo: Equatable {
    let id = UUID()
    var text: String
    /// The fields Undo writes back.
    var fields: [String: Double]
    /// The fields Undo removes.
    var drop: [String] = []

    static func == (a: MacBKUndo, b: MacBKUndo) -> Bool { a.id == b.id }
}

struct MacBKUndoBar: View {
    var undo: MacBKUndo
    var run: () -> Void
    var expire: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(undo.text).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                .lineLimit(2).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            GlowButton("Undo", kind: .primary, compact: true, height: 36, fontSize: 13, hPad: 14, action: run)
                .help("Undo")
        }
        .glassCard(vertical: 10, horizontal: 16, radius: 24)
        .task(id: undo.id) {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { expire() }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Glass jars (Budget's grid)

/// A jar's own colour on Budget's grid (as the iPhone's Fix28Jar): light at the top, deeper at
/// the bottom, the same in Night and Paper. Any other category takes one from the same set by
/// its id, so it keeps its colour.
struct MacBKHue {
    var top: Color
    var bottom: Color

    var liquid: LinearGradient { LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom) }

    private static let named: [String: (UInt32, UInt32)] = [
        "groceries": (0x9FE8CF, 0x4FBF9A),
        "dining": (0xFFD0B8, 0xF08C68),
        "transport": (0xFBE98B, 0xE0B63C),
        "kids": (0xF6C1E4, 0xC873B4),
        "fun": (0xCDB0FF, 0x8C6BD8),
        "shopping": (0xA9E6F5, 0x3FA5C4),
        "health": (0xC9F7A8, 0x76B53F),
        "allowA": (0xFFB5B9, 0xD8616B),
        "allowB": (0xFFD9A8, 0xE0954A),
        "travel": (0xB9D3FF, 0x5B8FD8),
        "gifts": (0xFFC6DA, 0xE06C93),
        "subs": (0xD9D2FF, 0x7F74D0),
        MacBlend.weekId: (0xD8F59A, 0x8FE3C8),
    ]

    private static let cycle: [(UInt32, UInt32)] = [
        (0x9FE8CF, 0x4FBF9A), (0xFFD0B8, 0xF08C68), (0xFBE98B, 0xE0B63C), (0xF6C1E4, 0xC873B4),
        (0xCDB0FF, 0x8C6BD8), (0xA9E6F5, 0x3FA5C4), (0xC9F7A8, 0x76B53F), (0xFFB5B9, 0xD8616B),
    ]

    static func of(_ id: String) -> MacBKHue {
        let pair: (UInt32, UInt32)
        if let p = named[id] {
            pair = p
        } else {
            // A steady number from the id (not `hashValue`, which changes every launch).
            var n: Int = 0
            for u in id.unicodeScalars { n = (n &* 31 &+ Int(u.value)) & 0xFFFF }
            pair = cycle[n % cycle.count]
        }
        return MacBKHue(top: Color(hex: pair.0), bottom: Color(hex: pair.1))
    }
}

/// A glass jar (".jv"): the lid, faint glass with a 2pt edge (red when over), the liquid in the
/// jar's colour from the bottom to what's left (a sliver while anything is left), the emoji in
/// the middle and a shine down the left. Picked: a 2.5pt ring with a soft glow (Paper: green,
/// no glow); `targeted` (a jar dragged over it) rings it the same way. `line`: today's line, a
/// 2pt dashed line in the ink colour 4pt past each side, at that height from the bottom (0…1).
struct MacBKGlassJar: View {
    var level: Double
    var hue: MacBKHue
    var emoji: String
    var over = false
    var picked = false
    var targeted = false
    var line: Double? = nil
    /// Anything left shows as at least a sliver (Budget); false shows the level as it is (Payday).
    var minLiquid = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    private static let glow = Color(hex: 0xD8F59A, opacity: 0.42)

    var body: some View {
        let paper: Bool = scheme == .light
        let lvl: Double = Money.pct(level)
        let shown: CGFloat = lvl > 0.001 ? CGFloat(minLiquid ? max(0.04, lvl) : lvl) : 0
        GeometryReader { (g: GeometryProxy) in
            let w: CGFloat = g.size.width
            let h: CGFloat = g.size.height
            let lidH: CGFloat = max(6, h * 0.083)
            let bodyH: CGFloat = h - lidH - 1
            let r: CGFloat = w * 0.22
            let shape = UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r * 1.25,
                                               bottomTrailingRadius: r * 1.25, topTrailingRadius: r, style: .continuous)
            let inner = UnevenRoundedRectangle(topLeadingRadius: max(0, r - 3), bottomLeadingRadius: max(0, r * 1.25 - 3),
                                               bottomTrailingRadius: max(0, r * 1.25 - 3), topTrailingRadius: max(0, r - 3),
                                               style: .continuous)
            let ringOn: Bool = picked || targeted
            ZStack(alignment: .top) {
                ZStack {
                    shape.fill(glass(paper))
                    ZStack(alignment: .bottom) {
                        Color.clear
                        UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                                               topTrailingRadius: 6, style: .continuous)
                            .fill(hue.liquid)
                            .frame(height: max(0, bodyH - 6) * shown)
                        // The shine (".in::after").
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.05)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: w * 0.08, height: bodyH * 0.56)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(.leading, w * 0.09).padding(.top, bodyH * 0.08)
                    }
                    .clipShape(inner)
                    .padding(3)
                    Text(emoji).font(.system(size: max(12, w * 0.37)))
                        .shadow(color: Color.black.opacity(0.3), radius: 2, x: 0, y: 2)
                    shape.stroke(edge(paper), lineWidth: 2)
                    if ringOn {
                        shape.stroke(MacBKInk.ring, lineWidth: 2.5)
                            .padding(-2.5)
                            .shadow(color: paper ? Color.clear : MacBKGlassJar.glow, radius: 13)
                    }
                    if let line {
                        let y: CGFloat = bodyH * (1 - CGFloat(Money.pct(line)))
                        Path { (p: inout Path) in
                            p.move(to: CGPoint(x: -4, y: y))
                            p.addLine(to: CGPoint(x: w + 4, y: y))
                        }
                        .stroke(Tok.text.opacity(0.75), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
                }
                .frame(width: w, height: bodyH)
                .padding(.top, lidH + 1)
                // The lid (".k").
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(lid(paper))
                    .frame(width: w * 0.72, height: lidH)
            }
            .frame(width: w, height: h, alignment: .top)
        }
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.8), value: lvl)
        .animation(reduce ? nil : .easeOut(duration: 0.2), value: picked || targeted)
        .accessibilityHidden(true)
    }

    private func glass(_ paper: Bool) -> LinearGradient {
        if paper {
            return LinearGradient(stops: [Gradient.Stop(color: Color.white.opacity(0.95), location: 0),
                                          Gradient.Stop(color: Color.white.opacity(0.5), location: 0.45),
                                          Gradient.Stop(color: Color.white.opacity(0.88), location: 1)],
                                  startPoint: .leading, endPoint: .trailing)
        }
        return LinearGradient(stops: [Gradient.Stop(color: Color.white.opacity(0.12), location: 0),
                                      Gradient.Stop(color: Color.white.opacity(0.03), location: 0.45),
                                      Gradient.Stop(color: Color.white.opacity(0.08), location: 1)],
                              startPoint: .leading, endPoint: .trailing)
    }

    private func edge(_ paper: Bool) -> Color {
        if over { return Tok.hot }
        return paper ? Color(hex: 0x16201B, opacity: 0.3) : Color.white.opacity(0.32)
    }

    private func lid(_ paper: Bool) -> LinearGradient {
        let c: [Color] = paper ? [Color(hex: 0xC9CFCB), Color(hex: 0x9AA39E)]
                               : [Color(hex: 0x8D9692, opacity: 0.9), Color(hex: 0x59605D, opacity: 0.9)]
        return LinearGradient(colors: c, startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Cheque leaves

enum MacBKLeafKind { case done, next, later }

/// A cheque leaf (".lf"): rounded, a dotted perforation down the left, the month (semibold)
/// with the tick above it when done and a small line under it. Done: faint mint; next: cheque
/// paper with the lime ring and glow; later: a dashed outline.
struct MacBKLeaf: View {
    var kind: MacBKLeafKind
    var title: String
    var small: String? = nil
    var big = false

    var body: some View {
        let radius: CGFloat = big ? 20 : 12
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        VStack(spacing: big ? 8 : 4) {
            if kind == .done { MacBKTick(size: big ? 26 : 20) }
            Text(title).font(.geist(big ? 20 : 13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            if let small, !small.isEmpty {
                Text(small).font(.geist(big ? 12.5 : 11, .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(textColor)
        .padding(.leading, big ? 12 : 6).padding(.trailing, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { fill(shape) }
        .overlay(alignment: .leading) {
            MacBKPerfLine()
                .stroke(perfColor, style: StrokeStyle(lineWidth: big ? 3 : 2, lineCap: .round, dash: [0.1, big ? 6 : 4]))
                .frame(width: 3)
                .padding(.vertical, big ? 10 : 5)
                .padding(.leading, big ? 8 : 4)
        }
        .overlay {
            if kind == .later {
                shape.strokeBorder(MacBKInk.edge, style: StrokeStyle(lineWidth: big ? 2 : 1.5, dash: [5, 4]))
            }
        }
        .background {
            if kind == .next { shape.fill(MacBKInk.ringGlow).blur(radius: 14) }
        }
        .overlay {
            if kind == .next { shape.inset(by: -2.5).strokeBorder(MacBKInk.ring, lineWidth: 2.5) }
        }
    }

    @ViewBuilder private func fill(_ shape: RoundedRectangle) -> some View {
        switch kind {
        case .done: shape.fill(LinearGradient(colors: [MacBKInk.doneA, MacBKInk.doneB], startPoint: .top, endPoint: .bottom))
        case .next: shape.fill(MacBKInk.chequePaper)
        case .later: shape.fill(Color.clear)
        }
    }

    private var textColor: Color {
        switch kind {
        case .done: return Tok.text
        case .next: return MacBKInk.chequeInk
        case .later: return Tok.sub
        }
    }

    private var perfColor: Color { kind == .next ? MacBKInk.perf : MacBKInk.edge }
}

/// A vertical line down the middle of its frame (the perforation).
struct MacBKPerfLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}

/// A horizontal line across the middle of its frame (share lines, "Should be here").
struct MacBKHLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

// MARK: - Payday's numbers

/// Payday pours the month's pay into the jars Budget plans, with Budget's own numbers
/// (`MacBlend`), so the two always agree and the left over is the bill buffer (as the iPhone's
/// `BudgetPayday`).
enum MacBKPayday {
    static func input(_ L: Ledger) -> PaydayInput {
        let B = MacBlend(L, mode: .spread)
        let parentsId: String? = L.household.parentsBill
        let parents: Double = B.bills.first { (b: MacBudBill) -> Bool in b.row.bill.id == parentsId }?.amount ?? 0
        let billSum: Double = B.bills.reduce(0.0) { (s: Double, b: MacBudBill) -> Double in s + b.amount }
        let weekly: Double = B.weekly?.limit ?? 0
        var i = PaydayInput()
        i.income = L.income
        i.bills = billSum - parents
        i.parents = parents
        i.debts = B.debt?.amount ?? 0
        i.savings = B.savings
        i.pocket = B.pocket
        i.weekly = weekly
        i.otherJars = B.jarLimit - weekly
        i.rent = B.rent
        return i
    }

    /// Everything Payday needs about the latest payday.
    struct Now {
        let plan: PaydayPlan
        let payday: String
        let key: String
        let record: PaydayRecord
        let poured: Set<PaydayJarKind>
        var done: Bool { plan.isDone(poured) }
        var toSplit: Double { plan.toSplit(poured) }
        var short: Bool { plan.isShort }
        var allSet: Bool { plan.isAllSet(poured) }
    }

    static func now(_ L: Ledger) -> Now {
        let h = L.household
        let payday = Payday.current(today: L.todayIso, h)
        let key = Payday.key(payday, h)
        let rec = Payday.record(h, key: key)
        // This month's trims (when the pay was short) come off Budget's amounts here only.
        let plan = PaydayPlan(input(L)).trimmed(rec.trim)
        let poured = Payday.poured(plan, record: rec, rentPut: Payday.rentPut(h, key: key))
        return Now(plan: plan, payday: payday, key: key, record: rec, poured: poured)
    }

    /// Budget's chip: "💰 It’s payday" on the day, else "💰 Payday Dec 25" (the next one).
    static func chip(_ L: Ledger) -> String {
        let h = L.household
        guard Payday.hasPay(h) else { return "💰 Payday" }
        if Payday.isDay(L.todayIso, h) { return "💰 It’s payday" }
        guard let next = Payday.upcoming(today: L.todayIso, h, count: 1).first else { return "💰 Payday" }
        return "💰 Payday " + RentJar.shortDay(next)
    }
}

/// Pay26's jar colours (the same in both looks).
enum MacBKPayInk {
    static func jar(_ k: PaydayJarKind) -> Color {
        switch k {
        case .bills: return Color(hex: 0xCDB0FF)
        case .rent: return Color(hex: 0x9FE8CF)
        case .parents: return Color(hex: 0xF7C9B8)
        case .debts: return Color(hex: 0xF5A0A4)
        case .savings: return Color(hex: 0x8FE3F0)
        case .pocket: return Color(hex: 0xDDB0F5)
        case .weekly: return Color(hex: 0xD8F59A)
        case .jars: return Color(hex: 0xF3E56B)
        }
    }

    static func deep(_ k: PaydayJarKind) -> Color {
        switch k {
        case .bills: return Color(hex: 0x8C6BD8)
        case .rent: return Color(hex: 0x4FBF9A)
        case .parents: return Color(hex: 0xF08C68)
        case .debts: return Color(hex: 0xD8616B)
        case .savings: return Color(hex: 0x3FA5C4)
        case .pocket: return Color(hex: 0xC873B4)
        case .weekly: return Color(hex: 0x76B53F)
        case .jars: return Color(hex: 0xE0B63C)
        }
    }

    static func hue(_ k: PaydayJarKind) -> MacBKHue { MacBKHue(top: jar(k), bottom: deep(k)) }

    /// The left over's slice.
    static let over = Color.dyn(0xF2F5F3, 0x9AA8A0)
    static let coinInk = Color(hex: 0x0B1F17)
}

// MARK: - The coin and the ring

/// One slice of the ring: from `start` to `end` degrees (0 at the top, clockwise), on a circle
/// 146/158 of the box's half width (the board's 316 viewBox).
struct MacBKArc: Shape {
    var start: Double
    var end: Double

    func path(in rect: CGRect) -> Path {
        let r: CGFloat = min(rect.width, rect.height) / 2 * (146.0 / 158.0)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addArc(center: c, radius: r, startAngle: .degrees(start - 90), endAngle: .degrees(end - 90), clockwise: false)
        return p
    }
}

/// The ring (".rng"): a 13/316 stroke per slice, 7° apart, round ends; a poured jar's slice fades.
struct MacBKRing: View {
    var arcs: [PaydayArc]
    var poured: Set<PaydayJarKind>
    var size: CGFloat
    var label: String
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let lw: CGFloat = size * 13 / 316
        ZStack {
            ForEach(arcs, id: \.id) { (a: PaydayArc) in
                let b: Double = a.from * 360 + 3.5
                let e: Double = max(a.to * 360 - 3.5, b + 0.5)
                MacBKArc(start: b, end: e)
                    .stroke(color(a.id), style: StrokeStyle(lineWidth: lw, lineCap: .round))
                    .opacity(faded(a.id) ? 0.16 : 1)
            }
        }
        .frame(width: size, height: size)
        .animation(reduce ? nil : Motion.tint, value: poured)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isImage)
    }

    private func color(_ id: String) -> Color {
        guard let k = PaydayJarKind(rawValue: id) else { return MacBKPayInk.over }
        return MacBKPayInk.jar(k)
    }

    private func faded(_ id: String) -> Bool {
        guard let k = PaydayJarKind(rawValue: id) else { return false }
        return poured.contains(k)
    }
}

/// The coin's face (178-unit box): two eyes, a smile (wider once every jar is full, a frown
/// while the pay is short), pink cheeks.
struct MacBKFace: View {
    var happy: Bool
    var sad = false

    var body: some View {
        Canvas { ctx, size in
            let k: CGFloat = size.width / 178
            let ink = Color(hex: 0x14231C)
            for x: CGFloat in [70, 108] {
                let r = CGRect(x: (x - 6) * k, y: (66 - 8) * k, width: 12 * k, height: 16 * k)
                ctx.fill(Path(ellipseIn: r), with: .color(ink))
            }
            var mouth = Path()
            if sad {
                mouth.move(to: CGPoint(x: 77 * k, y: 92 * k))
                mouth.addQuadCurve(to: CGPoint(x: 101 * k, y: 92 * k), control: CGPoint(x: 89 * k, y: 80 * k))
            } else if happy {
                mouth.move(to: CGPoint(x: 72 * k, y: 80 * k))
                mouth.addQuadCurve(to: CGPoint(x: 106 * k, y: 80 * k), control: CGPoint(x: 89 * k, y: 100 * k))
            } else {
                mouth.move(to: CGPoint(x: 77 * k, y: 82 * k))
                mouth.addQuadCurve(to: CGPoint(x: 101 * k, y: 82 * k), control: CGPoint(x: 89 * k, y: 93 * k))
            }
            ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 5 * k, lineCap: .round))
            let cheek = Color(hex: 0xFF9FB2, opacity: 0.5)
            for x: CGFloat in [54, 124] {
                let r = CGRect(x: (x - 8) * k, y: (80 - 8) * k, width: 16 * k, height: 16 * k)
                ctx.fill(Path(ellipseIn: r), with: .color(cheek))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The salary coin (".pcn"): a lime-to-cyan pearl with a face and what's still to split.
/// `lifted` is the drag's bigger glow; `short` the warm frowning coin.
struct MacBKCoin: View {
    var size: CGFloat
    var amount: String
    var happy: Bool
    var lifted = false
    var plain = false
    var short = false
    @Environment(\.colorScheme) private var scheme

    private var stops: [Gradient.Stop] {
        if short {
            return [Gradient.Stop(color: Color(hex: 0xFFFFFF), location: 0),
                    Gradient.Stop(color: Color(hex: 0xFFE2C0), location: 0.45),
                    Gradient.Stop(color: Color(hex: 0xF5A76B), location: 1)]
        }
        return [Gradient.Stop(color: Color(hex: 0xF6FFDD), location: 0),
                Gradient.Stop(color: Color(hex: 0xD3F59A), location: 0.4),
                Gradient.Stop(color: Color(hex: 0x8FE3C8), location: 0.7),
                Gradient.Stop(color: Color(hex: 0x5CC3DA), location: 1)]
    }

    private func glow(_ paper: Bool) -> Color {
        if plain { return .clear }
        if short { return Color(hex: 0xF5A76B, opacity: lifted ? 0.6 : 0.4) }
        return Color(hex: paper ? 0x5AD2AA : 0xBEF5AA, opacity: lifted ? 0.75 : 0.45)
    }

    var body: some View {
        let paper = scheme == .light
        let font: CGFloat = max(10, size * 0.205)
        ZStack {
            Circle().fill(RadialGradient(stops: stops, center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0,
                                         endRadius: size * 0.907))
            Circle().fill(LinearGradient(colors: [Color(hex: 0x146E78, opacity: 0), Color(hex: 0x146E78, opacity: 0.3)],
                                         startPoint: UnitPoint(x: 0.5, y: 0.6), endPoint: .bottom))
            Circle().fill(RadialGradient(colors: [Color.white.opacity(0.98), Color.white.opacity(0)],
                                         center: UnitPoint(x: 0.32, y: 0.24), startRadius: 0, endRadius: size * 0.285))
            Circle().strokeBorder(Color.white.opacity(lifted ? 0.5 : 0.4), lineWidth: max(2, size * 0.024))
            MacBKFace(happy: happy, sad: short)
            if !amount.isEmpty {
                Text(amount)
                    .font(.geist(font, .semibold)).tracking(em: -0.045, size: font)
                    .monospacedDigit()
                    .foregroundStyle(MacBKPayInk.coinInk)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .frame(width: size * 0.86)
                    .offset(y: size * 0.1525)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: glow(paper), radius: lifted ? 45 : 35)
        .shadow(color: plain ? .clear : Color.black.opacity(paper ? 0.2 : 0.6), radius: lifted ? 30 : 20, y: lifted ? 36 : 22)
    }
}

/// The waiting coin's float: 6pt up and back over 4.5s. Off under Reduce Motion, while dragging
/// and once every jar is full.
struct MacBKFloat: ViewModifier {
    var on: Bool

    func body(content: Content) -> some View {
        if on {
            content.phaseAnimator([false, true]) { v, up in
                v.offset(y: up ? -6 : 0)
            } animation: { _ in
                .easeInOut(duration: 2.25)
            }
        } else {
            content
        }
    }
}

/// The short bar: round, striped warm past what came in, lime to cyan up to `fraction`.
struct MacBKShortBar: View {
    var fraction: Double

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let fill: CGFloat = w * CGFloat(max(0, min(1, fraction)))
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0xF5A76B, opacity: 0.2))
                Canvas { ctx, size in
                    let stripe = Color(hex: 0xF5A76B, opacity: 0.55)
                    let lean: CGFloat = size.height * 0.47
                    var x: CGFloat = -lean
                    while x < size.width + lean {
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: size.height))
                        p.addLine(to: CGPoint(x: x + 7, y: size.height))
                        p.addLine(to: CGPoint(x: x + 7 + lean, y: 0))
                        p.addLine(to: CGPoint(x: x + lean, y: 0))
                        p.closeSubpath()
                        ctx.fill(p, with: .color(stripe))
                        x += 14
                    }
                }
                .clipShape(Capsule())
                Capsule().fill(MacBKInk.okGradient).frame(width: fill)
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

// MARK: - The rent jar

/// The big rent jar (".bj"): the neck over the glass body, the liquid with its wave (lime to
/// cyan; warm when behind), a dashed line at each share, the "Should be here" line when behind,
/// the shine and the amount.
struct MacBKRentJar: View {
    var level: Double
    var expected: Double?
    var shares: Int
    var warm: Bool
    var amount: String
    var of: String
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let bodyH: CGFloat = max(40, g.size.height - 16)
            ZStack(alignment: .top) {
                jarBody(width: w, height: bodyH).padding(.top, 16)
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.14, paper: 0.95),
                                                  Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.6)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(MacBKInk.edge, lineWidth: 2))
                    .frame(width: w * 0.74, height: 20)
            }
            .frame(width: w, height: g.size.height, alignment: .top)
        }
    }

    private func shape(_ w: CGFloat) -> UnevenRoundedRectangle {
        let t: CGFloat = min(44, w * 0.14)
        let b: CGFloat = min(64, w * 0.2)
        return UnevenRoundedRectangle(topLeadingRadius: t, bottomLeadingRadius: b, bottomTrailingRadius: b,
                                      topTrailingRadius: t, style: .continuous)
    }

    private func jarBody(width w: CGFloat, height h: CGFloat) -> some View {
        let lvl: CGFloat = CGFloat(max(0, min(1, level)))
        let s = shape(w)
        let wet: CGFloat = max(0, h * lvl + 4 - h * 0.12)
        return ZStack(alignment: .bottom) {
            LinearGradient(stops: [Gradient.Stop(color: Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 0.95), location: 0),
                                   Gradient.Stop(color: Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.02, paper: 0.5), location: 0.45),
                                   Gradient.Stop(color: Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.07, paper: 0.88), location: 1)],
                           startPoint: .leading, endPoint: .trailing)
            liquid(height: h * lvl)
            shareLines(height: h, level: lvl)
            if let e = expected { shouldBe(height: h, at: CGFloat(e)) }
            shine(width: w, height: h)
            // The page's text colour where the glass is empty, the dark ink where the liquid is
            // behind the words, so an empty jar reads in Night too.
            words(width: w)
                .foregroundStyle(Tok.text)
                .overlay {
                    words(width: w)
                        .foregroundStyle(MacBKInk.ink)
                        .mask(alignment: .bottom) { Rectangle().frame(height: wet) }
                }
                .padding(.bottom, h * 0.12)
        }
        .frame(width: w, height: h)
        .clipShape(s)
        .overlay(s.stroke(MacBKInk.edge, lineWidth: 2.5))
        .shadow(color: MacBKInk.jarShadow, radius: 25, x: 0, y: 18)
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 1), value: level)
    }

    private func words(width w: CGFloat) -> some View {
        let size: CGFloat = min(46, max(28, w * 0.13))
        return VStack(spacing: 6) {
            Text(amount).font(.geist(size, .semibold)).tracking(em: -0.04, size: size)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(of).font(.geist(14, .medium)).lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: w)
    }

    private var liquidFill: LinearGradient {
        let stops: [Gradient.Stop] = warm
            ? [Gradient.Stop(color: Color(hex: 0xFFE9A8), location: 0), Gradient.Stop(color: Color(hex: 0xF6B071), location: 0.6),
               Gradient.Stop(color: Color(hex: 0xEE8E6E), location: 1)]
            : [Gradient.Stop(color: Color(hex: 0xDDF7A6), location: 0), Gradient.Stop(color: Color(hex: 0xA9EDC4), location: 0.45),
               Gradient.Stop(color: Color(hex: 0x7FD9EA), location: 1)]
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private func liquid(height: CGFloat) -> some View {
        Rectangle().fill(liquidFill)
            .frame(height: height)
            .overlay(alignment: .top) {
                if height > 2 {
                    MacBKWave(color: warm ? Color(hex: 0xFFE9A8) : Color(hex: 0xDDF7A6))
                        .frame(height: 14)
                        .offset(y: -12)
                }
            }
            .frame(maxWidth: .infinity)
    }

    private func shareLines(height h: CGFloat, level: CGFloat) -> some View {
        let n = max(1, shares)
        let marks: [Int] = n > 1 ? Array(1..<n) : []
        return ZStack(alignment: .bottom) {
            ForEach(marks, id: \.self) { k in
                let at = CGFloat(k) / CGFloat(n)
                MacBKHLine()
                    .stroke(at < level ? MacBKInk.wetLine : MacBKInk.edge, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .frame(height: 2)
                    .padding(.bottom, h * at - 1)
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func shouldBe(height h: CGFloat, at: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            MacBKHLine()
                .stroke(MacBKInk.late, style: StrokeStyle(lineWidth: 3, dash: [7, 4]))
                .frame(height: 3)
            Text("Should be here").font(.geist(12, .semibold)).foregroundStyle(Tok.text)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(MacBKInk.page))
                .overlay(Capsule().strokeBorder(MacBKInk.late, lineWidth: 1.5))
                .padding(.trailing, 10)
                .padding(.bottom, 8)
        }
        .padding(.bottom, max(0, h * at - 1.5))
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    private func shine(width w: CGFloat, height h: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom))
            .frame(width: w * 0.08, height: h * 0.58)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, w * 0.09)
            .padding(.top, h * 0.09)
            .allowsHitTesting(false)
    }
}

/// The liquid's wave: drifts 50pt to the side and back over 5s; still under Reduce Motion.
struct MacBKWave: View {
    var color: Color

    var body: some View {
        MacClock(paused: false, still: 0) { t in
            let x: CGFloat = CGFloat(25 - 25 * cos(t * .pi / 5))
            MacBKWaveShape().fill(color)
                .padding(.horizontal, -60)
                .offset(x: x)
        }
    }
}

/// "M0 8 Q25 0 50 8 T100 8 … V14 H0 Z" over the width.
struct MacBKWaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step: CGFloat = 50
        let h = rect.height
        let mid: CGFloat = h * 8 / 14
        p.move(to: CGPoint(x: rect.minX, y: mid))
        var x: CGFloat = rect.minX
        var up = true
        while x < rect.maxX {
            let ctrlY: CGFloat = up ? 0 : h
            p.addQuadCurve(to: CGPoint(x: x + step, y: mid), control: CGPoint(x: x + step / 2, y: ctrlY))
            x += step
            up.toggle()
        }
        p.addLine(to: CGPoint(x: x, y: h))
        p.addLine(to: CGPoint(x: rect.minX, y: h))
        p.closeSubpath()
        return p
    }
}

/// A month's circle beside the rent jar (".mo i"): the tick when its share went in, "!" in an
/// orange ring when missed, its day in an orange ring on the day, its day dashed while to come.
struct MacBKMonthDot: View {
    var state: RentMonthState
    var day: Int
    var size: CGFloat = 36

    var body: some View {
        Group {
            switch state {
            case .filled:
                Text("✓").font(.geist(15, .semibold)).foregroundStyle(MacBKInk.ink)
                    .frame(width: size, height: size)
                    .background(Circle().fill(MacBKInk.tickGradient))
            case .due:
                Text("\(day)").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(MacBKInk.late, lineWidth: 2))
            case .missed:
                Text("!").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(MacBKInk.late, lineWidth: 2))
            case .coming:
                Text("\(day)").font(.geist(13, .semibold)).foregroundStyle(Tok.sub)
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(MacBKInk.edge, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Your rent

enum MacBKRent {
    /// How often a cheque can come (as the iPhone's set-up).
    static let choices: [Int] = [1, 2, 3, 4, 6, 12]

    /// The next choice up or down from `n`.
    static func every(after n: Int, up: Bool) -> Int {
        if up { return choices.first { $0 > n } ?? n }
        return choices.last { $0 < n } ?? n
    }

    /// "3 months", "1 month".
    static func months(_ n: Int) -> String { n == 1 ? "1 month" : "\(n) months" }

    /// The step of the next cheque from the anchor (`Household.rentDate`), or nil when not set up.
    static func step(_ h: Household, today: String) -> Int? {
        guard RentJar.isSet(h), let anchor = h.rentDate else { return nil }
        return RentJar.nextStep(anchor: anchor, every: RentJar.every(h), today: today, day: RentJar.chequeDay(h))
    }

    /// The cheque `k` steps from the anchor ("yyyy-MM-dd").
    static func cheque(_ h: Household, step k: Int) -> String? {
        guard let anchor = h.rentDate, anchor.count >= 10 else { return nil }
        return RentJar.chequeDate(anchor: anchor, every: RentJar.every(h), step: k, day: RentJar.chequeDay(h))
    }

    /// "Cheque 2 of 4": the next cheque's place in the year of cheques counted from the anchor
    /// (the year has 12 ÷ every of them).
    static func number(_ h: Household, today: String) -> (n: Int, of: Int)? {
        guard let k = step(h, today: today) else { return nil }
        let count: Int = max(1, 12 / RentJar.every(h))
        return (n: ((k % count) + count) % count + 1, of: count)
    }

    /// Field by field: the share goes in on payday (no day of its own) or on `day`.
    @MainActor static func setSave(_ store: HouseholdStore, payday: Bool, day: Int) {
        if payday {
            store.removeHouseholdFields(["rentSaveDay"])
        } else {
            store.updateHousehold(["rentSaveDay": max(1, min(31, day))])
        }
    }

    /// The day of the month the cheques are dated (`rentDay`).
    @MainActor static func setChequeDay(_ store: HouseholdStore, _ day: Int) {
        store.updateHousehold(["rentDay": max(1, min(31, day))])
    }

    /// Months between cheques (`rentEvery`), written with the next cheque as the new anchor
    /// (`rentDate`, and its day as `rentDay`), as the set-up does, so the cheque that's next
    /// stays next and only the ones after it move.
    @MainActor static func setEvery(_ store: HouseholdStore, _ h: Household, today: String, _ n: Int) {
        var fields: [AnyHashable: Any] = ["rentEvery": max(1, min(12, n))]
        if let next = RentJar.state(h, today: today)?.next {
            fields["rentDate"] = next
            fields["rentDay"] = RentJar.chequeDay(h)
        }
        store.updateHousehold(fields)
    }
}

// MARK: - Your parents' rent

enum MacBKParents {
    /// The bill's own day before the set-up moved it (`parentsBillDay`), else its day.
    static func baseDay(_ b: Bill, _ h: Household) -> Int {
        if h.parentsBill == b.id, let d = h.parentsBillDay { return d }
        return b.day
    }

    /// The days the first day can be: any with calendar months; else the same side of the budget
    /// month's start day as the bill's own day (crossing it would move a budget month's due date
    /// into the other calendar month, and the paid cheque would read wrongly).
    static func fromRange(_ b: Bill, _ h: Household) -> ClosedRange<Int> {
        let start: Int = Period.startDay(of: h)
        guard start > 1 else { return 1...31 }
        return baseDay(b, h) < start ? 1...(start - 1) : start...31
    }

    /// Saves the set-up field by field (`updateHousehold`, the bill's day with `setBillDay`), as
    /// the iPhone's ParentsSetupSheet: the bill, the first of its 12 cheques, the days it can be
    /// paid (its first day is the bill's own day) and the category that is their rent (left out
    /// when it's the bill's own). The bill's own day before it was first moved is kept
    /// (`parentsBillDay`); another bill picked gets its day back. Your own rent isn't touched.
    @MainActor static func save(_ store: HouseholdStore, _ L: Ledger, bill id: String, from: String, dayFrom: Int, dayTo: Int, cat: String?) {
        guard let b = L.bills.first(where: { $0.id == id }) else { return }
        let h: Household = L.household
        var fields: [AnyHashable: Any] = [:]
        var drop: [String] = []
        fields["parentsBill"] = id
        fields["parentsFrom"] = from
        let r: ClosedRange<Int> = fromRange(b, h)
        let first: Int = min(r.upperBound, max(r.lowerBound, dayFrom))
        fields["parentsDayTo"] = max(first, min(31, dayTo))
        if let c = cat, c != b.cat {
            fields["parentsCat"] = c
        } else {
            drop.append("parentsCat")
        }
        let oldId: String? = h.parentsBill
        var original: Int? = oldId == id ? h.parentsBillDay : nil
        if let o = oldId, o != id, let d = h.parentsBillDay, let old = L.bills.first(where: { $0.id == o }), old.day != d {
            store.setBillDay(o, day: d)
        }
        if b.day != first {
            if original == nil { original = b.day }
            store.setBillDay(id, day: first)
        }
        if let d = original, d != first {
            fields["parentsBillDay"] = d
        } else {
            drop.append("parentsBillDay")
        }
        store.updateHousehold(fields)
        store.removeHouseholdFields(drop)
    }

    /// The same, from the page's own set-up rows: what's set now with one thing changed.
    @MainActor static func change(_ store: HouseholdStore, _ L: Ledger, dayFrom: Int? = nil, dayTo: Int? = nil, cat: String?? = nil) {
        let h = L.household
        guard let b = RentJar.parentsBill(h, bills: L.bills),
              let book = RentJar.parents(h, bills: L.bills, today: L.todayIso) else { return }
        let picked: String? = L.parentsCat.flatMap { (p: ParentsCat) -> String? in p.chosen ? p.id : nil }
        let newFrom: Int = dayFrom ?? book.from
        let newTo: Int = max(newFrom, dayTo ?? book.to)
        let newCat: String? = cat ?? picked
        save(store, L, bill: b.id, from: book.months[0], dayFrom: newFrom, dayTo: newTo, cat: newCat)
    }

    /// Takes Parents' rent off Budget: your own rent stays, and the bill keeps everything but a
    /// day the set-up moved, which goes back.
    @MainActor static func remove(_ store: HouseholdStore, _ L: Ledger) {
        let h = L.household
        if let id = h.parentsBill, let d = h.parentsBillDay, let b = L.bills.first(where: { $0.id == id }), b.day != d {
            store.setBillDay(id, day: d)
        }
        store.removeHouseholdFields(["parentsBill", "parentsFrom", "parentsCat", "parentsDayTo", "parentsBillDay"])
    }

    /// The categories that can be their rent (not pocket money or Subscriptions).
    static func cats(_ L: Ledger) -> [BudgetRow] {
        L.rows.filter { $0.group != .personal && RentJar.canBeParentsCat($0.id) }
    }

    /// The bills that can be their rent (not subscriptions, not a loan's).
    static func bills(_ L: Ledger) -> [Bill] {
        L.bills.filter { !$0.sub && $0.debtId == nil }
    }
}

// MARK: - A month calendar

/// A month (S…S), the days of a window lit (adjacent days in a week join), today ringed.
struct MacBKMonth: View {
    /// "yyyy-MM"
    var ym: String
    var from: Int
    var to: Int
    var todayIso: String
    var compact = false

    var body: some View {
        let days: Int = DateKit.daysIn(ym)
        let lead: Int = DateKit.cal.component(.weekday, from: DateKit.date(ym + "-01")) - 1
        let cells: [Int] = Array(repeating: 0, count: lead) + Array(1...max(1, days))
        let rows: Int = (cells.count + 6) / 7
        let h: CGFloat = compact ? 30 : 35
        VStack(spacing: compact ? 2 : 4) {
            HStack(spacing: 0) {
                ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).font(.geist(11, .medium)).foregroundStyle(Tok.sub).frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 4)
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        let i = r * 7 + c
                        let d: Int = i < cells.count ? cells[i] : 0
                        cell(d, col: c, height: h)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func lit(_ d: Int) -> Bool { d >= from && d <= to && d >= 1 }

    @ViewBuilder private func cell(_ d: Int, col: Int, height: CGFloat) -> some View {
        if d == 0 {
            Color.clear.frame(maxWidth: .infinity).frame(height: height)
        } else {
            let on: Bool = lit(d)
            let joinL: Bool = on && col > 0 && lit(d - 1)
            let joinR: Bool = on && col < 6 && lit(d + 1) && d + 1 <= DateKit.daysIn(ym)
            let r: CGFloat = height / 2
            let today: Bool = todayIso == ym + "-" + DateKit.pad(d)
            Text("\(d)").font(.geist(13, on ? .semibold : .regular))
                .foregroundStyle(on ? MacBKInk.ink : Tok.text)
                .frame(maxWidth: .infinity).frame(height: height)
                .background {
                    if on {
                        UnevenRoundedRectangle(topLeadingRadius: joinL ? 0 : r, bottomLeadingRadius: joinL ? 0 : r,
                                               bottomTrailingRadius: joinR ? 0 : r, topTrailingRadius: joinR ? 0 : r,
                                               style: .continuous)
                            .fill(MacBKInk.okGradient)
                            .padding(.leading, joinL ? 0 : 4).padding(.trailing, joinR ? 1 : 4)
                    } else if today {
                        Circle().strokeBorder(Tok.cap, lineWidth: 1.5).frame(width: height, height: height)
                    }
                }
        }
    }
}

// MARK: - Window size

/// Hands its content whether the window is near its smallest (`macNarrow`, read inside
/// `MacScreen`), for the boards' Small layout.
struct MacBKNarrow<Content: View>: View {
    @ViewBuilder var content: (Bool) -> Content
    @Environment(\.macNarrow) private var narrow
    var body: some View { content(narrow) }
}

/// A column that sits still when it fits (centred, or at the top) and scrolls on its own when
/// it doesn't (a short window, a long list).
struct MacBKFitScroll<Content: View>: View {
    var alignment: Alignment = .center
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            ScrollView(.vertical) {
                content().padding(.bottom, 4)
            }
            .scrollIndicators(.automatic)
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Where a bubble sits on Budget's bills line.
struct MacBKPlaced: Identifiable {
    let id: String
    let x: CGFloat
    let size: CGFloat
    /// Its date shows under it (there's room).
    let label: Bool
}

/// A thin bar (8pt): the faint track, filled lime to cyan (warm when behind) to `level`.
struct MacBKBar: View {
    var level: Double
    var warm = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(MacBKInk.faint).overlay(Capsule().strokeBorder(MacBKInk.line, lineWidth: 1))
                Capsule().fill(warm ? MacBKInk.warnGradient : MacBKInk.okGradient)
                    .frame(width: max(0, g.size.width * CGFloat(Money.pct(level))))
            }
        }
        .frame(height: 8)
        .animation(reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: level)
        .accessibilityHidden(true)
    }
}

/// Makes a view draggable with a text payload, or leaves it as it is (nil).
struct MacBKDrag: ViewModifier {
    var payload: String?
    func body(content: Content) -> some View {
        if let p = payload {
            content.draggable(p)
        } else {
            content
        }
    }
}
