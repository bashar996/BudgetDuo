import SwiftUI

// Accounts › Match your bank (Match25Duo, Match25DuoDone, Match25Fold, Match25Up and their Paper
// twins). The numbers are in `MatchBank` (Model).
//
// Left (open Duo) or first (folded, upright): one card per current or savings account, its
// owner's initial, the gap (−450 / +190 / ✓), what the bank says typed into a dashed line and
// "App says 8,650". Under them the gap as a warm ball, sized by how far off the app is
// ("640 missing" / "extra"), over a dashed ghost ring; once every account matches, the two
// coins with confetti. Right (or below): "What’s missing?" ("What came in?" when the banks have
// more, "It matches" when done), up to three suggestions as tiles (hold to log one, as paying
// always is; tap a logged one to undo it), "Something else" (Add entry), "Last months" (the
// last six checks, a ✓ when matched) and "Look again later" / "Done until Jan 1", which saves
// the month in `Household.matchLog` and goes back. Under it, this phone's reminder on the 1st.
// Reduce Motion: the ball doesn't bob or grow, the coins don't sway, the hold doesn't sweep.

/// Match25's colours (Night, Paper): `--zl`, `--zw`, `--zg`, `--zm` and the warm ball.
enum MatchLook {
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let ghost = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    static let mute = Color.dyn(0xA3ACA8, 0x56605B)
    static let okEdge = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.55, paper: 0.5)
    static let focus = Color.dyn(0xD8F59A, 0x1B6B52)
    /// The ball's and the gap dots' ink, the logged tiles' ink (the same in both looks).
    static let warmInk = Color(hex: 0x3A0C10)
    static let ink = Color(hex: 0x08110D)
    static let loggedSub = Color(hex: 0x24443A)
    static let lime = Color(hex: 0xD8F59A)

    /// The owners' bubbles: A mint, B lilac, both of you amber.
    static func bubble(_ w: Who) -> Color {
        switch w {
        case .a: return Color(hex: 0xC8F3E1)
        case .b: return Color(hex: 0xE3BDF7)
        case .joint: return Color(hex: 0xF3D98B)
        }
    }

    static var loggedFill: LinearGradient {
        LinearGradient(stops: [.init(color: Color(hex: 0xEEFBC8), location: 0), .init(color: Color(hex: 0xBDF0DD), location: 0.6),
                               .init(color: Color(hex: 0x9ADFF0), location: 1)],
                       startPoint: UnitPoint(x: 0.33, y: 0), endPoint: UnitPoint(x: 0.67, y: 1))
    }
}

/// How the page is laid out: the open Duo's two panes, folded beside the rail, or upright.
enum MatchPosture {
    case wide, folded, upright

    /// The gap stage's height, the ball's full size and the ghost ring (".gap", ".gho").
    var stage: CGFloat { self == .wide ? 334 : self == .folded ? 236 : 290 }
    var full: CGFloat { self == .wide ? 286 : self == .folded ? 208 : 252 }
    var ghost: CGFloat { self == .wide ? 296 : self == .folded ? 216 : 260 }
    var coin: CGFloat { self == .folded ? 122 : 150 }
}

/// A suggestion logged on this visit, and the entry that logged it (tap the tile to undo).
private struct MatchLogged: Identifiable {
    let s: MatchSuggestion
    let txId: String
    var id: String { s.id }
}

/// One of the last six months on the "Last months" card.
private struct MatchMonth: Identifiable {
    let ym: String
    /// nil: not checked; 0: matched.
    let gap: Double?
    let current: Bool
    var id: String { ym }
}

@MainActor
struct MatchBankView: View {
    init() {}

    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// What's typed for each account (account id → text).
    @State private var typed: [String: String] = [:]
    @State private var loaded = false
    /// Something was typed since the page opened (saved when you leave).
    @State private var dirty = false
    @State private var logged: [MatchLogged] = []
    /// The biggest gap seen on this visit: the ball is full size for it and shrinks from there.
    @State private var peak: Double = 0
    @State private var remind = LocalReminders.isOn(.matchBank)
    @State private var logs = 0
    @FocusState private var focus: String?

