import SwiftUI

/// A rate with up to two decimals: "3.5", "12", "6.25".
func pctText(_ x: Double) -> String {
    var s = String(format: "%.2f", x)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s
}

/// "3.5% flat ≈ 6.6% reducing" or "4.25% interest".
func rateText(_ st: LoanState) -> String {
    st.rateType == "flat"
        ? "\(pctText(st.rate))% flat ≈ \(String(format: "%.1f", st.effectiveRate))% reducing"
        : "\(pctText(st.rate))% interest"
}

/// "12 of 60 paid · ends Mar 2030"
func loanProgressText(_ st: LoanState) -> String {
    if st.balance <= 0.005 { return "All repaid" }
    let ends = st.endsYm.map { "ends " + DateKit.monthLabel($0, short: true) } ?? "not paid off at this rate"
    if let term = st.termMonths { return "\(st.installmentsPaid) of \(term) paid · \(ends)" }
    return "\(Int((st.progress * 100).rounded()))% repaid · \(ends)"
}

/// "60 months (5 years)"
func termText(_ n: Int) -> String {
    let y = n / 12, m = n % 12
    var parts: [String] = []
    if y > 0 { parts.append("\(y) year" + (y == 1 ? "" : "s")) }
    if m > 0 { parts.append("\(m) month" + (m == 1 ? "" : "s")) }
    return y > 0 ? "\(n) months (\(parts.joined(separator: " ")))" : "\(n) month" + (n == 1 ? "" : "s")
}

/// 1250 → "1250", 12.5 → "12.50" (what the loan form shows in its fields).
private func loanFieldNumber(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(format: "%.2f", x) }

// MARK: Pieces shared by the loan and card plan screens

/// A soft one- or two-line note inside a card (empty lists, hints).
struct PlanSoftNote: View {
    var text: String
    var color: Color = Tok.sub
    init(_ text: String, color: Color = Tok.sub) { self.text = text; self.color = color }
    var body: some View {
        Text(text).font(.geist(13)).foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
    }
}

/// Hold to pay a loan's next installment (the loan's bill when it has one, else a loan
/// payment). Done = an installment was paid this month and none is overdue; tapping the done
/// state deletes that payment (with Undo; a bill payment marks its bill unpaid again).
@MainActor
struct LoanHoldPay: View {
    var loan: Debt
    var ledger: Ledger
    var compact = true
    var full = false
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let st = ledger.loanState(loan)
        let paid: Tx? = LoanHoldPay.paidThisMonth(loan, ledger)
        let amount: String = ledger.money.f(st.installment)
        let late: Bool = st.nextDue.map { ledger.daysUntil($0) < 0 } ?? false
        HoldButton(compact ? "Hold to pay" : "Hold to pay \(amount)",
                   doneTitle: compact ? "Paid" : "Paid this month",
                   done: paid != nil,
                   kind: compact ? .glass : .primary,
                   compact: compact, full: full, pulse: late,
                   voiceLabel: "Pay \(loan.name)",
                   onConfirm: { store.payInstallment(loan) },
                   onUndo: {
                       if let t = paid { router.delete(t, store) }
                   })
    }

    /// The installment paid this calendar month (by its date or when it was logged), unless
    /// an installment is still overdue.
    static func paidThisMonth(_ d: Debt, _ L: Ledger) -> Tx? {
        let st = L.loanState(d)
        if let next = st.nextDue, L.daysUntil(next) < 0 { return nil }
        let ym = L.calendarYm
        let mine: [Tx] = L.loanPayments(d).filter { (t: Tx) -> Bool in
            guard t.debtPart != "extra" && t.debtPart != "fee" else { return false }
            let logged: String = t.createdAt.map { DateKit.ym($0) } ?? ""
            return t.month == ym || logged == ym
        }
        return mine.max { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }
}

