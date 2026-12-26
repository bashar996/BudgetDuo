import SwiftUI

// Reports › Month in a jar (Month27Up, Month27Fold, Month27Duo and their Best, Try, Shelf, Now,
// Early and Layer twins, Night and Paper).
//
// The numbers are `MonthJar` (Model/MonthJar.swift), worked out from the entries already logged.
// Four cards, one at a time, moved only by Next and Back (nothing moves on by itself): Where it
// went (live: So far), Best jar, One thing to try (skipped when there's none; live: last month's
// idea) and Your shelf. This file is the page and cards 1 and 4; cards 2 and 3 are
// MonthJarCards.swift (MonthJarBestCard / MonthJarBestSide, MonthJarTryCard / MonthJarTrySide).
//
// Open Duo: the left pane, up to the hinge, has the title, the date range (or "Day 12 of 31"),
// the segments, the card's heading and the card; the right pane has its details (card 1: Spent
// with the bills | jars split and Top places, or the picked layer; card 4: the picked shelf
// month) with Next / Back under it. Folded (rail) and upright: one card per screen that fits
// without scrolling (the jar scales to the room), the bar at the bottom (upright: beside Log
// spending's plus, over the tab bar); a picked layer shows in the heading ("📦 860",
// "Usual 620").
//
// The big jar: height is what was spent, on one scale across the shelf. Stones are the bills and
// debt payments (sized by what they cost), sand is one wavy layer per jar (biggest at the
// bottom), the dashed line is last month (live: up to the same day). The sand rises in once
// when the card shows, a stream of sand falling in from the neck while it rises (1.7 s), and
// the lid drops on (a live month's lid floats above, tilted); Reduce
// Motion shows the finished jar, still.
// Not on the boards: the stones are laid out by size (the boards place four by hand), a picked
// bills chip shows the bills (stones) as its tokens, and a month with no entries shows a short
// empty state with Back.

// MARK: Look

/// The Month27 boards' colours that have no shared token.
enum MonthJarInk {
    /// The bills (stones) colour: chips, the split bar, a mini jar's bottom stripe.
    static let bills = Color(hex: 0xA6A0C8)
    /// The sand under the stones (the same in both looks).
    static let stoneBase: UInt32 = 0x4A4468
    /// A layer's sand, by its tone (0 = the bottom, biggest layer, up to 5).
    static func sand(_ tone: Int) -> Color { Color(hex: sandHex(tone)) }
    static func sandHex(_ tone: Int) -> UInt32 {
        let tones: [UInt32] = [0xCFEF8C, 0xF0B95E, 0xEE7F8E, 0x8FE3F0, 0xB897F5, 0xF7EFD2]
        return tones[max(0, min(tones.count - 1, tone))]
    }
    /// The big jar's lilac lid, top to bottom (#F1E4FF, #C9A8F7 at 45%, #8560C9).
    static let lid: [Color] = [Color(hex: 0xF1E4FF), Color(hex: 0xC9A8F7), Color(hex: 0x8560C9)]
    /// A small jar's lid (#E9D6FF → #A37FE0).
    static let lidMini: [Color] = [Color(hex: 0xE9D6FF), Color(hex: 0xA37FE0)]
    /// --zg: glass edges.
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// --zl: hairlines, a picked chip, empty segments.
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    /// --zw: faint fills (chips, tokens).
    static let faint = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    /// --zm: small soft text.
    static let sub = Color.dyn(0xA3ACA8, 0x56605B)
    /// Dark ink on lit things (the same in both looks).
    static let ink = Color(hex: 0x08110D)
    /// Ink on the pastel split bar.
    static let pastelInk = Color(hex: 0x14231C)
    /// ".zok": lime to cyan.
    static let okA = Color(hex: 0xD8F59A)
    static let okB = Color(hex: 0x8FE3F0)
    /// ".zwarn": the warm pill and its ink.
    static let warnA = Color(hex: 0xFFE2A6)
    static let warnB = Color(hex: 0xF5A76B)
    static let warnInk = Color(hex: 0x2A1206)
    /// ".sofar": "Day 12 of 31".
    static let soFarA = Color(hex: 0xFFE9A8)
    static let soFarB = Color(hex: 0xF6B071)
    /// The page's lilac light at the top (".zapp").
    static let pageGlow = Color.dyn(0x5C428C, 0xDECEF6, night: 0.42, paper: 0.5)
    /// A picked shelf jar's edge: lime, Paper green.
    static let picked = Color.dyn(0xD8F59A, 0x1B6B52)
    /// A small jar's glass: white .12 → .03 → .08; Paper white .7.
    static let miniGlassA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.12, paper: 0.7)
    static let miniGlassB = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    static let miniGlassC = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 0.7)

    static var okGradient: LinearGradient { LinearGradient(colors: [okA, okB], startPoint: .leading, endPoint: .trailing) }
    static var warnGradient: LinearGradient { LinearGradient(colors: [warnA, warnB], startPoint: .leading, endPoint: .trailing) }
    static var soFarGradient: LinearGradient { LinearGradient(colors: [soFarA, soFarB], startPoint: .leading, endPoint: .trailing) }
}

/// Sizes for each posture (Month27Duo, Month27Fold, Month27Up).
private struct MonthJarSizes {
    /// The big jar's largest scale (416 × 460 at 1).
    let maxScale: CGFloat
    /// A shelf jar's height.
    let mini: CGFloat

    static let duo = MonthJarSizes(maxScale: 1, mini: 132)
    static let fold = MonthJarSizes(maxScale: 370.0 / 416.0, mini: 112)
    static let up = MonthJarSizes(maxScale: 480.0 / 416.0, mini: 166)
}

// MARK: The big jar's geometry

/// One band of the big jar, bottom up: the bills (under the stones), then each layer.
private struct MonthJarBand: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let amount: Double
    let hex: UInt32
    /// In the board's 416 × 460 box.
    let top: CGFloat
    let mid: CGFloat
    let thick: CGFloat
    let phase: Double
}

/// A stone: an ellipse in the board's box.
private struct MonthJarStoneSpot {
    let cx: CGFloat
    let cy: CGFloat
    let rx: CGFloat
    let ry: CGFloat
    let emoji: String
}

/// One fact on the shelf's right card ("🏅 Wants ▼ 340").
private struct MonthJarFact: Identifiable {
    let e: String
    let n: String
    let a: String
    let say: String
    var id: String { e }
}

/// The picked chip, with what the details need.
private struct MonthJarPicked {
    let id: String
    let name: String
    let emoji: String
    let amount: Double
    let count: Int
    let hex: UInt32
    let usual: Double
    let tokens: [String]
}

/// The board's jar ("mjar", viewBox 416 × 460): the glass is x 12–254, y 74–448.
private enum MonthJarGeo {
    static let billsId = "monthjar.bills"
    static let width: CGFloat = 416
    static let height: CGFloat = 460
    static let bottom: CGFloat = 448
    /// The height the shelf's biggest month fills (up to y 82, under the neck).
    static let fill: Double = 366
    /// The dashed line never goes above this.
    static let ghostTop: CGFloat = 92
    /// Where the chips start across (69.6%) and where the wires leave the glass.
    static let chipX: CGFloat = 290
    static let wireX: CGFloat = 246

    /// The bands, bottom up, on the shelf's one scale. Thin ones get 9; the biggest gives it back.
    static func bands(_ jar: MonthJar, scale: Double) -> [MonthJarBand] {
        var amounts: [Double] = [jar.billsTotal]
        amounts.append(contentsOf: jar.layers.map { (l: MonthJarLayer) -> Double in l.amount })
        let hs: [Double] = MonthJarBuilder.heights(amounts, scale: scale, height: fill, minimum: 9)
        let month: Int = DateKit.parts(jar.key).1
        var out: [MonthJarBand] = []
        var y: CGFloat = bottom
        for i in amounts.indices {
            let t: CGFloat = i < hs.count ? CGFloat(hs[i]) : 0
            let mid: CGFloat = y - t / 2
            y -= t
            let ph: Double = Double(i) * 1.9 + Double(month)
            if i == 0 {
                out.append(MonthJarBand(id: billsId, name: "Bills", emoji: "🧾", amount: amounts[0], hex: MonthJarInk.stoneBase,
                                        top: y, mid: mid, thick: t, phase: ph))
            } else {
                let l: MonthJarLayer = jar.layers[i - 1]
                out.append(MonthJarBand(id: l.id, name: l.name, emoji: l.emoji, amount: l.amount,
                                        hex: MonthJarInk.sandHex(l.tone), top: y, mid: mid, thick: t, phase: ph))
            }
        }
        return out
    }

    /// The wavy top: A = min(6.5, 2 + th·0.09), y = top + A·sin(x/27 + ph) + 0.45A·sin(x/11 + 2ph).
    static func wave(_ b: MonthJarBand) -> [CGPoint] {
        let a: Double = min(6.5, 2 + Double(b.thick) * 0.09)
        var pts: [CGPoint] = []
        var q: Double = 8
        while q <= 258 {
            let s1: Double = sin(q / 27 + b.phase)
            let s2: Double = sin(q / 11 + b.phase * 2)
            let y: Double = Double(b.top) + a * s1 + a * 0.45 * s2
            pts.append(CGPoint(x: q, y: y))
            q += 10
        }
        return pts
    }

