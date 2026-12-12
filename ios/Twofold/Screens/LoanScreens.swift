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

// MARK: Pieces shared by Debt & cards, the loan and the card plan pages

/// A soft one- or two-line note inside a card (empty lists, hints). Bills uses it too.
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

/// The Debt boards' small glass pill (".gg" at 40pt, 14pt semibold, 16pt sides): "See car loan
/// schedule". The loan and plan pages use it for their secondary actions.
struct DebtPill: View {
    var title: String
    var kind: GlowKind = .glass
    var action: () -> Void
    init(_ title: String, kind: GlowKind = .glass, action: @escaping () -> Void) {
        self.title = title; self.kind = kind; self.action = action
    }
    var body: some View {
        Button(action: action) { Text(title) }
            .buttonStyle(DebtPillStyle(kind: kind))
    }
}

private struct DebtPillStyle: ButtonStyle {
    var kind: GlowKind
    func makeBody(configuration: Configuration) -> some View {
        DebtPillBody(configuration: configuration, kind: kind)
    }

    private struct DebtPillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduce
        var body: some View {
            configuration.label
                .font(.geist(14, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(GlowKind.text(kind))
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.42)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}

/// The Debt boards' wording for loans, cards and plans.
enum DebtText {
    private static let shortMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "Jan 5" (the board's schedule rows and "Statement due Dec 25").
    static func monthDay(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        return "\(shortMonths[p[1] - 1]) \(p[2])"
    }

    /// "Car loan" → "car loan" (for "See car loan schedule"); "HSBC loan" stays as it is.
    static func lowerFirst(_ s: String) -> String {
        let chars = Array(s)
        guard let f = chars.first, f.isUppercase else { return s }
        if chars.count > 1, chars[1].isUppercase { return s }
        return f.lowercased() + String(chars.dropFirst())
    }

    static func loanEmoji(_ d: Debt) -> String {
        switch d.kind ?? "" {
        case "car": return "🚗"
        case "mortgage": return "🏠"
        case "student": return "🎓"
        case "personal": return "🧾"
        default: return "💰"
        }
    }

    /// "Reducing 3.9% · 31 of 60 paid", "Flat 4.5% · ends Mar 2028", "Paid off".
    static func loanLine(_ d: Debt, _ st: LoanState, _ L: Ledger) -> String {
        if st.balance <= 0.005 { return "Paid off" }
        if st.simple { return "\(L.money.f(st.installment)) a month · add the details for a schedule" }
        let flat = st.rateType == "flat"
        let rate: String = (flat ? "Flat " : "Reducing ") + pctText(st.rate) + "%"
        let ends: String? = st.endsYm.map { "ends " + DateKit.monthLabel($0, short: true) }
        if !flat, let term = st.termMonths { return "\(rate) · \(st.installmentsPaid) of \(term) paid" }
        if let ends { return "\(rate) · \(ends)" }
        return rate
    }

    /// "Card ··0937"; with `owner`, "Bashar · Card ··0937" (a joint card keeps its own name).
    static func cardTitle(_ a: Account, _ L: Ledger, owner: Bool) -> String {
        var base = a.name
        if let l4 = a.last4, !l4.isEmpty, !base.contains(l4) { base += " ··" + l4 }
        if owner && a.who != .joint { return L.name(a.who) + " · " + base }
        return base
    }

    /// "Statement due Dec 25 · limit 15,000" (and "· 42% used" once over 30%).
    static func cardLine(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> String {
        var parts: [String] = []
        if let due = cs.nextDue { parts.append("Statement due " + monthDay(due)) } else { parts.append("No due day set") }
        if let limit = cs.limit, limit > 0 {
            parts.append("limit " + L.money.num(limit))
            let used = cs.utilisation ?? 0
            if used > 0.3 { parts.append("\(Int((used * 100).rounded()))% used") }
        }
        return parts.joined(separator: " · ")
    }

    /// "Phone" → "Phone installments" (as on the board).
    static func planTitle(_ p: Debt) -> String {
        p.name.lowercased().contains("installment") ? p.name : p.name + " installments"
    }

    /// "6 of 12 · AED 290 a month", "Closed early", "All 12 billed".
    static func planLine(_ ps: PlanState, _ money: Money) -> String {
        if ps.closed { return "Closed early" }
        if ps.done { return "All \(ps.term) billed" }
        return "\(ps.billed) of \(ps.term) · \(money.f(ps.st.installment)) a month"
    }

    /// The board's picture for what was bought, else the category's.
    static func planEmoji(_ p: Debt, _ L: Ledger) -> String {
        let n = p.name.lowercased()
        let words: [(String, String)] = [
            ("phone", "📱"), ("iphone", "📱"), ("laptop", "💻"), ("macbook", "💻"), ("computer", "💻"),
            ("sofa", "🛋️"), ("couch", "🛋️"), ("fridge", "🧊"), ("flight", "🧳"), ("ticket", "🧳"),
            ("hotel", "🏨"), ("watch", "⌚"), ("console", "🎮"), ("playstation", "🎮"), ("xbox", "🎮"),
            ("printer", "🖨️"), ("tv", "📺"), ("television", "📺"), ("camera", "📷"), ("bike", "🚲"),
            ("furniture", "🪑"), ("washing", "🧺"), ("school", "🎒"), ("gold", "🪙"),
        ]
        for w in words where n.contains(w.0) { return w.1 }
        return Catalog.emoji(planCategory(p, L))
    }
}

/// Duo5StatesEmpty's empty card: a 26pt emoji, the 17pt title and the 14pt note (padding 18).
struct DebtNoteCard: View {
    var emoji: String
    var title: String
    var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(emoji).font(.system(size: 26)).accessibilityHidden(true)
            Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
            Text(text).font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .glassCard(padding: 18)
        .accessibilityElement(children: .combine)
    }
}

/// The big figure at the top of a loan or plan page, in the Debt board's "Debt-free by" card
/// language: 15pt label, 36pt semibold figure, 13pt soft line.
struct DebtFigure: View {
    var label: String
    var value: String
    var line: String
    var color: Color = Tok.text
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.geist(15)).foregroundStyle(Tok.sub2)
            Text(value).font(.geist(36, .semibold)).tracking(em: -0.02, size: 36)
                .foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: value)
                .padding(.top, 2)
            Text(line).font(.geist(13)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Hold to pay a loan's next installment (the loan's bill when it has one, else a loan
/// payment). Done = an installment was paid this month and none is overdue; tapping the done
/// state deletes that payment (with Undo; a bill payment marks its bill unpaid again).
/// Full size it is the board's 46pt glass hold ("Hold to pay AED 2,210" → "Paid AED 2,210").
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
        let paidAmount: String = paid.map { ledger.money.f($0.amt) } ?? amount
        let late: Bool = st.nextDue.map { ledger.daysUntil($0) < 0 } ?? false
        HoldButton(compact ? "Hold to pay" : "Hold to pay \(amount)",
                   doneTitle: compact ? "Paid" : "Paid \(paidAmount)",
                   done: paid != nil,
                   kind: .glass,
                   compact: compact, full: full, pulse: late,
                   voiceLabel: "Pay \(loan.name)",
                   height: compact ? nil : 46, fontSize: compact ? nil : 16,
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

/// One line of a summary card, as the board's ".lrow": the label (15pt) with an optional soft
/// note under it (12pt), the value on the right (15pt); 50pt, hairline above all but the first.
struct LoanFactRow: View {
    var label: String
    var value: String
    var note: String? = nil
    var first = false
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                if let note, !note.isEmpty {
                    Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(value).font(.geist(15)).foregroundStyle(Tok.text)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 7)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .accessibilityElement(children: .combine)
    }
}

/// A card's caption row: the ".cap" (4pt above and below) and a soft count on the right.
struct DebtCapRow: View {
    var title: String
    var trailing: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Cap(title).lineLimit(1)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).fixedSize()
            }
        }
        .padding(.vertical, 4)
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
    /// "Paid" or "Billed" (VoiceOver and the row's note).
    var paidWord: String

