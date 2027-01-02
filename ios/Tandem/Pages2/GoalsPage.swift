import SwiftUI
import AppKit
import UniformTypeIdentifiers

// Goals (Round 29, board MacGoals), from the iPhone's Goals (Goal25: "your pots, as pictures";
// GoalScreens). The maths is `GoalArt` (Model).
//
// Each goal is a picture that fills with colour from the bottom as its pot fills: grey above a white
// wavy waterline, colour below it. One of four drawn pictures (beach, house, school bag, lighthouse;
// Tandem's asset catalog) or the couple's own photo (`goalPhotos/{goal id}`, so both phones and the
// Mac see it).
// Left: the goals two across (the picked one ringed); under them, kept from before, trips and events
// with their budgets (Log spend, Edit) and what all the goals hold together.
// Right: the picked goal big, then its card: the name, what's in it, what's left and when it's ready;
// − the amount + and "Hold to add" (its monthly amount, or 500, never past the goal; Return works too;
// the Undo bar takes it back); the picture picker (four pictures and your photo); and Add money,
// Withdraw and Edit goal (the pot panel, with auto-save, round-ups and Delete).
// The toolbar: what's in every goal and "+ Goal". Right-click a goal for Add money, Withdraw, Edit
// and Delete. Reduce Motion: the water stands still.

@MainActor
struct MacGoalsPage: View {
    @State private var undo: MacPlanUndo?

    var body: some View {
        MacScreen(cap: "Savings", glow: .goals, minHeight: 600) {
            MacGoalsToolbar()
        } content: {
            MacGoalsBoard(undo: $undo)
        }
        .macPlanUndo($undo)
    }
}

/// What's in every goal, and + Goal.
@MainActor
private struct MacGoalsToolbar: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        HStack(spacing: 14) {
            if let L = store.ledger(), !L.goals.isEmpty {
                Text(L.money.num(L.inPots)).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .accessibilityLabel("Saved in all goals, \(L.money.f(L.inPots))")
            }
            GlowButton("+ Goal", kind: .glass, compact: true, height: 38, fontSize: 14, hPad: 16) {
                router.open(.pot(nil))
            }
            .help("A new goal to save towards")
            .accessibilityLabel("New goal")
        }
    }
}

