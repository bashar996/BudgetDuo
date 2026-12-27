import SwiftUI

// The pictures of Reports › Month in a jar on the Mac (board MacMonth), drawn as on the iPhone
// (Screens/MonthJarScreens.swift, which Tandem doesn't compile): the big jar with its chips, and
// the small shelf jar. The numbers are `MonthJar` (Model/MonthJar.swift).
// The big jar: height is what was spent, on one scale across the shelf; stones are the bills and
// debt payments (sized by what they cost), sand is one wavy layer per jar (biggest at the
// bottom), the dashed line is last month (live: up to the same day). A picked layer stays lit and
// the rest fade. It's still on the Mac (no pour), so Reduce Motion has nothing to stop.

// MARK: Look

enum MacMonthJarInk {
    /// The bills (stones) colour: chips, the split bar, a small jar's bottom stripe.
    static let bills = Color(hex: 0xA6A0C8)
    /// The sand under the stones.
    static let stoneBase: UInt32 = 0x4A4468
    static func sand(_ tone: Int) -> Color { Color(hex: sandHex(tone)) }
    static func sandHex(_ tone: Int) -> UInt32 {
        let tones: [UInt32] = [0xCFEF8C, 0xF0B95E, 0xEE7F8E, 0x8FE3F0, 0xB897F5, 0xF7EFD2]
        return tones[max(0, min(tones.count - 1, tone))]
    }
    static let lid: [Color] = [Color(hex: 0xF1E4FF), Color(hex: 0xC9A8F7), Color(hex: 0x8560C9)]
    static let lidMini: [Color] = [Color(hex: 0xF1E4FF), Color(hex: 0xA783E0)]
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    static let picked = Color.dyn(0xD8F59A, 0x1B6B52)
    static let pickedGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.42, paper: 0.28)
    /// The board's `--jar`: a small jar's glass.
    static let miniGlassA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.12, paper: 0.7)
    static let miniGlassB = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    static let miniGlassC = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 0.7)
}

// MARK: Geometry

/// One band of the big jar, bottom up: the bills (under the stones), then each layer.
struct MacMonthJarBand: Identifiable {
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

private struct MacJarStoneSpot {
    let cx: CGFloat
    let cy: CGFloat
    let rx: CGFloat
    let ry: CGFloat
    let emoji: String
}

/// The board's jar (viewBox 416 × 460): the glass is x 12–254, y 74–448.
enum MacMonthJarGeo {
    static let billsId = "monthjar.bills"
    static let width: CGFloat = 416
    static let height: CGFloat = 460
    static let bottom: CGFloat = 448
    static let fill: Double = 366
    static let ghostTop: CGFloat = 92
    /// Where the chips start across (69.5%) and where the wires leave the glass.
    static let chipX: CGFloat = 289
    static let wireX: CGFloat = 246

    static func bands(_ jar: MonthJar, scale: Double) -> [MacMonthJarBand] {
        var amounts: [Double] = [jar.billsTotal]
        amounts.append(contentsOf: jar.layers.map { (l: MonthJarLayer) -> Double in l.amount })
        let hs: [Double] = MonthJarBuilder.heights(amounts, scale: scale, height: fill, minimum: 9)
        let month: Int = Int(jar.key.suffix(2)) ?? 1
        var out: [MacMonthJarBand] = []
        var y: CGFloat = bottom
        for i in amounts.indices {
            let t: CGFloat = i < hs.count ? CGFloat(hs[i]) : 0
            let mid: CGFloat = y - t / 2
            y -= t
            let ph: Double = Double(i) * 1.9 + Double(month)
            if i == 0 {
                out.append(MacMonthJarBand(id: billsId, name: "Bills and debts", emoji: "🧾", amount: amounts[0], hex: MacMonthJarInk.stoneBase,
                                      top: y, mid: mid, thick: t, phase: ph))
            } else {
                let l: MonthJarLayer = jar.layers[i - 1]
                out.append(MacMonthJarBand(id: l.id, name: l.name, emoji: l.emoji, amount: l.amount,
                                      hex: MacMonthJarInk.sandHex(l.tone), top: y, mid: mid, thick: t, phase: ph))
            }
        }
        return out
    }

