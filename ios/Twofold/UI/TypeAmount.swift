import SwiftUI
#if os(iOS)
import UIKit
#endif

// An amount you can type, for the places that only had − and + (iPhone and Mac). It sits in a
// small field so it looks typeable; − and + stay beside it for small changes.
//
//     @State private var typed = AmountEntry()
//     RoundButton(icon: "minus", …) { store.setExtra(max(0, typed.take(extra) - 250)) }
//     TypeAmount(value: extra, shown: m.f(extra), label: "Extra each month", entry: typed,
//                set: { store.setExtra($0) })
//     RoundButton(icon: "plus", …) { store.setExtra(typed.take(extra) + 250) }

/// What's being typed in one `TypeAmount`. The page holds it, so its buttons can step from the
/// typed amount (`take`) and its words can follow it (`now`). Nothing is saved until the typing
/// ends: a shared amount doesn't sync on every key.
@Observable
final class AmountEntry {
    fileprivate(set) var typing = false
    fileprivate(set) var text = ""
    fileprivate var start = ""
    fileprivate var key = ""
    fileprivate var rule = TypedAmount()

    fileprivate func begin(_ value: Double, rule: TypedAmount, key: String) {
        self.rule = rule
        self.key = key
        #if os(macOS)
        // Selected when the field takes the focus, so typing replaces it, as in any Mac field.
        start = rule.field(value)
        #else
        // Empty, over the old amount in grey: the keypad has no way to clear it in one tap.
        start = ""
        #endif
        text = start
        typing = true
    }

    /// The typed amount so far, or `value` when nothing (new) is typed. `key`: the same as the
    /// field's, so an amount typed for one bill or goal is never read as another's.
    func now(_ value: Double, key: String = "") -> Double {
        guard typing, self.key == key, text != start else { return value }
        return rule.value(text) ?? value
    }

    /// Ends the typing and gives the amount to go on from: what's typed, or `value`.
    func take(_ value: Double, key: String = "") -> Double {
        let v: Double = now(value, key: key)
        typing = false
        return v
    }

    /// Ends the typing and keeps the old amount.
    func cancel() { typing = false }

    fileprivate func write(_ s: String) { text = s }
}

/// The amount in its field. Tap it (Mac: click) and type; the old amount shows in grey until
/// then. Done, Return, − or +, putting the keyboard away or leaving the page saves it; Cancel,
/// Escape or an empty field keeps the old one. Over or under the limits, the nearest one is kept, and a short note
/// says so while you type. VoiceOver: a button that opens the field, swipe up or down for a step.
struct TypeAmount: View {
    var value: Double
    /// The amount when it isn't being typed ("AED 500").
    var shown: String
    /// What VoiceOver calls it, and how it reads the amount (nil: as `shown`).
    var label: String
    var spoken: String? = nil
    var entry: AmountEntry
    /// What the amount belongs to (a jar's or a subscription's id), when the page can move on to
    /// another: what's typed is then saved to the one it was typed for.
    var key: String = ""
    /// Off where the amount is only a next step (Goals' Hold to add): leaving forgets it.
    var savesOnLeaving = true
    var rule = TypedAmount()
    var size: CGFloat = 16
    var weight: GeistWeight = .semibold
    /// Letter-spacing in em.
    var em: CGFloat = 0
    var minWidth: CGFloat = 80
    /// Nil: as wide as the amount.
    var maxWidth: CGFloat? = nil
    var height: CGFloat = 44
    /// Off where the page draws its own field around it.
    var well = true
    /// VoiceOver's swipe down and up (what − and + do), and how much one is ("250").
    var by: String? = nil
    var less: (() -> Void)? = nil
    var more: (() -> Void)? = nil
    var set: (Double) -> Void

    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var typing: Bool { entry.typing && entry.key == key }

