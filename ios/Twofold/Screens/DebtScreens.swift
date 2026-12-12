import SwiftUI

// MARK: Debt & cards

/// Plan ahead › Debt & cards, the list-and-details page of Duo5SplitDebt / Duo5SplitDebtMany
/// (open Duo) and Fold5SplitDebt / Up5SplitDebt (folded, upright), on `SplitPage`.
/// List: the "Debt-free by" card (opens the payoff plan), the loans with their paid rings, the
/// credit cards drawn as payment cards, "+ Add a loan or card". Details: the payoff plan
/// (avalanche / snowball, extra each month) and the order, with the way to the Debt jars;
/// a loan (ring, what's left, Hold to pay the next installment, what's coming up, Pay extra,
/// Edit loan and its full page); a card (its big face, what's owed, the Pay pill — Pay in full,
/// Minimum or Other amount, each opening the keypad, never a one-tap payment — and its
/// installment plans). Folded and upright, picking an item opens its details in place of the
/// list, with Back to the list. The Debt jars (Debt5Blend) open here too (`jars`).
@MainActor
struct DebtView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    /// Whose details show: `DebtView.overview`, a loan's id or a card's account id.
    @State private var sel: String = DebtView.overview
    /// Folded / upright: the details are open in place of the list.
    @State private var narrowOpen = false
    /// The Debt jars are showing instead of the list.
    @State private var jars: Bool
    /// The picked loan's Pay extra panel.
    @State private var extraOpen = false

    static let overview = "overview"

    init(jars: Bool = false) {
        _jars = State(initialValue: jars)
    }

    private var wide: Bool { router.isWide && !halfPane }
    /// 12pt between detail cards, as on the folded boards (the open board has them touching, a board slip).
    private var detailGap: CGFloat { 12 }

    var body: some View {
        if jars {
            DebtJarsView {
                withAnimation(Motion.pick(reduce)) { jars = false }
            }
            .transition(.opacity)
        } else if let L = store.ledger() {
            if !wide && narrowOpen {
                narrowDetail(L)
                    .transition(.opacity)
            } else {
                page(L)
            }
        } else {
            SplitPage(title: "Debt & cards", cap: "Plan ahead", route: .debt) {
                EmptyView()
            } detail: {
                EmptyView()
            }
        }
    }

    private func page(_ L: Ledger) -> some View {
        SplitPage(title: "Debt & cards", cap: "Plan ahead", route: .debt, note: headNote(L), spacing: 0) {
            listPart(L)
        } detail: {
            if wide {
                VStack(alignment: .leading, spacing: detailGap) { detailPart(L) }
            }
        }
    }

    /// "2 loans · 1 card · 2 plans"
    private func headNote(_ L: Ledger) -> String? {
        let n = L.loans.count, c = L.cards.count, p = L.plans.count
        guard n + c > 0 else { return nil }
        var parts: [String] = []
        if n > 0 { parts.append("\(n) loan" + (n == 1 ? "" : "s")) }
        if c > 0 { parts.append("\(c) card" + (c == 1 ? "" : "s")) }
        if p > 0 { parts.append("\(p) plan" + (p == 1 ? "" : "s")) }
        return parts.joined(separator: " · ")
    }

    /// The picked item, or the overview when nothing (or something since deleted) is picked.
    private func current(_ L: Ledger) -> String {
        if sel == Self.overview { return sel }
        if L.loans.contains(where: { $0.id == sel }) || L.cards.contains(where: { $0.id == sel }) { return sel }
        return Self.overview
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

    // MARK: List

    @ViewBuilder
    private func listPart(_ L: Ledger) -> some View {
        if L.loans.isEmpty && L.cards.isEmpty {
            emptyCard.rise(0)
        } else {
            let on = wide ? current(L) : ""
            let many = L.cards.count >= 4
            let loanSum: Double = L.loans.reduce(0.0) { $0 + max(0, L.loanState($1).balance) }
            let cardSum: Double = L.cards.reduce(0.0) { $0 + L.cardState($1).owedOnCard }
            overviewItem(L, on: on == Self.overview)
                .padding(.bottom, 10)
                .rise(0)
            if !L.loans.isEmpty {
                groupHead("Loans", sum: L.money.f(loanSum))
                ForEach(L.loans) { d in
                    loanItem(d, L, on: on == d.id)
                        .padding(.bottom, 10)
                }
                .rise(1)
            }
            if !L.cards.isEmpty {
                groupHead(many ? "Cards · \(L.cards.count)" : "Cards", sum: L.money.f(cardSum))
                ForEach(Array(L.cards.enumerated()), id: \.element.id) { k, a in
                    cardItem(a, L, index: k, many: many, on: on == a.id)
                        .padding(.bottom, 10)
                }
                .rise(2)
            }
            addButton
                .padding(.top, 4)
        }
    }

    /// ".grph": the caption and the group's total (12pt soft), 6 above, 8 below, 4pt in.
    private func groupHead(_ title: String, sum: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Cap(title).lineLimit(1)
            Spacer(minLength: 8)
            Text(sum).font(.geist(12)).foregroundStyle(Color(hex: 0x9AA39F)).lineLimit(1).fixedSize()
        }
        .padding(.top, 6).padding(.bottom, 8).padding(.horizontal, 4)
    }

    /// The overview item (".card.icard", 14 × 16): "Debt-free by" (13pt), the month (28pt
    /// semibold), "AED 90,400 left · AED 4,930 interest to go" (13pt mint), 2pt apart.
    private func overviewItem(_ L: Ledger, on: Bool) -> some View {
        let debts = L.allDebts
        let plan = L.debtPlan()
        let none = debts.isEmpty
        let stuck = !none && plan.months >= 720
        let owed: Double = debts.reduce(0.0) { $0 + $1.balance }
        let note: String = none ? "Nothing owed. Enjoy it."
            : stuck ? "The payments don’t cover the interest. Add a bit more each month."
            : "\(L.money.f(owed)) left · \(L.money.f(plan.interest)) interest to go"
        return Button { pick(Self.overview) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(none ? "No debt" : "Debt-free by").font(.geist(13)).foregroundStyle(Tok.sub2)
                Text(L.debtFreeLabel).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
                    .foregroundStyle(stuck ? Tok.hot : Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(Motion.pick(reduce), value: L.extraPayment)
                    .animation(Motion.pick(reduce), value: L.strategy)
                Text(note).font(.geist(13)).foregroundStyle(stuck ? Tok.hot : Tok.cap)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { DebtItemGlass(radius: 34, on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .accessibilityHint("Shows the payoff plan")
    }

    /// A loan (".card.loan", 26pt corners, 14 × 16, 14pt gaps): the paid ring, the name (16pt)
    /// with LOAN over "31 of 60 paid · ends Dec 2029" (12pt), what's left (16pt medium) over
    /// "AED 2,210 a month" (11pt). Touch and hold: Edit loan, the loan's own page.
    private func loanItem(_ d: Debt, _ L: Ledger, on: Bool) -> some View {
        let st = L.loanState(d)
        let f = DebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let progress = loanProgressText(st)
        return Button { pick(d.id) } label: {
            HStack(spacing: 14) {
                DebtPaidRing(fraction: f)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(d.name).font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                        LoanTag()
                    }
                    Text(progress).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(L.money.f(max(0, st.balance))).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                    Text(done ? "Paid off" : "\(L.money.f(st.installment)) a month").font(.geist(11)).foregroundStyle(Tok.sub)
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
        .accessibilityLabel("\(d.name), \(Int((f * 100).rounded())) percent paid, \(L.money.f(max(0, st.balance))) left, \(progress)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .contextMenu {
            Button { router.form = .debt(d) } label: { Label("Edit loan", systemImage: "pencil") }
            Button { router.open(.loan(d.id)) } label: { Label("Schedule and payments", systemImage: "list.bullet") }
        }
        .accessibilityAction(named: "Edit loan") { router.form = .debt(d) }
    }

    /// A card as a payment card: its name, "Owed AED 3,150", the chip, "•••• 0937", "Due Dec 28
    /// · 21% used" and the limit bar. Touch and hold: the payment choices, Edit card, Add an
    /// installment plan.
    private func cardItem(_ a: Account, _ L: Ledger, index: Int, many: Bool, on: Bool) -> some View {
        let cs = L.cardState(a)
        let name = DebtText.cardFaceName(a, L, owner: many)
        let last4 = a.last4 ?? ""
        let due = DebtText.cardDue(cs)
        let limited = (cs.limit ?? 0) > 0
        return Button { pick(a.id) } label: {
            PayCardFace(name: name, tagLabel: "Owed", tagValue: L.money.f(cs.owedOnCard), last4: last4, foot: due,
                        used: limited ? (cs.utilisation ?? 0) : nil, palette: index, selected: on)
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name)" + (last4.isEmpty ? "" : " ending \(last4)") + ", \(L.money.f(cs.owedOnCard)) owed, \(due)")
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

    /// "+ Add a loan or card" (".gg" 44pt, 14pt semibold, 18pt sides): a loan, a card or an
    /// installment plan.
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

    @ViewBuilder
    private func detailPart(_ L: Ledger) -> some View {
        let id = current(L)
        if let d = L.loans.first(where: { $0.id == id }) {
            loanDetail(d, L)
        } else if let k = L.cards.firstIndex(where: { $0.id == id }) {
            cardDetail(L.cards[k], L, index: k)
        } else if !(L.loans.isEmpty && L.cards.isEmpty) {
            payoffCard(L).rise(0)
            orderCard(L).rise(1)
        }
    }

    /// Folded / upright: the details on their own (Fold5SplitDebt's detail view): Back, the page
    /// caption over what's open (15pt), then the cards 12pt apart.
    private func narrowDetail(_ L: Ledger) -> some View {
        let id = current(L)
        let what: String = L.loans.first(where: { $0.id == id })?.name
            ?? L.cards.first(where: { $0.id == id }).map { DebtText.cardTitle($0, L, owner: L.cards.count >= 4) }
            ?? "Overview"
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    Button { withAnimation(Motion.pick(reduce)) { narrowOpen = false } } label: {
                        LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                            .foregroundStyle(Tok.text)
                            .frame(width: 50, height: 50)
                            .navGlass(radius: 25)
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle(scale: 0.94))
                    .accessibilityLabel("Back to Debt & cards")
                    VStack(alignment: .leading, spacing: 2) {
                        Cap("Debt & cards")
                        Text(what).font(.geist(15)).foregroundStyle(Tok.sub2).lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 14)
                VStack(alignment: .leading, spacing: detailGap) { detailPart(L) }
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

    // MARK: Payoff plan (overview)

    /// "Payoff plan" (".card", 22): the avalanche / snowball chips (38pt), what that means
    /// (12pt soft), and Extra each month.
    private func payoffCard(_ L: Ledger) -> some View {
        let avalanche = L.strategy != "snowball"
        let note: String = (avalanche ? "Highest interest first. Saves the most." : "Smallest balance first. Quick wins.")
            + " When one ends, its payment moves to the next, so the total stays steady."
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Payoff plan")
            HStack(spacing: 8) {
                Chip("Avalanche", on: avalanche, height: 38, fontSize: 14, hPad: 16) { store.setStrategy("avalanche") }
                Chip("Snowball", on: !avalanche, height: 38, fontSize: 14, hPad: 16) { store.setStrategy("snowball") }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Payoff order")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            extraStepper(L).padding(.top, 14)
        }
        .glassCard()
    }

    /// "Extra each month" (15pt) with the 40pt round − and + (250 a step) around the amount
    /// (16pt semibold, 76 wide).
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
    /// plan's order, with its rate and balance; then the way to the Debt jars.
    private func orderCard(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let plan = L.debtPlan()
        let many = L.cards.count >= 4
        let rows: [DebtLine] = plan.order.compactMap { id in debts.first(where: { $0.id == id }) }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pay off in this order").padding(.vertical, 4)
            if rows.isEmpty {
                PlanSoftNote("Nothing owed.")
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, line in
                let card = L.cards.first(where: { $0.id == line.id })
                let pl = L.plans.first(where: { $0.id == line.id })
                let title: String = card.map { DebtText.cardTitle($0, L, owner: many) }
                    ?? pl.map { DebtText.planTitle($0) } ?? line.name
                ListRow(title: title, sub: DebtText.aprLine(line.apr, card: card != nil), first: k == 0) {
                    DebtNumberTile(n: k + 1)
                } trailing: {
                    Text(L.money.num(line.balance)).font(.geist(15)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                }
            }
            if !rows.isEmpty {
                DebtPill("See the debt jars") {
                    withAnimation(Motion.pick(reduce)) { jars = true }
                }
                .accessibilityHint("One steady payment, and the debts emptying month by month")
                .padding(.top, 8).padding(.bottom, 4)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Loan details

    @ViewBuilder
    private func loanDetail(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        let done = st.balance <= 0.005
        loanHead(d, st, L).rise(0)
        if !done {
            // Where the board's details hold their pay (".gg.hold" 48pt, 14 below).
            LoanHoldPay(loan: d, ledger: L, compact: false, full: true, height: 48)
                .padding(.bottom, 14 - detailGap)
        }
        comingUp(d, st, L).rise(1)
        HStack(spacing: 8) {
            if !done {
                GlowButton(extraOpen ? "Hide extra" : "Pay extra", height: 44, fontSize: 14, hPad: 18) {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen.toggle() }
                }
                .accessibilityValue(Text(extraOpen ? "Open" : "Closed"))
            }
            GlowButton("Edit loan", height: 44, fontSize: 14, hPad: 18) { router.form = .debt(d) }
        }
        if extraOpen && !done {
            LoanExtraPanel(loan: d, ledger: L, topLine: false) {
                withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen = false }
            }
            .glassCard()
            .padding(.top, 14 - detailGap)
            .transition(.opacity)
        }
    }

    /// The loan's card (".card", 22): its tile, name (17pt semibold) over its rate and end
    /// (12pt), Edit; the big ring with "31 of 60 payments made / Paid off in Dec 2029" (13pt);
    /// "Left to pay" (13pt) and the amount (32pt semibold); Each month and Next payment.
    private func loanHead(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let f = DebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let l1: String = done ? "All repaid"
            : st.termMonths.map { "\(st.installmentsPaid) of \($0) payments made" } ?? "\(Int((st.progress * 100).rounded()))% repaid"
        let l2: String = done ? "Nothing more to pay"
            : st.endsYm.map { "Paid off in " + DateKit.monthLabel($0, short: true) } ?? "Not paid off at this rate"
        let next: String = st.nextDue.map { DebtText.monthDay($0) } ?? "—"
        return VStack(alignment: .leading, spacing: 0) {
            detailTitle(icon: DebtText.loanEmoji(d), title: d.name, sub: DebtText.loanHeadLine(st)) {
                router.form = .debt(d)
            }
            HStack(spacing: 18) {
                DebtPaidRing(fraction: f, size: 120)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(Int((f * 100).rounded())) percent paid")
                (Text(l1) + Text("\n") + Text(l2))
                    .font(.geist(13)).foregroundStyle(Tok.sub2).lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 14)
            Text(done ? "Paid off" : "Left to pay").font(.geist(13)).foregroundStyle(Tok.sub2)
                .padding(.top, 16)
            Text(L.money.f(max(0, st.balance))).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: st.balance)
            factsRow([("Each month", L.money.f(st.installment)), ("Next payment", done ? "—" : next)])
                .padding(.top, 14)
            if st.simple {
                DebtPill("Add the loan details for a full schedule") { router.form = .debt(d) }
                    .padding(.top, 14)
            }
        }
        .glassCard()
    }

    /// "Coming up" (".card" 12 × 18): the next three installments ("Jan 5", "1,970 principal",
    /// the payment), then the loan's own page with the whole schedule, payments and settle early.
    private func comingUp(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let next: [ScheduleRow] = Array(st.schedule.filter { !$0.paid }.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Coming up").padding(.vertical, 4)
            if next.isEmpty {
                PlanSoftNote("Nothing left to pay.")
            }
            ForEach(Array(next.enumerated()), id: \.element.id) { k, r in
                ListRow(title: DebtText.monthDay(r.date), sub: "\(L.money.num(r.principal)) principal", first: k == 0) {
                    IconTile(icon: "📅")
                } trailing: {
                    Text(L.money.num(r.payment)).font(.geist(15)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                }
            }
            DebtPill("Schedule, payments and settle early") { router.open(.loan(d.id)) }
                .padding(.top, 8).padding(.bottom, 4)
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Card details

    @ViewBuilder
    private func cardDetail(_ a: Account, _ L: Ledger, index: Int) -> some View {
        let cs = L.cardState(a)
        cardHead(a, cs, L, index: index).rise(0)
        if cs.owedOnCard > 0.005 {
            // Cards keep the keypad (the owner's call): Pay in full, Minimum or Other amount,
            // each opening Add entry as a transfer to the card.
            Menu { payItems(a, cs, L) } label: {
                DebtGlassLabel(text: "Pay \(L.money.f(cs.owedOnCard))", height: 48, fontSize: 16, hPad: 26,
                               weight: .medium, full: true)
            }
            .accessibilityLabel("Pay \(a.name), \(L.money.f(cs.owedOnCard)) on the card")
            .accessibilityHint("Pay in full, the minimum or another amount")
            .padding(.bottom, 14 - detailGap)
        } else {
            let anyActive = L.plansOnCard(a.id).contains { !L.planState($0).done }
            Text(anyActive ? "Nothing on the card. The plans bill themselves each month." : "Nothing owed on this card.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4).padding(.vertical, 8)
                .padding(.bottom, 14 - detailGap)
        }
        plansCard(a, L).rise(1)
    }

    /// The card's card (".card", 22): tile, "Card ··0937" over "Credit card · limit AED 15,000",
    /// Edit; the big face (Limit, who holds it); "Owed on the card" and the amount (32pt, warm);
    /// the 8pt limit bar with its note; Statement due and Minimum.
    private func cardHead(_ a: Account, _ cs: CardPlanState, _ L: Ledger, index: Int) -> some View {
        let many = L.cards.count >= 4
        let limit: Double = cs.limit ?? 0
        let used: Double = cs.utilisation ?? 0
        let sub: String = limit > 0 ? "Credit card · limit \(L.money.f(limit))" : "Credit card · no limit set"
        let who: String = a.who == .joint ? "Shared card" : L.name(a.who)
        let owes = cs.owedOnCard > 0.005
        return VStack(alignment: .leading, spacing: 0) {
            detailTitle(icon: "💳", title: DebtText.cardTitle(a, L, owner: many), sub: sub) {
                router.form = .account(a)
            }
            PayCardFace(name: DebtText.cardFaceName(a, L, owner: many),
                        tagLabel: limit > 0 ? "Limit" : "Owed",
                        tagValue: L.money.f(limit > 0 ? limit : cs.owedOnCard),
                        last4: a.last4 ?? "", foot: who, used: limit > 0 ? used : nil,
                        palette: index, big: true)
                .padding(.top, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DebtText.cardFaceName(a, L, owner: many)
                                    + ((a.last4 ?? "").isEmpty ? "" : " ending \(a.last4 ?? "")")
                                    + (limit > 0 ? ", limit \(L.money.f(limit)), \(Int((used * 100).rounded()))% used" : ""))
            Text("Owed on the card").font(.geist(13)).foregroundStyle(Tok.sub2)
                .padding(.top, 16)
            Text(L.money.f(cs.owedOnCard)).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                .foregroundStyle(owes ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: cs.owedOnCard)
            if limit > 0 {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1))
                    GlowBar(ratio: used, height: 8)
                }
                .frame(height: 8)
                .padding(.top, 8)
                .accessibilityHidden(true)
                Text("\(Int((used * 100).rounded()))% of the \(L.money.f(limit)) limit used")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .padding(.top, 6)
            }
            factsRow([("Statement due", cs.nextDue.map { DebtText.monthDay($0) } ?? "Not set"),
                      ("Minimum", L.money.f(owes ? cs.minDue : 0))])
                .padding(.top, 14)
        }
        .glassCard()
    }

    /// "2 installment plans" (".card" 12 × 18): each plan (opens its page), then Add an
    /// installment plan.
    private func plansCard(_ a: Account, _ L: Ledger) -> some View {
        let plans = L.plansOnCard(a.id)
        let title: String = plans.isEmpty ? "No installment plans"
            : "\(plans.count) installment plan" + (plans.count == 1 ? "" : "s")
        return VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.vertical, 4)
            ForEach(Array(plans.enumerated()), id: \.element.id) { k, p in
                PlanRowButton(plan: p, ledger: L, line: 0, topLine: k > 0, showLeft: false)
            }
            DebtPill("Add an installment plan") { router.form = .cardPlan(nil, a.id) }
                .padding(.top, 8).padding(.bottom, 4)
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Detail pieces

    /// The top row of a detail card: the 36pt tile, the name (17pt semibold) over its line
    /// (12pt soft, 2 below), and Edit (".gg" 38pt, 13pt, 14pt sides).
    private func detailTitle(icon: String, title: String, sub: String, edit: @escaping () -> Void) -> some View {
        HStack(alignment: .center, spacing: 12) {
            IconTile(icon: icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            GlowButton("Edit", height: 38, fontSize: 13, hPad: 14, action: edit)
        }
    }

    /// Two facts side by side (".grid 1fr 1fr", 10 apart): label 12pt soft over the value 15pt.
    private func factsRow(_ facts: [(String, String)]) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(facts.enumerated()), id: \.offset) { _, f in
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.0).font(.geist(12)).foregroundStyle(Tok.sub)
                    Text(f.1).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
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
    /// filled in for full and minimum, empty for another amount), as before.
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
