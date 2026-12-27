import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

// Pieces shared by the four Plan screens on the Mac (Round 29: MacPlan, MacWant, MacStudio,
// MacGoals), re-made from the iPhone's (Twofold/Screens isn't in Tandem):
// - `MacPlanUndo` and `.macPlanUndo(_:)`: the one Undo bar a screen offers after a change (the
//   iPhone's Fix28Undo), at the bottom of the page, for 6 seconds.
// - `MacPlanInk`: the boards' colours that have no shared token.
// - `MacPlanCard`: the boards' 24pt card.
// - `MacPayCoin`: a payment's coin (Plan ahead's chart and Coming up).
// - `MacWantPicture`, `MacWantTick`, `MacWantStage`: Want to buy's picture, tick and stage.
// - `MacGoalArtView`, `MacGoalPhotos`: a goal's picture filling with colour, and your own photo.
// - `MacPlanPick`: which thing or goal a page opens on when another page sends you there.
// - `MacPlanHover`: the soft brightening under the pointer.

// MARK: Undo

/// A change the Undo bar can take back.
struct MacPlanUndo: Identifiable, Equatable {
    let id = UUID()
    var text: String
    /// What Undo does, for VoiceOver ("Takes the AED 500 back out").
    var hint: String
    var run: () -> Void

    static func == (a: MacPlanUndo, b: MacPlanUndo) -> Bool { a.id == b.id }
}

/// "AED 500 added to Summer trip · Undo ×" at the bottom of the page for 6 seconds, as the
/// window's own Undo toasts look.
@MainActor
struct MacPlanUndoBar: View {
    @Binding var undo: MacPlanUndo?
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack(alignment: .bottom) {
            if let u = undo {
                HStack(spacing: 6) {
                    Text(u.text).font(.geist(14, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                        .padding(.leading, 18)
                    Spacer(minLength: 12)
                    GlowButton("Undo", kind: .primary, compact: true) {
                        u.run()
                        undo = nil
                    }
                    .accessibilityHint(u.hint)
                    Button { undo = nil } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                            .frame(width: 36, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
                }
                .padding(4)
                .frame(maxWidth: 520)
                .navGlass(radius: 26)
                .padding(.horizontal, 24).padding(.bottom, 18)
                .macTransition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: u.id) {
                    AccessibilityNotification.Announcement(u.text).post()
                    do { try await Task.sleep(for: .seconds(6)) } catch { return }
                    if undo?.id == u.id { undo = nil }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduce ? nil : Motion.quick, value: undo?.id)
    }
}

extension View {
    /// The page's Undo bar along its bottom.
    func macPlanUndo(_ undo: Binding<MacPlanUndo?>) -> some View {
        overlay(alignment: .bottom) { MacPlanUndoBar(undo: undo) }
    }
}

// MARK: Colours

/// The Round 29 boards' colours with no shared token (Night first, Paper second).
enum MacPlanInk {
    /// --fl, --ln, --gl: a faint wash, a hairline, a faint edge.
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.055, paper: 0.05)
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.12)
    static let faintEdge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// --pk / --pg: the picked ring and its glow.
    static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    static let ringGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.42, paper: 0.28)
    /// --amb: the cushion and the warm notes.
    static let amber = Color.dyn(0xF6C177, 0x8A5200)
    /// Lime to cyan (ticks, bars, the lit step).
    static let lime = Color(hex: 0xD8F59A)
    static let cyan = Color(hex: 0x8FE3F0)
    static let ink = Color(hex: 0x08110D)
    static let chequeInk = Color(hex: 0x14231C)
    /// "N under" (warm) and "N above" (lime to cyan) pills.
    static let warnText = Color(hex: 0x2A1206)
    static var warnGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFFE2A6), Color(hex: 0xF5A76B)], startPoint: .leading, endPoint: .trailing)
    }
    static var okGradient: LinearGradient {
        LinearGradient(colors: [lime, cyan], startPoint: .leading, endPoint: .trailing)
    }
    static var tick: LinearGradient { LinearGradient(colors: [lime, cyan], startPoint: .top, endPoint: .bottom) }
    /// The tooltip over the chart: the ink colour with the page colour on it.
    static let tipFill = Color.dyn(0xF2F5F3, 0x16201B)
    static let tipText = Color.dyn(0x030504, 0xF4F1E8)
    /// The chart's area and line.
    static let areaTop = Color(hex: 0x8FE3F0, opacity: 0.42)
    static let areaBottom = Color(hex: 0x8FE3F0, opacity: 0)
    static var line30: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xC9EE86), Color(hex: 0x6FD3E6)], startPoint: .leading, endPoint: .trailing)
    }
    /// A waiting thing: ice glass (rgba(190,232,246,.34) → rgba(120,180,205,.16), edge
    /// rgba(190,232,246,.5)); Paper pale blue.
    static let iceA = Color.dyn(0xBEE8F6, 0xEAF6FC, night: 0.34, paper: 1)
    static let iceB = Color.dyn(0x78B4CD, 0xD3ECF7, night: 0.16, paper: 1)
    static let iceEdge = Color.dyn(0xBEE8F6, 0x3C8CB4, night: 0.5, paper: 0.3)
    /// A thing being saved up for: what's put away rises from the bottom (olive to teal; Paper
    /// pale lime to pale cyan), over a darker top.
    static let saveTop = Color.dyn(0x0F1512, 0xFFFFFF, night: 0.55, paper: 0.9)
    static let saveA = Color.dyn(0x7D9159, 0xE4F4C4)
    static let saveB = Color.dyn(0x4E8A93, 0xBDEBF0)
    /// Still want it (lime to cyan) and Let it go (pink), dark type on both.
    static let yesA = Color(hex: 0xE4FFC0)
    static let noA = Color(hex: 0xFFE3E4)
    static let noB = Color(hex: 0xF5A0A4)
    /// A lit choice: #F2FFF9 → #BDEFD9, ink #0B120F (Paper: the dark pill, white type).
    static let pickA = Color.dyn(0xF2FFF9, 0x18211D)
    static let pickB = Color.dyn(0xBDEFD9, 0x18211D)
    static let pickInk = Color.dyn(0x0B120F, 0xFFFFFF)
    static var picked: LinearGradient { LinearGradient(colors: [pickA, pickB], startPoint: .top, endPoint: .bottom) }
    /// The let-go pile: mint stripes.
    static let pileA = Color(hex: 0xBFF0CB)
    static let pileB = Color(hex: 0x86CFA0)
}