    static func wave(_ b: MacMonthJarBand) -> [CGPoint] {
        let a: Double = min(6.5, 2 + Double(b.thick) * 0.09)
        var pts: [CGPoint] = []
        var q: Double = 8
        while q <= 258 {
            let y: Double = Double(b.top) + a * sin(q / 27 + b.phase) + a * 0.45 * sin(q / 11 + b.phase * 2)
            pts.append(CGPoint(x: q, y: y))
            q += 10
        }
        return pts
    }

    static func edge(_ b: MacMonthJarBand) -> Path {
        var p = Path()
        p.addLines(wave(b))
        return p
    }

    static func fillPath(_ b: MacMonthJarBand) -> Path {
        var p = Path()
        p.addLines(wave(b))
        p.addLine(to: CGPoint(x: 258, y: 460))
        p.addLine(to: CGPoint(x: 8, y: 460))
        p.closeSubpath()
        return p
    }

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

    /// The stones by size: the biggest takes the left, the rest share the right.
    fileprivate static func stones(_ stones: [MonthJarStone], base: MacMonthJarBand) -> [MacJarStoneSpot] {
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
        var out: [MacJarStoneSpot] = []
        for (i, c) in cells.enumerated() where i < list.count {
            out.append(MacJarStoneSpot(cx: c.midX, cy: c.midY, rx: max(2, c.width / 2 - 1.5), ry: max(2, c.height / 2 - 1.5),
                                       emoji: list[i].emoji))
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

// MARK: The big jar

/// The big jar with its chips, at `k` times the board's 416 × 460. A chip picks its layer (click
/// again for the whole month).
@MainActor
struct MacMonthJarFigure: View {
    let jar: MonthJar
    let scale: Double
    let k: CGFloat
    let money: Money
    let sel: String?
    let small: Bool
    var onPick: (String) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper: Bool = scheme == .light
        let w: CGFloat = MacMonthJarGeo.width * k
        let h: CGFloat = MacMonthJarGeo.height * k
        let bands: [MacMonthJarBand] = MacMonthJarGeo.bands(jar, scale: scale)
        let rows: [MacMonthJarBand] = bands.reversed().filter { (b: MacMonthJarBand) -> Bool in b.amount > 0.005 }
        ZStack(alignment: .topLeading) {
            art(bands, paper: paper)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(bands))
                .accessibilityAddTraits(.isImage)
            wires(rows, paper: paper)
                .frame(width: w, height: h)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            // A click on a layer in the glass picks it too (the chips are the keyboard's way).
            Color.clear
                .frame(width: (MacMonthJarGeo.width - 162) * k, height: h)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { p in
                    if let id = band(at: p, bands) { onPick(id) }
                }
                .accessibilityHidden(true)
            chips(rows, w: w, h: h)
        }
        .frame(width: w, height: h)
    }

    private func art(_ bands: [MacMonthJarBand], paper: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            back(paper: paper)
            sand(bands, paper: paper)
                .mask { MacJarBodyShape() }
            front(paper: paper)
            MacJarLidArt(k: k)
                .rotationEffect(.degrees(jar.live ? -5 : 0), anchor: UnitPoint(x: 30.0 / 416.0, y: 56.0 / 460.0))
                .offset(y: jar.live ? -3 * k : 0)
            MacJarTagArt(k: k, letters: jar.short.uppercased())
        }
        .frame(width: MacMonthJarGeo.width * k, height: MacMonthJarGeo.height * k)
    }