    static func edge(_ b: MonthJarBand) -> Path {
        var p = Path()
        p.addLines(wave(b))
        return p
    }

    /// From the wavy top down past the bottom.
    static func fillPath(_ b: MonthJarBand) -> Path {
        var p = Path()
        p.addLines(wave(b))
        p.addLine(to: CGPoint(x: 258, y: 460))
        p.addLine(to: CGPoint(x: 8, y: 460))
        p.closeSubpath()
        return p
    }

    /// The glass: 34/22 corners at the top, 52 at the bottom.
    static let body: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 34, y: 74))
        p.addLine(to: CGPoint(x: 232, y: 74))
        p.addCurve(to: CGPoint(x: 254, y: 98), control1: CGPoint(x: 246, y: 74), control2: CGPoint(x: 254, y: 84))
        p.addLine(to: CGPoint(x: 254, y: 396))
        p.addCurve(to: CGPoint(x: 206, y: 448), control1: CGPoint(x: 254, y: 430), control2: CGPoint(x: 234, y: 448))
        p.addLine(to: CGPoint(x: 60, y: 448))
        p.addCurve(to: CGPoint(x: 12, y: 396), control1: CGPoint(x: 32, y: 448), control2: CGPoint(x: 12, y: 430))
        p.addLine(to: CGPoint(x: 12, y: 98))
        p.addCurve(to: CGPoint(x: 34, y: 74), control1: CGPoint(x: 12, y: 84), control2: CGPoint(x: 20, y: 74))
        p.closeSubpath()
        return p
    }()

    /// The sand's speckles (the board's 34 × 26 pattern), over the whole glass.
    private static let lightDots: [(CGFloat, CGFloat, CGFloat)] = [(4, 5, 1.1), (17, 3, 0.9), (28, 9, 1.2), (10, 15, 0.9), (23, 19, 1.1), (32, 23, 0.8)]
    private static let darkDots: [(CGFloat, CGFloat, CGFloat)] = [(9, 8, 1.1), (22, 11, 1), (3, 20, 1.2), (15, 22, 0.9), (30, 16, 1), (13, 2, 0.8)]
    static let lightSpeckles: Path = speckles(lightDots)
    static let darkSpeckles: Path = speckles(darkDots)

    private static func speckles(_ dots: [(CGFloat, CGFloat, CGFloat)]) -> Path {
        var p = Path()
        var ty: CGFloat = 52
        while ty < 460 {
            var tx: CGFloat = 0
            while tx < 272 {
                for d in dots {
                    p.addEllipse(in: CGRect(x: tx + d.0 - d.2, y: ty + d.1 - d.2, width: d.2 * 2, height: d.2 * 2))
                }
                tx += 34
            }
            ty += 26
        }
        return p
    }

    /// The stones, by size: the biggest takes the left (its share of the bills), the rest share
    /// the right, the next biggest at the bottom; each stone fills its cell, so its size follows
    /// what it cost.
    static func stones(_ stones: [MonthJarStone], base: MonthJarBand) -> [MonthJarStoneSpot] {
        let list: [MonthJarStone] = Array(stones.prefix(4))
        let s: CGFloat = base.thick
        guard s > 4, !list.isEmpty else { return [] }
        let x0: CGFloat = 15
        let x1: CGFloat = 251
        let yTop: CGFloat = bottom - s
        let h: CGFloat = s - 1
        let amts: [Double] = list.map { (st: MonthJarStone) -> Double in max(0.01, st.amount) }
        let total: Double = amts.reduce(0, +)
        var cells: [CGRect] = []
        if list.count == 1 {
            cells.append(CGRect(x: x0 + 18, y: yTop, width: x1 - x0 - 36, height: h))
        } else {
            let share: CGFloat = CGFloat(min(0.72, max(0.34, amts[0] / total)))
            let lw: CGFloat = (x1 - x0) * share
            cells.append(CGRect(x: x0, y: yTop, width: lw, height: h))
            let rx0: CGFloat = x0 + lw
            let rw: CGFloat = x1 - rx0
            let rest: [Double] = Array(amts.dropFirst())
            let restTotal: Double = rest.reduce(0, +)
            if rest.count == 1 {
                cells.append(CGRect(x: rx0, y: yTop, width: rw, height: h))
            } else {
                let f1: CGFloat = CGFloat(min(0.75, max(0.4, rest[0] / restTotal)))
                let h1: CGFloat = h * f1
                cells.append(CGRect(x: rx0, y: yTop + h - h1, width: rw, height: h1))
                let topH: CGFloat = h - h1
                if rest.count == 2 {
                    cells.append(CGRect(x: rx0, y: yTop, width: rw, height: topH))
                } else {
                    let f2: CGFloat = CGFloat(min(0.7, max(0.3, rest[1] / (rest[1] + rest[2]))))
                    let w2: CGFloat = rw * f2
                    cells.append(CGRect(x: rx0, y: yTop, width: w2, height: topH))
                    cells.append(CGRect(x: rx0 + w2, y: yTop, width: rw - w2, height: topH))
                }
            }
        }
        var out: [MonthJarStoneSpot] = []
        for (i, c) in cells.enumerated() where i < list.count {
            let rx: CGFloat = max(2, c.width / 2 - 1.5)
            let ry: CGFloat = max(2, c.height / 2 - 1.5)
            out.append(MonthJarStoneSpot(cx: c.midX, cy: c.midY, rx: rx, ry: ry, emoji: list[i].emoji))
        }
        return out
    }

    /// A colour faded toward the page (a layer that isn't picked).
    static func mix(_ hex: UInt32, _ a: Double, paper: Bool) -> UInt32 {
        guard a > 0 else { return hex }
        let z: UInt32 = paper ? 0xECE9F1 : 0x17151F
        var out: UInt32 = 0
        for shift: UInt32 in [16, 8, 0] {
            let p: Double = Double((hex >> shift) & 0xFF)
            let q: Double = Double((z >> shift) & 0xFF)
            let m: Double = (p * (1 - a) + q * a).rounded()
            out |= UInt32(max(0, min(255, m))) << shift
        }
        return out
    }
}

/// The glass's outline, for clipping the sand.
private struct MonthJarBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let k: CGFloat = rect.width / MonthJarGeo.width
        return MonthJarGeo.body.applying(CGAffineTransform(scaleX: k, y: k)).offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

// MARK: Motion helpers

/// Floats up and back (a live month's lid: 7 up over 4 s, ease in and out). Off with Reduce Motion.
private struct MonthJarBob: ViewModifier {
    var on: Bool
    var distance: CGFloat
    var half: Double

    func body(content: Content) -> some View {
        if on {
            content.phaseAnimator([false, true]) { v, up in
                v.offset(y: up ? -distance : 0)
            } animation: { _ in
                .easeInOut(duration: half)
            }
        } else {
            content
        }
    }
}

/// Sways from −4° to 4° about `anchor` (the tag, 3.6 s each way). Off with Reduce Motion.
private struct MonthJarSway: ViewModifier {
    var on: Bool
    var anchor: UnitPoint

    func body(content: Content) -> some View {
        if on {
            content.phaseAnimator([false, true]) { v, right in
                v.rotationEffect(.degrees(right ? 4 : -4), anchor: anchor)
            } animation: { _ in
                .easeInOut(duration: 3.6)
            }
        } else {
            content
        }
    }
}

/// The stream of sand that falls in once while the layers rise (Month27: 8 × 250 from the neck,
/// x 129, sand tone 1 at 90%, held for 70% of 1.7 s, then gone). Only when the pour starts while
/// it's on screen; never with Reduce Motion.
private struct MonthJarStream: View {
    let k: CGFloat
    let poured: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var falling = false

    var body: some View {
        RoundedRectangle(cornerRadius: 4 * k, style: .continuous)
            .fill(Color(hex: 0xF0B95E))
            .frame(width: 8 * k, height: 250 * k)
            .offset(x: 129 * k, y: 60 * k)
            .opacity(falling ? 0.9 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: poured) { (was: Bool, now: Bool) in
                guard !was, now, !reduce else { return }
                falling = true
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_190_000_000)
                    withAnimation(.linear(duration: 0.51)) { falling = false }
                }
            }
    }
}

// MARK: Lid and tag

/// The lilac lid (x 26–240, y 20–62, 13 corners, a line at 47 and 12 ridges).
private struct MonthJarLidArt: View {
    var k: CGFloat

