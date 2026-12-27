import SwiftUI

/// Accounts › Match your bank (board MacMatch, Night, Paper and Small). The numbers are
/// `MatchBank` (Model), as on the iPhone.
/// - Left: one warm coin for the gap (how far off the app is, all accounts together, "missing"
///   when the app has more than the banks, "extra" when the banks have more), sized by it over a
///   dashed ring; it shrinks as each missing entry is logged. Once everything matches, the two
///   coins. Under it a card per current or savings account: its owner, the gap (−450, +190, ✓),
///   the bank's balance typed on a dashed line, and "App says 8,650".
/// - Right: "What's missing?" ("What came in?", "It matches"): up to three likely missing
///   entries as tiles (click to log one, click again to take it back out, with Undo), "Something
///   else" (Log spending on the account furthest off), the last six months, and "Look again
///   later" / "Done until Jan 1", which keeps the month (`matchLog.yyyy-MM`, one field) and goes
///   back. What's typed is kept when you leave, too.
/// Reduce Motion: the coin doesn't bob or change size smoothly; it just shows its size.
/// The reminder on the 1st stays on the phone.
@MainActor
struct MacMatchPage: View {
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let L = store.ledger() {
            MacScreen(glow: .match, minHeight: 600) {
                MacMatchContent(L: L)
            }
        }
    }
}

/// A suggestion logged on this visit, and the entry that logged it (click the tile to undo).
private struct MacMatchLogged: Identifiable {
    let s: MatchSuggestion
    let txId: String
    var id: String { s.id }
}