    private func back(paper: Bool) -> some View {
        let glass: Color = paper ? Color.white.opacity(0.75) : Color.white.opacity(0.06)
        let kk: CGFloat = k
        return Canvas { ctx, _ in
            ctx.scaleBy(x: kk, y: kk)
            ctx.fill(Path(ellipseIn: CGRect(x: 133 - 116, y: 452 - 9, width: 232, height: 18)), with: .color(Color.black.opacity(0.28)))
            ctx.fill(MacMonthJarGeo.body, with: .color(glass))
        }
        .accessibilityHidden(true)
    }

    private func sand(_ bands: [MacMonthJarBand], paper: Bool) -> some View {
        let kk: CGFloat = k
        let picked: String? = sel
        let visible: [MacMonthJarBand] = bands.filter { (b: MacMonthJarBand) -> Bool in b.thick > 0.01 }
        let spots: [MacJarStoneSpot] = bands.first.map { (b: MacMonthJarBand) -> [MacJarStoneSpot] in
            MacMonthJarGeo.stones(jar.stones, base: b)
        } ?? []
        let stoneStops: [Gradient.Stop] = [Gradient.Stop(color: Color(hex: 0xF6F4FF), location: 0),
                                           Gradient.Stop(color: Color(hex: 0xBDB8D8), location: 0.45),
                                           Gradient.Stop(color: Color(hex: 0x6E6890), location: 1)]
        return Canvas { ctx, _ in
            ctx.scaleBy(x: kk, y: kk)
            guard let topBand = visible.last else { return }
            for b in visible.reversed() {
                let on: Bool = picked == nil || picked == b.id
                let hex: UInt32 = MacMonthJarGeo.mix(b.hex, on ? 0 : 0.68, paper: paper)
                ctx.fill(MacMonthJarGeo.fillPath(b), with: .color(Color(hex: hex)))
            }
            var dots = ctx
            dots.clip(to: MacMonthJarGeo.fillPath(topBand))
            dots.fill(MacMonthJarGeo.lightSpeckles, with: .color(Color.white.opacity(0.5)))
            dots.fill(MacMonthJarGeo.darkSpeckles, with: .color(Color(hex: 0x1A1430, opacity: 0.26)))
            for b in visible.reversed() {
                let lit: Double = picked == b.id ? 1 : 0.35
                ctx.stroke(MacMonthJarGeo.edge(b), with: .color(Color.white.opacity(lit)), lineWidth: 3)
            }
            var st = ctx
            st.opacity = (picked == nil || picked == MacMonthJarGeo.billsId) ? 1 : 0.3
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
        let ghostText = Color(hex: paper ? 0x16201B : 0xF2F5F3)
        let gy: CGFloat? = ghostY
        let words: String = jar.live ? "\(jar.prevShort), day \(jar.day)" : jar.prevName
        return Canvas { ctx, _ in
            ctx.scaleBy(x: kk, y: kk)
            if let y = gy {
                var p = Path()
                p.move(to: CGPoint(x: 12, y: y))
                p.addLine(to: CGPoint(x: 254, y: y))
                ctx.stroke(p, with: .color(ghostLine), style: StrokeStyle(lineWidth: 2.5, dash: [7, 7]))
                let t = Text(words).font(.custom(GeistWeight.semibold.rawValue, fixedSize: 12 / max(kk, 0.3))).foregroundColor(ghostText)
                ctx.draw(t, at: CGPoint(x: 240, y: y - 5), anchor: .bottomTrailing)
            }
            ctx.stroke(MacMonthJarGeo.body, with: .color(edge), lineWidth: 3)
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

    private var ghostY: CGFloat? {
        guard let c = jar.compare, c > 0.005, sel == nil else { return nil }
        let y: CGFloat = MacMonthJarGeo.bottom - CGFloat(c / max(1, scale) * MacMonthJarGeo.fill)
        return max(MacMonthJarGeo.ghostTop, y)
    }

    /// The band under a point in the glass (x 12–254, y 74–448 in the box).
    private func band(at p: CGPoint, _ bands: [MacMonthJarBand]) -> String? {
        let x: CGFloat = p.x / k
        let y: CGFloat = p.y / k
        guard x >= 12, x <= 254, y >= 74, y <= MacMonthJarGeo.bottom else { return nil }
        return bands.first { $0.thick > 0.01 && y >= $0.top - 3 && y <= $0.top + $0.thick + 3 }?.id
    }

    // MARK: Chips

    /// The chips' centres in the box: the lowest at 422, 50 apart (closer when there are many).
    private func chipY(_ r: Int, _ n: Int) -> CGFloat {
        let gap: CGFloat = n > 1 ? min(50, 300 / CGFloat(n - 1)) : 50
        return (422 - CGFloat(n - 1 - r) * gap) * k
    }

    private func wires(_ rows: [MacMonthJarBand], paper: Bool) -> some View {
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
                p.move(to: CGPoint(x: MacMonthJarGeo.wireX * kk, y: my))
                p.addCurve(to: CGPoint(x: MacMonthJarGeo.chipX * kk, y: cy),
                           control1: CGPoint(x: 270 * kk, y: my), control2: CGPoint(x: 268 * kk, y: cy))
                var c = ctx
                c.opacity = (picked == nil || picked == b.id) ? 0.75 : 0.25
                c.stroke(p, with: .color(edge), lineWidth: max(1.2, 1.8 * kk))
                let d: CGFloat = 3.5 * kk
                let dot = Path(ellipseIn: CGRect(x: MacMonthJarGeo.wireX * kk - d, y: my - d, width: d * 2, height: d * 2))
                let fill: UInt32 = b.id == MacMonthJarGeo.billsId ? 0x8E8AA8 : b.hex
                c.fill(dot, with: .color(Color(hex: fill)))
                c.stroke(dot, with: .color(edge), lineWidth: 1)
            }
        }
    }

    private func chips(_ rows: [MacMonthJarBand], w: CGFloat, h: CGFloat) -> some View {
        let n: Int = rows.count
        let left: CGFloat = MacMonthJarGeo.chipX * k
        let cw: CGFloat = w - left
        let ch: CGFloat = max(28, min(46, h * 0.094, n > 1 ? (min(50, 300 / CGFloat(n - 1)) * k - 4) : 46))
        return ZStack(alignment: .topLeading) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { pair in
                chip(pair.element, width: cw, height: ch)
                    .position(x: left + cw / 2, y: chipY(pair.offset, n))
            }
        }
        .frame(width: w, height: h)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layers")
    }

