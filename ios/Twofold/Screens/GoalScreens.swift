import SwiftUI
import PhotosUI
import UIKit

// Savings › Goals (Goal25Duo / Goal25Fold / Goal25Up, Paper twins): "your pots, as pictures".
// It replaces the old Savings pots page (Route.pots) and the Savings tab's pot cards.
//
// Each goal is a picture that fills with colour from the bottom as its pot fills: grey above
// a white wavy waterline, colour below it (`GoalArt.fill`). The picture is one of four drawn
// ones (beach, house, school bag, lighthouse; Assets "Goal…", from the boards' SVGs) or the
// couple's own photo (PhotosPicker; a small JPEG in `goalPhotos/{goal id}` so both phones see
// it; Firebase Storage isn't in the project).
//
// Open Duo: the goals as a 2 × n grid of pictures on the left (the picked one ringed in lime),
// then "+ Add a goal" and All goals (totals, auto-save for every goal, round-ups and the
// month-end sweep). Right: the picked goal big (300pt) with its percent and marks at 25 / 50 /
// 75%, what's in it and what's left, "Hold to add" (its monthly amount, or 500, never past the
// goal; tap to undo), the picture picker (four pictures and your photo), then the goal's facts
// (goal, each month, needed by, ready by, kept in) with Edit, its auto-save and round-ups
// switches, recent moves, and Deposit any amount / Withdraw / Edit goal / Delete.
// Folded and upright: one column; the grid, "+ Add a goal", then All goals. Tapping a goal
// opens it as its own page (`Route.goalItem`, "Goals" above its name) with everything the
// right pane has on the open Duo; there's one Back: the rail's when folded, beside the title
// upright. Touch and hold a goal for Deposit, Withdraw, Edit and Delete.
// Reduce Motion: the water stands still (no fill animation, no drifting wave).

// MARK: - Look

/// Goal25's colours (Night, Paper). The label pills sit on the pictures, so they stay dark in
/// both looks, as on the boards.
enum GoalLook {
    /// ".pl" / ".pct": rgba(8,14,12,.78), white type.
    static let pill = Color.dyn(0x080E0C, 0x080E0C, night: 0.78, paper: 0.78)
    static let pillText = Color.dyn(0xFFFFFF, 0xFFFFFF)
    /// The picked tile's ring: #D8F59A (Paper #1B6B52) with a soft glow at night.
    static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    static let ringGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.35, paper: 0)
    /// ".pic" behind the grey picture: #0C1210, Paper white.
    static let picBg = Color.dyn(0x0C1210, 0xFFFFFF)
    /// The grey layer at night is multiplied down to half (`brightness(.5)`).
    static let dim = Color.dyn(0x808080, 0x808080)
    /// The picker: --zl (border), --zw (fill), --zg (the camera's dashed border).
    static let zl = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    static let zw = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let zg = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// The marks on the big picture: white ring, dark centre; reached: lime.
    static let markRing = Color.dyn(0xFFFFFF, 0xFFFFFF)
    static let markOff = Color.dyn(0x080E0C, 0x080E0C, night: 0.6, paper: 0.6)
    static let markOn = Color.dyn(0xD8F59A, 0xD8F59A)
    /// The waterline: white with a white glow.
    static let wave = Color.dyn(0xFFFFFF, 0xFFFFFF)
    static let waveGlow = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.7, paper: 0.7)

    /// The picture a goal shows here: your photo only once it has arrived and reads.
    @MainActor
    static func picture(_ g: Goal, _ store: HouseholdStore) -> GoalPicture {
        GoalArt.picture(g, hasPhoto: GoalPhotoCache.image(store.goalPhoto(g.id)) != nil)
    }

    /// The photo to draw when the goal shows your photo.
    @MainActor
    static func photo(_ g: Goal, _ pic: GoalPicture, _ store: HouseholdStore) -> UIImage? {
        pic == .photo ? GoalPhotoCache.image(store.goalPhoto(g.id)) : nil
    }
}

// MARK: - Your own photo

/// Decoded goal photos, so a picture isn't decoded again on every redraw.
@MainActor
enum GoalPhotoCache {
    private static var images: [String: (key: String, image: UIImage)] = [:]

    static func image(_ p: GoalPhoto?) -> UIImage? {
        guard let p else { return nil }
        let key = "\(p.jpeg.count)-\(p.at?.timeIntervalSince1970 ?? 0)"
        if let hit = images[p.id], hit.key == key { return hit.image }
        guard let img = UIImage(data: p.jpeg) else { return nil }
        images[p.id] = (key: key, image: img)
        return img
    }
}

