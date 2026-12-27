import SwiftUI
import Observation

// Month in a jar (Month27*): card 2 (Best jar) and card 3 (One thing to try), their open Duo
// right panes, "Try it", and the per-phone "opened" mark Today's card uses. The page shell,
// card 1 (Where it went), card 4 (Your shelf), MonthJarInk and MonthJarMini are in
// MonthJarScreens.swift.
//
// Best jar (Month27UpBest / DuoBest / FoldBest): golden rays turning slowly behind (still with
// Reduce Motion), the podium: the winner in the middle on the tallest block with the crown and a
// golden glow, 2nd on the left, 3rd on the right (empty places stay empty so the winner stays in
// the middle). Each is a small jar filled to what's left of its limit, the part it stayed under
// its usual lit gold; the block says "340 stayed" (or "left" with no history). The blocks rise
// once when the card shows (not with Reduce Motion). A live month before day 8 has no winner
// yet: the jars as they are and "Who will it be?" (Month27DuoEarly). No winner at all: a calm
// line instead.
//
// One thing to try (Month27UpTry / DuoTry / FoldTry; live: Month27UpNow card 3): the times as
// tokens, the ones that fit lit, the rest dim, the first dim one dashed with what it cost; 5 → 4
// and "One less, and it fits"; folded and upright also the jar before and after. A live month:
// the idea's tokens, used ones lit with ✓, "1 of 4", "3 left, 20 days to go".
// Not on the boards: tokens shrink (and go 4 or 6 across) when there are many, and are left out
// past 24 (the numbers alone say it); a live idea used more times than it aimed for shows the
// extra tokens ringed red.

// MARK: Look

/// The Month27 boards' colours these cards use that have no shared token (Night, Paper).
enum MonthJarCardInk {
    /// --zg: a small jar's glass edge.
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// --zm: soft text under the numbers.
    static let soft = Color.dyn(0xA3ACA8, 0x56605B)
    /// --zl / --zw: the empty bar and a to-do token's fill.
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    /// --zy: the winner's mark. --zr: over.
    static let gold = Color.dyn(0xF3D98B, 0x7A5200)
    static let over = Color.dyn(0xF5A0A4, 0xA92F39)
    /// The jar's glass: 100° white .12 → .03 → .08; Paper white .7.
    static let glassA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.12, paper: 0.7)
    static let glassB = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    static let glassC = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 0.7)
    /// A dashed token's edge and the "On the jar" circles: #F3C86B, Paper #A66A00.
    static let token = Color.dyn(0xF3C86B, 0xA66A00)
    /// The blocks' ink (both looks).
    static let ink = Color(hex: 0x14231C)
    static let rayGold = Color(hex: 0xF3D25E)
    /// What's left in a jar: #DDF7A6 → #A9EDC4 → #7FD9EA.
    static let liquid = LinearGradient(stops: [Gradient.Stop(color: Color(hex: 0xDDF7A6), location: 0),
                                               Gradient.Stop(color: Color(hex: 0xA9EDC4), location: 0.45),
                                               Gradient.Stop(color: Color(hex: 0x7FD9EA), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
    /// The part it stayed under its usual: #FFF6C2 → #F3D25E.
    static let stay = LinearGradient(colors: [Color(hex: 0xFFF6C2), Color(hex: 0xF3D25E)], startPoint: .top, endPoint: .bottom)
    /// ".zok": #D8F59A → #8FE3F0, ink #08110D.
    static let ok = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .leading, endPoint: .trailing)
    static let okInk = Color(hex: 0x08110D)
}

/// Sizes for each posture (Duo, Fold, Up boards).
private struct MJSizes {
    /// The winner's jar and the others' (before they fit the width).
    let p1: CGFloat
    let p2: CGFloat
    /// The jars while the race waits.
    let wait: CGFloat
    /// A token.
    let token: CGFloat
    /// The before/after jars.
    let baW: CGFloat
    let baH: CGFloat
    let tokenGapY: CGFloat

    static let duo = MJSizes(p1: 186, p2: 138, wait: 148, token: 112, baW: 104, baH: 124, tokenGapY: 16)
    static let fold = MJSizes(p1: 168, p2: 124, wait: 136, token: 88, baW: 86, baH: 92, tokenGapY: 10)
    static let up = MJSizes(p1: 220, p2: 162, wait: 148, token: 116, baW: 104, baH: 98, tokenGapY: 16)

    static func pick(compact: Bool, wide: Bool) -> MJSizes { compact ? .fold : (wide ? .duo : .up) }
}

private func mjClamp(_ x: Double) -> Double { max(0, min(1, x.isFinite ? x : 0)) }

/// What's left of a jar's limit, 0…1.
private func mjLeft(_ s: MonthJarStat) -> Double {
    let limit: Double = max(s.limit, 0.01)
    return mjClamp(max(0, s.left) / limit)
}

private func mjTimes(_ n: Int) -> String { n == 1 ? "1 time" : "\(n) times" }

// MARK: A small jar (".jv")

/// The boards' small jar: an 11pt neck 14 in from the sides, the glass body (22 / 32 corners,
/// 2pt edge), what's left of its limit as liquid from the bottom, an optional gold band above
/// it, and the jar's emoji near the bottom.
private struct MJGlass: View {
    enum Rim { case plain, over, gold }
    var level: Double
    var stay: Double = 0
    var emoji: String
    var emojiSize: CGFloat = 30
    var emojiBottom: CGFloat = 14
    var edge: Rim = .plain
    /// The gold band falls in once (the podium).
    var animate: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown = false

    var body: some View {
        GeometryReader { g in
            let neck: CGFloat = 11
            let bodyH: CGFloat = max(0, g.size.height - 9)
            let top: CGFloat = min(22, g.size.width * 0.22)
            let bottom: CGFloat = min(32, g.size.width * 0.3)
            let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                               bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
            let lo: CGFloat = bodyH * CGFloat(mjClamp(level))
            let st: CGFloat = bodyH * CGFloat(mjClamp(stay))
            let bandOn: Bool = shown || !animate || reduce
            ZStack(alignment: .top) {
                ZStack(alignment: .bottom) {
                    shape.fill(LinearGradient(stops: [Gradient.Stop(color: MonthJarCardInk.glassA, location: 0),
                                                      Gradient.Stop(color: MonthJarCardInk.glassB, location: 0.45),
                                                      Gradient.Stop(color: MonthJarCardInk.glassC, location: 1)],
                                              startPoint: .leading, endPoint: .trailing))
                    VStack(spacing: 0) {
                        Rectangle().fill(MonthJarCardInk.stay)
                            .frame(height: st)
                            .opacity(bandOn ? 1 : 0)
                            .offset(y: bandOn ? 0 : -st * 0.6)
                        Rectangle().fill(MonthJarCardInk.liquid)
                            .frame(height: lo)
                    }
                    Text(emoji).font(.system(size: emojiSize))
                        .padding(.bottom, emojiBottom)
                }
                .frame(width: g.size.width, height: bodyH)
                .clipShape(shape)
                .overlay { shape.stroke(edgeColor, lineWidth: 2) }
                .shadow(color: glowColor, radius: glowRadius)
                .padding(.top, 9)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                    .overlay { RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(MonthJarCardInk.edge, lineWidth: 1.5) }
                    .frame(height: neck)
                    .padding(.horizontal, min(14, g.size.width * 0.14))
            }
        }
        .accessibilityHidden(true)
        .onAppear {
            guard animate, !shown else { return }
            if reduce { shown = true } else {
                withAnimation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 1.2).delay(0.3)) { shown = true }
            }
        }
    }

    private var edgeColor: Color {
        switch edge {
        case .plain: return MonthJarCardInk.edge
        case .over: return Color(hex: 0xF5A0A4)
        case .gold: return Color(hex: 0xF3D98B)
        }
    }

    private var glowColor: Color {
        switch edge {
        case .plain: return .clear
        case .over: return Color(hex: 0xF5A0A4, opacity: 0.4)
        case .gold: return Color(hex: 0xF3D98B, opacity: 0.45)
        }
    }

    private var glowRadius: CGFloat {
        switch edge {
        case .plain: return 0
        case .over: return 12
        case .gold: return 22
        }
    }
}