    var body: some View {
        Canvas { ctx, _ in
            ctx.scaleBy(x: k, y: k)
            let rect = Path(roundedRect: CGRect(x: 26, y: 20, width: 214, height: 42), cornerRadius: 13, style: .continuous)
            let stops: [Gradient.Stop] = [Gradient.Stop(color: MonthJarInk.lid[0], location: 0),
                                          Gradient.Stop(color: MonthJarInk.lid[1], location: 0.45),
                                          Gradient.Stop(color: MonthJarInk.lid[2], location: 1)]
            ctx.fill(rect, with: .linearGradient(Gradient(stops: stops), startPoint: CGPoint(x: 0, y: 20), endPoint: CGPoint(x: 0, y: 62)))
            var line = Path()
            line.move(to: CGPoint(x: 26, y: 47))
            line.addLine(to: CGPoint(x: 240, y: 47))
            ctx.stroke(line, with: .color(Color(hex: 0x5F3E9E, opacity: 0.5)), lineWidth: 2)
            var ridges = Path()
            var x: CGFloat = 46
            while x <= 222 {
                ridges.move(to: CGPoint(x: x, y: 28))
                ridges.addLine(to: CGPoint(x: x, y: 54))
                x += 16
            }
            ctx.stroke(ridges, with: .color(Color.white.opacity(0.3)), lineWidth: 2)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The paper tag on its string with the month's three letters.
private struct MonthJarTagArt: View {
    var k: CGFloat
    var letters: String

    var body: some View {
        Canvas { ctx, _ in
            ctx.scaleBy(x: k, y: k)
            let paper = Color(hex: 0xFFF6E2)
            var string = Path()
            string.move(to: CGPoint(x: 96, y: 70))
            string.addCurve(to: CGPoint(x: 84, y: 96), control1: CGPoint(x: 90, y: 82), control2: CGPoint(x: 86, y: 88))
            ctx.stroke(string, with: .color(paper), lineWidth: 2.5)
            var t = ctx
            t.translateBy(x: 84, y: 96)
            t.rotate(by: .degrees(-8))
            t.translateBy(x: -84, y: -96)
            var tag = Path()
            tag.move(to: CGPoint(x: 84, y: 90))
            tag.addLine(to: CGPoint(x: 112, y: 104))
            tag.addLine(to: CGPoint(x: 112, y: 150))
            tag.addArc(tangent1End: CGPoint(x: 112, y: 157), tangent2End: CGPoint(x: 105, y: 157), radius: 7)
            tag.addLine(to: CGPoint(x: 63, y: 157))
            tag.addArc(tangent1End: CGPoint(x: 56, y: 157), tangent2End: CGPoint(x: 56, y: 150), radius: 7)
            tag.addLine(to: CGPoint(x: 56, y: 104))
            tag.closeSubpath()
            t.fill(tag, with: .color(paper))
            t.stroke(tag, with: .color(Color(hex: 0xD9BF8C)), lineWidth: 1.5)
            t.fill(Path(ellipseIn: CGRect(x: 80, y: 98, width: 8, height: 8)), with: .color(Color(hex: 0x8560C9)))
            let label = Text(letters)
                .font(.custom(GeistWeight.semibold.rawValue, fixedSize: 21))
                .foregroundColor(Color(hex: 0x3A2A5E))
            t.draw(label, at: CGPoint(x: 84, y: 129), anchor: .center)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: Card 1: the big jar

/// The big jar with its chips (Month27Up / Duo / UpNow / DuoEarly / DuoLayer), at `k` times the
/// board's 416 × 460.
private struct MonthJarFigure: View {
    let jar: MonthJar
    let scale: Double
    let k: CGFloat
    let money: Money
    let sel: String?
    /// The sand has risen (set once when the card first shows).
    let poured: Bool
    let onPick: (String) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let paper: Bool = scheme == .light
        let w: CGFloat = MonthJarGeo.width * k
        let h: CGFloat = MonthJarGeo.height * k
        let bands: [MonthJarBand] = MonthJarGeo.bands(jar, scale: scale)
        let rows: [MonthJarBand] = bands.reversed().filter { (b: MonthJarBand) -> Bool in b.amount > 0.005 }
        ZStack(alignment: .topLeading) {
            art(bands, paper: paper, w: w, h: h)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(bands))
                .accessibilityAddTraits(.isImage)
            wires(rows, paper: paper)
                .frame(width: w, height: h)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            chips(rows, w: w, h: h)
        }
        .frame(width: w, height: h)
    }

    // MARK: Drawing

    private func art(_ bands: [MonthJarBand], paper: Bool, w: CGFloat, h: CGFloat) -> some View {
        let down: Bool = !poured && !reduce
        let lifted: Bool = !jar.live && !poured && !reduce
        let lidAnchor: UnitPoint = jar.live ? UnitPoint(x: 30.0 / 416.0, y: 56.0 / 460.0) : UnitPoint(x: 133.0 / 416.0, y: 41.0 / 460.0)
        let lidTurn: Double = jar.live ? -5 : (lifted ? -14 : 0)
        let lidDrop: CGFloat = jar.live ? -3 * k : (lifted ? -46 * k : 0)
        let pour: Animation? = reduce ? nil : Animation.timingCurve(0.25, 0.7, 0.2, 1, duration: 1.5)
        let drop: Animation? = reduce ? nil : Animation.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.7).delay(1.3)
        return ZStack(alignment: .topLeading) {
            back(paper: paper)
            sand(bands, paper: paper)
                .offset(y: down ? 340 * k : 0)
                .animation(pour, value: poured)
                .mask { MonthJarBodyShape() }
            MonthJarStream(k: k, poured: poured)
            front(paper: paper)
            MonthJarLidArt(k: k)
                .rotationEffect(.degrees(lidTurn), anchor: lidAnchor)
                .offset(y: lidDrop)
                .animation(drop, value: poured)
                .modifier(MonthJarBob(on: jar.live && !reduce, distance: 7 * k, half: 4))
            MonthJarTagArt(k: k, letters: jar.short.uppercased())
                .modifier(MonthJarSway(on: !reduce, anchor: UnitPoint(x: 96.0 / 416.0, y: 70.0 / 460.0)))
        }
        .frame(width: w, height: h)
    }

    /// The halo (an ellipse 215 × 230 round the glass, free to spill past the frame), the shadow
    /// under the jar and the glass.
    private func back(paper: Bool) -> some View {
        let halo = Color(hex: paper ? 0xCDB0FF : 0x8C6BD8)
        let glass: Color = paper ? Color.white.opacity(0.75) : Color.white.opacity(0.06)
        let kk: CGFloat = k
        return ZStack(alignment: .topLeading) {
            EllipticalGradient(colors: [halo.opacity(0.5), halo.opacity(0)], center: .center,
                               startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: 430 * kk, height: 460 * kk)
                .position(x: 133 * kk, y: 280 * kk)
            Canvas { ctx, _ in
                ctx.scaleBy(x: kk, y: kk)
                ctx.fill(Path(ellipseIn: CGRect(x: 133 - 116, y: 452 - 9, width: 232, height: 18)), with: .color(Color.black.opacity(0.28)))
                ctx.fill(MonthJarGeo.body, with: .color(glass))
            }
        }
        .accessibilityHidden(true)
    }

    /// The sand, its speckles and the stones (drawn bottom band last, as on the board).
    private func sand(_ bands: [MonthJarBand], paper: Bool) -> some View {
        let kk: CGFloat = k
        let picked: String? = sel
        let visible: [MonthJarBand] = bands.filter { (b: MonthJarBand) -> Bool in b.thick > 0.01 }
        let spots: [MonthJarStoneSpot] = bands.first.map { (b: MonthJarBand) -> [MonthJarStoneSpot] in
            MonthJarGeo.stones(jar.stones, base: b)
        } ?? []
        let stoneStops: [Gradient.Stop] = [Gradient.Stop(color: Color(hex: 0xF6F4FF), location: 0),
                                           Gradient.Stop(color: Color(hex: 0xBDB8D8), location: 0.45),
                                           Gradient.Stop(color: Color(hex: 0x6E6890), location: 1)]
        return Canvas { ctx, _ in
            ctx.scaleBy(x: kk, y: kk)
            guard let topBand = visible.last else { return }
            for b in visible.reversed() {
                let on: Bool = picked == nil || picked == b.id
                let hex: UInt32 = MonthJarGeo.mix(b.hex, on ? 0 : 0.68, paper: paper)
                ctx.fill(MonthJarGeo.fillPath(b), with: .color(Color(hex: hex)))
            }
            var dots = ctx
            dots.clip(to: MonthJarGeo.fillPath(topBand))
            dots.fill(MonthJarGeo.lightSpeckles, with: .color(Color.white.opacity(0.5)))
            dots.fill(MonthJarGeo.darkSpeckles, with: .color(Color(hex: 0x1A1430, opacity: 0.26)))
            for b in visible.reversed() {
                let lit: Double = picked == b.id ? 1 : 0.35
                ctx.stroke(MonthJarGeo.edge(b), with: .color(Color.white.opacity(lit)), lineWidth: 3)
            }
            var st = ctx
            st.opacity = (picked == nil || picked == MonthJarGeo.billsId) ? 1 : 0.3
            for s in spots {
                let r = CGRect(x: s.cx - s.rx, y: s.cy - s.ry, width: s.rx * 2, height: s.ry * 2)
                let oval = Path(ellipseIn: r)
                let c = CGPoint(x: r.minX + r.width * 0.36, y: r.minY + r.height * 0.26)
                let reach: CGFloat = 1.7 * max(s.rx, s.ry)
                st.fill(oval, with: .radialGradient(Gradient(stops: stoneStops), center: c, startRadius: 0, endRadius: reach))
                st.stroke(oval, with: .color(Color.white.opacity(0.5)), lineWidth: 1.5)
                let size: CGFloat = min(s.rx, s.ry) * 0.95
                if size >= 7 {
                    st.draw(Text(s.emoji).font(.system(size: size)), at: CGPoint(x: s.cx, y: s.cy), anchor: .center)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// The dashed last-month line and its label, the glass's edge, the neck and the highlights.
    private func front(paper: Bool) -> some View {
        let kk: CGFloat = k
        let edge = Color(hex: paper ? 0x6E7C75 : 0xC9D6D0)
        let glass: Color = paper ? Color.white.opacity(0.75) : Color.white.opacity(0.06)
        let ghostLine = Color(hex: paper ? 0x56605B : 0xF2F5F3)
        let ghostText = Color(hex: paper ? 0x56605B : 0xC9D6D0)
        let gy: CGFloat? = ghostY
        let words: String = ghostLabel
        return Canvas { ctx, _ in
            ctx.scaleBy(x: kk, y: kk)
            if let y = gy {
                var p = Path()
                p.move(to: CGPoint(x: 12, y: y))
                p.addLine(to: CGPoint(x: 254, y: y))
                ctx.stroke(p, with: .color(ghostLine), style: StrokeStyle(lineWidth: 2.5, dash: [7, 7]))
                let t = Text(words).font(.custom(GeistWeight.semibold.rawValue, fixedSize: 14)).foregroundColor(ghostText)
                ctx.draw(t, at: CGPoint(x: 240, y: y - 5), anchor: .bottomTrailing)
            }
            ctx.stroke(MonthJarGeo.body, with: .color(edge), lineWidth: 3)
            let neck = Path(roundedRect: CGRect(x: 36, y: 56, width: 194, height: 20), cornerRadius: 9, style: .continuous)
            ctx.fill(neck, with: .color(glass))
            ctx.stroke(neck, with: .color(edge), lineWidth: 2.5)
            var shine = Path()
            shine.move(to: CGPoint(x: 30, y: 110))
            shine.addCurve(to: CGPoint(x: 32, y: 380), control1: CGPoint(x: 28, y: 180), control2: CGPoint(x: 28, y: 290))
            ctx.stroke(shine, with: .color(Color.white.opacity(0.6)), style: StrokeStyle(lineWidth: 9, lineCap: .round))
            var glint = Path()
            glint.move(to: CGPoint(x: 238, y: 120))
            glint.addLine(to: CGPoint(x: 238, y: 230))
            ctx.stroke(glint, with: .color(Color.white.opacity(0.28)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        .accessibilityHidden(true)
    }

    /// Last month's line (live: up to the same day), hidden while a layer is picked.
    private var ghostY: CGFloat? {
        guard let c = jar.compare, c > 0.005, sel == nil else { return nil }
        let y: CGFloat = MonthJarGeo.bottom - CGFloat(c / max(1, scale) * MonthJarGeo.fill)
        return max(MonthJarGeo.ghostTop, y)
    }

    private var ghostLabel: String {
        jar.live ? "\(jar.prevName), day \(jar.day)" : jar.prevName
    }

    // MARK: Chips and wires

    /// The chips' spacing (50 in the board's box, 46 pt when there's room, never under 44), their
    /// height (always 44) and the lowest chip's centre (422). When crowded the column starts
    /// higher, into the room over the jar, rather than the chips getting smaller.
    private func chipRows(_ n: Int) -> (gap: CGFloat, height: CGFloat, bottom: CGFloat) {
        let bottom: CGFloat = 422 * k
        var gap: CGFloat = max(50 * k, 46)
        if n > 1 {
            let room: CGFloat = bottom - 22
            let need: CGFloat = CGFloat(n - 1) * gap
            if need > room { gap = max(44, room / CGFloat(n - 1)) }
        }
        return (gap, 44, bottom)
    }

    private func chipY(_ r: Int, _ n: Int) -> CGFloat {
        let c = chipRows(n)
        return c.bottom - CGFloat(n - 1 - r) * c.gap
    }

    private func wires(_ rows: [MonthJarBand], paper: Bool) -> some View {
        let edge = Color(hex: paper ? 0x6E7C75 : 0xC9D6D0)
        let kk: CGFloat = k
        let n: Int = rows.count
        let ys: [CGFloat] = rows.indices.map { (r: Int) -> CGFloat in chipY(r, n) }
        let picked: String? = sel
        return Canvas { ctx, _ in
            for (r, b) in rows.enumerated() {
                let my: CGFloat = b.mid * kk
                let cy: CGFloat = ys[r]
                var p = Path()
                p.move(to: CGPoint(x: MonthJarGeo.wireX * kk, y: my))
                p.addCurve(to: CGPoint(x: MonthJarGeo.chipX * kk, y: cy),
                           control1: CGPoint(x: 270 * kk, y: my), control2: CGPoint(x: 268 * kk, y: cy))
                var c = ctx
                c.opacity = (picked == nil || picked == b.id) ? 0.75 : 0.25
                c.stroke(p, with: .color(edge), lineWidth: max(1.2, 1.8 * kk))
                let d: CGFloat = 3.5 * kk
                let dot = Path(ellipseIn: CGRect(x: MonthJarGeo.wireX * kk - d, y: my - d, width: d * 2, height: d * 2))
                let fill: UInt32 = b.id == MonthJarGeo.billsId ? 0x8E8AA8 : b.hex
                c.fill(dot, with: .color(Color(hex: fill)))
                c.stroke(dot, with: .color(edge), lineWidth: 1)
            }
        }
    }

    private func chips(_ rows: [MonthJarBand], w: CGFloat, h: CGFloat) -> some View {
        let n: Int = rows.count
        let geo = chipRows(n)
        let left: CGFloat = MonthJarGeo.chipX * k
        let cw: CGFloat = w - left
        return ZStack(alignment: .topLeading) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { pair in
                chip(pair.element, width: cw, height: geo.height)
                    .position(x: left + cw / 2, y: chipY(pair.offset, n))
            }
        }
        .frame(width: w, height: h)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layers")
    }

    /// ".lb": 44 tall, the emoji and the amount; picked: an edge and a lighter fill.
    private func chip(_ b: MonthJarBand, width: CGFloat, height: CGFloat) -> some View {
        let on: Bool = sel == b.id
        return Button { onPick(b.id) } label: {
            HStack(spacing: 7) {
                Text(b.emoji).font(.system(size: 19)).accessibilityHidden(true)
                Spacer(minLength: 2)
                Text(money.num(b.amount))
                    .font(.geist(16, .semibold)).tracking(em: -0.01, size: 16)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(Tok.text)
            .padding(.leading, 8).padding(.trailing, 10)
            .frame(width: width, height: height)
            .background(Capsule().fill(on ? MonthJarInk.line : MonthJarInk.faint))
            .overlay(Capsule().strokeBorder(on ? Tok.text : Color.clear, lineWidth: 1.5))
            // A full 44 pt target, not just the capsule.
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.95, animation: Motion.bounce))
        .accessibilityLabel("\(b.name), \(money.f(b.amount))")
        .accessibilityHint(on ? "Shows the whole month again" : "Shows this layer")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// "December, AED 10,540 in layers. Bills 4,900, Groceries 2,310, …" (bottom up).
    private func label(_ bands: [MonthJarBand]) -> String {
        let parts: [String] = bands.filter { (b: MonthJarBand) -> Bool in b.amount > 0.005 }
            .map { (b: MonthJarBand) -> String in "\(b.name) \(money.num(b.amount))" }
        let head: String = "\(jar.name)\(jar.live ? " so far" : ""), \(money.f(jar.total)) in layers."
        return parts.isEmpty ? head : head + " " + parts.joined(separator: ", ")
    }
}

// MARK: The small jar (the shelf, Reports, Today, the podium)

/// A smiley (the shelf's latest finished month: one for each of you).
private struct MonthJarFace: View {
    var fill: UInt32

    var body: some View {
        Canvas { ctx, size in
            let u: CGFloat = size.width / 40
            let disc = Path(ellipseIn: CGRect(x: 1.5 * u, y: 1.5 * u, width: 37 * u, height: 37 * u))
            ctx.fill(disc, with: .color(Color(hex: fill)))
            ctx.stroke(disc, with: .color(.white), lineWidth: 2 * u)
            let ink = Color(hex: 0x14231C)
            for x: CGFloat in [14.5, 25.5] {
                ctx.fill(Path(ellipseIn: CGRect(x: (x - 1.9) * u, y: (19 - 1.9) * u, width: 3.8 * u, height: 3.8 * u)), with: .color(ink))
            }
            var smile = Path()
            smile.move(to: CGPoint(x: 15.5 * u, y: 24 * u))
            smile.addQuadCurve(to: CGPoint(x: 24.5 * u, y: 24 * u), control: CGPoint(x: 20 * u, y: 28.5 * u))
            ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2 * u, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

/// The small shelf jar (".sm"): glass with the lid on (a live month's lid off and tilted), the
/// stripes bottom up (the bills, then each layer's sand) on `scale` (one scale across the shelf),
/// a shine, and with `fresh` the two smileys at the bottom. `picked` lights its edge. Decorative
/// for VoiceOver: the button around it says what it is. About 0.7 as wide as tall.
struct MonthJarMini: View {
    let jar: MonthJar
    let scale: Double
    let height: CGFloat
    var fresh: Bool = false
    var picked: Bool = false
    @Environment(\.colorScheme) private var scheme

    init(jar: MonthJar, scale: Double, height: CGFloat, fresh: Bool = false, picked: Bool = false) {
        self.jar = jar
        self.scale = scale
        self.height = height
        self.fresh = fresh
        self.picked = picked
    }

    var body: some View {
        let paper: Bool = scheme == .light
        let u: CGFloat = height / 132
        let w: CGFloat = (height * 0.7).rounded()
        let bodyTop: CGFloat = 13 * u
        let bodyH: CGFloat = height - bodyTop
        let lidH: CGFloat = max(6, 15 * u)
        let lidInset: CGFloat = w * 9 / 88
        let shape = UnevenRoundedRectangle(topLeadingRadius: 18 * u, bottomLeadingRadius: 24 * u,
                                           bottomTrailingRadius: 24 * u, topTrailingRadius: 18 * u, style: .continuous)
        let glass = LinearGradient(stops: [Gradient.Stop(color: MonthJarInk.miniGlassA, location: 0),
                                           Gradient.Stop(color: MonthJarInk.miniGlassB, location: 0.45),
                                           Gradient.Stop(color: MonthJarInk.miniGlassC, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
        let face: CGFloat = 34 * u
        return ZStack(alignment: .topLeading) {
            shape.fill(glass)
                .overlay { stripes(u: u).clipShape(shape) }
                .overlay { shape.stroke(picked ? MonthJarInk.picked : MonthJarInk.edge, lineWidth: 2) }
                .shadow(color: glow(paper), radius: picked ? (paper ? 10 : 17) : 0, y: picked && paper ? 8 : 0)
                .frame(width: w, height: bodyH)
                .offset(y: bodyTop)
            RoundedRectangle(cornerRadius: 9 * u, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.7), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                .frame(width: w * 0.09, height: height * 0.5)
                .offset(x: w * 0.1, y: height * 0.22)
            UnevenRoundedRectangle(topLeadingRadius: 6 * u, bottomLeadingRadius: 3 * u, bottomTrailingRadius: 3 * u,
                                   topTrailingRadius: 6 * u, style: .continuous)
                .fill(LinearGradient(colors: MonthJarInk.lidMini, startPoint: .top, endPoint: .bottom))
                .frame(width: w - lidInset * 2, height: lidH)
                .rotationEffect(.degrees(jar.live ? 16 : 0))
                .offset(x: lidInset + (jar.live ? 20 * u : 0), y: jar.live ? -9 * u : 0)
            if fresh {
                HStack(spacing: -8 * u) {
                    MonthJarFace(fill: 0x9FE8CF).frame(width: face, height: face)
                    MonthJarFace(fill: 0xDDB0F5).frame(width: face, height: face)
                }
                .frame(width: w)
                .offset(y: height + 2 * u - face)
            }
        }
        .frame(width: w, height: height, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func glow(_ paper: Bool) -> Color {
        guard picked else { return .clear }
        return paper ? Color(hex: 0x1B6B52, opacity: 0.5) : Color(hex: 0xD8F59A, opacity: 0.45)
    }

    /// The stripes, bottom up, each with a softly rounded top tucked 3 into the one above.
    private func stripes(u: CGFloat) -> some View {
        var amounts: [Double] = [jar.billsTotal]
        var colors: [Color] = [MonthJarInk.bills]
        for l in jar.layers {
            amounts.append(l.amount)
            colors.append(MonthJarInk.sand(l.tone))
        }
        let s: Double = scale
        let values: [Double] = amounts
        let paints: [Color] = colors
        return Canvas { ctx, size in
            let hs: [Double] = MonthJarBuilder.heights(values, scale: s, height: Double(size.height) * 0.92, minimum: Double(4 * u))
            var y: CGFloat = size.height
            var bands: [(top: CGFloat, bottom: CGFloat, color: Color)] = []
            for (i, t) in hs.enumerated() where t > 0 && i < paints.count {
                let top: CGFloat = y - CGFloat(t)
                bands.append((top: top, bottom: y, color: paints[i]))
                y = top
            }
            let cap: CGFloat = 5 * u
            let tuck: CGFloat = 3 * u
            for b in bands.reversed() {
                let top: CGFloat = b.top - tuck
                var p = Path(ellipseIn: CGRect(x: 0, y: top, width: size.width, height: cap * 2))
                p.addRect(CGRect(x: 0, y: top + cap, width: size.width, height: max(0, b.bottom - top - cap)))
                ctx.fill(p, with: .color(b.color))
            }
        }
    }
}

// MARK: Pills

/// ".zok" / ".zwarn" / ".sofar": 30 tall, 13pt semibold, 12 sides.
private struct MonthJarPill: View {
    enum Kind { case ok, warn, soFar }
    var text: String
    var kind: Kind
    var say: String

    var body: some View {
        Text(text)
            .font(.geist(13, .semibold))
            .foregroundStyle(kind == .warn ? MonthJarInk.warnInk : MonthJarInk.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(gradient))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say)
    }

    private var gradient: LinearGradient {
        switch kind {
        case .ok: return MonthJarInk.okGradient
        case .warn: return MonthJarInk.warnGradient
        case .soFar: return MonthJarInk.soFarGradient
        }
    }
}

// MARK: Page

/// Reports › Month in a jar: one budget month's recap ("yyyy-MM") in four cards.
@MainActor
struct MonthJarView: View {
    let monthKey: String
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.barInset) private var barInset
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The card: 0 Where it went, 1 Best jar, 2 One thing to try, 3 Your shelf.
    @State private var step = 0
    /// The picked layer (its id, or the bills).
    @State private var sel: String?
    /// The shelf month shown on the right (open Duo); nil: this page's month.
    @State private var shelfPick: String?
    /// The sand has risen once.
    @State private var poured = false
    @State private var takes = 0

    init(monthKey: String) {
        self.monthKey = monthKey
    }

    private var wide: Bool { router.isWide && !halfPane }
    private var sizes: MonthJarSizes {
        if wide { return .duo }
        return railShown ? .fold : .up
    }
    /// Back beside the title: upright only (open and folded have it on the rail).
    private var showsBack: Bool { !router.isWide && !railShown && router.canGoBack }

    var body: some View {
        Group {
            if let L = store.ledger() {
                content(L)
            } else {
                Color.clear
            }
        }
        .pageBackground()
        .environment(\.pageGlow, PageGlow(color: MonthJarInk.pageGlow, fade: 0.72, height: 1.1, x: 0.38))
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.selection, trigger: sel)
        .sensoryFeedback(.success, trigger: takes)
        // Today's card for a new month goes once its page has been opened on this phone.
        .onAppear { MonthJarSeen.mark(monthKey) }
    }

    @ViewBuilder
    private func content(_ L: Ledger) -> some View {
        let shelf: [MonthJar] = MonthJarBuilder.shelf(household: L.household, tx: L.tx, today: L.todayIso, billCat: L.parentsBillCat)
        let found: MonthJar? = shelf.first { (j: MonthJar) -> Bool in j.key == monthKey }
            ?? MonthJarBuilder.build(key: monthKey, household: L.household, tx: L.tx, today: L.todayIso, billCat: L.parentsBillCat)
        if let jar = found {
            let onShelf: Bool = shelf.contains(where: { (j: MonthJar) -> Bool in j.key == jar.key })
            let all: [MonthJar] = onShelf ? shelf : shelf + [jar]
            let scale: Double = MonthJarBuilder.scale(all)
            if wide {
                wideBody(L, jar, shelf: shelf, scale: scale)
            } else {
                narrowBody(L, jar, shelf: shelf, scale: scale)
            }
        } else {
            emptyBody
        }
    }

    // MARK: Postures

    /// Open Duo: header and card on the left up to the hinge; details and the bar on the right.
    private func wideBody(_ L: Ledger, _ jar: MonthJar, shelf: [MonthJar], scale: Double) -> some View {
        GeometryReader { g in
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let leftWidth: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    header(jar.title, jar: jar)
                    segments(jar)
                    heading(L, jar)
                    card(L, jar, shelf: shelf, scale: scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
                .padding(.top, 14).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 20)
                .frame(width: leftWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(jar.title)
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            side(L, jar, shelf: shelf)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 12)
                    }
                    .scrollIndicators(.hidden)
                    bar(L, jar)
                        .padding(.top, 10)
                }
                .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Details")
            }
        }
    }

    /// Folded and upright: one card a screen, the bar at the bottom.
    private func narrowBody(_ L: Ledger, _ jar: MonthJar, shelf: [MonthJar], scale: Double) -> some View {
        let upright: Bool = !railShown && barInset > 0
        return VStack(alignment: .leading, spacing: 0) {
            header(jar.title, jar: jar)
            segments(jar)
            heading(L, jar)
            card(L, jar, shelf: shelf, scale: scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            bar(L, jar)
                .padding(.top, 10)
                // Upright, the bar sits beside Log spending's plus, over the tab bar.
                .padding(.trailing, upright ? 76 : 0)
        }
        .padding(.top, railShown ? 18 : 10)
        .padding(.leading, railShown ? 16 : 18)
        .padding(.trailing, railShown ? 8 : 18)
        .padding(.bottom, bottomPad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Upright: the bar's 56 is centred in Log spending's row (62 tall, 14 over the tab bar).
    private var bottomPad: CGFloat {
        if railShown { return 24 }
        if barInset > 0 { return max(12, barInset - ShellBottom.plusSpace + 17) }
        return 20
    }

    private var emptyBody: some View {
        let name: String = DateKit.monthName(monthKey)
        return VStack(alignment: .leading, spacing: 0) {
            header("\(name) in a jar", jar: nil)
            Spacer(minLength: 20)
            VStack(spacing: 12) {
                Text("🫙").font(.system(size: 56)).accessibilityHidden(true)
                Text("No entries in \(name) yet")
                    .font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center)
                Text("Once something is spent in \(name), its jar fills here.")
                    .font(.geist(14)).foregroundStyle(MonthJarInk.sub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 20)
            GlowButton("Back", kind: .glass, full: true, height: 56) {
                withAnimation(Motion.spring) { router.back() }
            }
            .accessibilityHint("Back to \(router.backTitle)")
        }
        .padding(.top, railShown || wide ? 18 : 10)
        .padding(.leading, wide ? 20 : (railShown ? 16 : 18))
        .padding(.trailing, wide ? 12 : (railShown ? 8 : 18))
        .padding(.bottom, wide ? 20 : bottomPad)
        .frame(maxWidth: wide ? 520 : .infinity, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Header

    /// ".zhd": Back (upright), the caption (where Back goes) over the 26pt title, and the date
    /// range ("Nov 25 – Dec 24") or "Day 12 of 31".
    private func header(_ title: String, jar: MonthJar?) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if showsBack {
                Button { withAnimation(Motion.spring) { router.back() } } label: {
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
            VStack(alignment: .leading, spacing: 2) {
                Cap(router.backTitle)
                Text(title)
                    .font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: showsBack ? 50 : 0)
            if let jar {
                if jar.live {
                    MonthJarPill(text: "Day \(jar.day) of \(jar.days)", kind: .soFar, say: "Day \(jar.day) of \(jar.days)")
                } else {
                    Text(range(jar))
                        .font(.geist(13)).foregroundStyle(MonthJarInk.sub)
                        .lineLimit(1).fixedSize()
                        .accessibilityLabel(rangeSay(jar))
                }
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 12)
    }

    /// ".pgs": one segment a card (3 when there's no try), lit up to this one.
    private func segments(_ jar: MonthJar) -> some View {
        let o: [Int] = order(jar)
        let c: Int = current(jar)
        let at: Int = o.firstIndex(of: c) ?? 0
        return HStack(spacing: 6) {
            ForEach(o.indices, id: \.self) { (i: Int) in
                let on: Bool = i <= at
                Capsule()
                    .fill(on ? AnyShapeStyle(MonthJarInk.okGradient) : AnyShapeStyle(MonthJarInk.line))
                    .frame(height: 5)
                    .shadow(color: on ? Color(hex: 0xA0F0C8, opacity: 0.5) : .clear, radius: 6)
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 14)
        .animation(Motion.pick(reduce, Motion.tint), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Card \(at + 1) of \(o.count)")
    }

    /// ".h2r": the card's heading; folded and upright, card 1 adds the total (or the picked
    /// layer) and the pill, and card 4 the pill.
    private func heading(_ L: Ledger, _ jar: MonthJar) -> some View {
        let c: Int = current(jar)
        let m: Money = L.money
        let picked: MonthJarPicked? = c == 0 ? pickedLayer(jar) : nil
        return HStack(spacing: 10) {
            Text(headTitle(jar, c))
                .font(.geist(20, .semibold)).tracking(em: -0.02, size: 20)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !wide && c == 0 {
                Group {
                    if let p = picked {
                        Text("\(p.emoji) \(m.num(p.amount))")
                            .accessibilityLabel("\(p.name), \(m.f(p.amount))")
                    } else {
                        Text(m.num(jar.total))
                            .accessibilityLabel("Spent \(m.f(jar.total))")
                    }
                }
                .font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                if let p = picked {
                    MonthJarPill(text: "Usual \(m.num(p.usual))", kind: compareOk(jar) ? .ok : .warn, say: "Usual \(m.f(p.usual))")
                } else {
                    comparePill(jar, m)
                }
            }
            if !wide && c == 3 {
                comparePill(jar, m)
            }
        }
        .frame(minHeight: 32)
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
        .animation(Motion.pick(reduce, Motion.quick), value: sel)
    }

    private func headTitle(_ jar: MonthJar, _ c: Int) -> String {
        switch c {
        case 0: return jar.live ? "So far" : "Where it went"
        case 1: return jar.live ? "Best jar so far" : "Best jar"
        case 2:
            guard jar.live else { return "One thing to try" }
            let from: String = jar.idea.map { (i: MonthJarIdea) -> String in DateKit.monthName(i.from) } ?? jar.prevName
            return "\(from)’s idea"
        default: return "Your shelf"
        }
    }

    // MARK: Cards (left pane, or the one card folded and upright)

    @ViewBuilder
    private func card(_ L: Ledger, _ jar: MonthJar, shelf: [MonthJar], scale: Double) -> some View {
        let c: Int = current(jar)
        Group {
            switch c {
            case 0: whereItWent(L, jar, scale: scale)
            case 1: MonthJarBestCard(jar: jar, compact: railShown && !wide)
            case 2: MonthJarTryCard(jar: jar, compact: railShown && !wide)
            default: shelfCard(L, jar, shelf: shelf)
            }
        }
        .id(c)
        .transition(.opacity)
    }

    /// Card 1: the big jar, as big as the room allows (never scrolls).
    private func whereItWent(_ L: Ledger, _ jar: MonthJar, scale: Double) -> some View {
        let maxK: CGFloat = sizes.maxScale
        return GeometryReader { g in
            let byW: CGFloat = g.size.width / MonthJarGeo.width
            let byH: CGFloat = g.size.height / MonthJarGeo.height
            let k: CGFloat = max(0.3, min(maxK, min(byW, byH)))
            MonthJarFigure(jar: jar, scale: scale, k: k, money: L.money, sel: sel, poured: poured) { (id: String) in
                pick(id)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .top)
        }
        .onAppear {
            // Once: coming back to this card shows the finished jar.
            if !poured { poured = true }
        }
    }

    // MARK: Card 4: the shelf

    /// Two rows of three on planks, the month and its total under each (live: "So far").
    private func shelfCard(_ L: Ledger, _ jar: MonthJar, shelf: [MonthJar]) -> some View {
        let scale: Double = MonthJarBuilder.scale(shelf)
        let rows: [[MonthJar]] = stride(from: 0, to: shelf.count, by: 3).map { (i: Int) -> [MonthJar] in
            Array(shelf[i..<min(i + 3, shelf.count)])
        }
        let fresh: String = MonthJarBuilder.lastFinished(household: L.household, today: L.todayIso)
        let maxH: CGFloat = sizes.mini
        return GeometryReader { g in
            let n: CGFloat = CGFloat(max(1, rows.count))
            let labels: CGFloat = 46
            let perRow: CGFloat = (g.size.height - 10 - 16 * (n - 1)) / n
            let byH: CGFloat = perRow - 11 - labels
            let colW: CGFloat = (g.size.width - 12 - 24) / 3
            let h: CGFloat = max(56, min(maxH, byH, colW / 0.7))
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                ForEach(rows.indices, id: \.self) { (r: Int) in
                    shelfRow(L, rows[r], height: h, scale: scale, fresh: fresh)
                    Spacer(minLength: 0)
                }
            }
            .padding(.top, 10)
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your shelf")
    }

    private func shelfRow(_ L: Ledger, _ row: [MonthJar], height: CGFloat, scale: Double, fresh: String) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(0..<3, id: \.self) { (i: Int) in
                    Group {
                        if i < row.count {
                            shelfJar(L, row[i], height: height, scale: scale, fresh: row[i].key == fresh)
                        } else {
                            Color.clear.frame(height: 1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 6)
            MonthJarPlank()
            HStack(alignment: .top, spacing: 12) {
                ForEach(0..<3, id: \.self) { (i: Int) in
                    VStack(spacing: 2) {
                        if i < row.count {
                            Text(row[i].short).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                            Text(row[i].live ? "So far" : L.money.num(row[i].total))
                                .font(.geist(13)).foregroundStyle(MonthJarInk.sub)
                                .monospacedDigit()
                        }
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 6)
            .padding(.top, 8)
            .accessibilityHidden(true)
        }
    }

    private func shelfJar(_ L: Ledger, _ j: MonthJar, height: CGFloat, scale: Double, fresh: Bool) -> some View {
        let on: Bool = wide ? (shelfPick ?? monthKey) == j.key : j.key == monthKey
        let m: Money = L.money
        let hint: String = wide ? "Shows it beside the shelf" : (j.key == monthKey ? "Shows where it went" : "Opens its jar")
        return Button { openShelf(j) } label: {
            MonthJarMini(jar: j, scale: scale, height: height, fresh: fresh, picked: on)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.95, animation: Motion.bounce))
        .accessibilityLabel("\(j.name)\(j.live ? " so far" : ""), \(m.f(j.total))")
        .accessibilityHint(hint)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func openShelf(_ j: MonthJar) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { shelfPick = j.key }
        } else if j.key == monthKey {
            go(0)
        } else {
            withAnimation(Motion.spring) { router.open(.monthJar(j.key)) }
        }
    }

    // MARK: Right pane (open Duo)

    @ViewBuilder
    private func side(_ L: Ledger, _ jar: MonthJar, shelf: [MonthJar]) -> some View {
        let c: Int = current(jar)
        Group {
            switch c {
            case 0:
                if let p = pickedLayer(jar) {
                    layerSide(L, jar, p)
                } else {
                    spentCard(L, jar)
                    if !jar.places.isEmpty { placesCard(L, jar) }
                }
            case 1: MonthJarBestSide(jar: jar)
            case 2: MonthJarTrySide(jar: jar)
            default:
                let p: MonthJar = shelf.first { (j: MonthJar) -> Bool in j.key == (shelfPick ?? monthKey) } ?? jar
                shelfSide(L, p)
            }
        }
        .transition(.opacity)
    }

    /// "SPENT", the pill, the total (50pt) and the bills | jars split.
    private func spentCard(_ L: Ledger, _ jar: MonthJar) -> some View {
        let m: Money = L.money
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Cap("Spent")
                Spacer(minLength: 8)
                comparePill(jar, m)
            }
            Text(m.num(jar.total))
                .font(.geist(50, .semibold)).tracking(em: -0.03, size: 50)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 12)
                .accessibilityLabel(m.f(jar.total))
            split(L, jar)
                .padding(.top, 16)
        }
        .glassCard(padding: 18)
    }

    /// ".spl": bills (lilac) and the jars (lime to cyan), sized by what they took.
    private func split(_ L: Ledger, _ jar: MonthJar) -> some View {
        let m: Money = L.money
        let b: Double = jar.billsTotal
        let s: Double = jar.jarsTotal
        let hasB: Bool = b > 0.005
        let hasS: Bool = s > 0.005
        let billsFill = LinearGradient(colors: [Color(hex: 0xD9D5EE), MonthJarInk.bills], startPoint: .top, endPoint: .bottom)
        return GeometryReader { g in
            let both: Bool = hasB && hasS
            let avail: CGFloat = g.size.width - (both ? 4 : 0)
            let sum: Double = max(0.01, b + s)
            let raw: CGFloat = avail * CGFloat(b / sum)
            let wB: CGFloat = both ? min(avail - 9, max(9, raw)) : (hasB ? avail : 0)
            let wS: CGFloat = both ? avail - wB : (hasS ? avail : 0)
            HStack(spacing: 4) {
                if hasB { splitPart("🧾 " + m.num(b), width: wB, fill: billsFill, first: true, last: !hasS) }
                if hasS { splitPart("🫙 " + m.num(s), width: wS, fill: MonthJarInk.okGradient, first: !hasB, last: true) }
            }
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bills and debts \(m.f(b)), jars \(m.f(s))")
    }

    private func splitPart(_ text: String, width: CGFloat, fill: LinearGradient, first: Bool, last: Bool) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? 22 : 8, bottomLeadingRadius: first ? 22 : 8,
                                           bottomTrailingRadius: last ? 22 : 8, topTrailingRadius: last ? 22 : 8, style: .continuous)
        return ZStack {
            shape.fill(fill)
            if width > 70 {
                Text(text)
                    .font(.geist(15, .semibold)).foregroundStyle(MonthJarInk.pastelInk)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
            }
        }
        .frame(width: max(0, width), height: 44)
    }

    /// "TOP PLACES": bubbles sized by the square root of what each took, "7×" under each.
    private func placesCard(_ L: Ledger, _ jar: MonthJar) -> some View {
        let m: Money = L.money
        let places: [MonthJarPlace] = Array(jar.places.prefix(3))
        let top: Double = max(0.01, places.map { (p: MonthJarPlace) -> Double in p.amount }.max() ?? 1)
        let biggest: CGFloat = jar.live && jar.day < MonthJarBuilder.raceDay ? 72 : 112
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Top places")
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(places) { (p: MonthJarPlace) in
                    let d: CGFloat = max(42, (CGFloat((p.amount / top).squareRoot()) * biggest).rounded())
                    VStack(spacing: 7) {
                        bubble(p.emoji, d: d)
                        Text(m.num(p.amount)).font(.geist(15, .semibold)).monospacedDigit()
                        Text("\(p.count)×").font(.geist(12)).foregroundStyle(MonthJarInk.sub)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(p.name), \(m.f(p.amount)), \(p.count) \(p.count == 1 ? "time" : "times")")
                }
            }
            .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    private func bubble(_ emoji: String, d: CGFloat) -> some View {
        let stops: [Gradient.Stop] = [Gradient.Stop(color: Color(hex: 0xF1FBFF), location: 0),
                                      Gradient.Stop(color: Color(hex: 0xBFEBF5), location: 0.42),
                                      Gradient.Stop(color: Color(hex: 0x8FD3E8), location: 0.72),
                                      Gradient.Stop(color: Color(hex: 0x5FAFD6), location: 1)]
        return ZStack {
            Circle().fill(RadialGradient(stops: stops, center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0, endRadius: d * 0.68))
            Circle().fill(RadialGradient(colors: [Color.white, Color.white.opacity(0)], center: UnitPoint(x: 0.32, y: 0.24),
                                         startRadius: 0, endRadius: d * 0.3))
            Text(emoji).font(.system(size: d * 0.46))
        }
        .frame(width: d, height: d)
        .shadow(color: Color(hex: 0x78DCF0, opacity: 0.6), radius: 7, y: 10)
        .accessibilityHidden(true)
    }

    /// The picked layer: emoji and name with ✕, the amount, bars for the month and its usual,
    /// and "5 TIMES · about 172 each" with a token each.
    private func layerSide(_ L: Ledger, _ jar: MonthJar, _ p: MonthJarPicked) -> some View {
        let m: Money = L.money
        let most: Double = max(0.01, max(p.amount, p.usual))
        let w1: CGFloat = CGFloat(p.amount / most) * 210
        let w2: CGFloat = CGFloat(p.usual / most) * 210
        let each: Double = p.count > 0 ? p.amount / Double(p.count) : p.amount
        let shown: [String] = Array(p.tokens.prefix(30))
        let extra: Int = p.tokens.count - shown.count
        let barMove: Animation? = reduce ? nil : Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.6)
        return Group {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text(p.emoji).font(.system(size: 38)).accessibilityHidden(true)
                    Text(p.name).font(.geist(19, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    RoundButton(icon: "xmark", label: "Show the whole month", size: 44) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { sel = nil }
                    }
                }
                Text(m.num(p.amount))
                    .font(.geist(50, .semibold)).tracking(em: -0.03, size: 50)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.top, 16)
                    .accessibilityLabel(m.f(p.amount))
                VStack(alignment: .leading, spacing: 10) {
                    barRow(width: w1, fill: AnyShapeStyle(Color(hex: p.hex)), amount: m.num(p.amount), sub: jar.live ? "\(jar.name) so far" : jar.name)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(jar.name), \(m.f(p.amount))")
                    barRow(width: w2, fill: AnyShapeStyle(MonthJarInk.line), amount: m.num(p.usual), sub: "Usual")
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Usual, \(m.f(p.usual))")
                }
                .padding(.top, 16)
                .animation(barMove, value: p.id)
            }
            .glassCard(padding: 18)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Cap("\(p.count) \(p.count == 1 ? "time" : "times")")
                    Spacer(minLength: 8)
                    Text("about \(m.num(each)) each").font(.geist(13)).foregroundStyle(MonthJarInk.sub)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(p.count) \(p.count == 1 ? "time" : "times"), about \(m.f(each)) each")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 26, maximum: 26), spacing: 7)], alignment: .leading, spacing: 7) {
                    ForEach(shown.indices, id: \.self) { (i: Int) in
                        token(shown[i])
                    }
                    if extra > 0 {
                        Text("+\(extra)").font(.geist(11, .semibold)).foregroundStyle(MonthJarInk.sub)
                            .frame(width: 26, height: 26)
                    }
                }
                .padding(.top, 16)
                .accessibilityHidden(true)
            }
            .glassCard(padding: 18)
        }
    }

    private func barRow(width: CGFloat, fill: AnyShapeStyle, amount: String, sub: String) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(fill)
                .frame(width: max(8, width), height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(amount).font(.geist(15, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                Text(sub).font(.geist(12)).foregroundStyle(MonthJarInk.sub)
            }
            .lineLimit(1)
        }
    }

    private func token(_ emoji: String) -> some View {
        Text(emoji).font(.system(size: 14))
            .frame(width: 26, height: 26)
            .background(Circle().fill(MonthJarInk.faint))
            .overlay(Circle().strokeBorder(MonthJarInk.line, lineWidth: 1.5))
    }

    /// Card 4 on the right: the picked month's total, pill and facts, and "🫙 Open December".
    private func shelfSide(_ L: Ledger, _ p: MonthJar) -> some View {
        let m: Money = L.money
        return Group {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Cap(p.live ? "\(p.name) so far" : p.name)
                    Spacer(minLength: 8)
                    comparePill(p, m)
                }
                Text(m.num(p.total))
                    .font(.geist(50, .semibold)).tracking(em: -0.03, size: 50)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.top, 12)
                    .accessibilityLabel(m.f(p.total))
                VStack(spacing: 14) {
                    ForEach(facts(p, m)) { (f: MonthJarFact) in
                        HStack(spacing: 12) {
                            Text(f.e).font(.system(size: 26)).frame(width: 32).accessibilityHidden(true)
                            Text(f.n).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength: 8)
                            Text(f.a).font(.geist(19, .semibold)).foregroundStyle(Tok.text)
                                .monospacedDigit().lineLimit(1).fixedSize()
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(f.say)
                    }
                }
                .padding(.top, 18)
            }
            .glassCard(padding: 18)
            .animation(Motion.pick(reduce, Motion.quick), value: p.key)
            GlowButton("🫙 Open \(p.name)", kind: .glass, full: true, height: 56) {
                if p.key == monthKey {
                    go(0)
                } else {
                    withAnimation(Motion.pick(reduce)) { router.swap(.monthJar(p.key)) }
                }
            }
            .accessibilityHint("Shows where \(p.name) went")
        }
    }

    /// 🏅 the best jar and how far under, 🎯 the try ("5 → 4", live "1 of 4"), 🗓️ the lid.
    private func facts(_ p: MonthJar, _ m: Money) -> [MonthJarFact] {
        var out: [MonthJarFact] = []
        if let w = p.best?.winner {
            let word: String = p.best?.byUsual == true ? "under its usual" : "left"
            out.append(MonthJarFact(e: "🏅", n: w.stat.name, a: "▼ \(m.num(w.gap))", say: "Best jar, \(w.stat.name), \(m.f(w.gap)) \(word)"))
        } else if p.bestWaits {
            let day: Int = MonthJarBuilder.raceDay
            out.append(MonthJarFact(e: "🏅", n: "Best jar", a: "Day \(day)", say: "Best jar: the race starts on day \(day)"))
        } else {
            out.append(MonthJarFact(e: "🏅", n: "Best jar", a: "None", say: "No jar stayed under this time"))
        }
        if p.live, let i = p.idea {
            out.append(MonthJarFact(e: "🎯", n: i.name, a: "\(i.used) of \(i.aim)", say: "The idea, \(i.name), \(i.used) of \(i.aim) times used"))
        } else if !p.live, let t = p.tryPick {
            out.append(MonthJarFact(e: "🎯", n: t.stat.name, a: "\(t.count) → \(t.aim)",
                                    say: "One thing to try, \(t.stat.name), \(t.count) times, \(t.aim) would have fit"))
        }
        let lid: String = monthDay(p.period.to)
        out.append(MonthJarFact(e: "🗓️", n: p.live ? "Lid goes on" : "Lid on", a: lid, say: p.live ? "Lid goes on \(lid)" : "Lid on \(lid)"))
        return out
    }

    // MARK: Bottom bar

    /// Back one card, then Next ("Next: best jar 🏅" …); a finished month's try card has
    /// "Not now" and "Try it in January"; the shelf has Done.
    private func bar(_ L: Ledger, _ jar: MonthJar) -> some View {
        let c: Int = current(jar)
        let o: [Int] = order(jar)
        let at: Int = o.firstIndex(of: c) ?? 0
        return HStack(spacing: 10) {
            if at > 0 {
                RoundButton(icon: "chevron.left", label: "Back one card", size: 56) { back(jar) }
            }
            if c == 2 && !jar.live {
                let taken: Bool = MonthJarTrying.taken(L.household, jar)
                let next: String = DateKit.monthName(MonthJarTrying.nextKey(jar))
                let title: String = taken ? "✓ In \(next)" : (railShown && !wide ? "Try it" : "Try it in \(next)")
                Button("Not now") { go(3) }
                    .buttonStyle(GlowStyle(kind: .glass, height: 56, fontSize: 15, hPad: 18))
                    .accessibilityHint("Goes on to your shelf")
                GlowButton(title, kind: .primary, full: true, pulse: !taken, height: 56) { take(L, jar) }
                    .accessibilityLabel(taken ? "Saved for \(next)" : "Try it in \(next)")
                    .accessibilityHint(taken ? "Goes on to your shelf" : "Saves it for both of you and goes on to your shelf")
            } else if c < 3 {
                GlowButton(nextTitle(jar, c), kind: .primary, full: true, pulse: true, height: 56) { forward(jar) }
            } else {
                GlowButton("Done", kind: .primary, full: true, height: 56) {
                    withAnimation(Motion.spring) { router.back() }
                }
                .accessibilityHint("Back to \(router.backTitle)")
            }
        }
    }

    private func nextTitle(_ jar: MonthJar, _ c: Int) -> String {
        switch c {
        case 0: return "Next: best jar 🏅"
        case 1:
            if !jar.hasTryCard { return "Next: your shelf 🫙" }
            return jar.live ? "Next: the idea 🎯" : "Next: one to try 🎯"
        default: return "Next: your shelf 🫙"
        }
    }

    // MARK: Steps

    private func order(_ jar: MonthJar) -> [Int] { jar.hasTryCard ? [0, 1, 2, 3] : [0, 1, 3] }

    /// The card showing (the try's place falls to the shelf when there's no try).
    private func current(_ jar: MonthJar) -> Int {
        let o: [Int] = order(jar)
        if o.contains(step) { return step }
        return o.first { $0 > step } ?? 3
    }

    private func go(_ s: Int) {
        withAnimation(Motion.pick(reduce)) {
            step = s
            sel = nil
        }
    }

    private func forward(_ jar: MonthJar) {
        let o: [Int] = order(jar)
        guard let i = o.firstIndex(of: current(jar)), i + 1 < o.count else { return }
        go(o[i + 1])
    }

    private func back(_ jar: MonthJar) {
        let o: [Int] = order(jar)
        guard let i = o.firstIndex(of: current(jar)), i > 0 else { return }
        go(o[i - 1])
    }

    private func take(_ L: Ledger, _ jar: MonthJar) {
        if !MonthJarTrying.taken(L.household, jar) {
            MonthJarTrying.take(store, jar)
            takes += 1
        }
        go(3)
    }

    private func pick(_ id: String) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            sel = sel == id ? nil : id
        }
    }

    // MARK: Words and numbers

    /// The picked chip: a layer, or the bills (its stones as tokens). Usual: the jar's usual
    /// when it has a limit and a history, else the amount.
    private func pickedLayer(_ jar: MonthJar) -> MonthJarPicked? {
        guard let id = sel else { return nil }
        if id == MonthJarGeo.billsId {
            guard jar.billsTotal > 0.005 else { return nil }
            return MonthJarPicked(id: id, name: "Bills", emoji: "🧾", amount: jar.billsTotal, count: jar.stones.count,
                                  hex: 0xA6A0C8, usual: jar.billsTotal,
                                  tokens: jar.stones.map { (s: MonthJarStone) -> String in s.emoji })
        }
        guard let l = jar.layers.first(where: { (x: MonthJarLayer) -> Bool in x.id == id }) else { return nil }
        let usual: Double = jar.jars.first { (s: MonthJarStat) -> Bool in s.cat == l.id }?.usual ?? l.amount
        let tokens: [String] = Array(repeating: l.emoji, count: max(0, l.count))
        return MonthJarPicked(id: l.id, name: l.name, emoji: l.emoji, amount: l.amount, count: l.count,
                              hex: MonthJarInk.sandHex(l.tone), usual: usual, tokens: tokens)
    }

    private func compareOk(_ jar: MonthJar) -> Bool {
        guard let d = jar.diff else { return true }
        return d >= -0.005
    }

    /// "▼ 412 from Nov", "▲ 300 from Nov", or "🫙 First jar".
    private func comparePill(_ jar: MonthJar, _ m: Money) -> some View {
        let text: String
        let say: String
        if let d = jar.diff {
            let by: String = jar.live ? " by this day" : ""
            if d >= -0.005 {
                text = "▼ \(m.num(d)) from \(jar.prevShort)"
                say = "\(m.f(d)) less than \(jar.prevName)\(by)"
            } else {
                text = "▲ \(m.num(-d)) from \(jar.prevShort)"
                say = "\(m.f(-d)) more than \(jar.prevName)\(by)"
            }
        } else {
            text = "🫙 First jar"
            say = "First jar: nothing logged the month before"
        }
        return MonthJarPill(text: text, kind: compareOk(jar) ? .ok : .warn, say: say)
    }

    /// "Nov 25 – Dec 24".
    private func range(_ jar: MonthJar) -> String {
        monthDay(jar.period.from) + " – " + monthDay(jar.period.to)
    }

    private func rangeSay(_ jar: MonthJar) -> String {
        "From \(monthDay(jar.period.from)) to \(monthDay(jar.period.to))"
    }

    /// "Dec 24".
    private func monthDay(_ iso: String) -> String {
        let p: [Int] = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        let month: String = String(DateKit.months[p[1] - 1].prefix(3))
        return "\(month) \(p[2])"
    }
}

/// ".shl": the shelf plank under each row.
private struct MonthJarPlank: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper: Bool = scheme == .light
        let colors: [Color] = paper ? [Color.white, Color(hex: 0xDDE6DB)] : [Color.white.opacity(0.3), Color.white.opacity(0.07)]
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .frame(height: 11)
            .shadow(color: paper ? Color(hex: 0x163C32, opacity: 0.4) : Color(hex: 0x78E6BE, opacity: 0.35),
                    radius: paper ? 10 : 13, y: paper ? 12 : 14)
            .accessibilityHidden(true)
    }
}
