import SwiftUI

// Pieces shared by the Mac screens of Round 29 that this file's screens use: Payoff timeline,
// Buyout test, Bills' calendar, Subscriptions and Month in a jar.
// - `.mkCard()`: the Mac boards' card (".card": 24pt corners, 16 · 18 inside).
// - `MKLook`: the boards' tokens (`--fl`, `--ln`, `--gl`, `--mut`, `--pk`, `--amb`).
// - `MKSeg`: the boards' small switch (".seg").
// - `MKSlider`: a stepped slider that Tab reaches (arrow keys move it, VoiceOver adjusts it).
// - `MKDebtLook`: a debt's colour, emoji and name, as the iPhone's `PayoffLook`.

// MARK: Tokens

enum MKLook {
    /// `--fl`: the faint fill of tiles, rows and tracks.
    static let fill = Color.dyn(0xFFFFFF, 0x16201B, night: 0.055, paper: 0.05)
    /// `--ln`: hairlines and track edges.
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.12)
    /// `--gl`: dashed outlines and the "before" bars.
    static let ghost = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// `--mut`: the soft text.
    static let mut = Color.dyn(0xA3ACA8, 0x56605B)
    /// `--pk`: the picked ring and the lime line (deep green in Paper).
    static let pick = Color.dyn(0xD8F59A, 0x1B6B52)
    /// `--amb`: worse, in amber.
    static let amber = Color.dyn(0xF6C177, 0x8A5200)
    /// Dark ink on light pills (white in Paper).
    static let ink = Color.dyn(0x08110D, 0xFFFFFF)
    /// The lime-to-cyan "better" pill.
    static let good = LinearGradient(colors: [Color.dyn(0xD8F59A, 0x33691A), Color.dyn(0x8FE3F0, 0x17788A)],
                                     startPoint: .leading, endPoint: .trailing)
}

extension View {
    /// The Mac boards' card (".card": 24pt corners, 16 · 18 inside, full width).
    func mkCard(vertical: CGFloat = 16, horizontal: CGFloat = 18, radius: CGFloat = 24) -> some View {
        padding(.vertical, vertical).padding(.horizontal, horizontal)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: radius) }
    }

    /// A 1.5pt ring on a card (the picked or the lit one).
    func mkRing(_ color: Color, radius: CGFloat = 24, width: CGFloat = 1.5) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(color, lineWidth: width)
                .allowsHitTesting(false)
        }
    }
}

// MARK: Switch

/// The boards' small switch (".seg"): a faint capsule, 3pt inside; the picked half lit
/// (white-mint in Night, ink in Paper). `fill` spreads the options over the width.
@MainActor
struct MKSeg: View {
    var options: [String]
    var picked: Int
    var label: String
    var height: CGFloat = 30
    var fontSize: CGFloat = 13
    var fill = false
    var hints: [String] = []
    var pick: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                let on: Bool = i == picked
                Button { if !on { pick(i) } } label: {
                    Text(o).font(.geist(fontSize, on ? .semibold : .medium))
                        .foregroundStyle(on ? Tok.onLit : Tok.text)
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .frame(maxWidth: fill ? .infinity : nil, minHeight: height)
                        .background { if on { Capsule().fill(Tok.litGradient) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityLabel(o)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityHint(i < hints.count ? hints[i] : "")
            }
        }
        .padding(3)
        .background(Capsule().fill(MKLook.fill).overlay(Capsule().strokeBorder(MKLook.line, lineWidth: 1)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// − and + as two 32pt glass circles (".stp").
@MainActor
struct MKStepper<Middle: View>: View {
    var less: String
    var more: String
    var canLess = true
    var canMore = true
    var onLess: () -> Void
    var onMore: () -> Void
    @ViewBuilder var middle: Middle

    var body: some View {
        HStack(spacing: 10) {
            RoundButton(icon: "minus", label: less, size: 32, action: onLess)
                .disabled(!canLess).opacity(canLess ? 1 : 0.4)
                .help(less)
            middle
            RoundButton(icon: "plus", label: more, size: 32, action: onMore)
                .disabled(!canMore).opacity(canMore ? 1 : 0.4)
                .help(more)
        }
    }
}

extension MKStepper where Middle == EmptyView {
    init(less: String, more: String, canLess: Bool = true, canMore: Bool = true,
         onLess: @escaping () -> Void, onMore: @escaping () -> Void) {
        self.init(less: less, more: more, canLess: canLess, canMore: canMore, onLess: onLess, onMore: onMore) { EmptyView() }
    }
}

// MARK: Slider

/// A stepped slider (".rg"): a 14pt track filled lime to cyan up to the value, a 30pt white
/// thumb with a mint edge. Drag or click it; with focus (Tab) the arrow keys step it; VoiceOver
/// adjusts it by a step.
@MainActor
struct MKSlider: View {
    var value: Double
    var top: Double
    var step: Double
    var label: String
    var spoken: String
    var set: (Double) -> Void
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = max(1, g.size.width - 30)
            let p: CGFloat = CGFloat(min(1, max(0, value / max(top, 1))))
            ZStack(alignment: .leading) {
                Capsule().fill(MKLook.line).frame(height: 14)
                Capsule().fill(MKLook.good).frame(width: 15 + w * p, height: 14)
                Circle().fill(Color.white)
                    .overlay(Circle().strokeBorder(Color(hex: 0x7FD9B8), lineWidth: 3))
                    .frame(width: 30, height: 30)
                    .shadow(color: Color.black.opacity(0.45), radius: 6, y: 4)
                    .overlay {
                        if focused {
                            Circle().strokeBorder(MKLook.pick, lineWidth: 2).padding(-4)
                        }
                    }
                    .offset(x: w * p)
            }
            .frame(width: g.size.width, height: 38)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                let f: Double = Double(min(1, max(0, (d.location.x - 15) / w)))
                let v: Double = (f * top / step).rounded() * step
                if abs(v - value) > 0.5 { set(v) }
            })
        }
        .frame(height: 38)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { set(max(0, value - step)); return .handled }
        .onKeyPress(.rightArrow) { set(min(top, value + step)); return .handled }
        .onKeyPress(.downArrow) { set(max(0, value - step)); return .handled }
        .onKeyPress(.upArrow) { set(min(top, value + step)); return .handled }
        .help(label + " (arrow keys)")
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { dir in
            if dir == .increment { set(min(top, value + step)) } else if dir == .decrement { set(max(0, value - step)) }
        }
    }
}