    var body: some View {
        let note: String? = typing ? rule.note(entry.text) : nil
        Button { begin() } label: {
            // Also what sets the width: the amount, or what's typed once that's longer.
            Text(typing && entry.text.count > shown.count ? entry.text : shown)
                .font(.geist(size, weight)).tracking(em: em, size: size)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce, Motion.quick), value: value)
                .opacity(typing ? 0 : 1)
                .padding(.horizontal, well ? 10 : 0)
                .frame(minWidth: minWidth, maxWidth: maxWidth, minHeight: height)
                .background { if well { field } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .allowsHitTesting(!typing)
        .accessibilityHidden(typing)
        .accessibilityLabel(label)
        .accessibilityValue(spoken ?? shown)
        .accessibilityHint(hint)
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: more?()
            case .decrement: less?()
            @unknown default: break
            }
        }
        #if os(iOS)
        .overlay { input(note) }
        .background { KeyboardClearance(active: typing).accessibilityHidden(true) }
        #else
        // Only there while typing: a Mac window gives its first field the focus when it opens.
        .overlay {
            if typing {
                input(note).onAppear { DispatchQueue.main.async { focused = true } }
            }
        }
        .help("Click to type it")
        .overlay(alignment: .bottom) { if let note { noteTip(note) } }
        #endif
        .onChange(of: focused) { _, on in
            if on {
                // Reached with a keyboard's Tab rather than a tap.
                if !typing { begin() }
            } else if typing {
                finish()
            }
        }
        .onChange(of: entry.typing) { _, on in
            if !on && focused { focused = false }
        }
        .onDisappear { if savesOnLeaving { finish() } else if typing { entry.cancel() } }
        // A new key is a new field, so the old one leaves with its own amount and `set`.
        .id(key)
    }

    private var hint: String {
        #if os(macOS)
        return "Press to type it"
        #else
        if let by { return "Double-tap to type it, or swipe up or down to change it by \(by)" }
        return "Double-tap to type it"
        #endif
    }

    /// The field: as the app's other inputs, with a mint edge while typing.
    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: min(18, height * 0.32), style: .continuous)
        return shape.fill(Tok.field)
            .overlay(shape.strokeBorder(typing ? Tok.cap : Tok.fieldBorder, lineWidth: typing ? 1.5 : 1))
    }

    private func input(_ note: String?) -> some View {
        TextField("", text: Binding(get: { entry.text }, set: { entry.write($0) }),
                  prompt: Text(rule.field(value)).foregroundStyle(Tok.placeholder))
            .textFieldStyle(.plain)
            .font(.geist(size, weight)).tracking(em: em, size: size)
            .foregroundStyle(Tok.text)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.5)
            .focused($focused)
            .onSubmit { finish() }
            #if os(iOS)
            .keyboardType(rule.decimals == 0 ? .numberPad : .decimalPad)
            .submitLabel(.done)
            .onKeyPress(.escape) { entry.cancel(); return .handled }
            .toolbar {
                // The number pad has no return key. Empty unless this is the one being typed, so
                // two amounts on a page never show two bars.
                ToolbarItemGroup(placement: .keyboard) {
                    if typing {
                        Button("Cancel") { entry.cancel() }
                            .accessibilityHint("Keeps the old amount")
                        Spacer()
                        if let note {
                            Text(note).font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
                            Spacer()
                        }
                        Button("Done") { finish() }.fontWeight(.semibold)
                    }
                }
            }
            #else
            .onExitCommand { entry.cancel() }
            #endif
            .padding(.horizontal, well ? 6 : 0)
            .opacity(typing ? 1 : 0)
            .allowsHitTesting(typing)
            .accessibilityHidden(!typing)
            .accessibilityLabel(label)
    }

    #if os(macOS)
    /// "At most 2,000", just under the field.
    private func noteTip(_ text: String) -> some View {
        Text(text).font(.geist(11, .medium)).foregroundStyle(Tok.text)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(Tok.cardSolid).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1)))
            .offset(y: 26)
            .allowsHitTesting(false)
    }
    #endif

    private func begin() {
        guard enabled else { return }
        entry.begin(value, rule: rule, key: key)
        #if os(iOS)
        focused = true
        #endif
    }

    /// Saves what's typed, when it's an amount and it changed.
    private func finish() {
        guard typing else { return }
        let note: String? = rule.note(entry.text)
        let v: Double = entry.take(value, key: key)
        focused = false
        if let note { AccessibilityNotification.Announcement(note).post() }
        if abs(v - value) >= 0.005 { set(v) }
    }
}

#if os(iOS)
/// Keeps the field being typed in above the keyboard. The pages scroll a focused field into view
/// by themselves; this moves the page only when the keyboard still covers it once it's up (the
/// open Duo covered the sign-in field).
private struct KeyboardClearance: UIViewRepresentable {
    var active: Bool

    func makeUIView(context: Context) -> Probe { Probe(frame: .zero) }
    func updateUIView(_ view: Probe, context: Context) { view.active = active }

    final class Probe: UIView {
        /// Left between the field and the keyboard (and its Done bar, which is part of it): room
        /// for the row under the field too (Save limit, the buyout's rate). The bar's clear middle
        /// takes the taps, so a button showing through it does nothing.
        private static let gap: CGFloat = 104
        /// The least left under the field, and above it when the page moves up for the row.
        private static let least: CGFloat = 16, above: CGFloat = 72
        /// Where the keyboard is, on the screen; nil before it's first up.
        private var keyboard: CGRect?
        var active = false {
            didSet {
                // Moving from one amount to another: the keyboard is up already and may not move.
                guard active, !oldValue, keyboard != nil else { return }
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(0.4))
                    self?.clear()
                }
            }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardMoved(_:)),
                                                   name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        @objc private func keyboardMoved(_ n: Notification) {
            keyboard = n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            clear()
        }

        private func clear() {
            guard active, let window, let keyboard else { return }
            let keys: CGRect = window.convert(keyboard, from: window.screen.coordinateSpace)
            // Docked only: an iPad's floating keyboard can be moved out of the way.
            guard keys.height > 0, keys.maxY >= window.bounds.maxY - 1 else { return }
            let me: CGRect = convert(bounds, to: window)
            // The row under it as far as the field stays well on the page; the field always.
            let row: CGFloat = min(me.maxY + Probe.gap - keys.minY, me.minY - window.safeAreaInsets.top - Probe.above)
            let hidden: CGFloat = max(me.maxY + Probe.least - keys.minY, row)
            guard hidden > 0, let scroll = scrollView else { return }
            let to = CGPoint(x: scroll.contentOffset.x, y: scroll.contentOffset.y + hidden)
            scroll.setContentOffset(to, animated: !UIAccessibility.isReduceMotionEnabled)
        }

        private var scrollView: UIScrollView? {
            var v: UIView? = superview
            while let x = v {
                if let s = x as? UIScrollView, s.isScrollEnabled { return s }
                v = x.superview
            }
            return nil
        }
    }
}
#endif
