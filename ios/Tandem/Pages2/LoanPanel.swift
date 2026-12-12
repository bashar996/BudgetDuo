import SwiftUI

// A loan's detail in the side panel: what's owed, the next installment (hold to pay, tap to
// undo), pay extra with what it saves, settle early with the fee, the summary, the schedule
// and the payments made, edit and delete. A card installment plan (kind "cardplan") shows
// its own detail: still to be billed, the next installment Twofold posts, close early, the
// summary, what's been posted and the schedule.
// Electron: desktop/src/panels/{LoanPanel,PlanPanel}.tsx. iPhone: LoanScreens / CardPlanScreens.

/// "AED 1,234.56": two decimals, for installments and the schedule.
func m2Two(_ money: Money, _ x: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    f.minimumFractionDigits = 2
    f.maximumFractionDigits = 2
    let s: String = f.string(from: NSNumber(value: abs(x))) ?? String(format: "%.2f", abs(x))
    return (x < 0 ? "−" : "") + money.currency + " " + s
}

@MainActor
struct LoanPanel: View {
    var id: String
    var body: some View {
        M2LoanDetail(id: id).id(id)
    }
}

@MainActor
private struct M2LoanDetail: View {
    var id: String
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var extra = ""
    @State private var err = ""
    @State private var confirmSettle = false
    @State private var confirmDelete = false
    @State private var confirmClose = false
    /// The installment was paid here with the hold button (tap it again to undo).
    @State private var paidHere = false

    private var me: MacPanel { .loan(id) }

    var body: some View {
        if let L = store.ledger(), let d = L.debts.first(where: { $0.id == id }) {
            if Loans.isPlan(d) {
                planDetail(d, L)
            } else {
                loanDetail(d, L)
            }
        } else {
            PanelFrame(title: "Loan", content: {
                EmptyState(icon: "doc.text", title: "Loan not found",
                           text: "It may still be syncing, or it was deleted here or on the other device. Its payments stay in Activity.",
                           action: (label: "Close", run: { router.panelBack = nil; router.close() }))
            })
        }
    }

    private func editFooter(_ d: Debt) -> some View {
        HStack(spacing: 10) {
            GlowButton("Delete", kind: .danger) { confirmDelete = true }
            GlowButton("Edit", icon: "pencil", kind: .glass, full: true) {
                if Loans.isPlan(d) {
                    router.open(.planForm(id: d.id, acct: nil), back: me)
                } else {
                    router.open(.loanForm(id: d.id), back: me)
                }
            }
        }
    }

    // MARK: Loan