@MainActor
private struct MacGoalsBoard: View {
    @Binding var undo: MacPlanUndo?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.macNarrow) private var narrow
    @Environment(\.macScreenSize) private var size
    @State private var selected: String?
    /// The amount "Hold to add" puts in (nil: the goal's own, `GoalArt.holdAmount`).
    @State private var amount: Double?
    @State private var typed = AmountEntry()
    @State private var deleteId: String?
    @State private var removePhotoId: String?
    @State private var choosing = false
    @State private var photoGoal: String?
    @State private var savingPhoto = false

    var body: some View {
        if let L = store.ledger() {
            let cur: Goal? = current(L)
            MacColumns([.flex(1.26, min: 380), .flex(1, min: 330)], spacing: narrow ? 14 : MacScreenMetrics.gap) {
                left(L, cur)
                right(L, cur)
            }
            .onChange(of: cur?.id) { _, _ in amount = nil }
            // A goal deleted (here, in its panel or on a phone): its Undo goes with it.
            .onChange(of: L.goals.map(\.id)) { old, new in
                if !Set(old).subtracting(new).isEmpty { undo = nil }
            }
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.image]) { result in usePhoto(result) }
            .confirmationDialog("Delete this goal?", isPresented: deleting, titleVisibility: .visible,
                                presenting: deleteId.flatMap { id in L.goals.first { $0.id == id } }) { g in
                Button("Delete \(g.name)", role: .destructive) { delete(g, L) }
                Button("Keep it", role: .cancel) { deleteId = nil }
            } message: { g in
                Text(deleteText(g, L))
            }
            .confirmationDialog("Remove your photo?", isPresented: removingPhoto, titleVisibility: .visible,
                                presenting: removePhotoId.flatMap { id in L.goals.first { $0.id == id } }) { g in
                Button("Remove photo", role: .destructive) {
                    store.removeGoalPhoto(g.id, fallback: GoalArt.guess(g.name).rawValue)
                    removePhotoId = nil
                }
                Button("Keep it", role: .cancel) { removePhotoId = nil }
            } message: { g in
                Text("\(g.name) goes back to a drawn picture on both phones and the Mac.")
            }
        }
    }

    private func current(_ L: Ledger) -> Goal? {
        if let id = selected, let g = L.goals.first(where: { $0.id == id }) { return g }
        return L.goals.first
    }

    private var deleting: Binding<Bool> {
        Binding(get: { deleteId != nil }, set: { if !$0 { deleteId = nil } })
    }

    private var removingPhoto: Binding<Bool> {
        Binding(get: { removePhotoId != nil }, set: { if !$0 { removePhotoId = nil } })
    }

    private func pick(_ id: String) {
        MacMotion.run(reduce, Motion.quick) { selected = id }
    }

    // MARK: Left: the pictures, trips and events, all goals

    private func left(_ L: Ledger, _ cur: Goal?) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 14) {
                if L.goals.isEmpty {
                    EmptyState(icon: "🏖️", title: "No goals yet",
                               text: "A holiday, a car, a rainy-day fund: add what you’re saving toward and watch its picture fill with colour.",
                               action: (label: "New goal", run: { router.open(.pot(nil)) }))
                        .macPlanCard(vertical: 22, horizontal: 22)
                } else {
                    grid(L, cur)
                }
                trips(L).padding(.top, 8)
                if !L.goals.isEmpty { allGoals(L) }
            }
            .padding(6)
            .padding(.bottom, 64)
        }
        .scrollIndicators(.never)
        .padding(-6)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// Two across; with four or fewer they fill the page's height.
    private func grid(_ L: Ledger, _ cur: Goal?) -> some View {
        // Each tile has 6 around it for the ring.
        let rows: Int = max(1, (L.goals.count + 1) / 2)
        let fill: CGFloat = (size.height - 12) / CGFloat(min(2, rows)) - 12
        let tileH: CGFloat = rows <= 2 ? max(220, fill) : max(240, (size.height - 12) / 2.3 - 12)
        let cols: [GridItem] = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: cols, spacing: 12) {
            ForEach(L.goals) { g in
                tile(g, L, height: tileH, on: g.id == cur?.id)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Savings goals")
    }

    private func tile(_ g: Goal, _ L: Ledger, height: CGFloat, on: Bool) -> some View {
        let saved = L.saved(g)
        let pct: Int = GoalArt.percent(saved: saved, target: g.target)
        let badge: String = MacGoalsBoard.badge(g, saved: saved, L.money)
        let pic: GoalPicture = MacGoalPhotos.picture(g, store)
        return Button { pick(g.id) } label: {
            MacGoalTile(name: g.name, badge: badge, picture: pic, photo: MacGoalPhotos.photo(g, pic, store),
                        fill: GoalArt.fill(saved: saved, target: g.target), height: height, on: on, compact: narrow)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .macPlanHover()
        .help(g.name + " · right-click for more")
        .accessibilityLabel(g.target > 0 ? "\(g.name), \(pct)% full, \(L.money.f(saved)) of \(L.money.f(g.target))"
                            : "\(g.name), \(L.money.f(saved)) saved, no target yet")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint("Shows this goal on the right")
        .contextMenu {
            Button { deposit(g, amount: nil) } label: { Label("Add money…", systemImage: "arrow.down.circle") }
            Button { withdraw(g) } label: { Label("Withdraw…", systemImage: "arrow.up.circle") }
                .disabled(saved <= 0)
            Button { router.open(.pot(g)) } label: { Label("Edit goal", systemImage: "pencil") }
            Button(role: .destructive) { deleteId = g.id } label: { Label("Delete…", systemImage: "trash") }
        }
        .accessibilityActions {
            Button("Add money") { deposit(g, amount: nil) }
            Button("Edit goal") { router.open(.pot(g)) }
        }
    }

    // MARK: Right: the picked goal

    @ViewBuilder
    private func right(_ L: Ledger, _ g: Goal?) -> some View {
        if let g {
            let saved = L.saved(g)
            let pic: GoalPicture = MacGoalPhotos.picture(g, store)
            let fill: Double = GoalArt.fill(saved: saved, target: g.target)
            let pct: Int = GoalArt.percent(saved: saved, target: g.target)
            let badge: String = MacGoalsBoard.badge(g, saved: saved, L.money)
            VStack(spacing: 14) {
                MacGoalBigPicture(picture: pic, photo: MacGoalPhotos.photo(g, pic, store), fill: fill, badge: badge)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .frame(minHeight: 160)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(g.target > 0 ? "\(g.name), \(pic.label), \(pct)% full, \(L.money.f(saved)) of \(L.money.f(g.target))"
                                        : "\(g.name), \(pic.label), \(L.money.f(saved)) saved, no target yet")
                    .accessibilityAddTraits(.isImage)
                detail(L, g, saved: saved, pic: pic)
            }
            .frame(maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your goals show here as pictures that gain colour as they fill.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .macPlanCard(vertical: 18, horizontal: 18)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    /// The name, what's in it, what's left and when; − amount + and Hold to add; the picture picker;
    /// Add money, Withdraw and Edit goal.
    private func detail(_ L: Ledger, _ g: Goal, saved: Double, pic: GoalPicture) -> some View {
        let m = L.money
        let left: Double = max(0, g.target - saved)
        // A goal with no target (0) is never "reached": it just keeps what goes in.
        let open: Bool = g.target <= 0
        let when: String = open ? "no target yet" : readyWord(g, L, left: left)
        let spoken: String = open ? "\(g.name): \(m.f(saved)) saved, no target yet"
            : (left > 0 ? "\(g.name): \(m.f(saved)) saved, \(m.f(left)) \(when)" : "\(g.name): \(m.f(saved)) saved, goal reached")
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(g.name).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(m.num(saved)).font(.geist(narrow ? 38 : 46, .semibold)).tracking(em: -0.04, size: narrow ? 38 : 46)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(open ? "—" : m.num(left)).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text(when).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            hold(L, g, saved: saved)
            picker(g, pic)
            HStack(spacing: 8) {
                GlowButton("Add money…", kind: .outline, height: 34, fontSize: 13, hPad: 12) { deposit(g, amount: nil) }
                    .accessibilityHint("Opens a deposit into \(g.name) for any amount")
                GlowButton("Withdraw…", kind: .outline, height: 34, fontSize: 13, hPad: 12) { withdraw(g) }
                    .disabled(saved <= 0)
                    .accessibilityHint("Opens a withdrawal from \(g.name)")
                GlowButton("Edit goal", kind: .outline, height: 34, fontSize: 13, hPad: 12) { router.open(.pot(g)) }
                    .accessibilityHint("Opens the goal: target, auto-save, round-ups, delete")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macPlanCard(vertical: 18, horizontal: 18)
    }

    /// The pill on a picture: its percent, or what's in it when it has no target (0).
    static func badge(_ g: Goal, saved: Double, _ m: Money) -> String {
        g.target > 0 ? "\(GoalArt.percent(saved: saved, target: g.target))%" : m.num(saved)
    }

    /// "to go · Jul 2027": by its monthly amount, else the month it's needed by.
    private func readyWord(_ g: Goal, _ L: Ledger, left: Double) -> String {
        if g.target > 0 && left <= 0 { return "reached" }
        if g.monthly > 0 {
            let n = Int((left / g.monthly).rounded(.up))
            return "to go · " + DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true)
        }
        if let ym = GoalArt.neededBy(g.due) { return "to go · needed by " + DateKit.monthLabel(ym, short: true) }
        return "to go"
    }

    /// − the amount + and "Hold to add" (never past the goal), or a note once it's reached. A goal
    /// with no target (0) has no "past": its monthly amount (or 500) goes in, as much as you like.
    /// Click the amount to type any other (from 1); the button follows what's typed.
    @ViewBuilder
    private func hold(_ L: Ledger, _ g: Goal, saved: Double) -> some View {
        let m = L.money
        let open: Bool = g.target <= 0
        let cap: Double = open ? (g.monthly > 0 ? g.monthly : GoalArt.defaultStep) : GoalArt.holdAmount(g, saved: saved)
        let left: Double = open ? Double.greatestFiniteMagnitude : max(0, g.target - saved)
        let value: Double = min(amount ?? cap, left)
        let rule = TypedAmount(least: min(1, left), most: min(left, TypedAmount.ceiling), decimals: 2)
        // What Hold to add puts in: the amount being typed, or the one shown.
        let adding: Double = typed.now(value, key: g.id)
        if cap > 0 && value > 0 {
            HStack(spacing: 10) {
                RoundButton(icon: "minus", label: "\(m.f(100)) less", size: 32) {
                    let x: Double = typed.take(value, key: g.id)
                    amount = x > 100 ? max(min(100, left), x - 100) : x
                }
                .disabled(adding <= 100)
                TypeAmount(value: value, shown: TypedAmount.number(value), label: "Amount to add",
                           spoken: TypedAmount.label(value, m), entry: typed, key: g.id, savesOnLeaving: false, rule: rule,
                           size: 15, minWidth: 68, height: 32,
                           less: { if value > 100 { amount = max(min(100, left), value - 100) } },
                           more: { amount = min(left, value + 100) }, set: { amount = $0 })
                RoundButton(icon: "plus", label: "\(m.f(100)) more", size: 32) {
                    amount = min(left, typed.take(value, key: g.id) + 100)
                }
                .disabled(adding >= left)
                HoldButton("Hold to add \(TypedAmount.number(adding))", doneTitle: "Added \(TypedAmount.number(adding))", done: false,
                           holdingTitle: "Keep holding", kind: .primary, full: true,
                           voiceLabel: "Add \(TypedAmount.label(adding, m)) to \(g.name)", height: 48, fontSize: 15) {
                    add(g, typed.take(value, key: g.id), L)
                }
                .help("Hold, or press Return")
            }
        } else {
            Text("Goal reached. Add money any time below.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background { Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1.5) }
        }
    }

    /// Puts it in now, from the main account; the Undo bar takes it back out.
    private func add(_ g: Goal, _ value: Double, _ L: Ledger) {
        guard let from = L.mainAccountId else {
            deposit(g, amount: value)
            return
        }
        guard let t = store.depositToGoal(g, amount: value, from: from, today: L.todayIso) else { return }
        amount = nil
        let money: String = TypedAmount.label(value, L.money)
        let s = store
        undo = MacPlanUndo(text: "\(money) added to \(g.name)", hint: "Takes the \(money) back out of \(g.name)") {
            s.deleteEntry(t)
        }
    }

    // MARK: Picture picker

    /// The four pictures and your photo; the one in use ringed, the photo button dashed until
    /// there's a photo.
    private func picker(_ g: Goal, _ pic: GoalPicture) -> some View {
        HStack(spacing: 9) {
            ForEach(GoalPicture.drawn) { p in
                drawnButton(p, g, on: pic == p)
            }
            photoButton(g, on: pic == .photo)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pick the picture")
    }

    private func drawnButton(_ p: GoalPicture, _ g: Goal, on: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            if !on { store.setGoalPicture(g.id, p.rawValue) }
        } label: {
            Text(p.emoji).font(.system(size: 21))
                .frame(maxWidth: .infinity).frame(height: 46)
                .background(shape.fill(MacPlanInk.wash))
                .overlay(shape.strokeBorder(on ? MacPlanInk.ring : MacPlanInk.line, lineWidth: on ? 2.5 : 1.5))
                .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .help(p.label)
        .accessibilityLabel(p.label)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(on ? "" : "Shows \(g.name) as this picture on both phones and the Mac")
    }

    private func photoButton(_ g: Goal, on: Bool) -> some View {
        let img: NSImage? = MacGoalPhotos.image(store.goalPhoto(g.id))
        let busy: Bool = savingPhoto && photoGoal == g.id
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button {
            if img != nil && !on {
                store.setGoalPicture(g.id, GoalPicture.photo.rawValue)
            } else {
                photoGoal = g.id
                choosing = true
            }
        } label: {
            Color.clear
                .frame(maxWidth: .infinity).frame(height: 46)
                .overlay {
                    if let img {
                        Image(nsImage: img).resizable().scaledToFill()
                    } else {
                        Text("📷").font(.system(size: 21))
                    }
                }
                .overlay {
                    if busy { ProgressView().controlSize(.small) }
                }
                .background(MacPlanInk.wash)
                .clipShape(shape)
                .overlay {
                    if on {
                        shape.strokeBorder(MacPlanInk.ring, lineWidth: 2.5)
                    } else if img != nil {
                        shape.strokeBorder(MacPlanInk.line, lineWidth: 1.5)
                    } else {
                        shape.strokeBorder(MacPlanInk.faintEdge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                }
                .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .disabled(busy)
        .help(img == nil ? "Use your own photo" : "Your own photo · right-click to change or remove it")
        .accessibilityLabel(img == nil ? "Use your own photo" : "Your own photo")
        .accessibilityValue(busy ? "Saving" : "")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(img == nil ? "Picks a photo. Both phones and the Mac see it" : (on ? "Picks another photo" : "Shows your photo"))
        .contextMenu {
            Button { photoGoal = g.id; choosing = true } label: {
                Label(img == nil ? "Choose a photo…" : "Choose another photo…", systemImage: "photo")
            }
            if img != nil {
                Button(role: .destructive) { removePhotoId = g.id } label: { Label("Remove photo", systemImage: "trash") }
            }
        }
    }

    /// The picked file made small and saved for both phones and the Mac.
    private func usePhoto(_ result: Result<URL, Error>) {
        guard case .success(let url) = result, let gid = photoGoal else { return }
        savingPhoto = true
        Task { @MainActor in
            let jpeg: Data? = await Task.detached(priority: .userInitiated) { MacGoalPhotos.small(url) }.value
            savingPhoto = false
            if let jpeg {
                store.saveGoalPhoto(gid, jpeg: jpeg)
            } else {
                store.error = "That photo couldn't be used. Try another one."
            }
        }
    }

    // MARK: Moves

    /// As Savings › Deposit: a move into the pot's account, tagged with the pot (`amount` filled in).
    private func deposit(_ g: Goal, amount: Double?) {
        router.add(TxPreset(type: .transfer, name: "Deposit · \(g.name)", amt: amount, to: g.acct, pot: g.id, potDir: .into))
    }

    /// A move out of the pot's account, tagged with the pot.
    private func withdraw(_ g: Goal) {
        router.add(TxPreset(type: .transfer, name: "Withdraw · \(g.name)", acct: g.acct, pot: g.id, potDir: .out))
    }

    private func deleteText(_ g: Goal, _ L: Ledger) -> String {
        let saved = L.saved(g)
        return saved > 0
            ? "\(L.money.f(saved)) is set aside for this goal. The money stays in \(L.accountName(g.acct)); it just stops being earmarked."
            : "Nothing is saved for this goal yet, so it can go straight away."
    }

    private func delete(_ g: Goal, _ L: Ledger) {
        store.deleteGoal(g.id)
        if L.household.roundUpPot == g.id { store.setRoundUpPot(nil) }
        // Its Undo (taking a deposit back out of a goal that's gone) goes with it.
        undo = nil
        if selected == g.id { selected = nil }
        deleteId = nil
    }

    // MARK: Trips and events, all goals (kept from before)

    @ViewBuilder
    private func trips(_ L: Ledger) -> some View {
        CardHeader(title: "Trips & events", action: (label: "New", run: { router.open(.item(.event, who: nil, id: nil)) }))
        if L.trips.isEmpty {
            EmptyState(icon: "airplane", title: "No trips or events planned",
                       text: "Give a trip, a wedding or a birthday its own budget, then log spending on it as you go.",
                       action: (label: "Plan a trip or event", run: { router.open(.item(.event, who: nil, id: nil)) }))
                .macPlanCard(vertical: 18, horizontal: 18)
        } else {
            let cols: [GridItem] = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(L.trips) { t in tripCard(t, L) }
            }
        }
    }

    private func tripCard(_ t: Trip, _ L: Ledger) -> some View {
        let left: Double = t.budget - t.spent
        let over = left < 0
        let leftText: String = over ? "\(L.money.f(-left)) over" : "\(L.money.f(left)) to go"
        return VStack(alignment: .leading, spacing: 10) {
            Button { router.open(.item(.event, who: nil, id: t.id)) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.name).font(.geist(16, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                    Text((t.when.isEmpty ? "" : t.when + " · ") + "\(L.money.f(t.spent)) of \(L.money.f(t.budget))")
                        .font(.geist(12)).foregroundStyle(Tok.sub2).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("\(t.name), \(t.when), \(L.money.f(t.spent)) of \(L.money.f(t.budget))")
            .accessibilityHint("Edits the trip or event")
            GlowBar(ratio: t.budget > 0 ? t.spent / t.budget : (t.spent > 0 ? 1 : 0), hot: over)
            HStack(spacing: 8) {
                Text(leftText).font(.geist(12, .medium)).foregroundStyle(over ? Tok.hot : Tok.sub).lineLimit(1)
                Spacer(minLength: 6)
                GlowButton("Log spend", kind: .primary, compact: true, height: 34, fontSize: 13, hPad: 12) { router.open(.contrib(t)) }
                    .accessibilityLabel("Log spending on \(t.name)")
            }
        }
        .macPlanCard(vertical: 14, horizontal: 14)
        .contextMenu {
            Button("Log spend") { router.open(.contrib(t)) }
            Button("Edit") { router.open(.item(.event, who: nil, id: t.id)) }
        }
    }

    private func allGoals(_ L: Ledger) -> some View {
        let target: Double = L.goals.reduce(0) { $0 + $1.target }
        let saved: Double = L.inPots
        let monthly: Double = L.goalsMonthly
        let reached: Int = L.goals.filter { L.saved($0) >= $0.target && $0.target > 0 }.count
        let tripBudget: Double = L.trips.reduce(0) { $0 + $1.budget }
        let tripSpent: Double = L.trips.reduce(0) { $0 + $1.spent }
        return VStack(alignment: .leading, spacing: 12) {
            Cap("Saved toward your goals")
            BigAmount(currency: L.money.currency, value: L.money.num(saved), size: 32)
            GlowBar(ratio: target > 0 ? saved / target : 0, height: 8)
            FlowRow(spacing: 10) {
                M2Stat(label: "Of", value: L.money.f(target)).frame(width: 150)
                M2Stat(label: "Each month", value: L.money.f(monthly)).frame(width: 150)
                M2Stat(label: "Reached", value: "\(reached) of \(L.goals.count)", color: reached > 0 ? Tok.cap : Tok.text)
                    .frame(width: 150)
                M2Stat(label: "Trips spent", value: "\(L.money.f(tripSpent)) of \(L.money.f(tripBudget))").frame(width: 200)
            }
        }
        .macPlanCard(vertical: 18, horizontal: 18)
    }
}

// MARK: Pieces

/// A goal in the grid: the picture with its name and percent on a dark glass pill along the
/// bottom, the ring 6 out when it's the one picked.
private struct MacGoalTile: View {
    var name: String
    /// "42%", or what's in it when it has no target.
    var badge: String
    var picture: GoalPicture
    var photo: NSImage?
    var fill: Double
    var height: CGFloat
    var on: Bool
    var compact: Bool

    var body: some View {
        MacGoalArtView(picture: picture, photo: photo, fill: fill, radius: 28)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) {
                HStack(spacing: 6) {
                    Text(name).font(.geist(compact ? 14 : 16, .semibold)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(badge).font(.geist(compact ? 17 : 22, .semibold)).tracking(em: -0.02, size: compact ? 17 : 22)
                        .lineLimit(1).fixedSize()
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14).padding(.vertical, compact ? 9 : 12)
                .background {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial)
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0x080E0C, opacity: 0.72)))
                }
                .environment(\.colorScheme, .dark)
                .padding(12)
                .accessibilityHidden(true)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .strokeBorder(MacPlanInk.ring, lineWidth: 3)
                    .padding(-6)
                    .opacity(on ? 1 : 0)
            }
            .shadow(color: on ? MacPlanInk.ringGlow : .clear, radius: 17)
            .padding(6)
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// The picked goal big: the percent on its dark pill and the marks at 25, 50 and 75%, lime once the
/// water reaches them.
private struct MacGoalBigPicture: View {
    var picture: GoalPicture
    var photo: NSImage?
    var fill: Double
    /// "42%", or what's in it when it has no target.
    var badge: String

    var body: some View {
        MacGoalArtView(picture: picture, photo: photo, fill: fill, radius: 32)
            .overlay(alignment: .topLeading) {
                Text(badge).font(.geist(24, .semibold)).tracking(em: -0.03, size: 24)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 13).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0x080E0C, opacity: 0.72)))
                    .padding(14)
                    .accessibilityHidden(true)
            }
            .overlay {
                GeometryReader { g in
                    let reached: [Bool] = GoalArt.marksReached(fill)
                    ForEach(0..<GoalArt.marks.count, id: \.self) { i in
                        let on: Bool = reached[i]
                        let d: CGFloat = on ? 16 : 12
                        ZStack {
                            Circle().fill(on ? MacPlanInk.lime : Color(hex: 0x080E0C, opacity: 0.6))
                            Circle().strokeBorder(Color.white, lineWidth: 2.5)
                        }
                        .frame(width: d, height: d)
                        .position(x: g.size.width - 16, y: g.size.height * CGFloat(1 - GoalArt.marks[i]))
                    }
                }
                .accessibilityHidden(true)
            }
    }
}