    var body: some View {
        let firstN = rows.first?.n
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { r in
                        LoanScheduleLine(row: r, paid: paid(r), isNext: r.n == next, money: money, paidWord: paidWord,
                                         first: r.n == firstN)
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

/// One row of a schedule as the board's schedule rows (".lrow"): the date (15pt) over
/// "1,970 principal · 240 interest" (12pt), the payment (15pt) over what's left after it.
/// Paid rows are dimmed; the next one has the picked-row wash.
struct LoanScheduleLine: View {
    var row: ScheduleRow
    var paid: Bool
    var isNext: Bool
    var money: Money
    var paidWord: String
    var first = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        let note: String = paid
            ? "\(paidWord) · \(money.num(row.principal)) principal"
            : "\(money.num(row.principal)) principal · \(money.num(row.interest)) interest"
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(DateKit.dateLabel(row.date) + (isNext ? " · next" : "")).font(.geist(15))
                    .foregroundStyle(isNext ? Color.dyn(0xFFFFFF, 0x16201B) : Tok.text).lineLimit(1)
                Text(note).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 3) {
                Text(money.f(row.payment)).font(.geist(15)).foregroundStyle(Tok.text)
                Text("Left \(money.num(row.balance))").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).fixedSize()
        }
        .padding(.horizontal, isNext ? 10 : 0)
        .frame(maxHeight: .infinity)
        .background {
            if isNext {
                // The picked ".lrow": Night rgba(159,232,207,.13) + 1px ring .35; Paper
                // rgba(27,107,82,.1) + 1.5px #1B6B52.
                let s = RoundedRectangle(cornerRadius: 14, style: .circular)
                s.fill(paper ? Color(hex: 0x1B6B52, opacity: 0.1) : Color(hex: 0x9FE8CF, opacity: 0.13))
                    .overlay(s.strokeBorder(paper ? Color(hex: 0x1B6B52) : Color(hex: 0x9FE8CF, opacity: 0.35), lineWidth: paper ? 1.5 : 1))
            }
        }
        .overlay(alignment: .top) { if !first && !isNext { Hairline() } }
        .opacity(paid ? 0.55 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(paid ? paidWord : isNext ? "Next" : ""))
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
                Page(title: "Loan", cap: "Debt & cards", route: .loan(id)) {
                    ColumnFlow {
                        DebtNoteCard(emoji: "🧾", title: "This loan has been deleted", text: "Payments already logged stay in Activity.")
                    }
                }
            }
        }
        .onChange(of: store.debts.contains(where: { $0.id == id })) { _, exists in
            if !exists && router.path.last == Route.loan(id) { router.back() }
        }
    }
}