/// One line of a summary card: label on the left, value (and a soft note) on the right.
struct LoanFactRow: View {
    var label: String
    var value: String
    var note: String? = nil
    var first = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label).font(.geist(14)).foregroundStyle(Tok.sub)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 1) {
                Text(value).font(.geist(14, .medium)).foregroundStyle(Tok.text).multilineTextAlignment(.trailing)
                if let note {
                    Text(note).font(.geist(12)).foregroundStyle(Tok.sub).multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .accessibilityElement(children: .combine)
    }
}

/// The schedule in its own short scroll area (rows keep their scaled height), scrolled to
/// the row before the next one.
struct LoanScheduleList: View {
    var rows: [ScheduleRow]
    var paid: (ScheduleRow) -> Bool
    var next: Int?
    var rowHeight: CGFloat
    var money: Money
    /// "Paid" or "Billed" (VoiceOver).
    var paidWord: String

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { r in
                        LoanScheduleLine(row: r, paid: paid(r), isNext: r.n == next, money: money, paidWord: paidWord)
                            .frame(height: rowHeight)
                            .id(r.n)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: min(CGFloat(rows.count) * rowHeight, 420))
            .onAppear {
                if let next { proxy.scrollTo(max(1, next - 1), anchor: .top) }
            }
        }
    }
}

/// One row of a schedule: number (✓ once paid), date, interest and principal, payment and
/// what's left after it.
struct LoanScheduleLine: View {
    var row: ScheduleRow
    var paid: Bool
    var isNext: Bool
    var money: Money
    var paidWord: String

    var body: some View {
        HStack(spacing: 10) {
            Text(paid ? "✓" : "\(row.n)").font(.geist(13, .semibold))
                .foregroundStyle(paid || isNext ? Tok.onLit : Tok.text)
                .frame(width: 34, height: 34)
                .background { tile }
            VStack(alignment: .leading, spacing: 1) {
                Text(DateKit.dateLabel(row.date) + (isNext ? " · next" : "")).font(.geist(14, .medium))
                    .foregroundStyle(Tok.text).lineLimit(1)
                Text("Interest \(money.f(row.interest)) · principal \(money.f(row.principal))")
                    .font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(money.f(row.payment)).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                Text("Left \(money.f(row.balance))").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 6)
        .frame(maxHeight: .infinity)
        .background {
            if isNext {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tok.cap.opacity(0.13))
            }
        }
        .overlay(alignment: .bottom) { if !isNext { Hairline() } }
        .opacity(paid ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(paid ? paidWord : isNext ? "Next" : ""))
    }

    @ViewBuilder private var tile: some View {
        let s = RoundedRectangle(cornerRadius: 10, style: .continuous)
        if paid {
            s.fill(Tok.litGradient)
        } else if isNext {
            s.fill(Tok.accentGradient)
        } else {
            s.fill(Tok.glassGradient).overlay(s.strokeBorder(Tok.stroke, lineWidth: 1))
        }
    }
}

// MARK: Loan page (Route.loan)

/// A loan or card installment plan on its own page (Debt › a loan, Accounts › a plan, or a
/// new plan just saved). Goes back by itself when the loan is deleted here, in its form or
/// on the other phone.
@MainActor
struct LoanPage: View {
    var id: String
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        Group {
            if let L = store.ledger(), let d = L.debts.first(where: { $0.id == id }) {
                if Loans.isPlan(d) {
                    PlanDetailView(plan: d, ledger: L)
                } else {
                    LoanDetailView(id: id)
                }
            } else {
                Page(title: "Loan", route: .loan(id)) {
                    EmptyState(icon: "trash", title: "This loan has been deleted",
                               text: "Payments already logged stay in Activity.")
                        .glassCard()
                }
            }
        }
        .onChange(of: store.debts.contains(where: { $0.id == id })) { _, exists in
            if !exists && router.path.last == Route.loan(id) { router.back() }
        }
    }
}

// MARK: Loan detail

