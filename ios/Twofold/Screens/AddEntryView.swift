import SwiftUI
import UIKit

/// Full-screen entry with the keypad (Fix28Log / Fix28LogNew, Night and Paper; fix 5).
/// One plain page with the soft green light (no stage, no hinge strip). Every posture starts
/// with the full-width Expense | Income | Move capsule and the amount screen (the date pill on
/// its left, the number in 54pt Geist Mono on its right, no currency, no ghost digits), as
/// wide as the fields under it. × is the 50pt round glass button: on the rail side at y 104
/// (open Duo and folded, where the cover hides the rail), left of the capsule upright.
/// Open Duo (`router.isWide`): the left half has the capsule, amount, place, recent places and
/// the jars (one 66pt tile each, emoji and name inside, the whole tile lit); the right half has
/// Who (with the coin faces), Paid from, the 3×4 keypad and Save.
/// Folded / phone (Round 28, Fix28Log): one column in the order amount, place, recent places,
/// then jar, who and paid from as three tiles above the keypad. Tapping a tile swaps the keypad
/// for its choices and picking one swaps back, so Save never moves and nothing needs scrolling.
/// While the name is being typed the tiles and keypad step aside, so the keyboard never covers
/// Save.
/// The place fills the rest in (`PlaceMatch`): a known place brings back its latest spend's jar,
/// person and account ("✨ Like last time"); a new one picks no jar ("Which jar?", dashed, its
/// grid opens once the name is typed) and Save waits for one. Nothing picked by hand is changed
/// by a later match. The jar is never previewed before saving (the owner's rule).
/// Save saves the entry and closes the screen (the owner kept "after Save, the keypad closes"
/// on the Compare board); the page it closes to shows "64 in Dining out · 156 left · by Bashar"
/// for 4 seconds with a coin dropping into a small jar, read out by VoiceOver (Fix28Saved,
/// `router.saved`, shown by `ShellToasts`; no Undo). A new spend that repeats last month's at
/// the same payee (`BillAsk.match`) then asks "Is this a subscription?" (Ask25*, `router.billAsk`).
@MainActor
struct AddEntryView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var d: EntryDraft
    @State private var confirmDelete = false
    /// Folded / phone: the tile whose choices show in the keypad's place (nil: the keypad).
    @State private var sw: AddSwap?
    /// The place typed, when it's known (`PlaceMatch.find`): "✨ Like last time".
    @State private var hit: PlaceHit?
    /// The places spent at most recently, for the chips under the field.
    @State private var recents: [String] = []
    /// Counts saves: plays Save's burst and a success tap before the screen closes.
    @State private var saves = 0
    /// Saved and about to close (after Save's burst): a second tap doesn't save twice.
    @State private var closing = false
    /// "All" categories (24 or more categories): the board's sheet inside the left half on the
    /// open Duo, a system sheet on a phone.
    @State private var allCategories = false
    /// Which account list the "All" sheet is picking for.
    @State private var accountSheet: AddAccountPick?
    @State private var pickingDate = false
    /// The Today / Yesterday / Pick a date pill under the date pill on the amount screen.
    @State private var dateOpen = false
    /// Folded and upright: the height the sizes are worked out from, kept while the keyboard is
    /// up (typing the name) so the amount screen doesn't shrink under it.
    @State private var roomH: CGFloat = 0
    /// Typing the name (the system keyboard is up).
    @FocusState private var naming: Bool

    init(draft: EntryDraft) { _d = State(initialValue: draft) }

    private static let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]
    private static let typeChoices: [(TxType, String)] = [(.expense, "Expense"), (.income, "Income"), (.transfer, "Move")]
    /// From this many categories on, the grid shows 5 recent ones and an "All" tile.
    private static let manyCategories = 24
    /// The board's jar grid on the open Duo (`.cg`, `--cc: 6`): 6 across, 7pt apart.
    private static let grid6 = Array(repeating: GridItem(.flexible(), spacing: 7), count: 6)
    /// The gap between keys and between jar tiles (`.kp`, `.cg`: 7px).
    private static let keyGap: CGFloat = 7

    var body: some View {
        GeometryReader { geo in
            let strip: CGFloat = geo.safeAreaInsets.trailing
            // The cover hides the rail, so on the open Duo and folded the × takes its place.
            let folded: Bool = !router.isWide && ShellPosture.of(width: geo.size.width, strip: strip) == .folded
            ZStack(alignment: .topTrailing) {
                if let L = store.ledger() {
                    if router.isWide {
                        wide(L, geo)
                    } else {
                        narrow(L, geo, folded: folded)
                    }
                }
                if router.isWide || folded {
                    railClose(strip: strip)
                }
            }
            .onAppear { roomH = geo.size.height }
            .onChange(of: geo.size.height) { _, h in if !naming { roomH = h } }
        }
        .background { PageBackground().environment(\.pageGlow, AddInk.pageGlow) }
        .foregroundStyle(Tok.text)
        .overlay {
            // Tapping anywhere else closes the date pill.
            if dateOpen {
                Color.black.opacity(0.001).ignoresSafeArea()
                    .onTapGesture { dateOpen = false }
                    .accessibilityHidden(true)
            }
        }
        .overlayPreferenceValue(AddDateAnchor.self) { a in datePopover(a) }
        .sensoryFeedback(.impact(weight: .light), trigger: d.amt)
        .sensoryFeedback(.success, trigger: saves)
        .onAppear { prepare() }
        .onChange(of: d.name) { _, _ in refill() }
        .onChange(of: router.jarAsked) { _, id in if id != nil { takeAskedJar() } }
        // A new place's jar grid opens once its name is typed (Fix28LogNew).
        .onChange(of: naming) { _, now in if !now { openJarIfNew() } }
        .animation(Motion.pick(reduce, Motion.quick), value: sw)
        .animation(Motion.pick(reduce, Motion.quick), value: hit)
        .animation(Motion.pick(reduce, Motion.quick), value: naming)
        .animation(Motion.pick(reduce, Motion.quick), value: dateOpen)
        .animation(Motion.pick(reduce, Motion.quick), value: d.error)
        .animation(Motion.pick(reduce), value: allCategories)
        .animation(Motion.pick(reduce), value: accountSheet)
        .confirmationDialog("Delete this entry?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let t = store.tx.first(where: { $0.id == d.txId }) { router.delete(t, store) }
                dismiss()
            }
        } message: {
            Text("It disappears from both phones.")
        }
        .sheet(isPresented: phoneCategorySheet) { categorySheet }
        .sheet(item: phoneAccountSheet) { p in accountPickSheet(p) }
        .sheet(isPresented: $pickingDate) {
            AddDateSheet(date: $d.date)
        }
    }

    /// On a phone the "All" lists are system sheets; on the open Duo they open inside a half.
    private var phoneCategorySheet: Binding<Bool> {
        Binding(get: { allCategories && !router.isWide }, set: { if !$0 { allCategories = false } })
    }

    private var phoneAccountSheet: Binding<AddAccountPick?> {
        Binding(get: { router.isWide ? nil : accountSheet }, set: { accountSheet = $0 })
    }

    // MARK: Layouts

    /// What the × column needs beyond the side strip: the rail's 72pt, as MainView gives the
    /// pages (a strip as wide or wider needs nothing more).
    private static func railExtra(_ strip: CGFloat) -> CGFloat {
        strip > 0 ? max(0, ShellRail.foldedReserve - strip) : ShellRail.foldedReserve
    }

    /// Open Duo and folded: × where the rail's Back would be (the board's 50pt nav glass, right
    /// 15, top 104 under the clock in the side strip; 14pt down without a strip, as the rail).
    private func railClose(strip: CGFloat) -> some View {
        closeButton
            .frame(width: strip > 0 ? max(strip, ShellRail.foldedReserve) : ShellRail.foldedReserve)
            .padding(.top, strip > 0 ? 104 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .ignoresSafeArea(.container, edges: .trailing)
    }

    /// The open Duo: two halves split on the hinge (no strip between them), the right one
    /// ending at the × column.
    private func wide(_ L: Ledger, _ geo: GeometryProxy) -> some View {
        let lead = geo.safeAreaInsets.leading
        let trail = geo.safeAreaInsets.trailing
        let extra: CGFloat = AddEntryView.railExtra(trail)
        let hinge: CGFloat = (lead + geo.size.width + trail) / 2 - lead
        let leftW: CGFloat = max(300, min(geo.size.width - extra - 300, hinge))
        return HStack(spacing: 0) {
            leftHalf(L)
                .frame(width: leftW)
            rightHalf(L, height: geo.size.height)
                .frame(maxWidth: .infinity)
        }
        .padding(.trailing, extra)
    }

    /// Left half (board `.pane` "Log spending": 14 top, 14 right, 20 left): the capsule, the
    /// amount screen (104 high), the place and recent places, then the jars, which scroll.
    private func leftHalf(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                topBar(L, close: false)
                amountDisplay(L, height: 104).padding(.top, 10)
                nameField.padding(.top, 10)
                recentRow
            }
            .padding(.leading, 20).padding(.trailing, 14).padding(.top, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { pickSection(L) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .top) {
            // The board's "All 24 categories" sheet rises inside this half, from 150pt down.
            if allCategories {
                AddPanelSheet { categoryList(L) }
                    .padding(.top, 150)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom))
            } else if accountSheet == .to {
                AddPanelSheet { accountList(.to, L) }
                    .padding(.top, 150)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom))
            }
        }
    }

    /// Right half (board `.pane` "Details": 24 top, 12 right, 14 left): Who, Paid from, the keys
    /// (72pt like the board's, smaller only when the half is short) and Save.
    private func rightHalf(_ L: Ledger, height: CGFloat) -> some View {
        let editing = !d.txId.isEmpty
        // Everything but the keys: padding, the two captions and rows of chips, the gaps, the
        // keys' three gaps, Save (and Delete).
        let fixed: CGFloat = editing ? 355 : 301
        let keyH: CGFloat = max(52, min(72, (height - fixed) / 4))
        return VStack(alignment: .leading, spacing: 0) {
            whoSection(L)
            accountSection(L).padding(.top, 16)
            if !naming {
                keypad(keyH: keyH, gap: AddEntryView.keyGap)
                    .padding(.top, 10)
                    .transition(.opacity)
            }
            saveButton(L).padding(.top, 10)
            if editing {
                deleteLink.padding(.top, 10)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 24).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .top) {
            // Where the board shows its status pill.
            errorPill.padding(.top, 14).padding(.horizontal, 12)
        }
        .overlay(alignment: .top) {
            if let p = accountSheet, p != .to {
                AddPanelSheet { accountList(p, L) }
                    .padding(.top, 96)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom))
            }
        }
    }

    /// Folded / phone (Fix28Log, Fix28LogNew): one column. The bar stays at the top; the amount,
    /// the place and the recent places sit under it (they scroll only if the text is very large);
    /// then the jar, who and paid from tiles, the keypad (or the open tile's choices, in the same
    /// space) and Save, pinned at the bottom, so Save never moves. Folded: 14 top, 16 left, 6
    /// before the × column (`.s-fold`: screen 76, tiles 76, keys 48). Upright: × left of the
    /// capsule, 8 top, 18 each side (`.s-up`: screen 124, tiles 96, keys 78) where the height
    /// allows (`narrowSizes`).
    private func narrow(_ L: Ledger, _ geo: GeometryProxy, folded: Bool) -> some View {
        let lead: CGFloat = folded ? 16 : 18
        let trail: CGFloat = folded ? 6 + AddEntryView.railExtra(geo.safeAreaInsets.trailing) : 18
        let room: CGFloat = roomH > 0 ? roomH : geo.size.height
        let s: AddSizes = AddEntryView.narrowSizes(height: room, folded: folded, scrolled: scrolledExtra)
        return VStack(spacing: 0) {
            topBar(L, close: !folded)
                .padding(.leading, lead).padding(.trailing, trail).padding(.top, folded ? 14 : 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    amountDisplay(L, height: s.lcd)
                    nameField.padding(.top, 10)
                    recentRow
                    links
                    if !d.txId.isEmpty {
                        deleteLink.padding(.top, 14)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, lead).padding(.trailing, trail).padding(.top, 10).padding(.bottom, 4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
            .frame(maxHeight: .infinity)
            VStack(spacing: 10) {
                if !naming {
                    choiceTiles(L, height: s.tile)
                        .transition(.opacity)
                    swapArea(L, keyH: s.key, gap: AddEntryView.keyGap, folded: folded)
                        .transition(.opacity)
                }
                saveButton(L)
            }
            .padding(.leading, lead).padding(.trailing, trail).padding(.top, 6).padding(.bottom, folded ? 14 : 10)
            .overlay(alignment: .top) { errorPill.offset(y: -50).padding(.leading, lead).padding(.trailing, trail) }
        }
    }

    /// What the scrolling part holds beyond the amount screen and the place: the recent places
    /// (8 + 44), a bill or loan tag (14 + about 26) and Delete (14 + 44) when editing.
    private var scrolledExtra: CGFloat {
        let rec: CGFloat = fillsIn ? 52 : 0
        let tied: CGFloat = d.billId != nil || d.debtId != nil ? 40 : 0
        let del: CGFloat = d.txId.isEmpty ? 0 : 58
        return rec + tied + del
    }

    /// Folded and upright: the amount screen, the three tiles and the keys, from the board's
    /// sizes down to what fits in `h` (the safe area's height). Upright gives up screen height
    /// first, then key and tile height, a little at a time; folded gives up key height first.
    /// A taller folded screen gets bigger keys (up to 60).
    private static func narrowSizes(height h: CGFloat, folded: Bool, scrolled: CGFloat) -> AddSizes {
        let top: CGFloat = folded ? 14 : 8
        let bottom: CGFloat = folded ? 14 : 10
        // The bar 54; the screen's 10 gap and 16 of bezel; the place 10 + 48; the gap over the
        // tiles (6 + 10 + 10 between the blocks), the keys' three 7pt gaps and Save 56.
        let above: CGFloat = top + 54 + 10 + 16 + 10 + 48 + 4 + scrolled
        let below: CGFloat = 6 + 10 + 10 + 3 * AddEntryView.keyGap + 56 + bottom
        var lcd: CGFloat = folded ? 76 : 124
        var tile: CGFloat = folded ? 76 : 96
        var key: CGFloat = folded ? 48 : 78
        var over: CGFloat = above + below + lcd + tile + 4 * key - h
        func cut(_ v: inout CGFloat, to floor: CGFloat, per: CGFloat) {
            guard over > 0, v > floor else { return }
            let d: CGFloat = min(over / per, v - floor)
            v -= d
            over -= d * per
        }
        if folded {
            cut(&key, to: 44, per: 4)
            cut(&tile, to: 64, per: 1)
            cut(&lcd, to: 64, per: 1)
            cut(&tile, to: 60, per: 1)
            if over < 0 { key += min(-over / 4, 60 - key) }
        } else {
            cut(&lcd, to: 100, per: 1)
            cut(&key, to: 64, per: 4)
            cut(&tile, to: 80, per: 1)
            cut(&lcd, to: 84, per: 1)
            cut(&key, to: 52, per: 4)
            cut(&tile, to: 64, per: 1)
            cut(&lcd, to: 68, per: 1)
            cut(&key, to: 44, per: 4)
        }
        return AddSizes(lcd: lcd.rounded(.down), tile: tile.rounded(.down), key: key.rounded(.down))
    }

    // MARK: Pot, titles

    private var pot: Goal? { d.pot.flatMap { id in store.goals.first { $0.id == id } } }

    private var title: String {
        if let pot { return (d.potDir == .out ? "Withdraw from " : "Add to ") + pot.name }
        if !d.txId.isEmpty { return "Edit entry" }
        switch d.type {
        case .transfer: return "Move money"
        case .income: return "New income"
        case .expense: return "New expense"
        }
    }

    /// The board: "Save expense", "Save income", "Save move" (then " · AED 64").
    private var saveLabel: String {
        if let pot { return d.potDir == .out ? "Withdraw" : "Add to \(pot.name)" }
        if !d.txId.isEmpty { return "Save changes" }
        switch d.type {
        case .transfer: return "Save move"
        case .income: return "Save income"
        case .expense: return "Save expense"
        }
    }

    // MARK: Top: close and type

    /// Upright: × and the capsule, 10 apart. Open and folded: the capsule alone (× is on the
    /// rail side). A pot shows its title in the capsule's place.
    private func topBar(_ L: Ledger, close: Bool) -> some View {
        HStack(spacing: 10) {
            if close { closeButton }
            if pot == nil {
                typeCapsule(L)
            } else {
                potTitle
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .padding(.leading, close ? 0 : 4)
            }
        }
    }

    private var potTitle: some View {
        Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
    }

    /// Fix28Log `.lsg`: one full-width glass capsule (4pt in, 6 apart), Expense | Income | Move in
    /// equal thirds, 44pt each, the picked one lit mint.
    private func typeCapsule(_ L: Ledger) -> some View {
        HStack(spacing: 6) {
            ForEach(AddEntryView.typeChoices, id: \.0) { t in
                AddTypeButton(label: t.1, on: d.type == t.0) { pickType(t.0, L) }
            }
        }
        .padding(4)
        .frame(maxWidth: .infinity)
        .background {
            Capsule().fill(AddInk.wash)
                .overlay(Capsule().strokeBorder(AddInk.line, lineWidth: 1))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("What to log")
    }

    /// The board's 50pt round nav-glass ×.
    private var closeButton: some View {
        Button { dismiss() } label: {
            LineGlyph(name: "xmark", size: 22, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 50, height: 50)
                .navGlass(radius: 25)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel("Close")
        .accessibilityHint("Closes without saving")
    }

    private func pickType(_ t: TxType, _ L: Ledger) {
        d.type = t; d.error = ""
        sw = nil
        if t == .income {
            d.cat = "income"
        } else if d.cat == "income" || d.cat == "transfer" {
            // Round 28: back to a spend with no jar ("Which jar?") until the place or a tap picks one.
            d.cat = ""
            d.picks.remove(.jar)
        }
        refill()
    }

    // MARK: Date

    private var dateText: String {
        let cal = DateKit.cal
        if cal.isDateInToday(d.date) { return "Today" }
        if cal.isDateInYesterday(d.date) { return "Yesterday" }
        return DateKit.dayLabel(DateKit.iso(d.date))
    }

    private func setDay(_ offset: Int) {
        d.date = DateKit.cal.date(byAdding: .day, value: offset, to: Date()) ?? Date()
    }

    /// Fix28Log `.lcd button`: "📅 Today" on the left of the amount screen (44pt, 14pt semibold,
    /// a dark wash on the green glass).
    private var datePill: some View {
        Button {
            naming = false
            dateOpen.toggle()
        } label: {
            HStack(spacing: 6) {
                Text("📅").font(.system(size: 13)).accessibilityHidden(true)
                Text(dateText).font(.geist(14, .semibold)).lineLimit(1)
            }
            .foregroundStyle(AddInk.lcdInk)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(AddInk.lcdPill))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .fixedSize()
        .anchorPreference(key: AddDateAnchor.self, value: .bounds) { $0 }
        .accessibilityLabel("Date, \(dateText). Change")
        .accessibilityAddTraits(dateOpen ? .isSelected : [])
    }

    private var dateOptions: [AddDateOption] {
        let cal = DateKit.cal
        let today = cal.isDateInToday(d.date)
        let yesterday = cal.isDateInYesterday(d.date)
        let y = cal.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        return [
            AddDateOption(id: "today", label: "Today", on: today) { setDay(0); dateOpen = false },
            AddDateOption(id: "yesterday", label: "Yesterday · " + DateKit.dayLabel(DateKit.iso(y)), on: yesterday) {
                setDay(-1); dateOpen = false
            },
            AddDateOption(id: "pick", label: "Pick a date…", on: !today && !yesterday) {
                dateOpen = false; naming = false; pickingDate = true
            },
        ]
    }

    /// The Today / Yesterday / Pick a date pill: 190pt wide, 10pt under the date pill, its left
    /// edge on the date pill's (kept on screen).
    @ViewBuilder
    private func datePopover(_ a: Anchor<CGRect>?) -> some View {
        GeometryReader { g in
            if dateOpen, let a {
                let r = g[a]
                VStack(spacing: 6) {
                    ForEach(dateOptions) { o in
                        AddChip(o.label, on: o.on, size: 14, height: 40, pad: 16, fill: true, leading: true, action: o.pick)
                    }
                }
                .padding(8)
                .frame(width: 190)
                .background { AddPillFill(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                .offset(x: max(8, min(r.minX, g.size.width - 198)), y: r.maxY + 10)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Date")
                .accessibilityAddTraits(.isModal)
            }
        }
        .allowsHitTesting(dateOpen)
    }

    // MARK: Amount and name

    /// The typed amount with thousands separators: "1,250.5" ("0" before anything is typed).
    private var shownAmount: String {
        let raw = d.amt.isEmpty ? "0" : d.amt
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first ?? "0") ?? 0
        let grouped = Money(currency: "").num(Double(whole))
        return parts.count > 1 ? grouped + "." + String(parts[1]) : grouped
    }

    private var amountValue: Double { Double(d.amt) ?? 0 }

    /// The amount screen, `height` high inside its bezel, with the date pill in it. Tapping the
    /// glass puts the keyboard away. VoiceOver reads the number with its currency ("Amount AED
    /// 64"), though the screen shows none.
    private func amountDisplay(_ L: Ledger, height: CGFloat) -> some View {
        let spoken: String = (d.txId.isEmpty ? "Amount " : "Editing, amount ") + L.money.currency + " " + shownAmount
        return AddAmountDisplay(amount: shownAmount, spoken: spoken, height: height) { datePill }
            .contentShape(Rectangle())
            .onTapGesture { naming = false }
    }

    private var placeholder: String {
        if pot != nil || d.type == .transfer { return "Add a note" }
        return d.type == .income ? "Where from?" : "Where? e.g. Carrefour"
    }

    /// A spend typed by hand (not editing, not a pot): the place fills in the rest (Round 28).
    private var fillsIn: Bool { d.txId.isEmpty && d.type == .expense && pot == nil }

    /// Fix28Log `.wht`: 48pt capsule, 18pt in, the faint wash and line, 16pt text. For a spend:
    /// the known place's jar (📍 for a new one) on the left and "✨ Like last time" on the right.
    private var nameField: some View {
        HStack(spacing: 10) {
            if fillsIn {
                Text(hit.map { Catalog.emoji($0.cat) } ?? "📍").font(.system(size: 16))
                    .accessibilityHidden(true)
            }
            TextField("", text: $d.name, prompt: Text(placeholder).foregroundStyle(AddInk.placeholder))
                .font(.geist(16, .medium)).foregroundStyle(AddInk.fieldText)
                .focused($naming)
                .submitLabel(.done)
                .onSubmit { naming = false }
                .onChange(of: d.name) { _, _ in d.error = "" }
                .accessibilityLabel(d.type == .expense ? "Where did you spend it?" : placeholder)
            if fillsIn && hit != nil {
                AddLikeLastTime()
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .padding(.leading, 18).padding(.trailing, fillsIn && hit != nil ? 6 : 18)
        .frame(height: 48)
        .background {
            Capsule().fill(AddInk.wash)
                .overlay(Capsule().strokeBorder(naming ? Tok.cap : AddInk.line, lineWidth: naming ? 1.5 : 1))
        }
    }

    /// The board's status pill (`.pill`, 10 × 18, 14pt): what's missing (in the warm colour).
    /// What was saved shows on the page the keypad closes to (`SavedSpendBar`).
    @ViewBuilder
    private var errorPill: some View {
        if !d.error.isEmpty {
            Text(d.error).font(.geist(14, .medium)).foregroundStyle(Tok.hot)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background { AddPillFill(shape: Capsule()) }
                .transition(.opacity.combined(with: .move(edge: .top)))
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    // MARK: Filling in from the place (Round 28)

    /// Opening: the recent places, then what the place (if any) fills in.
    private func prepare() {
        guard let L = store.ledger() else { return }
        let skip: Set<String> = Set(L.rows.map { PlaceMatch.key($0.name) })
        recents = PlaceMatch.recent(L.tx, limit: 3, skip: skip)
        refill()
    }

    /// The accounts a spend can be paid from.
    private func paidFromIds(_ L: Ledger) -> Set<String> {
        Set(L.accounts.filter { $0.type != .invest }.map(\.id))
    }

    /// The place changed (or the type): a known place brings back its jar, person and account;
    /// a new one clears the jar and goes back to this phone's person and the last account.
    /// Anything picked by hand stays.
    private func refill() {
        guard fillsIn, let L = store.ledger() else {
            if hit != nil { hit = nil }
            return
        }
        let accts: Set<String> = paidFromIds(L)
        let jars: Set<String> = Set(L.rows.map(\.id))
        let found: PlaceHit? = PlaceMatch.find(d.name, in: L.tx, rules: L.household.autoCats, jars: jars, accounts: accts)
        if found != hit { hit = found }
        let last: String = PlaceMatch.lastAccount(L.tx, me: store.me, allowed: accts) ?? (L.mainAccountId ?? d.acct)
        let now = PlaceChoice(cat: d.cat, who: d.who, acct: d.acct)
        let next: PlaceChoice = PlaceMatch.apply(found, to: now, picks: d.picks, me: store.me, lastAcct: last)
        if next.cat != d.cat { d.cat = next.cat }
        if next.who != d.who { d.who = next.who }
        if next.acct != d.acct { d.acct = next.acct }
        // A known place picked its jar: the grid has nothing left to ask.
        if sw == .jar && !d.cat.isEmpty && !d.picks.contains(.jar) { sw = nil }
    }

    /// A new place typed with no jar yet: its jar grid opens in the keypad's place.
    private func openJarIfNew() {
        guard fillsIn, !router.isWide, d.cat.isEmpty, hit == nil else { return }
        guard !d.name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        sw = .jar
    }

    /// A spend still needs its jar before it can be saved.
    private var needsJar: Bool { d.type == .expense && pot == nil && d.cat.isEmpty }

    private func pickJar(_ id: String) {
        d.cat = id
        d.picks.insert(.jar)
        d.error = ""
        sw = nil
    }

    /// A jar tapped on Quick log while the keypad was already open: picked, unless something has
    /// been typed or an entry is being edited.
    private func takeAskedJar() {
        let id: String? = router.jarAsked
        router.jarAsked = nil
        guard d.txId.isEmpty, d.type == .expense, d.pot == nil, d.amt.isEmpty, d.name.isEmpty else { return }
        guard let L = store.ledger(), let known = QuickLogLink.pick(id, from: L.rows.map(\.id)) else { return }
        pickJar(known)
    }

    private func pickWho(_ w: Who) {
        d.who = w
        d.picks.insert(.who)
        sw = nil
    }

    /// Fix28Log `.rec`: the three places spent at most recently and New place (which clears the
    /// field to type one). Spends only, not when editing.
    @ViewBuilder
    private var recentRow: some View {
        if fillsIn && (!recents.isEmpty || !d.name.isEmpty) {
            let typed: String = PlaceMatch.key(d.name)
            ViewThatFits(in: .horizontal) {
                recentChips(recents, typed: typed)
                recentChips(Array(recents.prefix(2)), typed: typed)
                recentChips(Array(recents.prefix(1)), typed: typed)
                recentChips([], typed: typed)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Recent places")
            .padding(.top, 8)
        }
    }

    private func recentChips(_ names: [String], typed: String) -> some View {
        HStack(spacing: 8) {
            ForEach(names, id: \.self) { n in
                AddRecentChip(label: n, on: !typed.isEmpty && PlaceMatch.key(n) == typed) {
                    d.name = n
                    refill()
                    naming = false
                }
            }
            AddRecentChip(label: "New place", on: !typed.isEmpty && hit == nil) {
                d.name = ""
                naming = true
            }
            .accessibilityHint("Clears the place so you can type a new one")
        }
    }

    // MARK: Category (or where the money moves to)

    @ViewBuilder
    private func pickSection(_ L: Ledger) -> some View {
        if pot == nil {
            switch d.type {
            case .expense: categorySection(L)
            case .transfer: moveToSection(L)
            case .income: incomeSection
            }
        }
        links
    }

    /// Fix28Log's Duo panel: "Jar" (16 above, 10 below, 4 in) and every jar as one 66pt tile.
    /// No "left after this": the jar is never previewed before saving (the owner's rule); a
    /// spend with no jar yet says so instead.
    private func categorySection(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Cap("Jar")
                Spacer(minLength: 8)
                if needsJar {
                    let unnamed: Bool = d.name.trimmingCharacters(in: .whitespaces).isEmpty
                    let ask: String = unnamed || hit != nil ? "Pick one" : "New place, so pick one"
                    Text(ask)
                        .font(.geist(12)).foregroundStyle(Tok.sub)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)
            let many = L.rows.count >= AddEntryView.manyCategories
            LazyVGrid(columns: AddEntryView.grid6, spacing: AddEntryView.keyGap) {
                ForEach(many ? recentCategories(L) : L.rows) { r in
                    AddJarTile(icon: Catalog.emoji(r.id), name: r.name, on: d.cat == r.id, height: 66) { pickJar(r.id) }
                }
                if many {
                    AddJarTile(icon: "⋯", name: "All \(L.rows.count)", on: false, height: 66) {
                        naming = false
                        allCategories = true
                    }
                    .accessibilityLabel("All \(L.rows.count) categories")
                }
            }
        }
        .padding(.top, 16)
    }

    /// Income has no budget category: the one lit "Income" tile says so in the jars' place.
    private var incomeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Cap("Category").padding(.horizontal, 4)
            LazyVGrid(columns: AddEntryView.grid6, spacing: AddEntryView.keyGap) {
                AddJarTile(icon: Catalog.emoji("income"), name: "Income", on: true, height: 66) {}
                    .accessibilityLabel("Category: Income")
            }
        }
        .padding(.top, 16)
    }

    /// What's left in the jar this month once this spend is saved (nil: no limit set, or not
    /// this month). Worked out only when saving, for the bar afterwards: never shown before.
    private func leftAfterSaving(_ L: Ledger, cat: String, amount: Double) -> Double? {
        // As the jars count it (`Ledger.jarRows`): your parents' cheques are their bill's, and
        // their rent's category isn't a jar, so it has nothing "left".
        if let p = L.parentsBillCat, p == cat { return nil }
        guard let row = L.jarRows.first(where: { $0.id == cat }) else { return nil }
        if row.avail <= 0 && row.spent <= 0 { return nil }
        guard L.period.contains(DateKit.iso(d.date)) else { return nil }
        var left = row.left
        // An entry being edited already counts in what's spent (a parents' cheque never does).
        if let old = store.tx.first(where: { $0.id == d.txId }), old.type == .expense, old.cat == row.id,
           L.period.contains(old.date), !RentJar.isParentsCheque(old, L.household) {
            left += old.amt
        }
        return left - amount
    }

    /// The `count` categories used most recently (the picked one always among them).
    private func recentCategories(_ L: Ledger, count: Int = 5) -> [BudgetRow] {
        var ids: [String] = []
        let recent = L.tx.filter { $0.type == .expense }.sorted { $0.date > $1.date }
        for t in recent where !ids.contains(t.cat) && L.rows.contains(where: { $0.id == t.cat }) {
            ids.append(t.cat)
            if ids.count == count { break }
        }
        for r in L.rows where ids.count < count && !ids.contains(r.id) { ids.append(r.id) }
        if !ids.contains(d.cat), L.rows.contains(where: { $0.id == d.cat }) {
            ids.insert(d.cat, at: 0)
            ids = Array(ids.prefix(count))
        }
        return ids.compactMap { id in L.rows.first { $0.id == id } }
    }

    /// Move: where the money goes, in the place the categories take for an expense.
    private func moveToSection(_ L: Ledger) -> some View {
        let dests = L.accounts.filter { $0.id != d.acct }
        return VStack(alignment: .leading, spacing: 10) {
            Cap("To").padding(.horizontal, 4)
            if dests.isEmpty {
                Text("Add a second account to move money between them.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                accountChips(L, options: dests, selected: d.to, purpose: .to) { d.to = $0; d.error = "" }
            }
        }
        .padding(.top, 16)
    }

    /// What this entry is tied to (a bill it pays, a loan payment), kept when it's saved.
    @ViewBuilder
    private var links: some View {
        let bill = d.billId.flatMap { id in store.bills.first { $0.id == id } }
        let loan = d.debtId.flatMap { id in store.debts.first { $0.id == id } }
        if bill != nil || loan != nil {
            FlowRow(spacing: 6) {
                if let bill { Tag("Pays the bill \(bill.name)", .ok) }
                if let loan { Tag("Payment on \(loan.name)", .ok) }
            }
            .padding(.top, 14)
        }
    }

    // MARK: Who, account

    /// "Who" (cap, 4 in, 10 above the row), then Fix28Log `.rw3`: the three 48pt chips, the two
    /// of you with your 22pt coin faces.
    private func whoSection(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Cap("Who").padding(.horizontal, 4)
            HStack(spacing: 8) {
                ForEach([Who.a, .b, .joint]) { w in
                    AddRowChip(label: L.name(w), on: d.who == w, face: w == .joint ? nil : w) { pickWho(w) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Who")
        }
    }

    @ViewBuilder
    private func accountSection(_ L: Ledger) -> some View {
        // "Paid from" (cap), 10pt, the chips (Duo5Add: 112 → 134).
        if L.accounts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Cap("Paid from").padding(.horizontal, 4)
                GlowButton("Add an account first", icon: "plus", compact: true) {
                    dismiss()
                    router.form = .account(nil)
                }
            }
        } else if pot != nil {
            let liquid = L.accounts.filter { $0.type == .current || $0.type == .cash }
            let out = d.potDir == .out
            VStack(alignment: .leading, spacing: 10) {
                Cap(out ? "Into" : "From").padding(.horizontal, 4)
                accountChips(L, options: liquid, selected: out ? d.to : d.acct, purpose: .pot) { id in
                    if out { d.to = id } else { d.acct = id }
                    d.error = ""
                }
            }
        } else if d.type == .transfer {
            VStack(alignment: .leading, spacing: 10) {
                Cap("From").padding(.horizontal, 4)
                accountChips(L, options: L.accounts, selected: d.acct, purpose: .from) { id in
                    d.acct = id; d.error = ""
                    if d.to == id { d.to = "" }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Cap(d.type == .income ? "Paid into" : "Paid from").padding(.horizontal, 4)
                accountChips(L, options: L.accounts.filter { $0.type != .invest }, selected: d.acct, purpose: .paidFrom) { id in
                    d.acct = id; d.error = ""
                    d.picks.insert(.acct)
                }
            }
        }
    }

    private func accountLabel(_ a: Account) -> String {
        if let l4 = a.last4, !l4.isEmpty { return a.name + " ··" + l4 }
        return a.name
    }

    /// Open Duo (`.rw3`): up to three accounts as equal 48pt chips; more: the two used most
    /// recently (the picked one first) and an "All 11" chip that opens the list with search and
    /// owner chips.
    @ViewBuilder
    private func accountChips(_ L: Ledger, options: [Account], selected: String, purpose: AddAccountPick,
                              pick: @escaping (String) -> Void) -> some View {
        if options.count <= 3 {
            HStack(spacing: 8) {
                ForEach(options) { a in
                    AddRowChip(label: accountLabel(a), on: selected == a.id) { pick(a.id) }
                }
            }
        } else {
            let shown = recentAccounts(L, options: options, selected: selected)
            HStack(spacing: 8) {
                ForEach(shown) { a in
                    AddRowChip(label: accountLabel(a), on: selected == a.id, size: 13) { pick(a.id) }
                }
                AddRowChip(label: "All \(options.count)", on: false, size: 13, fill: false) {
                    naming = false
                    accountSheet = purpose
                }
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel("All \(options.count) accounts")
            }
        }
    }

    private func recentAccounts(_ L: Ledger, options: [Account], selected: String, count: Int = 2) -> [Account] {
        let allowed = Set(options.map(\.id))
        var ids: [String] = []
        if allowed.contains(selected) { ids.append(selected) }
        let recent = L.tx.sorted { $0.date > $1.date }
        for t in recent where ids.count < count {
            for id in [t.acct, t.to ?? ""] where allowed.contains(id) && !ids.contains(id) && ids.count < count { ids.append(id) }
        }
        for a in options where ids.count < count && !ids.contains(a.id) { ids.append(a.id) }
        return ids.compactMap { id in options.first { $0.id == id } }
    }

    @ViewBuilder
    private var deleteLink: some View {
        if !d.txId.isEmpty {
            GlowButton("Delete entry", icon: "trash", kind: .danger, compact: true, full: true) { confirmDelete = true }
        }
    }

    // MARK: Keypad and Save

    /// Fix28Log `.kp`: 3 × 4 keys, 7 apart, 24pt digits (the board's `.key`).
    private func keypad(keyH: CGFloat, gap: CGFloat) -> some View {
        let font: CGFloat = 24
        return VStack(spacing: gap) {
            ForEach(0..<4, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(0..<3, id: \.self) { c in
                        let k = AddEntryView.keys[r * 3 + c]
                        Button { key(k) } label: { keyFace(k, font: font) }
                            .buttonStyle(AddKeyStyle(height: keyH, font: font))
                            .accessibilityLabel(k == "⌫" ? "Delete digit" : k == "." ? "Decimal point" : k)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func keyFace(_ k: String, font: CGFloat) -> some View {
        if k == "⌫" {
            Image(systemName: "delete.left").font(.system(size: font * 0.86, weight: .regular))
        } else {
            Text(k)
        }
    }

    /// The board's full-width primary pill (`.zb`: 56pt, 16pt label), breathing while it can save.
    /// A spend with no jar yet (Fix28LogNew): "Pick a jar first", dimmed; tapping it opens the
    /// jars (folded and upright) rather than saving.
    private func saveButton(_ L: Ledger) -> some View {
        let has = amountValue > 0
        let waits = has && needsJar
        let amountText: String = L.money.currency + " " + shownAmount
        let label: String = !has ? "Type an amount" : (waits ? "Pick a jar first" : saveLabel + " · " + amountText)
        return Button {
            if waits { askForJar() } else { save() }
        } label: { Text(label) }
            .buttonStyle(AddSaveStyle(dim: waits))
            .disabled(!has)
            .glowPulse(has && !waits)
            .glowBurst(trigger: saves, paper: scheme == .light, reduceMotion: reduce)
            .accessibilityHint(waits ? (router.isWide ? "Pick a jar above to save" : "Shows the jars") : "")
    }

    /// Save tapped before a jar was picked.
    private func askForJar() {
        naming = false
        if router.isWide {
            d.error = "Pick a jar first"
        } else {
            sw = .jar
        }
    }

    // MARK: Jar, who and paid from (folded and upright)

    /// Fix28Log `.s3`: three tiles above the keypad. A spend: the jar ("Which jar?" with a dashed
    /// edge until one is picked), who and paid from. Income: Income, who, paid into. A move: to,
    /// who, from. A pot: the pot, who, from or into.
    private func choiceTiles(_ L: Ledger, height: CGFloat) -> some View {
        HStack(spacing: 8) {
            firstTile(L, height: height)
            AddPickTile(name: L.name(d.who), height: height, open: sw == .who,
                        a11y: "Who: \(L.name(d.who)). Change", action: { toggle(.who) }) {
                AddFace(who: d.who, size: 28, pair: 22)
            }
            accountTile(L, height: height)
        }
    }

    @ViewBuilder
    private func firstTile(_ L: Ledger, height: CGFloat) -> some View {
        if let pot {
            AddPickTile(name: pot.name, height: height, open: false, enabled: false, a11y: title, action: {}) {
                Text("🫙").font(.system(size: 24))
            }
        } else {
            switch d.type {
            case .expense:
                let row: BudgetRow? = L.rows.first { $0.id == d.cat }
                let name: String = row?.name ?? (d.cat.isEmpty ? "Which jar?" : L.categoryName(d.cat))
                AddPickTile(name: name, height: height, open: sw == .jar, ask: d.cat.isEmpty,
                            a11y: d.cat.isEmpty ? "Which jar? Pick a jar" : "Jar: \(name). Change", action: { toggle(.jar) }) {
                    Text(d.cat.isEmpty ? "🫙" : Catalog.emoji(d.cat)).font(.system(size: 24))
                }
            case .income:
                AddPickTile(name: "Income", height: height, open: false, enabled: false, a11y: "Category: Income", action: {}) {
                    Text(Catalog.emoji("income")).font(.system(size: 24))
                }
            case .transfer:
                let to: Account? = L.accounts.first { $0.id == d.to }
                let name: String = to.map { "To " + $0.name } ?? "To which?"
                AddPickTile(name: name, height: height, open: sw == .to, ask: to == nil,
                            a11y: to.map { "To: \(accountLabel($0)). Change" } ?? "Move to which account? Pick one",
                            action: { toggle(.to) }) {
                    Text("➡️").font(.system(size: 22))
                }
            }
        }
    }

    /// What the third tile picks: where a spend or income is paid, where a move or pot money
    /// comes from (or goes into).
    private var accountPurpose: AddAccountPick {
        if pot != nil { return .pot }
        return d.type == .transfer ? .from : .paidFrom
    }

    @ViewBuilder
    private func accountTile(_ L: Ledger, height: CGFloat) -> some View {
        if L.accounts.isEmpty {
            AddPickTile(name: "Add an account", height: height, open: false, ask: true, a11y: "Add an account first",
                        action: {
                            dismiss()
                            router.form = .account(nil)
                        }) {
                Text("💳").font(.system(size: 22))
            }
        } else {
            let p = accountPurpose
            let pick = accountPick(p, L)
            let acct: Account? = L.accounts.first { $0.id == pick.selected }
            let name: String = acct.map { accountLabel($0) } ?? "Pick one"
            AddPickTile(name: name, height: height, open: sw == .acct, ask: acct == nil,
                        a11y: "\(pick.title): \(name). Change", action: { toggle(.acct) }) {
                Text(acct.map(AddEntryView.accountIcon) ?? "💳").font(.system(size: 22))
            }
        }
    }

    static func accountIcon(_ a: Account) -> String {
        switch a.type {
        case .cash: return "💵"
        case .card: return "💳"
        case .save: return "🐷"
        case .invest: return "📈"
        case .current: return "🏦"
        }
    }

    /// Tapping a tile shows its choices in the keypad's place; tapping it again goes back.
    private func toggle(_ s: AddSwap) {
        naming = false
        dateOpen = false
        sw = sw == s ? nil : s
    }

    /// The keypad, or the open tile's choices in exactly its space (`.swp`, centred), so Save
    /// never moves.
    private func swapArea(_ L: Ledger, keyH: CGFloat, gap: CGFloat, folded: Bool) -> some View {
        let padH: CGFloat = keyH * 4 + gap * 3
        // `.w3`: 150 high folded, 220 upright (never taller than the keypad).
        let whoH: CGFloat = min(padH, folded ? 150 : 220)
        return ZStack {
            switch sw {
            case nil:
                keypad(keyH: keyH, gap: gap)
                    .transition(.opacity)
            case .jar?:
                jarChoices(L, rowH: keyH, gap: gap)
                    .transition(.opacity)
            case .who?:
                whoChoices(L, height: whoH)
                    .transition(.opacity)
            case .acct?:
                accountChoices(L, accountPurpose, height: padH)
                    .transition(.opacity)
            case .to?:
                accountChoices(L, .to, height: padH)
                    .transition(.opacity)
            }
        }
        .frame(height: padH)
        .frame(maxWidth: .infinity)
    }

    /// Fix28LogNew `.cg`: the jars four across, as many rows as the keypad has, each as tall as
    /// a key (16 jars; more: the 15 used most recently and "All").
    private func jarChoices(_ L: Ledger, rowH: CGFloat, gap: CGFloat) -> some View {
        let fit = 16
        let many: Bool = L.rows.count > fit
        let shown: [BudgetRow] = many ? recentCategories(L, count: fit - 1) : L.rows
        let cols = Array(repeating: GridItem(.flexible(), spacing: gap), count: 4)
        return LazyVGrid(columns: cols, spacing: gap) {
            ForEach(shown) { r in
                AddJarTile(icon: Catalog.emoji(r.id), name: r.name, on: d.cat == r.id, height: rowH) { pickJar(r.id) }
            }
            if many {
                AddJarTile(icon: "⋯", name: "All \(L.rows.count)", on: false, height: rowH) {
                    naming = false
                    allCategories = true
                }
                .accessibilityLabel("All \(L.rows.count) jars")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jar")
    }

    /// Fix28Log `.w3`: the two of you and Joint, as three tall buttons 10 apart.
    private func whoChoices(_ L: Ledger, height: CGFloat) -> some View {
        HStack(spacing: 10) {
            ForEach([Who.a, .b, .joint]) { w in
                AddWhoButton(who: w, name: L.name(w), on: d.who == w, height: height) { pickWho(w) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Who")
    }

    /// Fix28Log `.p3`: the accounts as full-width cards in each account's own colour (62 high, 8
    /// apart), name left, digits right, a mint ring on the picked one. More than 4, or more than
    /// fit one above the other, go two across; more than fit two across: the ones used most
    /// recently and "All", which opens the list with search.
    @ViewBuilder
    private func accountChoices(_ L: Ledger, _ p: AddAccountPick, height: CGFloat) -> some View {
        let a = accountPick(p, L)
        if a.accounts.isEmpty {
            Text(p == .to ? "Add a second account to move money between them." : "Add an account first.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let cardH: CGFloat = 62
            let gap: CGFloat = 8
            let rows: Int = max(1, Int((height + gap) / (cardH + gap)))
            let two: Bool = a.accounts.count > 4 || a.accounts.count > rows
            let room: Int = two ? rows * 2 : rows
            let many: Bool = a.accounts.count > room
            let shown: [Account] = many ? recentAccounts(L, options: a.accounts, selected: a.selected, count: room - 1) : a.accounts
            let cols = Array(repeating: GridItem(.flexible(), spacing: gap), count: two ? 2 : 1)
            LazyVGrid(columns: cols, spacing: gap) {
                ForEach(shown) { acct in
                    AddAccountCard(name: acct.name, tail: AddEntryView.accountTail(acct),
                                   colors: PayCardPalette.colors(JustIn.palette(acct, L)),
                                   on: a.selected == acct.id, height: cardH) {
                        a.pick(acct.id)
                        sw = nil
                    }
                    .accessibilityLabel(acct.last4.flatMap { $0.isEmpty ? nil : acct.name + ", ending " + $0 } ?? acct.name)
                }
                if many {
                    AddAccountCard(name: "All \(a.accounts.count)", tail: "›", colors: [], on: false, height: cardH) {
                        naming = false
                        accountSheet = p
                    }
                    .accessibilityLabel("All \(a.accounts.count) accounts")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(a.title)
        }
    }

    /// The right of an account card: "··0937", or the account's emoji when it has no digits (💵
    /// for cash).
    static func accountTail(_ a: Account) -> String {
        if let l4 = a.last4, !l4.isEmpty { return "··" + l4 }
        return accountIcon(a)
    }

    private func key(_ k: String) {
        naming = false
        dateOpen = false
        var a = d.amt
        if k == "⌫" {
            if !a.isEmpty { a.removeLast() }
        } else if k == "." {
            if !a.contains(".") { a = (a.isEmpty ? "0" : a) + "." }
        } else if a == "0" {
            a = k
        } else if let dot = a.firstIndex(of: ".") {
            if a.distance(from: dot, to: a.endIndex) < 3 { a += k }
        } else if a.count < 7 {
            a += k
        }
        withAnimation(Motion.pick(reduce, .snappy(duration: 0.15))) { d.amt = a }
        d.error = ""
    }

    // MARK: Save

    private func save() {
        naming = false
        guard !closing, let L = store.ledger() else { return }
        guard let amt = Double(d.amt), amt > 0 else { d.error = "Enter an amount first"; return }
        guard !d.acct.isEmpty else { d.error = L.accounts.isEmpty ? "Add an account first" : "Pick an account"; return }
        let isX = d.type == .transfer, isInc = d.type == .income
        if isX && (d.acct.isEmpty || d.to.isEmpty || d.acct == d.to) { d.error = "Pick two different accounts"; return }
        // Round 28: a spend waits for its jar (never guessed for a new place).
        if needsJar { askForJar(); return }
        let cat = isX ? "transfer" : isInc ? "income" : (d.cat == "income" || d.cat == "transfer") ? L.catOr("groceries") : d.cat
        let trimmed = d.name.trimmingCharacters(in: .whitespaces)
        let name = trimmed.isEmpty ? (isX ? "Transfer" : isInc ? "Income" : L.categoryName(cat)) : trimmed
        let existing = store.tx.first { $0.id == d.txId }
        // Round 28 (Want to buy): buying something from the list needs the entry's id up front,
        // for its Bought record.
        let buying: WantBuy? = existing == nil && d.type == .expense ? d.want : nil
        let txId: String = buying != nil && d.txId.isEmpty ? store.newTxId() : d.txId
        let t = Tx(id: txId, date: DateKit.iso(d.date), name: name, cat: cat, amt: amt, who: d.who, type: d.type,
                   note: d.note, billId: d.billId, acct: d.acct, to: isX ? d.to : nil, pot: isX ? d.pot : nil,
                   potDir: isX ? d.potDir : nil, createdAt: existing?.createdAt,
                   debtId: d.type == .expense ? d.debtId : nil, debtPart: d.type == .expense ? d.debtPart : nil,
                   importId: existing?.importId, source: existing?.source, via: existing?.via,
                   // Auto26: a new place's "Which jar?" stays until its category is changed, and
                   // (Fix28Card) "Which card is this?" until its account is.
                   ask: AutoLog.askAfterEdit(existing, cat: cat, acct: d.acct))
        // Ask25: a new spend at a payee paid about the same a month ago, not a bill yet, asks
        // "Is this a subscription?" once the keypad has closed (the card floats with the toasts).
        // Worked out before saving, so the history doesn't hold the new entry yet.
        let ask: BillAskMatch? = (existing == nil && d.type == .expense && d.billId == nil && d.debtId == nil && !trimmed.isEmpty)
            ? BillAsk.match(name: trimmed, amount: amt, date: t.date, cat: cat, history: store.tx, bills: L.bills,
                            declined: L.household.billAskNo ?? [])
            : nil
        // Fix28Saved: what the bar on the page underneath says, worked out before saving (what's
        // left in the jar counts this spend once, whether or not the sync has it yet).
        let note: SavedNote = savedNote(t, L)
        store.save(t)
        // Round 28 (Want to buy; Wait26 before): something from the list, bought and logged, goes on
        // the month's Bought list and comes off Waiting or Saving up. Log spending never shows the
        // list itself.
        if let w = buying { WantMoves.bought(w, entry: t, store) }
        // After Save the keypad closes, for every entry (the owner's decision on the Compare
        // board: "after Save, the keypad closes (keep current)"), rather than the board's
        // stay-open-and-clear prototype. The page it closes to shows the saved bar (4s, read out
        // by VoiceOver, no Undo), then "Is this a subscription?" if it asks.
        let r = router
        let finish: () -> Void = {
            r.undo = nil; r.settleUndo = nil; r.dropUndo()
            r.saved = note
            if let ask { r.billAsk = BillAskPrompt(match: ask) }
        }
        // Save's burst (glowBurst) and a success tap play first, then the keypad closes.
        // Reduce Motion: no burst, it closes at once.
        saves += 1
        if reduce { finish(); dismiss(); return }
        closing = true
        let close = dismiss
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            finish()
            close()
        }
    }

    /// Fix28Saved's bar: "64 in Dining out" over "156 left · by Bashar" (an income: "500 into
    /// Current"; a move: "500 to Savings"). VoiceOver: "AED 64 in Dining out, AED 156 left, by
    /// Bashar". The amounts in the bar are plain numbers, as on the board.
    private func savedNote(_ t: Tx, _ L: Ledger) -> SavedNote {
        let m = L.money
        let by: String = t.who == .joint ? "Joint" : "by " + L.name(t.who)
        switch t.type {
        case .expense:
            let jar: String = L.categoryName(t.cat)
            let left: Double? = leftAfterSaving(L, cat: t.cat, amount: t.amt)
            var shown: [String] = []
            var spoken: [String] = [m.f(t.amt) + " in " + jar]
            if let left {
                let over: Bool = left < 0
                let word: String = over ? " over" : " left"
                shown.append(m.num(abs(left)) + word)
                spoken.append(m.f(abs(left)) + word)
            }
            shown.append(by)
            spoken.append(by)
            return SavedNote(title: m.num(t.amt) + " in " + jar, detail: shown.joined(separator: " · "),
                             spoken: spoken.joined(separator: ", "), icon: Catalog.emoji(t.cat))
        case .income:
            let into: String = L.accountName(t.acct)
            return SavedNote(title: m.num(t.amt) + " into " + into, detail: by,
                             spoken: m.f(t.amt) + " into " + into + ", " + by, icon: nil)
        case .transfer:
            // A move to an account, or into (out of) a pot.
            let out: Bool = pot != nil && d.potDir == .out
            let place: String = pot?.name ?? L.accountName(t.to ?? "")
            let words: String = (out ? " out of " : " to ") + place
            return SavedNote(title: m.num(t.amt) + words, detail: by,
                             spoken: m.f(t.amt) + words + ", " + by, icon: nil)
        }
    }

    // MARK: All categories / all accounts

    private func categoryList(_ L: Ledger) -> AddCategoryList {
        AddCategoryList(rows: L.rows, selected: d.cat,
                        onPick: { id in pickJar(id); allCategories = false },
                        onDone: { allCategories = false })
    }

    /// What an account list picks: its title, the accounts, the picked one, and what a pick does.
    private func accountPick(_ p: AddAccountPick, _ L: Ledger) -> (title: String, accounts: [Account], selected: String, pick: (String) -> Void) {
        let out = d.potDir == .out
        switch p {
        case .paidFrom:
            return (d.type == .income ? "Paid into" : "Paid from", L.accounts.filter { $0.type != .invest }, d.acct,
                    { id in d.acct = id; d.error = ""; d.picks.insert(.acct) })
        case .from:
            return ("Move from", L.accounts, d.acct, { id in
                d.acct = id; d.error = ""
                if d.to == id { d.to = "" }
            })
        case .to:
            return ("Move to", L.accounts.filter { $0.id != d.acct }, d.to, { id in d.to = id; d.error = "" })
        case .pot:
            return (out ? "Into" : "From", L.accounts.filter { $0.type == .current || $0.type == .cash }, out ? d.to : d.acct,
                    { id in
                        if out { d.to = id } else { d.acct = id }
                        d.error = ""
                    })
        }
    }

    private func accountList(_ p: AddAccountPick, _ L: Ledger) -> AddAccountList {
        let a = accountPick(p, L)
        return AddAccountList(title: a.title, accounts: a.accounts, selected: a.selected, ledger: L,
                              onPick: { id in a.pick(id); accountSheet = nil; sw = nil },
                              onDone: { accountSheet = nil })
    }

    @ViewBuilder
    private var categorySheet: some View {
        if let L = store.ledger() {
            categoryList(L)
                .padding(.horizontal, 16).padding(.top, 22)
                .addSheetLook()
        }
    }

    @ViewBuilder
    private func accountPickSheet(_ p: AddAccountPick) -> some View {
        if let L = store.ledger() {
            accountList(p, L)
                .padding(.horizontal, 16).padding(.top, 22)
                .addSheetLook()
        }
    }
}

/// Which account the "All" list is picking.
private enum AddAccountPick: String, Identifiable {
    case paidFrom, from, to, pot
    var id: String { rawValue }
}

/// Folded / phone: which tile's choices show in the keypad's place.
private enum AddSwap: Equatable {
    /// The jar (a spend).
    case jar
    case who
    /// Paid from / paid into / from / the pot's account (the third tile).
    case acct
    /// Where a move goes (a move's first tile).
    case to
}

/// One line of the date pill.
private struct AddDateOption: Identifiable {
    let id: String
    let label: String
    let on: Bool
    let pick: () -> Void
}

/// Where the date chip is, so the pill can open under it above everything else.
private struct AddDateAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

private extension View {
    /// A phone sheet in the board's sheet colours.
    func addSheetLook() -> some View {
        self
            .foregroundStyle(Tok.text)
            .presentationDetents([.medium, .large])
            .glassSheetBackground()
            .presentationCornerRadius(30)
            .presentationDragIndicator(.visible)
    }
}

/// Folded and upright: how tall the amount screen (inside its bezel), the three tiles and the
/// keys are (`AddEntryView.narrowSizes`).
private struct AddSizes {
    var lcd: CGFloat
    var tile: CGFloat
    var key: CGFloat
}

// MARK: - Colours (Fix28Log's CSS, Night then Paper)

private enum AddInk {
    /// The page's light (`.zapp`: radial-gradient(90% 55% at 38% 0%), rgba(60,90,75,.42) in Night,
    /// rgba(150,215,180,.5) in Paper, gone at 72%).
    static let pageGlow = PageGlow(color: Color.dyn(0x3C5A4B, 0x96D7B4, night: 0.42, paper: 0.5), fade: 0.72, height: 1.1, x: 0.38)
    /// `--zw` and `--zl`: the faint wash and line of the capsule, the field, the chips and tiles.
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    /// `--zm`: the capsule's unpicked words.
    static let soft = Color.dyn(0xA3ACA8, 0x56605B)
    /// `--zy`: the dashed edge of "Which jar?" (yellow; dark amber in Paper).
    static let ask = Color.dyn(0xF3D98B, 0x7A5200)
    /// The lit mint (`#F2FFF9` → `#BDEFD9`, dark ink) of the capsule, the chips and the jars, the
    /// same in both looks.
    static let litTop = Color(hex: 0xF2FFF9)
    static let litBottom = Color(hex: 0xBDEFD9)
    static let litInk = Color(hex: 0x0B120F)
    static var litGradient: LinearGradient { LinearGradient(colors: [litTop, litBottom], startPoint: .top, endPoint: .bottom) }
    /// `.s3 button`: white .09 → .03 in Night, white .7 in Paper.
    static let tileTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.09, paper: 0.7)
    static let tileBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    /// `.chip` text.
    static let chipText = Color.dyn(0xD6DEDA, 0x2C3A33)
    /// `.key` digits.
    static let keyText = Color.dyn(0xF4FFF9, 0x16201B)
    static let keyDown = Color.dyn(0xEFFFF6, 0x18211D)
    static let keyGlow = Color.dyn(0xAAFAD7, 0x46C8A0, night: 0.35, paper: 0.35)
    /// `.gg` (Done).
    static let glassInk = Color.dyn(0xF4FFF9, 0x16201B)
    /// The name field.
    static let fieldText = Color.dyn(0xFFFFFF, 0x16201B)
    static let placeholder = Color.dyn(0x757575, 0x626B66)
    /// `.pill` (the date choices and the status pill).
    static let pillFill = Color.dyn(0x2A302D, 0xFFFFFF, night: 0.62, paper: 0.82)
    static let pillBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.12)
    static let pillShadow = Color.dyn(0x000000, 0x16201B, night: 0, paper: 0.25)
    /// `.sheet` and `.grab`.
    static let sheetBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.12)
    static let sheetShadow = Color.dyn(0x000000, 0x16201B, night: 0.6, paper: 0.25)
    static let grab = Color.dyn(0xFFFFFF, 0x16201B, night: 0.25, paper: 0.2)
    /// The amount screen. The bezel and the green glass are the same in both looks; only the
    /// shadows soften in Paper.
    static let bezelShadow = Color.dyn(0x000000, 0x16201B, night: 0.6, paper: 0.22)
    static let bezelGlow = Color.dyn(0x96F0C8, 0x50C8A0, night: 0.12, paper: 0.096)
    static let screenInset = Color.dyn(0x000000, 0x16201B, night: 0.35, paper: 0.1)
    static let lcdInk = Color(hex: 0x121813)
    static let lcdShadow = Color(hex: 0x101612, opacity: 0.15)
    /// `.lcd button`: the date pill's dark wash on the glass.
    static let lcdPill = Color(hex: 0x101612, opacity: 0.13)
    /// `.scrl`: lists fade out over their last 12%.
    static var listFade: LinearGradient {
        LinearGradient(stops: [.init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

/// Drawing helper for the amount screen's glass.
private enum AddDraw {
    /// A CSS elliptical radial gradient: radii `rx` × `ry` around `center`.
    static func ellipse(_ ctx: GraphicsContext, center: CGPoint, rx: CGFloat, ry: CGFloat, stops: [Gradient.Stop]) {
        guard rx > 0, ry > 0 else { return }
        var g = ctx
        g.translateBy(x: center.x, y: center.y)
        g.scaleBy(x: rx, y: ry)
        g.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
               with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: 1))
    }
}

// MARK: - Amount screen

/// Fix28Log `.lcd`: the pale green screen (23 corner, `height` high) in a dark 8pt bezel (30
/// corner), as wide as the fields under it. The date pill sits on its left; the amount is on
/// its right in 54pt Geist Mono, smaller only when it wouldn't fit. No currency, no ghost
/// digits. VoiceOver reads `spoken`.
private struct AddAmountDisplay<Pill: View>: View {
    var amount: String
    var spoken: String
    var height: CGFloat
    @ViewBuilder var pill: Pill

    var body: some View {
        let screen = RoundedRectangle(cornerRadius: 23, style: .continuous)
        let bezel = RoundedRectangle(cornerRadius: 30, style: .continuous)
        let lip = LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.8), .init(color: .white.opacity(0.35), location: 1)],
                                 startPoint: .top, endPoint: .bottom)
        ZStack {
            AddLCDGlass()
            // inset 0 3px 10px: the screen sits a little under the bezel.
            screen.stroke(AddInk.screenInset, lineWidth: 10).blur(radius: 5).offset(y: 3)
                .accessibilityHidden(true)
            // inset 0 -2px 0 white .35: the lit lower lip.
            screen.strokeBorder(lip, lineWidth: 2)
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                pill
                digits
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .layoutPriority(1)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            .padding(.leading, 10).padding(.trailing, 20)
        }
        .frame(height: height)
        .clipShape(screen)
        .padding(8)
        .background {
            bezel.fill(LinearGradient(colors: [Color(hex: 0x2B3330), Color(hex: 0x0C0F0E)], startPoint: .top, endPoint: .bottom))
                .overlay(bezel.strokeBorder(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0)],
                                                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.1)), lineWidth: 1))
                .shadow(color: AddInk.bezelShadow, radius: 20, y: 20)
                .shadow(color: AddInk.bezelGlow, radius: 20)
        }
        .frame(maxWidth: .infinity)
    }

    /// The biggest size that fits beside the date pill (the board's 54pt first).
    private var digits: some View {
        ViewThatFits(in: .horizontal) { row(54); row(46); row(40); row(34); row(28) }
    }

    private func row(_ s: CGFloat) -> some View {
        Text(amount)
            .font(AddLCDFont.font(s))
            .tracking(-0.02 * s)
            .foregroundStyle(AddInk.lcdInk)
            .shadow(color: AddInk.lcdShadow, radius: 0, x: 2, y: 3)
            .contentTransition(.numericText())
            .lineLimit(1)
            .fixedSize()
    }
}

/// radial-gradient(120% 90% at 30% 20%, #C9D8CC, #9DB0A3 60%, #7E9386).
private struct AddLCDGlass: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0x7E9386)))
            AddDraw.ellipse(ctx, center: CGPoint(x: size.width * 0.3, y: size.height * 0.2),
                            rx: size.width * 1.2, ry: size.height * 0.9,
                            stops: [.init(color: Color(hex: 0xC9D8CC), location: 0), .init(color: Color(hex: 0x9DB0A3), location: 0.6),
                                    .init(color: Color(hex: 0x7E9386), location: 1)])
        }
        .accessibilityHidden(true)
    }
}

/// The board sets the digits in Geist Mono 500 (`font: 500 54px/1 'Geist Mono'`), bundled
/// with the app (its zero has the slash the board shows).
private enum AddLCDFont {
    static func font(_ s: CGFloat) -> Font { .geistMono(s, .medium) }
}

// MARK: - Chips, tiles, keys, buttons

private enum AddFillKind { case chip, tile, key }

/// The board's glass for `.chip`, `.tile .ic` and `.key`, and the lit state of chips and tiles
/// (mint glass with a glow in Night, ink with a mint underglow in Paper).
private struct AddFill<S: InsettableShape>: View {
    var shape: S
    var on: Bool
    var kind: AddFillKind = .chip
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if on {
            lit
        } else {
            plain
        }
    }

    @ViewBuilder
    private var lit: some View {
        if scheme == .dark {
            shape.fill(Tok.litGradient)
                .shadow(color: Color(hex: 0x96F0C8, opacity: kind == .tile ? 0.32 : 0.3), radius: 11)
        } else {
            shape.fill(Color(hex: 0x18211D))
                .overlay(shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0xA0F5D2, opacity: 0), location: 0.5),
                                                           .init(color: Color(hex: 0xA0F5D2, opacity: 0.6), location: 1)],
                                                   startPoint: .top, endPoint: .bottom)))
                .shadow(color: Color(hex: 0x288C6E, opacity: 0.4), radius: 7, y: 6)
        }
    }

    @ViewBuilder
    private var plain: some View {
        let night = scheme == .dark
        let top: Color = night ? .white.opacity(kind == .tile ? 0.1 : 0.09) : .white
        let bottom: Color = night ? .white.opacity(0.03) : .white.opacity(kind == .chip ? 0.7 : 0.66)
        let nightBorder: Double = kind == .chip ? 0.13 : kind == .tile ? 0.12 : 0.1
        let border: Color = night ? .white.opacity(nightBorder) : Color(hex: 0x16201B, opacity: kind == .chip ? 0.14 : 0.12)
        let lift: Color = (!night && kind == .key) ? Color(hex: 0x16201B, opacity: 0.16) : .clear
        shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(border, lineWidth: 1))
            .shadow(color: lift, radius: 5, y: 4)
    }
}