// MARK: Loan detail

/// One loan, in Duo5MoreDebt's language: the figure card (what's left, rate and progress, Hold
/// to pay the next installment, Extra payment with what it saves, Settle early with its fee),
/// the summary (rate changes included) with Edit loan and Delete, the schedule and the payments
/// (tap to edit, touch and hold to delete). Its own page flows the cards in two balanced
/// columns on the open Duo; `embedded` stacks them with a small title instead of a page.
@MainActor
struct LoanDetailView: View {
    var id: String
    /// Stacked in another screen: no page of its own.
    var embedded = false
    /// Schedule row height; grows with the text size so rows aren't clipped.
    @ScaledMetric(relativeTo: .body) private var scheduleRowHeight: CGFloat = 54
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
        let card = DebtNoteCard(emoji: "🧾", title: "This loan has been deleted", text: "Payments already logged stay in Activity.")
        if embedded {
            card
        } else {
            Page(title: "Loan", cap: "Debt & cards", route: .loan(id)) {
                ColumnFlow { card }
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
                PageTitle(cap: d.kindLabel, title: d.name).padding(.horizontal, 4)
                cards(d, st, L)
            }
        } else {
            Page(title: d.name, cap: "Debt & cards", route: .loan(id)) {
                ColumnFlow { cards(d, st, L) }
            }
        }
    }

    @ViewBuilder
    private func cards(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        hero(d, st, L).rise(0)
        summary(d, st, L).rise(1)
        scheduleCard(st, L).rise(2)
        paymentsCard(d, L).rise(3)
    }

    // MARK: Figure, hold to pay, extra, settle

    private func hero(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let done = st.balance <= 0.005
        let parts: [String?] = [d.lender, rateText(st), loanProgressText(st)]
        let meta: String = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let viaBill: String = L.loanBill(d) == nil ? "Logs it as an expense." : "Marks its bill paid."
        return VStack(alignment: .leading, spacing: 0) {
            DebtFigure(label: done ? "Paid off" : "Left to pay", value: L.money.f(max(0, st.balance)), line: meta)
            GlowBar(ratio: st.progress).padding(.top, 14)
            if st.simple {
                DebtPill("Add the loan details for a full schedule") { router.form = .debt(d) }
                    .padding(.top, 14)
            }
            if done {
                Text("Nothing more to pay.").font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .padding(.top, 14)
            } else {
                LoanHoldPay(loan: d, ledger: L, compact: false, full: true)
                    .padding(.top, 14)
                if let next = st.nextDue {
                    let late = L.daysUntil(next) < 0
                    Text("Next \(DateKit.dateLabel(next)) · \(L.dueStatus(next)). \(viaBill) Tap Paid to undo.")
                        .font(.geist(12)).foregroundStyle(late ? Tok.hot : Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
                HStack(spacing: 8) {
                    DebtPill(extraOpen ? "Hide extra payment" : "Extra payment") {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen.toggle() }
                    }
                    .accessibilityValue(Text(extraOpen ? "Open" : "Closed"))
                    DebtPill("Settle early") { confirmSettle = true }
                        .accessibilityHint("Asks before paying off what’s left")
                }
                .padding(.top, 14)
                if extraOpen {
                    extraPanel(d, st, L)
                        .padding(.top, 14)
                        .transition(.opacity)
                }
            }
        }
        .glassCard()
    }

    /// The extra payment: the amount field, what it saves, and Hold to pay it.
    private func extraPanel(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let amount = max(0, parseAmount(extra) ?? 0)
        let effect = Loans.prepayEffect(d, Ledger.payments(of: d.id, in: L.tx), today: L.todayIso, amount)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("Extra payment").font(.geist(15)).foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TextField("", text: $extra, prompt: Text("\(L.money.currency) 0").foregroundStyle(Tok.placeholder))
                    .font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.decimalPad)
                    .frame(width: 140)
                    .glassField()
                    .keyboardDoneBar()
                    .accessibilityLabel("Extra payment")
            }
            .overlay(alignment: .top) { Hairline().offset(y: -14) }
            Text(amount > 0 ? previewText(effect, L) : "Goes straight off what you owe; the installment stays the same.")
                .font(.geist(12)).foregroundStyle(amount > 0 ? Tok.text : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            if amount > st.balance + 0.005 {
                Text("That’s more than the \(L.money.f(st.balance)) still owed. Settle early pays it off.")
                    .font(.geist(12)).foregroundStyle(Tok.hot)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            if amount > 0 {
                HoldButton("Hold to pay \(L.money.f(amount)) extra", doneTitle: "Paid", done: false, kind: .glass,
                           full: true, voiceLabel: "Extra payment on \(d.name)", height: 46, fontSize: 16,
                           onConfirm: {
                               store.payLoan(d, amount: amount, part: "extra")
                               extra = ""
                               withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen = false }
                           })
                    .padding(.top, 12)
            }
        }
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
        let list = summaryRows(d, st, L)
        return VStack(alignment: .leading, spacing: 0) {
            DebtCapRow(title: "Summary")
            ForEach(Array(list.enumerated()), id: \.offset) { k, r in
                LoanFactRow(label: r.0, value: r.1, note: r.2, first: k == 0)
            }
            HStack(spacing: 8) {
                DebtPill("Edit loan") { router.form = .debt(d) }
                DebtPill("Delete", kind: .danger) { confirmDelete = true }
                    .accessibilityLabel("Delete \(d.name)")
            }
            .padding(.top, 6).padding(.bottom, 4)
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private func summaryRows(_ d: Debt, _ st: LoanState, _ L: Ledger) -> [(String, String, String?)] {
        let start = st.schedule.first.map { DateKit.monthLabel(String($0.date.prefix(7)), short: true) } ?? "—"
        let endYm = st.endsYm ?? st.schedule.last.map { String($0.date.prefix(7)) }
        let end = endYm.map { DateKit.monthLabel($0, short: true) } ?? "—"
        let fee = d.fee ?? 0
        let changes: [RateChange] = (d.rateChanges ?? []).sorted { $0.from < $1.from }
        let rateNow = Loans.rateAt(d, L.calendarYm)
        var rows: [(String, String, String?)] = [
            ("Borrowed", L.money.f(st.principal), d.lender),
            ("Outstanding", L.money.f(st.balance), nil),
            ("Installment", "\(L.money.f(st.installment)) a month", nil),
            ("Rate", rateText(st), nil),
        ]
        if !changes.isEmpty && rateNow != st.rate { rows.append(("Rate now", "\(pctText(rateNow))%", nil)) }
        for c in changes {
            rows.append(("From \(DateKit.monthLabel(c.from, short: true))", "\(pctText(c.rate))%", "Rate change"))
        }
        rows += [
            ("Term", st.termMonths.map(termText) ?? "Not set", "\(start) → \(end)"),
            ("Interest paid", L.money.f(st.interestPaid), nil),
            ("Interest to go", L.money.f(st.interestLeft), nil),
            ("Total left to pay", L.money.f(st.totalLeft), nil),
            ("Settle today", L.money.f(st.settlement), fee > 0 ? "Includes a \(pctText(fee))% fee" : nil),
        ]
        return rows
    }

    // MARK: Schedule

    private func scheduleCard(_ st: LoanState, _ L: Ledger) -> some View {
        let rows = st.schedule
        let next: Int? = st.balance > 0.005 && st.installmentsPaid < rows.count ? rows[st.installmentsPaid].n : nil
        let paidN = rows.filter(\.paid).count
        return VStack(alignment: .leading, spacing: 0) {
            DebtCapRow(title: "Schedule", trailing: "\(paidN) of \(rows.count) paid")
            if st.simple {
                PlanSoftNote("Estimated from the balance and monthly payment. Add the loan details for the bank’s schedule.")
            }
            if rows.isEmpty {
                PlanSoftNote("Nothing left to schedule.")
            } else {
                LoanScheduleList(rows: rows, paid: { $0.paid }, next: next, rowHeight: scheduleRowHeight,
                                 money: L.money, paidWord: "Paid")
                    .padding(.bottom, 4)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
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
            DebtCapRow(title: "Payments made", trailing: list.isEmpty ? nil : L.money.f(total))
            ForEach(Array(list.enumerated()), id: \.element.id) { k, t in
                EntryButton(tx: t, ledger: L, first: k == 0)
            }
            if list.isEmpty {
                PlanSoftNote(emptyText)
            } else {
                Text("Tap a payment to edit it; touch and hold to delete it.").font(.geist(12)).foregroundStyle(Tok.sub)
                    .padding(.top, 8).padding(.bottom, 6)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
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
                        LineGlyph(name: "chevron.left", size: 16, weight: 2.4)
                            .foregroundStyle(Tok.text).frame(width: 34, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Earlier month")
                    Text(DateKit.monthLabel(c.from, short: true)).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                    Button { $c.wrappedValue.from = DateKit.addMonths(c.from, 1) } label: {
                        LineGlyph(name: "chevron.right", size: 16, weight: 2.4)
                            .foregroundStyle(Tok.text).frame(width: 34, height: 44).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Later month")
                }
                .buttonStyle(.press)
                CreamField(placeholder: "Rate %", text: $c.rate, keyboard: .decimalPad)
                Button { changes.removeAll { $0.id == c.id } } label: {
                    LineGlyph(name: "xmark", size: 16, weight: 2.4)
                        .foregroundStyle(Tok.sub).frame(width: 40, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("Remove rate change")
            }
            .padding(.bottom, 8)
        }
        DebtPill("Add a rate change") {
            let start = changes.last?.from ?? DateKit.addMonths(DateKit.ym(Date()), 1)
            changes.append(RateChangeRow(from: changes.isEmpty ? start : DateKit.addMonths(start, 1), rate: rate))
        }
        Text("For a variable rate: from that month on, the installment is worked out again over the months left.")
            .font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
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