// MARK: Debts

/// A debt's colour, emoji and name on the payoff screens, as on the iPhone (`PayoffLook`): a
/// card in its face's colour, loans and card plans in their own; the buyout's new loan pink.
enum MKDebtLook {
    static let newLoan = Color.dyn(0xFF9BCB, 0xC74B8E)
    /// The "after" bars: violet to pink.
    static let newGradient = LinearGradient(colors: [Color(hex: 0xB65FE6), Color(hex: 0xFF8FC0)],
                                            startPoint: .leading, endPoint: .trailing)

    private static let cardColors: [(UInt32, UInt32)] = [(0x74DDB8, 0x23997A), (0x8DB8FF, 0x4A83DB),
                                                          (0xE9A77E, 0xD07B45), (0xCBB0FF, 0x8A63DB)]
    private static let loanColors: [(UInt32, UInt32)] = [(0xF0E07A, 0xC9A21B), (0xCBB0FF, 0x8A63DB),
                                                          (0x8FE3F0, 0x17788A), (0xF7C9B8, 0xC0603A),
                                                          (0xBDEFD9, 0x2E8A66)]

    static func color(_ id: String, _ L: Ledger) -> Color {
        if id == BuyoutTest.newId { return newLoan }
        if let k = L.cards.firstIndex(where: { $0.id == id }) {
            let c = cardColors[k % cardColors.count]
            return Color.dyn(c.0, c.1)
        }
        let others: [String] = L.loans.map(\.id) + L.plans.map(\.id)
        let k: Int = others.firstIndex(of: id) ?? 0
        let c = loanColors[k % loanColors.count]
        return Color.dyn(c.0, c.1)
    }

    /// A card by what its name says, a loan by its kind, a card plan as a bill.
    static func icon(_ id: String, _ L: Ledger) -> String {
        if id == BuyoutTest.newId { return "🆕" }
        if let a = L.cards.first(where: { $0.id == id }) {
            let n = a.name.lowercased()
            if n.contains("travel") || n.contains("mile") || n.contains("air") { return "✈️" }
            if n.contains("shop") || n.contains("store") { return "🛍️" }
            if n.contains("reward") || n.contains("cashback") || n.contains("points") { return "⭐" }
            if n.contains("fuel") || n.contains("petrol") { return "⛽" }
            return "💳"
        }
        if let d = L.loans.first(where: { $0.id == id }) {
            switch d.kind ?? "" {
            case "car": return "🚗"
            case "mortgage": return "🏠"
            case "student": return "🎓"
            case "personal": return "🧾"
            default: return "💰"
            }
        }
        return "🧾"
    }

    /// A card by its face name, a card plan as "Phone installments", a loan by its name.
    static func name(_ id: String, _ L: Ledger) -> String {
        if id == BuyoutTest.newId { return "New loan" }
        if let a = L.cards.first(where: { $0.id == id }) { return MacDebtText.cardFaceName(a, L, owner: L.cards.count >= 4) }
        if let p = L.plans.first(where: { $0.id == id }) { return MacDebtText.planTitle(p) }
        return L.allDebts.first(where: { $0.id == id })?.name ?? "Debt"
    }

    /// "Mar 2029", or "Not at this rate".
    static func when(_ m: Int, _ L: Ledger) -> String {
        m >= PayoffTimeline.never ? "Not at this rate" : L.payoffLabel(m)
    }

    /// "5 months", "1 month".
    static func months(_ n: Int) -> String { "\(n) month" + (n == 1 ? "" : "s") }

    /// The bar's light: the colour with white over its top half.
    static func bar(_ c: Color, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(c)
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.3), Color.white.opacity(0)],
                                         startPoint: .top, endPoint: .bottom))
            }
    }
}

/// The tick in a small lime disc (a picked debt's badge).
struct MKCheck: View {
    var size: CGFloat = 22
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: size * 0.48, weight: .heavy))
            .foregroundStyle(MKLook.ink)
            .frame(width: size, height: size)
            .background(Circle().fill(MKLook.good))
            .accessibilityHidden(true)
    }
}

/// "585 less" (lime pill) or "12 months later" (amber outline).
struct MKDelta: View {
    var text: String
    var good: Bool
    var body: some View {
        Text(text).font(.geist(13, .semibold)).lineLimit(1)
            .foregroundStyle(good ? MKLook.ink : MKLook.amber)
            .padding(.horizontal, 12).frame(minHeight: 28)
            .background {
                if good {
                    Capsule().fill(MKLook.good)
                } else {
                    Capsule().strokeBorder(MKLook.amber, lineWidth: 1.5)
                }
            }
    }
}

// MARK: Reading the page's room

/// Hands its content the room `MacScreen` gives (`macScreenSize`) and whether the window is
/// near its smallest (`macNarrow`), for a page whose own body is outside the `MacScreen`.
struct MKScreenReader<Content: View>: View {
    @Environment(\.macScreenSize) private var size
    @Environment(\.macNarrow) private var narrow
    @ViewBuilder var content: (CGSize, Bool) -> Content
    var body: some View { content(size, narrow) }
}
