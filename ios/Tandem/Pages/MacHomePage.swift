import SwiftUI

/// Today on the Mac (the Electron home and Duo5Home): the coins with safe to spend, spent and
/// the biggest categories; coming up bills with hold to pay; settle up with hold to settle;
/// this month with the categories to watch; spent today; numbered coach tips; start here and
/// the partner invite until they're done; recent entries, savings pots and accounts.
@MainActor
struct MacHomePage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    /// Bills paid from this card stay on it (as Paid, click to undo) until you leave the page.
    @State private var justPaid: Set<String> = []
    @State private var copied = false

    var body: some View {
        if let L = store.ledger() {
            page(L)
        }
    }

    private func page(_ L: Ledger) -> some View {
        let h = L.household
        let cap: String = DateKit.dayLabel(L.todayIso) + " · day \(L.dayIndex) of \(L.periodDays)"
        return MacPageFrame(title: "Hi, " + h.nameA + " & " + h.nameB, cap: cap) {
            if !L.setupDone || !store.partnerJoined {
                HStack(alignment: .top, spacing: 20) {
                    if !L.setupDone { startHere(L).frame(maxWidth: .infinity).rise(0) }
                    if !store.partnerJoined { invite(L).frame(maxWidth: L.setupDone ? CGFloat.infinity : 360).rise(0) }
                }
            }
            HStack(alignment: .top, spacing: 20) {
                VStack(spacing: 20) {
                    hero(L).rise(1)
                    HStack(spacing: 20) { MacSubCard(.moneyDate); MacSubCard(.payday) }.rise(2)
                    thisMonth(L).rise(3)
                    recent(L).rise(5)
                    pots(L).rise(6)
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 20) {
                    comingUp(L).rise(2)
                    if L.settleUp.split { settle(L).rise(3) }
                    spentToday(L).rise(4)
                    if h.coachTips ?? true, !L.coachTips.isEmpty { tips(L).rise(5) }
                    accounts(L).rise(6)
                }
                .frame(width: 360)
            }
        }
    }

    // MARK: Coins and safe to spend

    private func perDay(_ L: Ledger) -> String {
        let fresh = L.tx.isEmpty && L.accounts.isEmpty
        if fresh { return "A clean slate. Add your accounts and pay, and this becomes your safe-to-spend number." }
        let safe = L.safeToSpend
        if safe > 0 {
            let each: Double = (safe / Double(L.daysLeft)).rounded()
            return "About \(L.money.f(each)) a day for the next \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s"), after every bill is covered."
        }
        return "Budgets are used up for now. Bills are still covered; a small top-up from a quiet category will do it."
    }

    private func hero(_ L: Ledger) -> some View {
        let noBudget = L.totalAvail <= 0
        return HStack(alignment: .center, spacing: 24) {
            CoinPair(width: 220)
            VStack(alignment: .leading, spacing: 14) {
                if noBudget {
                    Cap("Safe to spend")
                    Text("Set this month’s budget to see it").font(.geist(22, .semibold))
                    Text("Tandem works out what’s safe to spend once it knows your income and limits.")
                        .font(.geist(14)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                    GlowButton("Set your budget", compact: true) { router.go(.budget) }
                } else {
                    figures(L)
                    spentBar(L)
                    Text(perDay(L)).font(.geist(14)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    GlowButton("Expense", icon: "minus", compact: true) { router.add(TxPreset(type: .expense)) }
                    GlowButton("Income", icon: "arrow.down", compact: true) { router.add(TxPreset(type: .income)) }
                    GlowButton("Move", icon: "arrow.left.arrow.right", compact: true) { router.add(TxPreset(type: .transfer)) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .glassCard(padding: 24, radius: 32)
    }

    private func figures(_ L: Ledger) -> some View {
        let biggest: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(3))
        let safe = L.safeToSpend
        return HStack(alignment: .top, spacing: 30) {
            VStack(alignment: .leading, spacing: 4) {
                Cap("Safe to spend")
                BigAmount(currency: L.money.currency, value: L.money.num(safe), size: 44, color: safe < 0 ? Tok.hot : Tok.text)
            }
            VStack(alignment: .leading, spacing: 4) {
                Cap("Spent")
                BigAmount(currency: L.money.currency, value: L.money.num(L.totalSpent), size: 28)
            }
            if !biggest.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Cap("Biggest")
                    HStack(spacing: 4) {
                        ForEach(biggest) { r in Text(Catalog.emoji(r.id)).font(.system(size: 20)).help(r.name) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(biggest.map(\.name).joined(separator: ", "))
                }
            }
        }
    }

    /// Spent so far, then the bills still due, against what can be spent this month.
    private func spentBar(_ L: Ledger) -> some View {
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
        }
    }

    // MARK: Coming up

    private func comingUp(_ L: Ledger) -> some View {
        let rows: [BillRow] = Array(L.billRows.filter { !$0.isPaid || justPaid.contains($0.id) }.prefix(5))
        let pays: [ForecastEvent] = Array(L.forecast().events.filter { $0.amt > 0 }.prefix(2))
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Coming up", action: (label: "All bills", run: { router.go(.bills) }))
            ForEach(Array(rows.enumerated()), id: \.element.id) { pair in
                billRow(L, pair.element, first: pair.offset == 0)
            }
            ForEach(Array(pays.enumerated()), id: \.element.id) { pair in
                let e = pair.element
                ListRow(title: e.name, sub: e.offset == 0 ? "Today" : DateKit.dayLabel(DateKit.iso(e.date)), first: rows.isEmpty && pair.offset == 0, leading: {
                    IconTile(icon: Catalog.emoji("income"), tint: Tok.pastel("income"))
                }, trailing: {
                    AmountText(text: "+" + L.money.f(e.amt), color: Tok.cap)
                })
            }
            if rows.isEmpty {
                Text(L.bills.isEmpty ? "No bills yet. Add rent, phone and subscriptions once." : "Every bill for this month is paid.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
                if L.bills.isEmpty {
                    GlowButton("Add a bill", icon: "plus", compact: true) { router.open(.item(.bill, who: nil, id: nil)) }
                }
            }
        }
        .glassCard()
    }

    private func billRow(_ L: Ledger, _ b: BillRow, first: Bool) -> some View {
        let late = !b.isPaid && L.isLate(b.bill, due: b.due)
        let note: String = L.billStatus(b) + " · " + L.money.f(b.bill.amt)
        return HStack(spacing: 10) {
            Button { router.open(.item(.bill, who: nil, id: b.bill.id)) } label: {
                ListRow(title: b.bill.name, sub: note, first: first, leading: {
                    DateTile(day: b.dueDay, month: b.monthShort, hot: late)
                })
            }
            .buttonStyle(.press)
            .macHover()
            HoldButton("Pay", doneTitle: "Paid", done: b.isPaid, compact: true, pulse: late,
                       onConfirm: {
                           justPaid.insert(b.id)
                           store.togglePaid(b, account: L.mainAccountId)
                       },
                       onUndo: { store.togglePaid(b, account: L.mainAccountId) })
                .fixedSize()
        }
    }

    // MARK: Settle up

    private func settle(_ L: Ledger) -> some View {
        let s = L.settleUp
        let recent: SettleRecord? = router.settleUndo.flatMap { $0.ym == L.ym ? $0 : nil }
        let owe: String = L.money.f(abs(s.owe).rounded())
        var undo: (() -> Void)? = nil
        if let r = recent { undo = { store.undoSettle(r); router.settleUndo = nil } }
        return VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Settle up · split " + s.rule, action: (label: "Open settle-up", run: { router.go(.us) }))
            HStack(alignment: .top, spacing: 12) {
                HStack(spacing: -8) {
                    avatar(L.household.nameA, Tok.personA)
                    avatar(L.household.nameB, Tok.personB)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.line).font(.geist(17, .semibold)).fixedSize(horizontal: false, vertical: true)
                    Text(s.sub).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                }
            }
            if store.offline {
                Text("Settle up waits for a connection, so you both see the same total before any money moves.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            } else if !s.square || recent != nil {
                HoldButton("Hold to settle " + owe, doneTitle: "Settled · click to undo", done: s.square, full: true, pulse: !s.square,
                           onConfirm: { router.settle(s, ym: L.ym, store) },
                           onUndo: undo)
            }
        }
        .glassCard()
    }

    private func avatar(_ name: String, _ color: Color) -> some View {
        let initial: String = String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased()
        return Text(initial).font(.geist(15, .semibold)).foregroundStyle(Tok.onLit)
            .frame(width: 38, height: 38)
            .background(Circle().fill(color))
            .overlay(Circle().strokeBorder(Tok.bg, lineWidth: 2))
            .accessibilityHidden(true)
    }

    // MARK: Today

    private func spentToday(_ L: Ledger) -> some View {
        let today: [Tx] = L.tx.filter { $0.date == L.todayIso && $0.type == .expense }
        let total: Double = today.reduce(0) { $0 + $1.amt }
        return VStack(alignment: .leading, spacing: 6) {
            CardHeader(title: "Spent today", action: (label: "Reports", run: { router.go(.reports) }))
            BigAmount(currency: L.money.currency, value: L.money.num(total), size: 30)
            Text(today.isEmpty ? "Nothing logged yet today." : "Today · \(today.count) \(today.count == 1 ? "entry" : "entries")")
                .font(.geist(12)).foregroundStyle(Tok.sub)
            ForEach(Array(today.prefix(5).enumerated()), id: \.element.id) { pair in
                TandemEntryRow(tx: pair.element, ledger: L, first: pair.offset == 0, showWho: false)
            }
            Button("See all entries") {
                MacActivityState.shared.month = nil
                router.go(.activity)
            }
            .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 40)
        }
        .glassCard()
    }

    // MARK: This month

    private func thisMonth(_ L: Ledger) -> some View {
        let used: Double = L.totalAvail > 0 ? L.totalSpent / L.totalAvail : 0
        return VStack(alignment: .leading, spacing: 16) {
            CardHeader(title: "This month · " + L.periodName, action: (label: "Reports", run: { router.go(.reports) }))
            HStack(alignment: .center, spacing: 26) {
                ring(used)
                VStack(alignment: .leading, spacing: 0) {
                    ListRow(title: "Income", first: true, trailing: { AmountText(text: L.money.f(L.income), color: Tok.cap) })
                    ListRow(title: "Spent", trailing: { AmountText(text: L.money.f(L.totalSpent)) })
                    ListRow(title: "Moved to pots", trailing: { AmountText(text: L.money.f(L.movedIntoPotsThisMonth)) })
                    ListRow(title: "Bills still due", trailing: { AmountText(text: L.money.f(L.unpaidTotal)) })
                }
            }
            watch(L)
        }
        .glassCard()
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
        .frame(width: 160, height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((used * 100).rounded())) percent of the budget used")
    }

    @ViewBuilder
    private func watch(_ L: Ledger) -> some View {
        let rows = L.watchRows
        VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Categories to watch", action: (label: "Budget", run: { router.go(.budget) }))
            if rows.isEmpty {
                Text("Set category limits in Budget and the busiest ones show here.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible(), spacing: 20)], alignment: .leading, spacing: 12) {
                ForEach(rows) { r in watchRow(L, r) }
            }
        }
    }

    private func watchRow(_ L: Ledger, _ r: BudgetRow) -> some View {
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

    private func tips(_ L: Ledger) -> some View {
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

    private func startHere(_ L: Ledger) -> some View {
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

    private func invite(_ L: Ledger) -> some View {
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

    private func recent(_ L: Ledger) -> some View {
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

    private func pots(_ L: Ledger) -> some View {
        let list: [Goal] = Array(L.goals.prefix(3))
        return VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: "Savings pots", action: (label: "Savings", run: { router.go(.savings) }))
            ForEach(list) { g in potRow(L, g) }
            if list.isEmpty {
                Text("Make a pot for each thing you save for, like an emergency fund or a trip.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                GlowButton("Make a pot", icon: "plus", compact: true) { router.open(.pot(nil)) }
            }
        }
        .glassCard()
    }

    private func potRow(_ L: Ledger, _ g: Goal) -> some View {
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

    private func accounts(_ L: Ledger) -> some View {
        let list: [Account] = Array(L.accounts.filter { $0.type != .invest }.prefix(5))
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