// MARK: Rays, crown, arrow

/// Twelve thin rays from the middle (the board's 400 box: each 12° wide, 30° apart).
private struct MJRayShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r: CGFloat = min(rect.width, rect.height) / 2
        let half: Double = 6.0 * Double.pi / 180
        for k in 0..<12 {
            let a: Double = Double(k) * Double.pi / 6
            let x1: CGFloat = c.x + r * CGFloat(cos(a - half))
            let y1: CGFloat = c.y + r * CGFloat(sin(a - half))
            let x2: CGFloat = c.x + r * CGFloat(cos(a + half))
            let y2: CGFloat = c.y + r * CGFloat(sin(a + half))
            p.move(to: c)
            p.addLine(to: CGPoint(x: x1, y: y1))
            p.addLine(to: CGPoint(x: x2, y: y2))
            p.closeSubpath()
        }
        return p
    }
}

/// ".rays": 130% of the card's width, its top 6% above the card, gold fading out from the
/// middle; one turn a minute. Reduce Motion: still.
private struct MJRays: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var spin = false

    var body: some View {
        GeometryReader { g in
            let side: CGFloat = g.size.width * 1.3
            let gold = MonthJarCardInk.rayGold
            MJRayShape()
                .fill(RadialGradient(colors: [gold.opacity(0.5), gold.opacity(0)], center: .center,
                                     startRadius: 0, endRadius: side / 2))
                .frame(width: side, height: side)
                .rotationEffect(.degrees(spin && !reduce ? 360 : 0))
                .position(x: g.size.width / 2, y: side / 2 - g.size.height * 0.06)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduce, !spin else { return }
            withAnimation(.linear(duration: 60).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

/// The crown (66 × 46): gold with a light edge and three stones.
private struct MJCrownShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx: CGFloat = rect.width / 66
        let sy: CGFloat = rect.height / 46
        let pts: [CGPoint] = [CGPoint(x: 6, y: 40), CGPoint(x: 2, y: 12), CGPoint(x: 19, y: 24), CGPoint(x: 33, y: 3),
                              CGPoint(x: 47, y: 24), CGPoint(x: 64, y: 12), CGPoint(x: 60, y: 40)]
        var p = Path()
        for (i, q) in pts.enumerated() {
            let pt = CGPoint(x: rect.minX + q.x * sx, y: rect.minY + q.y * sy)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

private struct MJCrown: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var up = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            MJCrownShape().fill(Color(hex: 0xF3D25E))
            MJCrownShape().stroke(Color(hex: 0xFFF6C2), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            Circle().fill(Color(hex: 0xEE7F8E)).frame(width: 9, height: 9).offset(x: 33 - 4.5, y: 30 - 4.5)
            Circle().fill(Color(hex: 0x8FE3F0)).frame(width: 7, height: 7).offset(x: 17 - 3.5, y: 32 - 3.5)
            Circle().fill(Color(hex: 0xB897F5)).frame(width: 7, height: 7).offset(x: 49 - 3.5, y: 32 - 3.5)
        }
        .frame(width: 66, height: 46)
        .offset(y: up && !reduce ? -6 : 0)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduce, !up else { return }
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { up = true }
        }
    }
}

/// The arrow in "5 → 4" and between the before/after jars (the board's 40 × 24 path).
private struct MJArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let sx: CGFloat = rect.width / 40
        let sy: CGFloat = rect.height / 24
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 3 * sx, y: rect.minY + 12 * sy))
        p.addLine(to: CGPoint(x: rect.minX + 35 * sx, y: rect.minY + 12 * sy))
        p.move(to: CGPoint(x: rect.minX + 26 * sx, y: rect.minY + 3 * sy))
        p.addLine(to: CGPoint(x: rect.minX + 35 * sx, y: rect.minY + 12 * sy))
        p.addLine(to: CGPoint(x: rect.minX + 26 * sx, y: rect.minY + 21 * sy))
        return p
    }
}

