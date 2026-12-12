import SwiftUI
import UIKit

/// Today (Duo5Home): the twin coins with Safe to spend / Spent / Biggest under them, Log
/// spending, what was spent today, the bills coming up (hold to pay), settle up (hold to
/// settle), this month, coach tips, and the Start here / invite cards until they're done.
/// Open Duo: coins and numbers on the left half, the cards on the right.
@MainActor
struct TodayView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    /// Bills paid from this screen, kept in the list (as "Paid", tap to undo) until you leave.
    @State private var justPaid: Set<String> = []
    /// The settle-up recorded from this screen (tap the done button to undo).
    @State private var settled: SettleRecord?

    var body: some View {
        if let L = store.ledger() { page(L) }
    }

    private var other: Who { store.me == .a ? .b : .a }

    @ViewBuilder private func page(_ L: Ledger) -> some View {
        if halfPane {
            // Open Duo: the coins, numbers and Log spending are in the still scene on the
            // left half (OverviewScene); this half is just the cards, scrolling on their own.
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    setupCards(L)
                    cards(L)
                }
                .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .pageBackground()
            .foregroundStyle(Tok.text)
            .toolbar(.hidden, for: .navigationBar)
        } else {
            let sync: String = store.syncing ? " · syncing" : ""
            let cap: String = "\(L.monthName) · \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s") left" + sync
            Page(title: "Twofold", cap: cap, route: nil) {
                headerTrailing(L)
            } content: {
                setupCards(L)
                hero(L)
                cards(L)
            }
        }
    }

    // MARK: Header

    /// Streak (days in a row with something logged) and the two of you (opens Us two).
    private func headerTrailing(_ L: Ledger) -> some View {
        let n = TodayMath.streak(L)
        return HStack(spacing: 12) {
            if n > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(Tok.hotGradient)
                    Text("\(n)").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Logged \(n) day\(n == 1 ? "" : "s") in a row")
            }
            Button { router.open(.us) } label: {
                TodayAvatars(nameA: L.name(store.me), nameB: L.name(other), whoA: store.me, whoB: other, size: 32)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("Us two, \(L.name(store.me)) and \(L.name(other))")
        }
    }

    // MARK: Coins, numbers, Log spending

    @ViewBuilder private func hero(_ L: Ledger) -> some View {
        CoinPair(width: 250)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .accessibilityHidden(true)
        if L.totalAvail > 0 || L.totalSpent > 0 {
            Self.numbers(L)
            Self.heroNotes(L)
        } else {
            noBudgetCard
        }
        logSpending(L)
    }

    fileprivate static func numbers(_ L: Ledger) -> some View {
        let safe = L.safeToSpend
        return HStack(alignment: .top, spacing: 8) {
            heroStat("Safe to spend", L.money.num(safe), full: L.money.f(safe), color: safe < 0 ? Tok.hot : Color.dyn(0xE8FFF4, 0x16201B))
            heroStat("Spent", L.money.num(L.totalSpent), full: L.money.f(L.totalSpent), color: Tok.text)
            biggest(L)
        }
        .padding(.top, 4)
    }

    fileprivate static func heroStat(_ label: String, _ value: String, full: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Cap(label)
            Text(value).font(.geist(30)).tracking(em: -0.02, size: 30).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(full)")
    }

    /// The three categories with the most spending this month, as overlapping tiles.
    fileprivate static func biggest(_ L: Ledger) -> some View {
        let top: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(3))
        let names: String = top.map(\.name).joined(separator: ", ")
        return VStack(spacing: 8) {
            Cap("Biggest")
            HStack(spacing: -8) {
                ForEach(top) { r in
                    IconTile(icon: Catalog.emoji(r.id), size: 34, tint: Tok.pastel(r.id))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Tok.bg, lineWidth: 2))
                }
                if top.isEmpty {
                    Text("—").font(.geist(30)).foregroundStyle(Tok.dim)
                }
            }
            .frame(minHeight: 36)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(top.isEmpty ? "Biggest: nothing spent yet" : "Biggest: \(names)")
    }

    fileprivate static func heroNotes(_ L: Ledger) -> some View {
        let safe = L.safeToSpend
        let used: Int = Int((L.totalSpent / max(L.totalAvail, 1) * 100).rounded())
        let first: String = "\(L.money.currency) · \(used)% of the month’s budget used · \(L.money.f(L.totalSpent)) of \(L.money.f(L.totalAvail))"
        let perDay: String = "About \(L.money.f(safe / Double(L.daysLeft))) a day for \(L.daysLeft) days, bills covered"
        let second: String = safe > 0 ? perDay
            : (L.totalLimit > 0 ? "Budgets are used up for now. Bills are still covered." : "Give your categories a limit to see what’s safe to spend")
        return VStack(spacing: 4) {
            Text(first).font(.geist(12)).foregroundStyle(Tok.sub)
            Text(second).font(.geist(12)).foregroundStyle(Tok.sub)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    /// Nothing budgeted yet (new household): what Safe to spend needs.
    private var noBudgetCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Safe to spend")
            Text("Set this month’s budget to see it").font(.geist(20, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Text("Twofold works out what’s safe to spend once it knows your income and limits.")
                .font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            GlowButton("Set your budget", compact: true) { router.select(.budget) }.padding(.top, 12)
        }
        .glassCard()
        .rise(0)
    }

    private func logSpending(_ L: Ledger) -> some View {
        let nothingToday = !L.tx.contains { $0.date == L.todayIso }
        return VStack(spacing: 10) {
            GlowButton("Log spending", icon: "plus", kind: .primary, full: true, pulse: nothingToday) { router.add(store, L) }
                .frame(maxWidth: 320)
            HStack(spacing: 8) {
                GlowButton("Expense", compact: true) { router.add(store, L) }
                    .accessibilityHint("Log an expense")
                GlowButton("Income", compact: true) { router.add(store, L) { $0.type = .income; $0.cat = "income" } }
                    .accessibilityHint("Log money coming in")
                GlowButton("Move", compact: true) { router.add(store, L) { $0.type = .transfer } }
                    .accessibilityHint("Move money between accounts")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: Cards

    /// Invite (partner not joined) and Start here, at the top until they're done.
    @ViewBuilder private func setupCards(_ L: Ledger) -> some View {
        if !store.partnerJoined {
            TodayInviteCard(name: L.name(other), code: store.householdId).rise(0)
        }
        if !L.setupDone {
            TodayStartHere(L: L).rise(0)
        }
    }

    @ViewBuilder private func cards(_ L: Ledger) -> some View {
        spentToday(L).rise(1)
        comingUp(L).rise(2)
        if L.settleUp.split { settleCard(L).rise(3) }
        thisMonth(L).rise(4)
        if L.household.coachTips ?? true {
            let tips = L.coachTips
            if !tips.isEmpty { TodayTips(tips: tips).rise(5) }
        }
    }

    // Spent today

    private func spentToday(_ L: Ledger) -> some View {
        let today: [Tx] = L.tx.filter { $0.date == L.todayIso }
        let spent: Double = today.filter { $0.type == .expense }.reduce(0) { $0 + $1.amt }
        let shown: [Tx] = Array(today.prefix(8))
        let earlier: [Tx] = today.isEmpty ? Array(L.monthTx.prefix(3)) : []
        let countText: String = "Today · \(today.count) entr\(today.count == 1 ? "y" : "ies")"
        return VStack(alignment: .leading, spacing: 0) {
            Button { router.open(.reports) } label: {
                HStack(spacing: 4) {
                    Text("Spent today").font(.geist(16, .medium)).foregroundStyle(Tok.sub2)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Opens Reports")
            BigAmount(currency: L.money.currency, value: L.money.num(spent), size: 36)
            Text(countText).font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 2)
            Hairline().padding(.top, 14).padding(.bottom, 4)
            if today.isEmpty {
                EmptyState(icon: "🧾", title: "Nothing logged today",
                           text: "Your entries show here as you log them, newest first.",
                           action: (label: "Log spending", run: { router.add(store, L) }))
                if !earlier.isEmpty {
                    Cap("Earlier this month").padding(.top, 4)
                    ForEach(Array(earlier.enumerated()), id: \.element.id) { i, t in
                        EntryButton(tx: t, ledger: L, first: i == 0)
                    }
                }
            } else {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, t in
                    EntryButton(tx: t, ledger: L, first: i == 0)
                }
            }
            linkButton("See all entries") { router.open(.activity(account: nil)) }
        }
        .glassCard()
    }

    // Coming up

    private func comingUp(_ L: Ledger) -> some View {
        let rows: [BillRow] = Array(L.billRows.filter { !$0.isPaid || justPaid.contains($0.id) }.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Coming up")
            if L.bills.isEmpty {
                EmptyState(icon: "📅", title: "No bills yet",
                           text: "Add rent, phone and subscriptions once, and Twofold reminds you before each one is due.",
                           action: (label: "Add a bill", run: { router.form = .bill(nil) }))
            } else if rows.isEmpty {
                Text("Every bill for this month is paid.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, b in
                    billRow(b, L, first: i == 0)
                }
            }
            if !L.bills.isEmpty {
                linkButton("All bills") { router.open(.bills) }
            }
        }
        .glassCard()
    }

    private func billRow(_ b: BillRow, _ L: Ledger, first: Bool) -> some View {
        let late = !b.isPaid && L.daysUntil(b.due) < 0
        let sub: String = "\(L.billStatus(b)) · \(L.money.f(b.bill.amt))"
        return HStack(spacing: 12) {
            HStack(spacing: 12) {
                DateTile(day: b.dueDay, month: b.monthShort, hot: late)
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.bill.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(sub).font(.geist(12)).foregroundStyle(late ? Tok.hot : Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            HoldButton("Pay", doneTitle: "Paid", done: b.isPaid, compact: true, voiceLabel: b.bill.name,
                       onConfirm: { pay(b, L) }, onUndo: { unpay(b, L) })
                .frame(minWidth: 92)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .top) { if !first { Hairline() } }
    }

    private func pay(_ b: BillRow, _ L: Ledger) {
        guard !b.isPaid else { return }
        justPaid.insert(b.id)
        store.togglePaid(b, account: L.mainAccountId)
    }

    private func unpay(_ b: BillRow, _ L: Ledger) {
        guard b.isPaid else { return }
        store.togglePaid(b, account: L.mainAccountId)
    }

    // Settle up

    private func isSettled(_ L: Ledger) -> Bool {
        guard let r = settled else { return false }
        return router.settleUndo?.id == r.id || L.settleHistory.contains { $0.id == r.id }
    }

    private func settleCard(_ L: Ledger) -> some View {
        let s = L.settleUp
        let done = isSettled(L)
        let amount: String = L.money.f(abs(s.owe).rounded())
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                TodayAvatars(nameA: L.household.nameA, nameB: L.household.nameB, whoA: .a, whoB: .b, size: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.line).font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(s.sub).font(.geist(14)).foregroundStyle(Tok.sub2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if store.offline && !done {
                Text("Settle up waits for a connection, so you both see the same total before any money moves.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 14)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !s.square || done {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled · tap to undo", done: done, full: true, pulse: !done,
                           onConfirm: { settle(s, L) }, onUndo: { undoSettle() })
                    .padding(.top, 16)
            }
            linkButton("Open settle-up") { router.open(.settle) }
        }
        .glassCard()
    }

    private func settle(_ s: SettleUp, _ L: Ledger) {
        guard !s.square else { return }
        router.settle(s, ym: L.ym, store)
        settled = router.settleUndo
    }

    private func undoSettle() {
        guard let r = settled else { return }
        store.undoSettle(r)
        if router.settleUndo?.id == r.id { router.settleUndo = nil }
        settled = nil
    }

    // This month

    private func thisMonth(_ L: Ledger) -> some View {
        let ratio: Double = L.totalSpent / max(L.totalAvail, 1)
        let catCount = L.rows.filter { $0.spent > 0 }.count
        let sub: String = "of \(L.money.f(L.totalAvail)) · \(catCount) categor\(catCount == 1 ? "y" : "ies") used"
        return Button { router.open(.reports) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Cap("This month")
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Tok.sub)
                }
                BigAmount(currency: L.money.currency, value: L.money.num(L.totalSpent), size: 28).padding(.top, 8)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 2)
                GlowBar(ratio: ratio, hot: ratio > 1).padding(.top, 12)
                HStack(spacing: 8) {
                    whoSpent(L, .a)
                    whoSpent(L, .b)
                    whoSpent(L, .joint)
                }
                .padding(.top, 14)
            }
            .glassCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityHint("Opens Reports")
    }

    private func whoSpent(_ L: Ledger, _ w: Who) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(Tok.person(w)).frame(width: 8, height: 8)
                Text(L.name(w)).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            Text(L.money.f(L.spent(by: w))).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func linkButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .padding(.top, 6)
    }
}

/// Small sums for Today.
private enum TodayMath {
    /// Days in a row (ending today, or yesterday when nothing is logged yet today) with an
    /// entry you logged yourselves (bills, loan installments and imports don't count).
    static func streak(_ L: Ledger) -> Int {
        let days: Set<String> = Set(L.tx.filter { $0.billId == nil && $0.debtId == nil && $0.source != "import" }.map(\.date))
        var d = L.today
        if !days.contains(DateKit.iso(d)) { d = DateKit.cal.date(byAdding: .day, value: -1, to: d) ?? d }
        var n = 0
        while n < 400 && days.contains(DateKit.iso(d)) {
            n += 1
            d = DateKit.cal.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return n
    }
}

/// The two of you as overlapping initials (mint for A, pink-purple for B).
private struct TodayAvatars: View {
    var nameA: String
    var nameB: String
    var whoA: Who
    var whoB: Who
    var size: CGFloat = 32

    var body: some View {
        ZStack(alignment: .topLeading) {
            circle(nameA, whoA)
            circle(nameB, whoB)
                .overlay(Circle().strokeBorder(Tok.bg, lineWidth: 2))
                .offset(x: size * 0.45, y: size * 0.4)
        }
        .frame(width: size * 1.45, height: size * 1.4, alignment: .topLeading)
    }

    private func circle(_ name: String, _ who: Who) -> some View {
        Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
            .font(.geist(size * 0.4, .semibold))
            .foregroundStyle(Tok.onLit)
            .frame(width: size, height: size)
            .background(Circle().fill(Tok.person(who)))
    }
}

/// Up to three tips from the numbers (Settings → Coach tips), numbered.
private struct TodayTips: View {
    var tips: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Insights")
            ForEach(Array(tips.enumerated()), id: \.offset) { i, t in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(DateKit.pad(i + 1)).font(.geist(13, .semibold)).foregroundStyle(Tok.cap)
                    Text(t).font(.geist(15)).foregroundStyle(Tok.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 12)
                .overlay(alignment: .top) { if i > 0 { Hairline() } }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Tip \(i + 1): \(t)")
            }
        }
        .glassCard()
    }
}

/// Shown until the partner has joined: the invite code with Copy and Share.
@MainActor
private struct TodayInviteCard: View {
    var name: String
    var code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Waiting for \(name)")
            Text("Invite code").font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 10)
            Text(code).font(.geist(26, .semibold)).tracking(4).foregroundStyle(Tok.text)
                .textSelection(.enabled)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityLabel("Invite code \(code)")
            Text("Until \(name) joins, what you add is yours alone. They install Twofold, create an account and choose “Join with a code”.")
                .font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                GlowButton(copied ? "Copied" : "Copy code", icon: copied ? "checkmark" : "doc.on.doc", kind: .primary, compact: true) {
                    UIPasteboard.general.string = code
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        copied = false
                    }
                }
                ShareLink(item: "Join our budget on Twofold with this code: \(code)") {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(GlowStyle(kind: .glass, compact: true))
            }
            .padding(.top, 14)
        }
        .glassCard()
    }
}