/// One loan: what's owed, the next installment (hold to pay), extra payment with its effect,
/// settle early (fee included), edit and delete, the summary, the schedule and the payments.
/// On its own it fills a page (half and half when wide); `embedded` puts it in Debt's right
/// column with a small title instead of a page.
@MainActor
struct LoanDetailView: View {
    var id: String
    /// In Debt's right column (open Duo): no page of its own.
    var embedded = false
    /// Schedule row height; grows with the text size so rows aren't clipped.
    @ScaledMetric(relativeTo: .body) private var scheduleRowHeight: CGFloat = 60
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var extraOpen = false
    @State private var extra = ""
    @State private var confirmSettle = false
    @State private var confirmDelete = false

    var body: some View {
        if let L = store.ledger() {
            if let d = L.debts.first(where: { $0.id == id }) {
                // A card installment plan has its own screen (no Pay; it bills itself).
                if Loans.isPlan(d) {
                    PlanDetailView(plan: d, ledger: L, embedded: embedded)
                } else {
                    detail(d, L)
                }
            } else {
                gone
            }
        }
    }

    @ViewBuilder private var gone: some View {
        if embedded {
            EmptyState(icon: "trash", title: "This loan has been deleted", text: "Payments already logged stay in Activity.")
                .glassCard()
        } else {
            Page(title: "Loan", route: .loan(id)) {
                EmptyState(icon: "trash", title: "This loan has been deleted", text: "Payments already logged stay in Activity.")
                    .glassCard()
            }
        }
    }