/// ".zok": "▼ 30%".
private struct MJOkPill: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(13, .semibold)).foregroundStyle(MonthJarCardInk.okInk)
            .lineLimit(1)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(MonthJarCardInk.ok))
    }
}

// MARK: Card 2: Best jar

/// Card 2's main area (rays and the podium; the wait before day 8; or no winner). `compact`:
/// folded.
struct MonthJarBestCard: View {
    var jar: MonthJar
    var compact: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var risen = false

    init(jar: MonthJar, compact: Bool) {
        self.jar = jar
        self.compact = compact
    }

    private var sizes: MJSizes { MJSizes.pick(compact: compact, wide: router.isWide && !halfPane) }
    private var money: Money { Money(currency: store.household?.currency ?? "AED") }

    var body: some View {
        if jar.bestWaits {
            waiting
        } else if let b = jar.best, !b.podium.isEmpty {
            podium(b)
        } else {
            noWinner
        }
    }

    // The podium

    /// Folded and upright the podium shrinks to the height it's given (one card per screen, no
    /// scrolling): jars, blocks and the crown scale together. The open Duo keeps its sizes.
    private func podium(_ b: MonthJarBest) -> some View {
        let z = sizes
        let m = money
        let wide: Bool = router.isWide && !halfPane
        let tallest: CGFloat = 50 + z.p1 + 10 + 128
        return GeometryReader { g in
            let w: CGFloat = g.size.width
            let col: CGFloat = max(0, (w - 16) / 3.22)
            let mid: CGFloat = col * 1.22
            // The winner's column at full size: crown 50, its jar, 10, the 128pt block.
            let winH: CGFloat = min(z.p1, mid * 0.92 * 1.3)
            let natural: CGFloat = 50 + winH + 10 + 128
            let k: CGFloat = wide ? 1 : max(0.4, min(1, g.size.height / natural))
            ZStack(alignment: .bottom) {
                MJRays()
                    .mask {
                        Rectangle().padding(.horizontal, -24).padding(.top, -g.size.height * 0.12)
                    }
                HStack(alignment: .bottom, spacing: 8) {
                    slot(b, place: 2, width: col, z, m, k)
                    slot(b, place: 1, width: mid, z, m, k)
                    slot(b, place: 3, width: col, z, m, k)
                }
                .frame(width: w)
            }
            .frame(width: w, height: g.size.height, alignment: .bottom)
        }
        .frame(minHeight: wide ? tallest : 0)
        .accessibilityElement(children: .contain)
        .onAppear {
            guard !risen else { return }
            if reduce { risen = true } else {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9)) { risen = true }
            }
        }
    }

    @ViewBuilder
    private func slot(_ b: MonthJarBest, place: Int, width: CGFloat, _ z: MJSizes, _ m: Money, _ k: CGFloat) -> some View {
        if let p = b.podium.first(where: { $0.place == place }) {
            column(p, byUsual: b.byUsual, width: width, z, m, k)
                .frame(width: width)
        } else {
            Color.clear.frame(width: width, height: 1)
        }
    }

    /// One place: the crown (the winner), the jar, the block with the gap; `k` shrinks it all
    /// to fit the height (1 on the open Duo).
    private func column(_ p: MonthJarPick, byUsual: Bool, width: CGFloat, _ z: MJSizes, _ m: Money, _ k: CGFloat) -> some View {
        let win: Bool = p.place == 1
        let s: MonthJarStat = p.stat
        let limit: Double = max(s.limit, 0.01)
        let left: Double = max(0, s.left)
        // The board's pj(): the liquid is what's left less what it stayed under its usual, which
        // sits above it in gold (with no history, all of what's left is liquid).
        let base: Double = byUsual ? max(0, left - p.gap) : left
        let lo: Double = base / limit
        let st: Double = (left - base) / limit
        let jarW: CGFloat = win ? width * 0.92 : min(width, 118)
        let fullH: CGFloat = win ? min(z.p1, jarW * 1.3) : min(z.p2, jarW * 1.37)
        let jarH: CGFloat = fullH * k
        let fullBlk: CGFloat = p.place == 1 ? 128 : (p.place == 2 ? 92 : 70)
        let blkH: CGFloat = fullBlk * k
        let emoji: CGFloat = (win ? 42 : 30) * max(0.6, k)
        let word: String = byUsual ? "stayed" : "left"
        let aria: String = "Number \(p.place), \(s.name), \(m.f(p.gap))" + (byUsual ? " less than usual" : " left")
        return VStack(spacing: 0) {
            if win {
                MJCrown()
                    .scaleEffect(k)
                    .frame(width: 66 * k, height: 46 * k)
                    .padding(.bottom, 4 * k)
            }
            MJGlass(level: lo, stay: st, emoji: s.emoji, emojiSize: emoji, emojiBottom: (win ? 16 : 14) * k,
                    edge: win ? .gold : .plain, animate: true)
                .frame(width: jarW, height: jarH)
            block(place: p.place, amount: m.num(p.gap), word: word, k: k)
                .frame(height: risen ? blkH : blkH * 0.1, alignment: .top)
                .clipped()
                .padding(.top, 10 * k)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilitySortPriority(Double(4 - p.place))
    }

    /// ".blk": 18pt top corners, the gap (36 / 24pt) and the word (12pt).
    private func block(place: Int, amount: String, word: String, k: CGFloat) -> some View {
        let win: Bool = place == 1
        let colors: [Color] = place == 1 ? [Color(hex: 0xFFF0B4), Color(hex: 0xEBC04E)]
            : (place == 2 ? [Color(hex: 0xF4FAF7), Color(hex: 0xB9CBC4)] : [Color(hex: 0xFBE0CC), Color(hex: 0xD9A27C)])
        let size: CGFloat = (win ? 36 : 24) * max(0.6, k)
        return VStack(spacing: 5 * k) {
            Text(amount).font(.geist(size, .semibold)).tracking(em: -0.02, size: size)
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(word).font(.geist(12, .medium)).opacity(0.75)
        }
        .foregroundStyle(MonthJarCardInk.ink)
        .padding(.top, 14 * k).padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                                   topTrailingRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
        }
    }

    // Before day 8

    /// Month27DuoEarly's card 2: the jars as they are, 3 across, "Who will it be?" and "The race
    /// starts on day 8".
    /// The jars shrink to leave room for the words in the height given (never past the
    /// board's size, so the open Duo is unchanged).
    private var waiting: some View {
        let z = sizes
        let m = money
        let shown: [MonthJarStat] = Array(jar.jars.prefix(6))
        let rows: Int = (shown.count + 2) / 3
        return GeometryReader { g in
            // Words: 26 + "Who will it be?" (~37) + 8 + the line (~20) + 26; the grid's 14 on top.
            let words: CGFloat = 26 + 37 + 8 + 20 + 26 + 14
            let gaps: CGFloat = CGFloat(max(0, rows - 1)) * 22
            let room: CGFloat = (g.size.height - words - gaps) / CGFloat(max(1, rows))
            let jarH: CGFloat = max(56, min(z.wait, room))
            waitingBody(shown, jarH: jarH, m)
                .frame(width: g.size.width, height: g.size.height, alignment: .top)
        }
    }

    private func waitingBody(_ shown: [MonthJarStat], jarH: CGFloat, _ m: Money) -> some View {
        VStack(spacing: 0) {
            if !shown.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 3), spacing: 22) {
                    ForEach(shown) { s in
                        MJGlass(level: mjLeft(s), emoji: s.emoji, emojiSize: jarH < 100 ? 24 : 30)
                            .frame(maxWidth: 118)
                            .frame(height: jarH)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(s.name + ", " + (s.inside ? m.f(s.left) + " left" : m.f(s.over) + " over"))
                    }
                }
                .padding(.horizontal, 8).padding(.top, 14)
            }
            VStack(spacing: 8) {
                Text("Who will it be?").font(.geist(32, .semibold)).tracking(em: -0.03, size: 32)
                    .foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                Text("The race starts on day \(MonthJarBuilder.raceDay)").font(.geist(15)).foregroundStyle(MonthJarCardInk.soft)
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 26)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }

    // No winner

    private var noWinner: some View {
        let history: Bool = jar.jars.contains { $0.usual != nil }
        let title: String = jar.jars.isEmpty ? "No jars to race yet" : "No winner this time"
        let line: String
        if jar.jars.isEmpty {
            line = "Give a jar a limit in Budget and it joins the race"
        } else {
            line = history ? "No jar stayed under its usual this time" : "No jar had money left this time"
        }
        return VStack(spacing: 10) {
            Spacer(minLength: 0)
            Text("🫙").font(.system(size: 44)).accessibilityHidden(true)
            Text(title).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            Text(line).font(.geist(15)).foregroundStyle(MonthJarCardInk.soft)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 220)
        .padding(.horizontal, 12)
    }
}

