import SwiftUI

// Budget › Payday (Pay26Duo, Pay26DuoHalf, Pay26DuoDone, Pay26Fold, Pay26Up and their Paper twins).
//
// The numbers are `PaydayPlan` (Model/Payday.swift) from Budget's own month (`BudgetPayday`), so
// the jars, their order and the left over always match Budget (the left over is its bill buffer).
//
// Open Duo: the left pane, up to the hinge, has the title and pill ("💰 It’s in", "4 of 8",
// "✓ All set"), the coin with what's still to split inside the ring of jars (a slice each, faded
// once poured, then the left over), the payday and who was paid, and what's in the jars. The
// right pane: the 8 jars (4 across), then Hold to split it all (or pour the rest) with "or drag
// the coin onto a jar"; once every jar is full, where the left over goes (Debts, Studio, Keep it)
// and the bank checklist. Folded (rail) and upright (bottom bar): one column in the same order;
// upright shows Back beside the title.
//
// Pouring: tap the coin to fill the next jar, tap a jar to fill it (or take it back out), drag
// the coin onto a jar, or hold to fill the rest one after another (all at once with Reduce
// Motion). While it waits the coin floats 6 pt up and back every 4.5 s (not with Reduce Motion). Nothing moves money: it records the month's plan (see Model/Payday.swift). The rent
// jar's pour is the rent jar's 1st set-aside for the month (`rentIn`), and the left over going to
// the studio puts it away for the next studio cheque.
// Not on the boards: a short line under the left over choices saying what each one does, a
// "Move to the studio" line on the bank checklist when the left over went there, and a set-up
// card while no pay is set.
//
// Short (Fix28Pay): what came in is compared with the jars' total before anything splits. When
// the jars take more, the pill says "Short by 320", the coin frowns in a card over "In … / Jars …"
// and a striped bar (no payday and "in the jars" row then), the jars sit nearly full (88%) in
// their own colours in a "Tap a jar to trim it" card, the liquid dropping with each trim (− on
// the ones that can be trimmed, 🔒 on bills, rents and debts), and "Take 320 from Other", the glow
// button, stands where the hold button goes: nothing pours until it fits. A trim is for that payday only (`PaydayRecord.trim`); while
// nothing is poured yet, "Put it back" under the jars undoes it (not on the board). "All set"
// only once every jar is full and the pay covers them.

// MARK: Look

/// The Pay26 boards' colours that have no shared token.
enum PayInk {
    /// Each jar's colour (the same in both looks).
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

    /// The bottom of each jar's liquid while the pay is short (Fix28Pay's second stops).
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

    /// The left over's slice: #F2F5F3, Paper #9AA8A0.
    static let over = Color.dyn(0xF2F5F3, 0x9AA8A0)
    /// --zl: hairlines and the choice buttons' edge.
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    /// The jar's glass: 100° white .13 → .03 → .08; Paper white .75.
    static let glassA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.13, paper: 0.75)
    static let glassB = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.75)
    static let glassC = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 0.75)
    /// A full jar's edge: white .7, Paper #1B6B52.
    static let fullEdge = Color.dyn(0xFFFFFF, 0x1B6B52, night: 0.7, paper: 1)
    /// The lit choice (".lo [aria-pressed=true]"): #F6FFFA → #C8F3E1, ink #08110D in both looks.
    static let litA = Color(hex: 0xF6FFFA)
    static let litB = Color(hex: 0xC8F3E1)
    static let lime = Color(hex: 0xD8F59A)
    static let ink = Color(hex: 0x08110D)
    /// The coin's ink.
    static let coinInk = Color(hex: 0x0B1F17)
    /// --zm: small soft text under the numbers.
    static let sub = Color.dyn(0xA3ACA8, 0x56605B)
}

/// Sizes for each posture (Pay26Duo, Pay26Fold, Pay26Up).
struct PaySizes {
    /// The ring's box and the ring inside it.
    let box: CGFloat
    let ring: CGFloat
    /// The coin at its fullest.
    let coin: CGFloat
    /// A jar.
    let jarW: CGFloat
    let jarH: CGFloat
    let emoji: CGFloat
    let emojiBottom: CGFloat
    /// Between jars across.
    let gapX: CGFloat
    let hint: Bool

    static let duo = PaySizes(box: 396, ring: 388, coin: 288, jarW: 78, jarH: 92, emoji: 32, emojiBottom: 16, gapX: 10, hint: true)
    static let fold = PaySizes(box: 200, ring: 198, coin: 148, jarW: 70, jarH: 66, emoji: 25, emojiBottom: 9, gapX: 10, hint: false)
    static let up = PaySizes(box: 262, ring: 260, coin: 194, jarW: 92, jarH: 84, emoji: 32, emojiBottom: 16, gapX: 18, hint: true)
}

/// Where the jars are on screen (in `PayGeo.space`), for dropping the coin.
struct PayJarFrames: PreferenceKey {
    static let defaultValue: [PaydayJarKind: CGRect] = [:]
    static func reduce(value: inout [PaydayJarKind: CGRect], nextValue: () -> [PaydayJarKind: CGRect]) {
        value.merge(nextValue()) { (_: CGRect, new: CGRect) -> CGRect in new }
    }
}

/// Where the coin sits (in `PayGeo.space`).
struct PayCoinFrame: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let n = nextValue()
        if n != .zero { value = n }
    }
}

enum PayGeo {
    static let space = NamedCoordinateSpace.named("payday")
}

// MARK: The coin and the ring

