import SwiftUI

// New / edit loan (LoanFormPanel) and card installment plan (PlanFormPanel) in the side panel.
// Every field the iPhone and Electron forms have: kind, lender, amount, rate (reducing or flat),
// term, installments already paid with the date of the next one (the date means installment
// N + 1), the bank's installment, rate changes, early-settlement fee, the account, show in
// Bills; for a plan the card, processing fee, category and early-closure fee. A live box shows
// the installment, interest and end date.
// Electron: desktop/src/panels/{LoanForm,PlanForm}.tsx. iPhone: LoanScreens / CardPlanScreens.

/// A date row: label on the left, the Mac date field on the right.
private struct M2DateRow: View {
    var label: String
    @Binding var date: Date
    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(.geist(14)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            DatePicker(label, selection: $date, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .fixedSize()
        }
        .glassField()
    }
}

/// An outlined suggestion ("Mark 3 as paid: the ones due before today").
private struct M2Suggest: View {
    var text: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.geist(13, .medium)).foregroundStyle(Tok.text)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(GlowFill(kind: .outline).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

/// The live summary under a form.
private struct M2LiveBox: View {
    var lines: [String]
    var empty: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if lines.isEmpty {
                Text(empty).font(.geist(13)).foregroundStyle(Tok.sub)
            } else {
                ForEach(Array(lines.enumerated()), id: \.offset) { k, s in
                    Text(s).font(.geist(k == 0 ? 16 : 12.5, k == 0 ? .semibold : .regular))
                        .foregroundStyle(k == 0 ? Tok.text : Tok.sub2)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .glassCard(padding: 16, radius: 22)
    }
}

// MARK: Loan form

@MainActor
struct LoanFormPanel: View {
    var id: String?
    var body: some View {
        M2LoanForm(id: id).id(id ?? "new")
    }
}

@MainActor
private struct M2LoanForm: View {
    var id: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var kind = "personal"
    @State private var lender = ""
    @State private var principal = ""
    @State private var rate = ""
    @State private var rateType = "reducing"
    @State private var years = ""
    @State private var months = ""
    /// The date of installment (already paid + 1): the next one, paid in Twofold.
    @State private var due = Date()
    @State private var installment = ""
    @State private var paidBefore = ""
    @State private var acct = ""
    @State private var showInBills = true
    @State private var fee = ""
    @State private var changes: [RateRow] = []
    @State private var err = ""
    @State private var confirmDelete = false
    @State private var loaded = false
    /// A new loan's id, chosen here so its detail opens once it's saved.
    @State private var newId: String = "l" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(19)).lowercased()

    struct RateRow: Identifiable {
        let id = UUID()
        /// "yyyy-MM"
        var from: String
        var rate: String
    }

    private static let kinds: [(id: String, label: String)] = [
        ("personal", "Personal"), ("car", "Car"), ("mortgage", "Mortgage"), ("student", "Student"), ("other", "Other"),
    ]

    private var editing: Debt? { id.flatMap { i in store.debts.first { $0.id == i } } }

    private var term: Int { m2Digits(years) * 12 + m2Digits(months) }

    /// Installments already paid before Twofold (never more than the term).
    private var paidN: Int {
        let n = m2Digits(paidBefore)
        return term > 0 ? min(n, term) : n
    }

    private var ready: Bool { (m2Parse(principal) ?? 0) > 0 && term > 0 }

    var body: some View {
        let L = store.ledger()
        let cur: String = L?.money.currency ?? ""
        let d = draft()
        PanelFrame(title: editing == nil ? "New loan" : "Edit loan", cap: "Debt", content: {
            if let old = editing, Loans.isSimple(old), let L {
                M2Note("Add what you borrowed, the term and the first payment date for a full schedule. Until then it uses the balance of \(L.money.f(old.balance)) and \(L.money.f(old.min)) a month.", color: Tok.text)
            }
            Group {
                M2Field(label: "Name", placeholder: "e.g. Car loan", text: $name)
                FieldLabel("Kind").padding(.top, 2)
                FlowRow(spacing: 8) {
                    ForEach(Self.kinds, id: \.id) { k in Chip(k.label, on: kind == k.id, compact: true) { kind = k.id } }
                }
                HStack(alignment: .top, spacing: 10) {
                    M2Field(label: "Lender (optional)", placeholder: "Optional", text: $lender)
                    M2Field(label: "Amount borrowed (\(cur))", placeholder: "0", text: $principal)
                }
                rateFields(d)
                termFields(d, L)
            }
            Group {
                M2Field(label: "Installment, as on your bank statement (optional)", placeholder: calculatedPlaceholder(d, L), text: $installment)
                M2Note("Leave it empty to use the worked-out figure.")
                payFrom(L)
                SwitchRow(title: "Show installments in Bills",
                          sub: "A monthly bill on day \(DateKit.day(due)); paying it logs the installment.",
                          isOn: $showInBills, first: true)
                M2Field(label: "Early settlement fee (% of what’s owed, optional)", placeholder: "0", text: $fee)
                if rateType == "reducing" { rateChanges }
            }
            M2LiveBox(lines: summaryLines(d, L),
                      empty: "Add the amount, term and first installment to see the monthly payment, the interest and the end date.")
        }, footer: {
            M2PanelFooter(err: err, canDelete: editing != nil, onDelete: { confirmDelete = true }, onSave: save)
        })
        .onAppear(perform: load)
        .onChange(of: name) { _, _ in err = "" }
        .onChange(of: principal) { _, _ in err = "" }
        .confirmationDialog(editing.map { "Delete \($0.name)?" } ?? "Delete loan?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete loan", role: .destructive, action: delete)
            Button("Keep it", role: .cancel) {}
        } message: {
            Text(deleteMessage(L))
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private func rateFields(_ d: Debt) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            M2Field(label: "Interest rate (% a year)", placeholder: "0", text: $rate)
            HStack(spacing: 6) {
                Chip("Reducing", on: rateType == "reducing", compact: true) { rateType = "reducing" }
                Chip("Flat", on: rateType == "flat", compact: true) { rateType = "flat" }
            }
        }
        M2Note(rateHint(d))
    }

    private func rateHint(_ d: Debt) -> String {
        if rateType == "flat" {
            let r: Double = d.rate ?? 0
            let same: String = r > 0 && term > 0
                ? " \(m2Pct(r))% flat costs the same as \(String(format: "%.1f", Loans.flatToReducing(r, term)))% reducing." : ""
            return "Flat: interest on the full amount borrowed for the whole term, common for car and personal loans." + same
        }
        return "Reducing: interest only on what’s still owed, like most bank loans and mortgages."
    }

    @ViewBuilder
    private func termFields(_ d: Debt, _ L: Ledger?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            M2Field(label: "Term: years", placeholder: "0", text: $years)
            M2Field(label: "and months", placeholder: "0", text: $months)
        }
        M2Note(term > 0 ? "\(m2Term(term)) in all." : "Years and months, or just months.")
        M2Field(label: "Installments already paid", placeholder: "0", text: $paidBefore)
        M2DateRow(label: paidN > 0 ? "Installment \(paidN + 1) due (your next)" : "First installment due", date: $due)
        suggestion(d, L)
    }

    /// Installments due before today by the schedule, less those already logged here: offers
    /// to count them as paid (keeping the first installment's date put).
    @ViewBuilder
    private func suggestion(_ d: Debt, _ L: Ledger?) -> some View {
        if let L, ready, let first = d.firstDue {
            let suggest = suggested(first, L)
            if suggest > paidN {
                M2Suggest(text: "Mark \(suggest) as paid: the ones due before today" + (logged(L) > 0 ? " not logged here" : "")) {
                    paidBefore = String(suggest)
                    due = DateKit.date(Loans.nthDue(first, suggest))
                }
            }
        }
    }

    private func logged(_ L: Ledger) -> Int {
        guard let old = editing else { return 0 }
        return L.loanPayments(old).filter { ($0.debtPart ?? "installment") == "installment" }.count
    }

    private func suggested(_ first: String, _ L: Ledger) -> Int {
        var n = 0
        while n < term && Loans.nthDue(first, n) < L.todayIso { n += 1 }
        return max(0, n - logged(L))
    }

    private func calculatedPlaceholder(_ d: Debt, _ L: Ledger?) -> String {
        var calc = d
        calc.installment = nil
        guard let L, !Loans.isSimple(calc) else { return "Worked out for you" }
        return "\(m2Two(L.money, Loans.installmentOf(calc))) worked out"
    }

    @ViewBuilder
    private func payFrom(_ L: Ledger?) -> some View {
        let list: [Account] = (L?.accounts ?? []).filter { $0.type != .card && $0.type != .invest }
        if !list.isEmpty {
            FieldLabel("Pays from").padding(.top, 2)
            FlowRow(spacing: 8) {
                ForEach(list) { a in Chip(a.name, on: acct == a.id, compact: true) { acct = a.id } }
            }
        }
    }

    @ViewBuilder
    private var rateChanges: some View {
        FieldLabel("Rate changes").padding(.top, 4)
        M2Note("For variable rates: from that month on, the new rate. The installment is worked out again over the months left.")
        ForEach($changes) { $c in
            HStack(spacing: 8) {
                M2Stepper(value: DateKit.monthLabel(c.from, short: true), less: "Earlier month", more: "Later month",
                          onMinus: { $c.wrappedValue.from = DateKit.addMonths(c.from, -1) },
                          onPlus: { $c.wrappedValue.from = DateKit.addMonths(c.from, 1) })
                GlassField(placeholder: "Rate %", text: $c.rate)
                RoundButton(icon: "xmark", label: "Remove rate change", size: 40) {
                    let gone = c.id
                    changes.removeAll { $0.id == gone }
                }
            }
        }
        GlowButton("Add rate change", icon: "plus", kind: .outline, compact: true) {
            let start: String = changes.last?.from ?? DateKit.addMonths(DateKit.ym(Date()), 1)
            changes.append(RateRow(from: changes.isEmpty ? start : DateKit.addMonths(start, 1), rate: rate))
        }
    }

    private func summaryLines(_ d: Debt, _ L: Ledger?) -> [String] {
        guard let L, !Loans.isSimple(d) else { return [] }
        let m = L.money
        let payments: [LoanPayment] = editing.map { Ledger.payments(of: $0.id, in: L.tx) } ?? []
        let st = Loans.loanState(d, payments, today: L.todayIso)
        let endYm: String? = st.endsYm ?? st.schedule.last.map { String($0.date.prefix(7)) }
        let ends: String = endYm.map { DateKit.monthLabel($0, short: true) } ?? "—"
        let total: Int = d.termMonths ?? st.schedule.count
        let p: Double = d.principal ?? 0
        let line1: String = "\(m2Two(m, Loans.installmentOf(d)))/month · \(m.f(st.totalInterest)) interest · ends \(ends)"
        let owedNow: String = st.installmentsPaid > 0 ? " · \(m.f(st.balance)) still owed today" : ""
        let line2: String = "\(m2Term(total)) · \(m.f(p + st.totalInterest)) in total" + owedNow
        let first: String = d.firstDue ?? ""
        let next: String = st.nextDue.map { (n: String) -> String in "Installment \(st.installmentsPaid + 1) of \(total) due \(DateKit.dayLabel(n)) \(n.prefix(4))" }
            ?? "All \(total) installments paid"
        let line3: String = next + (first.isEmpty ? "" : " · first one \(DateKit.dayLabel(first)) \(first.prefix(4))")
        return [line1, line2, line3]
    }

    private func deleteMessage(_ L: Ledger?) -> String {
        guard let old = editing else { return "" }
        let hasBill: Bool = L?.loanBill(old) != nil
        return (hasBill ? "Its bill goes too. " : "") + "Its payments stay in Activity as ordinary expenses."
    }

    // MARK: Load and save

    private func load() {
        guard !loaded else { return }
        loaded = true
        let L = store.ledger()
        guard let d = editing else {
            acct = L?.mainAccountId ?? ""
            due = DateKit.cal.date(byAdding: .month, value: 1, to: Date()) ?? Date()
            return
        }
        name = d.name
        kind = d.kind ?? "personal"
        lender = d.lender ?? ""
        principal = (d.principal ?? 0) > 0 ? m2Plain(d.principal ?? 0) : ""
        rate = m2Pct(d.rate ?? d.apr)
        rateType = d.rateType ?? "reducing"
        if let n = d.termMonths, n > 0 {
            years = n / 12 > 0 ? "\(n / 12)" : ""
            months = n % 12 > 0 ? "\(n % 12)" : ""
        }
        if let f = d.firstDue, !f.isEmpty {
            // Show the date of the installment after the ones already paid.
            due = DateKit.date(Loans.nthDue(f, d.paidBefore ?? 0))
        } else {
            due = DateKit.cal.date(byAdding: .month, value: 1, to: Date()) ?? Date()
        }
        installment = (d.installment ?? 0) > 0 ? m2Plain(d.installment ?? 0) : ""
        paidBefore = (d.paidBefore ?? 0) > 0 ? "\(d.paidBefore ?? 0)" : ""
        acct = d.acct ?? ""
        showInBills = L?.loanBill(d) != nil
        fee = (d.fee ?? 0) > 0 ? m2Pct(d.fee ?? 0) : ""
        changes = (d.rateChanges ?? []).map { RateRow(from: $0.from, rate: m2Pct($0.rate)) }
    }

    /// The loan as typed (the store fills in the legacy fields when saving).
    private func draft() -> Debt {
        var d = editing ?? Debt(id: "", name: "", balance: 0, apr: 0, min: 0, createdAt: nil)
        let p: Double = m2Parse(principal) ?? 0
        // An older simple loan can be renamed or moved without adding the full details.
        let keepSimple: Bool = (editing.map { Loans.isSimple($0) } ?? false) && p <= 0 && term == 0
        d.name = name.trimmingCharacters(in: .whitespaces)
        d.kind = kind
        let l = lender.trimmingCharacters(in: .whitespaces)
        d.lender = l.isEmpty ? nil : l
        d.principal = p > 0 ? p : nil
        d.rate = max(0, m2Parse(rate) ?? 0)
        d.rateType = rateType
        d.termMonths = term > 0 ? term : nil
        if !keepSimple { d.firstDue = m2BackDate(DateKit.iso(due), paidN) }
        d.installment = m2Parse(installment).flatMap { $0 > 0 ? $0 : nil }
        d.paidBefore = paidN > 0 ? paidN : nil
        let rc: [RateChange] = rateType == "reducing"
            ? changes.compactMap { (c: RateRow) -> RateChange? in m2Parse(c.rate).map { RateChange(from: c.from, rate: max(0, $0)) } }
                .sorted { $0.from < $1.from }
            : []
        d.rateChanges = rc.isEmpty ? nil : rc
        d.fee = m2Parse(fee).flatMap { $0 > 0 ? $0 : nil }
        d.acct = acct.isEmpty ? nil : acct
        return d
    }

    private func save() {
        var d = draft()
        if d.name.isEmpty { err = "Give the loan a name."; return }
        let p: Double = m2Parse(principal) ?? 0
        let keepSimple: Bool = (editing.map { Loans.isSimple($0) } ?? false) && p <= 0 && term == 0
        if !keepSimple {
            if p <= 0 { err = "Add the amount borrowed."; return }
            if term <= 0 { err = "Add the term, in years or months."; return }
        }
        let r: Double = m2Parse(rate) ?? 0
        if r < 0 || r > 100 { err = "The interest rate looks off. Use a yearly % like 7.9."; return }
        let isNew = editing == nil
        if isNew { d.id = newId }
        store.saveLoan(d, showInBills: showInBills)
        if isNew {
            router.panelBack = nil
            router.open(.loan(newId))
        } else {
            router.close()
        }
    }

    private func delete() {
        guard let old = editing else { return }
        store.deleteLoan(old)
        router.panelBack = nil
        router.close()
    }
}