// MARK: Cards

/// The boards' card (".card": 24pt corners, 16 × 18 inside).
struct MacPlanCard: ViewModifier {
    var vertical: CGFloat = 16
    var horizontal: CGFloat = 18
    func body(content: Content) -> some View {
        content.glassCard(vertical: vertical, horizontal: horizontal, radius: 24)
    }
}

extension View {
    func macPlanCard(vertical: CGFloat = 16, horizontal: CGFloat = 18) -> some View {
        modifier(MacPlanCard(vertical: vertical, horizontal: horizontal))
    }
}

/// A card's heading (".h": 16pt semibold) with something at its end.
struct MacPlanHead<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.geist(16, .semibold)).tracking(em: -0.01, size: 16).foregroundStyle(Tok.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
    }
}

extension MacPlanHead where Trailing == EmptyView {
    init(title: String) { self.init(title: title, trailing: { EmptyView() }) }
}

/// The soft brightening under the pointer (cards that open something).
private struct MacPlanHoverModifier: ViewModifier {
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .brightness(hover ? 0.035 : 0)
            .onHover { h in
                if reduce { hover = h } else { withAnimation(.easeOut(duration: 0.12)) { hover = h } }
            }
    }
}

extension View {
    func macPlanHover() -> some View { modifier(MacPlanHoverModifier()) }
}

// MARK: Coins

/// A payment's coin, as on the iPhone's Plan ahead: bills lavender, debts yellow, cheques a
/// rounded square, pay mint; the emoji at half its size; picked, a ring 5 out with a glow.
struct MacPayCoin: View {
    var icon: String
    var kind: AheadKind
    var side: CGFloat
    var on: Bool = false

    var body: some View {
        let cheque: Bool = kind.isCheque
        let shape = RoundedRectangle(cornerRadius: cheque ? side * 0.28 : side / 2, style: .continuous)
        return Text(icon).font(.system(size: side * 0.5))
            .frame(width: side, height: side)
            .background(shape.fill(RadialGradient(colors: colors, center: UnitPoint(x: 0.36, y: 0.28),
                                                  startRadius: 0, endRadius: side * 0.75)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.35), lineWidth: 2))
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: cheque ? side * 0.28 + 5 : side / 2 + 5, style: .continuous)
                        .stroke(MacPlanInk.ring, lineWidth: 2)
                        .padding(-5)
                }
            }
            .shadow(color: on ? MacPlanInk.ringGlow : Color.black.opacity(0.35), radius: on ? 10 : 5, y: on ? 0 : 4)
            .accessibilityHidden(true)
    }

    private var colors: [Color] {
        if kind == .pay { return [Color(hex: 0xF6FFDD), Color(hex: 0xC9F3A8), Color(hex: 0x8FD9A8)] }
        if kind.isDebt { return [Color(hex: 0xFFFBDD), Color(hex: 0xF3E56B), Color(hex: 0xC9A93A)] }
        if kind.isCheque { return [Color(hex: 0xFFFFFF), Color(hex: 0xD6F2E6), Color(hex: 0x8FD3E8)] }
        return [Color(hex: 0xF6EEFF), Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)]
    }
}

