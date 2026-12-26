import SwiftUI

// MARK: Debts

/// More › Debts (Debt7Duo / Debt7Fold / Debt7Up), on `SplitPage`. It replaces the old Debt &
/// cards screen and the debt jars.
/// List: "All debts" with the total, the Payoff plan item (debt-free by, paid each month), the
/// cards drawn as payment cards, the loans with their paid rings, "+ Add a loan or card".
/// Details: the payoff plan (debt-free date, monthly amount, Highest interest first / Smallest
/// first, extra each month) and "Pay off in this order"; a card (its big face, owed this
/// statement, the Pay pill — Pay in full, Minimum or Other amount, each opening the keypad,
/// never a one-tap payment — its installment plans, Edit card, Add an installment plan); a loan
/// (the big ring, left to pay, Hold to pay the next installment, the last payments, Pay extra
/// once and Loan details: the loan's own page with the schedule, payments, settle early and
/// delete). Open Duo: list left, details right; the rail's Back returns to More. Folded and
/// upright: one column; picking an item opens its details in place of the list, with Back to
/// the list.
@MainActor
struct DebtView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.halfPane) private var halfPane
    /// Whose details show: `DebtView.payoff`, a loan's id or a card's account id.
    @State private var sel: String = DebtView.payoff
    /// Folded / upright: the details are open in place of the list.
    @State private var narrowOpen = false
    /// The picked loan's Pay extra once panel.
    @State private var extraOpen = false

    static let payoff = "payoff"

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            if !wide && narrowOpen && !Self.isEmpty(L) {
                DebtNarrowPage(cap: pageCap(L), title: pageTitle(L), back: { closeDetail() }) {
                    detailPart(L)
                }
                .transition(.opacity)
            } else {
                page(L)
            }
        } else {
            SplitPage(title: "Debts", cap: "More", route: .debt) {
                EmptyView()
            } detail: {
                EmptyView()
            }
        }
    }

    private func page(_ L: Ledger) -> some View {
        SplitPage(title: "Debts", cap: "More", route: .debt, note: headNote(L), spacing: 0) {
            listPart(L)
        } detail: {
            if wide && !Self.isEmpty(L) {
                detailHead(L).padding(.top, 18)
                detailPart(L)
            }
        }
    }

    private static func isEmpty(_ L: Ledger) -> Bool { L.loans.isEmpty && L.cards.isEmpty }

    /// "2 loans · 3 cards"
    private func headNote(_ L: Ledger) -> String? {
        let n = L.loans.count, c = L.cards.count
        guard n + c > 0 else { return nil }
        var parts: [String] = []
        if n > 0 { parts.append("\(n) loan" + (n == 1 ? "" : "s")) }
        if c > 0 { parts.append("\(c) card" + (c == 1 ? "" : "s")) }
        return parts.joined(separator: " · ")
    }

    /// The picked item, or the payoff plan when nothing (or something since deleted) is picked.
    private func current(_ L: Ledger) -> String {
        if sel == Self.payoff { return sel }
        if L.loans.contains(where: { $0.id == sel }) || L.cards.contains(where: { $0.id == sel }) { return sel }
        return Self.payoff
    }

    private func pick(_ id: String) {
        if id != sel { extraOpen = false }
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { sel = id }
        } else {
            sel = id
            withAnimation(Motion.pick(reduce)) { narrowOpen = true }
        }
    }

    private func closeDetail() {
        withAnimation(Motion.pick(reduce)) { narrowOpen = false }
    }

    /// The details' caption: "Debts", "Debts · Card", "Debts · Loan".
    private func pageCap(_ L: Ledger) -> String {
        let id = current(L)
        if L.loans.contains(where: { $0.id == id }) { return "Debts · Loan" }
        if L.cards.contains(where: { $0.id == id }) { return "Debts · Card" }
        return "Debts"
    }

    /// The details' title: "Payoff plan", the card's or the loan's name.
    private func pageTitle(_ L: Ledger) -> String {
        let id = current(L)
        if let d = L.loans.first(where: { $0.id == id }) { return d.name }
        if let a = L.cards.first(where: { $0.id == id }) {
            return DebtText.cardFaceName(a, L, owner: L.cards.count >= 4)
        }
        return "Payoff plan"
    }

    // MARK: Payoff numbers

    /// What the Payoff plan item and card show, worked out once.
    private struct Summary {
        /// Debts in the plan (loans, card plans and cards still owing).
        var count: Int
        var total: Double
        /// "Mar 2029", "Not at this rate", "Debt-free"
        var free: String
        var freeLabel: String
        /// "AED 3,758"
        var monthly: String
        /// "AED 3,258 in set payments plus AED 500 extra"
        var split: String
        /// "Highest interest first" / "Smallest first"
        var how: String
        var stuck: Bool
        /// The faster date (freed payments and the extra go to the next debt).
        var faster: String
        /// "AED 3,758": set payments plus extra, what the faster date keeps paying.
        var fasterMonthly: String
    }

    private func summary(_ L: Ledger) -> Summary {
        let debts = L.allDebts
        // "Debt-free by" is the normal date: each debt on its own payment, nothing rolled over,
        // loans and plans on their agreed end month (as on each loan's page).
        let plan = L.payoffNormal
        let none = debts.isEmpty
        let stuck = !none && plan.months >= 720
        let total: Double = debts.reduce(0.0) { $0 + $1.balance }
        let setPay: Double = L.debtMonthly
        let extra: Double = L.extraPayment
        let free: String = none ? "Debt-free" : L.payoffLabel(plan.months)
        let faster: String = none ? "Debt-free" : L.payoffLabel(L.payoffFaster.months)
        let split: String
        if none {
            split = "Nothing owed. Enjoy it."
        } else if stuck {
            split = "The payments don’t cover the interest. Add a bit more each month."
        } else if extra > 0.005 {
            split = "\(L.money.f(setPay)) in set payments plus \(L.money.f(extra)) extra"
        } else {
            split = "\(L.money.f(setPay)) in set payments, nothing extra"
        }
        let how: String = L.strategy == "snowball" ? "Smallest first" : "Highest interest first"
        return Summary(count: debts.count, total: total, free: free, freeLabel: none ? "No debt" : "Debt-free by",
                       monthly: L.money.f(none ? 0 : setPay + extra), split: split, how: how, stuck: stuck,
                       faster: faster, fasterMonthly: L.money.f(L.fasterMonthly))
    }

    // MARK: List

    @ViewBuilder
    private func listPart(_ L: Ledger) -> some View {
        if Self.isEmpty(L) {
            emptyCard
                .padding(.top, wide ? 18 : 0)
                .rise(0)
        } else {
            let on: String = wide ? current(L) : ""
            let s = summary(L)
            DebtLay(title: "All debts", value: L.money.f(s.total), top: 16)
                .padding(.top, wide ? 18 : 0)
            payoffItem(s, on: on == Self.payoff)
                .padding(.bottom, 12)
                .rise(0)
            if !L.cards.isEmpty {
                cardsPart(L, on: on).rise(1)
            }
            if !L.loans.isEmpty {
                loansPart(L, on: on).rise(2)
            }
            addButton
                .padding(.top, 4)
        }
    }

    /// "Cards · 3 / AED 5,610", then each card as a payment card (136pt, 10 apart).
    @ViewBuilder
    private func cardsPart(_ L: Ledger, on: String) -> some View {
        let many = L.cards.count >= 4
        let sum: Double = L.cards.reduce(0.0) { $0 + L.cardState($1).owedOnCard }
        DebtLay(title: "Cards · \(L.cards.count)", value: L.money.f(sum), top: 10)
        ForEach(Array(L.cards.enumerated()), id: \.element.id) { k, a in
            cardItem(a, L, index: k, many: many, on: on == a.id)
                .padding(.bottom, 10)
        }
    }

    /// "Loans · 2 / AED 87,250", then each loan with its paid ring (12 apart).
    @ViewBuilder
    private func loansPart(_ L: Ledger, on: String) -> some View {
        let sum: Double = L.loans.reduce(0.0) { $0 + max(0, L.loanState($1).balance) }
        DebtLay(title: "Loans · \(L.loans.count)", value: L.money.f(sum), top: 10)
        ForEach(L.loans) { d in
            loanItem(d, L, on: on == d.id)
                .padding(.bottom, 12)
        }
    }

    /// The Payoff plan item (".card.icard", 14 × 16): "Payoff plan" (15pt medium), the order
    /// (12pt soft) and a chevron; 10 below, "Debt-free by" and "Paid each month" (12pt) over
    /// their figures (19pt semibold), side by side.
    private func payoffItem(_ s: Summary, on: Bool) -> some View {
        Button { pick(Self.payoff) } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("Payoff plan").font(.geist(15, .medium)).foregroundStyle(Tok.text)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(s.how).font(.geist(12)).foregroundStyle(Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    LineGlyph(name: "chevron.right", size: 18, weight: 2.2)
                        .foregroundStyle(Tok.text)
                        .opacity(0.6)
                }
                HStack(alignment: .top, spacing: 10) {
                    DebtSmallFigure(label: s.freeLabel, value: s.free, hot: s.stuck)
                    DebtSmallFigure(label: "Paid each month", value: s.monthly, hot: false)
                }
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { DebtItemGlass(radius: 34, on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Payoff plan, \(s.freeLabel.lowercased()) \(s.free), \(s.monthly) a month")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .accessibilityHint("Shows the payoff plan")
    }

    /// A loan (".card.loan", 26pt corners, 14 × 16, 14pt gaps): the paid ring, the name (15pt
    /// medium) over "31 of 60 paid · ends Dec 2029" (12pt medium), what's left (16pt medium)
    /// over "AED 2,210 a month" (11pt). Touch and hold: Edit loan, the loan's own page.
    private func loanItem(_ d: Debt, _ L: Ledger, on: Bool) -> some View {
        let st = L.loanState(d)
        let f = DebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let progress = loanProgressText(st)
        let left = L.money.f(max(0, st.balance))
        let each: String = done ? "Paid off" : "\(L.money.f(st.installment)) a month"
        let aria: String = "\(d.name), \(Int((f * 100).rounded()))% paid, \(left) left, \(progress)"
        return Button { pick(d.id) } label: {
            HStack(spacing: 14) {
                DebtPaidRing(fraction: f)
                VStack(alignment: .leading, spacing: 3) {
                    Text(d.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(progress).font(.geist(12, .medium)).foregroundStyle(Tok.sub).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(left).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                    Text(each).font(.geist(11)).foregroundStyle(Tok.sub)
                }
                .lineLimit(1).fixedSize()
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { DebtItemGlass(radius: 26, on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .contextMenu {
            Button { router.form = .debt(d) } label: { Label("Edit loan", systemImage: "pencil") }
            Button { router.open(.loan(d.id)) } label: { Label("Loan details", systemImage: "list.bullet") }
        }
        .accessibilityAction(named: "Edit loan") { router.form = .debt(d) }
        .accessibilityAction(named: "Loan details") { router.open(.loan(d.id)) }
    }

    /// A card as a payment card (".pcard.mini", 136pt): its name, "Owed AED 3,150", the chip,
    /// "•••• 0937", "Due Dec 20 · 21% used" and the limit bar. Touch and hold: the payment
    /// choices, Edit card, Add an installment plan.
    private func cardItem(_ a: Account, _ L: Ledger, index: Int, many: Bool, on: Bool) -> some View {
        let cs = L.cardState(a)
        let name = DebtText.cardFaceName(a, L, owner: many)
        let last4 = a.last4 ?? ""
        let due = DebtText.cardDue(cs)
        let limited = (cs.limit ?? 0) > 0
        let used = Int(((cs.utilisation ?? 0) * 100).rounded())
        var aria: String = name + (last4.isEmpty ? "" : " ending \(last4)") + ", \(L.money.f(cs.owedOnCard)) owed"
        if limited { aria += ", \(used)% of the limit used" }
        aria += cs.nextDue.map { ", due " + DebtText.monthDay($0) } ?? ""
        return Button { pick(a.id) } label: {
            PayCardFace(name: name, tagLabel: "Owed", tagValue: L.money.f(cs.owedOnCard), last4: last4, foot: due,
                        used: limited ? (cs.utilisation ?? 0) : nil, palette: index, selected: on, height: 136)
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .contextMenu { cardMenu(a, cs, L) }
        .accessibilityAction(named: "Edit card") { router.form = .account(a) }
        .modifier(DebtCardActions(owes: cs.owedOnCard > 0.005, minimum: { payCard(a, cs.minDue, L) },
                                  other: { payCard(a, nil, L) }, addPlan: { router.form = .cardPlan(nil, a.id) }))
    }

    // MARK: Add

    @ViewBuilder
    private var addItems: some View {
        Button { router.form = .debt(nil) } label: { Label("Loan", systemImage: "building.columns") }
        Button { router.form = .newCard } label: { Label("Credit card", systemImage: "creditcard") }
        Button { router.form = .cardPlan(nil, nil) } label: { Label("Installment plan", systemImage: "calendar.badge.plus") }
    }

    /// "+ Add a loan or card" (".gg" 44pt, 14pt semibold, 18pt sides) at the end of the list:
    /// a loan, a card or an installment plan.
    private var addButton: some View {
        Menu { addItems } label: {
            DebtGlassLabel(text: "+ Add a loan or card", height: 44, fontSize: 14, hPad: 18)
        }
        .accessibilityLabel("Add a loan, card or installment plan")
    }

    /// Duo5StatesEmpty: "No debts or cards" (padding 18, 26pt emoji, 17pt title, 14pt text,
    /// a 44pt glass pill).
    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("💳").font(.system(size: 26)).accessibilityHidden(true)
            Text("No debts or cards").font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
            Text("Add a loan or card plan to see payments and a debt-free date.")
                .font(.geist(14)).foregroundStyle(DebtInk.soft).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Menu { addItems } label: {
                DebtGlassLabel(text: "Add a loan or card", height: 44, fontSize: 14, hPad: 16)
            }
            .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    // MARK: Details

    /// Open Duo: the details' caption over what's open (22pt semibold), 4 in, 12 below.
    private func detailHead(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(pageCap(L))
            Text(pageTitle(L)).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
    }

    @ViewBuilder
    private func detailPart(_ L: Ledger) -> some View {
        let id = current(L)
        if let d = L.loans.first(where: { $0.id == id }) {
            loanDetail(d, L)
        } else if let k = L.cards.firstIndex(where: { $0.id == id }) {
            cardDetail(L.cards[k], L, index: k)
        } else if !Self.isEmpty(L) {
            payoffCard(L).padding(.bottom, 12).rise(0)
            orderCard(L).padding(.bottom, 12).rise(1)
        }
    }

    // MARK: Payoff plan

    /// The payoff plan (".card", 22): "PAYOFF PLAN · ALL 5 DEBTS"; Debt-free by and Paid each
    /// month (12pt over 28pt semibold), 10 below; the split (12pt, 6 below); the order chips
    /// (38pt, 13pt, 14 below) and what the order does (12pt, 8 below); Extra each month (14
    /// below); the note about Budget (12pt, 8 below).
    private func payoffCard(_ L: Ledger) -> some View {
        let s = summary(L)
        let avalanche = L.strategy != "snowball"
        let note: String = avalanche ? "Pays the least interest overall." : "Clears small debts first, so you see progress sooner."
        let cap: String = s.count == 0 ? "Payoff plan"
            : s.count == 1 ? "Payoff plan · 1 debt" : "Payoff plan · all \(s.count) debts"
        return VStack(alignment: .leading, spacing: 0) {
            Cap(cap)
            HStack(alignment: .top, spacing: 12) {
                DebtBigFigure(label: s.freeLabel, value: s.free, hot: s.stuck)
                DebtBigFigure(label: "Paid each month", value: s.monthly, hot: false)
            }
            .padding(.top, 10)
            Text(s.split).font(.geist(12)).foregroundStyle(s.stuck ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if s.count > 0 {
                // The faster date second: freed payments (and the extra) go to the next debt.
                Text("Faster: keep paying \(s.fasterMonthly) a month · \(s.faster)")
                    .font(.geist(13, .medium)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                Text("Faster means when a debt ends, its payment goes to the next one.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            FlowRow(spacing: 8) {
                Chip("Highest interest first", on: avalanche, height: 38, fontSize: 13, hPad: 14) {
                    store.setStrategy("avalanche")
                }
                Chip("Smallest first", on: !avalanche, height: 38, fontSize: 13, hPad: 14) {
                    store.setStrategy("snowball")
                }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Payoff order")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            extraStepper(L).padding(.top, 14)
            Text("The monthly total is the Debt payments bill in Budget, so both stay the same number.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .glassCard()
    }

    /// "Extra each month" (15pt) with the 40pt round − and + (250 a step) around the amount
    /// (16pt semibold, 76 wide, centred), 10 apart.
    private func extraStepper(_ L: Ledger) -> some View {
        let extra = L.extraPayment
        return HStack(spacing: 10) {
            Text("Extra each month").font(.geist(15)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: "Pay 250 less", size: 40) { store.setExtra(max(0, extra - 250)) }
            Text(L.money.f(extra)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).fixedSize()
                .frame(minWidth: 76)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: extra)
                .accessibilityLabel("Extra each month, \(L.money.f(extra))")
            RoundButton(icon: "plus", label: "Pay 250 more", size: 40) { store.setExtra(extra + 250) }
        }
        .frame(minHeight: 40)
    }

    /// "Pay off in this order" (".card" 12 × 18): a numbered row per debt still owing, in the
    /// plan's order: its name (14pt) over "AED 1,820 · 36% a year" (12pt), and when it's paid
    /// off (14pt medium).
    private func orderCard(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let plan = L.payoffNormal
        let fast = L.payoffFaster
        let rows: [DebtLine] = plan.order.compactMap { id in debts.first(where: { $0.id == id }) }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pay off in this order").padding(.top, 4).padding(.bottom, 6)
            if rows.isEmpty {
                PlanSoftNote("Nothing owed.")
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, line in
                DebtLineRow(title: orderTitle(line, L), sub: "\(L.money.f(line.balance)) · \(DebtText.aprLine(line.apr))",
                            value: paidOffText(line, plan, L), first: k == 0, value2: fasterText(line, fast, L)) {
                    DebtNumberTile(n: k + 1)
                }
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    /// A card by its face name, a card plan as "Phone installments", a loan by its name.
    private func orderTitle(_ line: DebtLine, _ L: Ledger) -> String {
        if let a = L.cards.first(where: { $0.id == line.id }) {
            return DebtText.cardFaceName(a, L, owner: L.cards.count >= 4)
        }
        if let p = L.plans.first(where: { $0.id == line.id }) { return DebtText.planTitle(p) }
        return line.name
    }

    /// "Paid off Apr 2027" (the normal date), or "Not at this rate" when the plan never clears it.
    private func paidOffText(_ line: DebtLine, _ plan: DebtPlan, _ L: Ledger) -> String {
        guard let m = plan.done[line.id] else { return "Not at this rate" }
        return "Paid off " + L.payoffLabel(m)
    }

    /// "Faster Jan 2027": the same debt when freed payments and the extra roll over.
    private func fasterText(_ line: DebtLine, _ plan: DebtPlan, _ L: Ledger) -> String? {
        guard let m = plan.done[line.id] else { return nil }
        return "Faster " + L.payoffLabel(m)
    }

    // MARK: Loan details

    /// The loan's card, Hold to pay the next installment (48pt, where the board's card details
    /// hold their pay), Last payments, then Pay extra once and Loan details.
    @ViewBuilder
    private func loanDetail(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        let done = st.balance <= 0.005
        loanCard(d, st, L).padding(.bottom, 12).rise(0)
        if !done {
            LoanHoldPay(loan: d, ledger: L, compact: false, full: true, height: 48)
                .padding(.bottom, 14)
        }
        lastPayments(d, L).padding(.bottom, 12).rise(1)
        FlowRow(spacing: 8) {
            if !done {
                GlowButton(extraOpen ? "Hide extra" : "Pay extra once", height: 44, fontSize: 14, hPad: 18) {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen.toggle() }
                }
                .accessibilityValue(Text(extraOpen ? "Open" : "Closed"))
            }
            GlowButton("Loan details", height: 44, fontSize: 14, hPad: 18) { router.open(.loan(d.id)) }
                .accessibilityHint("Schedule, payments, settle early, edit and delete")
        }
        if extraOpen && !done {
            LoanExtraPanel(loan: d, ledger: L, topLine: false) {
                withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen = false }
            }
            .glassCard()
            .padding(.top, 12)
            .transition(.opacity)
        }
    }

    /// The loan's card (".card", 22): the big ring (120pt) and, 18 beside it, "Left to pay"
    /// (13pt) over the amount (28pt semibold) and "31 of 60 payments made" (12pt); 14 below,
    /// Each month, Next payment, Ends and Rate two by two.
    private func loanCard(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let f = DebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let made: String = st.termMonths.map { "\(st.installmentsPaid) of \($0) payments made" }
            ?? "\(Int((st.progress * 100).rounded()))% repaid"
        let next: String = done ? "—" : (st.nextDue.map { DebtText.monthDay($0) } ?? "—")
        let ends: String = st.endsYm.map { DateKit.monthLabel($0, short: true) } ?? (done ? "Paid off" : "Not at this rate")
        let facts: [(String, String)] = [
            ("Each month", L.money.f(st.installment)),
            ("Next payment", next),
            ("Ends", ends),
            ("Rate", st.simple ? "Not set" : DebtText.rateLabel(st)),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 18) {
                DebtPaidRing(fraction: f, size: 120)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(String(Int((f * 100).rounded())) + "% paid")
                VStack(alignment: .leading, spacing: 0) {
                    Text(done ? "Paid off" : "Left to pay").font(.geist(13)).foregroundStyle(Tok.sub2)
                    Text(L.money.f(max(0, st.balance))).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                        .animation(Motion.pick(reduce), value: st.balance)
                    Text(done ? "All repaid" : made).font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            DebtFacts(facts: facts).padding(.top, 14)
            if st.simple {
                DebtPill("Add the loan details for a full schedule") { router.form = .debt(d) }
                    .padding(.top, 14)
            }
        }
        .glassCard()
    }

    /// "Last payments" (".card" 12 × 18): the three newest, "Payment 31" (14pt) over its date
    /// (12pt), the amount (14pt medium).
    private func lastPayments(_ d: Debt, _ L: Ledger) -> some View {
        let rows = Self.paymentRows(d, L)
        let before = d.paidBefore ?? 0
        let empty: String = before > 0
            ? "No payments logged in Twofold yet (\(before) were paid before)."
            : "No payments logged yet."
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Last payments").padding(.top, 4).padding(.bottom, 6)
            if rows.isEmpty {
                PlanSoftNote(empty)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, r in
                DebtLineRow(title: r.title, sub: r.sub, value: r.amount, first: k == 0) {
                    EmptyView()
                }
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private struct PayRow: Identifiable {
        var id: String
        var title: String
        var sub: String
        var amount: String
    }

    /// The loan's three newest entries. Installments are numbered after the ones paid before
    /// Twofold ("Payment 31"); an extra payment says so.
    private static func paymentRows(_ d: Debt, _ L: Ledger) -> [PayRow] {
        let all: [Tx] = L.loanPayments(d)
        let installments: [Tx] = all.filter { $0.debtPart != "extra" && $0.debtPart != "fee" }.sorted(by: earlier)
        let before = d.paidBefore ?? 0
        var number: [String: Int] = [:]
        for (k, t) in installments.enumerated() { number[t.id] = before + k + 1 }
        let newest: [Tx] = Array(all.sorted { earlier($1, $0) }.prefix(3))
        return newest.map { (t: Tx) -> PayRow in
            let title: String
            if let n = number[t.id] {
                title = "Payment \(n)"
            } else if t.debtPart == "fee" {
                title = "Fee"
            } else {
                title = "Extra payment"
            }
            return PayRow(id: t.id, title: title, sub: DebtText.monthDay(t.date), amount: L.money.f(t.amt))
        }
    }

    /// By date, then by when it was logged.
    private static func earlier(_ a: Tx, _ b: Tx) -> Bool {
        if a.date != b.date { return a.date < b.date }
        return (a.createdAt ?? .distantPast) < (b.createdAt ?? .distantPast)
    }

    // MARK: Card details

    /// The big card face, "Owed this statement" with its facts, the Pay pill (where the board
    /// holds its pay), the card's installment plans, then Edit card and Add an installment plan.
    @ViewBuilder
    private func cardDetail(_ a: Account, _ L: Ledger, index: Int) -> some View {
        let cs = L.cardState(a)
        bigFace(a, cs, L, index: index).padding(.bottom, 14).rise(0)
        owedCard(a, cs, L).padding(.bottom, 12).rise(1)
        payPill(a, cs, L).padding(.bottom, 14)
        if !L.plansOnCard(a.id).isEmpty {
            plansCard(a, L).padding(.bottom, 12).rise(2)
        }
        FlowRow(spacing: 8) {
            GlowButton("Edit card", height: 44, fontSize: 14, hPad: 18) { router.form = .account(a) }
            GlowButton("Add an installment plan", height: 44, fontSize: 14, hPad: 18) {
                router.form = .cardPlan(nil, a.id)
            }
        }
    }

    /// The big face (".pcard.big": 1.586, at most 360 wide): the name, "Limit AED 15,000",
    /// the masked number, who holds it and the limit bar.
    private func bigFace(_ a: Account, _ cs: CardPlanState, _ L: Ledger, index: Int) -> some View {
        let many = L.cards.count >= 4
        let limit: Double = cs.limit ?? 0
        let used: Double = cs.utilisation ?? 0
        let who: String = a.who == .joint ? "Shared card" : L.name(a.who)
        let name = DebtText.cardFaceName(a, L, owner: many)
        let last4 = a.last4 ?? ""
        let aria: String = name + (last4.isEmpty ? "" : " ending \(last4)")
            + (limit > 0 ? ", limit \(L.money.f(limit)), \(Int((used * 100).rounded()))% used" : "")
        return PayCardFace(name: name,
                           tagLabel: limit > 0 ? "Limit" : "Owed",
                           tagValue: L.money.f(limit > 0 ? limit : cs.owedOnCard),
                           last4: last4, foot: who, used: limit > 0 ? used : nil,
                           palette: index, big: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(aria)
    }

    /// ".card" (22): "Owed this statement" (13pt) over the amount (32pt semibold), what share of
    /// the limit it uses (12pt, 4 below), then Statement due, Minimum, Interest and Limit left.
    private func owedCard(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        let limit: Double = cs.limit ?? 0
        let used = Int(((cs.utilisation ?? 0) * 100).rounded())
        let owes = cs.owedOnCard > 0.005
        let barNote: String = limit > 0 ? "\(used)% of the \(L.money.f(limit)) limit used" : "No limit set"
        let facts: [(String, String)] = [
            ("Statement due", cs.nextDue.map { DebtText.monthDay($0) } ?? "Not set"),
            ("Minimum", L.money.f(owes ? cs.minDue : 0)),
            ("Interest", DebtText.aprLine(cs.apr)),
            ("Limit left", limit > 0 ? L.money.f(max(0, limit - cs.owed)) : "No limit"),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            Text("Owed this statement").font(.geist(13)).foregroundStyle(Tok.sub2)
            Text(L.money.f(cs.owedOnCard)).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: cs.owedOnCard)
            Text(barNote).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            DebtFacts(facts: facts).padding(.top, 14)
        }
        .glassCard()
    }

    /// Cards keep the keypad (the owner's call): the 48pt Pay pill opens Pay in full, Minimum
    /// or Other amount, each opening Add entry as a transfer to the card. Nothing owed: a note.
    @ViewBuilder
    private func payPill(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        if cs.owedOnCard > 0.005 {
            Menu { payItems(a, cs, L) } label: {
                DebtGlassLabel(text: "Pay \(L.money.f(cs.owedOnCard))", height: 48, fontSize: 16, hPad: 26,
                               weight: .medium, full: true)
            }
            .accessibilityLabel("Pay \(a.name), \(L.money.f(cs.owedOnCard)) on the card")
            .accessibilityHint("Pay in full, the minimum or another amount")
        } else {
            let anyActive = L.plansOnCard(a.id).contains { !L.planState($0).done }
            Text(anyActive ? "Nothing on the card. The plans bill themselves each month." : "Nothing owed on this card.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    /// "2 installment plans" (".card" 12 × 18): each plan (opens its page).
    private func plansCard(_ a: Account, _ L: Ledger) -> some View {
        let plans = L.plansOnCard(a.id)
        let title: String = "\(plans.count) installment plan" + (plans.count == 1 ? "" : "s")
        return VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.top, 4).padding(.bottom, 6)
            ForEach(Array(plans.enumerated()), id: \.element.id) { k, p in
                PlanRowButton(plan: p, ledger: L, line: 0, topLine: k > 0, showLeft: false)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Card payments (keypad)

    /// Touch and hold a card: the same payment choices as the Pay pill, edit the card, add an
    /// installment plan.
    @ViewBuilder
    private func cardMenu(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        if cs.owedOnCard > 0.005 { payItems(a, cs, L) }
        Button { router.form = .account(a) } label: { Label("Edit card", systemImage: "pencil") }
        Button { router.form = .cardPlan(nil, a.id) } label: { Label("Add an installment plan", systemImage: "calendar.badge.plus") }
    }

    /// Pay in full, Minimum and Other amount, under what paying only the minimum costs.
    @ViewBuilder
    private func payItems(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        Section(minimumNote(cs, L)) {
            Button { payCard(a, cs.owedOnCard, L) } label: {
                Label("Pay in full, \(L.money.f(cs.owedOnCard))", systemImage: "checkmark.circle")
            }
            Button { payCard(a, cs.minDue, L) } label: {
                Label("Minimum, \(L.money.f(cs.minDue))", systemImage: "arrow.right.circle")
            }
            Button { payCard(a, nil, L) } label: { Label("Other amount", systemImage: "number") }
        }
    }

    /// "Only the minimum: 14 months and AED 320 interest. Includes AED 700 of installments."
    private func minimumNote(_ cs: CardPlanState, _ L: Ledger) -> String {
        let months = cs.minOnly.months
        var s: String = cs.minOnly.never
            ? "Paying only the minimum, it’s never paid off."
            : "Only the minimum: \(months) month" + (months == 1 ? "" : "s") + " and \(L.money.f(cs.minOnly.interest)) interest."
        if cs.billedThisCycle > 0.005 {
            s += " The minimum includes \(L.money.f(cs.billedThisCycle)) of installments, due in full."
        }
        return s
    }

    /// Opens the entry keypad as a transfer from the main account to the card (the amount
    /// filled in for full and minimum, empty for another amount).
    private func payCard(_ a: Account, _ amount: Double?, _ L: Ledger) {
        let from = L.mainAccountId == a.id ? L.accounts.first(where: { $0.type != .card })?.id : L.mainAccountId
        router.add(store, L) { d in
            d.type = .transfer
            d.acct = from ?? ""
            d.to = a.id
            if let amount { d.amt = EntryDraft.keypadAmount(amount) }
            d.name = "\(a.name) payment"
        }
    }
}

// MARK: Pieces

/// Folded and upright (Debt7Fold / Debt7Up, an item picked): the details in place of the list.
/// Back (the 50pt nav-glass circle, 12 before the title) beside the caption over what's open
/// (24pt semibold), 4 in and 14 above the cards; the page's padding (18 top; 16 left and 8
/// before the folded rail, else 18; 24 below with the rail, else 20).
@MainActor
private struct DebtNarrowPage<Content: View>: View {
    var cap: String
    var title: String
    var back: () -> Void
    @ViewBuilder var content: Content
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    Button(action: back) {
                        LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                            .foregroundStyle(Tok.text)
                            .frame(width: 50, height: 50)
                            .navGlass(radius: 25)
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle(scale: 0.94))
                    .accessibilityLabel("Back to Debts")
                    VStack(alignment: .leading, spacing: 2) {
                        Cap(cap)
                        Text(title).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                            .foregroundStyle(Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 14)
                content
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// A list group's heading (".lay": 11pt medium, .08em, uppercase, soft; the total on the
/// right): 16 above the first, 10 above the others, 10 below, 6 in.
private struct DebtLay: View {
    var title: String
    var value: String
    var top: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(value.uppercased()).font(.geist(11, .medium)).tracking(em: 0.08, size: 11)
                .lineLimit(1).fixedSize()
        }
        .foregroundStyle(Tok.sub)
        .lineBox(1, size: 11)
        .padding(.top, top).padding(.bottom, 10).padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The Payoff plan item's figures (".paysum"): label 12pt soft over the value (19pt
/// semibold, -.01em), 2 apart, each half the width.
private struct DebtSmallFigure: View {
    var label: String
    var value: String
    var hot: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            Text(value).font(.geist(19, .semibold)).tracking(em: -0.01, size: 19)
                .foregroundStyle(hot ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The payoff card's figures: label 12pt soft over the value (28pt semibold, -.02em).
private struct DebtBigFigure: View {
    var label: String
    var value: String
    var hot: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            Text(value).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
                .foregroundStyle(hot ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Facts two by two (".facts": 12 apart, 14 below what's above): label 12pt soft over the
/// value (16pt medium), 2 apart.
private struct DebtFacts: View {
    var facts: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(stride(from: 0, to: facts.count, by: 2)), id: \.self) { i in
                HStack(alignment: .top, spacing: 12) {
                    fact(i)
                    if i + 1 < facts.count {
                        fact(i + 1)
                    } else {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
            }
        }
    }

    private func fact(_ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(facts[i].0).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            Text(facts[i].1).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A row in a details card (".lrow2": 10 above and below, 12 gaps, a hairline above all but
/// the first): an optional leading tile, the title (14pt) over its line (12pt soft, 2 below),
/// the value on the right (14pt medium).
private struct DebtLineRow<Leading: View>: View {
    var title: String
    var sub: String
    var value: String
    var first: Bool
    /// A second, smaller date under the value (the faster payoff date).
    var value2: String? = nil
    @ViewBuilder var leading: Leading

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(14)).foregroundStyle(Tok.text).lineLimit(1)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(1).fixedSize()
                if let value2 {
                    Text(value2).font(.geist(12)).foregroundStyle(Tok.sub)
                        .lineLimit(1).fixedSize()
                }
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) {
            if !first {
                // border-top: 1px var(--b9): Night rgba(255,255,255,.06), Paper rgba(22,32,27,.08)
                Rectangle().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)).frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// VoiceOver's way to the card menu: Pay the minimum and Pay another amount (when something
/// is owed) and Add an installment plan.
private struct DebtCardActions: ViewModifier {
    var owes: Bool
    var minimum: () -> Void
    var other: () -> Void
    var addPlan: () -> Void

    func body(content: Content) -> some View {
        if owes {
            content
                .accessibilityAction(named: "Pay the minimum", minimum)
                .accessibilityAction(named: "Pay another amount", other)
                .accessibilityAction(named: "Add an installment plan", addPlan)
        } else {
            content
                .accessibilityAction(named: "Add an installment plan", addPlan)
        }
    }
}

/// A list item's glass (".card"), and when it's the picked one the 1.5pt ring in the text
/// colour (`box-shadow: inset 0 0 0 1.5px currentColor`).
private struct DebtItemGlass: View {
    var radius: CGFloat
    var on: Bool
    var body: some View {
        GlassCardBackground(radius: radius)
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: radius, style: .circular)
                        .strokeBorder(Tok.text, lineWidth: 1.5)
                }
            }
    }
}

/// The payoff order's number tile (".ti" 36pt, 12pt corners, the number 14pt semibold).
private struct DebtNumberTile: View {
    var n: Int
    var body: some View {
        let s = RoundedRectangle(cornerRadius: 12, style: .circular)
        Text("\(n)").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
            .frame(width: 36, height: 36)
            .background {
                s.fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 1),
                                               Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)],
                                      startPoint: .top, endPoint: .bottom))
                    .overlay(s.strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1), lineWidth: 1))
            }
            .accessibilityHidden(true)
    }
}

/// A ".gg" glass pill as a menu's label (menus can't take a button style).
struct DebtGlassLabel: View {
    var text: String
    var height: CGFloat = 44
    var fontSize: CGFloat = 14
    var hPad: CGFloat = 18
    var weight: GeistWeight = .semibold
    var full = false
    var body: some View {
        Text(text).font(.geist(fontSize, weight)).foregroundStyle(Tok.ggText)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, hPad)
            .frame(maxWidth: full ? .infinity : nil, minHeight: height)
            .background { GlowFill(kind: .glass) }
            .contentShape(Capsule())
    }
}

/// Colours the Debt boards use that have no token.
private enum DebtInk {
    /// Duo5StatesEmpty's --k15: #BAC3BE / Paper #46504A.
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
}