    private func loanDetail(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        let payments = L.loanPayments(d)
        let fee: Double = d.fee ?? 0
        let settleMsg: String = "Pays \(m2Two(L.money, st.settlement)) now from \(L.accountName(d.acct ?? L.mainAccountId)) as an extra payment: the \(L.money.f(st.balance)) still owed"
            + (fee > 0 ? " plus a \(m2Pct(fee))% early-settlement fee." : ".")
        let deleteMsg: String = (L.loanBill(d) == nil ? "" : "Its bill goes too. ")
            + "Its \(payments.count) payment\(payments.count == 1 ? "" : "s") stay in Activity as ordinary expenses."
        return PanelFrame(title: d.name, cap: m2LoanMeta(d), content: {
            loanHero(d, st, L)
            if st.simple { simpleCard(d) }
            if st.balance > 0.005 {
                nextCard(d, st, L)
                extraCard(d, st, L)
            }
            loanSummary(d, st, L)
            if !st.simple {
                let next: Int? = st.balance > 0.005 && st.installmentsPaid < st.schedule.count ? st.schedule[st.installmentsPaid].n : nil
                let agreedEnd: String? = st.schedule.last.map { String($0.date.prefix(7)) }
                let moved: Bool = st.endsYm != nil && agreedEnd != nil && st.endsYm != agreedEnd
                let foot: String = "As agreed with the lender, in \(L.money.currency). Ticked rows are paid"
                    + (moved ? "; with what you’ve paid so far it now ends \(DateKit.monthLabel(st.endsYm ?? "", short: true))." : ".")
                M2Schedule(rows: st.schedule, billed: nil, next: next, today: L.todayIso, money: L.money,
                           title: "Payment schedule", foot: foot)
                    .glassCard(padding: 16, radius: 24)
            }
            paymentsCard(d, payments, L)
        }, footer: {
            editFooter(d)
        })
        .confirmationDialog("Settle \(d.name) early?", isPresented: $confirmSettle, titleVisibility: .visible) {
            Button("Pay \(m2Two(L.money, st.settlement))") {
                store.payLoan(d, amount: st.settlement, part: "extra")
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text(settleMsg)
        }
        .confirmationDialog("Delete \(d.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete loan", role: .destructive) {
                store.deleteLoan(d)
                router.panelBack = nil
                router.close()
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text(deleteMsg)
        }
    }

    private func loanHero(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let done = st.balance <= 0.005
        let term: String = st.simple ? "" : " · " + m2Term(st.termMonths ?? 0)
        return VStack(alignment: .leading, spacing: 8) {
            Text((done ? "Paid off" : "Outstanding") + term).font(.geist(13)).foregroundStyle(Tok.sub)
            BigAmount(currency: L.money.currency, value: L.money.num(st.balance), size: 40, color: done ? Tok.cap : Tok.text)
            if !st.simple {
                GlowBar(ratio: st.progress, height: 8)
                HStack {
                    Text("\(st.installmentsPaid) of \(st.termMonths ?? 0) paid").font(.geist(12, .medium))
                    Spacer()
                    Text("\(Int((st.progress * 100).rounded()))% of \(L.money.f(st.principal)) repaid").font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
        }
        .padding(.bottom, 4)
    }

    private func simpleCard(_ d: Debt) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add the loan details for a full schedule").font(.geist(15, .semibold))
            M2Note("This loan only has a balance and a monthly payment. With the amount borrowed, the term and the first payment date, Twofold works out the schedule, interest and end date the way your lender does.")
            GlowButton("Add details", kind: .primary, compact: true) { router.open(.loanForm(id: d.id), back: me) }
        }
        .glassCard(padding: 16, radius: 24)
    }

    private func undoPay(_ d: Debt) {
        let mine = store.tx.filter { $0.debtId == d.id }
        if let last = mine.max(by: { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }) {
            store.deleteEntry(last)
        }
        paidHere = false
    }

    private func nextCard(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let due = m2DueText(st.nextDue, L)
        let bill = L.loanBill(d)
        let viaBill: Bool = bill != nil && st.nextDue != nil && !(bill?.paid[String((st.nextDue ?? "").prefix(7))] ?? false)
        let amt: Double = viaBill ? (bill?.amt ?? st.installment) : st.installment
        let from: String = "From \(L.accountName(d.acct ?? L.mainAccountId))"
            + (bill.map { ". Also under Bills on the \(m2Ordinal($0.day)); paying either one counts once." } ?? ".")
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Next installment").font(.geist(13)).foregroundStyle(Tok.sub)
                Spacer()
                Text(due.text).font(.geist(13, .medium)).foregroundStyle(due.bad ? Tok.hot : Tok.text)
            }
            Text(m2Two(L.money, st.installment)).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
            M2Note(from)
            HoldButton("Hold to pay \(m2Two(L.money, amt))", doneTitle: "Paid · tap to undo", done: paidHere,
                       kind: .primary, compact: true, full: true,
                       onConfirm: {
                           store.payInstallment(d)
                           paidHere = true
                       },
                       onUndo: { undoPay(d) })
                .accessibilityHint(bill == nil ? "Logs the installment as an expense" : "Marks its bill paid")
        }
        .glassCard(padding: 16, radius: 24)
    }

    private func extraCard(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let amount: Double = max(0, m2Parse(extra) ?? 0)
        let effect = Loans.prepayEffect(d, Ledger.payments(of: d.id, in: L.tx), today: L.todayIso, amount)
        let preview: String
        if amount <= 0 {
            preview = "Paying extra cuts the balance straight away; the installment stays the same. Type an amount to see what it saves."
        } else if effect.interestSaved > 0.5 || effect.monthsSaved > 0 {
            preview = "Saves \(L.money.f(effect.interestSaved)) interest and \(effect.monthsSaved) month\(effect.monthsSaved == 1 ? "" : "s"), keeping the same installment."
        } else {
            preview = "Too small to change the end date or the interest much."
        }
        let fee: Double = d.fee ?? 0
        let settleLine: String = "Settle early: clear it today for \(m2Two(L.money, st.settlement))" + (fee > 0 ? ", fee included." : ".")
        return VStack(alignment: .leading, spacing: 10) {
            Text("Pay extra").font(.geist(16, .semibold))
            HStack(spacing: 8) {
                GlassField(placeholder: "Amount (\(L.money.currency))", text: $extra)
                    .onChange(of: extra) { _, _ in err = "" }
                GlowButton("Pay extra", kind: .primary, compact: true) {
                    guard amount > 0 else { err = "Type the extra amount first."; return }
                    store.payLoan(d, amount: min(amount, m2Cents(st.balance)), part: "extra")
                    extra = ""
                }
            }
            M2Note(preview)
            if amount > st.balance + 0.005 {
                M2Note("That’s more than the \(L.money.f(st.balance)) still owed. Settle early pays it off.", color: Tok.hot)
            }
            if !err.isEmpty { M2Note(err, color: Tok.hot) }
            HStack(spacing: 10) {
                M2Note(settleLine)
                GlowButton("Settle early", kind: .glass, compact: true) { confirmSettle = true }
            }
            .padding(.top, 6)
            .overlay(alignment: .top) { Hairline().offset(y: -4) }
        }
        .glassCard(padding: 16, radius: 24)
    }

    private func loanSummary(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let m = L.money
        let done = st.balance <= 0.005
        let startYm: String? = st.schedule.first.map { String($0.date.prefix(7)) }
        let agreedEnd: String? = st.schedule.last.map { String($0.date.prefix(7)) }
        let fee: Double = d.fee ?? 0
        let changes: [RateChange] = d.rateChanges ?? []
        let changesText: String? = changes.isEmpty || st.rateType != "reducing" ? nil
            : changes.map { "\(m2Pct($0.rate))% from \(DateKit.monthLabel($0.from, short: true))" }.joined(separator: " · ")
        let runs: String? = {
            guard let s = startYm, let e = agreedEnd else { return nil }
            return DateKit.monthLabel(s, short: true) + " → " + DateKit.monthLabel(e, short: true) + " as agreed"
        }()
        let instSub: String? = (d.installment ?? 0) > 0 ? "as on your bank statement" : st.simple ? nil : "worked out from the rate and term"
        let ends: String = done ? "Paid off" : st.endsYm.map { DateKit.monthLabel($0, short: true) } ?? "Not at this pace"
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Summary").padding(.bottom, 4)
            if !st.simple {
                M2KV(k: "Borrowed", v: m.f(st.principal), sub: startYm.map { "first installment " + DateKit.monthLabel($0, short: true) }, first: true)
            }
            M2KV(k: "Outstanding", v: m2Two(m, st.balance), first: st.simple)
            M2KV(k: "Installment", v: m2Two(m, st.installment) + " a month", sub: instSub)
            M2KV(k: "Rate", v: m2RateText(d, st, L.todayIso), sub: changesText)
            if !st.simple {
                M2KV(k: "Term", v: m2Term(st.termMonths ?? 0), sub: runs)
            }
            Group {
                M2KV(k: "Ends", v: ends, sub: done ? nil : "\(st.installmentsLeft) installments to go")
                M2KV(k: "Interest paid", v: m.f(st.interestPaid))
                M2KV(k: "Interest to go", v: m.f(st.interestLeft), sub: st.simple ? nil : "\(m.f(st.totalInterest)) over the whole loan")
                M2KV(k: "Total left to pay", v: m.f(st.totalLeft))
                if !done {
                    M2KV(k: "Settle today", v: m2Two(m, st.settlement),
                         sub: fee > 0 ? "includes a \(m2Pct(fee))% early-settlement fee" : "no early-settlement fee")
                }
            }
        }
        .glassCard(padding: 16, radius: 24)
    }

    private func paymentsCard(_ d: Debt, _ payments: [Tx], _ L: Ledger) -> some View {
        let total: Double = payments.reduce(0) { $0 + $1.amt }
        let before: Int = d.paidBefore ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Cap("Payments made")
                Spacer()
                if !payments.isEmpty {
                    Text("\(L.money.f(total)) in Twofold").font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            ForEach(Array(payments.enumerated()), id: \.element.id) { k, t in
                M2EntryRow(tx: t, L: L, first: k == 0, back: me)
            }
            if payments.isEmpty {
                M2Note("No payments logged yet. Pay an installment here or from Bills.").padding(.vertical, 6)
            } else {
                M2Note("Click a payment to edit it; right-click to delete it.").padding(.top, 6)
            }
            if before > 0 {
                M2Note("Plus \(before) installment\(before == 1 ? "" : "s") paid before the loan was added.")
            }
        }
        .glassCard(padding: 16, radius: 24)
    }

    // MARK: Card installment plan

    private func planDetail(_ p: Debt, _ L: Ledger) -> some View {
        let ps = L.planState(p)
        let card: String = L.accountName(p.acct)
        let payments = L.loanPayments(p)
        let fee: Double = p.fee ?? 0
        let what: String = fee > 0 ? "the \(L.money.f(ps.remaining)) still to be billed plus a \(m2Pct(fee))% early-closure fee"
            : "the \(L.money.f(ps.remaining)) still to be billed"
        let closeMsg: String = "Posts \(m2Two(L.money, ps.settlement)) on \(card) now (\(what)) and stops the installments."
        let n = payments.count
        let deleteMsg: String = (n == 1 ? "Its 1 entry stays" : "Its \(n) entries stay") + " on \(card) as ordinary expenses, and nothing more is billed."
        let rows = ps.st.schedule
        let next: Int? = ps.done ? nil : rows.first(where: { $0.n > ps.billed })?.n
        return PanelFrame(title: p.name, cap: "Installment plan on \(card)", content: {
            planHero(p, ps, L, card)
            if let nx = ps.next { planNextCard(p, nx, ps, L, card) }
            planActions(p, ps, L)
            planSummary(p, ps, L)
            postedCard(p, ps, payments, L, card)
            M2Schedule(rows: rows, billed: ps.billed, next: next, today: L.todayIso, money: L.money, title: "Installments",
                       foot: "In \(L.money.currency). Ticked rows are billed on the card" + (ps.closed ? "; the plan was closed early." : "."))
                .glassCard(padding: 16, radius: 24)
        }, footer: {
            editFooter(p)
        })
        .confirmationDialog("Close \(p.name) early?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Post \(m2Two(L.money, ps.settlement)) on \(card)") { _ = store.closePlan(p) }
            Button("Not now", role: .cancel) {}
        } message: {
            Text(closeMsg)
        }
        .confirmationDialog("Delete \(p.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete plan", role: .destructive) {
                store.deleteLoan(p)
                router.panelBack = nil
                router.close()
            }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text(deleteMsg)
        }
    }

    private func planHero(_ p: Debt, _ ps: PlanState, _ L: Ledger, _ card: String) -> some View {
        let label: String = ps.closed ? "Closed early" : ps.done ? "All billed" : "Still to be billed"
        let ratio: Double = ps.closed ? 1 : Double(ps.billed) / Double(max(ps.term, 1))
        return VStack(alignment: .leading, spacing: 8) {
            Text(label + " · " + m2Term(ps.term)).font(.geist(13)).foregroundStyle(Tok.sub)
            BigAmount(currency: L.money.currency, value: L.money.num(ps.remaining), size: 40, color: ps.done ? Tok.cap : Tok.text)
            GlowBar(ratio: ratio, height: 8)
            Text("\(ps.billed) of \(ps.term) billed · \(L.money.f(ps.st.principal)) in all").font(.geist(12, .medium))
        }
        .padding(.bottom, 4)
    }

    private func planNextCard(_ p: Debt, _ next: PlanInstallment, _ ps: PlanState, _ L: Ledger, _ card: String) -> some View {
        let day = Int(next.date.suffix(2)) ?? 1
        let catName = L.categoryName(m2PlanCategory(p, L))
        return VStack(alignment: .leading, spacing: 6) {
            Text("Next: installment \(next.n) of \(ps.term)").font(.geist(13)).foregroundStyle(Tok.sub)
            Text("\(m2Two(L.money, next.amt)) on \(DateKit.dateLabel(next.date))").font(.geist(20, .semibold))
                .fixedSize(horizontal: false, vertical: true)
            M2Note("Twofold posts it on \(card) on the \(m2Ordinal(day)), under \(catName), so each month’s budget counts one installment.")
        }
        .glassCard(padding: 16, radius: 24)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func planActions(_ p: Debt, _ ps: PlanState, _ L: Ledger) -> some View {
        let fee: Double = p.fee ?? 0
        if ps.done {
            M2Note(ps.closed ? "Closed early. Nothing more is billed." : "Every installment is billed. Nothing more to post.", color: Tok.text)
        } else {
            HStack(spacing: 10) {
                M2Note("Close early: everything left goes on the card at once, \(m2Two(L.money, ps.settlement))" + (fee > 0 ? ", fee included." : "."))
                GlowButton("Close early", kind: .glass, compact: true) { confirmClose = true }
                    .accessibilityHint("Asks before posting what’s left on the card")
            }
            .glassCard(padding: 16, radius: 24)
        }
    }

    private func planSummary(_ p: Debt, _ ps: PlanState, _ L: Ledger) -> some View {
        let st = ps.st
        let m = L.money
        let startYm: String? = st.schedule.first.map { String($0.date.prefix(7)) }
        let catName = L.categoryName(m2PlanCategory(p, L))
        let fee: Double = p.fee ?? 0
        let procFee: Double = p.procFee ?? 0
        var runs: String?
        if let s = startYm, let e = ps.endsYm {
            runs = DateKit.monthLabel(s, short: true) + " → " + DateKit.monthLabel(e, short: true)
        }
        let runsText = runs
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Summary").padding(.bottom, 4)
            M2KV(k: "Bought for", v: m.f(st.principal), sub: startYm.map { "first installment " + DateKit.monthLabel($0, short: true) }, first: true)
            M2KV(k: "Still to be billed", v: m2Two(m, ps.remaining), sub: ps.done ? nil : "held against the card’s limit")
            M2KV(k: "Installment", v: m2Two(m, st.installment) + " a month", sub: catName)
            M2KV(k: "Rate", v: m2PlanRate(p, st, L.todayIso))
            M2KV(k: "Term", v: m2Term(ps.term), sub: runsText)
            if st.totalInterest > 0.005 {
                M2KV(k: "Interest", v: m.f(st.totalInterest), sub: "over the whole plan")
            }
            if procFee > 0 {
                M2KV(k: "Processing fee", v: m2Two(m, procFee), sub: "posted once, when the plan was added")
            }
            if !ps.done {
                M2KV(k: "Close today", v: m2Two(m, ps.settlement),
                     sub: fee > 0 ? "includes a \(m2Pct(fee))% early-closure fee" : "no early-closure fee")
            }
        }
        .glassCard(padding: 16, radius: 24)
    }

    private func postedCard(_ p: Debt, _ ps: PlanState, _ payments: [Tx], _ L: Ledger, _ card: String) -> some View {
        let total: Double = payments.reduce(0) { $0 + $1.amt }
        let before: Int = p.paidBefore ?? 0
        let postedHere: Int = payments.filter { ($0.debtPart ?? "installment") == "installment" }.count
        var foot: String = before > 0 ? "Plus \(before) billed before the plan was added. " : ""
        if ps.billed - before > postedHere { foot += "A deleted installment isn’t posted again." }
        let note = foot
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Cap("Posted on \(card)")
                Spacer()
                if !payments.isEmpty {
                    Text(m2Two(L.money, total)).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            ForEach(Array(payments.enumerated()), id: \.element.id) { k, t in
                M2EntryRow(tx: t, L: L, first: k == 0, back: me)
            }
            if payments.isEmpty {
                M2Note("Nothing posted yet. Each installment is posted on the card on its date.").padding(.vertical, 6)
            }
            if !note.isEmpty { M2Note(note).padding(.top, 6) }
        }
        .glassCard(padding: 16, radius: 24)
    }
}