    private func detail(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        return layout(d, st, L)
            .confirmationDialog("Settle \(d.name) early?", isPresented: $confirmSettle, titleVisibility: .visible) {
                Button("Pay \(L.money.f(st.settlement))") { store.payLoan(d, amount: st.settlement, part: "extra") }
            } message: {
                Text(settleMessage(d, st, L))
            }
            .confirmationDialog("Delete \(d.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete loan", role: .destructive) { store.deleteLoan(d) }
            } message: {
                Text(L.loanBill(d) == nil ? "Payments already logged stay in Activity."
                     : "Its bill goes too. Payments already logged stay in Activity.")
            }
    }

    @ViewBuilder
    private func layout(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        if embedded {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Cap(d.kindLabel)
                    Text(d.name).font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, 4)
                leftColumn(d, st, L)
                rightColumn(d, st, L)
            }
        } else {
            Page(title: d.name, cap: d.kindLabel, route: .loan(id)) {
                TwoUp {
                    leftColumn(d, st, L)
                } right: {
                    rightColumn(d, st, L)
                }
            }
        }
    }

    @ViewBuilder
    private func leftColumn(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        hero(d, st, L).rise(0)
        actions(d, st, L).rise(1)
        summary(d, st, L).rise(2)
    }

    @ViewBuilder
    private func rightColumn(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        scheduleCard(st, L).rise(3)
        paymentsCard(d, L).rise(4)
    }

    // MARK: Hero

    private func hero(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let parts: [String?] = [d.lender, d.kindLabel, rateText(st)]
        let meta: String = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Outstanding")
            BigAmount(currency: L.money.currency, value: L.money.num(st.balance)).padding(.top, 6)
            Text(meta).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
            GlowBar(ratio: st.progress).padding(.top, 14)
            Text(loanProgressText(st)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
        }
        .glassCard()
    }

    // MARK: Actions

    private func actions(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let done = st.balance <= 0.005
        let viaBill: String = L.loanBill(d) == nil ? "Logs the installment as an expense." : "Marks its bill paid."
        let openWord: String = extraOpen ? "Open" : "Closed"
        return VStack(alignment: .leading, spacing: 12) {
            if st.simple {
                Button { router.form = .debt(d) } label: {
                    Text("Add the loan details for a full schedule").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
            if let next = st.nextDue {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Cap("Next installment")
                        Text("\(DateKit.dateLabel(next)) · \(L.dueStatus(next))").font(.geist(16, .medium))
                            .foregroundStyle(L.daysUntil(next) < 0 ? Tok.hot : Tok.text)
                    }
                    Spacer(minLength: 8)
                    Text(L.money.f(st.installment)).font(.geist(19, .medium)).tracking(em: -0.02, size: 19)
                        .foregroundStyle(Tok.text)
                }
                .accessibilityElement(children: .combine)
            }
            if done {
                Text("Paid off. Nothing more to pay.").font(.geist(15, .medium)).foregroundStyle(Tok.text).padding(.vertical, 6)
            } else {
                LoanHoldPay(loan: d, ledger: L, compact: false, full: true)
                Text(viaBill + " Tap it again to undo.").font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    GlowButton("Extra payment", icon: extraOpen ? "chevron.up" : "plus", compact: true, full: true) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen.toggle() }
                    }
                    .accessibilityValue(Text(openWord))
                    GlowButton("Settle early", compact: true, full: true) { confirmSettle = true }
                        .accessibilityHint("Asks before paying off what’s left")
                }
                if extraOpen { extraPanel(d, st, L) }
            }
            HStack(spacing: 8) {
                GlowButton("Edit", icon: "pencil", compact: true, full: true) { router.form = .debt(d) }
                GlowButton("Delete", icon: "trash", kind: .danger, compact: true, full: true) { confirmDelete = true }
            }
            .padding(.top, 2)
        }
        .glassCard()
    }

    private func extraPanel(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let amount = max(0, parseAmount(extra) ?? 0)
        let effect = Loans.prepayEffect(d, Ledger.payments(of: d.id, in: L.tx), today: L.todayIso, amount)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Extra payment (\(L.money.currency))").font(.geist(13)).foregroundStyle(Tok.sub)
            TextField("", text: $extra, prompt: Text("0").foregroundStyle(Tok.sub))
                .font(.geist(16, .medium)).foregroundStyle(Tok.text)
                .keyboardType(.decimalPad)
                .glassField()
                .keyboardDoneBar()
                .accessibilityLabel("Extra payment")
            Text(amount > 0 ? previewText(effect, L) : "Goes straight off what you owe; the installment stays the same.")
                .font(.geist(13, .medium)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
            if amount > st.balance + 0.005 {
                Text("That’s more than the \(L.money.f(st.balance)) still owed. Settle early pays it off.")
                    .font(.geist(13)).foregroundStyle(Tok.hot)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GlowButton(amount > 0 ? "Pay \(L.money.f(amount)) extra" : "Pay extra", kind: .primary, full: true) {
                store.payLoan(d, amount: amount, part: "extra")
                extra = ""
                withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen = false }
            }
            .disabled(amount <= 0)
            .padding(.top, 4)
        }
        .padding(14)
        .background(shape.fill(Tok.field).overlay(shape.strokeBorder(Tok.fieldBorder, lineWidth: 1)))
    }

    /// "Saves AED 1,200 interest and 3 months"
    private func previewText(_ e: PrepayEffect, _ L: Ledger) -> String {
        "Saves \(L.money.f(e.interestSaved)) interest and \(e.monthsSaved) month" + (e.monthsSaved == 1 ? "" : "s")
    }

    private func settleMessage(_ d: Debt, _ st: LoanState, _ L: Ledger) -> String {
        let fee = d.fee ?? 0
        return "Pays \(L.money.f(st.settlement)) now as an extra payment: the \(L.money.f(st.balance)) still owed"
            + (fee > 0 ? " plus a \(pctText(fee))% early-settlement fee." : ".")
    }

    // MARK: Summary

    private func summary(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let start = st.schedule.first.map { DateKit.monthLabel(String($0.date.prefix(7)), short: true) } ?? "—"
        let endYm = st.endsYm ?? st.schedule.last.map { String($0.date.prefix(7)) }
        let end = endYm.map { DateKit.monthLabel($0, short: true) } ?? "—"
        let fee = d.fee ?? 0
        let rateNow = Loans.rateAt(d, L.calendarYm)
        var rows: [(String, String)] = [
            ("Borrowed", L.money.f(st.principal)),
            ("Outstanding", L.money.f(st.balance)),
            ("Installment", "\(L.money.f(st.installment)) / month"),
            ("Rate", rateText(st)),
        ]
        if !(d.rateChanges ?? []).isEmpty && rateNow != st.rate { rows.append(("Rate now", "\(pctText(rateNow))%")) }
        rows += [
            ("Term", st.termMonths.map(termText) ?? "Not set"),
            ("Runs", "\(start) → \(end)"),
            ("Interest paid", L.money.f(st.interestPaid)),
            ("Interest to go", L.money.f(st.interestLeft)),
            ("Total left to pay", L.money.f(st.totalLeft)),
            ("Settle today", L.money.f(st.settlement) + (fee > 0 ? " incl. \(pctText(fee))% fee" : "")),
        ]
        let list = rows
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Summary").padding(.bottom, 4)
            ForEach(Array(list.enumerated()), id: \.offset) { k, r in
                LoanFactRow(label: r.0, value: r.1, first: k == 0)
            }
        }
        .glassCard(padding: 18)
    }

    // MARK: Schedule

    private func scheduleCard(_ st: LoanState, _ L: Ledger) -> some View {
        let rows = st.schedule
        let next: Int? = st.balance > 0.005 && st.installmentsPaid < rows.count ? rows[st.installmentsPaid].n : nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Cap("Schedule")
                Spacer(minLength: 8)
                Text("\(rows.count) payment\(rows.count == 1 ? "" : "s") · ✓ paid").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            if st.simple {
                PlanSoftNote("Estimated from the balance and monthly payment. Add the loan details for the bank’s schedule.")
            }
            if rows.isEmpty {
                PlanSoftNote("Nothing left to schedule.")
            } else {
                LoanScheduleList(rows: rows, paid: { $0.paid }, next: next, rowHeight: scheduleRowHeight,
                                 money: L.money, paidWord: "Paid")
                    .padding(.top, 8)
            }
        }
        .glassCard(padding: 18)
    }

    // MARK: Payments

    private func paymentsCard(_ d: Debt, _ L: Ledger) -> some View {
        let list = L.loanPayments(d)
        let total: Double = list.reduce(0.0) { $0 + $1.amt }
        let before = d.paidBefore ?? 0
        let emptyText: String = before > 0
            ? "No payments logged in Twofold yet (\(before) were paid before)."
            : "No payments logged yet."
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Cap("Payments made")
                Spacer(minLength: 8)
                Text(L.money.f(total)).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .padding(.bottom, 4)
            ForEach(Array(list.enumerated()), id: \.element.id) { k, t in
                EntryButton(tx: t, ledger: L, first: k == 0)
            }
            if list.isEmpty {
                PlanSoftNote(emptyText)
            } else {
                Text("Tap a payment to edit it; touch and hold to delete it.").font(.geist(12)).foregroundStyle(Tok.sub)
                    .padding(.top, 10)
            }
        }
        .glassCard(padding: 18)
    }
}