/// Makes a picked photo small enough to share: at most 600px on its longest side, JPEG at
/// 0.6 (smaller still if it's somehow over `GoalArt.photoMaxBytes`).
enum GoalPhotoMaker {
    static func small(_ data: Data?) async -> Data? {
        guard let data else { return nil }
        let task = Task.detached(priority: .userInitiated) { () -> Data? in GoalPhotoMaker.make(data) }
        return await task.value
    }

    static func make(_ data: Data) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let pw = Double(img.size.width * img.scale)
        let ph = Double(img.size.height * img.scale)
        var side: Double = GoalArt.photoMaxSide
        var quality: Double = GoalArt.photoQuality
        for _ in 0..<4 {
            let fit = GoalArt.fitSize(width: pw, height: ph, maxSide: side)
            let size = CGSize(width: fit.width, height: fit.height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let out: UIImage = UIGraphicsImageRenderer(size: size, format: format).image { (_: UIGraphicsImageRendererContext) in
                img.draw(in: CGRect(origin: .zero, size: size))
            }
            if let jpeg = out.jpegData(compressionQuality: CGFloat(quality)), jpeg.count <= GoalArt.photoMaxBytes {
                return jpeg
            }
            side *= 0.75
            quality = max(0.4, quality - 0.1)
        }
        return nil
    }
}

// MARK: - The picture

/// The waterline (".wl"): "M0 8Q25 -2 50 8T100 8 … T400 8" stretched across its frame.
private struct GoalWave: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let seg: CGFloat = r.width / 8
        let mid: CGFloat = r.midY
        let amp: CGFloat = r.height * 10 / 16
        p.move(to: CGPoint(x: r.minX, y: mid))
        for i in 0..<8 {
            let x0: CGFloat = r.minX + seg * CGFloat(i)
            let up: Bool = i % 2 == 0
            p.addQuadCurve(to: CGPoint(x: x0 + seg, y: mid),
                           control: CGPoint(x: x0 + seg / 2, y: up ? mid - amp : mid + amp))
        }
        return p
    }
}

/// The grey picture above the water: Night grayscale, brightness .5, contrast .8 at 80% on
/// #0C1210; Paper grayscale, a little brighter, contrast .7 at 42% on white.
private struct GoalGrey: ViewModifier {
    var paper: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if paper {
            content.grayscale(1).brightness(0.18).contrast(0.7).opacity(0.42)
        } else {
            content.grayscale(1).colorMultiply(GoalLook.dim).contrast(0.8).opacity(0.8)
        }
    }
}

/// A goal's picture, filled with colour from the bottom to `fill` (0…1) under a white wavy
/// waterline. The water rises into place when it shows or changes (1.1s calm curve) and the
/// wave drifts side to side (4.5s); Reduce Motion keeps both still. Decorative: the tile or
/// card around it says what it is.
struct GoalArtView: View {
    var picture: GoalPicture
    var photo: UIImage?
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
            let level: CGFloat = h * CGFloat(shown)
            ZStack(alignment: .bottom) {
                GoalLook.picBg
                art(w, h).modifier(GoalGrey(paper: scheme == .light))
                art(w, h)
                    .mask(alignment: .bottom) { Rectangle().frame(width: w, height: level) }
                waveLine(w)
                    .position(x: w / 2, y: h - level)
            }
            .frame(width: w, height: h)
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
        .onAppear { start() }
        .onChange(of: fill) { _, f in
            withAnimation(reduce ? nil : GoalArtView.rise) { shown = f }
        }
        .onChange(of: reduce) { _, r in
            if r { still() } else { start() }
        }
    }

    @ViewBuilder
    private func art(_ w: CGFloat, _ h: CGFloat) -> some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill().frame(width: w, height: h).clipped()
        } else if let name = picture.asset {
            Image(name).resizable().scaledToFill().frame(width: w, height: h).clipped()
        } else {
            Color.clear.frame(width: w, height: h)
        }
    }

    /// 80pt wider than the picture (left −40), 16pt tall, stroke 4, glowing.
    private func waveLine(_ w: CGFloat) -> some View {
        GoalWave()
            .stroke(GoalLook.wave, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .frame(width: w + 80, height: 16)
            .shadow(color: GoalLook.waveGlow, radius: 4)
            .offset(x: reduce ? 0 : (drift ? 22 : -22))
            .opacity(shown >= 0.999 ? 0 : 1)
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
        withAnimation(GoalArtView.rise) { shown = fill }
        withAnimation(GoalArtView.sway) { drift = true }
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

/// A goal in the grid (".pic.gt"): the picture (28pt corners) with its name and percent on a
/// dark glass pill along the bottom (10 in; 14pt / 19pt, folded 13pt / 16pt), and the lime
/// ring 3pt out when it's the one picked. The caller makes it a button and labels it.
struct GoalTile: View {
    var name: String
    var percent: Int
    var picture: GoalPicture
    var photo: UIImage?
    var fill: Double
    var height: CGFloat
    var on: Bool
    var compact = false

    var body: some View {
        GoalArtView(picture: picture, photo: photo, fill: fill, radius: 28)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) { label }
            .overlay {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .strokeBorder(GoalLook.ring, lineWidth: 3)
                    .padding(-6)
                    .opacity(on ? 1 : 0)
            }
            .shadow(color: on ? GoalLook.ringGlow : .clear, radius: 17)
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var label: some View {
        HStack(spacing: 6) {
            Text(name).font(.geist(compact ? 13 : 14, .semibold)).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(percent)%").font(.geist(compact ? 16 : 19, .semibold)).tracking(em: -0.02, size: compact ? 16 : 19)
                .lineLimit(1).fixedSize()
        }
        .foregroundStyle(GoalLook.pillText)
        .padding(.horizontal, compact ? 11 : 13).padding(.vertical, compact ? 8 : 9)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(GoalLook.pill))
        }
        .environment(\.colorScheme, .dark)
        .padding(10)
        .accessibilityHidden(true)
    }
}