// MARK: Card 2, open Duo right pane

/// The open Duo's right pane for card 2: the winner (month vs its usual, or its limit) and all
/// the jars.
struct MonthJarBestSide: View {
    var jar: MonthJar
    @Environment(HouseholdStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var grown = false

    init(jar: MonthJar) { self.jar = jar }

    private var money: Money { Money(currency: store.household?.currency ?? "AED") }
    private var winner: MonthJarPick? { jar.bestWaits ? nil : jar.best?.winner }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let b = jar.best, let w = winner {
                winnerCard(w, byUsual: b.byUsual)
            }
            if !jar.jars.isEmpty {
                allJars
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard !grown else { return }
            if reduce { grown = true } else { withAnimation(Motion.grow) { grown = true } }
        }
    }

    /// The emoji (38), the name (19/600), "▼ 30%"; two bars: this month and the usual (or limit).
    private func winnerCard(_ w: MonthJarPick, byUsual: Bool) -> some View {
        let m = money
        let s: MonthJarStat = w.stat
        let ref: Double = byUsual ? (s.usual ?? s.limit) : s.limit
        let top: Double = max(ref, s.spent, 1)
        let pct: Int = Int(((ref - s.spent) * 100 / max(ref, 1)).rounded())
        let w1: CGFloat = CGFloat(s.spent / top) * 210
        let w2: CGFloat = CGFloat(ref / top) * 210
        let monthLabel: String = jar.live ? jar.name + " so far" : jar.name
        let refLabel: String = byUsual ? "Usual" : "Its limit"
        let aria: String = "Best jar, \(s.name): \(m.f(s.spent)) in \(monthLabel), \(refLabel.lowercased()) \(m.f(ref)), \(pct)% less"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(s.emoji).font(.system(size: 38))
                Text(s.name).font(.geist(19, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MJOkPill(text: "▼ \(max(0, pct))%")
            }
            VStack(alignment: .leading, spacing: 10) {
                bar(width: w1, fill: AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFF0B4), Color(hex: 0xEBC04E)],
                                                                  startPoint: .leading, endPoint: .trailing)),
                    amount: m.num(s.spent), label: monthLabel)
                bar(width: w2, fill: AnyShapeStyle(MonthJarCardInk.line), amount: m.num(ref), label: refLabel)
            }
            .padding(.top, 16)
        }
        .glassCard(padding: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    /// ".vs" row: the 38pt bar (12pt corners) and the amount (15/600) over its label (12, soft).
    private func bar(width: CGFloat, fill: AnyShapeStyle, amount: String, label: String) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill)
                .frame(width: grown ? max(12, width) : 12, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(amount).font(.geist(15, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                Text(label).font(.geist(12)).foregroundStyle(MonthJarCardInk.soft)
            }
            .lineLimit(1)
        }
    }

    /// Up to 6 jars (the most spent first, the winner always among them), each with what's left
    /// and ✓ / ⚠️ / 👑; "5 of 6 inside" counts every jar.
    private var allJars: some View {
        let m = money
        let win: String? = winner?.stat.cat
        var shown: [MonthJarStat] = Array(jar.jars.prefix(6))
        if let wc = win, !shown.contains(where: { $0.cat == wc }), let ws = jar.jars.first(where: { $0.cat == wc }) {
            shown = Array(shown.prefix(5)) + [ws]
        }
        let cells: [MonthJarStat] = shown
        let inside: Int = jar.jars.filter { $0.inside }.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Cap("All the jars")
                Spacer(minLength: 8)
                Text("\(inside) of \(jar.jars.count) inside").font(.geist(13)).foregroundStyle(MonthJarCardInk.soft)
            }
            HStack(alignment: .top, spacing: 8) {
                ForEach(cells) { s in
                    cell(s, best: s.cat == win, money: m)
                }
                ForEach(0..<max(0, 6 - cells.count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
            .padding(.top, 14)
        }
        .glassCard(padding: 18)
    }

    private func cell(_ s: MonthJarStat, best: Bool, money m: Money) -> some View {
        let over: Bool = !s.inside
        let shape = UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 15, bottomTrailingRadius: 15,
                                           topTrailingRadius: 10, style: .continuous)
        let edge: Color = over ? MonthJarCardInk.over : (best ? Color(hex: 0xF3D25E) : MonthJarCardInk.edge)
        let mark: String = over ? "⚠️" : (best ? "👑" : "✓")
        let markColor: Color = over ? MonthJarCardInk.over : (best ? MonthJarCardInk.gold : Tok.text)
        let left: CGFloat = CGFloat(mjLeft(s))
        let aria: String = s.name + (over ? ", \(m.f(s.over)) over" : ", \(m.f(s.left)) left") + (best ? ", best jar" : "")
        return VStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .bottom) {
                    Rectangle()
                        .fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom))
                        .frame(height: g.size.height * left)
                    Text(s.emoji).font(.system(size: 18))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .clipShape(shape)
                .overlay { shape.stroke(edge, lineWidth: 1.5) }
                .shadow(color: best ? Color(hex: 0xF3D25E, opacity: 0.5) : .clear, radius: 7)
            }
            .frame(maxWidth: 44)
            .frame(height: 56)
            Text(mark).font(.geist(13, .semibold)).foregroundStyle(markColor)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }
}