    private var posture: MatchPosture {
        if router.isWide && !halfPane { return .wide }
        return railShown ? .folded : .upright
    }

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
            } else {
                Color.clear
            }
        }
        .keyboardDoneBar()
        .sensoryFeedback(.success, trigger: logs)
        .onDisappear { saveOnLeave() }
    }

    // MARK: Numbers

    private func bank() -> [String: Double] {
        var out: [String: Double] = [:]
        for (k, v) in typed {
            if let n = MatchBank.number(v) { out[k] = n }
        }
        return out
    }

    private func load(_ L: Ledger) {
        guard !loaded else { return }
        loaded = true
        // Balances typed earlier today come back (later, the app has moved on: type them again).
        guard let r = L.household.matchLog?[L.calendarYm], DateKit.iso(r.at) == L.todayIso else { return }
        var t: [String: String] = [:]
        for (k, v) in r.bank { t[k] = fmt(v) }
        typed = t
    }

    private func binding(_ id: String) -> Binding<String> {
        Binding<String>(get: { typed[id] ?? "" }, set: { (v: String) in
            typed[id] = v
            dirty = true
        })
    }

    // MARK: Layout

    private func page(_ L: Ledger) -> some View {
        let lines: [MatchLine] = MatchBank.lines(L, bank: bank())
        let spread: Double = MatchBank.spread(lines)
        return SplitPage(title: "Match your bank", cap: "Accounts", route: .matchBank, spacing: 12) {
            leftPart(L, lines)
        } detail: {
            rightPart(L, lines)
        }
        .onAppear {
            load(L)
            peak = max(peak, spread)
        }
        .onChange(of: spread) { _, v in if v > peak { peak = v } }
    }

    @ViewBuilder
    private func leftPart(_ L: Ledger, _ lines: [MatchLine]) -> some View {
        if lines.isEmpty {
            EmptyState(icon: "🏦", title: "No bank accounts yet",
                       text: "Add your current and savings accounts. Once a month you type what each bank says, and Twofold shows what’s missing.",
                       action: (label: "Add an account", run: { router.form = .account(nil) }))
                .glassCard(padding: 23)
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(lines) { l in
                    MatchBankCard(line: l, owner: ownerInitial(l.account.who, L), ownerName: ownerName(l.account, L),
                                  money: L.money, text: binding(l.id), focus: $focus)
                }
            }
            .rise(0)
            MatchGapStage(spread: MatchBank.spread(lines), missing: MatchBank.missing(lines), typed: MatchBank.anyTyped(lines),
                          done: MatchBank.matched(lines), scale: max(peak, historyMax(L), 1), posture: posture,
                          money: L.money)
        }
    }

    @ViewBuilder
    private func rightPart(_ L: Ledger, _ lines: [MatchLine]) -> some View {
        if !lines.isEmpty {
            let done = MatchBank.matched(lines)
            Text(heading(lines, done))
                .font(.geist(posture == .wide ? 32 : 30, .semibold))
                .tracking(em: -0.03, size: 32)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, posture == .wide ? 8 : 10).padding(.horizontal, 6).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            tiles(L, lines).rise(1)
            historyCard(L, lines).rise(2)
            GlowButton(done ? "Done until \(MatchBank.shortDay(MatchBank.nextCheck(after: L.todayIso)))" : "Look again later",
                       kind: .primary, full: true, height: 56, fontSize: 16) {
                finish(L, lines)
            }
            .accessibilityHint(done ? "Saves this month as matched and goes back to Accounts"
                                    : "Keeps what you typed for this month and goes back to Accounts")
            SwitchRow(title: "Remind me on the 1st", sub: "A notification on this phone each month",
                      isOn: Binding<Bool>(get: { remind }, set: { (v: Bool) in setRemind(v) }), first: true)
                .padding(.horizontal, 6)
        }
    }

    private func heading(_ lines: [MatchLine], _ done: Bool) -> String {
        if done { return "It matches" }
        if !MatchBank.anyTyped(lines) || MatchBank.missing(lines) { return "What’s missing?" }
        return "What came in?"
    }

    private func ownerInitial(_ w: Who, _ L: Ledger) -> String {
        let a: String = String(L.household.nameA.prefix(1)).uppercased()
        let b: String = String(L.household.nameB.prefix(1)).uppercased()
        switch w {
        case .a: return a.isEmpty ? "A" : a
        case .b: return b.isEmpty ? "B" : b
        case .joint: return a + b
        }
    }

    /// "Bashar’s Current", "Joint Savings", for VoiceOver.
    private func ownerName(_ a: Account, _ L: Ledger) -> String {
        a.who == .joint ? "Joint \(a.name)" : "\(L.name(a.who))’s \(a.name)"
    }

    private func historyMax(_ L: Ledger) -> Double {
        let saved: [String: MatchRecord] = L.household.matchLog ?? [:]
        return MatchBank.history(saved, ym: L.calendarYm).compactMap { $0.gap }.max() ?? 0
    }

    // MARK: Suggestions

    private func tiles(_ L: Ledger, _ lines: [MatchLine]) -> some View {
        let kept: [MatchLogged] = logged.filter { x in L.tx.contains { $0.id == x.txId } }
        let fresh: [MatchSuggestion] = MatchBank.suggestions(L, lines: lines, limit: 3)
            .filter { s in !kept.contains { $0.id == s.id } }
        let room: Int = max(0, 3 - kept.count)
        let shown: [MatchSuggestion] = Array(fresh.prefix(room))
        let missing = MatchBank.missing(lines)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(kept) { x in
                MatchTile(emoji: emoji(x.s, L), amount: L.money.num(x.s.amount), name: x.s.name, note: "Logged", logged: true,
                          holdToLog: false, voice: "\(x.s.name), \(L.money.f(x.s.amount)). Logged",
                          onLog: {}, onUndo: { undo(x) })
            }
            ForEach(shown) { s in
                MatchTile(emoji: emoji(s, L), amount: L.money.num(s.amount), name: s.name, note: MatchBank.note(s), logged: false,
                          holdToLog: true, voice: "\(s.name), \(L.money.f(s.amount)). \(MatchBank.spokenNote(s))",
                          onLog: { logSuggestion(s) }, onUndo: {})
            }
            MatchTile(emoji: "➕", amount: "", name: "Something else", note: missing ? "Log it now" : "Log what came in",
                      logged: false, holdToLog: false, voice: missing ? "Log something else" : "Log money that came in",
                      onLog: { somethingElse(L, lines) }, onUndo: {})
        }
    }

    private func emoji(_ s: MatchSuggestion, _ L: Ledger) -> String {
        if let id = s.billId, let b = L.bills.first(where: { $0.id == id }) {
            return b.sub ? SubPlan.icon(b) : Catalog.emoji(b.cat)
        }
        return s.type == .income ? Catalog.emoji("income") : Catalog.emoji(s.cat)
    }

    /// Logs a suggestion: a bill is paid as Bills pays it (its entry and the paid mark), anything
    /// else is logged as it came last time, on its day this month.
    private func logSuggestion(_ s: MatchSuggestion) {
        guard let L = store.ledger() else { return }
        let txId: String
        if s.kind == .bill, let id = s.billId, let b = L.bills.first(where: { $0.id == id }) {
            if b.sub {
                SubPlan.pay(b, on: s.date, L, store)
            } else {
                store.togglePaid(BillRow(bill: b, due: s.date, isPaid: false), account: L.mainAccountId)
            }
            txId = "bill-\(b.id)-\(s.date.prefix(7))"
        } else {
            let id = "match-\(UUID().uuidString)"
            let t = Tx(id: id, date: s.date, name: s.name, cat: s.cat, amt: s.amount, who: s.who, type: s.type,
                       acct: s.acct, createdAt: Date())
            store.save(t)
            txId = id
        }
        logs += 1
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            logged.append(MatchLogged(s: s, txId: txId))
        }
        AccessibilityNotification.Announcement("Logged \(s.name), \(L.money.f(s.amount))").post()
    }

    /// Deletes what a tile logged (with the Undo toast).
    private func undo(_ x: MatchLogged) {
        if let t = store.tx.first(where: { $0.id == x.txId }) { router.delete(t, store) }
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            logged.removeAll { $0.id == x.id }
        }
    }

    /// Add entry, on the account that's furthest off (income when the banks have more).
    private func somethingElse(_ L: Ledger, _ lines: [MatchLine]) {
        let worst: MatchLine? = lines.filter { $0.gap != nil }.max { abs($0.gap ?? 0) < abs($1.gap ?? 0) }
        let acct: String = worst?.id ?? L.mainAccountId ?? ""
        let income: Bool = (worst?.gap ?? 0) < 0
        router.add(store, L) { (d: inout EntryDraft) in
            if !acct.isEmpty { d.acct = acct }
            if income { d.type = .income }
        }
    }

    // MARK: Last months

    private func historyCard(_ L: Ledger, _ lines: [MatchLine]) -> some View {
        let saved: [String: MatchRecord] = L.household.matchLog ?? [:]
        let live: Double? = MatchBank.anyTyped(lines) ? (MatchBank.matched(lines) ? 0 : MatchBank.spread(lines)) : nil
        let months: [MatchMonth] = MatchBank.history(saved, ym: L.calendarYm, current: live).map { (m: (ym: String, gap: Double?)) -> MatchMonth in
            MatchMonth(ym: m.ym, gap: m.gap, current: m.ym == L.calendarYm)
        }
        let scale: Double = max(peak, months.compactMap { $0.gap }.max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Last months")
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(months) { m in
                    MatchMonthDot(month: m, scale: scale, money: L.money)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 14)
        }
        .glassCard(vertical: 16, horizontal: 18)
    }

    // MARK: Saving

    private func record(_ L: Ledger, _ lines: [MatchLine]) -> [String: Any]? {
        var typedBank: [String: Double] = [:]
        for l in lines { if let b = l.bank { typedBank[l.id] = b } }
        guard !typedBank.isEmpty else { return nil }
        return ["bank": typedBank, "gap": MatchBank.spread(lines), "done": MatchBank.matched(lines),
                "by": store.me.rawValue, "at": Date()]
    }

    private func write(_ L: Ledger, _ lines: [MatchLine]) {
        guard let r = record(L, lines) else { return }
        store.updateHousehold(["matchLog.\(L.calendarYm)": r])
        dirty = false
    }

    /// "Look again later" / "Done until Jan 1": keeps the month, asks once for the reminder on the
    /// 1st (if it's on), and goes back.
    private func finish(_ L: Ledger, _ lines: [MatchLine]) {
        focus = nil
        write(L, lines)
        if remind {
            Task { @MainActor in
                if await LocalReminders.requestIfNeeded() { ReminderSync.scheduleMatch() }
            }
        }
        withAnimation(Motion.spring) { router.back() }
    }

    private func saveOnLeave() {
        guard dirty, let L = store.ledger() else { return }
        write(L, MatchBank.lines(L, bank: bank()))
    }

    private func setRemind(_ on: Bool) {
        remind = on
        LocalReminders.set(.matchBank, on: on)
        guard on else { return }
        Task { @MainActor in
            if await LocalReminders.requestIfNeeded() { ReminderSync.scheduleMatch() }
        }
    }
}