/// One slice of the ring: from `start` to `end` degrees (0 at the top, clockwise), on a circle
/// 146/158 of the box's half width (the board's 316 viewBox).
struct PayArcShape: Shape {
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

/// The ring (".rng"): a 15/316 stroke per slice, 7° apart, round ends; a poured jar's slice
/// fades to .16.
struct PayRing: View {
    var arcs: [PaydayArc]
    var poured: Set<PaydayJarKind>
    var size: CGFloat
    var label: String
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let lw: CGFloat = size * 15 / 316
        ZStack {
            ForEach(arcs, id: \.id) { (a: PaydayArc) in
                let b: Double = a.from * 360 + 3.5
                let e: Double = max(a.to * 360 - 3.5, b + 0.5)
                PayArcShape(start: b, end: e)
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
        guard let k = PaydayJarKind(rawValue: id) else { return PayInk.over }
        return PayInk.jar(k)
    }

    private func faded(_ id: String) -> Bool {
        guard let k = PaydayJarKind(rawValue: id) else { return false }
        return poured.contains(k)
    }
}

/// The coin's face (178-unit box): two eyes, a smile (wider once every jar is full, a frown
/// while the pay is short), pink cheeks.
struct PayFace: View {
    var happy: Bool
    var sad: Bool = false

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

/// The coin (".pc"): a lime-to-cyan pearl with a face and what's still to split (top at 55%,
/// 20.5% of its size, semibold). `lifted` is the drag's bigger glow.
struct PayCoin: View {
    var size: CGFloat
    var amount: String
    var happy: Bool
    var lifted: Bool = false
    /// No glow or drop (a small coin on a card).
    var plain: Bool = false
    /// The pay is short (Fix28Pay): a warm peach coin that frowns.
    var short: Bool = false
    @Environment(\.colorScheme) private var scheme

    /// The pearl: lime to cyan; short, white to #FFE2C0 to #F5A76B.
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
        return Color(hex: paper ? 0x5AD2AA : 0xBEF5AA, opacity: lifted ? 0.75 : 0.5)
    }

    var body: some View {
        let paper = scheme == .light
        let font: CGFloat = max(10, size * 0.205)
        ZStack {
            Circle().fill(RadialGradient(stops: stops, center: UnitPoint(x: 0.4, y: 0.32), startRadius: 0,
                                         endRadius: size * 0.907))
            // inset 0 -14px 30px rgba(20,110,120,.35)
            Circle().fill(LinearGradient(colors: [Color(hex: 0x146E78, opacity: 0), Color(hex: 0x146E78, opacity: 0.3)],
                                         startPoint: UnitPoint(x: 0.5, y: 0.6), endPoint: .bottom))
            Circle().fill(RadialGradient(colors: [Color.white.opacity(0.98), Color.white.opacity(0)],
                                         center: UnitPoint(x: 0.32, y: 0.24), startRadius: 0, endRadius: size * 0.285))
            Circle().strokeBorder(Color.white.opacity(lifted ? 0.5 : 0.4), lineWidth: 6)
            PayFace(happy: happy, sad: short)
            Text(amount)
                .font(.geist(font, .semibold)).tracking(em: -0.045, size: font)
                .monospacedDigit()
                .foregroundStyle(PayInk.coinInk)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: size * 0.86)
                .offset(y: size * 0.1525)
        }
        .frame(width: size, height: size)
        .shadow(color: glow(paper), radius: lifted ? 45 : 35)
        .shadow(color: plain ? .clear : Color.black.opacity(paper ? 0.22 : 0.7), radius: lifted ? 30 : 23, y: lifted ? 40 : 26)
    }
}

/// The waiting coin's float (Pay26 ".pc": 6 pt up and back over 4.5 s, ease in and out). Off
/// with Reduce Motion, while dragging and once every jar is full.
private struct PayFloat: ViewModifier {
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

/// The short bar (Fix28Pay ".gap .ln"): 18 tall and round, striped warm past what came in
/// (115°, 7 on 7 off), lime to cyan up to `fraction`.
struct PayShortBar: View {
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
                Capsule().fill(Way25Ink.okGradient).frame(width: fill)
            }
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

// MARK: A jar

/// The badge on a jar while the pay is short (Fix28Pay ".mns", ".lkk").
enum PayTrimMark {
    /// − : tap to take up to 100 off.
    case minus
    /// 🔒 : bills, rents and debts stay whole.
    case lock
}

/// A jar (".pj .pb"): a 9pt neck 12 in from the sides, the glass body (18 / 26 corners, 2pt
/// edge) with the liquid at 84% once poured, the emoji, and the ✓ badge at the top right (− or
/// 🔒 instead while the pay is short).
struct PayJarGlyph: View {
    var kind: PaydayJarKind
    var filled: Bool
    var over: Bool
    var sizes: PaySizes
    var mark: PayTrimMark? = nil
    /// While the pay is short (Fix28Pay): how full the jar shows (0…1), nearly full (0.88) and
    /// lower with each trim, in its own colours. Nil: empty glass, or full once poured.
    var level: Double? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce

    /// The liquid's height in a body `h` tall.
    private func liquid(_ h: CGFloat) -> CGFloat {
        if let level { return h * CGFloat(max(0, min(1, level))) }
        return filled ? h * 0.84 : 0
    }

    private var liquidFill: LinearGradient {
        let c = PayInk.jar(kind)
        let bottom: Color = level == nil ? c.opacity(0.69) : PayInk.deep(kind)
        return LinearGradient(colors: [c, bottom], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        let paper = scheme == .light
        let glass = UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 26, bottomTrailingRadius: 26,
                                           topTrailingRadius: 18, style: .continuous)
        let edge: Color = over ? PayInk.lime : (filled ? PayInk.fullEdge : Way25Ink.edge)
        let bodyH: CGFloat = sizes.jarH - 7
        ZStack(alignment: .top) {
            glass
                .fill(LinearGradient(stops: [Gradient.Stop(color: PayInk.glassA, location: 0),
                                             Gradient.Stop(color: PayInk.glassB, location: 0.45),
                                             Gradient.Stop(color: PayInk.glassC, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(liquidFill)
                        .frame(height: liquid(bodyH))
                }
                .clipShape(glass)
                .overlay { glass.stroke(edge, lineWidth: 2) }
                .shadow(color: glowColor(paper), radius: glowRadius(paper), y: filled && paper ? 8 : 0)
                .frame(height: bodyH)
                .padding(.top, 7)
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.12))
                .overlay { RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Way25Ink.edge, lineWidth: 1.5) }
                .frame(height: 9)
                .padding(.horizontal, 12)
            Text(kind.emoji).font(.system(size: sizes.emoji))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, sizes.emojiBottom)
        }
        .frame(maxWidth: sizes.jarW)
        .frame(height: sizes.jarH)
        .overlay(alignment: .topTrailing) {
            if let mark {
                trimBadge(mark)
            } else if filled {
                Text("✓").font(.geist(12, .semibold)).foregroundStyle(PayInk.lime)
                    .frame(width: 25, height: 25)
                    .background(Circle().fill(PayInk.ink))
                    .overlay { Circle().strokeBorder(PayInk.lime, lineWidth: 2) }
                    .offset(x: 5, y: 1)
                    .transition(.opacity)
            }
        }
        .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9), value: filled)
        .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: level)
        .accessibilityHidden(true)
    }

    /// ".mns": 28pt, the warm gradient, a 20pt − (Geist has no bold here: semibold); ".lkk": 24pt, the page colour, a thin
    /// edge and 🔒.
    @ViewBuilder
    private func trimBadge(_ m: PayTrimMark) -> some View {
        switch m {
        case .minus:
            Text("−").font(.geist(20, .semibold)).foregroundStyle(Way25Ink.warnText)
                .frame(width: 28, height: 28)
                .background(Circle().fill(LinearGradient(colors: [Way25Ink.warnA, Way25Ink.warnB],
                                                         startPoint: .top, endPoint: .bottom)))
                .offset(x: 8, y: -7)
                .transition(.opacity)
        case .lock:
            Text("🔒").font(.system(size: 12))
                .frame(width: 24, height: 24)
                .background(Circle().fill(Way25Ink.page))
                .overlay { Circle().strokeBorder(PayInk.line, lineWidth: 1.5) }
                .offset(x: 5, y: -7)
                .transition(.opacity)
        }
    }

    private func glowColor(_ paper: Bool) -> Color {
        if over { return PayInk.lime.opacity(0.6) }
        guard filled else { return .clear }
        return paper ? Color(hex: 0x163C32, opacity: 0.5) : Color(hex: 0xAAF0CD, opacity: 0.32)
    }

    private func glowRadius(_ paper: Bool) -> CGFloat {
        if over { return 17 }
        guard filled else { return 0 }
        return paper ? 7 : 13
    }
}