// MARK: Tokens

private struct MJToken: Identifiable {
    enum Kind { case lit, off, todo, extra }
    let id: Int
    let kind: Kind
    let tag: String?
}

/// The tokens: `perRow` across (each row centred), as big as `maxSize` while they fit the width.
private struct MJTokenFlow: Layout {
    var perRow: Int
    var maxSize: CGFloat
    var gapX: CGFloat
    var gapY: CGFloat

    private func side(_ width: CGFloat) -> CGFloat {
        let per: CGFloat = CGFloat(max(1, perRow))
        let room: CGFloat = (width - gapX * (per - 1)) / per
        return max(24, min(maxSize, room))
    }

    private func ideal() -> CGFloat {
        let per: CGFloat = CGFloat(max(1, perRow))
        return maxSize * per + gapX * (per - 1)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let per: Int = max(1, perRow)
        let want: CGFloat = ideal()
        let offered: CGFloat = proposal.width ?? want
        let w: CGFloat = min(offered.isFinite ? offered : want, want)
        let s: CGFloat = side(w)
        let rows: Int = (subviews.count + per - 1) / per
        let gaps: CGFloat = CGFloat(max(0, rows - 1)) * gapY
        return CGSize(width: w, height: CGFloat(rows) * s + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let per: Int = max(1, perRow)
        let s: CGFloat = side(bounds.width)
        let n: Int = subviews.count
        for (i, v) in subviews.enumerated() {
            let row: Int = i / per
            let col: Int = i % per
            let inRow: Int = min(per, n - row * per)
            let rowW: CGFloat = CGFloat(inRow) * s + CGFloat(max(0, inRow - 1)) * gapX
            let x: CGFloat = bounds.midX - rowW / 2 + CGFloat(col) * (s + gapX)
            let y: CGFloat = bounds.minY + CGFloat(row) * (s + gapY)
            v.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: s, height: s))
        }
    }
}

/// How many across and how big, by how many tokens (nil: too many to draw).
private func mjTokenLayout(_ n: Int) -> (perRow: Int, scale: CGFloat)? {
    switch n {
    case ...0: return nil
    case 1...3: return (n, 1)
    case 4: return (2, 1)
    case 5...6: return (3, 1)
    case 7...9: return (3, 0.78)
    case 10...16: return (4, 0.62)
    case 17...24: return (6, 0.44)
    default: return nil
    }
}

/// ".tk": a round token (lit gold, dashed and dim, or a soft to-do) with the jar's emoji and an
/// optional tag at its lower right ("+172", "✓").
private struct MJTokenView: View {
    var token: MJToken
    var emoji: String
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var float = false