/// The schedule as agreed: paid (or billed) rows ticked, the next one lit, overdue ones in red.
/// A card plan passes `billed`: rows up to it are ticked and none are overdue.
@MainActor
private struct M2Schedule: View {
    var rows: [ScheduleRow]
    var billed: Int?
    var next: Int?
    var today: String
    var money: Money
    var title: String
    var foot: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Cap(title)
                Spacer()
                Text("\(rows.count) installment\(rows.count == 1 ? "" : "s")").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            if rows.isEmpty {
                M2Note("Nothing left to schedule.")
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { r in row(r).id(r.n) }
                        }
                    }
                    .frame(height: min(CGFloat(rows.count) * 56, 336))
                    .onAppear {
                        if let next { proxy.scrollTo(max(1, next - 1), anchor: .top) }
                    }
                }
            }
            M2Note(foot)
        }
    }

    private func isPaid(_ r: ScheduleRow) -> Bool {
        if let billed { return r.n <= billed }
        return r.paid
    }

    private func row(_ r: ScheduleRow) -> some View {
        let paid = isPaid(r)
        let isNext = r.n == next
        let late: Bool = billed == nil && !paid && r.date < today
        let state: String = paid ? (billed == nil ? "Paid" : "Billed") : late ? "Overdue" : isNext ? "Next" : ""
        return HStack(spacing: 10) {
            Text(paid ? "✓" : "\(r.n)").font(.geist(12, .semibold))
                .foregroundStyle(paid || isNext ? Tok.onLit : Tok.text)
                .frame(width: 32, height: 32)
                .background {
                    let s = RoundedRectangle(cornerRadius: 10, style: .continuous)
                    if paid || isNext {
                        s.fill(Tok.litGradient)
                    } else {
                        s.fill(Tok.glassGradient).overlay(s.strokeBorder(Tok.stroke, lineWidth: 1))
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(DateKit.dateLabel(r.date) + (isNext ? " · next" : "")).font(.geist(13, .medium)).lineLimit(1)
                Text("Interest \(money.f(r.interest)) · principal \(money.f(r.principal))")
                    .font(.geist(11)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(m2Two(money, r.payment)).font(.geist(13, .medium))
                Text("Left \(money.f(r.balance))").font(.geist(11)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).fixedSize()
        }
        .foregroundStyle(late ? Tok.hot : Tok.text)
        .padding(.horizontal, 8)
        .frame(height: 56)
        .background {
            if isNext {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tok.cap.opacity(0.13))
            }
        }
        .overlay(alignment: .bottom) { if !isNext { Hairline() } }
        .opacity(paid ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(state)
    }
}