// MARK: Card installment plan form

@MainActor
struct PlanFormPanel: View {
    var id: String?
    var acct: String?
    var body: some View {
        M2PlanForm(id: id, card: acct).id((id ?? "new") + (acct ?? ""))
    }
}

@MainActor
private struct M2PlanForm: View {
    var id: String?
    /// The card a new plan starts on.
    var card: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var acct = ""
    @State private var principal = ""
    @State private var months = ""
    @State private var rate = ""
    @State private var rateType = "flat"
    @State private var procFee = ""
    @State private var paidBefore = ""
    /// As in the loan form, the date asked for is the first installment Twofold posts.
    @State private var due = Date()
    @State private var cat = ""
    @State private var fee = ""
    @State private var err = ""
    @State private var confirmDelete = false
    @State private var loaded = false

    private var editing: Debt? { id.flatMap { i in store.debts.first { $0.id == i } } }
    private var term: Int { m2Digits(months) }
    private var paidN: Int {
        let n = m2Digits(paidBefore)
        return term > 0 ? min(n, term) : n
    }
    private var ready: Bool { (m2Parse(principal) ?? 0) > 0 && term > 0 }

    var body: some View {
        let L = store.ledger()
        let cur: String = L?.money.currency ?? ""
        let cards: [Account] = (L?.accounts ?? []).filter { $0.type == .card }
        let d = draft()
        PanelFrame(title: editing == nil ? "New installment plan" : "Edit installment plan", cap: "Card plan", content: {
            Group {
                M2Note("A purchase your bank split into monthly installments on the card. Each installment is posted on the card in its month, so your budget counts it then, not the full price at once.", color: Tok.text)
                M2Field(label: "What you bought", placeholder: "e.g. Phone", text: $name)
                FieldLabel("Card").padding(.top, 2)
                if cards.isEmpty {
                    M2Note("Add the credit card under Accounts first.", color: Tok.hot)
                    GlowButton("Add a card", icon: "plus", kind: .outline, compact: true) {
                        router.open(.account(nil, preset: .card), back: .planForm(id: id, acct: card))
                    }
                } else {
                    FlowRow(spacing: 8) {
                        ForEach(cards) { a in Chip(a.name, on: acct == a.id, compact: true) { acct = a.id; err = "" } }
                    }
                }
                HStack(alignment: .top, spacing: 10) {
                    M2Field(label: "Amount (\(cur))", placeholder: "0", text: $principal)
                    M2Field(label: "Months", placeholder: "e.g. 12", text: $months)
                }
                HStack(alignment: .bottom, spacing: 10) {
                    M2Field(label: "Rate (% a year)", placeholder: "0", text: $rate)
                    HStack(spacing: 6) {
                        Chip("Flat", on: rateType == "flat", compact: true) { rateType = "flat" }
                        Chip("Reducing", on: rateType == "reducing", compact: true) { rateType = "reducing" }
                    }
                }
                M2Note("Most plans are 0%. With a rate, flat charges it on the full amount for every month, reducing only on what’s left.")
            }
            HStack(alignment: .top, spacing: 10) {
                M2Field(label: "Processing fee (\(cur), optional)", placeholder: "0", text: $procFee)
                M2Field(label: "Installments already billed", placeholder: "0", text: $paidBefore)
            }
            M2DateRow(label: paidN > 0 ? "Installment \(paidN + 1) due (your next)" : "First installment due", date: $due)
            suggestion(d, L)
            FieldLabel("Category").padding(.top, 2)
            FlowRow(spacing: 8) {
                ForEach(L?.rows ?? []) { r in Chip(r.name, on: cat == r.id, compact: true) { cat = r.id } }
            }
            M2Field(label: "Early-closure fee (% of what’s left, optional)", placeholder: "0", text: $fee)
            M2LiveBox(lines: summaryLines(d, L),
                      empty: "Add the amount, months and first installment to see the monthly amount and when it ends.")
        }, footer: {
            M2PanelFooter(err: err, canDelete: editing != nil, onDelete: { confirmDelete = true }, onSave: save)
        })
        .onAppear(perform: load)
        .confirmationDialog(editing.map { "Delete the \($0.name) plan?" } ?? "Delete plan?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete plan", role: .destructive, action: delete)
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("What’s been posted stays on the card as ordinary expenses, and nothing more is billed.")
        }
    }

    /// Installments due before today by the schedule: a new plan offers to count them as billed
    /// before Twofold.
    @ViewBuilder
    private func suggestion(_ d: Debt, _ L: Ledger?) -> some View {
        if let L, editing == nil, ready, let first = d.firstDue {
            let suggest = dueSoFar(first, L.todayIso)
            if suggest > paidN {
                M2Suggest(text: "Mark \(suggest) as already billed: the ones due before today") {
                    paidBefore = String(suggest)
                    due = DateKit.date(Loans.nthDue(first, suggest))
                }
            }
        }
    }

    private func dueSoFar(_ first: String, _ today: String) -> Int {
        var n = 0
        while n < term && Loans.nthDue(first, n) < today { n += 1 }
        return n
    }

    /// "AED 400/month · no interest · ends Nov 2027", the term and total, and what's posted on saving.
    private func summaryLines(_ d: Debt, _ L: Ledger?) -> [String] {
        guard let L, ready else { return [] }
        let m = L.money
        let p: Double = d.principal ?? 0
        let r: Double = d.rate ?? 0
        let first: String = d.firstDue ?? ""
        let inst: Double = Loans.installmentOf(d)
        // Σ Loans.planInstallmentAmount(d, n) over the term, from one schedule.
        let rows = Loans.loanState(d, [], today: first).schedule
        var cum = 0.0, prev = 0.0, total = 0.0
        for row in rows.prefix(term) {
            cum += row.payment
            let c = m2Cents(cum)
            total += m2Cents(c - prev)
            prev = c
        }
        let interest: Double = m2Cents(total - p)
        let endYm = String(Loans.nthDue(first, term - 1).prefix(7))
        let interestText: String = interest > 0.005 ? "\(m.f(interest)) interest" : "no interest"
        let line1: String = "\(m2Two(m, inst))/month · \(interestText) · ends \(DateKit.monthLabel(endYm, short: true))"
        var line2: String = "\(m2Term(term)) · \(m2Two(m, p + interest)) in total"
        if r > 0 { line2 += " · \(m2Pct(r))% \(rateType)" }
        let pf: Double = d.procFee ?? 0
        if pf > 0 { line2 += " · plus \(m.f(pf)) processing fee" }
        let payments: [LoanPayment] = editing.map { Ledger.payments(of: $0.id, in: L.tx) } ?? []
        let sched = Loans.planChargesDue(d, payments, today: L.todayIso)
        // Editing: installments Twofold already posted count as billed too (as in Loans.planState).
        let billedN: Int = max(paidN, d.billedThrough ?? 0)
        let line3: String
        if billedN >= term {
            line3 = "All \(term) installments already billed."
        } else if !sched.isEmpty {
            let n = sched.count
            let what: String = n == 1 ? "1 installment due by today" : "\(n) installments due by today"
            let verb: String = editing == nil ? (n == 1 ? "is" : "are") : "will be"
            let day = Int(first.suffix(2)) ?? 1
            line3 = (editing == nil ? "On saving, " : "") + "\(what) \(verb) posted on the card; then one on the \(m2Ordinal(day)) each month."
        } else {
            let nx = Loans.nthDue(first, billedN)
            line3 = "Installment \(billedN + 1) of \(term) is posted \(DateKit.dayLabel(nx)) \(nx.prefix(4)), in \(L.categoryName(cat))."
        }
        return [line1, line2, line3]
    }

    /// What's still missing or off; nil when it can be saved.
    private func problem(_ cards: [Account]) -> String? {
        if name.trimmingCharacters(in: .whitespaces).isEmpty { return "Add what you bought." }
        if acct.isEmpty { return cards.isEmpty ? "Add the credit card under Accounts first." : "Pick the card it’s on." }
        if !((m2Parse(principal) ?? 0) > 0) { return "Add the amount." }
        if term <= 0 { return "Add the number of months." }
        let r: Double = m2Parse(rate) ?? 0
        if r < 0 || r > 100 { return "The rate looks off. Use a yearly % like 0 or 12." }
        return nil
    }

    // MARK: Load and save

    private func load() {
        guard !loaded else { return }
        loaded = true
        let L = store.ledger()
        let cards: [Account] = (L?.accounts ?? []).filter { $0.type == .card }
        guard let p = editing else {
            acct = card ?? cards.first?.id ?? ""
            cat = L?.catOr("shopping") ?? "shopping"
            due = DateKit.cal.date(byAdding: .month, value: 1, to: Date()) ?? Date()
            return
        }
        name = p.name
        acct = p.acct ?? card ?? cards.first?.id ?? ""
        principal = (p.principal ?? 0) > 0 ? m2Plain(p.principal ?? 0) : ""
        months = (p.termMonths ?? 0) > 0 ? String(p.termMonths ?? 0) : ""
        rate = (p.rate ?? 0) > 0 ? m2Pct(p.rate ?? 0) : ""
        rateType = p.rateType ?? "flat"
        procFee = (p.procFee ?? 0) > 0 ? m2Plain(p.procFee ?? 0) : ""
        paidBefore = (p.paidBefore ?? 0) > 0 ? String(p.paidBefore ?? 0) : ""
        if let f = p.firstDue, !f.isEmpty {
            // Show the date of the installment after the ones billed before Twofold.
            due = DateKit.date(Loans.nthDue(f, p.paidBefore ?? 0))
        }
        if let L { cat = m2PlanCategory(p, L) } else { cat = p.cat ?? "shopping" }
        fee = (p.fee ?? 0) > 0 ? m2Pct(p.fee ?? 0) : ""
    }

    /// The plan as typed (the store fills in the legacy fields and billedThrough when saving).
    private func draft() -> Debt {
        var d = editing ?? Debt(id: "", name: "", balance: 0, apr: 0, min: 0, createdAt: nil)
        let p: Double = m2Parse(principal) ?? 0
        let r: Double = m2Parse(rate) ?? 0
        let pf: Double = m2Parse(procFee) ?? 0
        let f: Double = m2Parse(fee) ?? 0
        let n = paidN
        d.name = name.trimmingCharacters(in: .whitespaces)
        d.kind = "cardplan"
        d.acct = acct.isEmpty ? nil : acct
        d.principal = p > 0 ? p : nil
        d.rate = r
        d.rateType = rateType
        d.termMonths = term > 0 ? term : nil
        d.firstDue = m2BackDate(DateKit.iso(due), n)
        d.installment = nil
        d.paidBefore = n > 0 ? n : nil
        d.fee = f > 0 ? f : nil
        d.cat = cat.isEmpty ? nil : cat
        d.procFee = pf > 0 ? pf : nil
        d.billedThrough = max(n, editing?.billedThrough ?? editing?.paidBefore ?? 0)
        d.balance = p > 0 ? p : 0
        d.apr = r
        d.min = 0
        return d
    }

    private func save() {
        let cards: [Account] = (store.ledger()?.accounts ?? []).filter { $0.type == .card }
        if let issue = problem(cards) { err = issue; return }
        let isNew = editing == nil
        let newId = store.savePlan(draft())
        if isNew {
            router.panelBack = nil
            router.open(.loan(newId))
        } else {
            router.close()
        }
    }

    private func delete() {
        guard let old = editing else { return }
        store.deleteLoan(old)
        router.panelBack = nil
        router.close()
    }
}