    var body: some View {
        GeometryReader { g in
            let s: CGFloat = min(g.size.width, g.size.height)
            let k: CGFloat = max(0.6, s / 112)
            ZStack {
                face(s)
                Text(emoji).font(.system(size: s * 0.446))
                    .opacity(token.kind == .off ? 0.42 : (token.kind == .todo ? 0.5 : 1))
            }
            .frame(width: s, height: s)
            .overlay(alignment: .bottomTrailing) {
                if let tag = token.tag {
                    Text(tag).font(.geist(15 * k, .semibold)).foregroundStyle(Color(hex: 0xFFE9A8))
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 12 * k).frame(height: 34 * k)
                        .background(Capsule().fill(Color(hex: 0x08110D)))
                        .overlay { Capsule().strokeBorder(Color(hex: 0xF3C86B), lineWidth: 2) }
                        .offset(x: 6 * k)
                }
            }
            .offset(y: token.kind == .off && !reduce ? (float ? -3 : 3) : 0)
        }
        .onAppear {
            guard token.kind == .off, !reduce, !float else { return }
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { float = true }
        }
    }

    @ViewBuilder private func face(_ s: CGFloat) -> some View {
        switch token.kind {
        case .lit, .extra:
            Circle()
                .fill(RadialGradient(stops: [Gradient.Stop(color: Color(hex: 0xFFF6DC), location: 0),
                                             Gradient.Stop(color: Color(hex: 0xF8D995), location: 0.45),
                                             Gradient.Stop(color: Color(hex: 0xEDB45C), location: 0.76),
                                             Gradient.Stop(color: Color(hex: 0xC98534), location: 1)],
                                     center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0, endRadius: s * 0.9))
                .overlay {
                    Circle().fill(RadialGradient(colors: [Color.white, Color.white.opacity(0)],
                                                 center: UnitPoint(x: 0.32, y: 0.24), startRadius: 0, endRadius: s * 0.29))
                }
                .overlay {
                    if token.kind == .extra { Circle().strokeBorder(Tok.hot, lineWidth: 3) }
                }
                .shadow(color: Color(hex: 0xF0B45A, opacity: 0.55), radius: 10, y: 10)
        case .off:
            Circle()
                .strokeBorder(MonthJarCardInk.token, style: StrokeStyle(lineWidth: 3, dash: [7, 5]))
                .shadow(color: Color(hex: 0xF3C86B, opacity: 0.35), radius: 17)
        case .todo:
            Circle().fill(MonthJarCardInk.wash)
                .overlay { Circle().strokeBorder(MonthJarCardInk.edge, lineWidth: 2) }
        }
    }
}

/// The tokens' sizes for a width: how many across, each token's side, the gaps and the height.
private struct MJTokenPlan {
    let perRow: Int
    let side: CGFloat
    let gapX: CGFloat
    let gapY: CGFloat
    let rows: Int

    var height: CGFloat { CGFloat(rows) * side + CGFloat(max(0, rows - 1)) * gapY }

    /// At full size (nil: no tokens, or too many to draw).
    static func make(count: Int, base: CGFloat, gapY: CGFloat, width: CGFloat) -> MJTokenPlan? {
        guard let l = mjTokenLayout(count) else { return nil }
        let k: CGFloat = l.scale
        let gx: CGFloat = 14 * max(0.6, k)
        let gy: CGFloat = gapY * max(0.6, k)
        let per: CGFloat = CGFloat(l.perRow)
        let room: CGFloat = (width - gx * (per - 1)) / per
        let side: CGFloat = max(24, min(base * k, room))
        let rows: Int = (count + l.perRow - 1) / l.perRow
        return MJTokenPlan(perRow: l.perRow, side: side, gapX: gx, gapY: gy, rows: rows)
    }

    /// Shrunk by `f` (to fit a height).
    func scaled(_ f: CGFloat) -> MJTokenPlan {
        MJTokenPlan(perRow: perRow, side: max(24, side * f), gapX: gapX * f, gapY: gapY * f, rows: rows)
    }
}

private struct MJTokens: View {
    var tokens: [MJToken]
    var emoji: String
    var plan: MJTokenPlan