@MainActor
private struct MacMatchContent: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.macNarrow) private var narrow
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// What's typed for each account (account id → text).
    @State private var typed: [String: String] = [:]
    @State private var loaded = false
    /// Something was typed since the page opened (kept when you leave).
    @State private var dirty = false
    @State private var logged: [MacMatchLogged] = []
    /// The biggest gap seen on this visit: the coin is full size for it and shrinks from there.
    @State private var peak: Double = 0

    private var gap: CGFloat { narrow ? 12 : 16 }

    var body: some View {
        let lines: [MatchLine] = MatchBank.lines(L, bank: bank())
        let spread: Double = MatchBank.spread(lines)
        Group {
            if lines.isEmpty {
                EmptyState(icon: "🏦", title: "No bank accounts yet",
                           text: "Add your current and savings accounts. Once a month you type what each bank says, and Tandem shows what’s missing.",
                           action: (label: "Add an account", run: { router.open(.account(nil, preset: .current)) }))
                    .glassCard(padding: 28, radius: 30)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                MacColumns([.flex(1.1, min: 400), .flex(1, min: 380)], spacing: gap) {
                    VStack(spacing: gap) {
                        ballCard(lines).frame(maxHeight: .infinity).rise(0)
                        accountCards(lines).rise(1)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text(heading(lines))
                            .font(.geist(narrow ? 28 : 32, .semibold)).tracking(em: -0.03, size: 32)
                            .foregroundStyle(Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .padding(.leading, 6)
                            .accessibilityAddTraits(.isHeader)
                        tiles(lines).frame(maxHeight: .infinity).rise(1)
                        history(lines).rise(2)
                        finishButton(lines)
                    }
                }
            }
        }
        .onAppear {
            load()
            peak = max(peak, spread)
        }
        .onChange(of: spread) { _, v in if v > peak { peak = v } }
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

    /// Balances typed earlier today come back (later, the app has moved on: type them again).
    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let r = L.household.matchLog?[L.calendarYm], DateKit.iso(r.at) == L.todayIso else { return }
        var t: [String: String] = [:]
        for (k, v) in r.bank { t[k] = MacMatchContent.fmt(v) }
        typed = t
    }

    /// "8,200" or "8,200.5": a balance as it's typed back into its line.
    static func fmt(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }

    private func binding(_ id: String) -> Binding<String> {
        Binding<String>(get: { typed[id] ?? "" }, set: { (v: String) in
            typed[id] = v
            dirty = true
        })
    }

    private func heading(_ lines: [MatchLine]) -> String {
        if MatchBank.matched(lines) { return "It matches" }
        if !MatchBank.anyTyped(lines) || MatchBank.missing(lines) { return "What’s missing?" }
        return "What came in?"
    }

    private func historyMax() -> Double {
        let saved: [String: MatchRecord] = L.household.matchLog ?? [:]
        return MatchBank.history(saved, ym: L.calendarYm).compactMap { $0.gap }.max() ?? 0
    }

    // MARK: The coin for the gap

    private func ballCard(_ lines: [MatchLine]) -> some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        let spread: Double = MatchBank.spread(lines)
        let typedAny: Bool = MatchBank.anyTyped(lines)
        let done: Bool = MatchBank.matched(lines)
        let missing: Bool = MatchBank.missing(lines)
        let scale: Double = max(peak, historyMax(), MatchBank.ballScale, 1)
        return GeometryReader { g in
            let full: CGFloat = max(120, min(g.size.width, g.size.height) * 0.72)
            let r: CGFloat = typedAny && !done ? CGFloat(max(0.3, min(1, spread / scale).squareRoot())) : 1
            ZStack {
                Circle().stroke(MacEveryTok.edge, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .frame(width: full + 12, height: full + 12)
                if done {
                    VStack(spacing: 14) {
                        MacCoinPairMini(size: min(130, full * 0.42))
                        Text("It matches").font(.geist(28, .semibold)).foregroundStyle(Tok.text)
                    }
                } else if typedAny {
                    MacClock { t in
                        MacMatchBall(spread: spread, missing: missing, money: L.money, diameter: full * r)
                            .offset(y: CGFloat(sin(t * 2 * .pi / 5)) * 4)
                    }
                    .macAnimation(Motion.spring, value: r)
                } else {
                    VStack(spacing: 8) {
                        Text("🏦").font(.system(size: 44))
                        Text("Type what each bank says").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                        Text("Your balances, below").font(.geist(13)).foregroundStyle(MacEveryTok.mute)
                    }
                    .multilineTextAlignment(.center)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .background {
            EllipticalGradient(colors: [Color.dyn(0x5A3232, 0xF5C8B9, night: 0.45, paper: 0.5), Color.clear],
                               center: .center, startRadiusFraction: 0, endRadiusFraction: 0.6)
                .background(MacEveryTok.wash)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Tok.cardBorder, lineWidth: 1))
        .frame(minHeight: 300)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ballVoice(spread: spread, typed: typedAny, done: done, missing: missing))
    }

    private func ballVoice(spread: Double, typed: Bool, done: Bool, missing: Bool) -> String {
        if done { return "It matches: every account agrees with the bank." }
        if !typed { return "Type what each bank says below to see what’s missing." }
        return missing ? "\(L.money.f(spread)) missing from the app" : "\(L.money.f(spread)) more in the bank than the app"
    }

    // MARK: Accounts

    @ViewBuilder
    private func accountCards(_ lines: [MatchLine]) -> some View {
        let cols: Int = lines.count >= 3 && !narrow ? 3 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: cols), spacing: gap) {
            ForEach(lines) { l in MacMatchBankCard(line: l, L: L, text: binding(l.id), narrow: narrow) }
        }
    }

    // MARK: What's missing

    private func tiles(_ lines: [MatchLine]) -> some View {
        let kept: [MacMatchLogged] = logged.filter { x in L.tx.contains { $0.id == x.txId } }
        let fresh: [MatchSuggestion] = MatchBank.suggestions(L, lines: lines, limit: 3)
            .filter { s in !kept.contains { $0.id == s.id } }
        let shown: [MatchSuggestion] = Array(fresh.prefix(max(0, 3 - kept.count)))
        let missing: Bool = MatchBank.missing(lines)
        var all: [AnyView] = kept.map { x in
            AnyView(MacMatchTile(emoji: emoji(x.s), amount: L.money.num(x.s.amount), name: x.s.name, note: "Logged", logged: true,
                                 voice: "\(x.s.name), \(L.money.f(x.s.amount)). Logged",
                                 hint: "Takes it back out, with Undo") { undo(x) })
        }
        all += shown.map { s in
            AnyView(MacMatchTile(emoji: emoji(s), amount: L.money.num(s.amount), name: s.name, note: MatchBank.note(s), logged: false,
                                 voice: "\(s.name), \(L.money.f(s.amount)). \(MatchBank.spokenNote(s))",
                                 hint: "Logs it. Click it again to take it back") { logSuggestion(s) })
        }
        all.append(AnyView(MacMatchTile(emoji: "✍️", amount: "", name: "Something else", note: missing ? "Log it now" : "Log what came in",
                                        logged: false, voice: missing ? "Log something else" : "Log money that came in",
                                        hint: "Opens Log spending") { somethingElse(lines) }))
        let rows: [[AnyView]] = stride(from: 0, to: all.count, by: 2).map { Array(all[$0..<min($0 + 2, all.count)]) }
        return VStack(spacing: gap) {
            ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                HStack(spacing: gap) {
                    ForEach(Array(pair.element.enumerated()), id: \.offset) { cell in cell.element }
                    if pair.element.count == 1 { Color.clear.frame(maxWidth: .infinity) }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func emoji(_ s: MatchSuggestion) -> String {
        if let id = s.billId, let b = L.bills.first(where: { $0.id == id }) {
            if let i = b.icon, !i.trimmingCharacters(in: .whitespaces).isEmpty { return i }
            return Catalog.emoji(b.cat)
        }
        return s.type == .income ? Catalog.emoji("income") : Catalog.emoji(s.cat)
    }

    /// Logs a suggestion: a bill is paid as Bills pays it (its entry and the paid mark), anything
    /// else is logged as it came last time, on its day this month.
    private func logSuggestion(_ s: MatchSuggestion) {
        let txId: String
        if s.kind == .bill, let id = s.billId, let b = L.bills.first(where: { $0.id == id }) {
            txId = MacMatchContent.payBill(b, on: s.date, L, store)
        } else {
            let id = "match-\(UUID().uuidString)"
            let t = Tx(id: id, date: s.date, name: s.name, cat: s.cat, amt: s.amount, who: s.who, type: s.type,
                       acct: s.acct, createdAt: Date())
            store.save(t)
            txId = id
        }
        MacMotion.run(reduce, Motion.quick) {
            logged.append(MacMatchLogged(s: s, txId: txId))
        }
        AccessibilityNotification.Announcement("Logged \(s.name), \(L.money.f(s.amount))").post()
    }

    /// Pays one charge of a bill as Bills and Subscriptions do (a subscription's new price takes
    /// over; a weekly one logs its own entry), and returns the payment entry's id.
    static func payBill(_ b: Bill, on date: String, _ L: Ledger, _ store: HouseholdStore) -> String {
        var nb = b
        if b.sub, let n = b.nextAmt {
            nb.amt = n
            nb.nextAmt = nil
            store.save(nb)
        }
        let weekly: Bool = nb.sub && (nb.cycle ?? "month") == "week"
        if weekly {
            let id: String = "bill-\(nb.id)-\(date)"
            let t = Tx(id: id, date: date, name: nb.name, cat: nb.cat, amt: nb.amt, who: .joint, type: .expense,
                       billId: nb.id, acct: L.mainAccountId ?? "", createdAt: Date())
            store.save(t)
            return id
        }
        store.togglePaid(BillRow(bill: nb, due: date, isPaid: false), account: L.mainAccountId)
        return "bill-\(nb.id)-\(date.prefix(7))"
    }

    /// Takes what a tile logged back out (with the Undo toast).
    private func undo(_ x: MacMatchLogged) {
        if let t = store.tx.first(where: { $0.id == x.txId }) { router.delete(t, store) }
        MacMotion.run(reduce, Motion.quick) {
            logged.removeAll { $0.id == x.id }
        }
        AccessibilityNotification.Announcement("Took \(x.s.name) back out").post()
    }

    /// Log spending on the account that's furthest off (income when the banks have more).
    private func somethingElse(_ lines: [MatchLine]) {
        let worst: MatchLine? = lines.filter { $0.gap != nil }.max { abs($0.gap ?? 0) < abs($1.gap ?? 0) }
        let acct: String? = worst?.id ?? L.mainAccountId
        let income: Bool = (worst?.gap ?? 0) < 0
        router.add(TxPreset(type: income ? .income : .expense, acct: acct))
    }

    // MARK: Last months

    private func history(_ lines: [MatchLine]) -> some View {
        let saved: [String: MatchRecord] = L.household.matchLog ?? [:]
        let live: Double? = MatchBank.anyTyped(lines) ? (MatchBank.matched(lines) ? 0 : MatchBank.spread(lines)) : nil
        let months: [(ym: String, gap: Double?)] = MatchBank.history(saved, ym: L.calendarYm, current: live)
        let scale: Double = max(peak, months.compactMap { $0.gap }.max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Cap("Last months")
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(months, id: \.ym) { m in
                    MacMatchMonthDot(ym: m.ym, gap: m.gap, current: m.ym == L.calendarYm, scale: scale, money: L.money)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }

    // MARK: Keeping the month

    private func finishButton(_ lines: [MatchLine]) -> some View {
        let done: Bool = MatchBank.matched(lines)
        let title: String = done ? "Done until \(MatchBank.shortDay(MatchBank.nextCheck(after: L.todayIso)))" : "Look again later"
        return GlowButton(title, kind: .primary, full: true, height: 50, fontSize: 15) { finish(lines) }
            .accessibilityHint(done ? "Keeps this month as matched and goes back to Accounts"
                                    : "Keeps what you typed for this month and goes back to Accounts")
    }

    private func record(_ lines: [MatchLine]) -> [String: Any]? {
        var typedBank: [String: Double] = [:]
        for l in lines { if let b = l.bank { typedBank[l.id] = b } }
        guard !typedBank.isEmpty else { return nil }
        return ["bank": typedBank, "gap": MatchBank.spread(lines), "done": MatchBank.matched(lines),
                "by": store.me.rawValue, "at": Date()]
    }

    /// One field (`matchLog.2026-12`), so the other device's months aren't touched.
    private func write(_ lines: [MatchLine]) {
        guard let r = record(lines) else { return }
        store.updateHousehold(["matchLog.\(L.calendarYm)": r])
        dirty = false
    }

    private func finish(_ lines: [MatchLine]) {
        write(lines)
        MacMotion.run(reduce, Motion.quick) { router.back() }
    }

    private func saveOnLeave() {
        guard dirty, let now = store.ledger() else { return }
        guard let r = record(MatchBank.lines(now, bank: bank())) else { return }
        store.updateHousehold(["matchLog.\(now.calendarYm)": r])
        dirty = false
    }
}

// MARK: Pieces

/// The warm coin for the gap: the amount and "missing" / "extra".
private struct MacMatchBall: View {
    var spread: Double
    var missing: Bool
    var money: Money
    var diameter: CGFloat

    var body: some View {
        let d: CGFloat = max(60, diameter)
        let ink = Color(hex: 0x3A0C10)
        ZStack {
            Circle().fill(RadialGradient(stops: [.init(color: Color(hex: 0xFFE7DC), location: 0),
                                                 .init(color: Color(hex: 0xF9B8A6), location: 0.5),
                                                 .init(color: Color(hex: 0xEE8C92), location: 1)],
                                         center: UnitPoint(x: 0.38, y: 0.3), startRadius: 0, endRadius: d * 0.7))
            Circle().inset(by: d * 0.035).stroke(Color.white.opacity(0.55), lineWidth: max(1, d / 160))
            VStack(spacing: d * 0.02) {
                Text(money.num(spread)).font(.geist(max(16, d * 0.32), .semibold)).tracking(em: -0.04, size: d * 0.32)
                    .monospacedDigit().foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.5)
                Text(missing ? "missing" : "extra").font(.geist(max(10, d * 0.06), .medium)).foregroundStyle(ink.opacity(0.85))
            }
            .padding(.horizontal, d * 0.12)
        }
        .frame(width: d, height: d)
        .shadow(color: Color(hex: 0xF5A0A4, opacity: 0.45), radius: d * 0.14)
        .accessibilityHidden(true)
    }
}

/// One account: its owner's coin and name, the gap on the right, the bank's balance typed on a
/// dashed line, "App says 8,650". Matched: a lit edge and ✓.
@MainActor
private struct MacMatchBankCard: View {
    var line: MatchLine
    var L: Ledger
    @Binding var text: String
    var narrow: Bool
    @FocusState private var focused: Bool

    var body: some View {
        let a = line.account
        let ok: Bool = line.matches
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                owner(a.who)
                Text(title(a)).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                Text(gapText).font(.geist(15, .semibold)).monospacedDigit()
                    .foregroundStyle(ok ? Tok.cap : Tok.text)
            }
            TextField("", text: $text, prompt: Text("Bank says…").foregroundStyle(Tok.placeholder))
                .textFieldStyle(.plain)
                .font(.geist(narrow ? 30 : 34, .semibold))
                .tracking(em: -0.03, size: 34)
                .monospacedDigit()
                .foregroundStyle(Tok.text)
                .focused($focused)
                .accessibilityLabel("\(ownerName(a)), what the bank says")
                .accessibilityValue(text.isEmpty ? "Not typed" : text)
                .accessibilityHint("App says \(L.money.f(line.app))")
            MacHLine()
                .stroke(focused ? MacEveryTok.ring : MacEveryTok.edge, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .frame(height: 2)
            Text("App says " + L.money.num(line.app)).font(.geist(12)).foregroundStyle(MacEveryTok.mute)
        }
        .padding(.vertical, 14).padding(.horizontal, 18)
        .background { GlassCardBackground(radius: 24) }
        .overlay(shape.strokeBorder(ok ? MacEveryTok.ring.opacity(0.7) : Color.clear, lineWidth: 1.5))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(ownerName(a)). \(gapVoice)")
    }

    /// "−450" (missing), "+190" (extra), "✓", or nothing until typed.
    private var gapText: String {
        guard let g = line.gap else { return "" }
        if abs(g) < 0.005 { return "✓" }
        return (g > 0 ? "−" : "+") + L.money.num(abs(g))
    }

    private var gapVoice: String {
        guard let g = line.gap else { return "Not typed yet" }
        if abs(g) < 0.005 { return "Matches" }
        return g > 0 ? "\(L.money.f(g)) missing" : "\(L.money.f(-g)) extra"
    }

    @ViewBuilder
    private func owner(_ w: Who) -> some View {
        if w == .joint {
            MacCoinPairMini(size: 22)
        } else {
            MacFaceCoin(who: w, size: 26)
        }
    }

    /// The owner's name for their only account, else the account's name.
    private func title(_ a: Account) -> String {
        let same: Int = MatchBank.accounts(L).filter { $0.who == a.who }.count
        if same == 1 && a.who != .joint { return L.name(a.who) }
        return a.name
    }

    /// "Bashar’s Current", "Joint Savings", for VoiceOver.
    private func ownerName(_ a: Account) -> String {
        a.who == .joint ? "Joint \(a.name)" : "\(L.name(a.who))’s \(a.name)"
    }
}

/// A likely missing entry (or "Something else"): its emoji, the amount, the name and why. Click
/// logs it; logged, it's lit with a ✓ and a second click takes it back.
private struct MacMatchTile: View {
    let emoji: String
    let amount: String
    let name: String
    let note: String
    let logged: Bool
    let voice: String
    let hint: String
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(emoji).font(.system(size: 54)).accessibilityHidden(true)
                    Spacer(minLength: 8)
                    Text(amount).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 8)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).font(.geist(15, .semibold)).lineLimit(2)
                        Text(note).font(.geist(12)).opacity(0.75).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if logged {
                        Text("✓").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0xD8F59A))
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color(hex: 0x08110D)))
                            .accessibilityHidden(true)
                    }
                }
            }
            .foregroundStyle(logged ? MacEveryTok.ink : Tok.text)
            .padding(.horizontal, 18).padding(.vertical, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                if logged {
                    shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0xEEFBC8), location: 0),
                                                      .init(color: Color(hex: 0xBDF0DD), location: 0.6),
                                                      .init(color: Color(hex: 0x9ADFF0), location: 1)],
                                              startPoint: UnitPoint(x: 0.33, y: 0), endPoint: UnitPoint(x: 0.67, y: 1)))
                } else {
                    GlassCardBackground(radius: 24)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .macHover(radius: 24, inset: 0)
        .accessibilityLabel(voice)
        .accessibilityHint(hint)
        .accessibilityAddTraits(logged ? .isSelected : [])
    }
}