// MARK: - Pieces

/// One account (".mb", 24pt corners): the owner's bubble and the account, the gap on the right;
/// the bank balance typed on a dashed line (27pt) beside 🏦; "App says 8,650". Matched: a lime edge.
private struct MatchBankCard: View {
    let line: MatchLine
    let owner: String
    let ownerName: String
    let money: Money
    @Binding var text: String
    var focus: FocusState<String?>.Binding

    var body: some View {
        let on: Bool = focus.wrappedValue == line.id
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(owner).font(.geist(owner.count > 1 ? 9 : 11, .semibold)).foregroundStyle(MatchLook.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: 24, height: 24)
                    .background { Circle().fill(MatchLook.bubble(line.account.who)) }
                Text(line.account.name).font(.geist(13, .medium)).foregroundStyle(MatchLook.mute).lineLimit(1)
                Spacer(minLength: 4)
                Text(tag).font(.geist(13, .semibold)).foregroundStyle(line.matches ? Tok.cap : MatchLook.mute).lineLimit(1)
            }
            .accessibilityHidden(true)
            HStack(spacing: 6) {
                TextField("", text: $text, prompt: Text("Type it").foregroundColor(Tok.placeholder))
                    .keyboardType(.decimalPad)
                    .font(.geist(27, .semibold))
                    .foregroundStyle(Tok.text)
                    .lineLimit(1)
                    .frame(minHeight: 44)
                    .focused(focus, equals: line.id)
                    .overlay(alignment: .bottom) { underline(on) }
                    .accessibilityLabel("\(ownerName), balance at the bank")
                    .accessibilityHint("App says \(money.f(line.app))\(spokenGap)")
                Text("🏦").font(.system(size: 18)).accessibilityHidden(true)
            }
            .padding(.top, 6)
            Text("App says \(money.num(line.app))").font(.geist(12)).foregroundStyle(MatchLook.mute)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 7)
                .accessibilityHidden(true)
        }
        .padding(.top, 12).padding(.horizontal, 14).padding(.bottom, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { RoundedRectangle(cornerRadius: 24, style: .continuous).fill(MatchLook.wash) }
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(line.matches ? MatchLook.okEdge : MatchLook.line, lineWidth: 1.5)
        }
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture { focus.wrappedValue = line.id }
    }

    /// "−450" (the bank has less), "+190" (more), "✓", or nothing until typed.
    private var tag: String {
        guard let g = line.gap else { return "" }
        if line.matches { return "✓" }
        return (g > 0 ? "−" : "+") + money.num(abs(g))
    }

    private var spokenGap: String {
        guard let g = line.gap else { return "" }
        if line.matches { return ". It matches" }
        return g > 0 ? ". The bank has \(money.f(g)) less" : ". The bank has \(money.f(-g)) more"
    }

    @ViewBuilder
    private func underline(_ on: Bool) -> some View {
        if on {
            Rectangle().fill(MatchLook.focus).frame(height: 2)
        } else {
            MatchDash().stroke(MatchLook.ghost, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .frame(height: 2)
        }
    }
}

