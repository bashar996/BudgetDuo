import SwiftUI

// Budget › Rent jar (Rent25Duo, Rent25DuoLate, Rent25Fold, Rent25Up and their Paper twins).
//
// The numbers are `RentJar` (Model/RentJar.swift): your rent is one cheque every few months (3 by
// default, on the cheque day) and a share of it goes into the jar once a month, on payday unless
// another day is set.
//
// Open Duo: the left pane, up to the hinge, has the title and status pill, the lease's cheques
// (two cleared, the next with its amount, one later), the big jar with a dashed line for each
// share and the months feeding the next cheque beside it (newest on top, each with the day its
// share goes in), then the next cheque's date and what's still to put in. The right pane: the
// next share (what goes in the jar and when, and the next cheque), then Hold to add (when a month
// was missed or is due today) or Studio cheques, the way to your parents' rent and Change rent
// cheques. Folded (rail) and upright (bottom bar): one column in the same order; upright shows
// Back beside the title. The caption names where Back goes (Budget, or Plan ahead).
// Your own rent only: your parents' rent has a page of its own (`ParentsRentView`,
// `Route.rentParents`), and a link to it sits on the right.
// Behind: the jar is warm, an orange dashed "Should be here" line shows where it would be, the
// missed month shows "!", and Hold to add puts the oldest missed month in.
// Not on the boards: Change rent cheques (the set-up sheet: cheque, how often, the next date and
// when the share goes in), touch and hold a month to take it back out, and a set-up card while
// there's nothing to show.

// MARK: Look

/// The Rent25 and Chq25 boards' colours that have no shared token (Night, Paper).
enum Way25Ink {
    /// --zg: dashed edges, the jar's glass edge.
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// --zw: faint fills.
    static let faint = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    /// --zq: the page colour (rings and the pill behind "Should be here").
    static let page = Color.dyn(0x030504, 0xF4F1E8)
    static let lime = Color.dyn(0xD8F59A, 0xD8F59A)
    static let cyan = Color.dyn(0x8FE3F0, 0x8FE3F0)
    /// Dark ink on lit things (the same in both looks).
    static let ink = Color.dyn(0x08110D, 0x08110D)
    /// The cheque paper's ink.
    static let chequeInk = Color.dyn(0x14231C, 0x14231C)
    /// The picked or next ring: lime, Paper green.
    static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    static let ringGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.5, paper: 0.45)
    /// Behind: the missed ring and the "Should be here" line.
    static let late = Color.dyn(0xF5A76B, 0xF5A76B)
    /// ".zwarn": the pill's warm gradient and its text.
    static let warnA = Color.dyn(0xFFE2A6, 0xFFE2A6)
    static let warnB = Color.dyn(0xF5A76B, 0xF5A76B)
    static let warnText = Color.dyn(0x2A1206, 0x2A1206)
    /// A cleared leaf: rgba(159,232,207,.3) to rgba(143,227,240,.18).
    static let doneA = Color.dyn(0x9FE8CF, 0x9FE8CF, night: 0.3, paper: 0.3)
    static let doneB = Color.dyn(0x8FE3F0, 0x8FE3F0, night: 0.18, paper: 0.18)
    /// The cheque paper: #FBFFF9, #DDF1E5, #CFE6F4 (the same in both looks).
    static let paperA = Color.dyn(0xFBFFF9, 0xFBFFF9)
    static let paperB = Color.dyn(0xDDF1E5, 0xDDF1E5)
    static let paperC = Color.dyn(0xCFE6F4, 0xCFE6F4)
    /// The perforation on cheque paper.
    static let perf = Color.dyn(0x14231C, 0x14231C, night: 0.35, paper: 0.35)
    /// The jar's glass: white .1 → .02 → .07; Paper white .95 → .45 → .85.
    static let glassA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 0.95)
    static let glassB = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.02, paper: 0.45)
    static let glassC = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.07, paper: 0.85)
    /// The jar's shadow: rgba(120,230,190,.4); Paper rgba(22,60,50,.5).
    static let jarShadow = Color.dyn(0x78E6BE, 0x163C32, night: 0.4, paper: 0.5)
    /// A share line under the liquid: rgba(8,17,13,.28).
    static let wetLine = Color.dyn(0x08110D, 0x08110D, night: 0.28, paper: 0.28)

    static var okGradient: LinearGradient {
        LinearGradient(colors: [lime, cyan], startPoint: .leading, endPoint: .trailing)
    }
    static var warnGradient: LinearGradient {
        LinearGradient(colors: [warnA, warnB], startPoint: .leading, endPoint: .trailing)
    }
    static var tickGradient: LinearGradient {
        LinearGradient(colors: [lime, cyan], startPoint: .top, endPoint: .bottom)
    }
    static var chequePaper: LinearGradient {
        LinearGradient(stops: [Gradient.Stop(color: paperA, location: 0), Gradient.Stop(color: paperB, location: 0.6),
                               Gradient.Stop(color: paperC, location: 1)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: Two panes

/// The Rent25 / Chq25 page frame. Open Duo: the left pane (title, caption and pill on top) ends on
/// the hinge and the right pane runs to the rail, each scrolling on its own (14 / 20 / 14 and 18 /
/// 14 / 12 as on the boards). Folded and upright: one column, the right pane under the left;
/// upright shows Back beside the title (open and folded use the rail's Back).
@MainActor
struct Way25Panes<Trailing: View, Left: View, Right: View>: View {
    var title: String
    var cap: String
    /// A view id (`.id`) to start scrolled to; nil starts at the top.
    var scrollTo: String? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.barInset) private var barInset
    /// The first scroll to `scrollTo` happened: coming back from a page opened over this one, or
    /// folding and unfolding, keeps where you are.
    @State private var started = false

    // Spelled out so the private state above doesn't make the initializer private.
    init(title: String, cap: String, scrollTo: String? = nil, @ViewBuilder trailing: () -> Trailing,
         @ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right) {
        self.title = title
        self.cap = cap
        self.scrollTo = scrollTo
        self.trailing = trailing()
        self.left = left()
        self.right = right()
    }

    private var wide: Bool { router.isWide && !halfPane }
    private var showsBack: Bool { !router.isWide && !railShown && router.canGoBack }

    var body: some View {
        Group {
            if wide { wideBody } else { narrowBody }
        }
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var wideBody: some View {
        GeometryReader { g in
            // The left pane ends on the hinge: half the whole screen, minus the leading inset.
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let leftWidth: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        left
                    }
                    .padding(.top, 14).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: leftWidth)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title)
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) { right }
                            .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.hidden)
                    .onAppear { start(proxy) }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Details")
            }
        }
    }

    private var narrowBody: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    left
                    VStack(alignment: .leading, spacing: 12) { right }
                        .padding(.top, 12)
                }
                .padding(.top, 18)
                .padding(.leading, railShown ? 16 : 18)
                .padding(.trailing, railShown ? 8 : 18)
                .padding(.bottom, (railShown ? 24 : 20) + barInset)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .onAppear { start(proxy) }
        }
    }

    /// Starts at `scrollTo` once laid out, the first time only (a jump, no animation, so Reduce
    /// Motion needs nothing).
    private func start(_ proxy: ScrollViewProxy) {
        guard let id = scrollTo, !started else { return }
        started = true
        DispatchQueue.main.async { proxy.scrollTo(id, anchor: .top) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if showsBack {
                Button { withAnimation(Motion.spring) { router.back() } } label: {
                    LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                        .foregroundStyle(Tok.text)
                        .frame(width: 50, height: 50)
                        .navGlass(radius: 25)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityHint("Back to \(router.backTitle)")
            }
            VStack(alignment: .leading, spacing: 4) {
                PageTitle(cap: cap, title: title)
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: showsBack ? 50 : 0)
            trailing
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 12)
    }
}