/// One of the last six months: a lit ✓ when it matched, a warm coin as big as what was off,
/// a dashed ring when it wasn't checked.
private struct MacMatchMonthDot: View {
    let ym: String
    let gap: Double?
    let current: Bool
    let scale: Double
    let money: Money

    var body: some View {
        VStack(spacing: 8) {
            dot
            Text(DateKit.monthName(ym, short: true)).font(.geist(12, current ? .semibold : .regular))
                .foregroundStyle(current ? Tok.text : MacEveryTok.mute).lineLimit(1)
        }
        .frame(height: 76, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
    }

    private var size: CGFloat {
        guard let g = gap, g >= 0.005 else { return 36 }
        return 36 + CGFloat(min(1, g / max(1, scale))) * 20
    }

    @ViewBuilder
    private var dot: some View {
        let s: CGFloat = size
        if let g = gap {
            let ok: Bool = g < 0.005
            let okStops: [Gradient.Stop] = [Gradient.Stop(color: Color(hex: 0xF6FFE2), location: 0),
                                            Gradient.Stop(color: Color(hex: 0xD8F59A), location: 0.45),
                                            Gradient.Stop(color: Color(hex: 0x7FD9EA), location: 1)]
            let warmStops: [Gradient.Stop] = [Gradient.Stop(color: Color(hex: 0xFFE7DC), location: 0),
                                              Gradient.Stop(color: Color(hex: 0xF7A58E), location: 0.5),
                                              Gradient.Stop(color: Color(hex: 0xD9566A), location: 1)]
            ZStack {
                Circle().fill(RadialGradient(stops: ok ? okStops : warmStops,
                                             center: UnitPoint(x: 0.36, y: 0.28), startRadius: 0, endRadius: s * 0.85))
                Text(ok ? "✓" : money.num(g)).font(.geist(12, .semibold))
                    .foregroundStyle(ok ? MacEveryTok.ink : Color(hex: 0x3A0C10))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.horizontal, 3)
            }
            .frame(width: s, height: s)
        } else {
            Circle().stroke(MacEveryTok.edge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .frame(width: 32, height: 32)
                .overlay { Text("–").font(.geist(12)).foregroundStyle(MacEveryTok.mute) }
                .frame(width: 36, height: 36)
        }
    }

    private var voice: String {
        let name = DateKit.monthName(ym)
        guard let g = gap else { return "\(name), not checked" }
        if g < 0.005 { return "\(name), matched" }
        return current ? "\(name), \(money.f(g)) off so far" : "\(name), \(money.f(g)) was off"
    }
}