// MARK: Loan form

@MainActor
struct LoanForm: View {
    var editing: Debt?
    @Environment(HouseholdStore.self) private var store
    @State private var name = ""
    @State private var kind = "personal"
    @State private var lender = ""
    @State private var principal = ""
    @State private var rate = ""
    @State private var rateType = "reducing"
    @State private var years = ""
    @State private var months = ""
    @State private var firstDue = Date()
    @State private var installment = ""
    @State private var paidBefore = ""
    @State private var acct = ""
    @State private var showInBills = false
    @State private var fee = ""
    @State private var changes: [RateChangeRow] = []
    @State private var loaded = false

    private struct RateChangeRow: Identifiable {
        let id = UUID()
        /// "yyyy-MM"
        var from: String
        var rate: String
    }

    private static let kinds: [(String, String)] = [
        ("personal", "Personal"), ("car", "Car"), ("mortgage", "Mortgage"), ("student", "Student"), ("other", "Other"),
    ]

    private var term: Int {
        let y = Int(years.trimmingCharacters(in: .whitespaces)) ?? 0
        let m = Int(months.trimmingCharacters(in: .whitespaces)) ?? 0
        return max(0, y) * 12 + max(0, m)
    }

    private var canSave: Bool {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if (parseAmount(principal) ?? 0) > 0 && term > 0 { return true }
        // An older simple loan can be renamed or moved without adding the full details.
        if let e = editing, Loans.isSimple(e), (parseAmount(principal) ?? 0) <= 0, term == 0 { return true }
        return false
    }