    var body: some View {
        MJTokenFlow(perRow: plan.perRow, maxSize: plan.side, gapX: plan.gapX, gapY: plan.gapY) {
            ForEach(tokens) { t in MJTokenView(token: t, emoji: emoji) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The before/after jars (".ba"): the jar as it ended ("⚠️ 60 over"), the arrow, and as it
/// would have with the fewer times ("112 left").
private struct MJBeforeAfter: View {
    var pick: MonthJarTry
    var width: CGFloat
    var height: CGFloat
    var money: Money

    var body: some View {
        let s: MonthJarStat = pick.stat
        let limit: Double = max(s.limit, 0.01)
        let before: Double = s.spent
        let after: Double = pick.after
        let afterLeft: Double = s.limit - after
        let wasOver: Bool = before > s.limit + 0.005
        let afterOver: Bool = afterLeft < -0.005
        let beforeNum: String = wasOver ? money.num(before - s.limit) : money.num(s.limit - before)
        let afterNum: String = afterOver ? money.num(-afterLeft) : money.num(afterLeft)
        let beforeText: String = wasOver ? "⚠️ " + beforeNum + " over" : beforeNum + " left"
        let afterText: String = afterOver ? "⚠️ " + afterNum + " over" : afterNum + " left"
        let beforeAria: String = wasOver ? money.f(before - s.limit) + " over" : money.f(s.limit - before) + " left"
        let afterAria: String = afterOver ? money.f(-afterLeft) + " over" : money.f(afterLeft) + " left"
        let aria: String = s.name + " jar: it ended " + beforeAria + "; with " + mjTimes(pick.fewer) + " less, " + afterAria
        let beforeLevel: Double = (s.limit - before) / limit
        let afterLevel: Double = afterLeft / limit
        return HStack(alignment: .top, spacing: 18) {
            side(level: beforeLevel, over: wasOver, text: beforeText, emoji: s.emoji)
            MJArrow().stroke(MonthJarCardInk.soft, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                .frame(width: 40, height: 24)
                .padding(.top, height / 2 - 12)
            side(level: afterLevel, over: afterOver, text: afterText, emoji: s.emoji)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    private func side(level: Double, over: Bool, text: String, emoji: String) -> some View {
        VStack(spacing: 0) {
            MJGlass(level: over ? 0 : level, emoji: emoji, emojiSize: min(30, height * 0.3),
                    emojiBottom: min(14, height * 0.12), edge: over ? .over : .plain)
                .frame(width: width, height: height)
            Text(text).font(.geist(17, .semibold)).foregroundStyle(over ? MonthJarCardInk.over : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 9).padding(.bottom, 8)
        }
        .frame(minWidth: width)
    }
}

// MARK: Card 3: One thing to try

/// Card 3's main area: the finished month's try (the tokens, 5 → 4, and on folded/upright the
/// jar before and after), or the live month's idea (its tokens, "1 of 4"). `compact`: folded.
struct MonthJarTryCard: View {
    var jar: MonthJar
    var compact: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane

    init(jar: MonthJar, compact: Bool) {
        self.jar = jar
        self.compact = compact
    }

    private var wide: Bool { router.isWide && !halfPane }
    private var sizes: MJSizes { MJSizes.pick(compact: compact, wide: wide) }
    private var money: Money { Money(currency: store.household?.currency ?? "AED") }

    var body: some View {
        if jar.live, let idea = jar.idea {
            live(idea)
        } else if let t = jar.tryPick {
            finished(t)
        }
    }

    /// The times as tokens, the ones that fit lit, the first that doesn't dashed with what it
    /// cost; "5 → 4"; "One less, and it fits"; folded and upright the jar before and after.
    /// How much to shrink the tokens, the figure and the jars (1 on the open Duo) so they fit
    /// `height`: `fixed` is what doesn't shrink (the lines of text), `full` what does at full size.
    private func fit(height: CGFloat, fixed: CGFloat, full: CGFloat) -> CGFloat {
        if wide { return 1 }
        let room: CGFloat = height - fixed
        return max(0.35, min(1, room / max(1, full)))
    }

    /// The figure's height at full size: 76 × 0.9 and its 18 + 6.
    private static let figureH: CGFloat = 76 * 0.9 + 24

    private func finished(_ t: MonthJarTry) -> some View {
        let z = sizes
        let m = money
        let aim: Int = t.aim
        let tokens: [MJToken] = (0..<max(0, t.count)).map { (i: Int) -> MJToken in
            MJToken(id: i, kind: i < aim ? .lit : .off, tag: i == aim ? "+" + m.num(t.saving) : nil)
        }
        let line: String = (t.fewer == 1 ? "One less" : "\(t.fewer) less") + ", and it fits"
        let aria: String = "\(t.stat.name), \(mjTimes(t.count)). \(aim) would have fit, \(m.f(t.saving)) less"
        let showBA: Bool = !wide
        return GeometryReader { g in
            let plan: MJTokenPlan? = MJTokenPlan.make(count: tokens.count, base: z.token, gapY: z.tokenGapY, width: g.size.width)
            let tokH: CGFloat = plan.map { $0.height + 6 } ?? 0
            let baFull: CGFloat = showBA ? z.baH : 0
            // The try line (~22) and the jars' labels (9 + ~22 + 8) and the gap above them.
            let baText: CGFloat = showBA ? 39 + (compact ? 6 : 12) : 0
            let fixed: CGFloat = 22 + baText + 8
            let f: CGFloat = fit(height: g.size.height, fixed: fixed, full: tokH + MonthJarTryCard.figureH + baFull)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    if let p = plan {
                        MJTokens(tokens: tokens, emoji: t.stat.emoji, plan: p.scaled(f))
                            .padding(.top, 6 * f)
                    }
                    bigLine(lead: "\(t.count)", tail: "\(aim)", live: false, f: f)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
                Text(line).font(.geist(17, .medium)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)
                if showBA {
                    MJBeforeAfter(pick: t, width: z.baW * max(0.6, f), height: z.baH * f, money: m)
                        .padding(.top, compact ? 6 : 12)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
    }

    /// The idea's tokens (used ones lit with ✓, the rest to do), "1 of 4", "3 left, 20 days to go".
    private func live(_ i: MonthJarIdea) -> some View {
        let z = sizes
        let shown: Int = max(i.aim, i.used)
        let tokens: [MJToken] = (0..<shown).map { (k: Int) -> MJToken in
            if k < min(i.used, i.aim) { return MJToken(id: k, kind: .lit, tag: "✓") }
            if k < i.aim { return MJToken(id: k, kind: .todo, tag: nil) }
            return MJToken(id: k, kind: .extra, tag: nil)
        }
        return GeometryReader { g in
            let plan: MJTokenPlan? = MJTokenPlan.make(count: tokens.count, base: z.token, gapY: z.tokenGapY, width: g.size.width)
            let tokH: CGFloat = plan.map { $0.height + 6 } ?? 0
            let f: CGFloat = fit(height: g.size.height, fixed: 22 + 8, full: tokH + MonthJarTryCard.figureH)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(spacing: 0) {
                    if let p = plan {
                        MJTokens(tokens: tokens, emoji: i.emoji, plan: p.scaled(f))
                            .padding(.top, 6 * f)
                    }
                    bigLine(lead: "\(i.used)", tail: "of \(i.aim)", live: true, f: f)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(i.name): \(i.used) of \(i.aim) used")
                Text(MonthJarTryCard.liveLine(i)).font(.geist(17, .medium)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center)
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
    }

    /// "3 left, 20 days to go" (or "All used" / "1 over").
    static func liveLine(_ i: MonthJarIdea) -> String {
        let days: String = i.daysLeft == 1 ? "1 day to go" : "\(i.daysLeft) days to go"
        if i.used > i.aim { return "\(i.used - i.aim) over, \(days)" }
        if i.left == 0 { return "All used, \(days)" }
        return "\(i.left) left, \(days)"
    }

    /// ".f54": the big figures (76/600, −0.05em): "5 → 4", or live "1 of 4" (the tail 40pt, soft);
    /// `f` shrinks it to fit (1 at the board's size).
    private func bigLine(lead: String, tail: String, live: Bool, f: CGFloat) -> some View {
        let big: CGFloat = 76 * f
        let small: CGFloat = 40 * f
        return HStack(alignment: .center, spacing: 16 * f) {
            if live {
                Text(lead).foregroundStyle(Tok.text)
                Text(tail).font(.geist(small, .semibold)).tracking(em: -0.03, size: small)
                    .foregroundStyle(MonthJarCardInk.soft)
            } else {
                Text(lead).foregroundStyle(MonthJarCardInk.soft)
                MJArrow().stroke(MonthJarCardInk.token, style: StrokeStyle(lineWidth: 4 * 34 / 24 * f, lineCap: .round, lineJoin: .round))
                    .frame(width: 56 * f, height: 34 * f)
                Text(tail).foregroundStyle(Tok.text)
            }
        }
        .font(.geist(big, .semibold)).tracking(em: -0.05, size: big)
        .monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.5)
        .lineBox(0.9, size: big)
        .padding(.top, 18 * f).padding(.bottom, 6 * f)
    }
}

// MARK: Card 3, open Duo right pane

/// The open Duo's right pane for card 3: the jar before and after (live: what's left and the
/// days to go), and the next month's row with the times as circles (filled once it's taken).
struct MonthJarTrySide: View {
    var jar: MonthJar
    @Environment(HouseholdStore.self) private var store

    init(jar: MonthJar) { self.jar = jar }

    private var money: Money { Money(currency: store.household?.currency ?? "AED") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if jar.live, let i = jar.idea {
                liveCard(i)
            } else if let t = jar.tryPick {
                pickCard(t)
                nextRow(t)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func title(_ emoji: String, _ name: String) -> some View {
        HStack(spacing: 12) {
            Text(emoji).font(.system(size: 38)).accessibilityHidden(true)
            Text(name).font(.geist(19, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func pickCard(_ t: MonthJarTry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            title(t.stat.emoji, t.stat.name)
            MJBeforeAfter(pick: t, width: MJSizes.duo.baW, height: MJSizes.duo.baH, money: money)
                .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    private func liveCard(_ i: MonthJarIdea) -> some View {
        let days: String = i.daysLeft == 1 ? "1 day to go" : "\(i.daysLeft) days to go"
        let big: String = i.used > i.aim ? "\(i.used - i.aim) over" : "\(i.left) left"
        return VStack(alignment: .leading, spacing: 0) {
            title(i.emoji, i.name)
            VStack(alignment: .leading, spacing: 8) {
                Text(big).font(.geist(50, .semibold)).tracking(em: -0.03, size: 50)
                    .foregroundStyle(i.used > i.aim ? Tok.hot : Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(days).font(.geist(15)).foregroundStyle(MonthJarCardInk.soft)
            }
            .padding(.top, 16)
            .accessibilityElement(children: .combine)
        }
        .glassCard(padding: 18)
    }

    /// "January · On the jar" with a circle a time (filled once it's taken).
    private func nextRow(_ t: MonthJarTry) -> some View {
        let next: String = DateKit.monthName(MonthJarTrying.nextKey(jar))
        let taken: Bool = store.household.map { MonthJarTrying.taken($0, jar) } ?? false
        let n: Int = t.aim
        let aria: String = "\(next), on the jar: \(t.stat.name), \(mjTimes(n))" + (taken ? ", saved" : ", not saved yet")
        return HStack(spacing: 12) {
            Text("🫙").font(.system(size: 28))
            VStack(alignment: .leading, spacing: 3) {
                Text(next).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                Text("On the jar").font(.geist(13)).foregroundStyle(MonthJarCardInk.soft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if n > 0 && n <= 8 {
                HStack(spacing: 6) {
                    ForEach(0..<n, id: \.self) { _ in
                        Circle()
                            .fill(taken ? MonthJarCardInk.token : Color.clear)
                            .overlay { Circle().strokeBorder(MonthJarCardInk.token, lineWidth: 2) }
                            .frame(width: 20, height: 20)
                    }
                }
            } else {
                Text("× \(n)").font(.geist(16, .semibold)).foregroundStyle(MonthJarCardInk.token)
            }
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }
}

// MARK: Try it

/// "Try it": saves the finished month's try for the next budget month, for both of you
/// (`Household.jarTry[nextKey]`), where Budget shows it as dots on that jar and the next
/// month's card 3 counts them.
enum MonthJarTrying {
    /// The month the try is for ("yyyy-MM").
    static func nextKey(_ jar: MonthJar) -> String { jar.period.next.key }

    /// This month's try is already saved for the next month.
    static func taken(_ h: Household, _ jar: MonthJar) -> Bool {
        guard let p = jar.tryPick else { return false }
        return h.jarTry?[nextKey(jar)]?.cat == p.stat.cat
    }

    @MainActor static func take(_ store: HouseholdStore, _ jar: MonthJar) {
        guard let p = jar.tryPick else { return }
        let value: [String: Any] = ["cat": p.stat.cat, "aim": p.aim, "from": jar.key, "was": p.count]
        let fields: [AnyHashable: Any] = ["jarTry.\(nextKey(jar))": value]
        store.updateHousehold(fields)
    }
}

// MARK: Opened on this phone

/// Today's "<Month> in a jar" card shows for the first 3 days of a budget month until that
/// month's page is opened on this phone (UserDefaults "monthJar.opened.<key>"). Observable, so
/// Today drops the card as soon as it's marked.
@Observable
final class MonthJarSeen {
    static let shared = MonthJarSeen()
    /// Marked since launch (UserDefaults holds the rest).
    private(set) var marked: Set<String> = []

    private init() {}

    static func defaultsKey(_ key: String) -> String { "monthJar.opened.\(key)" }

    /// The month's page was opened on this phone.
    static func isOpened(_ key: String) -> Bool {
        shared.marked.contains(key) || UserDefaults.standard.bool(forKey: defaultsKey(key))
    }

    /// Call when a month's page opens (from anywhere).
    static func mark(_ key: String) {
        guard !shared.marked.contains(key) else { return }
        UserDefaults.standard.set(true, forKey: defaultsKey(key))
        shared.marked.insert(key)
    }
}