    private func chip(_ b: MacMonthJarBand, width: CGFloat, height: CGFloat) -> some View {
        let on: Bool = sel == b.id
        return Button { onPick(b.id) } label: {
            HStack(spacing: 6) {
                Text(b.emoji).font(.system(size: small ? 16 : 19)).accessibilityHidden(true)
                Spacer(minLength: 2)
                Text(money.num(b.amount))
                    .font(.geist(small ? 14 : 16, .semibold))
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(Tok.text)
            .padding(.leading, 9).padding(.trailing, 12)
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(MKLook.fill))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(on ? MacMonthJarInk.picked : MKLook.line, lineWidth: on ? 2 : 1))
            .shadow(color: on ? MacMonthJarInk.pickedGlow : .clear, radius: 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .macRingHover(radius: 20)
        .help(on ? "Show the whole month" : "Show " + b.name)
        .accessibilityLabel("\(b.name), \(money.f(b.amount))")
        .accessibilityHint(on ? "Shows the whole month again" : "Shows this layer")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// "November, AED 13,000 in layers. Bills and debts 7,360, Groceries 2,310, …" (bottom up).
    private func label(_ bands: [MacMonthJarBand]) -> String {
        let parts: [String] = bands.filter { (b: MacMonthJarBand) -> Bool in b.amount > 0.005 }
            .map { (b: MacMonthJarBand) -> String in "\(b.name) \(money.num(b.amount))" }
        let head: String = "\(jar.name)\(jar.live ? " so far" : ""), \(money.f(jar.total)) in layers."
        return parts.isEmpty ? head : head + " " + parts.joined(separator: ", ")
    }
}

private struct MacJarBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let k: CGFloat = rect.width / MacMonthJarGeo.width
        return MacMonthJarGeo.body.applying(CGAffineTransform(scaleX: k, y: k)).offsetBy(dx: rect.minX, dy: rect.minY)
    }
}

/// The lilac lid (x 26–240, y 20–62, 13 corners, a line at 47 and 12 ridges).
private struct MacJarLidArt: View {
    var k: CGFloat