/// A straight line across the middle of its box (for the dashed underline).
private struct MatchDash: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// The gap (".gap"): the warm ball over the dashed ghost ring, or the coins once it matches.
private struct MatchGapStage: View {
    let spread: Double
    let missing: Bool
    let typed: Bool
    let done: Bool
    let scale: Double
    let posture: MatchPosture
    let money: Money

    var body: some View {
        ZStack {
            if done {
                MatchCoins(size: posture.coin)
                    .transition(.opacity)
            } else {
                Circle()
                    .stroke(MatchLook.ghost, style: StrokeStyle(lineWidth: 2.5, dash: [7, 6]))
                    .frame(width: posture.ghost, height: posture.ghost)
                    .accessibilityHidden(true)
                if typed && spread >= 0.005 {
                    MatchBall(diameter: diameter, number: money.num(spread), label: missing ? "missing" : "extra",
                              voice: missing ? "\(money.f(spread)) missing from the app" : "\(money.f(spread)) more in the bank than in the app")
                } else {
                    Text(typed ? "Type the rest" : "Type what each bank says")
                        .font(.geist(15, .medium)).foregroundStyle(Tok.sub)
                        .multilineTextAlignment(.center)
                        .frame(width: posture.ghost * 0.6)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: posture.stage)
    }

    /// Full size for the biggest gap seen, down to 96pt (by area, so it reads as an amount).
    private var diameter: CGFloat {
        let k: Double = (min(1, spread / max(1, scale))).squareRoot()
        return max(96, posture.full * CGFloat(k))
    }
}

/// The warm ball (".gcn"): a glossy coral sphere, the gap (27% of its size) and "missing".
private struct MatchBall: View {
    let diameter: CGFloat
    let number: String
    let label: String
    let voice: String
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var bob = false

    init(diameter: CGFloat, number: String, label: String, voice: String) {
        self.diameter = diameter; self.number = number; self.label = label; self.voice = voice
    }

    var body: some View {
        let d = diameter
        ZStack {
            Circle().fill(RadialGradient(stops: [.init(color: Color(hex: 0xFFE7DC), location: 0),
                                                 .init(color: Color(hex: 0xF7A58E), location: 0.46),
                                                 .init(color: Color(hex: 0xD9566A), location: 1)],
                                         center: UnitPoint(x: 0.42, y: 0.34), startRadius: 0, endRadius: d * 0.88))
            Circle().fill(RadialGradient(stops: [.init(color: Color.white.opacity(0.95), location: 0),
                                                 .init(color: Color.white.opacity(0), location: 1)],
                                         center: UnitPoint(x: 0.32, y: 0.24), startRadius: 0, endRadius: d * 0.25))
            Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 2)
            Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 1.5).padding(d * 0.07)
            VStack(spacing: 4) {
                Text(number).font(.geist(d * 0.27, .semibold)).tracking(em: -0.045, size: d * 0.27)
                    .lineLimit(1).minimumScaleFactor(0.4)
                Text(label).font(.geist(14, .semibold)).lineLimit(1)
            }
            .foregroundStyle(MatchLook.warmInk)
            .padding(.horizontal, d * 0.12)
        }
        .frame(width: d, height: d)
        .shadow(color: Color(hex: 0xF58C82, opacity: 0.42), radius: 34)
        .offset(y: bob ? -7 : 0)
        .animation(Motion.pick(reduce, .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7)), value: d)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
        .onAppear { startBob() }
        .onChange(of: reduce) { _, _ in startBob() }
    }

    /// Bobs 7pt up and back every 5s; Reduce Motion holds still.
    private func startBob() {
        if reduce {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { bob = false }
        } else if !bob {
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) { bob = true }
        }
    }
}