    var body: some View {
        let L = store.ledger()
        let cur = L?.money.currency ?? ""
        let d = draft()
        FormSheetFrame(kicker: editing == nil ? "New loan" : "Edit loan", title: name.isEmpty ? "Loan" : name,
                       canSave: canSave, onSave: save,
                       onDelete: editing.map { loan in { store.deleteLoan(loan) } },
                       deleteMessage: "Payments already logged stay in Activity. A bill for it goes too.") {
            Group {
                FormLabel("Name")
                CreamField(placeholder: "e.g. Car loan", text: $name)
                FormLabel("Kind").padding(.top, 16)
                FlowRow(spacing: 6) {
                    ForEach(Self.kinds, id: \.0) { k in CreamChip(label: k.1, on: kind == k.0) { kind = k.0 } }
                }
                FormLabel("Lender").padding(.top, 16)
                CreamField(placeholder: "Optional", text: $lender)
                FormLabel("Amount borrowed (\(cur))").padding(.top, 16)
                CreamField(placeholder: "0", text: $principal, keyboard: .decimalPad)
            }

            Group {
                FormLabel("Interest rate (% a year)").padding(.top, 16)
                CreamField(placeholder: "0", text: $rate, keyboard: .decimalPad)
                HStack(spacing: 6) {
                    CreamChip(label: "Reducing balance", on: rateType == "reducing") { rateType = "reducing" }
                    CreamChip(label: "Flat", on: rateType == "flat") { rateType = "flat" }
                }
                .padding(.top, 8)
                hint(rateHint(d))

                FormLabel("Term").padding(.top, 16)
                HStack(spacing: 10) {
                    CreamField(placeholder: "Years", text: $years, keyboard: .numberPad)
                    CreamField(placeholder: "Months", text: $months, keyboard: .numberPad)
                }
                hint(term > 0 ? "\(termText(term)) in all" : "Years and months, or just months.")
                FormLabel("Installments already paid").padding(.top, 16)
                CreamField(placeholder: "0", text: $paidBefore, keyboard: .numberPad)
                // The date asked for is installment (already paid + 1): the next one, paid in Twofold.
                DatePicker(selection: $firstDue, displayedComponents: .date) {
                    Text(paidN > 0 ? "Installment \(paidN + 1) due (your next)" : "First installment due")
                        .font(.geist(15)).foregroundStyle(Tok.text)
                }
                .tint(Tok.cap)
                .frame(minHeight: 44)
                .padding(.top, 12)
            }

            Group {
                FormLabel("Installment").padding(.top, 16)
                CreamField(placeholder: calculatedPlaceholder(d, L), text: $installment, keyboard: .decimalPad)
                hint("Leave it empty to use the calculated figure, or enter it as on your bank statement.")
                FormLabel("Pays from").padding(.top, 16)
                FlowRow(spacing: 6) {
                    ForEach(payFrom(L)) { a in CreamChip(label: a.name, on: acct == a.id) { acct = a.id } }
                }
                SwitchRow(title: "Show installments in Bills",
                          sub: "A monthly bill on day \(DateKit.day(firstDue)); paying it logs the installment.",
                          isOn: $showInBills, first: true)
                    .padding(.top, 12)
                FormLabel("Early settlement fee (%)").padding(.top, 16)
                CreamField(placeholder: "0", text: $fee, keyboard: .decimalPad)
            }

            if rateType == "reducing" { rateChanges(d) }

            summaryLine(d, L)
                .padding(.top, 20)
        }
        .presentationDetents([.large])
        .onAppear(perform: load)
    }