// MARK: Shared pieces

/// ".zok" / ".zwarn": "✓ On track" on lime to cyan, or "! 1 month behind" on the warm gradient
/// (30 tall, 13pt semibold, 12 sides).
struct Way25Pill: View {
    var text: String
    var ok: Bool

    var body: some View {
        HStack(spacing: 6) {
            Text(ok ? "✓" : "!").accessibilityHidden(true)
            Text(text)
        }
        .font(.geist(13, .semibold))
        .foregroundStyle(ok ? Way25Ink.ink : Way25Ink.warnText)
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule().fill(ok ? Way25Ink.okGradient : Way25Ink.warnGradient))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// A vertical dotted line (the cheque's perforation).
struct Way25Perforation: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}

/// A horizontal line (dashed share lines, the signature line).
struct Way25HLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// How a cheque leaf looks.
enum Way25LeafKind {
    /// Cleared or paid: faint mint with the tick.
    case done
    /// The next one: cheque paper with the lime ring.
    case next
    /// Later: a dashed outline.
    case later
}

/// A cheque leaf (".lf"): 11 corners, a dotted perforation 5 in from the left, the month (13pt
/// semibold) with the tick above it when done and the amount (11pt) under it when next.
struct Way25Leaf: View {
    var kind: Way25LeafKind
    var title: String
    var small: String? = nil
    var height: CGFloat = 62

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        VStack(spacing: 3) {
            if kind == .done {
                Text("✓").font(.geist(12, .semibold)).foregroundStyle(Way25Ink.ink)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Way25Ink.tickGradient))
            }
            Text(title).font(.geist(13, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            if let small, kind == .next {
                Text(small).font(.geist(11, .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .foregroundStyle(textColor)
        .padding(.leading, 6)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background { fill(shape) }
        .overlay(alignment: .leading) {
            Way25Perforation()
                .stroke(perfColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 4]))
                .frame(width: 2)
                .padding(.vertical, 5)
                .padding(.leading, 5)
        }
        .overlay {
            if kind == .later {
                shape.strokeBorder(Way25Ink.edge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
        }
        .background {
            if kind == .next {
                shape.fill(Way25Ink.ringGlow).blur(radius: 12)
            }
        }
        .overlay {
            if kind == .next {
                shape.inset(by: -2.5).strokeBorder(Way25Ink.ring, lineWidth: 2.5)
            }
        }
    }

    @ViewBuilder private func fill(_ shape: RoundedRectangle) -> some View {
        switch kind {
        case .done:
            shape.fill(LinearGradient(colors: [Way25Ink.doneA, Way25Ink.doneB], startPoint: .top, endPoint: .bottom))
        case .next:
            shape.fill(Way25Ink.chequePaper)
        case .later:
            shape.fill(Color.clear)
        }
    }

    private var textColor: Color {
        switch kind {
        case .done: return Tok.text
        case .next: return Way25Ink.chequeInk
        case .later: return Tok.sub
        }
    }

    private var perfColor: Color { kind == .next ? Way25Ink.perf : Way25Ink.edge }
}

// MARK: Page

/// Budget › Rent jar: your own rent.
@MainActor
struct RentJarView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var setup = false
    /// Parents' rent's own set-up, from the link while it isn't set up.
    @State private var parentsSetup = false

    private var wide: Bool { router.isWide && !halfPane }
    /// Upright (bottom bar): the jar keeps to a phone's width.
    private var upright: Bool { !router.isWide && !railShown }

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
            } else {
                Color.clear
            }
        }
        .sheet(isPresented: $setup) {
            RentSetupSheet().environment(store).environment(router)
        }
    }

    private func page(_ L: Ledger) -> some View {
        let jar: RentJarState? = RentJar.state(L.household, today: L.todayIso)
        return Way25Panes(title: "Rent jar", cap: router.titleUnder(.rentJar, or: "Budget")) {
            if let j = jar { statusPill(j) }
        } left: {
            if let j = jar {
                leaseRow(L, j).rise(0)
                jarBlock(L, j).rise(1)
                footer(L, j).rise(2)
            } else {
                setupCard(L).rise(0)
            }
        } right: {
            // What goes in next and when, and Hold to add when behind or due today.
            if let j = jar {
                nextShareCard(L, j).rise(2)
                if let miss = j.toPut {
                    holdToAdd(L, miss).rise(3)
                }
            }
            if jar?.toPut == nil {
                studioLink.rise(4)
            }
            // Your parents' rent has its own page.
            parentsLink(L).rise(5)
            if jar != nil {
                GlowButton("Change rent cheques", kind: .outline, compact: true) { setup = true }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityHint("Your rent cheque, how often, the next date and when the share goes in")
            }
        }
        // Fix 27: green while on track (Rent25Duo), amber once a month is behind (Rent25DuoLate).
        .environment(\.pageGlow, (jar?.behind ?? 0) > 0 ? PageGlow.rentBehind : PageGlow.rentOnTrack)
        .sheet(isPresented: $parentsSetup) {
            ParentsSetupSheet().environment(store).environment(router)
        }
    }

    // MARK: Numbers

    /// "Feb 1"
    private func day(_ iso: String) -> String { RentJar.shortDay(iso) }

    /// "Feb"
    private func month(_ ym: String) -> String { DateKit.monthName(ym, short: true) }

    /// "On track", "Due today" (on the day), "1 month behind" (from the day after), "2 months behind".
    private func status(_ j: RentJarState) -> String { j.status }

    /// Nothing behind and nothing due today.
    private func onTrack(_ j: RentJarState) -> Bool { j.behind == 0 && j.dueToday == nil }

    /// "payday (the 25th)", "the 20th", or with no pay set "the 1st (no payday set)".
    private func whenWords(_ j: RentJarState, hasPay: Bool) -> String {
        let day: String = "the \(RentJar.ordinal(j.saveDay))"
        guard j.followsPayday else { return day }
        return hasPay ? "payday (\(day))" : "\(day) (no payday set)"
    }

    // MARK: Left pane

    private func statusPill(_ j: RentJarState) -> some View {
        Way25Pill(text: status(j), ok: onTrack(j))
            .animation(Motion.pick(reduce, Motion.tint), value: status(j))
    }

    /// The lease's cheques (".lease": 4 across, 10 apart, 62 tall): two cleared, the next with its
    /// amount, one later.
    private func leaseRow(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let every = j.every
        let often: String = every == 1 ? "every month" : "every \(every) months"
        return HStack(spacing: 10) {
            ForEach(j.cleared, id: \.self) { d in
                Way25Leaf(kind: .done, title: month(String(d.prefix(7))))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day(d)) cheque, \(m.f(j.amt)), cleared")
            }
            Way25Leaf(kind: .next, title: day(j.next), small: m.num(j.amt))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day(j.next)) cheque, \(m.f(j.amt)), next")
            Way25Leaf(kind: .later, title: month(String(j.later.prefix(7))))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day(j.later)) cheque, \(m.f(j.amt)), later")
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rent cheques, one \(often)")
    }

    /// The big jar and, beside it (128 wide), the months feeding the next cheque, newest on top.
    private func jarBlock(_ L: Ledger, _ j: RentJarState) -> some View {
        let height: CGFloat = wide ? 336 : 300
        let m = L.money
        let state: String = onTrack(j) ? "on track" : status(j).lowercased()
        let aria = "Rent jar, \(m.f(j.inJar)) of \(m.num(j.amt)) for the \(day(j.next)) cheque, \(state)"
        let jarMax: CGFloat = upright ? 330 : CGFloat.infinity
        let expected: Double? = j.behind > 0 ? j.expectedLevel : nil
        return HStack(alignment: .top, spacing: 14) {
            RentBigJar(level: j.level, expected: expected, shares: j.every,
                       warm: j.behind > 0, amount: m.num(j.inJar), of: "of \(m.num(j.amt))")
                .frame(maxWidth: jarMax)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(aria)
                .accessibilityAddTraits(.isImage)
            monthsList(L, j)
                .frame(width: 128, height: height)
        }
    }

    /// ".lv": one row per month (equal heights, 16 above), its circle (34) and the month (15pt
    /// semibold) over "6,500 in", "due today", "missed" or "on Dec 25" (12pt): the day its share
    /// goes in.
    private func monthsList(_ L: Ledger, _ j: RentJarState) -> some View {
        let rows: [RentMonth] = j.months.reversed()
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { r in
                monthRow(L, r).frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(.top, 16).padding(.bottom, 2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Monthly set-aside")
    }

    private func monthSub(_ m: Money, _ r: RentMonth) -> String {
        switch r.state {
        case .filled: return "\(m.num(r.put)) in"
        case .due: return "due today"
        case .missed: return "missed"
        case .coming: return "on \(day(r.date))"
        }
    }

    @ViewBuilder
    private func monthRow(_ L: Ledger, _ r: RentMonth) -> some View {
        let m = L.money
        let sub: String = monthSub(m, r)
        let name: String = DateKit.monthName(r.ym)
        let spoken: String = r.state == .filled ? "\(m.f(r.put)) in" : sub
        let row = HStack(spacing: 10) {
            RentMonthDot(state: r.state, day: r.day)
            VStack(alignment: .leading, spacing: 3) {
                Text(month(r.ym)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(spoken)")
        if r.state == .filled {
            row
                .contentShape(Rectangle())
                .contextMenu {
                    Button(role: .destructive) { takeOut(r) } label: {
                        Label("Take \(name) back out", systemImage: "arrow.uturn.backward")
                    }
                }
                .accessibilityAction(named: "Take \(name) back out") { takeOut(r) }
        } else {
            row
        }
    }

    /// ".foot25": the next cheque's date (24pt) over "🧾 Next cheque · 7 weeks", and what's still
    /// to put in (24pt) over "still to put in".
    private func footer(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let until = RentJar.until(j.next, today: L.todayIso)
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(day(j.next)).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                Text("🧾 Next cheque · \(until)").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(m.f(j.toGo)).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                    .contentTransition(.numericText())
                    .animation(Motion.pick(reduce), value: j.toGo)
                Text("still to put in").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .accessibilityElement(children: .combine)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.top, 16).padding(.horizontal, 4)
    }

    /// Nothing set up yet (not on the boards).
    private func setupCard(_ L: Ledger) -> some View {
        EmptyState(icon: "🏠", title: "Rent paid by cheque?",
                   text: "Add your rent cheque and how often it's due. A share goes into this jar each payday, so the cheque is covered when it comes.",
                   action: (label: "Set up the rent jar", run: { setup = true }))
            .glassCard(padding: 22, radius: 34)
    }

    // MARK: Right pane

    /// "Next share · Dec 25": what goes into your rent jar and when (payday, or its own day), and
    /// the next cheque.
    private func nextShareCard(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let when: String = j.nextShare == L.todayIso ? "today" : day(j.nextShare)
        let hasPay: Bool = Payday.hasPay(L.household)
        let onPayday: Bool = j.followsPayday && hasPay
        let cap: String = onPayday ? "Next share · payday, \(when)" : "Next share · \(when)"
        let spokenWhen: String = j.nextShare == L.todayIso ? "today" : DateKit.dateLabel(j.nextShare)
        return VStack(alignment: .leading, spacing: 0) {
            Cap(cap)
            HStack(spacing: 8) {
                flow("🫙", m.num(j.share), "Rent jar")
                    .accessibilityLabel("\(m.f(j.share)) into the rent jar \(onPayday ? "on payday, " : "")\(spokenWhen)")
                flow("🧾", day(j.next), "Next cheque")
                    .accessibilityLabel("Next cheque \(day(j.next)), \(m.f(j.amt))")
            }
            .padding(.top, 12)
            Text("A share goes in each month on \(whenWords(j, hasPay: hasPay)).")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// ".flow .f": the emoji (24) and the amount (15pt semibold) over its label (12pt).
    private func flow(_ icon: String, _ amount: String, _ label: String) -> some View {
        HStack(spacing: 9) {
            Text(icon).font(.system(size: 24)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(amount).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text(label).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
    }

    /// Behind or due today: hold to put the oldest missed month (else today's) in.
    private func holdToAdd(_ L: Ledger, _ miss: RentMonth) -> some View {
        let m = L.money
        let amount: Double = miss.share
        return HoldButton("Hold to add \(m.num(amount))", doneTitle: "Added \(m.num(amount))", done: false,
                          kind: .primary, full: true, voiceLabel: "Put in \(DateKit.monthName(miss.ym)), \(m.f(amount))",
                          height: 56) {
            // Fix28Undo: the one Undo bar takes it back out.
            PotUndo.set("rentIn.\(miss.ym)", to: amount, was: L.household.rentIn?[miss.ym], back: false,
                        text: "\(m.num(amount)) put in for \(DateKit.monthName(miss.ym))",
                        hint: "Takes it back out of the rent jar", store, router)
        }
    }

    /// On track: Studio cheques (Plan ahead).
    private var studioLink: some View {
        GlowButton("🏗️ Studio cheques", kind: .glass, full: true, height: 56) { router.openStudio() }
            .accessibilityLabel("Studio cheques")
            .accessibilityHint("Opens Studio cheques in Plan ahead")
    }

    /// 🏡 Parents' rent: how many of the 12 are paid (it opens their page), or "Not set up · Set
    /// it up" (it opens their set-up), whether or not your own rent is set up.
    private func parentsLink(_ L: Ledger) -> some View {
        let book: ParentsBook? = RentJar.parents(L.household, bills: L.bills, today: L.todayIso)
        let sub: String = book.map { (b: ParentsBook) -> String in "\(b.count) of 12 cheques paid" }
            ?? "Not set up · Set it up"
        return Button {
            if book == nil { parentsSetup = true } else { router.open(.rentParents) }
        } label: {
            HStack(spacing: 12) {
                Text("🏡").font(.system(size: 26)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Parents' rent").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 18, weight: 2.2).foregroundStyle(Tok.text).opacity(0.6)
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background { GlassCardBackground(radius: 28) }
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(book == nil ? "Parents' rent, not set up" : "Parents' rent, " + sub)
        .accessibilityHint(book == nil ? "Opens the set-up for your parents' 12 monthly cheques" : "Opens Parents' rent")
        .accessibilityAddTraits(.isButton)
    }

    /// Fix28Undo: the one Undo bar puts it back in.
    private func takeOut(_ r: RentMonth) {
        let month: String = DateKit.monthName(r.ym)
        let amount: String = Money(currency: store.household?.currency ?? "").num(r.put)
        PotUndo.set("rentIn.\(r.ym)", to: 0.0, was: r.put > 0 ? r.put : nil, back: true,
                    text: "\(month) taken back out", hint: "Puts the \(amount) back in the rent jar", store, router)
    }
}

// MARK: Jar

/// A month's circle (".lv i", 34): the tick on lime to cyan when its share went in, "!" in an
/// orange ring when missed, its day ("25") in an orange ring on that day (due today), its day in a
/// dashed ring while that day is still to come.
private struct RentMonthDot: View {
    var state: RentMonthState
    /// The day of the month its share goes in.
    var day: Int = 1

    var body: some View {
        Group {
            switch state {
            case .filled:
                Text("✓").font(.geist(15, .semibold)).foregroundStyle(Way25Ink.ink)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Way25Ink.tickGradient))
                    .background(Circle().fill(Way25Ink.ringGlow).blur(radius: 8))
            case .due:
                Text("\(day)").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .frame(width: 34, height: 34)
                    .overlay(Circle().strokeBorder(Way25Ink.late, lineWidth: 2))
            case .missed:
                Text("!").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .frame(width: 34, height: 34)
                    .overlay(Circle().strokeBorder(Way25Ink.late, lineWidth: 2))
            case .coming:
                Text("\(day)").font(.geist(15, .medium)).foregroundStyle(Tok.sub)
                    .frame(width: 34, height: 34)
                    .overlay(Circle().strokeBorder(Way25Ink.edge, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The big jar (".bj.rjar"): the neck (74% wide, 18 tall) over the glass body (34 / 54 corners,
/// 2.5 edge), the liquid with its wave (lime to cyan; warm when behind), a dashed line at each
/// share, the "Should be here" line when behind, the shine and the amount.
private struct RentBigJar: View {
    var level: Double
    /// Where it should be (0…1) when behind.
    var expected: Double?
    /// How many shares fill it (a line between each).
    var shares: Int
    var warm: Bool
    var amount: String
    var of: String
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let bodyH: CGFloat = max(40, g.size.height - 14)
            ZStack(alignment: .top) {
                jarBody(width: w, height: bodyH)
                    .padding(.top, 14)
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.2, paper: 0.9),
                                                  Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.05, paper: 0.6)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Way25Ink.edge, lineWidth: 2))
                    .frame(width: w * 0.74, height: 18)
            }
            .frame(width: w, height: g.size.height, alignment: .top)
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 54, bottomTrailingRadius: 54,
                               topTrailingRadius: 34, style: .continuous)
    }

    private func jarBody(width w: CGFloat, height h: CGFloat) -> some View {
        let lvl: CGFloat = CGFloat(max(0, min(1, level)))
        return ZStack(alignment: .bottom) {
            LinearGradient(stops: [Gradient.Stop(color: Way25Ink.glassA, location: 0),
                                   Gradient.Stop(color: Way25Ink.glassB, location: 0.4),
                                   Gradient.Stop(color: Way25Ink.glassC, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
            liquid(height: h * lvl)
            shareLines(height: h, level: lvl)
            if let e = expected {
                shouldBe(height: h, at: CGFloat(e))
            }
            shine(width: w, height: h)
            // The page's text colour where the glass is empty, the dark ink where the liquid is
            // behind the words (to the middle of the wave), so an empty jar reads in Night too.
            let wet: CGFloat = max(0, h * lvl + 4 - 26)
            words(width: w)
                .foregroundStyle(Tok.text)
                .overlay {
                    words(width: w)
                        .foregroundStyle(Way25Ink.ink)
                        .mask(alignment: .bottom) { Rectangle().frame(height: wet) }
                }
                .padding(.bottom, 26)
        }
        .frame(width: w, height: h)
        .clipShape(shape)
        .overlay(shape.stroke(Way25Ink.edge, lineWidth: 2.5))
        .shadow(color: Way25Ink.jarShadow, radius: 18, x: 0, y: 18)
        .animation(Motion.pick(reduce, Motion.grow), value: level)
    }

    /// The amount (38/600, -0.03em) over "of 19,500" (13/500), 2 apart (".rjar .amt").
    private func words(width w: CGFloat) -> some View {
        VStack(spacing: 2) {
            Text(amount).font(.geist(38, .semibold)).tracking(em: -0.03, size: 38)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(of).font(.geist(13, .medium)).lineLimit(1)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: w)
    }

    private var liquidFill: LinearGradient {
        let stops: [Gradient.Stop] = warm
            ? [Gradient.Stop(color: Color.dyn(0xFFE9A8, 0xFFE9A8), location: 0),
               Gradient.Stop(color: Color.dyn(0xF6B071, 0xF6B071), location: 0.6),
               Gradient.Stop(color: Color.dyn(0xEE8E6E, 0xEE8E6E), location: 1)]
            : [Gradient.Stop(color: Color.dyn(0xDDF7A6, 0xDDF7A6), location: 0),
               Gradient.Stop(color: Color.dyn(0xA9EDC4, 0xA9EDC4), location: 0.45),
               Gradient.Stop(color: Color.dyn(0x7FD9EA, 0x7FD9EA), location: 1)]
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var waveColor: Color { warm ? Color.dyn(0xFFE9A8, 0xFFE9A8) : Color.dyn(0xDDF7A6, 0xDDF7A6) }

    private func liquid(height: CGFloat) -> some View {
        Rectangle().fill(liquidFill)
            .frame(height: height)
            .overlay(alignment: .top) {
                if height > 2 {
                    RentWave(color: waveColor, still: reduce)
                        .frame(height: 14)
                        .offset(y: -11)
                }
            }
            .frame(maxWidth: .infinity)
    }

    /// A dashed line at each share: dark under the liquid, the glass edge colour above it.
    private func shareLines(height h: CGFloat, level: CGFloat) -> some View {
        let n = max(1, shares)
        let marks: [Int] = n > 1 ? Array(1..<n) : []
        return ZStack(alignment: .bottom) {
            ForEach(marks, id: \.self) { k in
                let at = CGFloat(k) / CGFloat(n)
                Way25HLine()
                    .stroke(at < level ? Way25Ink.wetLine : Way25Ink.edge, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .frame(height: 2)
                    .padding(.bottom, h * at - 1)
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// Behind: the orange dashed line (3) with "Should be here" on it (12pt semibold, a pill in
    /// the page colour with an orange edge, 10 from the right, 26 above the line).
    private func shouldBe(height h: CGFloat, at: CGFloat) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Way25HLine()
                .stroke(Way25Ink.late, style: StrokeStyle(lineWidth: 3, dash: [7, 4]))
                .frame(height: 3)
            Text("Should be here").font(.geist(12, .semibold)).foregroundStyle(Tok.text)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(Way25Ink.page))
                .overlay(Capsule().strokeBorder(Way25Ink.late, lineWidth: 1.5))
                .padding(.trailing, 10)
                .padding(.bottom, 8)
        }
        .padding(.bottom, max(0, h * at - 1.5))
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// ".shine": 9% in, 9% down, 9% wide, 62% tall, white .55 to .06.
    private func shine(width w: CGFloat, height h: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.55, paper: 0.55),
                                          Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.06, paper: 0.06)],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: w * 0.09, height: h * 0.62)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, w * 0.09)
            .padding(.top, h * 0.09)
            .allowsHitTesting(false)
    }
}

/// The liquid's wave (".wv"): drifts 50pt to the side and back over 5s. Still with Reduce Motion.
private struct RentWave: View {
    var color: Color
    var still: Bool

    var body: some View {
        if still {
            RentWaveShape().fill(color).padding(.horizontal, -60)
        } else {
            RentMovingWave(color: color)
        }
    }
}

/// The moving wave on its own, so it stops (and goes) when Reduce Motion is switched on.
private struct RentMovingWave: View {
    var color: Color
    @State private var drift = false

    var body: some View {
        RentWaveShape().fill(color)
            .padding(.horizontal, -60)
            .offset(x: drift ? 50 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) { drift = true }
            }
    }
}

/// "M0 8 Q25 0 50 8 T100 8 … V14 H0 Z" over the width.
private struct RentWaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step: CGFloat = 50
        let h = rect.height
        let mid: CGFloat = h * 8 / 14
        p.move(to: CGPoint(x: rect.minX, y: mid))
        var x: CGFloat = rect.minX
        var up = true
        while x < rect.maxX {
            let ctrlY: CGFloat = up ? 0 : h
            p.addQuadCurve(to: CGPoint(x: x + step, y: mid), control: CGPoint(x: x + step / 2, y: ctrlY))
            x += step
            up.toggle()
        }
        p.addLine(to: CGPoint(x: x, y: h))
        p.addLine(to: CGPoint(x: rect.minX, y: h))
        p.closeSubpath()
        return p
    }
}

// MARK: Set-up sheet

/// "Put the share in on" − 25th +: a day of the month (1…31 unless `range` says otherwise), said
/// as an ordinal, with VoiceOver's adjustable action.
struct OrdinalDayStepper: View {
    var label: String
    @Binding var day: Int
    var range: ClosedRange<Int> = 1...31

    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            RoundButton(icon: "minus", label: "A day earlier", size: 44) { step(-1) }
            Text(RentJar.ordinal(day)).font(.geist(18, .medium)).foregroundStyle(Tok.text)
                .frame(minWidth: 52)
                .contentTransition(.numericText())
            RoundButton(icon: "plus", label: "A day later", size: 44) { step(1) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue("The \(RentJar.ordinal(day))")
        .accessibilityAdjustableAction { dir in
            if dir == .increment { step(1) } else if dir == .decrement { step(-1) }
        }
    }

    private func step(_ n: Int) { day = min(range.upperBound, max(range.lowerBound, day + n)) }
}

/// Change rent cheques (not on the boards): your own rent only. The cheque, how often it's due
/// and its next date (whose day is the cheque day, `Household.rentDay`), and when the share goes
/// in: payday (`rentSaveDay` left out, so it follows the pay) or a day of its own. Remove takes
/// the jar off Budget (what went in stays recorded). Your parents' rent has its own set-up
/// (`ParentsSetupSheet`).
@MainActor
struct RentSetupSheet: View {
    @Environment(HouseholdStore.self) private var store
    @State private var amt = ""
    @State private var every = RentJar.defaultEvery
    @State private var date = Date()
    /// The share goes in on payday.
    @State private var onPayday = true
    /// The share's own day when not on payday.
    @State private var saveDay = 1
    @State private var loaded = false
    /// The next cheque's date and the cheque day as loaded: a day past a short month's end (the
    /// 31st shown as Feb 28) stays the 31st unless another date is picked.
    @State private var startIso = ""
    @State private var startDay = 0

    private static let choices: [Int] = [1, 2, 3, 4, 6, 12]

    var body: some View {
        let L = store.ledger()
        let h: Household? = L?.household
        let isSet: Bool = h.map { RentJar.isSet($0) } ?? false
        let remove: (() -> Void)? = isSet ? { removeAll() } : nil
        let cur: String = L?.money.currency ?? ""
        let payday: Int = h.map { Payday.day($0) } ?? 1
        let hasPay: Bool = h.map { Payday.hasPay($0) } ?? false
        FormSheetFrame(kicker: isSet ? "Change the rent jar" : "Set up the rent jar", title: "Rent cheques",
                       canSave: canSave, onSave: save, onDelete: remove,
                       deleteMessage: "The rent jar goes from Budget. What went in stays recorded; bills and entries stay as they are.") {
            FormLabel("One rent cheque (\(cur))")
            CreamField(placeholder: "e.g. 19500", text: $amt, keyboard: .decimalPad)
            FormLabel("How often it's due").padding(.top, 16)
            FlowRow(spacing: 8) {
                ForEach(RentSetupSheet.choices, id: \.self) { n in
                    CreamChip(label: everyLabel(n), on: every == n) { every = n }
                }
            }
            DatePicker(selection: $date, displayedComponents: .date) {
                Text("Next rent cheque").font(.geist(15)).foregroundStyle(Tok.text)
            }
            .tint(Tok.cap)
            .frame(minHeight: 44)
            .padding(.top, 12)
            .accessibilityHint("Its day is the day every rent cheque is dated")
            note("Rent cheque: \(chequeLine)")
            FormLabel("Put the share in on").padding(.top, 22)
            FlowRow(spacing: 8) {
                CreamChip(label: hasPay ? "Payday (\(RentJar.ordinal(payday)))" : "Payday", on: onPayday) { onPayday = true }
                    .accessibilityHint("The share goes in when your pay comes in, and follows your payday if it changes")
                CreamChip(label: "Another day", on: !onPayday) {
                    if onPayday { saveDay = payday }
                    onPayday = false
                }
                .accessibilityHint("Pick the day of the month the share goes in")
            }
            if !onPayday {
                OrdinalDayStepper(label: "Each month on the", day: $saveDay)
                    .padding(.top, 12)
            }
            note(shareNote(L, payday: payday, hasPay: hasPay))
        }
        .presentationDetents([.large])
        .onAppear { load(L) }
    }

    private var canSave: Bool {
        let a: Double = parseAmount(amt) ?? 0
        return a > 0
    }

    /// The cheque day: the picked date's day (the loaded one while the date is as loaded).
    private var chequeDay: Int {
        if startDay > 0 && DateKit.iso(date) == startIso { return startDay }
        return DateKit.cal.component(.day, from: date)
    }

    /// "every 3 months on the 10th".
    private var chequeLine: String {
        let often: String = every == 1 ? "every month" : (every == 12 ? "once a year" : "every \(every) months")
        return "\(often) on the \(RentJar.ordinal(chequeDay))"
    }

    private func everyLabel(_ n: Int) -> String {
        switch n {
        case 1: return "Every month"
        case 12: return "Once a year"
        default: return "Every \(n) months"
        }
    }

    private func shareNote(_ L: Ledger?, payday: Int, hasPay: Bool) -> String {
        let when: String
        if onPayday {
            when = hasPay ? "each payday (the \(RentJar.ordinal(payday)))" : "each payday (set your pay under Budget › Income)"
        } else {
            when = "on the \(RentJar.ordinal(saveDay)) of each month"
        }
        guard let a = parseAmount(amt), a > 0, let m = L?.money else {
            return "A share of it goes into the jar \(when), so the cheque is covered when it comes."
        }
        let share: Double = a / Double(max(1, every))
        return "\(m.f(share)) goes into the jar \(when)."
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
    }

    private func load(_ L: Ledger?) {
        guard !loaded, let L else { return }
        loaded = true
        let h = L.household
        if let a = h.rentAmt, a > 0 { amt = fmt(a) }
        every = RentJar.every(h)
        if let s = RentJar.state(h, today: L.todayIso) {
            date = DateKit.date(s.next)
        } else if let d = h.rentDate, d.count >= 10 {
            date = DateKit.date(d)
        }
        if RentJar.isSet(h) {
            startIso = DateKit.iso(date)
            startDay = RentJar.chequeDay(h)
        }
        onPayday = RentJar.followsPayday(h)
        saveDay = RentJar.saveDay(h)
    }

    /// Field by field (`updateHousehold`), so what the other phone set elsewhere stays.
    private func save() {
        var fields: [AnyHashable: Any] = [:]
        var drop: [String] = []
        if let a = parseAmount(amt), a > 0 {
            fields["rentAmt"] = a
            fields["rentEvery"] = every
            fields["rentDate"] = DateKit.iso(date)
            fields["rentDay"] = chequeDay
        } else {
            drop.append(contentsOf: ["rentAmt", "rentEvery", "rentDate", "rentDay"])
        }
        if onPayday {
            drop.append("rentSaveDay")
        } else {
            fields["rentSaveDay"] = max(1, min(31, saveDay))
        }
        store.updateHousehold(fields)
        store.removeHouseholdFields(drop)
    }

    /// Your own rent's set-up only: what went in (`rentIn`) and your parents' rent stay.
    private func removeAll() {
        store.removeHouseholdFields(["rentAmt", "rentEvery", "rentDate", "rentDay", "rentSaveDay"])
    }
}
