import SwiftUI

// Want to buy › Add (Round 28: Fix28WantAdd and Fix28WantAddPaper): "Something new", the price on
// the LCD typed on the keypad, the name (with its picture), the pictures, then one question:
// ❄️ Wait first (2 days, 1 week or payday, as Wait26 parked things), 🫙 Save up (− "300 a month ·
// Ready in Mar" +, one coin a month) or 🛍️ Buy now ("Opens Log spending, filled in"). The button
// says what happens: Put it on ice, Start saving or Log it now.
//
// A focused page like Log spending (fix 21): no tabs and no plus around it (the shell hides them
// for a page that `Route.closes`), only ×, and the last button always in view.
// Open Duo: the form left, the keypad and the button right; the rail keeps only ×. Folded: one
// column with no row of pictures (the picture in the name field picks one). Upright: × beside the
// title. Folded and upright, the form scrolls and the keypad and the button stay at the foot (the
// keyboard takes the keypad's place while naming). Nothing is saved until the button; Buy now
// saves nothing itself: once Log spending saves the entry, it's on the Bought list.

/// The one question.
enum WantWay: CaseIterable {
    case wait, save, buy

    var icon: String {
        switch self {
        case .wait: return "❄️"
        case .save: return "🫙"
        case .buy: return "🛍️"
        }
    }

    var title: String {
        switch self {
        case .wait: return "Wait first"
        case .save: return "Save up"
        case .buy: return "Buy now"
        }
    }

    /// What the button says.
    var action: String {
        switch self {
        case .wait: return "Put it on ice"
        case .save: return "Start saving"
        case .buy: return "Log it now"
        }
    }
}