    var body: some View {
        Canvas { ctx, _ in
            ctx.scaleBy(x: k, y: k)
            let rect = Path(roundedRect: CGRect(x: 26, y: 20, width: 214, height: 42), cornerRadius: 13, style: .continuous)
            let stops: [Gradient.Stop] = [Gradient.Stop(color: MacMonthJarInk.lid[0], location: 0),
                                          Gradient.Stop(color: MacMonthJarInk.lid[1], location: 0.45),
                                          Gradient.Stop(color: MacMonthJarInk.lid[2], location: 1)]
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
private struct MacJarTagArt: View {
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

// MARK: The small jar

/// A shelf jar (".mj"): the lid (a live month's off and tilted), glass with the stripes bottom up
/// (the bills, then each layer's sand) on the shelf's one scale; `picked` lights its edge.
/// Decorative for VoiceOver: the button around it says what it is.
struct MacMonthJarMini: View {
    let jar: MonthJar
    let scale: Double
    let width: CGFloat
    let height: CGFloat
    var picked = false

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 17, bottomTrailingRadius: 17,
                                           topTrailingRadius: 13, style: .continuous)
        let glass = LinearGradient(stops: [Gradient.Stop(color: MacMonthJarInk.miniGlassA, location: 0),
                                           Gradient.Stop(color: MacMonthJarInk.miniGlassB, location: 0.45),
                                           Gradient.Stop(color: MacMonthJarInk.miniGlassC, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
        let lidW: CGFloat = width * 0.85
        let lidH: CGFloat = max(7, height * 0.11)
        return VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(LinearGradient(colors: MacMonthJarInk.lidMini, startPoint: .top, endPoint: .bottom))
                .frame(width: lidW, height: lidH)
                .rotationEffect(.degrees(jar.live ? 12 : 0))
                .offset(x: jar.live ? 12 : 0, y: jar.live ? -6 : 0)
            shape.fill(glass)
                .overlay { stripes.clipShape(shape) }
                .overlay { shape.stroke(picked ? MacMonthJarInk.picked : MacMonthJarInk.edge, lineWidth: 2) }
                .overlay {
                    if picked {
                        shape.stroke(MacMonthJarInk.picked, lineWidth: 2).padding(-2)
                    }
                }
                .shadow(color: picked ? MacMonthJarInk.pickedGlow : .clear, radius: 12)
                .frame(width: width, height: height)
        }
        .accessibilityHidden(true)
    }

    private var stripes: some View {
        var amounts: [Double] = [jar.billsTotal]
        var colors: [Color] = [MacMonthJarInk.bills]
        for l in jar.layers {
            amounts.append(l.amount)
            colors.append(MacMonthJarInk.sand(l.tone))
        }
        let s: Double = scale
        let values: [Double] = amounts
        let paints: [Color] = colors
        return Canvas { ctx, size in
            let hs: [Double] = MonthJarBuilder.heights(values, scale: s, height: Double(size.height) * 0.92, minimum: 3)
            var y: CGFloat = size.height
            for (i, t) in hs.enumerated() where t > 0 && i < paints.count {
                let top: CGFloat = y - CGFloat(t)
                ctx.fill(Path(CGRect(x: 0, y: top, width: size.width, height: y - top)), with: .color(paints[i]))
                ctx.fill(Path(CGRect(x: 0, y: top, width: size.width, height: 1.5)), with: .color(Color.white.opacity(0.4)))
                y = top
            }
        }
    }
}