/// The picked goal big (".bpic", 32pt corners): the percent top left (30pt on the dark pill)
/// and the marks down the right edge at 25, 50 and 75%, lime once the water reaches them.
struct GoalBigPicture: View {
    var picture: GoalPicture
    var photo: UIImage?
    var fill: Double
    var percent: Int
    var height: CGFloat

    var body: some View {
        GoalArtView(picture: picture, photo: photo, fill: fill, radius: 32)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topLeading) { badge }
            .overlay { marks }
    }

    private var badge: some View {
        Text("\(percent)%").font(.geist(30, .semibold)).tracking(em: -0.03, size: 30)
            .foregroundStyle(GoalLook.pillText)
            .padding(.horizontal, 15).padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(GoalLook.pill))
            .padding(14)
            .accessibilityHidden(true)
    }

    private var marks: some View {
        let reached: [Bool] = GoalArt.marksReached(fill)
        return GeometryReader { g in
            ForEach(0..<GoalArt.marks.count, id: \.self) { i in
                let on: Bool = reached[i]
                let d: CGFloat = on ? 16 : 12
                ZStack {
                    Circle().fill(on ? GoalLook.markOn : GoalLook.markOff)
                    Circle().strokeBorder(GoalLook.markRing, lineWidth: 2.5)
                }
                .frame(width: d, height: d)
                .position(x: g.size.width - 16, y: g.size.height * CGFloat(1 - GoalArt.marks[i]))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Page

/// Savings › Goals (`Route.pots`). See the top of this file. Open Duo: the grid left, the picked
/// goal right. Folded and upright: the grid alone; a tap opens the goal as its own page
/// (`Route.goalItem`, the same view with `item` set), and if that goal is deleted (here or on
/// the other phone) the page goes back to Goals. Unfolded to the open Duo on a goal's page, it
/// shows the two panes with that goal picked.
@MainActor
struct GoalsView: View {
    /// `Route.goalItem`: this goal on its own page (folded and upright). nil: the grid.
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The goal the Savings tab asked to open (read once, then cleared).
    @AppStorage(PotKit.selectionKey) private var openId = ""
    /// The picked goal (nil: the first).
    @State private var selected: String?
    @State private var deleteId: String?
    @State private var removePhotoId: String?
    /// The deposit "Hold to add" just made, while it can be undone.
    @State private var lastAdded: Tx?
    @State private var addedTask: Task<Void, Never>?
    // Your own photo.
    @State private var showPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoGoal: String?
    @State private var savingPhoto = false
    @State private var photoTrouble: String?

    init(item: String? = nil) {
        self.item = item
        _selected = State(initialValue: item)
    }

    private var wide: Bool { router.isWide && !halfPane }

    /// Grid tiles: open Duo 226pt, folded 200pt, upright 216pt.
    private var tileHeight: CGFloat { wide ? 226 : (railShown ? 200 : 216) }
    /// The big picture: 300pt (upright 290pt).
    private var bigHeight: CGFloat { wide || railShown ? 300 : 290 }

    var body: some View {
        if let L = store.ledger() {
            let pendingDelete: Goal? = deleteId.flatMap { id in L.goals.first { $0.id == id } }
            let pendingPhoto: Goal? = removePhotoId.flatMap { id in L.goals.first { $0.id == id } }
            // This goal's page while its goal is gone (folded or upright): go back to Goals.
            let gone: Bool = !wide && !itemExists(L)
            // A ZStack (not a Group) so the modifiers below sit on one view that stays put when
            // the page switches between the goal's page and the panes (folding, unfolding):
            // the dialogs, the photo picker and the undo timer aren't dropped on the switch.
            ZStack {
                if item != nil && !wide, let g = itemGoal(L) {
                    ItemPage(cap: "Goals", title: g.name, spacing: 12) {
                        detail(L, g)
                    }
                } else {
                    page(L)
                }
            }
            .onAppear {
                takeOpenId(L)
                if gone { leaveItem() }
            }
            .onChange(of: gone) { _, now in
                if now { leaveItem() }
            }
            .confirmationDialog("Delete this goal?", isPresented: deleting, titleVisibility: .visible, presenting: pendingDelete) { g in
                Button("Delete \(g.name)", role: .destructive) { delete(g, L) }
                Button("Keep it", role: .cancel) { deleteId = nil }
            } message: { g in
                Text(deleteText(g, L))
            }
            .confirmationDialog("Remove your photo?", isPresented: removingPhoto, titleVisibility: .visible, presenting: pendingPhoto) { g in
                Button("Remove photo", role: .destructive) {
                    store.removeGoalPhoto(g.id, fallback: GoalArt.guess(g.name).rawValue)
                    removePhotoId = nil
                }
                Button("Keep it", role: .cancel) { removePhotoId = nil }
            } message: { g in
                Text("\(g.name) goes back to a drawn picture on both phones.")
            }
            .photosPicker(isPresented: $showPicker, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in usePhoto(item) }
            .alert("Couldn't use that photo", isPresented: troubled) {
                Button("OK", role: .cancel) { photoTrouble = nil }
            } message: {
                Text(photoTrouble ?? "")
            }
            .onDisappear { addedTask?.cancel() }
        }
    }

    /// The open Duo's two panes: the grid left, the picked goal right (folded and upright the
    /// grid alone; a goal opens on its own page).
    private func page(_ L: Ledger) -> some View {
        let cur: Goal? = current(L)
        return SplitPage(title: "Goals", cap: "Savings", route: .pots, spacing: 12) {
            total(L)
        } list: {
            list(L, cur)
        } detail: {
            if wide, let g = cur {
                detail(L, g)
            }
        }
    }

    private func current(_ L: Ledger) -> Goal? {
        if let id = selected, let g = L.goals.first(where: { $0.id == id }) { return g }
        return L.goals.first
    }

    /// The goal this page is for (`Route.goalItem`), while it exists.
    private func itemGoal(_ L: Ledger) -> Goal? {
        guard let item else { return nil }
        return L.goals.first { $0.id == item }
    }

    /// The goal this page shows still exists (always true on the grid).
    private func itemExists(_ L: Ledger) -> Bool {
        item == nil || itemGoal(L) != nil
    }

    /// Off this goal's page, once (only when it's the page on top).
    private func leaveItem() {
        if let item, router.path.last == Route.goalItem(item) { router.back() }
    }

    /// The Savings tab's goal: picked on the open Duo; folded and upright it opens on its own
    /// page over Goals, so Back returns to the grid.
    private func takeOpenId(_ L: Ledger) {
        guard item == nil, !openId.isEmpty else { return }
        let id = openId
        openId = ""
        guard L.goals.contains(where: { $0.id == id }) else { return }
        selected = id
        if !wide { router.open(.goalItem(id)) }
    }

    private var deleting: Binding<Bool> {
        Binding(get: { deleteId != nil }, set: { if !$0 { deleteId = nil } })
    }

    private var removingPhoto: Binding<Bool> {
        Binding(get: { removePhotoId != nil }, set: { if !$0 { removePhotoId = nil } })
    }

    private var troubled: Binding<Bool> {
        Binding(get: { photoTrouble != nil }, set: { if !$0 { photoTrouble = nil } })
    }

    /// The total in every goal, at the right of the title (26pt).
    private func total(_ L: Ledger) -> some View {
        Text(L.money.num(L.inPots)).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
            .foregroundStyle(Tok.text)
            .lineLimit(1).minimumScaleFactor(0.6)
            .contentTransition(.numericText())
            .padding(.top, wide ? 0 : 12)
            .accessibilityLabel("Saved in all goals, \(L.money.f(L.inPots))")
    }

    // MARK: List

    @ViewBuilder
    private func list(_ L: Ledger, _ cur: Goal?) -> some View {
        if L.goals.isEmpty {
            PotsEmptyCard { router.form = .pot(nil) }.rise(0)
        } else {
            grid(L, cur).rise(0)
            GlowButton("Add a goal", icon: "plus", compact: true, height: 44, fontSize: 14, hPad: 18) { router.form = .pot(nil) }
                .padding(.top, 4)
            if wide {
                allGoals(L).rise(1)
            } else {
                allGoals(L).padding(.top, 4)
            }
        }
    }

    private func grid(_ L: Ledger, _ cur: Goal?) -> some View {
        let cols: [GridItem] = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        // Folded and upright nothing is picked (a tap opens the goal's own page).
        let onId: String? = wide ? cur?.id : nil
        return LazyVGrid(columns: cols, spacing: 12) {
            ForEach(L.goals) { g in
                tile(g, L, on: g.id == onId)
            }
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Savings goals")
    }

    private func tile(_ g: Goal, _ L: Ledger, on: Bool) -> some View {
        let saved = L.saved(g)
        let pct: Int = GoalArt.percent(saved: saved, target: g.target)
        let pic: GoalPicture = GoalLook.picture(g, store)
        return Button { pick(g.id) } label: {
            GoalTile(name: g.name, percent: pct, picture: pic, photo: GoalLook.photo(g, pic, store),
                     fill: GoalArt.fill(saved: saved, target: g.target), height: tileHeight, on: on, compact: railShown)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityLabel("\(g.name), \(pct)% full, \(L.money.f(saved)) of \(L.money.f(g.target))")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(wide ? "Shows this goal on the right. Touch and hold for more" : "Opens this goal. Touch and hold for more")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 28, style: .continuous))
        .contextMenu {
            Button { PotKit.deposit(g, L, store, router) } label: { Label("Deposit", systemImage: "arrow.down.circle") }
            Button { PotKit.withdraw(g, L, store, router) } label: { Label("Withdraw", systemImage: "arrow.up.circle") }
                .disabled(saved <= 0)
            Button { router.form = .pot(g) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { deleteId = g.id } label: { Label("Delete", systemImage: "trash") }
        }
    }

    /// Open Duo: shows the goal on the right. Folded and upright: opens it as its own page.
    private func pick(_ id: String) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { selected = id }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.goalItem(id)) }
        }
    }

    // MARK: Details

    /// One goal: the open Duo's right pane, or the goal's own page folded and upright.
    @ViewBuilder
    private func detail(_ L: Ledger, _ g: Goal) -> some View {
        let saved = L.saved(g)
        let pic: GoalPicture = GoalLook.picture(g, store)
        let fill: Double = GoalArt.fill(saved: saved, target: g.target)
        GoalBigPicture(picture: pic, photo: GoalLook.photo(g, pic, store), fill: fill,
                       percent: GoalArt.percent(saved: saved, target: g.target), height: bigHeight)
            .padding(.top, wide ? 6 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(g.name), \(pic.label), \(GoalArt.percent(saved: saved, target: g.target))% full")
            .accessibilityAddTraits(.isImage)
            .rise(0)
        amounts(g, L, saved)
        hold(g, L, saved)
        picker(g, pic)
        factsCard(g, L, saved).rise(1)
        ownCard(g, L).rise(2)
        movesCard(g, L).rise(3)
        MSActions(items: [
            MSAction("Deposit any amount") { PotKit.deposit(g, L, store, router) },
            MSAction("Withdraw") { PotKit.withdraw(g, L, store, router) },
            MSAction("Edit goal") { router.form = .pot(g) },
            MSAction("Delete") { deleteId = g.id },
        ])
    }

    /// The name (17pt), what's in it (40pt) and what's left to go (24pt).
    private func amounts(_ g: Goal, _ L: Ledger, _ saved: Double) -> some View {
        let left: Double = max(0, g.target - saved)
        return HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .leading, spacing: 7) {
                Text(g.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                Text(L.money.num(saved)).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(L.money.num(left)).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text(left > 0 ? "to go" : "reached").font(.geist(13)).foregroundStyle(Tok.sub)
            }
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(left > 0
            ? "\(g.name): \(L.money.f(saved)) saved, \(L.money.f(left)) to go"
            : "\(g.name): \(L.money.f(saved)) saved, goal reached")
    }

    /// "Hold to add AED 500": the goal's monthly amount (or 500), never past the goal; the
    /// entry is made at once (from the main account) and can be undone for a few seconds.
    @ViewBuilder
    private func hold(_ g: Goal, _ L: Ledger, _ saved: Double) -> some View {
        let amount: Double = GoalArt.holdAmount(g, saved: saved)
        let added: Tx? = lastAdded.flatMap { (t: Tx) -> Tx? in t.pot == g.id ? t : nil }
        if amount > 0 || added != nil {
            let shown: Double = added?.amt ?? amount
            HoldButton("Hold to add \(L.money.f(amount))", doneTitle: "Added \(L.money.f(shown)) · tap to undo", done: added != nil,
                       holdingTitle: "Keep holding", kind: .primary, full: true,
                       voiceLabel: "Add \(L.money.f(amount)) to \(g.name)", height: 56, fontSize: 16,
                       onConfirm: { add(g, amount, L) }, onUndo: { undoAdd() })
        } else {
            Text("Goal reached. Deposit more any time below.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background { Capsule().strokeBorder(GoalLook.zl, lineWidth: 1.5) }
        }
    }

    private func add(_ g: Goal, _ amount: Double, _ L: Ledger) {
        guard let from = L.mainAccountId else {
            PotKit.deposit(g, L, store, router, amount: amount)
            return
        }
        let t: Tx? = store.depositToGoal(g, amount: amount, from: from, today: L.todayIso)
        lastAdded = t
        addedTask?.cancel()
        addedTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            if Task.isCancelled { return }
            lastAdded = nil
        }
    }

    private func undoAdd() {
        addedTask?.cancel()
        if let t = lastAdded { store.deleteEntry(t) }
        lastAdded = nil
    }

    // MARK: Picture picker

    /// ".pk": the four pictures and your photo (52pt, 16pt corners, 9 apart); the one in use
    /// has the 2.5pt lime (Paper deep mint) border, the photo button a dashed one.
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
        Button {
            if !on { store.setGoalPicture(g.id, p.rawValue) }
        } label: {
            Text(p.emoji).font(.system(size: 23))
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(GoalLook.zw))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(on ? GoalLook.ring : GoalLook.zl, lineWidth: on ? 2.5 : 1.5)
                }
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(p.label)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "" : "Shows \(g.name) as this picture on both phones")
    }

    private func photoButton(_ g: Goal, on: Bool) -> some View {
        let img: UIImage? = GoalPhotoCache.image(store.goalPhoto(g.id))
        let busy: Bool = savingPhoto && photoGoal == g.id
        return Button { photoTapped(g, hasPhoto: img != nil, on: on) } label: {
            Color.clear
                .frame(maxWidth: .infinity).frame(height: 52)
                .overlay {
                    if let img {
                        Image(uiImage: img).resizable().scaledToFill()
                    } else {
                        Text("📷").font(.system(size: 23))
                    }
                }
                .overlay {
                    if busy { ProgressView().tint(GoalLook.pillText) }
                }
                .background(GoalLook.zw)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { photoBorder(on: on, hasPhoto: img != nil) }
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .disabled(busy)
        .accessibilityLabel(img == nil ? "Use your own photo" : "Your own photo")
        .accessibilityValue(busy ? "Saving" : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(img == nil ? "Opens your photos. Both phones see the one you pick"
                           : (on ? "Opens your photos to pick another. Touch and hold to remove it" : "Shows your photo. Touch and hold for more"))
        .contextMenu {
            Button { choosePhoto(g) } label: {
                Label(img == nil ? "Choose a photo" : "Choose another photo", systemImage: "photo")
            }
            if img != nil {
                Button(role: .destructive) { removePhotoId = g.id } label: { Label("Remove photo", systemImage: "trash") }
            }
        }
    }

    @ViewBuilder
    private func photoBorder(on: Bool, hasPhoto: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        if on {
            shape.strokeBorder(GoalLook.ring, lineWidth: 2.5)
        } else if hasPhoto {
            shape.strokeBorder(GoalLook.zl, lineWidth: 1.5)
        } else {
            shape.strokeBorder(GoalLook.zg, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
    }

    /// A photo that's already there is picked with a tap; otherwise (or when it's already in
    /// use) the tap opens your photos.
    private func photoTapped(_ g: Goal, hasPhoto: Bool, on: Bool) {
        if hasPhoto && !on {
            store.setGoalPicture(g.id, GoalPicture.photo.rawValue)
        } else {
            choosePhoto(g)
        }
    }

    private func choosePhoto(_ g: Goal) {
        photoGoal = g.id
        showPicker = true
    }

    /// The picked photo, made small and saved for both phones.
    private func usePhoto(_ item: PhotosPickerItem?) {
        guard let item, let gid = photoGoal else { return }
        photoItem = nil
        savingPhoto = true
        Task { @MainActor in
            let raw: Data? = try? await item.loadTransferable(type: Data.self)
            let jpeg: Data? = await GoalPhotoMaker.small(raw)
            savingPhoto = false
            if let jpeg {
                store.saveGoalPhoto(gid, jpeg: jpeg)
            } else {
                photoTrouble = raw == nil ? "That photo couldn't be opened. Try another one." : "That photo is too big to share. Try another one."
            }
        }
    }

    // MARK: Cards

    /// The goal's facts (".card"): goal, each month, needed by, ready by and kept in, with
    /// Edit; and what it would take each month when it's behind for its month.
    private func factsCard(_ g: Goal, _ L: Ledger, _ saved: Double) -> some View {
        let status: String = PotKit.status(g, L)
        let ready: String = status.hasPrefix("There by ") ? String(status.dropFirst(9)) : status
        let needed: String? = GoalArt.neededBy(g.due)
        let facts: [(String, String)] = [
            ("Goal", L.money.f(g.target)),
            ("Each month", g.monthly > 0 ? L.money.f(g.monthly) : "Not set"),
            ("Needed by", needed.map { DateKit.monthLabel($0, short: true) } ?? "No date"),
            ("Ready by", ready),
            ("Kept in", PotKit.keptIn(g, L)),
        ]
        let perMonth: Double? = GoalArt.neededEachMonth(g, saved: saved, nowYm: L.calendarYm)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Cap("This goal").frame(maxWidth: .infinity, alignment: .leading)
                GlowButton("Edit", compact: true, height: 38, fontSize: 13, hPad: 14) { router.form = .pot(g) }
                    .accessibilityLabel("Edit \(g.name)")
            }
            MSFacts(facts: facts).padding(.top, 10)
            if let perMonth, let needed, perMonth > g.monthly + 0.5 {
                Text("Needs \(L.money.f(perMonth)) a month to be ready by \(DateKit.monthLabel(needed, short: true))")
                    .font(.geist(12)).foregroundStyle(Tok.hot)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
        .glassCard(padding: 18)
    }

    /// Auto-save and where round-ups and the sweep go.
    private func ownCard(_ g: Goal, _ L: Ledger) -> some View {
        MSRowsCard(cap: "On its own") {
            SwitchRow(title: g.monthly > 0 ? "Auto-save \(L.money.f(g.monthly))" : "Auto-save",
                      sub: g.monthly > 0 ? "Right after each payday" : "Set how much in Edit goal, then switch it on",
                      isOn: Binding(get: { g.auto ?? false }, set: { store.setGoalAuto(g.id, $0) }), first: true)
                .disabled(g.monthly <= 0 && !(g.auto ?? false))
            SwitchRow(title: "Round-ups and the sweep go here", sub: extraSub(g, L),
                      isOn: Binding(get: { L.roundUpPot?.id == g.id }, set: { store.setRoundUpPot($0 ? g.id : nil) }))
        }
    }

    private func extraSub(_ g: Goal, _ L: Ledger) -> String {
        let roundOn = L.household.roundUps ?? false
        let sweepOn = L.household.sweep ?? false
        if L.roundUpPot?.id != g.id {
            return "Now going to \(L.roundUpPot?.name ?? "another goal")"
        }
        if !roundOn && !sweepOn { return "Both are off; switch them on in All goals" }
        if roundOn && sweepOn { return "Spare change and what's left each month" }
        return roundOn ? "Spare change from each spend" : "What's left in the budget each month"
    }

    /// The goal's latest deposits and withdrawals.
    private func movesCard(_ g: Goal, _ L: Ledger) -> some View {
        let moves: [Tx] = Array(L.tx.filter { $0.type == .transfer && $0.pot == g.id }.prefix(5))
        return MSRowsCard(cap: "Recent moves") {
            ForEach(Array(moves.enumerated()), id: \.element.id) { i, t in
                EntryButton(tx: t, ledger: L, first: i == 0)
            }
            if moves.isEmpty {
                MSKit.note("Deposits and withdrawals for \(g.name) will show here.")
            }
        }
    }

    // MARK: All goals

    /// Every goal together: what's in them, what moved this month, the monthly total, the
    /// targets and growth at the accounts' APY; then saving on its own (auto-save for every
    /// goal, round-ups with the spare change waiting, the month-end sweep).
    @ViewBuilder
    private func allGoals(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("All goals")
            MSFacts(facts: allFacts(L)).padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 18)
        MSRowsCard(cap: "Saving on its own") {
            autoAllRow(L)
            extraRows(L)
        }
    }

    private func allFacts(_ L: Ledger) -> [(String, String)] {
        let targets: Double = L.goals.reduce(0.0) { (s: Double, g: Goal) -> Double in s + g.target }
        var f: [(String, String)] = [
            ("In \(MSKit.count(L.goals.count, "goal"))", L.money.f(L.inPots)),
            ("This month", movedNote(L)),
            ("Each month", L.goalsMonthly > 0 ? L.money.f(L.goalsMonthly) : "Not set"),
            ("Goal total", L.money.f(targets)),
        ]
        if let apy = PotKit.apy(L) {
            f.append(("Interest", "\(fmt((apy * 100).rounded() / 100))% APY"))
            f.append(("Growth", "About \(L.money.f(PotKit.yearly(L))) a year"))
        }
        return f
    }

    /// "+AED 3,000 moved in", "AED 400 taken out" or "Nothing moved yet".
    private func movedNote(_ L: Ledger) -> String {
        let m = L.movedIntoPotsThisMonth
        if m > 0.5 { return "+\(L.money.f(m)) moved in" }
        if m < -0.5 { return "\(L.money.f(-m)) taken out" }
        return "Nothing moved yet"
    }

    /// Auto-save for every goal with a monthly amount: on when all of them are.
    private func autoAllRow(_ L: Ledger) -> some View {
        let saving: [Goal] = L.goals.filter { $0.monthly > 0 }
        let allOn: Bool = !saving.isEmpty && saving.allSatisfy { $0.auto ?? false }
        let title: String = L.goalsMonthly > 0 ? "Auto-save \(L.money.f(L.goalsMonthly))" : "Auto-save"
        let sub: String = saving.isEmpty ? "Set how much each goal saves in Edit goal, then switch it on" : "Right after each payday"
        return SwitchRow(title: title, sub: sub,
                         isOn: Binding(get: { allOn }, set: { on in for g in saving { store.setGoalAuto(g.id, on) } }), first: true)
            .disabled(saving.isEmpty)
    }

    /// Round-ups (with the spare change waiting, and Move) and the month-end sweep; both go to
    /// one goal, picked on that goal.
    @ViewBuilder
    private func extraRows(_ L: Ledger) -> some View {
        let roundOn = L.household.roundUps ?? false
        let sweepOn = L.household.sweep ?? false
        let dest: String = L.roundUpPot.map { " · into \($0.name)" } ?? ""
        SwitchRow(title: "Round-ups", sub: "Round each spend up to the next \(L.money.f(10))\(roundOn ? dest : "")",
                  isOn: Binding(get: { roundOn }, set: { store.updateHousehold(["roundUps": $0]) }))
        if roundOn, L.roundUps > 0, let pot = L.roundUpPot, let from = L.mainAccountId {
            roundUpRow(pot, L, from: from)
        }
        SwitchRow(title: "Month-end sweep", sub: "Move what's left in the budget\(sweepOn ? dest : " here")",
                  isOn: Binding(get: { sweepOn }, set: { store.updateHousehold(["sweep": $0]) }))
    }

    /// Spare change waiting: "AED 23 of spare change" with Move.
    private func roundUpRow(_ g: Goal, _ L: Ledger, from: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(L.money.f(L.roundUps)) of spare change").font(.geist(15)).foregroundStyle(Tok.text)
                Text("From \(DateKit.monthLabel(L.ym)) purchases, ready to move to \(g.name)").font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button("Move") {
                store.moveRoundUps(L.roundUps, to: g, from: from, ym: L.ym, today: DateKit.iso(L.today))
            }
            .buttonStyle(GlowStyle(kind: .outline, height: 36, fontSize: 13, hPad: 14))
            .accessibilityLabel("Move \(L.money.f(L.roundUps)) to \(g.name)")
        }
        .padding(.vertical, 7)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { Hairline() }
    }

    // MARK: Delete

    private func deleteText(_ g: Goal, _ L: Ledger) -> String {
        let saved = L.saved(g)
        return saved > 0
            ? "\(L.money.f(saved)) is set aside for this goal. The money stays in \(L.accountName(g.acct)); it just stops being earmarked."
            : "Nothing is saved for this goal yet, so it can go straight away."
    }

    private func delete(_ g: Goal, _ L: Ledger) {
        store.deleteGoal(g.id)
        if L.household.roundUpPot == g.id { store.setRoundUpPot(nil) }
        if selected == g.id { selected = nil }
        if lastAdded?.pot == g.id { lastAdded = nil }
        deleteId = nil
    }
}