/// It matches (".okp"): the two coins with faces, side by side and leaning together, in
/// confetti. They sway gently; Reduce Motion holds them still.
private struct MatchCoins: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var sway = false

    init(size: CGFloat) { self.size = size }

    private static let confetti: [UInt32] = [0xD8F59A, 0xF5A0A4, 0xF3C86B, 0xDDB0F5, 0x8FE3F0]

    var body: some View {
        ZStack {
            confettiField
            HStack(spacing: -14) {
                MatchCoinFace(size: size, tinted: false)
                    .rotationEffect(.degrees(sway ? 6 : 0))
                    .offset(x: sway ? 8 : 0)
                MatchCoinFace(size: size, tinted: true)
                    .rotationEffect(.degrees(sway ? -6 : 0))
                    .offset(x: sway ? -8 : 0)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The app matches every bank")
        .onAppear { startSway() }
        .onChange(of: reduce) { _, _ in startSway() }
    }

    private func startSway() {
        if reduce {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { sway = false }
        } else if !sway {
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { sway = true }
        }
    }

    /// Still confetti scattered round the coins.
    private var confettiField: some View {
        let w: CGFloat = size * 2.7
        let h: CGFloat = size * 1.5
        return ZStack {
            ForEach(0..<30, id: \.self) { (i: Int) in
                let a: Double = Double(i) * 2.39996
                let r: Double = 0.62 + 0.38 * Double((i * 7) % 10) / 10
                let x: CGFloat = CGFloat(cos(a) * r) * w / 2
                let y: CGFloat = CGFloat(sin(a) * r) * h / 2
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(hex: MatchCoins.confetti[i % MatchCoins.confetti.count]))
                    .frame(width: CGFloat(6 + (i * 3) % 6), height: CGFloat(4 + (i * 5) % 4))
                    .rotationEffect(.degrees(Double((i * 47) % 180)))
                    .offset(x: x, y: y)
            }
        }
        .frame(width: w, height: h)
        .accessibilityHidden(true)
    }
}