    // MARK: Pieces

    private func hint(_ text: String) -> some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 6)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func payFrom(_ L: Ledger?) -> [Account] {
        (L?.accounts ?? []).filter { $0.type != .card && $0.type != .invest }
    }

    private func rateHint(_ d: Debt) -> String {
        if rateType == "flat" {
            let r = d.rate ?? 0
            if r > 0 && term > 0 {
                return "Interest on the full amount for the whole term: about \(String(format: "%.1f", Loans.flatToReducing(r, term)))% on a reducing balance."
            }
            return "Interest on the full amount for the whole term."
        }
        return "Interest on what’s still owed, as most banks charge."
    }

    private func calculatedPlaceholder(_ d: Debt, _ L: Ledger?) -> String {
        var calc = d
        calc.installment = nil
        guard let L, !Loans.isSimple(calc) else { return "Calculated" }
        return "\(L.money.f(Loans.installmentOf(calc))) calculated"
    }

    @ViewBuilder
    private func rateChanges(_ d: Debt) -> some View {
        FormLabel("Rate changes").padding(.top, 16)
        ForEach($changes) { $c in
            HStack(spacing: 6) {
                HStack(spacing: 0) {
                    Button { $c.wrappedValue.from = DateKit.addMonths(c.from, -1) } label: {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Tok.text).frame(width: 34, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Earlier month")
                    Text(DateKit.monthLabel(c.from, short: true)).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                    Button { $c.wrappedValue.from = DateKit.addMonths(c.from, 1) } label: {
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Tok.text).frame(width: 34, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Later month")
                }
                .buttonStyle(.press)
                CreamField(placeholder: "Rate %", text: $c.rate, keyboard: .decimalPad)
                Button { changes.removeAll { $0.id == c.id } } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Tok.sub).frame(width: 40, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("Remove rate change")
            }
            .padding(.bottom, 8)
        }
        Button {
            let start = changes.last?.from ?? DateKit.addMonths(DateKit.ym(Date()), 1)
            changes.append(RateChangeRow(from: changes.isEmpty ? start : DateKit.addMonths(start, 1), rate: rate))
        } label: {
            Text("+ Add a rate change").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.press)
        Text("For a variable rate: from that month on, the installment is worked out again over the months left.")
            .font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func summaryLine(_ d: Debt, _ L: Ledger?) -> some View {
        if let L, !Loans.isSimple(d) {
            let st = Loans.loanState(d, editing.map { Ledger.payments(of: $0.id, in: L.tx) } ?? [], today: L.todayIso)
            let endYm = st.endsYm ?? st.schedule.last.map { String($0.date.prefix(7)) }
            let ends = endYm.map { DateKit.monthLabel($0, short: true) } ?? "—"
            let total = d.termMonths ?? st.schedule.count
            let next: String = st.nextDue.map { (due: String) -> String in "Installment \(st.installmentsPaid + 1) of \(total) due \(DateKit.dayLabel(due)) \(due.prefix(4))" }
                ?? "All \(total) installments paid"
            let first: String = d.firstDue.map { (f: String) -> String in " · first one \(DateKit.dayLabel(f)) \(f.prefix(4))" } ?? ""
            let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(L.money.f(Loans.installmentOf(d)))/month · \(L.money.f(st.totalInterest)) interest · ends \(ends)")
                    .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                Text(next + first).font(.geist(13)).foregroundStyle(Tok.sub2)
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(Tok.cap.opacity(0.13)).overlay(shape.strokeBorder(Tok.cap.opacity(0.35), lineWidth: 1)))
            .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Add the amount, term and first payment to see the installment.")
                .font(.geist(13)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Load & save

    private func load() {
        guard !loaded else { return }
        loaded = true
        let L = store.ledger()
        guard let d = editing else {
            acct = L?.mainAccountId ?? ""
            firstDue = DateKit.cal.date(byAdding: .month, value: 1, to: Date()) ?? Date()
            return
        }
        name = d.name
        kind = d.kind ?? "personal"
        lender = d.lender ?? ""
        principal = loanFieldNumber(d.principal ?? d.balance)
        rate = pctText(d.rate ?? d.apr)
        rateType = d.rateType ?? "reducing"
        if let n = d.termMonths, n > 0 {
            years = n / 12 > 0 ? "\(n / 12)" : ""
            months = n % 12 > 0 ? "\(n % 12)" : ""
        }
        if let f = d.firstDue, !f.isEmpty {
            // Show the date of the installment after the ones already paid.
            firstDue = DateKit.date(Loans.nthDue(f, d.paidBefore ?? 0))
        } else {
            firstDue = DateKit.cal.date(byAdding: .month, value: 1, to: Date()) ?? Date()
        }
        installment = (d.installment ?? 0) > 0 ? loanFieldNumber(d.installment ?? 0) : ""
        paidBefore = (d.paidBefore ?? 0) > 0 ? "\(d.paidBefore ?? 0)" : ""
        acct = d.acct ?? ""
        showInBills = L?.loanBill(d) != nil
        fee = (d.fee ?? 0) > 0 ? pctText(d.fee ?? 0) : ""
        changes = (d.rateChanges ?? []).map { RateChangeRow(from: $0.from, rate: pctText($0.rate)) }
    }

    /// The loan as typed (legacy fields are filled in by the store when saving).
    private func draft() -> Debt {
        var d = editing ?? Debt(id: "", name: "", balance: 0, apr: 0, min: 0, createdAt: nil)
        d.name = name.trimmingCharacters(in: .whitespaces)
        d.kind = kind
        let l = lender.trimmingCharacters(in: .whitespaces)
        d.lender = l.isEmpty ? nil : l
        d.principal = parseAmount(principal).flatMap { $0 > 0 ? $0 : nil }
        d.rate = max(0, parseAmount(rate) ?? 0)
        d.rateType = rateType
        d.termMonths = term > 0 ? term : nil
        d.firstDue = Self.backDate(DateKit.iso(firstDue), paidN)
        d.installment = parseAmount(installment).flatMap { $0 > 0 ? $0 : nil }
        d.paidBefore = paidN > 0 ? paidN : nil
        let rc: [RateChange] = rateType == "reducing"
            ? changes.compactMap { c in parseAmount(c.rate).map { RateChange(from: c.from, rate: max(0, $0)) } }.sorted { $0.from < $1.from }
            : []
        d.rateChanges = rc.isEmpty ? nil : rc
        d.fee = parseAmount(fee).flatMap { $0 > 0 ? $0 : nil }
        d.acct = acct.isEmpty ? nil : acct
        return d
    }

    private func save() {
        store.saveLoan(draft(), showInBills: showInBills)
    }

    /// Installments already paid before Twofold (never more than the term).
    private var paidN: Int {
        let n = max(0, Int(paidBefore.trimmingCharacters(in: .whitespaces)) ?? 0)
        return term > 0 ? min(n, term) : n
    }

    /// The first installment's date, given the date of installment n + 1.
    static func backDate(_ due: String, _ n: Int) -> String {
        let ym = DateKit.addMonths(String(due.prefix(7)), -n)
        let day = min(Int(due.suffix(2)) ?? 1, DateKit.daysIn(ym))
        return ym + "-" + DateKit.pad(day)
    }
}