/// The empty-start checklist; each step ticks itself off.
@MainActor
private struct TodayStartHere: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let steps = L.setupSteps
        let doneCount = steps.filter(\.done).count
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Start here")
            Text("\(doneCount) of \(steps.count) done").font(.geist(13)).foregroundStyle(Tok.sub).padding(.bottom, 4)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                Button { go(i) } label: { stepRow(s.title, done: s.done, first: i == 0) }
                    .buttonStyle(.press)
                    .accessibilityLabel(s.title)
                    .accessibilityValue(s.done ? "Done" : "Not done")
            }
        }
        .glassCard()
    }

    private func stepRow(_ title: String, done: Bool, first: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(done ? AnyShapeStyle(Tok.accentGradient) : AnyShapeStyle(Color.clear))
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(done ? Color.clear : Tok.stroke, lineWidth: 1.5)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.onLit)
                }
            }
            .frame(width: 24, height: 24)
            Text(title).font(.geist(15)).foregroundStyle(done ? Tok.sub : Tok.text).strikethrough(done)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Tok.sub)
                .opacity(done ? 0 : 1)
        }
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .contentShape(Rectangle())
    }

    private func go(_ i: Int) {
        switch i {
        case 0: router.form = .account(nil)
        case 1: router.form = .pay(store.me)
        case 2: router.select(.budget)
        default:
            if L.accounts.isEmpty { router.form = .account(nil) } else { router.add(store, L) }
        }
    }
}