/// One coin with a face (mint for the first of you, lilac for the other).
private struct MatchCoinFace: View {
    let size: CGFloat
    let tinted: Bool

    var body: some View {
        let stops: [Gradient.Stop] = tinted
            ? [.init(color: Color(hex: 0xFCEBFF), location: 0), .init(color: Color(hex: 0xDDB0F5), location: 0.48),
               .init(color: Color(hex: 0x8A5BD0), location: 1)]
            : [.init(color: Color(hex: 0xE6FFF4), location: 0), .init(color: Color(hex: 0x9FE8CF), location: 0.48),
               .init(color: Color(hex: 0x2E8E72), location: 1)]
        let glow: Color = tinted ? Color(hex: 0xD6A0F5, opacity: 0.45) : Color(hex: 0x8CF0C8, opacity: 0.45)
        return ZStack {
            Circle().fill(RadialGradient(stops: stops, center: UnitPoint(x: 0.42, y: 0.34), startRadius: 0, endRadius: size * 0.88))
            Circle().fill(RadialGradient(stops: [.init(color: Color.white.opacity(0.95), location: 0),
                                                 .init(color: Color.white.opacity(0), location: 1)],
                                         center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: size * 0.27))
            Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 2)
            MatchFace().frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .shadow(color: glow, radius: 30)
    }
}