/// `.chip`: 42pt glass pill, 14pt medium, 16pt in (the date choices and the sheets' filters).
/// `fill` stretches it, `leading` puts the label on the left (the date choices).
private struct AddChip: View {
    var label: String
    var on: Bool
    var size: CGFloat
    var height: CGFloat
    var pad: CGFloat
    var fill: Bool
    var leading: Bool
    var action: () -> Void

    init(_ label: String, on: Bool, size: CGFloat = 14, height: CGFloat = 42, pad: CGFloat = 16, fill: Bool = false,
         leading: Bool = false, action: @escaping () -> Void) {
        self.label = label; self.on = on; self.size = size; self.height = height; self.pad = pad
        self.fill = fill; self.leading = leading; self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(label).font(.geist(size, .medium)).lineLimit(1)
                .padding(.horizontal, pad)
                .frame(maxWidth: fill ? .infinity : nil, minHeight: height, alignment: leading ? .leading : .center)
                .foregroundStyle(on ? Tok.onLit : AddInk.chipText)
                .background { AddFill(shape: Capsule(), on: on, kind: .chip) }
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Fix28Log `.lsg button`: a third of the capsule, 44pt, 14pt semibold in the soft colour; the
/// picked one lit mint with dark ink.
private struct AddTypeButton: View {
    var label: String
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.geist(14, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(on ? AddInk.litInk : AddInk.soft)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on { Capsule().fill(AddInk.litGradient) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Fix28Log `.rw3 button` (open Duo): a 48pt capsule, 14pt medium on the faint wash, lit mint
/// with semibold dark ink when picked. `face`: the person's 22pt coin face before the name.
/// `fill` false: as wide as its words ("All 11").
private struct AddRowChip: View {
    var label: String
    var on: Bool
    var face: Who? = nil
    var size: CGFloat = 14
    var fill = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let face { AddFace(who: face, size: 22) }
                Text(label)
                    .font(.geist(size, on ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, fill ? 6 : 14)
            .frame(maxWidth: fill ? .infinity : nil, minHeight: 48)
            .foregroundStyle(on ? AddInk.litInk : Tok.text)
            .background {
                if on {
                    Capsule().fill(AddInk.litGradient)
                } else {
                    Capsule().fill(AddInk.wash).overlay(Capsule().strokeBorder(AddInk.line, lineWidth: 1))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Fix28Log `.cg button`: one jar as one tile (16 corner, `height` high), the 20pt emoji over
/// the 12pt name inside it, on the faint wash; picked, the whole tile lights mint.
private struct AddJarTile: View {
    var icon: String
    var name: String
    var on: Bool
    var height: CGFloat
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Button(action: action) {
            VStack(spacing: height >= 56 ? 5 : 2) {
                Text(icon).font(.system(size: height >= 50 ? 20 : 17))
                Text(name)
                    .font(.geist(12, on ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.92)
            }
            .padding(.horizontal, 2)
            .foregroundStyle(on ? AddInk.litInk : Tok.text)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                if on {
                    shape.fill(AddInk.litGradient)
                } else {
                    shape.fill(AddInk.wash).overlay(shape.strokeBorder(AddInk.line, lineWidth: 1))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// `.key`: glass pill (`--kh` high, 24pt digits), lit mint (ink in Paper) while pressed.
private struct AddKeyStyle: ButtonStyle {
    var height: CGFloat
    var font: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        AddKeyBody(configuration: configuration, height: height, font: font)
    }
}

private struct AddKeyBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat
    let font: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let down = configuration.isPressed
        configuration.label
            .font(.geist(font))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .foregroundStyle(down ? Tok.onLit : AddInk.keyText)
            .background {
                if down {
                    Capsule().fill(AddInk.keyDown).shadow(color: AddInk.keyGlow, radius: 14)
                } else {
                    AddFill(shape: Capsule(), on: false, kind: .key)
                }
            }
            .contentShape(Capsule())
            .scaleEffect(down && !reduce ? 0.94 : 1)
            .animation(Motion.quick, value: down)
    }
}

/// `.gb.zb`, the board's Save size: 56pt, 16pt semibold. `dim`: it can't save yet but still
/// answers a tap ("Pick a jar first" opens the jars).
private struct AddSaveStyle: ButtonStyle {
    var dim = false
    func makeBody(configuration: Configuration) -> some View { AddSaveBody(configuration: configuration, dim: dim) }
}

private struct AddSaveBody: View {
    let configuration: ButtonStyleConfiguration
    var dim = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        configuration.label
            .font(.geist(16, .semibold))
            .lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(Tok.primaryText)
            .padding(.horizontal, 26)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background { GlowFill(kind: .primary) }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
            .opacity(enabled && !dim ? 1 : 0.42)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// `.gg`: the Done glass (white glass with a mint underglow and a soft drop in Paper).
private struct AddGlassFill<S: InsettableShape>: View {
    var shape: S
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark {
            shape.fill(LinearGradient(colors: [.white.opacity(0.11), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        } else {
            shape.fill(LinearGradient(colors: [.white.opacity(0.96), .white.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0x3CAA8C, opacity: 0), location: 0.6),
                                                           .init(color: Color(hex: 0x3CAA8C, opacity: 0.3), location: 1)],
                                                   startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(Color(hex: 0x16201B, opacity: 0.16), lineWidth: 1))
                .shadow(color: Color(hex: 0x16201B, opacity: 0.2), radius: 6, y: 5)
        }
    }
}

/// `.pill`: frosted dark glass (white in Paper).
private struct AddPillFill<S: InsettableShape>: View {
    var shape: S
    var body: some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill(AddInk.pillFill))
            .overlay(shape.strokeBorder(AddInk.pillBorder, lineWidth: 1))
            .shadow(color: AddInk.pillShadow, radius: 11, y: 8)
    }
}

/// The board's small Done button (`.gg`, 36pt, 13pt).
private struct AddDoneButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("Done").font(.geist(13, .semibold)).foregroundStyle(AddInk.glassInk)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background { AddGlassFill(shape: Capsule()) }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.95))
    }
}

// MARK: - Round 28: place, tiles, choices, the saved bar

/// Fix28Log `.lrn`: "✨ Like last time" inside the field (lime to sky, dark ink in both looks).
private struct AddLikeLastTime: View {
    var body: some View {
        Text("✨ Like last time")
            .font(.geist(13, .semibold))
            .foregroundStyle(Color(hex: 0x08110D))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background {
                Capsule().fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
                                              startPoint: .leading, endPoint: .trailing))
            }
            .accessibilityLabel("Like last time: jar, who and paid from are filled in from the last time")
    }
}

/// Fix28Log `.rec button`: a 44pt outlined pill, 13pt; the picked one lit with the accent edge.
private struct AddRecentChip: View {
    var label: String
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.geist(13, .medium))
                .lineLimit(1)
                .foregroundStyle(Tok.text)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    Capsule().fill(on ? AddInk.wash : Color.clear)
                        .overlay(Capsule().strokeBorder(on ? Tok.cap : AddInk.line, lineWidth: on ? 1.5 : 1))
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Fix28Log `.s3 button`: one of the three tiles over the keypad (22 corner, the 24pt icon over
/// a 14pt semibold name, faint glass). `open`: its choices show (a 2pt mint ring); `ask`: nothing
/// picked yet (a dashed yellow edge, with words that say so, never colour alone); `enabled`
/// false: fixed (Income, a pot).
private struct AddPickTile<Icon: View>: View {
    var name: String
    var height: CGFloat
    var open: Bool
    var ask = false
    var enabled = true
    var a11y: String
    var action: () -> Void
    @ViewBuilder var icon: Icon

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: action) {
            VStack(spacing: 6) {
                icon.frame(height: 28)
                Text(name)
                    .font(.geist(14, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .foregroundStyle(Tok.text)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                shape.fill(LinearGradient(colors: [AddInk.tileTop, AddInk.tileBottom], startPoint: .top, endPoint: .bottom))
                    .overlay {
                        if ask {
                            shape.strokeBorder(AddInk.ask, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        } else {
                            shape.strokeBorder(AddInk.line, lineWidth: 1)
                        }
                    }
            }
            .overlay {
                if open {
                    shape.inset(by: -1).stroke(Tok.cap, lineWidth: 2)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .disabled(!enabled)
        .accessibilityLabel(a11y)
        .accessibilityValue(open ? "Choices showing" : "")
    }
}

/// Fix28Log `.p3 button`: an account as a card in its own colours (the cards' palette on a
/// diagonal, with their sheen), 20 corner, `height` high, white 16pt semibold name on the left
/// and the 13pt digits on the right; picked, a 2.5pt mint ring 2pt outside the edge. No
/// colours: the plain glass "All" card.
private struct AddAccountCard: View {
    var name: String
    var tail: String
    var colors: [Color]
    var on: Bool
    var height: CGFloat
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        let plain: Bool = colors.isEmpty
        Button(action: action) {
            HStack(spacing: 8) {
                Text(name)
                    .font(.geist(16, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text(tail)
                    .font(.geist(13, .medium))
                    .lineLimit(1)
                    .opacity(0.85)
                    .fixedSize()
            }
            .padding(.horizontal, 18)
            .foregroundStyle(plain ? Tok.text : Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background { face(shape, plain: plain) }
            .overlay {
                if on {
                    shape.inset(by: -3.25).stroke(Tok.cap, lineWidth: 2.5)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private func face(_ shape: RoundedRectangle, plain: Bool) -> some View {
        if plain {
            shape.fill(AddInk.wash).overlay(shape.strokeBorder(AddInk.line, lineWidth: 1))
        } else {
            let sheen = LinearGradient(stops: [.init(color: .white.opacity(0.18), location: 0), .init(color: .white.opacity(0), location: 0.42)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
            shape.fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(shape.fill(sheen))
                .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        }
    }
}

/// Fix28Log `.w3 button`: a tall button (28 corner) with the person's 54pt coin face (Joint:
/// both, 40pt) over the 16pt name; picked, a 2.5pt mint ring inside the edge.
private struct AddWhoButton: View {
    var who: Who
    var name: String
    var on: Bool
    var height: CGFloat
    var action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        Button(action: action) {
            VStack(spacing: 12) {
                AddFace(who: who, size: 54, pair: 40)
                Text(name).font(.geist(16, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6)
            .foregroundStyle(Tok.text)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background { shape.fill(AddInk.wash).overlay(shape.strokeBorder(AddInk.line, lineWidth: 1)) }
            .overlay {
                if on {
                    shape.strokeBorder(Tok.cap, lineWidth: 2.5)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The boards' coin faces: mint for the first of you, lilac for the second, both for Joint
/// (`pair` each, overlapping by 8pt as the boards draw them).
private struct AddFace: View {
    var who: Who
    var size: CGFloat
    var pair: CGFloat? = nil

    static let colorA = Color(hex: 0x9FE8D0)
    static let colorB = Color(hex: 0xDDB0F5)

    var body: some View {
        Group {
            if who == .joint {
                let each: CGFloat = pair ?? size * 0.78
                HStack(spacing: -8) {
                    AddFaceDisc(fill: AddFace.colorA, size: each)
                    AddFaceDisc(fill: AddFace.colorB, size: each)
                }
            } else {
                AddFaceDisc(fill: who == .a ? AddFace.colorA : AddFace.colorB, size: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One face, drawn from the board's 40×40 SVG.
private struct AddFaceDisc: View {
    var fill: Color
    var size: CGFloat

    var body: some View {
        Canvas { ctx, sz in
            let s: CGFloat = sz.width / 40
            let disc = Path(ellipseIn: CGRect(x: 1.5 * s, y: 1.5 * s, width: 37 * s, height: 37 * s))
            ctx.fill(disc, with: .color(fill))
            ctx.stroke(disc, with: .color(.white), lineWidth: 2 * s)
            let ink = Color(hex: 0x14231C)
            let eyes: [CGFloat] = [14.5, 25.5]
            for x in eyes {
                let eye = CGRect(x: (x - 1.9) * s, y: (19 - 1.9) * s, width: 3.8 * s, height: 3.8 * s)
                ctx.fill(Path(ellipseIn: eye), with: .color(ink))
            }
            var smile = Path()
            smile.move(to: CGPoint(x: 15.5 * s, y: 24 * s))
            smile.addQuadCurve(to: CGPoint(x: 24.5 * s, y: 24 * s), control: CGPoint(x: 20 * s, y: 28.5 * s))
            ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 2 * s, lineCap: .round))
        }
        .frame(width: size, height: size)
    }
}

/// Fix28Saved `.tst`: the bar on the page Log spending closed to. One coin drops into a small
/// jar beside "64 in Dining out" over "156 left · by Bashar", and the jar's emoji on the right.
/// VoiceOver reads it as one line (`note.spoken`). Reduce Motion: the coin is already in.
/// The glass, timer and placing are `ShellToasts`'.
struct SavedSpendBar: View {
    var note: SavedNote

    var body: some View {
        HStack(spacing: 12) {
            SavedCoinJar()
            VStack(alignment: .leading, spacing: 3) {
                Text(note.title)
                    .font(.geist(17, .semibold))
                    .foregroundStyle(Tok.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(note.detail)
                    .font(.geist(13))
                    .foregroundStyle(Tok.sub2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let icon = note.icon {
                Text(icon).font(.system(size: 24))
            }
        }
        .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 8)
        .frame(minHeight: 66)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.spoken)
    }
}

/// The board's small jar (46×54, drawn at 42×50): lid, glass, a little liquid, and the coin that
/// drops in (1.1s, after 0.8s, as `zdrp`).
private struct SavedCoinJar: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var dropped = false

    private static let k: CGFloat = 42.0 / 46.0

    var body: some View {
        let k = SavedCoinJar.k
        let coinY: CGFloat = dropped ? 22 : -12
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 3.5 * k, style: .continuous)
                .fill(Color(hex: 0xBDEFD9))
                .frame(width: 28 * k, height: 7 * k)
                .offset(x: 9 * k, y: 2 * k)
            RoundedRectangle(cornerRadius: 12 * k, style: .continuous)
                .fill(Color.white.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 12 * k, style: .continuous).strokeBorder(Tok.text.opacity(0.45), lineWidth: 1.5))
                .frame(width: 38 * k, height: 42 * k)
                .offset(x: 4 * k, y: 10 * k)
            SavedLiquid()
                .fill(Color(hex: 0xA9EBC9))
                .frame(width: 46 * k, height: 54 * k)
            Circle()
                .fill(Color(hex: 0xF3E56B))
                .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                .frame(width: 16 * k, height: 16 * k)
                .offset(x: 15 * k, y: coinY * k)
        }
        .frame(width: 46 * k, height: 54 * k, alignment: .topLeading)
        .clipShape(Rectangle())
        .accessibilityHidden(true)
        .onAppear {
            if reduce {
                dropped = true
            } else {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.6).delay(0.8)) { dropped = true }
            }
        }
    }
}

/// The jar's liquid (M6 34 q9.5-4 17 0 t17 0 v7 q0 9-9 9 H15 q-9 0-9-9z in 46×54).
private struct SavedLiquid: Shape {
    func path(in r: CGRect) -> Path {
        let sx: CGFloat = r.width / 46
        let sy: CGFloat = r.height / 54
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * sx, y: r.minY + y * sy) }
        var path = Path()
        path.move(to: p(6, 34))
        path.addQuadCurve(to: p(23, 34), control: p(15.5, 30))
        path.addQuadCurve(to: p(40, 34), control: p(30.5, 38))
        path.addLine(to: p(40, 41))
        path.addQuadCurve(to: p(31, 50), control: p(40, 50))
        path.addLine(to: p(15, 50))
        path.addQuadCurve(to: p(6, 41), control: p(6, 50))
        path.closeSubpath()
        return path
    }
}

// MARK: - Sheets

/// The board's in-panel sheet (`.sheet`): 30pt top corners, the grab bar, rising from the
/// bottom of a half on the open Duo.
private struct AddPanelSheet<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
        VStack(spacing: 0) {
            Capsule().fill(AddInk.grab).frame(width: 40, height: 5).padding(.bottom, 12)
                .accessibilityHidden(true)
            content
        }
        .padding(.horizontal, 16).padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            shape.fill(LinearGradient(colors: [Tok.sheetTop, Tok.sheetBottom], startPoint: .top, endPoint: .bottom))
                .overlay(shape.stroke(AddInk.sheetBorder, lineWidth: 1))
                .shadow(color: AddInk.sheetShadow, radius: 20, y: -12)
                .ignoresSafeArea(edges: .bottom)
        }
        .foregroundStyle(Tok.text)
        .accessibilityAddTraits(.isModal)
    }
}

/// "All 24 categories": group chips, then every category by group (24 or more categories).
private struct AddCategoryList: View {
    var rows: [BudgetRow]
    var selected: String
    var onPick: (String) -> Void
    var onDone: () -> Void
    /// nil: all groups.
    @State private var group: CatGroup?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("All \(rows.count) categories").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                AddDoneButton(action: onDone)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    AddChip("All", on: group == nil, size: 13, height: 34, pad: 12) { group = nil }
                    ForEach(groups, id: \.0) { g in
                        AddChip(g.1, on: group == g.0, size: 13, height: 34, pad: 12) { group = g.0 }
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(groups.filter { group == nil || $0.0 == group }, id: \.0) { g in
                        Cap(g.1).padding(.top, 12).padding(.bottom, 8)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 60), spacing: 7)], spacing: 7) {
                            ForEach(rows.filter { $0.group == g.0 }) { r in
                                AddJarTile(icon: Catalog.emoji(r.id), name: r.name, on: selected == r.id, height: 66) { onPick(r.id) }
                            }
                        }
                    }
                }
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .mask { AddInk.listFade }
            .padding(.top, 2)
        }
    }

    /// The groups that have categories, in the usual order.
    private var groups: [(CatGroup, String)] {
        Catalog.groups.filter { g in rows.contains { $0.group == g.0 } }
    }
}

/// A group in the account list: an owner, or cash.
private enum AddOwner: Hashable {
    case who(Who), cash
    static func of(_ a: Account) -> AddOwner { a.type == .cash ? .cash : .who(a.who) }
}

/// "Paid from · 11 accounts": search by name or last four digits, owner chips, the accounts
/// grouped by owner (Joint, A, B, Cash) with their balances.
private struct AddAccountList: View {
    var title: String
    var accounts: [Account]
    var selected: String
    var ledger: Ledger
    var onPick: (String) -> Void
    var onDone: () -> Void
    @State private var query = ""
    /// nil: everyone.
    @State private var owner: AddOwner?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("\(title) · \(accounts.count) accounts").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                AddDoneButton(action: onDone)
            }
            SearchField(text: $query, prompt: "Name or last 4 digits")
                .padding(.top, 12)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    AddChip("All", on: owner == nil, size: 13, height: 34, pad: 12) { owner = nil }
                    ForEach(groups, id: \.self) { g in
                        AddChip(name(g), on: owner == g, size: 13, height: 34, pad: 12) { owner = g }
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(groups.filter { owner == nil || owner == $0 }, id: \.self) { g in
                        let list = shown.filter { AddOwner.of($0) == g }
                        if !list.isEmpty {
                            Cap(name(g)).padding(.top, 12).padding(.bottom, 2)
                            ForEach(Array(list.enumerated()), id: \.element.id) { i, a in row(a, first: i == 0) }
                        }
                    }
                    if shown.isEmpty {
                        Text("No account matches.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 16)
                    }
                }
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .mask { AddInk.listFade }
        }
    }

    private var groups: [AddOwner] {
        let all: [AddOwner] = [.who(.joint), .who(.a), .who(.b), .cash]
        return all.filter { g in accounts.contains { AddOwner.of($0) == g } }
    }

    private func name(_ g: AddOwner) -> String {
        switch g {
        case .who(let w): return ledger.name(w)
        case .cash: return "Cash"
        }
    }

    private var shown: [Account] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return accounts.filter { a in
            if let owner, AddOwner.of(a) != owner { return false }
            if q.isEmpty { return true }
            return a.name.lowercased().contains(q) || (a.last4 ?? "").contains(q) || (a.bank ?? "").lowercased().contains(q)
        }
    }

    /// `.lrow`: name, "··4821 · Joint" under it, the balance (13pt) on the right.
    private func row(_ a: Account, first: Bool) -> some View {
        let bal = ledger.balance(a)
        let last4: String? = a.last4.flatMap { $0.isEmpty ? nil : "··" + $0 }
        let sub = [last4, name(AddOwner.of(a))].compactMap { $0 }.joined(separator: " · ")
        return Button {
            onPick(a.id)
        } label: {
            ListRow(title: a.name, sub: sub, first: first, selected: selected == a.id, trailing: {
                Text(ledger.money.num(bal)).font(.geist(13)).foregroundStyle(bal < 0 ? Tok.hot : Tok.sub)
                    .lineLimit(1).fixedSize()
            })
        }
        .buttonStyle(.press)
    }
}

// MARK: Pick a date

/// The calendar for "Pick a date…".
@MainActor
private struct AddDateSheet: View {
    @Binding var date: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pick a date").font(.geist(17, .semibold)).foregroundStyle(Tok.text).accessibilityAddTraits(.isHeader)
                Spacer()
                GlowButton("Done", kind: .primary, compact: true) { dismiss() }
            }
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(Tok.cap)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 22)
        .presentationDetents([.medium, .large])
        .glassSheetBackground()
        .presentationCornerRadius(30)
        .presentationDragIndicator(.visible)
    }
}

/// Wrapping row layout for chips (the same idea as `FlowRow` in Glass.swift; other screens use this name).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > w { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); maxX = max(maxX, x - spacing)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