@MainActor
struct WantAddView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.barInset) private var barInset
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var amount = ""
    @State private var name = ""
    @State private var icon = WantList.defaultIcon
    @State private var way: WantWay = .wait
    @State private var length: WaitLength = .twoDays
    @State private var months = 3
    @State private var done = false
    @FocusState private var naming: Bool

    private var wide: Bool { router.isWide && !halfPane }
    private var size: WantSize { wide ? .duo : (railShown ? .fold : .up) }
    private var value: Double { BillAmount.value(amount) }

    var body: some View {
        Group {
            if let L = store.ledger() {
                if wide { wideBody(L) } else { narrowBody(L) }
            }
        }
        .pageBackground()
        // Fix 27: the usual green, at 42% (Fix28WantAdd).
        .environment(\.pageGlow, .green)
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Layouts

    /// The form up to the hinge (14 / 20 / 14), the keypad and the button to the rail (18 / 14 / 12).
    private func wideBody(_ L: Ledger) -> some View {
        GeometryReader { g in
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) { form(L) }
                        .padding(.top, 14).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .frame(width: left)
                VStack(alignment: .leading, spacing: 10) {
                    keypad
                    saveButton(L)
                    Spacer(minLength: 0)
                }
                .padding(.top, 24).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// Folded (16 left, 8 before the rail) and upright (18 each side): one column. Fix 21: the form
    /// scrolls; the keypad and the button stay at the foot, as on Log spending, so the last button
    /// is always in view. While the name is typed the keyboard takes the keypad's place.
    private func narrowBody(_ L: Ledger) -> some View {
        let lead: CGFloat = railShown ? 16 : 18
        let trail: CGFloat = railShown ? 8 : 18
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) { form(L) }
                    .padding(.top, 18)
                    .padding(.leading, lead)
                    .padding(.trailing, trail)
                    .padding(.bottom, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            VStack(spacing: 10) {
                if !naming {
                    keypad.transition(.opacity)
                }
                saveButton(L)
            }
            .padding(.leading, lead)
            .padding(.trailing, trail)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .animation(Motion.pick(reduce, Motion.quick), value: naming)
        }
    }

    @ViewBuilder
    private func form(_ L: Ledger) -> some View {
        header
        WantLCD(text: amount, currency: L.money.currency, height: lcdHeight)
        nameField
        if size != .fold { pictures }
        ways
        detail(L)
    }

    /// The LCD: 120 open, 64 folded, 104 upright.
    private var lcdHeight: CGFloat { size == .duo ? 120 : (size == .fold ? 64 : 104) }

    /// Upright: × (50, nav glass) beside "Want to buy" over "Something new". Open and folded: the
    /// rail's × closes.
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if !router.isWide && !railShown {
                Button { close() } label: {
                    LineGlyph(name: "xmark", size: 22, weight: 2.4)
                        .foregroundStyle(Tok.text)
                        .frame(width: 50, height: 50)
                        .navGlass(radius: 25)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityLabel("Close")
                .accessibilityHint("Back to Want to buy, without saving")
            }
            PageTitle(cap: "Want to buy", title: "Something new")
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: !router.isWide && !railShown ? 50 : 0)
        }
        .padding(.horizontal, 4)
    }

    /// ".wht": the picture (tap for another) and the name, 48 tall.
    private var nameField: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(WantList.pictures.map { $0.icon } + WantList.morePictures, id: \.self) { (e: String) in
                    Button(e) { pickPicture(e) }
                }
            } label: {
                Text(icon).font(.system(size: 20)).frame(width: 36, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Picture, \(icon)")
            .accessibilityHint("Picks another picture")
            TextField("", text: $name, prompt: Text("What do you want?").foregroundStyle(Tok.placeholder))
                .font(.geist(16, .medium))
                .foregroundStyle(Tok.text)
                .focused($naming)
                .submitLabel(.done)
                .accessibilityLabel("Name")
        }
        .padding(.leading, 12).padding(.trailing, 6)
        .frame(height: 48)
        .background(Capsule().fill(WantInk.wash))
        .overlay(Capsule().strokeBorder(WantInk.line, lineWidth: 1))
    }

    /// ".pks": the five pictures and More (60 tall, 72 open; 20 corners), the picked one ringed.
    private var pictures: some View {
        let h: CGFloat = size == .duo ? 72 : 60
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return HStack(spacing: 8) {
            ForEach(0..<WantList.pictures.count, id: \.self) { (k: Int) in
                let pic: String = WantList.pictures[k].icon
                let on: Bool = icon == pic
                Button { pickPicture(pic) } label: {
                    Text(pic).font(.system(size: 28))
                        .frame(maxWidth: .infinity, minHeight: h)
                        .background(shape.fill(WantInk.wash))
                        .overlay(shape.strokeBorder(on ? WantInk.ring : WantInk.line, lineWidth: on ? 2.5 : 1))
                        .contentShape(shape)
                }
                .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
                .accessibilityLabel(WantList.pictures[k].name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Menu {
                ForEach(WantList.morePictures, id: \.self) { (e: String) in
                    Button(e) { pickPicture(e) }
                }
            } label: {
                let more: Bool = !WantList.pictures.contains { $0.icon == icon } && icon != WantList.defaultIcon
                Text(more ? icon : "⋯").font(.system(size: more ? 28 : 24, weight: .semibold))
                    .foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, minHeight: h)
                    .background(shape.fill(WantInk.wash))
                    .overlay(shape.strokeBorder(more ? WantInk.ring : WantInk.line, lineWidth: more ? 2.5 : 1))
                    .contentShape(shape)
            }
            .accessibilityLabel("More pictures")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Picture")
    }

    private func pickPicture(_ e: String) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { icon = e }
    }

    /// ".way": Wait first, Save up, Buy now (92 tall, 70 folded; 24 corners); the picked one light.
    private var ways: some View {
        let h: CGFloat = size == .fold ? 70 : 92
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return HStack(spacing: 8) {
            ForEach(WantWay.allCases, id: \.self) { (w: WantWay) in
                let on: Bool = way == w
                Button {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { way = w }
                } label: {
                    VStack(spacing: 8) {
                        Text(w.icon).font(.system(size: 26)).accessibilityHidden(true)
                        Text(w.title).font(.geist(14, .semibold))
                            .foregroundStyle(on ? WantInk.pickInk : Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: h)
                    .background {
                        if on {
                            shape.fill(WantInk.picked)
                        } else {
                            shape.fill(WantInk.wash).overlay(shape.strokeBorder(WantInk.line, lineWidth: 1))
                        }
                    }
                    .contentShape(shape)
                }
                .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
                .accessibilityLabel(w.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How")
    }

    /// ".card.dtl": how long it waits, the months to save over, or what Buy now does.
    @ViewBuilder
    private func detail(_ L: Ledger) -> some View {
        Group {
            switch way {
            case .wait:
                HStack(spacing: 8) {
                    ForEach(WaitLength.allCases) { (l: WaitLength) in
                        WantChoice(title: l.label, on: length == l) {
                            withAnimation(Motion.pick(reduce, Motion.quick)) { length = l }
                        }
                        .accessibilityLabel(l == .payday ? "Until payday" : l.label)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("How long to wait")
            case .save:
                WantMonthsRow(amount: value, months: $months, nowYm: L.calendarYm, money: L.money)
            case .buy:
                Text("Opens Log spending, filled in")
                    .font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 30) }
    }

    /// ".kp": 1–9, point, 0, delete; three across, 7 apart (84 tall open, 44 folded, 62 upright).
    private var keypad: some View {
        let h: CGFloat = size == .duo ? 84 : (size == .fold ? 44 : 62)
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 7), count: 3)
        let keys: [String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]
        return LazyVGrid(columns: cols, spacing: 7) {
            ForEach(keys, id: \.self) { (k: String) in
                WantKey(key: k, height: h) { press(k) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keypad")
    }

    private func press(_ k: String) {
        naming = false
        let next: String = BillAmount.press(amount, k, fresh: false)
        withAnimation(Motion.pick(reduce, .snappy(duration: 0.15))) { amount = next }
    }

    /// Put it on ice, Start saving or Log it now (52, the primary glow); waits for a price.
    private func saveButton(_ L: Ledger) -> some View {
        let ready: Bool = value >= 0.005
        return GlowButton(way.action, kind: .primary, full: true, height: 52) { save(L) }
            .opacity(ready ? 1 : 0.45)
            .accessibilityHint(ready ? hint(L) : "Type the price first")
    }

    private func hint(_ L: Ledger) -> String {
        switch way {
        case .wait:
            let due: String = WaitList.due(from: L.todayIso, length: length, payday: StudioPlan.payday(L.household))
            return "Puts it on ice until \(length == .payday ? "payday" : WaitList.dayWord(due, today: L.todayIso))"
        case .save:
            return "Starts saving up for it, a coin a month"
        case .buy:
            return "Opens Log spending with it filled in"
        }
    }

    // MARK: Actions

    private func close() {
        naming = false
        withAnimation(Motion.pick(reduce)) { router.back() }
    }

    private func save(_ L: Ledger) {
        guard !done else { return }
        let price: Double = value
        guard price >= 0.005 else {
            AccessibilityNotification.Announcement("Type the price first").post()
            return
        }
        naming = false
        let trimmed: String = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title: String = trimmed.isEmpty ? "Something" : trimmed
        let cat: String = L.catOr(WantList.category(for: icon))
        let me: Who = store.me
        done = true
        switch way {
        case .wait:
            let id: String = WantList.newId("w")
            let today: String = L.todayIso
            let w: WaitItem = WantList.newWaiting(id: id, name: title, icon: icon, amt: price, cat: cat, length: length,
                                                  today: today, payday: StudioPlan.payday(L.household), me: me)
            store.updateHousehold(["waitList.\(id)": WantList.fields(w)])
            AccessibilityNotification.Announcement("\(title) is on ice. It asks again \(WaitList.dayWord(w.due, today: today))").post()
            close()
            // The first thing put on ice asks for notifications ("Still want it?" on its day).
            let s = store
            Task { @MainActor in
                _ = await LocalReminders.requestIfNeeded()
                if let fresh = s.ledger() { await WaitReminders.refresh(fresh) }
            }
        case .save:
            let p: Planned = WantList.newSaving(name: title, icon: icon, amt: price, cat: cat, months: months,
                                                nowYm: L.calendarYm, me: me)
            store.writeWants(save: p)
            AccessibilityNotification.Announcement("Saving up for \(title)").post()
            close()
        case .buy:
            let w = WantBuy(id: WantList.newId("b"), source: .fresh, name: title, icon: icon, amt: price, cat: cat, saved: 0)
            close()
            WantMoves.buy(w, L, store, router)
        }
    }
}

// MARK: Pieces

/// ".lcd": the pale green screen (23 corners) in the dark bezel (30 corners, 8 in), the price on
/// the right in Geist Mono (54, as big as fits), "0" before anything is typed.
struct WantLCD: View {
    var text: String
    var currency: String
    var height: CGFloat

    var body: some View {
        let screen = RoundedRectangle(cornerRadius: 23, style: .continuous)
        let bezel = RoundedRectangle(cornerRadius: 30, style: .continuous)
        let shown: String = text.isEmpty ? "0" : text
        let big: CGFloat = min(54, height * 0.62)
        ZStack(alignment: .trailing) {
            screen.fill(RadialGradient(stops: [Gradient.Stop(color: Color(hex: 0xC9D8CC), location: 0),
                                               Gradient.Stop(color: Color(hex: 0x9DB0A3), location: 0.6),
                                               Gradient.Stop(color: Color(hex: 0x7E9386), location: 1)],
                                       center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0, endRadius: height * 2.6))
            screen.strokeBorder(Color(hex: 0x101612, opacity: 0.25), lineWidth: 2).blur(radius: 3)
            Text(shown)
                .font(.geistMono(big, .medium))
                .tracking(-0.02 * big)
                .foregroundStyle(Color(hex: 0x121813))
                .shadow(color: Color(hex: 0x101612, opacity: 0.15), radius: 0, x: 2, y: 3)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.horizontal, 20)
        }
        .frame(height: height)
        .clipShape(screen)
        .padding(8)
        .background {
            bezel.fill(LinearGradient(colors: [Color(hex: 0x2B3330), Color(hex: 0x0C0F0E)], startPoint: .top, endPoint: .bottom))
                .overlay(bezel.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.2), Color.white.opacity(0)],
                                                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.1)), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.45), radius: 20, y: 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.isEmpty ? "Price, nothing typed yet" : "Price, \(currency) \(shown)")
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// ".key": a pill (24pt digits) on soft glass with a hairline (Paper: white).
struct WantKey: View {
    var key: String
    var height: CGFloat
    var tap: () -> Void

    private static let top = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.09, paper: 1)
    private static let bottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.66)
    private static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.12)

    var body: some View {
        Button(action: tap) {
            Group {
                if key == "⌫" {
                    Image(systemName: "delete.left").font(.system(size: 20, weight: .medium))
                } else {
                    Text(key).font(.geist(24))
                }
            }
            .foregroundStyle(Tok.text)
            .frame(maxWidth: .infinity, minHeight: max(44, height))
            .background(Capsule().fill(LinearGradient(colors: [WantKey.top, WantKey.bottom], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(WantKey.edge, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(key == "⌫" ? "Delete" : key == "." ? "Point" : key)
    }
}