/// The face, drawn in the board's 178-unit box: two eyes, a smile and pink cheeks.
private struct MatchFace: View {
    var body: some View {
        Canvas { (ctx: inout GraphicsContext, size: CGSize) in
            let k: CGFloat = size.width / 178
            let ink = Color(hex: 0x14231C)
            let cheek = Color(hex: 0xFF9FB2, opacity: 0.45)
            ctx.fill(Path(ellipseIn: CGRect(x: (68 - 5.5) * k, y: (92 - 7.5) * k, width: 11 * k, height: 15 * k)), with: .color(ink))
            ctx.fill(Path(ellipseIn: CGRect(x: (110 - 5.5) * k, y: (92 - 7.5) * k, width: 11 * k, height: 15 * k)), with: .color(ink))
            ctx.fill(Path(ellipseIn: CGRect(x: 46 * k, y: 100 * k, width: 16 * k, height: 16 * k)), with: .color(cheek))
            ctx.fill(Path(ellipseIn: CGRect(x: 116 * k, y: 100 * k, width: 16 * k, height: 16 * k)), with: .color(cheek))
            var smile = Path()
            smile.move(to: CGPoint(x: 77 * k, y: 110 * k))
            smile.addQuadCurve(to: CGPoint(x: 101 * k, y: 110 * k), control: CGPoint(x: 89 * k, y: 123 * k))
            ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 5 * k, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

/// A suggestion (".su", 26pt corners, at least 118 tall): the emoji (30pt) and the amount (22pt)
/// on top, the name (15pt) and why (12pt) below. Hold for a second to log it (the light sweeps
/// in from the left; "Keep holding…"); logged, it turns lime with a tick, and a tap undoes it.
/// "Something else" (and a logged tile) is a plain tap.
private struct MatchTile: View {
    let emoji: String
    let amount: String
    let name: String
    let note: String
    let logged: Bool
    let holdToLog: Bool
    let voice: String
    let onLog: () -> Void
    let onUndo: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var holding = false
    @State private var progress: CGFloat = 0

    init(emoji: String, amount: String, name: String, note: String, logged: Bool, holdToLog: Bool, voice: String,
         onLog: @escaping () -> Void, onUndo: @escaping () -> Void) {
        self.emoji = emoji; self.amount = amount; self.name = name; self.note = note; self.logged = logged
        self.holdToLog = holdToLog; self.voice = voice; self.onLog = onLog; self.onUndo = onUndo
    }

    var body: some View {
        if logged || !holdToLog {
            Button(action: logged ? onUndo : onLog) { face }
                .buttonStyle(PressStyle(scale: 0.97))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voice)
                .accessibilityAddTraits(logged ? [.isButton, .isSelected] : .isButton)
                .accessibilityHint(logged ? "Deletes it again, with Undo" : "Opens Add entry")
        } else {
            face
                .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .onLongPressGesture(minimumDuration: 1.0, maximumDistance: 40) {
                    confirm()
                } onPressingChanged: { (pressing: Bool) in
                    if pressing { start() } else if holding { cancel() }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(voice)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Logs it. Double-tap, or touch and hold")
                .accessibilityAction { onLog() }
        }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 6) {
                Text(emoji).font(.system(size: 30))
                Spacer(minLength: 4)
                if !amount.isEmpty {
                    Text(amount).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            Spacer(minLength: 10)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.geist(15, .semibold)).lineLimit(2)
                Text(holding ? "Keep holding…" : note).font(.geist(12))
                    .foregroundStyle(logged ? MatchLook.loggedSub : MatchLook.mute)
                    .lineLimit(2)
            }
            .padding(.trailing, logged ? 30 : 0)
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(logged ? MatchLook.ink : Tok.text)
        .padding(.vertical, 12).padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .background { background }
        .overlay(alignment: .bottomTrailing) {
            if logged {
                Text("✓").font(.geist(14, .semibold)).foregroundStyle(MatchLook.lime)
                    .frame(width: 26, height: 26)
                    .background { Circle().fill(MatchLook.ink) }
                    .padding(12)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var background: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        if logged {
            shape.fill(MatchLook.loggedFill)
        } else {
            ZStack(alignment: .leading) {
                shape.fill(MatchLook.wash)
                GeometryReader { g in
                    Rectangle().fill(MatchLook.loggedFill)
                        .frame(width: g.size.width * progress)
                }
                .clipShape(shape)
                .opacity(0.55)
                shape.strokeBorder(holding ? MatchLook.focus : MatchLook.line, lineWidth: 1.5)
            }
        }
    }

    private func start() {
        holding = true
        if reduce { return }
        withAnimation(.timingCurve(0.45, 0, 0.6, 1, duration: 1.0)) { progress = 1 }
    }

    private func cancel() {
        holding = false
        withAnimation(Motion.pick(reduce, .easeOut(duration: 0.3))) { progress = 0 }
    }

    private func confirm() {
        holding = false
        progress = 0
        onLog()
    }
}

/// One month on "Last months" (".hs"): a lime ✓ when it matched, a coral dot sized by what was
/// missing, a dashed ring when it wasn't checked; the month under it.
private struct MatchMonthDot: View {
    let month: MatchMonth
    let scale: Double
    let money: Money

    var body: some View {
        VStack(spacing: 8) {
            dot
            Text(DateKit.monthName(month.ym, short: true)).font(.geist(12)).foregroundStyle(MatchLook.mute).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
    }

    private var size: CGFloat {
        guard let g = month.gap, g >= 0.005 else { return 34 }
        return 34 + CGFloat(min(1, g / max(1, scale))) * 18
    }

    @ViewBuilder
    private var dot: some View {
        let s = size
        if let g = month.gap {
            let ok = g < 0.005
            ZStack {
                Circle().fill(ok ? okFill : warmFill)
                Text(ok ? "✓" : money.num(g)).font(.geist(12, .semibold))
                    .foregroundStyle(ok ? MatchLook.ink : MatchLook.warmInk)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 3)
            }
            .frame(width: s, height: s)
        } else {
            Circle().stroke(MatchLook.ghost, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .frame(width: 32, height: 32)
                .overlay { Text("–").font(.geist(12)).foregroundStyle(MatchLook.mute) }
                .frame(width: 34, height: 34)
        }
    }

    private var okFill: RadialGradient {
        RadialGradient(stops: [.init(color: Color(hex: 0xF6FFE2), location: 0), .init(color: Color(hex: 0xD8F59A), location: 0.45),
                               .init(color: Color(hex: 0x7FD9EA), location: 1)],
                       center: UnitPoint(x: 0.36, y: 0.28), startRadius: 0, endRadius: size * 0.85)
    }

    private var warmFill: RadialGradient {
        RadialGradient(stops: [.init(color: Color(hex: 0xFFE7DC), location: 0), .init(color: Color(hex: 0xF7A58E), location: 0.5),
                               .init(color: Color(hex: 0xD9566A), location: 1)],
                       center: UnitPoint(x: 0.36, y: 0.28), startRadius: 0, endRadius: size * 0.85)
    }

    private var voice: String {
        let name = DateKit.monthName(month.ym)
        guard let g = month.gap else { return "\(name), not checked" }
        if g < 0.005 { return "\(name), matched" }
        return month.current ? "\(name), \(money.f(g)) off so far" : "\(name), \(money.f(g)) was off"
    }
}

/// Accounts' row for Match your bank: once a month, and how this month's check stands.
struct MatchBankEntry: View {
    let ledger: Ledger
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            MSItemFace(icon: "🏦", title: "Match your bank", sub: note)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityHint("Type what each bank says and see what’s missing")
        .padding(.bottom, 10)
    }

    private var note: String {
        let L = ledger
        let month = DateKit.monthName(L.calendarYm)
        guard let r = L.household.matchLog?[L.calendarYm] else { return "Once a month · not checked in \(month)" }
        if r.done || r.gap < 0.005 { return "✓ Matched in \(month)" }
        return "\(L.money.f(r.gap)) still off in \(month)"
    }
}