// MARK: - The open Duo's left half

/// The still scene on the left half of the open Duo, behind all five tabs (Duo5Home's
/// "Overview" section, the same on every tab board): the coins on their pedestal, the month,
/// Safe to spend / Spent / Biggest, and Log spending. It doesn't scroll and stays put while
/// you switch tabs; the tab itself scrolls on its own in the right half.
@MainActor
struct OverviewScene: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if let L = store.ledger() {
            scene(L)
        } else {
            TodayBackdrop().ignoresSafeArea()
        }
    }

    /// Positions follow the board (445×626), stretched to the half's size.
    private func scene(_ L: Ledger) -> some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width, h: CGFloat = g.size.height
            let sx: CGFloat = w / 445, sy: CGFloat = h / 626
            let s: CGFloat = min(sx, sy)
            ZStack(alignment: .topLeading) {
                TodayCoinGlow()
                    .frame(width: 224 * s, height: 67 * s)
                    .position(x: w / 2, y: 344.5 * sy)
                TodayCoinShadow()
                    .frame(width: 157 * s, height: 16 * s)
                    .position(x: w / 2, y: 360 * sy)
                CoinPair(width: 269 * s)
                    .position(x: w / 2, y: 361 * sy - 59 * s)
                LinearGradient(stops: [.init(color: Tok.bg.opacity(0), location: 0),
                                       .init(color: Tok.bg.opacity(0.88), location: 0.45),
                                       .init(color: Tok.bg, location: 1)], startPoint: .top, endPoint: .bottom)
                    .frame(width: w, height: 256 * sy)
                    .position(x: w / 2, y: h - 128 * sy)
                    .allowsHitTesting(false)
                header(L)
                    .padding(.leading, 24).padding(.top, 20)
                numbers(L)
                    .frame(width: w)
                    .position(x: w / 2, y: 412 * sy + 50)
                logSpending(L)
                    .frame(width: w)
                    .position(x: w / 2, y: h - 30 - 28)
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
        .background(TodayBackdrop().ignoresSafeArea())
        .clipped()
    }

    private func header(_ L: Ledger) -> some View {
        let sync: String = store.syncing ? " · syncing" : ""
        let cap: String = "\(L.monthName) · \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s") left" + sync
        let n: Int = TodayMath.streak(L)
        return HStack(alignment: .center, spacing: 10) {
            TwofoldMark()
            VStack(alignment: .leading, spacing: 4) {
                Text("Twofold").font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    Text(cap).font(.geist(12)).foregroundStyle(Tok.sub)
                    if n > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "flame.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(Tok.hotGradient)
                            Text("\(n)").font(.geist(12, .medium)).foregroundStyle(Tok.text)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Logged \(n) day\(n == 1 ? "" : "s") in a row")
                    }
                }
            }
        }
    }

    /// Safe to spend / Spent / Biggest and the note under them (or what Safe to spend needs).
    @ViewBuilder private func numbers(_ L: Ledger) -> some View {
        if L.totalAvail > 0 || L.totalSpent > 0 {
            VStack(spacing: 10) {
                TodayView.numbers(L)
                TodayView.heroNotes(L)
            }
            .padding(.horizontal, 22)
        } else {
            VStack(spacing: 8) {
                Cap("Safe to spend")
                Text("Set this month’s budget to see it").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center)
                GlowButton("Set your budget", compact: true) { router.select(.budget) }
            }
            .padding(.horizontal, 22)
        }
    }

    /// Centred, at least 250 wide, pulsing until something is logged today.
    private func logSpending(_ L: Ledger) -> some View {
        let nothingToday = !L.tx.contains { $0.date == L.todayIso }
        return GlowButton("Log spending", icon: "plus", kind: .primary, pulse: nothingToday) { router.add(store, L) }
            .frame(minWidth: 250)
            .fixedSize()
    }
}