// MARK: Want to buy pieces

/// A thing's picture: a faint grey one under the one in colour, which shows from the bottom up to
/// `fill` (a waiting or bought thing is all colour).
struct MacWantPicture: View {
    var icon: String
    var fill: Double
    var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let h: CGFloat = size * 1.2
        let shown: CGFloat = h * CGFloat(max(0, min(1, fill)))
        ZStack(alignment: .bottom) {
            Text(icon).font(.system(size: size))
                .grayscale(1)
                .opacity(fill >= 0.999 ? 0 : 0.35)
                .frame(width: size * 1.3, height: h)
            Text(icon).font(.system(size: size))
                .frame(width: size * 1.3, height: h)
                .mask(alignment: .bottom) { Rectangle().frame(height: shown) }
        }
        .frame(width: size * 1.3, height: h)
        .animation(reduce ? nil : Motion.grow, value: fill)
        .accessibilityHidden(true)
    }
}

/// The tick (22, lime to cyan, dark).
struct MacWantTick: View {
    var size: CGFloat = 22
    var body: some View {
        Text("✓").font(.geist(size * 0.55, .semibold)).foregroundStyle(MacPlanInk.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(MacPlanInk.tick))
            .accessibilityHidden(true)
    }
}

/// ❄️ Waiting, 🫙 Saving, ✅ Bought: circles over their names with lines between; the step it's
/// on lit (lime to cyan), the steps before it ringed.
struct MacWantStage: View {
    var state: WantState
    var circle: CGFloat = 40

    var body: some View {
        let k: Int = state.step
        HStack(alignment: .center, spacing: 0) {
            step("❄️", "Waiting", 0, k)
            line(done: k > 0)
            step("🫙", "Saving", 1, k)
            line(done: k > 1)
            step("✅", "Bought", 2, k)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(state.title), step \(k + 1) of 3: Waiting, Saving up, Bought")
    }

    private func step(_ icon: String, _ name: String, _ i: Int, _ k: Int) -> some View {
        let on: Bool = i == k
        let done: Bool = i < k
        return VStack(spacing: 6) {
            Text(icon).font(.system(size: circle * 0.46))
                .frame(width: circle, height: circle)
                .background {
                    if on {
                        Circle().fill(MacPlanInk.tick).shadow(color: MacPlanInk.ringGlow, radius: 10)
                    } else {
                        Circle().fill(MacPlanInk.wash)
                            .overlay(Circle().strokeBorder(done ? Tok.cap : MacPlanInk.faintEdge, lineWidth: 1.5))
                    }
                }
            Text(name).font(.geist(12, on ? .semibold : .medium))
                .foregroundStyle(on ? Tok.text : Tok.sub)
                .lineLimit(1)
        }
        .frame(width: 60)
    }

    private func line(done: Bool) -> some View {
        Capsule().fill(done ? Tok.cap : MacPlanInk.line)
            .frame(height: 3)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 20)
    }
}

// MARK: Goal pictures

/// The waterline: a wave stretched across its frame.
private struct MacGoalWave: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let seg: CGFloat = r.width / 8
        let mid: CGFloat = r.midY
        let amp: CGFloat = r.height * 10 / 16
        p.move(to: CGPoint(x: r.minX, y: mid))
        for i in 0..<8 {
            let x0: CGFloat = r.minX + seg * CGFloat(i)
            let up: Bool = i % 2 == 0
            p.addQuadCurve(to: CGPoint(x: x0 + seg, y: mid), control: CGPoint(x: x0 + seg / 2, y: up ? mid - amp : mid + amp))
        }
        return p
    }
}

/// Above the water: Night grayscale, darker and flatter on the dark ground; Paper grayscale, a
/// little brighter and faint on white.
private struct MacGoalGrey: ViewModifier {
    var paper: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if paper {
            content.grayscale(1).brightness(0.18).contrast(0.7).opacity(0.42)
        } else {
            content.grayscale(1).colorMultiply(Color(hex: 0x808080)).contrast(0.8).opacity(0.8)
        }
    }
}

