import SwiftUI

/// Home on the Mac (board MacHome, Night, Paper and Small). The window's first screen is the
/// board: on the left the two coins in their glowing room with Safe today under them (the big
/// figure, the week's seven little jars, then Week · Month · Spent) and the ways in to Money date
/// and Payday; on the right Spent today (each jar's spending today as a bar), Coming up (bills
/// with hold to pay, and the day's debt payments) and Settle up (hold to settle, click again to
/// undo). Below it, as before: this month with the categories to watch, recent entries, savings
/// pots, insights and accounts; Start here and the partner invite stay on top until they're done.
///
/// Safe today is the iPhone's sum (`SafeToday`, through `MacSafe`): what was left in this week's
/// jar this morning ÷ the days left in the week, less what's been spent from it today, so both
/// devices show the same number.
@MainActor
struct MacHomePage: View {
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let L = store.ledger() {
            let h = L.household
            let left: String = "\(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s") left"
            MacScreen(title: "Hi, " + h.nameA + " & " + h.nameB, cap: SafeToday.dayTitle(L.todayIso) + " · " + left,
                      minHeight: 580, fill: false) {
                MacHomeContent(L: L)
            }
        }
    }
}

@MainActor
private struct MacHomeContent: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.macScreenSize) private var size
    @Environment(\.macNarrow) private var narrow
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage(MacSafe.carryKey) private var carryRaw = WeekCarry.spread.rawValue
    /// Bills paid from Coming up stay on it (as Paid, click to undo) until you leave the page.
    @State private var justPaid: Set<String> = []
    @State private var copied = false

    /// The board's gaps: 16 between the columns (12 small), 14 between the cards on the right.
    private var colGap: CGFloat { narrow ? 12 : 16 }
    /// A short window: fewer rows on the right so nothing is cut off.
    private var short: Bool { size.height > 0 && size.height < 700 }

    // The right column's cards, roughly, so Coming up and Accounts show as many rows as fit
    // without pushing the first screen past the window (5 at most, 2 at least).
    private var spentRows: Int { short ? 3 : 4 }
    private var spentH: CGFloat { 32 + 30 + 66 + CGFloat(spentRows) * 46 + 24 }
    private let settleH: CGFloat = 140
    private let upChrome: CGFloat = 68
    private let upRowH: CGFloat = 50
    private let moreH: CGFloat = 30
    private var rightH: CGFloat { max(560, size.height) - 28 }

    private var upRoom: Int {
        let below: CGFloat = L.settleUp.split ? settleH : 32 + 44 + 2 * 54
        let rows = Int((rightH - spentH - below - upChrome - moreH) / upRowH)
        return max(2, min(5, rows))
    }

    /// There's room under Coming up's rows for "N more · All bills".
    private var moreFits: Bool {
        let below: CGFloat = L.settleUp.split ? settleH : 32 + 44 + 2 * 54
        return rightH - spentH - below - upChrome - CGFloat(upRoom) * upRowH >= moreH
    }

    /// Accounts in Settle up's place (when you don't split costs): as many as fit, up to 5.
    private var accountRoom: Int {
        let rows = Int((rightH - spentH - upChrome - moreH - CGFloat(upRoom) * upRowH - 32 - 44) / 54)
        return max(2, min(5, rows))
    }

    var body: some View {
        let safe: SafeToday? = MacSafe.compute(L, carryRaw: carryRaw)
        ScrollViewReader { proxy in
        VStack(alignment: .leading, spacing: MacScreenMetrics.gap) {
            if !L.setupDone || store.awaitingPartner {
                HStack(alignment: .top, spacing: 20) {
                    if !L.setupDone { startHere.frame(maxWidth: .infinity).rise(0) }
                    if store.awaitingPartner { invite.frame(maxWidth: L.setupDone ? CGFloat.infinity : 360).rise(0) }
                }
            }
            MacColumns([.flex(1.3, min: 420), .flex(1, min: 330)], spacing: colGap) {
                VStack(spacing: 14) {
                    hero(safe).frame(maxHeight: .infinity).rise(0)
                    HStack(spacing: colGap) {
                        MacSubCard(.moneyDate, note: dateNote)
                        MacSubCard(.payday, note: paydayNote)
                    }
                    .rise(1)
                }
                VStack(spacing: 14) {
                    spentToday { MacMotion.run(reduce, Motion.spring) { proxy.scrollTo(MacHomeContent.todayId, anchor: .top) } }
                        .rise(1)
                    comingUp.rise(2)
                    if L.settleUp.split {
                        settle.frame(maxHeight: .infinity).rise(3)
                    } else {
                        accounts(rows: accountRoom).frame(maxHeight: .infinity, alignment: .top).rise(3)
                    }
                }
            }
            .frame(height: max(560, size.height))
            MacColumns([.flex(1.3, min: 420), .flex(1, min: 330)], spacing: colGap) {
                VStack(spacing: MacScreenMetrics.gap) {
                    thisMonth.rise(4)
                    recent.rise(5)
                    pots.rise(6)
                }
                VStack(spacing: MacScreenMetrics.gap) {
                    todayEntries.id(MacHomeContent.todayId).rise(4)
                    if L.household.coachTips ?? true, !L.coachTips.isEmpty { tips.rise(5) }
                    if L.settleUp.split { accounts(rows: 5).rise(6) }
                }
            }
        }
        }
    }

    /// Where "N entries today" scrolls to.
    static let todayId = "home-today"

    // MARK: The coins and Safe today

    private func hero(_ safe: SafeToday?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        return GeometryReader { g in
            let w: CGFloat = g.size.width
            let hh: CGFloat = g.size.height
            let bottom: CGFloat = narrow ? 200 : 216
            let scene: CGFloat = max(120, hh - bottom)
            let coin: CGFloat = max(84, min(152, scene * 0.42, w * 0.25))
            let pedY: CGFloat = scene * 0.74
            ZStack(alignment: .topLeading) {
                MacCoinRoom(tint: .green, pedestal: pedY / max(1, hh), pedestalWidth: coin * 2.9)
                coins(coin)
                    .position(x: w / 2, y: pedY - coin * 0.42)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    safeBlock(safe)
                }
                .frame(width: w, height: hh)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Tok.cardBorder, lineWidth: 1))
        .frame(minHeight: 380)
    }

    /// The two coins; every 8 s they lean in to each other (Reduce Motion: still).
    private func coins(_ size: CGFloat) -> some View {
        MacClock { t in
            let lean: CGFloat = MacHomeContent.lean(t)
            HStack(spacing: -size * 0.18) {
                MacFaceCoin(who: .a, size: size)
                    .rotationEffect(.degrees(Double(lean) * 6))
                    .offset(x: lean * 10)
                MacFaceCoin(who: .b, size: size)
                    .rotationEffect(.degrees(Double(lean) * -6))
                    .offset(x: lean * -10)
            }
        }
        .accessibilityHidden(true)
    }

    /// The board's sway (`@keyframes w1 { 40%, 54% { translateX(12px) rotate(6deg) } }`, 8 s).
    static func lean(_ t: TimeInterval) -> CGFloat {
        guard t > 0 else { return 0 }
        let p: Double = t.truncatingRemainder(dividingBy: 8) / 8
        func ease(_ x: Double) -> Double { let c = max(0, min(1, x)); return c * c * (3 - 2 * c) }
        if p < 0.4 { return CGFloat(ease(p / 0.4)) }
        if p < 0.54 { return 1 }
        return CGFloat(1 - ease((p - 0.54) / 0.46))
    }

    @ViewBuilder
    private func safeBlock(_ safe: SafeToday?) -> some View {
        if let safe {
            let fig: CGFloat = narrow ? 84 : 96
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: narrow ? 20 : 30) {
                    VStack(alignment: .leading, spacing: 8) {
                        Cap(MacSafe.caption(safe)).lineLimit(1).fixedSize()
                        Text(MacSafe.figure(safe, L.money))
                            .font(.geist(fig, .semibold))
                            .tracking(em: -0.055, size: fig)
                            .monospacedDigit()
                            .foregroundStyle(safe.state == .left ? Tok.text : (safe.state == .used ? MacEveryTok.mute : Tok.hot))
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .lineBox(0.94, size: fig)
                            .contentTransition(.numericText())
                    }
                    .layoutPriority(1)
                    MacWeekJars(days: safe.days, over: safe.state == .over, height: 44, gap: narrow ? 5 : 8)
                        .frame(maxWidth: 380)
                }
                .padding(.horizontal, narrow ? 22 : 26)
                stats(safe)
                    .padding(.top, narrow ? 14 : 20)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(MacSafe.voice(safe, L.money))
        } else {
            noBudget
                .padding(.horizontal, 26).padding(.bottom, 26)
        }
    }

    private func stats(_ safe: SafeToday) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if safe.weekly { stat("🫙", "Week", L.money.num(safe.left)) }
            stat("🗓️", "Month", L.money.num(safe.monthLeft))
            stat("💸", "Spent", L.money.num(safe.monthSpent))
        }
        .padding(.horizontal, narrow ? 20 : 26)
        .padding(.top, narrow ? 12 : 15).padding(.bottom, narrow ? 14 : 18)
        .overlay(alignment: .top) { Rectangle().fill(MacEveryTok.line).frame(height: 1) }
    }

    private func stat(_ icon: String, _ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(icon).font(.system(size: 12))
                Text(label).font(.geist(12, .medium)).foregroundStyle(MacEveryTok.mute)
            }
            Text(value).font(.geist(20, .semibold)).tracking(em: -0.02, size: 20).monospacedDigit()
                .foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.7)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Nothing budgeted yet (or a fresh household): where Safe today will come from.
    private var noBudget: some View {
        let fresh: Bool = L.tx.isEmpty && L.accounts.isEmpty
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Safe today")
            Text("Set this month’s budget to see it").font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
            Text(fresh ? "A clean slate. Add your accounts and pay, and this becomes your safe-to-spend number."
                       : "Tandem works out what’s safe to spend each day once your jars have limits.")
                .font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            GlowButton("Set your budget", kind: .primary, compact: true) { router.go(.budget) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Ways in

    /// "Tonight, 8:00 PM", "Saturday, 8:00 PM", "All seen", "You’ve seen it".
    private var dateNote: String {
        let h = L.household
        let minute: Int = MoneyDate.minute(h)
        let time: String = MoneyDate.timeLabel(minute)
        let wd: Int = MoneyDate.weekday(h)
        let last: String = MoneyDate.latest(onOrBefore: L.todayIso, weekday: wd)
        let mine: Bool = MoneyDate.seen(h, date: last, who: store.me)
        let partner: Who = store.me == .a ? .b : .a
        let theirs: Bool = MoneyDate.seen(h, date: last, who: partner) || !store.partnerJoined
        if MoneyDate.isDay(L.todayIso, h) {
            if mine && theirs { return "All seen" }
            if mine { return "You’ve seen it" }
            return (minute >= 17 * 60 ? "Tonight, " : "Today, ") + time
        }
        return MoneyDate.dayName(wd) + ", " + time
    }

    /// "Today", "Tomorrow", "in 13 days", or the way to set it up.
    private var paydayNote: String {
        let h = L.household
        guard Payday.hasPay(h) else { return "Set your pay" }
        guard let next = Payday.upcoming(today: L.todayIso, h, count: 1).first else { return "" }
        let n: Int = L.daysUntil(next)
        let when: String = n <= 0 ? "today" : (n == 1 ? "tomorrow" : "in \(n) days")
        // What comes in that day, as Coming up showed it before ("+12,500 in 13 days").
        let pay: Double = L.forecast().events.filter { $0.amt > 0 && DateKit.iso($0.date) == next }.reduce(0) { $0 + $1.amt }
        if pay > 0 { return "+" + L.money.num(pay) + " " + when }
        return when.prefix(1).uppercased() + when.dropFirst()
    }

    // MARK: Spent today

    private func spentToday(showEntries: @escaping () -> Void) -> some View {
        let today: [Tx] = L.tx.filter { $0.date == L.todayIso && $0.type == .expense }
        let total: Double = today.reduce(0) { $0 + $1.amt }
        var byCat: [String: Double] = [:]
        for t in today { byCat[t.cat, default: 0] += t.amt }
        let rows: [(cat: String, amt: Double)] = byCat.map { (cat: $0.key, amt: $0.value) }
            .sorted { $0.amt == $1.amt ? $0.cat < $1.cat : $0.amt > $1.amt }
        let shown: [(cat: String, amt: Double)] = Array(rows.prefix(spentRows))
        let top: Double = max(shown.first?.amt ?? 0, 0.01)
        return VStack(alignment: .leading, spacing: 0) {
            cardHeader("Spent today", button: "All entries", hint: "Opens Activity") {
                MacActivityState.shared.month = nil
                router.go(.activity)
            }
            Text(L.money.num(total))
                .font(.geist(narrow ? 40 : 46, .semibold)).tracking(em: -0.04, size: 46).monospacedDigit()
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .lineBox(1, size: narrow ? 40 : 46)
                .padding(.top, 12).padding(.bottom, 8)
                .contentTransition(.numericText())
                .accessibilityLabel("Spent today, \(L.money.f(total))")
            if shown.isEmpty {
                Text("Nothing logged yet today.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.bottom, 4)
            }
            ForEach(shown, id: \.cat) { r in
                HStack(spacing: 12) {
                    Text(Catalog.emoji(r.cat)).font(.system(size: 19))
                        .frame(width: 38, height: 38)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tok.pastel(r.cat)))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L.categoryName(r.cat)).font(.geist(13, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                        GeometryReader { g in
                            Capsule().fill(MacEveryTok.limeCyan)
                                .frame(width: max(10, g.size.width * CGFloat(r.amt / top)), height: 10)
                        }
                        .frame(height: 10)
                    }
                    Text(L.money.num(r.amt)).font(.geist(14, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                        .frame(minWidth: 44, alignment: .trailing)
                }
                .frame(minHeight: 46)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(L.categoryName(r.cat)), \(L.money.f(r.amt)) today")
            }
            if !today.isEmpty {
                Button(action: showEntries) {
                    HStack(spacing: 4) {
                        Text("\(today.count) \(today.count == 1 ? "entry" : "entries") today"
                             + (rows.count > shown.count ? " · \(rows.count - shown.count) more jars" : ""))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .font(.geist(12, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 24).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.top, 2)
                .accessibilityHint("Shows today’s entries, to edit or delete them")
            }
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }

    /// A card's title (16 semibold) and a small glass button on the right.
    private func cardHeader(_ title: String, button: String, hint: String, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title).font(.geist(16, .semibold)).tracking(em: -0.01, size: 16).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            GlowButton(button, compact: true, height: 30, fontSize: 13, hPad: 13, action: action)
                .fixedSize()
                .accessibilityHint(hint)
        }
    }

    /// Today's entries (click to edit, the bin or right-click to delete with Undo), under the
    /// first screen; "N entries today" scrolls here.
    private var todayEntries: some View {
        let today: [Tx] = L.tx.filter { $0.date == L.todayIso && $0.type == .expense }
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Today · \(today.count) \(today.count == 1 ? "entry" : "entries")",
                       action: (label: "See all entries", run: {
                           MacActivityState.shared.month = nil
                           router.go(.activity)
                       }))
            if today.isEmpty {
                Text("Nothing logged yet today.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
            }
            ForEach(Array(today.enumerated()), id: \.element.id) { pair in
                TandemEntryRow(tx: pair.element, ledger: L, first: pair.offset == 0, showWho: false)
            }
        }
        .glassCard()
    }

    // MARK: Coming up

    /// One line under Coming up: a bill (hold to pay), or the debt payments due on a day.
    private struct UpRow: Identifiable {
        let id: String
        let date: String
        let bill: BillRow?
        /// Pay coming in (shown as "+amount").
        var income = false
        let name: String
        let icon: String
        let amount: Double
    }

    private var upRows: [UpRow] {
        let today: String = L.todayIso
        let end: String = Period.addDays(today, 14)
        var out: [UpRow] = L.billRows.filter { !$0.isPaid || justPaid.contains($0.id) }.map { (b: BillRow) -> UpRow in
            UpRow(id: "bill-" + b.id, date: b.due, bill: b, name: b.bill.name, icon: MoneyDate.billIcon(b.bill), amount: b.planned)
        }
        // Debt payments no bill shows (loans without one, card minimums), one line a day.
        var byDate: [String: Double] = [:]
        for d in L.loans where L.loanBill(d) == nil {
            let st = L.loanState(d)
            guard st.balance > 0.005, let n = st.nextDue, n >= today, n <= end else { continue }
            byDate[n, default: 0] += st.installment
        }
        for a in L.cards {
            let cs = L.cardState(a)
            guard cs.owedOnCard > 0.005, cs.minDue > 0, let n = cs.nextDue, n >= today, n <= end else { continue }
            let ym: String = String(n.prefix(7))
            if L.tx.contains(where: { $0.type == .transfer && $0.to == a.id && $0.month == ym }) { continue }
            byDate[n, default: 0] += cs.minDue
        }
        for (date, amt) in byDate where amt > 0 {
            out.append(UpRow(id: "debts-" + date, date: date, bill: nil, name: "Debt payments", icon: "💳", amount: amt))
        }
        // The next pay coming in (two at most), as Home showed it before.
        for e in L.forecast().events.filter({ $0.amt > 0 }).prefix(2) {
            let iso: String = DateKit.iso(e.date)
            guard iso <= end else { continue }
            out.append(UpRow(id: "pay-\(iso)-\(e.name)", date: iso, bill: nil, income: true, name: e.name,
                             icon: Catalog.emoji("income"), amount: e.amt))
        }
        return out.sorted { $0.date == $1.date ? $0.amount > $1.amount : $0.date < $1.date }
    }

    private var comingUp: some View {
        let all: [UpRow] = upRows
        let room: Int = upRoom
        let rows: [UpRow] = Array(all.prefix(room))
        return VStack(alignment: .leading, spacing: 0) {
            cardHeader("Coming up", button: "Plan ahead", hint: "Opens Plan ahead") { router.go(.plan) }
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { pair in
                    upRow(pair.element, first: pair.offset == 0)
                }
                if rows.isEmpty {
                    Text(L.bills.isEmpty ? "No bills yet. Add rent, phone and subscriptions once." : "Every bill for this month is paid.")
                        .font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if L.bills.isEmpty {
                        GlowButton("Add a bill", icon: "plus", compact: true) { router.open(.item(.bill, who: nil, id: nil)) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if all.count > rows.count && moreFits {
                    Button { router.go(.bills) } label: {
                        Text("\(all.count - rows.count) more · All bills").font(.geist(12, .medium)).foregroundStyle(Tok.cap)
                            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Opens Bills")
                }
            }
            .padding(.top, 6)
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }

    private func upRow(_ r: UpRow, first: Bool) -> some View {
        let late: Bool = r.bill.map { !$0.isPaid && L.isLate($0.bill, due: $0.due) } ?? false
        let paid: Bool = r.bill?.isPaid ?? false
        let when: String = paid ? "Paid" : (late ? "Late since " + MoneyDate.monthDay(r.date) : whenText(r.date))
        return HStack(spacing: 12) {
            Button {
                if let b = r.bill { router.open(.item(.bill, who: nil, id: b.bill.id)) }
                else if r.income { router.open(.payday) }
                else { router.go(.debts) }
            } label: {
                HStack(spacing: 12) {
                    Text(r.icon).font(.system(size: 19))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(late ? Color(hex: 0xFFD0D3) : Tok.pastel(r.bill?.bill.cat ?? (r.income ? "income" : "debt"))))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.geist(14, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                        Text(when).font(.geist(12)).foregroundStyle(late ? Tok.hot : MacEveryTok.mute).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text((r.income ? "+" : "") + L.money.num(r.amount)).font(.geist(14, .semibold)).monospacedDigit()
                        .foregroundStyle(r.income ? Tok.cap : Tok.text)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .macHover(radius: 12, inset: 6)
            .help(r.bill != nil ? "Edit " + r.name : (r.income ? "Open Payday" : "Open Debts"))
            .accessibilityLabel(r.income ? "\(r.name) coming in, \(when), \(L.money.f(r.amount))" : "\(r.name), \(when), \(L.money.f(r.amount))")
            .accessibilityHint(r.bill != nil ? "Opens the bill" : (r.income ? "Opens Payday" : "Opens Debts"))
            if let b = r.bill {
                HoldButton("Pay", doneTitle: "Paid", done: b.isPaid, compact: true, pulse: late,
                           voiceLabel: "Pay " + b.bill.name, height: 34, fontSize: 13, hPad: 12,
                           onConfirm: {
                               justPaid.insert(b.id)
                               store.togglePaid(b, account: L.mainAccountId)
                           },
                           onUndo: { store.togglePaid(b, account: L.mainAccountId) })
                    .fixedSize()
            }
        }
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Rectangle().fill(MacEveryTok.line).frame(height: 1) } }
    }

    /// "Today", "Tomorrow", "in 3 days".
    private func whenText(_ iso: String) -> String {
        let n: Int = L.daysUntil(iso)
        if n <= 0 { return "Today" }
        if n == 1 { return "Tomorrow" }
        return "in \(n) days"
    }

    // MARK: Settle up

    private var settle: some View {
        let s = L.settleUp
        let recent: SettleRecord? = router.settleUndo.flatMap { $0.ym == L.ym ? $0 : nil }
        let A: String = L.household.nameA, B: String = L.household.nameB
        let who: String = s.square ? "You’re all square" : (s.owe > 0 ? "\(B) owes \(A)" : "\(A) owes \(B)")
        let amount: String = L.money.num(abs(s.owe).rounded())
        var undo: (() -> Void)? = nil
        if let r = recent { undo = { store.undoSettle(r); router.settleUndo = nil } }
        return VStack(alignment: .leading, spacing: short ? 10 : 14) {
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                MacCoinPairMini(size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(who).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
                        .accessibilityLabel(s.square ? "You’re all square this month" : "\(who) \(L.money.f(abs(s.owe).rounded())). \(s.sub)")
                    HStack(spacing: 4) {
                        Text(s.square ? "Nothing to move" : (narrow ? "shared costs" : "shared costs this month"))
                            .font(.geist(12)).foregroundStyle(MacEveryTok.mute).lineLimit(1).minimumScaleFactor(0.8)
                            .accessibilityHidden(true)
                        Text("·").font(.geist(12)).foregroundStyle(MacEveryTok.mute).accessibilityHidden(true)
                        splitLink(s)
                    }
                }
                Spacer(minLength: 8)
                if !s.square {
                    Text(amount).font(.geist(32, .semibold)).tracking(em: -0.03, size: 32).monospacedDigit()
                        .foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                        .accessibilityHidden(true)
                }
            }
            .help(s.sub)
            if store.offline {
                Text("Settle up waits for a connection, so you both see the same total before any money moves.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            } else if !s.square || recent != nil {
                HoldButton("Hold to settle", doneTitle: "Settled · click to undo", done: s.square, full: true, pulse: !s.square,
                           voiceLabel: "Settle " + L.money.f(abs(s.owe).rounded()) + ", " + who,
                           height: short ? 44 : 48, fontSize: 15,
                           onConfirm: { router.settle(s, ym: L.ym, store) },
                           onUndo: undo)
            }
            Spacer(minLength: 0)
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }

    /// "Split 50 / 50": opens settle-up in Us two.
    private func splitLink(_ s: SettleUp) -> some View {
        Button { router.go(.us) } label: {
            Text("Split " + s.rule).font(.geist(12, .medium)).foregroundStyle(MacEveryTok.mute)
                .lineLimit(1).fixedSize()
                .frame(minHeight: 20).contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .help("Open settle-up in Us two")
        .accessibilityLabel("Split " + s.rule + ". Open settle-up")
    }

    // MARK: This month

    private var thisMonth: some View {
        let used: Double = L.totalAvail > 0 ? L.totalSpent / L.totalAvail : 0
        return VStack(alignment: .leading, spacing: 16) {
            CardHeader(title: "This month · " + L.periodName, action: (label: "Reports", run: { router.go(.reports) }))
            if L.totalAvail > 0 {
                monthFigures
                spentBar
            }
            HStack(alignment: .center, spacing: 26) {
                ring(used)
                VStack(alignment: .leading, spacing: 0) {
                    ListRow(title: "Income", first: true, trailing: { AmountText(text: L.money.f(L.income), color: Tok.cap) })
                    ListRow(title: "Spent", trailing: { AmountText(text: L.money.f(L.totalSpent)) })
                    ListRow(title: "Moved to pots", trailing: { AmountText(text: L.money.f(L.movedIntoPotsThisMonth)) })
                    ListRow(title: "Bills still due", trailing: { AmountText(text: L.money.f(L.unpaidTotal)) })
                }
            }
            watch
        }
        .glassCard()
    }

    /// The month's own figures, as Home had them: what's safe to spend for the rest of the month
    /// (after every bill), what's spent, and the biggest categories.
    private var monthFigures: some View {
        let biggest: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(3))
        let safe: Double = L.safeToSpend
        return HStack(alignment: .top, spacing: 30) {
            VStack(alignment: .leading, spacing: 4) {
                Cap("Safe to spend this month")
                BigAmount(currency: L.money.currency, value: L.money.num(safe), size: 30, color: safe < 0 ? Tok.hot : Tok.text)
            }
            VStack(alignment: .leading, spacing: 4) {
                Cap("Spent")
                BigAmount(currency: L.money.currency, value: L.money.num(L.totalSpent), size: 24)
            }
            if !biggest.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Cap("Biggest")
                    HStack(spacing: 4) {
                        ForEach(biggest) { r in Text(Catalog.emoji(r.id)).font(.system(size: 20)).help(r.name) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Biggest: " + biggest.map(\.name).joined(separator: ", "))
                }
            }
        }
    }

    /// Spent so far, then the bills still due, against what can be spent this month; the line
    /// is today.
    private var spentBar: some View {
        let avail = max(1, L.totalAvail)
        let spent = min(1, L.totalSpent / avail)
        let bills = max(0, min(L.unpaidTotal, L.totalAvail - L.totalSpent)) / avail
        let pace = Double(L.dayIndex) / Double(max(1, L.periodDays))
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Tok.line)
                    Capsule().fill(Tok.accentGradient).opacity(0.35)
                        .frame(width: g.size.width * CGFloat(min(1, spent + bills)))
                    GrowFill(ratio: spent, style: L.totalSpent > L.totalAvail ? Tok.hotGradient : Tok.accentGradient)
                    Capsule().fill(Tok.text).frame(width: 2, height: 14)
                        .offset(x: g.size.width * CGFloat(pace) - 1)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            HStack(spacing: 14) {
                Text("Spent " + L.money.f(L.totalSpent) + " of " + L.money.f(L.totalAvail))
                Text("Bills still due " + L.money.f(L.unpaidTotal)).foregroundStyle(Tok.sub)
                Text("The line is today").foregroundStyle(Tok.sub)
            }
            .font(.geist(12))
            .lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func ring(_ used: Double) -> some View {
        ZStack {
            Circle().stroke(Tok.line, lineWidth: 14)
            Circle().trim(from: 0, to: CGFloat(min(1, max(0, used))))
                .stroke(used > 1 ? AnyShapeStyle(Tok.hotGradient) : AnyShapeStyle(Tok.accentGradient),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Tok.glow.opacity(0.4), radius: 10)
            VStack(spacing: 2) {
                Text(verbatim: "\(Int((used * 100).rounded()))%").font(.geist(30, .semibold)).tracking(em: -0.03, size: 30)
                Text("of budget used").font(.geist(11)).foregroundStyle(Tok.sub)
            }
        }
        .frame(width: 150, height: 150)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((used * 100).rounded())) percent of the budget used")
    }

    @ViewBuilder
    private var watch: some View {
        let rows = L.watchRows
        VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Categories to watch", action: (label: "Budget", run: { router.go(.budget) }))
            if rows.isEmpty {
                Text("Set category limits in Budget and the busiest ones show here.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible(), spacing: 20)], alignment: .leading, spacing: 12) {
                ForEach(rows) { r in watchRow(r) }
            }
        }
    }

    private func watchRow(_ r: BudgetRow) -> some View {
        let over = r.left < 0
        let detail: String = L.money.f(r.spent) + " of " + L.money.f(r.avail) + " · " + (over ? L.money.f(-r.left) + " over" : L.money.f(r.left) + " left")
        return Button { router.open(.budget(r.id)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(r.name).font(.geist(14)).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(verbatim: "\(Int((r.ratio * 100).rounded()))%").font(.geist(15, .medium)).foregroundStyle(over ? Tok.hot : Tok.text)
                }
                GlowBar(ratio: min(1, r.ratio), hot: r.ratio > 0.9)
                Text(detail).font(.geist(11)).foregroundStyle(over ? Tok.hot : Tok.sub).lineLimit(1)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macHover(radius: 12, inset: 8)
        .accessibilityLabel(r.name + ", " + detail)
    }

    // MARK: Coach tips

    private var tips: some View {
        VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Insights")
            ForEach(Array(L.coachTips.enumerated()), id: \.offset) { pair in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(String(format: "%02d", pair.offset + 1)).font(.geist(12, .medium)).foregroundStyle(Tok.cap)
                    Text(pair.element).font(.geist(14)).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 8)
                .overlay(alignment: .top) { if pair.offset > 0 { Hairline() } }
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard()
    }

    // MARK: Start here and invite

    private var startHere: some View {
        let subs = ["Current, cash, card, savings", "So the budget has something to divide", "Pick any category in Budget", "Or add your regular bills"]
        let steps = L.setupSteps
        let done = steps.filter { $0.done }.count
        return VStack(alignment: .leading, spacing: 8) {
            CardHeader(title: "Start here · \(done) of \(steps.count)")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                ForEach(Array(steps.enumerated()), id: \.offset) { pair in
                    stepButton(index: pair.offset, title: pair.element.title, sub: pair.offset < subs.count ? subs[pair.offset] : "", done: pair.element.done)
                }
            }
        }
        .glassCard()
    }

    private func stepButton(index: Int, title: String, sub: String, done: Bool) -> some View {
        Button { runStep(index) } label: {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    let s = RoundedRectangle(cornerRadius: 9, style: .continuous)
                    if done {
                        s.fill(Tok.litGradient)
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.onLit)
                    } else {
                        s.strokeBorder(Tok.stroke, lineWidth: 1.5)
                        Text("\(index + 1)").font(.geist(12, .semibold)).foregroundStyle(Tok.text)
                    }
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.geist(14, .semibold)).foregroundStyle(Tok.text).strikethrough(done, color: Tok.sub)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Tok.glassGradient)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Tok.stroke, lineWidth: 1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(title + (done ? ", done" : ""))
    }

    private func runStep(_ i: Int) {
        switch i {
        case 0:
            router.go(.accounts)
            router.open(.account(nil, preset: nil))
        case 1:
            router.open(.item(.income, who: store.me, id: nil))
        case 2:
            router.go(.budget)
        default:
            router.add()
        }
    }

    private var invite: some View {
        let partner = store.me == .a ? L.household.nameB : L.household.nameA
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Waiting for " + partner)
            Text("Invite code " + store.householdId).font(.geist(20, .semibold)).textSelection(.enabled)
            Text("Until \(partner) joins, what you add is yours alone. They install Tandem or Twofold, create an account and choose “Join with a code”.")
                .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            GlowButton(copied ? "Copied" : "Copy the code", icon: copied ? "checkmark" : "doc.on.doc", kind: .primary, compact: true) {
                MacPasteboard.copy(store.householdId)
                copied = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.6))
                    copied = false
                }
            }
        }
        .glassCard()
    }

    // MARK: Lists

    private var recent: some View {
        let list: [Tx] = Array(L.monthTx.prefix(6))
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Recent entries", action: (label: "See all entries", run: {
                MacActivityState.shared.month = nil
                router.go(.activity)
            }))
            ForEach(Array(list.enumerated()), id: \.element.id) { pair in
                TandemEntryRow(tx: pair.element, ledger: L, first: pair.offset == 0)
            }
            if list.isEmpty {
                EmptyState(icon: "🧾", title: "No entries yet this month",
                           text: "Log what you spend, or import a bank statement to fill the month in one go.",
                           action: (label: "Import a statement", run: { router.open(.importStatement(acct: nil)) }))
            }
        }
        .glassCard()
    }

    private var pots: some View {
        let list: [Goal] = Array(L.goals.prefix(3))
        return VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: "Savings pots", action: (label: "Savings", run: { router.go(.savings) }))
            ForEach(list) { g in potRow(g) }
            if list.isEmpty {
                Text("Make a pot for each thing you save for, like an emergency fund or a trip.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                GlowButton("Make a pot", icon: "plus", compact: true) { router.open(.pot(nil)) }
            }
        }
        .glassCard()
    }

    private func potRow(_ g: Goal) -> some View {
        let saved = L.saved(g)
        let ratio: Double = g.target > 0 ? saved / g.target : 0
        let rem = max(0, g.target - saved)
        let n: Int = g.monthly > 0 ? Int((rem / g.monthly).rounded(.up)) : 0
        let eta: String = rem <= 0 ? "reached" : n > 0 ? "there by " + DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true) : "no monthly amount yet"
        return Button { router.open(.pot(g)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(g.name).font(.geist(15))
                    Spacer(minLength: 8)
                    Text(verbatim: "\(Int((ratio * 100).rounded()))%").font(.geist(15, .medium))
                }
                GlowBar(ratio: min(1, ratio))
                Text(L.money.f(saved) + " of " + L.money.f(g.target) + " · " + eta).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macHover(radius: 12, inset: 8)
    }

    private func accounts(rows: Int) -> some View {
        let list: [Account] = Array(L.accounts.filter { $0.type != .invest }.prefix(rows))
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Accounts", action: (label: "All accounts", run: { router.go(.accounts) }))
            ForEach(Array(list.enumerated()), id: \.element.id) { pair in
                let a = pair.element
                let bal = L.balance(a)
                Button {
                    router.go(.activity)
                    router.activityAccount = a.id
                } label: {
                    ListRow(title: a.name, sub: a.type.label, first: pair.offset == 0, trailing: {
                        AmountText(text: L.money.f(bal), color: bal < 0 ? Tok.hot : Tok.text)
                    })
                }
                .buttonStyle(.press)
                .macHover()
                .help("Show its entries")
            }
            if list.isEmpty {
                Text("No accounts yet.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
                GlowButton("Add an account", icon: "plus", compact: true) { router.open(.account(nil, preset: nil)) }
            }
        }
        .glassCard()
    }
}
