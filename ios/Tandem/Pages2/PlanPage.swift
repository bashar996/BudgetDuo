import SwiftUI

// Plan ahead: the 30-day cash forecast with the cushion, what moves the balance, planned buys
// with both votes and Mark bought; then debt: the debt-free date, avalanche / snowball, the
// extra each month, the payoff order, loans (hold to pay, See schedule) and cards (pay in
// full, the minimum or another amount on the keypad, installment plans).
// Electron: desktop/src/tabs/plan.tsx and tabs/goals.tsx. Boards: Duo5HomePlan, Duo5MoreDebt.

@MainActor
struct MacPlanPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    /// Loans paid here with the hold button (tap the done state to undo).
    @State private var paidLoans: Set<String> = []
    @State private var allCards = false

    var body: some View {
        MacPageFrame(title: "Plan ahead", cap: "Forecast, big buys and debt", trailing: {
            HStack(spacing: 8) {
                GlowButton("Planned buy", icon: "cart", kind: .glass, compact: true) {
                    router.open(.item(.planned, who: nil, id: nil))
                }
                GlowButton("New loan", icon: "plus", kind: .primary, compact: true) { router.open(.loanForm(id: nil)) }
            }
        }, content: {
            if let L = store.ledger() {
                page(L)
            }
        })
    }

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        M2Masonry(minColumn: 360, maxColumns: 2) {
            forecastCard(L).rise(0)
            movesCard(L).rise(1)
        }
        plannedSection(L)
        CardHeader(title: "Debt & cards").padding(.top, 8)
        M2Masonry(minColumn: 360, maxColumns: 2) {
            debtFreeCard(L).rise(2)
            orderCard(L).rise(3)
        }
        loansSection(L)
        cardsSection(L)
    }

    // MARK: Forecast

    private func dayIso(_ L: Ledger, _ offset: Int) -> String { Period.addDays(L.todayIso, offset) }

    private func forecastCard(_ L: Ledger) -> some View {
        let fc = L.forecast()
        let series = fc.series
        let cushion = L.cushion
        let minV: Double = series.min() ?? 0
        let minI: Int = series.firstIndex(of: minV) ?? 0
        let low = minV < cushion
        let end: Double = series.last ?? 0
        let note: String
        if L.accounts.isEmpty {
            note = "Add an account and your bills, and the next 30 days appear here."
        } else if low {
            note = "Heads up: the balance dips to \(L.money.f(minV)) around \(DateKit.dayLabel(dayIso(L, minI))), below your \(L.money.f(cushion)) cushion. Nudging a purchase past payday keeps things comfortable."
        } else {
            note = "You stay above your \(L.money.f(cushion)) cushion the whole way. The lowest point is \(L.money.f(minV)) on \(DateKit.dayLabel(dayIso(L, minI)))."
        }
        return VStack(alignment: .leading, spacing: 12) {
            Cap("Cash in 30 days")
            BigAmount(currency: L.money.currency, value: L.money.num(end), size: 40,
                      color: low && !L.accounts.isEmpty ? Tok.hot : Tok.text)
            M2Note(note)
            M2LineChart(values: series, cushion: cushion, height: 150, label: "Cash forecast for the next 30 days")
            HStack {
                Text("Today")
                Spacer()
                HStack(spacing: 6) {
                    Rectangle().fill(Tok.hot.opacity(0.8)).frame(width: 14, height: 2)
                    Text("Cushion")
                }
                Spacer()
                Text(DateKit.dayLabel(dayIso(L, 30)))
            }
            .font(.geist(12)).foregroundStyle(Tok.sub)
            HStack(spacing: 10) {
                M2Stat(label: "Today", value: L.money.f(fc.cash))
                M2Stat(label: "Lowest point", value: L.money.f(minV), color: low ? Tok.hot : Tok.text)
                M2Stat(label: "Your cushion", value: L.money.f(cushion))
            }
        }
        .glassCard()
    }

    private func movesCard(_ L: Ledger) -> some View {
        let fc = L.forecast()
        let events = Array(fc.events.prefix(8))
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "What moves the balance")
            ForEach(Array(events.enumerated()), id: \.element.id) { k, e in
                let idx: Int = min(max(e.offset, 0), max(fc.series.count - 1, 0))
                let after: Double = fc.series.isEmpty ? 0 : fc.series[idx]
                let when: String = e.offset == 0 ? "Today" : DateKit.dayLabel(DateKit.iso(e.date))
                let sub: String = when + " · balance " + L.money.f(after)
                let amount: String = (e.amt > 0 ? "+" : "") + L.money.f(e.amt)
                ListRow(title: e.name, sub: sub,
                        first: k == 0, leading: {
                    DateTile(day: DateKit.day(e.date), month: DateKit.monthName(DateKit.ym(e.date), short: true))
                }, trailing: {
                    AmountText(text: amount, color: e.amt > 0 ? Tok.cap : Tok.text)
                })
            }
            if events.isEmpty {
                EmptyState(icon: "calendar", title: "Nothing scheduled", text: "Nothing scheduled in the next 30 days. Bills and paydays show here.")
            }
        }
        .glassCard()
    }

    // MARK: Planned buys

    @ViewBuilder
    private func plannedSection(_ L: Ledger) -> some View {
        CardHeader(title: "Planned buys", action: (label: "Add", run: { router.open(.item(.planned, who: nil, id: nil)) }))
            .padding(.top, 8)
        if L.planned.isEmpty {
            EmptyState(icon: "cart", title: "No planned buys yet",
                       text: "Big buys wait until you’ve both said yes. Add one and each of you can vote.",
                       action: (label: "Add a planned buy", run: { router.open(.item(.planned, who: nil, id: nil)) }))
                .glassCard()
        } else {
            M2Masonry(minColumn: 260, maxColumns: 3) {
                ForEach(Array(L.planned.enumerated()), id: \.element.id) { k, p in
                    plannedCard(p, L).rise(min(k + 2, 5))
                }
            }
        }
    }

    private func plannedCard(_ p: Planned, _ L: Ledger) -> some View {
        let a = L.household.nameA, b = L.household.nameB
        return VStack(alignment: .leading, spacing: 10) {
            Button { router.open(.item(.planned, who: nil, id: p.id)) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.name).font(.geist(16, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                    Text(L.money.f(p.cost)).font(.geist(28)).tracking(em: -0.03, size: 28).foregroundStyle(Tok.text)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the planned buy")
            M2Note(L.verdict(p))
            FlowRow(spacing: 8) {
                Chip((p.A ? "✓ " : "") + a, on: p.A, compact: true) { store.vote(p, who: .a) }
                    .accessibilityLabel("\(a) is in")
                Chip((p.B ? "✓ " : "") + b, on: p.B, compact: true) { store.vote(p, who: .b) }
                    .accessibilityLabel("\(b) is in")
            }
            if p.A && p.B {
                GlowButton("Mark bought", icon: "checkmark", kind: .primary, compact: true) {
                    store.buyPlanned(p, account: L.mainAccountId ?? "")
                }
                .accessibilityHint("Logs it as a Shopping expense and takes it off the plan")
            } else {
                Text("Waiting for both of you to say yes").font(.geist(12)).foregroundStyle(Tok.sub)
            }
        }
        .glassCard()
    }

    // MARK: Debt plan

    private func debtFreeCard(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let plan = L.debtPlan()
        let owed: Double = debts.reduce(0) { $0 + $1.balance }
        let never = !debts.isEmpty && plan.months >= 720
        let monthly: Double = L.debtMonthly
        let base = m2SimDebt(debts, extra: 0, strategy: L.strategy)
        let extra = L.extraPayment
        let saveNote: String
        if debts.isEmpty {
            saveNote = "Nothing owed. Add a loan or a card to plan its payoff."
        } else if extra > 0 && base.months > plan.months {
            saveNote = base.months >= 720
                ? "That extra \(L.money.f(extra)) is what gets everything cleared at all. Without it the balance never comes down."
                : "That extra \(L.money.f(extra)) clears everything \(base.months - plan.months) months sooner and keeps \(L.money.f(base.interest - plan.interest)) of interest in your pocket."
        } else if never {
            saveNote = "The payments don’t cover the interest, so the balance never clears. Add a little extra each month."
        } else {
            saveNote = "\(L.money.f(monthly + extra)) a month goes to debt in total. As each one clears, its payment rolls onto the next."
        }
        return VStack(alignment: .leading, spacing: 14) {
            Cap(debts.isEmpty ? "No debt" : "Debt-free by")
            Text(L.debtFreeLabel).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                .foregroundStyle(never ? Tok.hot : Tok.text).lineLimit(1).minimumScaleFactor(0.5)
            HStack(spacing: 10) {
                M2Stat(label: "Owed today", value: L.money.f(owed))
                M2Stat(label: "Monthly payments", value: L.money.f(monthly))
                M2Stat(label: "Interest to go", value: never ? "—" : L.money.f(debts.isEmpty ? 0 : plan.interest))
            }
            FieldLabel("Payoff order")
            HStack(spacing: 8) {
                Chip("Highest interest first", on: L.strategy == "avalanche", compact: true) { store.setStrategy("avalanche") }
                Chip("Smallest balance first", on: L.strategy == "snowball", compact: true) { store.setStrategy("snowball") }
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Extra each month").font(.geist(15, .medium))
                    Text("On top of the installments and minimums").font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                M2Stepper(value: L.money.num(extra), less: "Less extra", more: "More extra",
                          onMinus: { store.setExtra(extra - 250) }, onPlus: { store.setExtra(extra + 250) })
            }
            .padding(.vertical, 6)
            .overlay(alignment: .top) { Hairline() }
            M2Note(saveNote, color: Tok.sub2)
        }
        .glassCard()
    }

    private func orderCard(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let plan = L.debtPlan()
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Order of payoff")
            ForEach(Array(plan.order.enumerated()), id: \.element) { k, id in
                if let x = debts.first(where: { $0.id == id }) {
                    orderRow(k, x, plan, L)
                }
            }
            if debts.isEmpty {
                EmptyState(icon: "checkmark.seal", title: "Nothing owed", text: "Add a loan below to plan its payoff.")
            } else {
                M2Note("Loans and card installment plans at their installment and real rate; credit cards at the minimum on what’s on the card.")
                    .padding(.top, 6)
            }
        }
        .glassCard()
    }

    private func orderRow(_ k: Int, _ x: DebtLine, _ plan: DebtPlan, _ L: Ledger) -> some View {
        let clear: String = plan.done[x.id].map { "clear " + DateKit.monthLabel(DateKit.addMonths(L.calendarYm, $0), short: true) }
            ?? "not cleared at this pace"
        let card: Account? = L.accounts.first { $0.id == x.id }
        let sub: String = "\(m2Pct(x.apr))% · \(L.money.f(x.min))" + (card != nil ? "/mo minimum" : "/mo")
        return Button {
            if let card { router.open(.account(card, preset: nil)) } else { router.open(.loan(x.id)) }
        } label: {
            ListRow(title: x.name, sub: sub, first: k == 0, leading: {
                Text("\(k + 1)").font(.geist(15, .semibold)).foregroundStyle(Tok.onLit)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Tok.litGradient))
            }, trailing: {
                VStack(alignment: .trailing, spacing: 2) {
                    AmountText(text: L.money.f(x.balance))
                    Text(clear).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            })
        }
        .buttonStyle(.press)
    }

    // MARK: Loans

    @ViewBuilder
    private func loansSection(_ L: Ledger) -> some View {
        CardHeader(title: "Loans", action: (label: "New loan", run: { router.open(.loanForm(id: nil)) }))
        if L.loans.isEmpty {
            EmptyState(icon: "doc.text", title: "No loans yet",
                       text: "Add a car loan, mortgage or personal loan to see its schedule, interest and end date.",
                       action: (label: "New loan", run: { router.open(.loanForm(id: nil)) }))
                .glassCard()
        } else {
            M2Masonry(minColumn: 300, maxColumns: 3) {
                ForEach(L.loans) { d in loanTile(d, L) }
            }
        }
    }

    /// Undo a payment made with the hold button: the loan's latest payment goes (a bill
    /// payment also marks the bill unpaid again).
    private func undoPay(_ d: Debt) {
        let mine = store.tx.filter { $0.debtId == d.id }
        if let last = mine.max(by: { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }) {
            store.deleteEntry(last)
        }
        paidLoans.remove(d.id)
    }

    private func loanTile(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        let done = st.balance <= 0.005
        let due = m2DueText(st.nextDue, L)
        let bill = L.loanBill(d)
        let viaBill: Bool = bill != nil && st.nextDue != nil && !(bill?.paid[String((st.nextDue ?? "").prefix(7))] ?? false)
        let amt: Double = viaBill ? (bill?.amt ?? st.installment) : st.installment
        let progress: String = "\(st.installmentsPaid) of \(st.termMonths ?? 0) paid"
            + (done ? "" : " · ends " + (st.endsYm.map { DateKit.monthLabel($0, short: true) } ?? "not at this pace"))
        return VStack(alignment: .leading, spacing: 12) {
            Button { router.open(.loan(d.id)) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(d.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(m2RateText(d, st, L.todayIso)).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                    }
                    Text(m2LoanMeta(d)).font(.geist(12)).foregroundStyle(Tok.sub)
                    Text(done ? "Paid off" : "Outstanding").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
                    Text(L.money.f(st.balance)).font(.geist(30, .semibold)).tracking(em: -0.03, size: 30).foregroundStyle(Tok.text)
                    if !done {
                        Text("\(L.money.f(st.installment)) a month").font(.geist(13, .medium)).foregroundStyle(Tok.sub2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Shows the schedule and payments")
            if st.simple {
                Button { router.open(.loanForm(id: d.id)) } label: {
                    Text("Add the loan details for a full schedule").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            } else {
                GlowBar(ratio: st.progress)
                Text(progress).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            HStack(spacing: 8) {
                Text(done ? "All paid. Well done, you two." : due.text).font(.geist(13, .medium))
                    .foregroundStyle(due.bad && !done ? Tok.hot : Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                GlowButton("See schedule", kind: .glass, compact: true) { router.open(.loan(d.id)) }
            }
            .padding(.top, 4)
            .overlay(alignment: .top) { Hairline().offset(y: -6) }
            if !done || paidLoans.contains(d.id) {
                HoldButton("Hold to pay \(L.money.f(amt))", doneTitle: "Paid · tap to undo", done: paidLoans.contains(d.id),
                           kind: .primary, compact: true, full: true,
                           onConfirm: {
                               store.payInstallment(d)
                               paidLoans.insert(d.id)
                           },
                           onUndo: { undoPay(d) })
                    .accessibilityHint(bill == nil ? "Logs the installment as an expense" : "Marks its bill paid")
            }
        }
        .glassCard()
    }

    // MARK: Cards

    @ViewBuilder
    private func cardsSection(_ L: Ledger) -> some View {
        let cards = L.cards
        let shown: [Account] = allCards || cards.count <= 4 ? cards : Array(cards.prefix(4))
        HStack(alignment: .firstTextBaseline) {
            Cap("Credit cards")
            Spacer(minLength: 8)
            if !cards.isEmpty {
                GlowButton("Installment plan", icon: "plus", kind: .outline, compact: true) {
                    router.open(.planForm(id: nil, acct: nil))
                }
            }
            GlowButton("Card", icon: "plus", kind: .outline, compact: true) { router.open(.account(nil, preset: .card)) }
                .accessibilityLabel("Add a credit card")
        }
        .padding(.top, 8)
        if cards.isEmpty {
            EmptyState(icon: "creditcard", title: "No credit cards",
                       text: "Cards you add show here with their minimum, due date and installment plans.",
                       action: (label: "Add a card", run: { router.open(.account(nil, preset: .card)) }))
                .glassCard()
        } else {
            M2Masonry(minColumn: 300, maxColumns: 3) {
                ForEach(shown) { a in cardTile(a, L) }
            }
            if cards.count > 4 {
                GlowButton(allCards ? "Fold cards" : "Show all \(cards.count) cards", icon: allCards ? "chevron.up" : "chevron.down",
                           kind: .glass, compact: true) {
                    withAnimation(Motion.quick) { allCards.toggle() }
                }
            }
        }
    }

    /// Opens the keypad as a transfer from the main account to the card.
    private func payCard(_ a: Account, _ amount: Double?, _ L: Ledger) {
        let from: String? = L.mainAccountId == a.id ? L.accounts.first(where: { $0.type != .card })?.id : L.mainAccountId
        router.add(TxPreset(type: .transfer, name: "\(a.name) payment", amt: amount.map { m2Cents($0) }, acct: from, to: a.id))
    }

    private func cardTile(_ a: Account, _ L: Ledger) -> some View {
        let cs = L.cardState(a)
        let plans = L.plansOnCard(a.id)
        let used: Double = cs.utilisation ?? 0
        let warn = used > 0.3
        let anyActive = plans.contains { !L.planState($0).done }
        let meta: String = [a.bank ?? "", a.last4.map { "•• " + $0 } ?? "", "\(m2Pct(cs.apr))% a year"].filter { !$0.isEmpty }.joined(separator: " · ")
        let months = cs.minOnly.months
        let minOnly: String = cs.minOnly.never ? "Paying only the minimum, it’s never paid off."
            : "Paying only the minimum: \(months) month\(months == 1 ? "" : "s"), \(L.money.f(cs.minOnly.interest)) interest."
        return VStack(alignment: .leading, spacing: 10) {
            Button { router.open(.account(a, preset: nil)) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(a.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(meta).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                    Text("Owed").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
                    Text(L.money.f(cs.owed)).font(.geist(30, .semibold)).tracking(em: -0.03, size: 30).foregroundStyle(Tok.text)
                    if cs.planRemaining > 0.005 {
                        Text("incl. \(L.money.f(cs.planRemaining)) in plans, still to be billed").font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the card")
            if let limit = cs.limit, limit > 0 {
                GlowBar(ratio: used, hot: warn)
                Text("\(Int((used * 100).rounded()))% of \(L.money.f(limit)) used" + (warn ? ", above the 30% lenders like" : ""))
                    .font(.geist(12)).foregroundStyle(warn ? Tok.hot : Tok.sub)
            } else {
                Text("No limit set").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            if cs.owedOnCard > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    if let due = cs.nextDue {
                        Text("Minimum \(L.money.f(cs.minDue)) due \(DateKit.dayLabel(due))").font(.geist(14, .medium))
                    } else {
                        Button { router.open(.account(a, preset: nil)) } label: {
                            Text("Minimum \(L.money.f(cs.minDue)) · Set the due day").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                                .frame(minHeight: 32).contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                    }
                    M2Note(minOnly, color: cs.minOnly.never ? Tok.hot : Tok.sub)
                    M2Note("Interest next month if you pay only the minimum: \(L.money.f(cs.interestIfMin))")
                    if cs.billedThisCycle > 0.005 {
                        M2Note("The minimum includes \(L.money.f(cs.billedThisCycle)) of plan installments, due in full.")
                    }
                }
            } else {
                M2Note(anyActive ? "Nothing on the card’s balance. The plans bill themselves each month." : "Nothing owed on this card.")
            }
            cardPlans(a, plans, L)
            if cs.owedOnCard > 0 {
                FlowRow(spacing: 8) {
                    GlowButton("Pay in full", kind: .primary, compact: true) { payCard(a, cs.owedOnCard, L) }
                    GlowButton("Pay minimum", kind: .glass, compact: true) { payCard(a, cs.minDue, L) }
                    GlowButton("Other amount", kind: .glass, compact: true) { payCard(a, nil, L) }
                }
                .padding(.top, 4)
            }
        }
        .glassCard()
    }

    private func cardPlans(_ a: Account, _ plans: [Debt], _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !plans.isEmpty {
                FieldLabel("Installment plans").padding(.top, 4)
                ForEach(Array(plans.enumerated()), id: \.element.id) { k, p in
                    let ps = L.planState(p)
                    let ratio: Double = ps.closed ? 1 : Double(ps.billed) / Double(max(ps.term, 1))
                    Button { router.open(.loan(p.id)) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            ListRow(title: p.name, sub: m2PlanMeta(ps, L.money), first: k == 0, trailing: {
                                AmountText(text: ps.done ? "" : L.money.f(ps.remaining))
                            })
                            GlowBar(ratio: ratio, height: 4)
                        }
                        .padding(.bottom, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("Installment plan \(p.name)")
                }
            }
            Button { router.open(.planForm(id: nil, acct: a.id)) } label: {
                Text("+ Installment plan").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 40).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Adds a purchase on \(a.name) split into monthly installments")
        }
    }
}