/// A goal's picture filled with colour from the bottom to `fill` (0…1) under a white wavy
/// waterline. The water rises into place when it shows or changes and the wave drifts side to
/// side; Reduce Motion keeps both still. Decorative: the tile or card says what it is.
struct MacGoalArtView: View {
    var picture: GoalPicture
    var photo: NSImage?
    var fill: Double
    var radius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var shown: Double = 0
    @State private var drift = false

    private static let rise = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 1.1)
    private static let sway = Animation.easeInOut(duration: 4.5).repeatForever(autoreverses: true)

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let h: CGFloat = g.size.height
            let level: CGFloat = h * CGFloat(reduce ? fill : shown)
            ZStack(alignment: .bottom) {
                Color.dyn(0x0C1210, 0xFFFFFF)
                art(w, h).modifier(MacGoalGrey(paper: scheme == .light))
                art(w, h).mask(alignment: .bottom) { Rectangle().frame(width: w, height: level) }
                MacGoalWave()
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: w + 80, height: 16)
                    .shadow(color: Color.white.opacity(0.7), radius: 4)
                    .offset(x: reduce ? 0 : (drift ? 22 : -22))
                    .opacity((reduce ? fill : shown) >= 0.999 ? 0 : 1)
                    .position(x: w / 2, y: h - level)
            }
            .frame(width: w, height: h)
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
        .onAppear { start() }
        .onChange(of: fill) { _, f in
            withAnimation(reduce ? nil : MacGoalArtView.rise) { shown = f }
        }
        .onChange(of: reduce) { _, r in
            if r { still() } else { start() }
        }
    }

    @ViewBuilder
    private func art(_ w: CGFloat, _ h: CGFloat) -> some View {
        if let photo {
            Image(nsImage: photo).resizable().scaledToFill().frame(width: w, height: h).clipped()
        } else if let name = picture.asset {
            Image(name).resizable().scaledToFill().frame(width: w, height: h).clipped()
        } else {
            Color.clear.frame(width: w, height: h)
        }
    }

    private func start() {
        if reduce {
            still()
            return
        }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            drift = false
            shown = 0
        }
        withAnimation(MacGoalArtView.rise) { shown = fill }
        withAnimation(MacGoalArtView.sway) { drift = true }
    }

    private func still() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            drift = false
            shown = fill
        }
    }
}

/// Your own goal photos: decoded once, and made small enough to share (at most 600px on the
/// longest side, JPEG at 0.6, as the iPhone stores them in `goalPhotos/{goal id}`).
@MainActor
enum MacGoalPhotos {
    private static var images: [String: (key: String, image: NSImage)] = [:]

    static func image(_ p: GoalPhoto?) -> NSImage? {
        guard let p else { return nil }
        let key = "\(p.jpeg.count)-\(p.at?.timeIntervalSince1970 ?? 0)"
        if let hit = images[p.id], hit.key == key { return hit.image }
        guard let img = NSImage(data: p.jpeg) else { return nil }
        images[p.id] = (key: key, image: img)
        return img
    }

    /// The picture a goal shows: your photo only once it has arrived and reads.
    static func picture(_ g: Goal, _ store: HouseholdStore) -> GoalPicture {
        GoalArt.picture(g, hasPhoto: image(store.goalPhoto(g.id)) != nil)
    }

    /// The photo to draw when the goal shows your photo.
    static func photo(_ g: Goal, _ pic: GoalPicture, _ store: HouseholdStore) -> NSImage? {
        pic == .photo ? image(store.goalPhoto(g.id)) : nil
    }

    /// A picked file made small (ImageIO, no AppKit drawing): nil when it can't be read or stays
    /// too big for one document.
    nonisolated static func small(_ url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        var side: Double = GoalArt.photoMaxSide
        var quality: Double = GoalArt.photoQuality
        for _ in 0..<4 {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: Int(side),
            ]
            guard let img = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
            let out = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
                return nil
            }
            CGImageDestinationAddImage(dest, img, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(dest) else { return nil }
            if out.length <= GoalArt.photoMaxBytes { return out as Data }
            side *= 0.75
            quality = max(0.4, quality - 0.1)
        }
        return nil
    }
}

// MARK: Where a page opens

/// Which thing (Want to buy) or goal (Goals) a page opens on when another page sends you there:
/// read once when the page shows, then cleared. Sub-pages take no arguments, so it waits here.
@MainActor
enum MacPlanPick {
    static var want: String?
    static var goal: String?
    static var cheque: String?

    static func take(_ v: inout String?) -> String? {
        let x = v
        v = nil
        return x
    }
}