// MARK: Page

/// Budget › Payday.
@MainActor
struct PaydayView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The coin's drag: how far it has moved (nil: not dragging).
    @State private var drag: CGSize?
    /// The jar under the dragged coin.
    @State private var over: PaydayJarKind?
    @State private var jarFrames: [PaydayJarKind: CGRect] = [:]
    @State private var coinFrame: CGRect = .zero
    /// Hold to split: the jars filling one after another.
    @State private var pourTask: Task<Void, Never>?
    @State private var drops = 0

    private var wide: Bool { router.isWide && !halfPane }
    private var sizes: PaySizes {
        if wide { return .duo }
        return railShown ? .fold : .up
    }

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
                    .task(id: "\(Payday.day(L.household))-\(Payday.hasPay(L.household))-\(PaydayReminder.stamp(L))") {
                        await PaydayReminder.refresh(L)
                    }
            } else {
                Color.clear
            }
        }
        .onDisappear { pourTask?.cancel() }
    }

    /// Everything the page needs about this payday.
    private struct Now {
        let plan: PaydayPlan
        let payday: String
        let key: String
        let record: PaydayRecord
        let poured: Set<PaydayJarKind>
        var done: Bool { plan.isDone(poured) }
        var toSplit: Double { plan.toSplit(poured) }
        /// The jars (as trimmed this month) take more than came in: nothing pours until it fits.
        var short: Bool { plan.isShort }
        /// Every jar is full and the pay covers them.
        var allSet: Bool { plan.isAllSet(poured) }
    }

    private func now(_ L: Ledger) -> Now {
        let h = L.household
        let payday = Payday.current(today: L.todayIso, h)
        let key = Payday.key(payday, h)
        let rec = Payday.record(h, key: key)
        // This month's trims (when the pay was short) come off Budget's amounts here only.
        let plan = PaydayPlan(BudgetPayday.input(L)).trimmed(rec.trim)
        let poured = Payday.poured(plan, record: rec, rentPut: Payday.rentPut(h, key: key))
        return Now(plan: plan, payday: payday, key: key, record: rec, poured: poured)
    }

    private func page(_ L: Ledger) -> some View {
        let n = now(L)
        let hasPay = Payday.hasPay(L.household)
        return Way25Panes(title: "Payday", cap: router.backTitle) {
            if hasPay { pill(L, n) }
        } left: {
            if hasPay {
                if n.short {
                    // No payday and "0 in the jars" row while short, so the button fits folded.
                    shortCard(L, n).rise(0)
                } else {
                    coinBlock(L, n).rise(0)
                    under(L, n).rise(1)
                }
            } else {
                setupCard.rise(0)
            }
        } right: {
            if hasPay {
                jarSection(L, n).rise(1).padding(.top, 2)
                if n.plan.jars.isEmpty {
                    emptyCard.rise(2)
                } else if n.short {
                    takeBlock(L, n).rise(2).padding(.top, 6)
                } else if !n.done {
                    holdBlock(L, n).rise(2).padding(.top, 6)
                } else {
                    leftCard(L, n).rise(2)
                    bankCard(L, n).rise(3)
                }
            }
        }
        // Fix 27: green while the pay covers the jars (Pay26Duo), amber while it's short (Fix28Pay).
        .environment(\.pageGlow, hasPay && n.short ? PageGlow.payShort : PageGlow.payOnTrack)
        .coordinateSpace(PayGeo.space)
        .onPreferenceChange(PayJarFrames.self) { v in jarFrames = v }
        .onPreferenceChange(PayCoinFrame.self) { v in coinFrame = v }
        .overlay(alignment: .topLeading) {
            if let d = drag {
                ghost(L, n, d)
            }
        }
        .sensoryFeedback(.success, trigger: drops)
    }

    // MARK: Header and left pane

    /// ".zok": "💰 It’s in" ("It all fits" once a trim made it fit), "4 of 8", "✓ All set" (only
    /// once every jar is full and the pay covers them); ".zwarn": "Short by 320".
    private func pill(_ L: Ledger, _ n: Now) -> some View {
        let total = n.plan.jars.count
        let count = n.plan.count(n.poured)
        let gap: Double = n.plan.short
        let fresh: String = n.plan.cutTotal >= 0.5 ? "It all fits" : "💰 It’s in"
        let freshSay: String = n.plan.cutTotal >= 0.5 ? "It all fits: the pay covers every jar" : "Your pay is in"
        let text: String
        let say: String
        if n.short {
            text = "Short by \(L.money.num(gap))"
            say = "Short by \(L.money.f(gap)): the jars take more than came in"
        } else if n.allSet {
            text = "✓ All set"
            say = "All set"
        } else {
            text = count > 0 ? "\(count) of \(total)" : fresh
            say = count > 0 ? "\(count) of \(total) jars filled" : freshSay
        }
        return Text(text)
            .font(.geist(13, .semibold))
            .foregroundStyle(n.short ? Way25Ink.warnText : PayInk.ink)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(n.short ? Way25Ink.warnGradient : Way25Ink.okGradient))
            .contentTransition(.opacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say)
    }

    /// The coin inside the ring (".coinw": 396 / 200 / 262 tall, the ring 388 / 198 / 260), scaled
    /// down when the pane is narrower.
    private func coinBlock(_ L: Ledger, _ n: Now) -> some View {
        let s = sizes
        return GeometryReader { g in
            let k: CGFloat = min(1, g.size.width / s.box)
            ZStack {
                PayRing(arcs: n.plan.arcs(), poured: n.poured, size: s.ring * k, label: ringLabel(L, n))
                coin(L, n, scale: k)
            }
            .frame(width: g.size.width, height: s.box * k)
        }
        .frame(height: s.box)
        .padding(.bottom, 12)
    }

    /// The short coin's size (Fix28Pay "--fz": 260 / 88 / 106).
    private var shortCoin: CGFloat {
        if wide { return 260 }
        return railShown ? 88 : 106
    }

    /// While the pay is short (Fix28Pay ".fc2"): the coin frowning in a card, what came in and
    /// what the jars take, and the bar (lime to cyan up to what came in, striped past it).
    private func shortCard(_ L: Ledger, _ n: Now) -> some View {
        let m = L.money
        let d: CGFloat = shortCoin
        let income: Double = n.plan.income
        let need: Double = n.plan.planned
        // At most 94% so the striped part always shows.
        let frac: Double = need > 0 ? max(0, min(0.94, income / need)) : 1
        let say: String = "\(m.f(income)) came in, the jars need \(m.f(need))"
        return VStack(spacing: 0) {
            GeometryReader { g in
                PayCoin(size: min(d, g.size.width), amount: "", happy: false, plain: !wide, short: true)
                    .modifier(PayFloat(on: !reduce))
                    .frame(width: g.size.width, height: d)
            }
            .frame(height: d)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Short by \(m.f(n.plan.short))")
            .accessibilityAddTraits(.isImage)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Text("In").font(.geist(14)).foregroundStyle(PayInk.sub)
                        Text(m.num(income)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        Text("Jars").font(.geist(14)).foregroundStyle(PayInk.sub)
                        Text(m.num(need)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                            .contentTransition(.numericText())
                    }
                }
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.8)
                PayShortBar(fraction: frac)
                    .animation(reduce ? nil : Motion.tint, value: frac)
            }
            .padding(.top, 14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background { GlassCardBackground(radius: 34) }
        .animation(reduce ? nil : Motion.tint, value: need)
    }

    private func coinSize(_ n: Now, scale: CGFloat) -> CGFloat {
        let r = Payday.coinScale(toSplit: n.toSplit, income: n.plan.income)
        return sizes.coin * CGFloat(r) * scale
    }

    /// The coin in its place: tap to fill the next jar, drag it onto a jar.
    private func coin(_ L: Ledger, _ n: Now, scale: CGFloat) -> some View {
        let d: CGFloat = coinSize(n, scale: scale)
        let amount: String = L.money.num(n.toSplit)
        return PayCoin(size: d, amount: amount, happy: n.done)
            .opacity(drag == nil ? 1 : 0.02)
            .background {
                GeometryReader { g in
                    Color.clear.preference(key: PayCoinFrame.self, value: g.frame(in: PayGeo.space))
                }
            }
            // Floats while it waits (after the frame is measured, so drops aren't thrown off).
            .modifier(PayFloat(on: !reduce && !n.done && drag == nil))
            .contentShape(Circle())
            .onTapGesture { pourNext(L, n) }
            .highPriorityGesture(dragGesture(L, n), including: n.done ? .subviews : .all)
            .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5), value: d)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(coinLabel(L, n))
            .accessibilityHint(coinHint(n))
            .accessibilityAddTraits(n.done ? [] : .isButton)
            .accessibilityAction { pourNext(L, n) }
    }

    private func dragGesture(_ L: Ledger, _ n: Now) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: PayGeo.space)
            .onChanged { (v: DragGesture.Value) in
                drag = v.translation
                let hit: PaydayJarKind? = jarAt(v.location)
                if hit != over {
                    if reduce { over = hit } else { withAnimation(Motion.bounce) { over = hit } }
                }
            }
            .onEnded { (v: DragGesture.Value) in
                let hit: PaydayJarKind? = jarAt(v.location)
                drag = nil
                over = nil
                if let k = hit, !n.poured.contains(k), n.plan.has(k) {
                    pour(k, L, n)
                    drops += 1
                }
            }
    }

    private func jarAt(_ p: CGPoint) -> PaydayJarKind? {
        for (k, r) in jarFrames where r.contains(p) { return k }
        return nil
    }

    /// The coin following the finger, over both panes.
    private func ghost(_ L: Ledger, _ n: Now, _ d: CGSize) -> some View {
        let size: CGFloat = coinFrame.width
        return PayCoin(size: size, amount: L.money.num(n.toSplit), happy: n.done, lifted: true)
            .position(x: coinFrame.midX + d.width, y: coinFrame.midY + d.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// ".under": the payday ("Fri, Dec 25", 24pt) and who was paid; what's in the jars.
    private func under(_ L: Ledger, _ n: Now) -> some View {
        let inJars: Double = n.plan.inJars(n.poured)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Payday.dayTitle(n.payday)).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                    .monospacedDigit()
                Text(Payday.paidLine(L.household)).font(.geist(12)).foregroundStyle(PayInk.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(L.money.num(inJars)).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("in the jars").font(.geist(12)).foregroundStyle(PayInk.sub)
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(L.money.f(inJars)) in the jars")
        }
        .foregroundStyle(Tok.text)
        .padding(.horizontal, 4)
        .animation(reduce ? nil : Motion.tint, value: inJars)
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Set your pay")
            Text("Add your monthly pay and the day it comes in. On that day your pay pours into the jars Budget plans.")
                .font(.geist(15)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            GlowButton("Set your pay", kind: .primary, compact: true) { router.form = .pay(store.me) }
                .padding(.top, 14)
        }
        .glassCard(padding: 20)
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Nothing to pour yet")
            Text("Give your bills and budget limits a place on Budget, and they show here as jars.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .glassCard(padding: 16)
    }

    // MARK: Jars

    /// The jars; while the pay is short they sit in a card under "Tap a jar to trim it"
    /// (Fix28Pay). "Put it back" follows when something was trimmed and nothing is poured yet.
    @ViewBuilder
    private func jarSection(_ L: Ledger, _ n: Now) -> some View {
        if n.short {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Tap a jar to trim it")
                    .padding(.horizontal, 4)
                    .padding(.bottom, 16)
                jarGrid(L, n)
                trimLine(L, n, top: 8)
            }
            .padding(.top, 16).padding(.horizontal, 14).padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 34) }
        } else {
            VStack(spacing: 0) {
                jarGrid(L, n)
                trimLine(L, n, top: 10)
            }
        }
    }

    /// "320 taken off this month · Put it back": the trims go back (the month may be short
    /// again). Only while nothing is poured, so what's in the jars never changes under them.
    @ViewBuilder
    private func trimLine(_ L: Ledger, _ n: Now, top: CGFloat) -> some View {
        let m = L.money
        let total: Double = n.plan.cutTotal
        if total >= 0.5 && n.plan.count(n.poured) == 0 {
            Button {
                store.removeHouseholdFields(["paydayLog.\(n.key).trim"])
            } label: {
                HStack(spacing: 6) {
                    Text("\(m.num(total)) taken off this month").font(.geist(13)).foregroundStyle(PayInk.sub)
                    Text("Put it back").font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(m.f(total)) taken off the jars this month")
            .accessibilityHint("Puts it back. Budget's limits never changed.")
            .accessibilityAddTraits(.isButton)
            .padding(.top, top)
        }
    }

    /// ".pjs": 4 across, 14 down and 10 across apart (18 across upright).
    private func jarGrid(_ L: Ledger, _ n: Now) -> some View {
        let s = sizes
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: s.gapX, alignment: .top), count: 4)
        return LazyVGrid(columns: cols, alignment: .center, spacing: 14) {
            ForEach(n.plan.jars) { (j: PaydayJar) in
                jarCell(L, n, j)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jars")
    }

    private func jarCell(_ L: Ledger, _ n: Now, _ j: PaydayJar) -> some View {
        let filled: Bool = n.poured.contains(j.kind)
        let isOver: Bool = over == j.kind
        let m = L.money
        // Short: a tap takes up to 100 off (bills, rents and debts are locked).
        let step: Double = n.plan.trimStep(j.kind)
        let mark: PayTrimMark? = n.short ? (j.kind.locked ? .lock : (step > 0 ? .minus : nil)) : nil
        // Short: nearly full (88%), lower by what was trimmed off this month.
        let whole: Double = j.amount + n.plan.cut(j.kind)
        let level: Double? = n.short ? (whole >= 0.5 ? 0.88 * j.amount / whole : 0) : nil
        return Button {
            if n.short {
                if step > 0 { trim(j.kind, step, n) }
            } else if filled {
                takeOut(j.kind, L, n)
            } else {
                pour(j.kind, L, n)
            }
        } label: {
            VStack(spacing: 0) {
                PayJarGlyph(kind: j.kind, filled: filled, over: isOver, sizes: sizes, mark: mark, level: level)
                Text(m.num(j.amount)).font(.geist(16, .semibold)).tracking(em: -0.02, size: 16)
                    .monospacedDigit()
                    .foregroundStyle(Tok.text)
                    .padding(.top, 8)
                Text(j.kind.name).font(.geist(12)).foregroundStyle(PayInk.sub)
                    .padding(.top, 3)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .scaleEffect(isOver && !reduce ? 1.09 : 1)
        .background {
            GeometryReader { g in
                Color.clear.preference(key: PayJarFrames.self, value: [j.kind: g.frame(in: PayGeo.space)])
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(jarLabel(L, n, j, filled: filled))
        .accessibilityHint(jarHint(L, n, j, filled: filled))
        .accessibilityAddTraits(jarTraits(n, j, filled: filled))
    }

    private func jarLabel(_ L: Ledger, _ n: Now, _ j: PaydayJar, filled: Bool) -> String {
        let m = L.money
        let cut: Double = n.plan.cut(j.kind)
        var out: String = "\(j.kind.name), \(m.f(j.amount))"
        if cut >= 0.5 { out += ", \(m.f(cut)) taken off this month" }
        if filled { out += ", filled" }
        if n.short && j.kind.locked { out += ", stays whole" }
        return out
    }

    private func jarHint(_ L: Ledger, _ n: Now, _ j: PaydayJar, filled: Bool) -> String {
        if n.short {
            let step: Double = n.plan.trimStep(j.kind)
            return step > 0 ? "Takes \(L.money.f(step)) off, for this month only" : ""
        }
        return filled ? "Takes it back out" : "Fills it"
    }

    private func jarTraits(_ n: Now, _ j: PaydayJar, filled: Bool) -> AccessibilityTraits {
        if n.short {
            guard n.plan.trimStep(j.kind) > 0 else { return filled ? .isSelected : [] }
            return filled ? [.isButton, .isSelected] : .isButton
        }
        return filled ? [.isButton, .isSelected] : .isButton
    }

    // MARK: Hold

    /// Hold to split it all (or pour the rest), and "or drag the coin onto a jar" (not folded).
    private func holdBlock(_ L: Ledger, _ n: Now) -> some View {
        let started: Bool = n.plan.count(n.poured) > 0
        let title: String = started ? "Hold to pour the rest" : "Hold to split it all"
        return VStack(spacing: 12) {
            HoldButton(title, doneTitle: title, done: false, kind: .primary, full: true,
                       voiceLabel: "Fill every jar as usual", height: 56) {
                pourAll(L, n)
            }
            if sizes.hint {
                Text("or drag the coin onto a jar").font(.geist(13)).foregroundStyle(PayInk.sub)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
        }
    }

    /// While short (Fix28Pay): "Take 320 from Other" (or "Take 200 from Other and 120 from
    /// Weekly") where the hold button goes, and "Bills, rents and debts stay whole". When the
    /// locked jars alone take more than came in, trimming can't fix it: a line says so instead.
    @ViewBuilder
    private func takeBlock(_ L: Ledger, _ n: Now) -> some View {
        let m = L.money
        let takes: [PaydayTake] = n.plan.cover()
        if takes.isEmpty {
            Text("Bills, rents and debts stay whole, and they alone take more than came in. Lower one on Budget to make it fit.")
                .font(.geist(14)).foregroundStyle(PayInk.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
        } else {
            let line: String = Payday.takeLine(takes) { (v: Double) -> String in m.num(v) }
            VStack(spacing: 6) {
                GlowButton(line, kind: .primary, full: true, height: 56, fontSize: 16) { take(takes, n) }
                    .accessibilityHint("For this month only. Budget's limits stay as they are.")
                Text("Bills, rents and debts stay whole").font(.geist(14)).foregroundStyle(PayInk.sub)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Done

    /// "LEFT OVER · 5,513" and the three places it can go.
    private func leftCard(_ L: Ledger, _ n: Now) -> some View {
        let m = L.money
        let left: Double = n.plan.leftOver
        let options: [PaydayLeft] = leftOptions(L, n)
        // Never short here: a short month shows the trim instead, until it fits.
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Left over · \(m.num(max(0, left)))")
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { (c: PaydayLeft) in
                    leftButton(c, on: n.record.leftChoice == c) { pickLeft(c, L, n) }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Where the left over money goes")
            Text(leftNote(L, n)).font(.geist(13)).foregroundStyle(PayInk.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// ".lo button": 72 tall, 22 corners, the emoji (26) over the name (14pt semibold); lit
    /// when picked.
    private func leftButton(_ c: PaydayLeft, on: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button(action: action) {
            VStack(spacing: 6) {
                Text(leftEmoji(c)).font(.system(size: 26)).accessibilityHidden(true)
                Text(leftName(c)).font(.geist(14, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(on ? PayInk.ink : Tok.text)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background {
                if on {
                    shape.fill(LinearGradient(colors: [PayInk.litA, PayInk.litB], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(hex: 0x96F0C8, opacity: 0.35), radius: 11)
                } else {
                    shape.fill(Way25Ink.faint)
                        .overlay { shape.strokeBorder(PayInk.line, lineWidth: 1.5) }
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(leftName(c))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func leftEmoji(_ c: PaydayLeft) -> String {
        switch c {
        case .debt: return "💳"
        case .studio: return "🏗️"
        case .keep: return "🫙"
        }
    }

    private func leftName(_ c: PaydayLeft) -> String {
        switch c {
        case .debt: return "Debts"
        case .studio: return "Studio"
        case .keep: return "Keep it"
        }
    }

    /// Debts when there are any, Studio when a cheque still needs money, and always Keep it (a
    /// choice already made stays offered).
    private func leftOptions(_ L: Ledger, _ n: Now) -> [PaydayLeft] {
        var out: [PaydayLeft] = []
        let choice = n.record.leftChoice
        if !L.allDebts.isEmpty || choice == .debt { out.append(.debt) }
        if studioTarget(L) != nil || choice == .studio { out.append(.studio) }
        out.append(.keep)
        return out
    }

    private func leftNote(_ L: Ledger, _ n: Now) -> String {
        let m = L.money
        switch n.record.leftChoice {
        case .debt:
            return "Planned for your debts. Pay it from Debts when you're ready; nothing moves on its own."
        case .studio:
            let add: Double = n.record.studioAdd ?? 0
            let name: String = studioName(L, id: n.record.studioId)
            return "\(m.f(add)) put away for \(name). It counts as this month's put-away."
        case .keep:
            return "It stays in the bill buffer, for a bill that comes in higher."
        }
    }

    /// The bank checklist (".bnk"): the transfers to make in your bank yourself, ticked off here.
    @ViewBuilder
    private func bankCard(_ L: Ledger, _ n: Now) -> some View {
        let lines = Payday.bankLines(n.plan, record: n.record)
        if !lines.isEmpty {
            VStack(spacing: 0) {
                ForEach(lines.indices, id: \.self) { (i: Int) in
                    bankRow(L, n, id: lines[i].id, title: lines[i].title, amount: lines[i].amount, first: i == 0)
                }
            }
            .padding(.vertical, 4).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 34) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("To move in your bank")
        }
    }

    private func bankRow(_ L: Ledger, _ n: Now, id: String, title: String, amount: Double, first: Bool) -> some View {
        let on: Bool = n.record.ticked(id)
        return Button {
            store.updateHousehold(["paydayLog.\(n.key).bank.\(id)": !on])
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    if on {
                        Circle().fill(Way25Ink.tickGradient)
                        Text("✓").font(.geist(14, .semibold)).foregroundStyle(PayInk.ink)
                    } else {
                        Circle().strokeBorder(Way25Ink.edge, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                    }
                }
                .frame(width: 28, height: 28)
                Text(title).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text(L.money.num(amount)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .monospacedDigit().lineLimit(1)
            }
            .frame(minHeight: 46)
            .overlay(alignment: .top) {
                if !first { Rectangle().fill(PayInk.line).frame(height: 1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(L.money.f(amount))\(on ? ", done" : "")")
        .accessibilityHint(on ? "Marks it not done" : "Tick it once you've moved it in your bank. Twofold doesn't move money.")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Words

    private func ringLabel(_ L: Ledger, _ n: Now) -> String {
        let m = L.money
        let parts: [String] = n.plan.jars.map { (j: PaydayJar) -> String in "\(j.kind.name) \(m.num(j.amount))" }
        let joined: String = parts.joined(separator: ", ")
        return "How the pay splits: \(joined), left over \(m.num(n.plan.leftOver))"
    }

    private func coinLabel(_ L: Ledger, _ n: Now) -> String {
        let m = L.money
        if n.done { return "\(m.f(n.toSplit)) left over" }
        return "\(m.f(n.toSplit)) still to split"
    }

    private func coinHint(_ n: Now) -> String {
        guard let next = n.plan.next(n.poured) else { return "" }
        return "Pours into \(next.kind.name). You can also drag it onto a jar."
    }

    // MARK: Studio

    /// The studio cheque the left over would go to: the next one still needing money.
    private func studioTarget(_ L: Ledger) -> StudioRow? {
        let rows = StudioPlan.rows(L.household, today: L.todayIso)
        guard let r = StudioPlan.next(rows), r.left >= 0.5 else { return nil }
        return r
    }

    private func studioName(_ L: Ledger, id: String?) -> String {
        let rows = StudioPlan.rows(L.household, today: L.todayIso)
        guard let r = rows.first(where: { $0.id == id }) else { return "the studio" }
        return "cheque \(r.number) of \(r.count)"
    }

    // MARK: Writing (the plan only; no money moves)

    /// The fields that fill one jar: the rent jar puts the month's share into the rent jar; the
    /// others are ticked in the payday's record.
    private func pourFields(_ k: PaydayJarKind, _ n: Now) -> [AnyHashable: Any] {
        if k == .rent { return ["rentIn.\(n.key)": n.plan.amount(.rent)] }
        return ["paydayLog.\(n.key).jars.\(k.rawValue)": true]
    }

    private func pour(_ k: PaydayJarKind, _ L: Ledger, _ n: Now) {
        guard !n.short, n.plan.has(k), !n.poured.contains(k) else { return }
        store.updateHousehold(pourFields(k, n))
    }

    private func pourNext(_ L: Ledger, _ n: Now) {
        guard let next = n.plan.next(n.poured) else { return }
        pour(next.kind, L, n)
    }

    /// Short: takes `amount` off a jar for this month (added to what it already had off).
    private func trim(_ k: PaydayJarKind, _ amount: Double, _ n: Now) {
        take([PaydayTake(kind: k, amount: amount)], n)
    }

    /// Short: "Take …" writes each jar's trim into the payday's record; Budget's limits stay.
    private func take(_ takes: [PaydayTake], _ n: Now) {
        guard n.short else { return }
        let after: [PaydayJarKind: Double] = Payday.trimAfter(n.plan, takes: takes)
        var f: [AnyHashable: Any] = [:]
        for (k, v) in after { f["paydayLog.\(n.key).trim.\(k.rawValue)"] = v }
        store.updateHousehold(f)
    }

    /// Takes a jar back out. When the left over had gone to the studio, that goes back too (the
    /// left over is picked again once every jar is full).
    private func takeOut(_ k: PaydayJarKind, _ L: Ledger, _ n: Now) {
        var f: [AnyHashable: Any] = [:]
        if k == .rent {
            f["rentIn.\(n.key)"] = 0.0
        } else {
            f["paydayLog.\(n.key).jars.\(k.rawValue)"] = false
        }
        if n.record.leftChoice == .studio {
            f.merge(studioTakeBackFields(L, n)) { (_: Any, new: Any) -> Any in new }
            f["paydayLog.\(n.key).left"] = PaydayLeft.keep.rawValue
        }
        store.updateHousehold(f)
    }

    /// Fills every jar still empty: one after another (.42s apart), or all at once with Reduce
    /// Motion.
    private func pourAll(_ L: Ledger, _ n: Now) {
        pourTask?.cancel()
        let rest: [PaydayJar] = n.plan.remaining(n.poured)
        guard !n.short, !rest.isEmpty else { return }
        if reduce {
            var f: [AnyHashable: Any] = [:]
            for j in rest { f.merge(pourFields(j.kind, n)) { (_: Any, new: Any) -> Any in new } }
            store.updateHousehold(f)
            return
        }
        let fields: [[AnyHashable: Any]] = rest.map { (j: PaydayJar) -> [AnyHashable: Any] in pourFields(j.kind, n) }
        let s = store
        pourTask = Task { @MainActor in
            for (i, f) in fields.enumerated() {
                if Task.isCancelled { return }
                if i > 0 { try? await Task.sleep(for: .milliseconds(420)) }
                if Task.isCancelled { return }
                s.updateHousehold(f)
            }
        }
    }

    /// Takes back what the left over put away for the studio.
    private func studioTakeBackFields(_ L: Ledger, _ n: Now) -> [AnyHashable: Any] {
        let r = n.record
        guard let id = r.studioId, let ym = r.studioYm, let added = r.studioAdd, added >= 0.5 else { return [:] }
        let existing: Double = L.household.studio?[id]?.put?[ym] ?? 0
        return ["studio.\(id).put.\(ym)": Payday.studioTakeBack(existing: existing, added: added),
                "paydayLog.\(n.key).studioAdd": 0.0]
    }

    private func pickLeft(_ c: PaydayLeft, _ L: Ledger, _ n: Now) {
        let r = n.record
        guard c != r.leftChoice else { return }
        var f: [AnyHashable: Any] = [:]
        // What the studio had from this payday goes back first.
        var back: (path: String, value: Double)? = nil
        if r.leftChoice == .studio, let id = r.studioId, let ym = r.studioYm, let added = r.studioAdd, added >= 0.5 {
            let existing: Double = L.household.studio?[id]?.put?[ym] ?? 0
            let value: Double = Payday.studioTakeBack(existing: existing, added: added)
            back = (path: "studio.\(id).put.\(ym)", value: value)
            f["studio.\(id).put.\(ym)"] = value
            f["paydayLog.\(n.key).studioAdd"] = 0.0
        }
        let left: Double = max(0, n.plan.leftOver)
        f["paydayLog.\(n.key).left"] = c.rawValue
        f["paydayLog.\(n.key).leftAmt"] = left
        if c == .studio, let row = studioTarget(L) {
            let ym = String(n.payday.prefix(7))
            let path = "studio.\(row.id).put.\(ym)"
            let add: Double = Payday.studioAdd(leftOver: left, chequeLeft: row.left)
            let existing: Double = back?.path == path ? (back?.value ?? 0) : (row.cheque.put?[ym] ?? 0)
            f[path] = Payday.studioPut(existing: existing, add: add)
            f["paydayLog.\(n.key).studioId"] = row.id
            f["paydayLog.\(n.key).studioYm"] = ym
            f["paydayLog.\(n.key).studioAdd"] = add
        }
        store.updateHousehold(f)
    }
}

// MARK: Today

/// Today, on payday only: "It’s payday", what's in and Split it (opens the page; Back returns
/// to Today). While the pay is short: "… short by 320, trim a jar to split" and a frowning coin.
/// Only once every jar is full and the pay covers them: "Payday · all set" and what's left over.
@MainActor
struct TodayPaydayCard: View {
    var L: Ledger
    @Environment(Router.self) private var router

    var body: some View {
        let h = L.household
        let m = L.money
        let key = Payday.key(L.todayIso, h)
        let rec = Payday.record(h, key: key)
        let plan = PaydayPlan(BudgetPayday.input(L)).trimmed(rec.trim)
        let poured = Payday.poured(plan, record: rec, rentPut: Payday.rentPut(h, key: key))
        let done: Bool = plan.isAllSet(poured)
        let short: Bool = plan.isShort
        let count: Int = plan.count(poured)
        let title: String = done ? "Payday · all set" : "It’s payday"
        let sub: String
        if short {
            sub = "\(m.f(plan.income)) is in · short by \(m.f(plan.short)), trim a jar to split"
        } else if done {
            sub = "\(m.f(max(0, plan.leftOver))) left over"
        } else if count > 0 {
            sub = "\(count) of \(plan.jars.count) jars filled · \(m.f(plan.toSplit(poured))) to go"
        } else {
            sub = "\(m.f(plan.income)) is in · your jars are ready to fill"
        }
        return HStack(spacing: 14) {
            PayCoin(size: 30, amount: "", happy: done, plain: true, short: short)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            GlowButton(done ? "Look again" : "Split it", kind: done ? .glass : .primary, compact: true,
                       pulse: !done) { router.open(.payday) }
                .accessibilityHint("Opens Payday")
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 28)
    }
}

// MARK: Budget header

/// "💰 Payday" beside Budget's title (lit on payday until every jar is full and the pay covers
/// them).
@MainActor
struct BudgetPaydayChip: View {
    var L: Ledger
    @Environment(Router.self) private var router

    var body: some View {
        let h = L.household
        let today: Bool = Payday.isDay(L.todayIso, h)
        let lit: Bool = today && !pouredAll(h)
        Chip(today ? "💰 It’s payday" : "💰 Payday", on: lit, compact: true) { router.open(.payday) }
            .accessibilityLabel(today ? "It’s payday" : "Payday")
            .accessibilityHint("Pours this month's pay into the jars")
    }

    private func pouredAll(_ h: Household) -> Bool {
        let key = Payday.key(L.todayIso, h)
        let rec = Payday.record(h, key: key)
        let plan = PaydayPlan(BudgetPayday.input(L)).trimmed(rec.trim)
        let poured = Payday.poured(plan, record: rec, rentPut: Payday.rentPut(h, key: key))
        return plan.isAllSet(poured)
    }
}

// MARK: Reminder

/// The payday reminder (Note26All: "It’s Payday" · "Your jars are ready to fill.", 9:00 AM),
/// opening Budget › Payday. The next two paydays are scheduled, each once (a short month moves
/// the payday to its last day), and refreshed whenever Today or Payday shows. Never asks for
/// permission here. Its buttons (`ReminderActions`): Split as Usual fills every jar still empty
/// without opening the app, so each reminder carries that payday's jars and the rent jar's
/// amount as they are now, and how short the pay is (before any trim): while it's short and that
/// payday's trims don't cover it, Split as Usual does nothing (the jars wait for a trim on
/// Payday); Tonight asks again at 8 PM.
@MainActor
enum PaydayReminder {
    static let ids: [String] = ["\(LocalReminders.Kind.payday.rawValue).0", "\(LocalReminders.Kind.payday.rawValue).1"]

    /// Changes when what Split as Usual would write changes (the jars, the rent jar's amount,
    /// how short the pay is), so the reminders are scheduled again.
    static func stamp(_ L: Ledger) -> String {
        let plan = PaydayPlan(BudgetPayday.input(L))
        let jars: String = plan.jars.map { (j: PaydayJar) -> String in j.kind.rawValue }.joined(separator: ",")
        let short: Int = Int(plan.short.rounded())
        return jars + "|\(Int(plan.amount(.rent)))|\(short)"
    }

    static func refresh(_ L: Ledger) async {
        let h: Household = L.household
        guard LocalReminders.isOn(.payday) else { return }
        guard await LocalReminders.allowed() else { return }
        let plan = PaydayPlan(BudgetPayday.input(L))
        // Every jar is full and the pay covers them: "Tonight" has nothing left to ask.
        let todayKey: String = Payday.key(L.todayIso, h)
        let todayRec: PaydayRecord = Payday.record(h, key: todayKey)
        let todayPlan: PaydayPlan = plan.trimmed(todayRec.trim)
        if Payday.isDay(L.todayIso, h),
           todayPlan.isAllSet(Payday.poured(todayPlan, record: todayRec, rentPut: Payday.rentPut(h, key: todayKey))) {
            LocalReminders.cancel(ReminderActions.payTonightId)
        }
        let jars: String = plan.jars.map { (j: PaydayJar) -> String in j.kind.rawValue }.joined(separator: ",")
        let rent: String = String(plan.amount(.rent))
        // How short Budget's plan is before any trim (0 when it fits): Split as Usual checks it
        // against that payday's trims.
        let short: String = String(plan.short)
        guard Payday.hasPay(h) else {
            for id in ids { LocalReminders.cancel(id) }
            return
        }
        let nowDate = Date()
        let today: String = DateKit.iso(nowDate)
        var dates: [String] = Payday.upcoming(today: today, h, count: 3)
        // Today's is gone once 9:00 has passed.
        let hour: Int = DateKit.cal.component(.hour, from: nowDate)
        if dates.first == today && hour >= Payday.reminderHour { dates.removeFirst() }
        for (i, id) in ids.enumerated() {
            guard i < dates.count else {
                LocalReminders.cancel(id)
                continue
            }
            let p: [Int] = dates[i].split(separator: "-").compactMap { Int($0) }
            guard p.count == 3 else { continue }
            var when = DateComponents()
            when.year = p[0]
            when.month = p[1]
            when.day = p[2]
            when.hour = Payday.reminderHour
            when.minute = 0
            let info: [String: String] = ["payKey": Payday.key(dates[i], h), "jars": jars, "rent": rent, "short": short]
            LocalReminders.schedule(.payday, id: id, title: "It’s Payday", body: "Your jars are ready to fill.",
                                    when: when, repeats: false, link: "twofold://payday", info: info)
        }
    }
}
