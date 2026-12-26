import SwiftUI

// Round 28 (Fix28Undo, Fix28UndoPaper): one Undo bar for Bills, Today, Budget, Subscriptions,
// money set aside and Import. It shows after paying and after un-paying ("Phone bills paid",
// "Phone bills not paid"), after money goes into or comes out of a pot or a jar, and after an
// import ("42 entries added"). No countdown: it stays until the page it was made on is left or
// the next thing is done (another Undo, Log spending, a form). Undo puts back exactly what was
// there: a deleted payment comes back as the same entry (same id, amount, date and account).
// Log spending never offers it (Fix28Saved has its own bar, without Undo).

/// What the Undo bar offers (`Router.undoOffer`).
struct UndoOffer: Identifiable {
    enum Icon {
        /// "✓": something was done (paid, added, put in).
        case done
        /// "↺": something was taken back (not paid, taken out).
        case back

        var glyph: String { self == .done ? "✓" : "↺" }
    }

    let id = UUID()
    var icon: Icon
    /// "Phone bills paid"
    var text: String
    /// What Undo does, for VoiceOver ("Marks Phone bills not paid again").
    var hint: String
    /// The tab and the page stack it was made on.
    var tab: AppTab
    var scope: [Route]
    /// Pages opened over its page keep it (Import: the statement's own page).
    var deeper: Bool
    var run: @MainActor () -> Void

    /// It belongs on what's showing: the same tab, and its page (or, with `deeper`, a page
    /// opened over it).
    func fits(_ tab: AppTab, _ path: [Route]) -> Bool {
        guard tab == self.tab else { return false }
        if path == scope { return true }
        guard deeper, path.count > scope.count else { return false }
        return Array(path.prefix(scope.count)) == scope
    }
}

/// The bar (".und"): ✓ or ↺ and the words (15pt semibold, #F4FFF9) on the dark glass pill
/// (rgba(70,88,80,.94) to rgba(26,34,30,.96), a white .2 edge, a deep shadow), the same in Night
/// and Paper; Undo on the right (44pt, 20 sides, 15pt semibold #08110D on lime to cyan). 8 around,
/// 18 on the left.
struct UndoBar: View {
    var offer: UndoOffer
    var undo: () -> Void

    private static let ink = Color(hex: 0xF4FFF9)
    private static let top = Color(red: 70 / 255, green: 88 / 255, blue: 80 / 255).opacity(0.94)
    private static let bottom = Color(red: 26 / 255, green: 34 / 255, blue: 30 / 255).opacity(0.96)

    var body: some View {
        HStack(spacing: 12) {
            Text(offer.icon.glyph)
                .font(.geist(15, .semibold))
                .foregroundStyle(UndoBar.ink)
                .accessibilityHidden(true)
            Text(offer.text)
                .font(.geist(15, .semibold))
                .foregroundStyle(UndoBar.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: undo) {
                Text("Undo")
                    .font(.geist(15, .semibold))
                    .foregroundStyle(Color(hex: 0x08110D))
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .background {
                        Capsule().fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
                                                      startPoint: .leading, endPoint: .trailing))
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.press)
            .accessibilityLabel("Undo")
            .accessibilityHint(offer.hint)
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background {
            Capsule().fill(LinearGradient(colors: [UndoBar.top, UndoBar.bottom], startPoint: .top, endPoint: .bottom))
        }
        .overlay {
            Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.45), radius: 18, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(offer.text)
    }
}

/// Where the Undo bar shows on each layout (the open Duo's left half, or the foot of the right
/// half where the still scene and its Log spending fill the left; folded across the page left of
/// the rail; upright beside the plus, on its row). Only one host is on screen at a time, so it
/// also puts the bar away for good when its page is left, or when the keypad or a form opens.
/// Swiping it down puts it away too. VoiceOver reads it as it appears, and "Undone" after Undo.
@MainActor
struct UndoBarHost: View {
    /// Space around the bar when it shows (none when it's hidden).
    var sides: CGFloat
    var bottom: CGFloat
    /// Space over the bar when it shows (upright: the gap under a toast on the plus's row).
    var top: CGFloat = 0
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let shown: UndoOffer? = router.shownUndo
        ZStack {
            if let o = shown {
                UndoBar(offer: o) {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { router.runUndo(o) }
                    AccessibilityNotification.Announcement("Undone").post()
                }
                .id(o.id)
                .gesture(DragGesture(minimumDistance: 12).onEnded { v in
                    if v.translation.height > 16 {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { router.dropUndo() }
                    }
                })
                .padding(.horizontal, sides)
                .padding(.top, top)
                .padding(.bottom, bottom)
                .transition(reduce ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
                .onAppear {
                    AccessibilityNotification.Announcement(o.text + ". Undo is at the bottom of the screen").post()
                }
            }
        }
        .animation(Motion.pick(reduce, Motion.quick), value: shown?.id)
        .onChange(of: router.path) { _, _ in router.dropUndoIfLeft() }
        .onChange(of: router.tab) { _, _ in router.dropUndoIfLeft() }
        .onChange(of: router.entry != nil) { _, open in
            if open { router.dropUndo() }
        }
        .onChange(of: router.form != nil) { _, open in
            if open { router.dropUndo() }
        }
    }
}

/// Fix 22: how tall the bars floating over the foot of the page are (the Undo bar and a toast,
/// with their gaps; 0 when none shows). MainView adds it to the pages' bottom safe area while one
/// shows, so every scrolling page pads its end by it and its last row can scroll clear of the bar.
struct ShellBarsHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension View {
    /// Reports this view's height as `ShellBarsHeight`.
    func reportsBarsHeight() -> some View {
        background {
            GeometryReader { g in
                Color.clear.preference(key: ShellBarsHeight.self, value: g.size.height)
            }
        }
    }
}

/// Fix28Undo: money set aside (round-ups into their pot, the rent jar's month, a studio
/// cheque's month), with the one Undo bar. Goal deposits offer it where they're made.
@MainActor
enum PotUndo {
    /// Moves this month's spare change into the round-up pot ("AED 23 moved to Summer trip").
    /// Undo deletes the move and counts the spare change as not moved.
    static func moveRoundUps(_ L: Ledger, to g: Goal, from: String, _ store: HouseholdStore, _ router: Router) {
        let ym: String = L.ym
        guard let t = store.moveRoundUps(L.roundUps, to: g, from: from, ym: ym, today: DateKit.iso(L.today)) else { return }
        let money: String = L.money.f(t.amt)
        let name: String = g.name
        router.offerUndo(text: "\(money) moved to \(name)", hint: "Takes the \(money) of spare change back out of \(name)") {
            store.undoRoundUps(t, ym: ym)
        }
    }

    /// Sets one month's set-aside amount in the household (`field`, e.g. "rentIn.2026-12"):
    /// `amount` in (✓), or 0 when it's taken back out (↺, `back`). Undo puts back what was there
    /// (`was`; nil: nothing, so the field goes).
    static func set(_ field: String, to amount: Double, was: Double?, back: Bool, text: String, hint: String,
                    _ store: HouseholdStore, _ router: Router) {
        store.updateHousehold([field: amount])
        router.offerUndo(back ? .back : .done, text: text, hint: hint) {
            if let was {
                store.updateHousehold([field: was])
            } else {
                store.removeHouseholdFields([field])
            }
        }
    }
}
