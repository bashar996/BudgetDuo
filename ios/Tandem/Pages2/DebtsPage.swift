import SwiftUI

// Debts (the iPhone's More › Debts; boards Debt7Duo / Debt7Fold / Debt7Up), ported from
// Twofold/Screens/DebtScreens.swift and the shared pieces of LoanScreens.swift.
// List on the left: All debts with the total, the Payoff plan, every card drawn as a payment
// card, every loan with its paid ring, and + Add a loan or card (a loan, a card or an
// installment plan). Details on the right, each pane scrolling on its own:
// - the payoff plan: debt-free date, paid each month, Highest interest first / Smallest first,
//   extra each month − / +, what the extra saves, and Pay off in this order (click a row to
//   open it);
// - a card: the big face, owed this statement with its facts, the Pay pill (Pay in full,
//   Minimum or Other amount, each opening the entry panel as a transfer; never one click), its
//   installment plans, Edit card and Add an installment plan;
// - a loan: the big ring, left to pay, Hold to pay the next installment (click the done state
//   to undo), the last payments, Pay extra once, Edit loan and Loan details (the side panel
//   with the schedule, payments, settle early and delete).
// Right-click a card or a loan for the same actions; ↑ and ↓ move through the list.

// MARK: Opening Debts on one item

/// Which item Debts shows when it next opens (Plan ahead's rows, Accounts' card plans).
@MainActor
@Observable
final class MacDebtFocus {
    static let shared = MacDebtFocus()
    /// A card's account id, a loan's id or `MacDebtsPage.payoff`.
    var pick: String?
}

/// Opens Debts with an item picked (nil: the payoff plan).
@MainActor
func macOpenDebts(_ router: MacRouter, pick: String? = nil) {
    MacDebtFocus.shared.pick = pick ?? MacDebtsPage.payoff
    router.go(.debts)
}

/// Opens the entry panel as a transfer from the main account to the card (the amount filled in
/// for full and minimum, empty for another amount). Nothing is paid until the entry is saved.
@MainActor
func macPayCard(_ router: MacRouter, _ a: Account, _ amount: Double?, _ L: Ledger) {
    let from: String? = L.mainAccountId == a.id ? L.accounts.first(where: { $0.type != .card })?.id : L.mainAccountId
    let amt: Double? = amount.map { m2Cents($0) }
    router.add(TxPreset(type: .transfer, name: "\(a.name) payment", amt: amt, acct: from, to: a.id))
}

// MARK: Page

@MainActor
struct MacDebtsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Whose details show: `MacDebtsPage.payoff`, a loan's id or a card's account id.
    @State private var sel: String = MacDebtsPage.payoff
    /// The picked loan's Pay extra once.
    @State private var extraOpen = false
    /// The extra each month, while it's typed.
    @State private var typed = AmountEntry()

    static let payoff = "payoff"

    init() {}

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
            } else {
                Color.clear
            }
        }
        .foregroundStyle(Tok.text)
        .onAppear { takeFocus() }
        .onChange(of: MacDebtFocus.shared.pick) { _, _ in takeFocus() }
    }

    private func takeFocus() {
        guard let p = MacDebtFocus.shared.pick else { return }
        MacDebtFocus.shared.pick = nil
        extraOpen = false
        sel = p
    }

    private func page(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(L).padding(.top, 8)
            GeometryReader { g in
                if g.size.width >= 780 {
                    split(L, width: g.size.width)
                } else {
                    narrow(L)
                }
            }
        }
    }

    /// The caption and title, "2 loans · 3 cards" and Add: in the window's toolbar.
    private func header(_ L: Ledger) -> some View {
        Color.clear.frame(height: 0).macToolbar(cap: "More", title: "Debts") { headTools(L) }
    }

    private func headTools(_ L: Ledger) -> some View {
        HStack(alignment: .center, spacing: 14) {
            if let note = headNote(L) {
                Text(note).font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            Menu { addItems } label: {
                MacDebtPillLabel(text: "Add", icon: "plus", kind: .primary, height: 38, fontSize: 13, hPad: 14)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Add a loan, a credit card or an installment plan")
            .accessibilityLabel("Add a loan, card or installment plan")
        }
    }

    /// Open window: the list ends at a fixed width, the details take the rest; each scrolls.
    private func split(_ L: Ledger, width: CGFloat) -> some View {
        let inner: CGFloat = width - 64
        let listW: CGFloat = min(440, max(340, (inner - 28) * 0.44))
        return HStack(alignment: .top, spacing: 22) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { listPart(L) }
                    .padding(.horizontal, 6).padding(.top, 8).padding(.bottom, 32)
            }
            .scrollIndicators(.automatic)
            .frame(width: listW + 12)
            .focusable()
            .focusEffectDisabled()
            .onKeyPress(.downArrow) { move(1, L) }
            .onKeyPress(.upArrow) { move(-1, L) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Debts list")
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !Self.isEmpty(L) {
                        detailHead(L)
                        detailPart(L)
                    }
                }
                .padding(.top, 8).padding(.bottom, 32)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Details")
        }
        .padding(.leading, 26).padding(.trailing, 32)
    }

    /// A narrow window: one column, the list then the picked item's details.
    private func narrow(_ L: Ledger) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                listPart(L)
                if !Self.isEmpty(L) {
                    detailHead(L).padding(.top, 20)
                    detailPart(L)
                }
            }
            .padding(.horizontal, 32).padding(.top, 8).padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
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
        withAnimation(Motion.pick(reduce, Motion.quick)) { sel = id }
    }

    /// The list in order, for ↑ and ↓.
    private func order(_ L: Ledger) -> [String] {
        [Self.payoff] + L.cards.map(\.id) + L.loans.map(\.id)
    }

    private func move(_ step: Int, _ L: Ledger) -> KeyPress.Result {
        let ids = order(L)
        guard let k = ids.firstIndex(of: current(L)) else { return .ignored }
        let next = k + step
        guard next >= 0 && next < ids.count else { return .handled }
        pick(ids[next])
        return .handled
    }

    /// "Debts", "Debts · Card", "Debts · Loan".
    private func pageCap(_ L: Ledger) -> String {
        let id = current(L)
        if L.loans.contains(where: { $0.id == id }) { return "Debts · Loan" }
        if L.cards.contains(where: { $0.id == id }) { return "Debts · Card" }
        return "Debts"
    }

    /// "Payoff plan", the card's or the loan's name.
    private func pageTitle(_ L: Ledger) -> String {
        let id = current(L)
        if let d = L.loans.first(where: { $0.id == id }) { return d.name }
        if let a = L.cards.first(where: { $0.id == id }) {
            return MacDebtText.cardFaceName(a, L, owner: L.cards.count >= 4)
        }
        return "Payoff plan"
    }

    // MARK: Payoff numbers

    private struct Summary {
        var count: Int
        var total: Double
        var free: String
        var freeLabel: String
        var monthly: String
        var split: String
        var how: String
        var stuck: Bool
        /// The faster date (freed payments and the extra go to the next debt).
        var faster: String
        /// Set payments plus extra: what the faster date keeps paying.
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
            emptyCard.rise(0)
        } else {
            let on: String = current(L)
            let s = summary(L)
            MacDebtLay(title: "All debts", value: L.money.f(s.total), top: 6)
            payoffItem(s, on: on == Self.payoff)
                .padding(.bottom, 12)
                .rise(0)
            if !L.cards.isEmpty {
                cardsPart(L, on: on).rise(1)
            }
            if !L.loans.isEmpty {
                loansPart(L, on: on).rise(2)
            }
            addButton.padding(.top, 4)
        }
    }

    /// "Cards · 3 / AED 5,610", then each card as a payment card (136pt, 10 apart).
    private func cardsPart(_ L: Ledger, on: String) -> some View {
        let many = L.cards.count >= 4
        let sum: Double = L.cards.reduce(0.0) { $0 + L.cardState($1).owedOnCard }
        return VStack(alignment: .leading, spacing: 0) {
            MacDebtLay(title: "Cards · \(L.cards.count)", value: L.money.f(sum), top: 10)
            ForEach(Array(L.cards.enumerated()), id: \.element.id) { k, a in
                cardItem(a, L, index: k, many: many, on: on == a.id)
                    .padding(.bottom, 10)
            }
        }
    }

    /// "Loans · 2 / AED 87,250", then each loan with its paid ring (12 apart).
    private func loansPart(_ L: Ledger, on: String) -> some View {
        let sum: Double = L.loans.reduce(0.0) { $0 + max(0, L.loanState($1).balance) }
        return VStack(alignment: .leading, spacing: 0) {
            MacDebtLay(title: "Loans · \(L.loans.count)", value: L.money.f(sum), top: 10)
            ForEach(L.loans) { d in
                loanItem(d, L, on: on == d.id)
                    .padding(.bottom, 12)
            }
        }
    }

    /// The Payoff plan item (14 × 16): "Payoff plan", the order and a chevron; Debt-free by and
    /// Paid each month side by side under it.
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
                    MacDebtSmallFigure(label: s.freeLabel, value: s.free, hot: s.stuck)
                    MacDebtSmallFigure(label: "Paid each month", value: s.monthly, hot: false)
                }
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { MacDebtItemGlass(radius: 34, on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
        }
        .buttonStyle(.press)
        .modifier(MacDebtHover())
        .help("Payoff plan: debt-free date, order and extra each month")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Payoff plan, \(s.freeLabel.lowercased()) \(s.free), \(s.monthly) a month")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .accessibilityHint("Shows the payoff plan")
    }

    /// A loan (26pt corners, 14 × 16): the paid ring, the name over "31 of 60 paid · ends Dec
    /// 2029", what's left over "AED 2,210 a month".
    private func loanItem(_ d: Debt, _ L: Ledger, on: Bool) -> some View {
        let st = L.loanState(d)
        let f = MacDebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let progress = MacDebtText.progress(st)
        let left = L.money.f(max(0, st.balance))
        let each: String = done ? "Paid off" : "\(L.money.f(st.installment)) a month"
        let aria: String = "\(d.name), \(Int((f * 100).rounded()))% paid, \(left) left, \(progress)"
        return Button { pick(d.id) } label: {
            HStack(spacing: 14) {
                MacDebtRing(fraction: f)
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
            .background { MacDebtItemGlass(radius: 26, on: on) }
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .circular))
        }
        .buttonStyle(.press)
        .modifier(MacDebtHover())
        .help(d.name + " · " + MacDebtText.loanHeadLine(st))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .contextMenu { loanMenu(d, L) }
        .accessibilityAction(named: "Edit loan") { router.open(.loanForm(id: d.id)) }
        .accessibilityAction(named: "Loan details") { router.open(.loan(d.id)) }
    }

    @ViewBuilder
    private func loanMenu(_ d: Debt, _ L: Ledger) -> some View {
        Button { router.open(.loan(d.id)) } label: { Label("Loan details", systemImage: "list.bullet") }
        Button { router.open(.loanForm(id: d.id)) } label: { Label("Edit loan", systemImage: "pencil") }
    }

    /// A card as a payment card (136pt): its name, "Owed AED 3,150", the chip, "•••• 0937",
    /// "Due Dec 20 · 21% used" and the limit bar.
    private func cardItem(_ a: Account, _ L: Ledger, index: Int, many: Bool, on: Bool) -> some View {
        let cs = L.cardState(a)
        let name = MacDebtText.cardFaceName(a, L, owner: many)
        let last4 = a.last4 ?? ""
        let due = MacDebtText.cardDue(cs)
        let limited = (cs.limit ?? 0) > 0
        let used = Int(((cs.utilisation ?? 0) * 100).rounded())
        var aria: String = name + (last4.isEmpty ? "" : " ending \(last4)") + ", \(L.money.f(cs.owedOnCard)) owed"
        if limited { aria += ", \(used)% of the limit used" }
        aria += cs.nextDue.map { ", due " + MacDebtText.monthDay($0) } ?? ""
        let owes = cs.owedOnCard > 0.005
        return Button { pick(a.id) } label: {
            MacPayCardFace(name: name, tagLabel: "Owed", tagValue: L.money.f(cs.owedOnCard), last4: last4, foot: due,
                           used: limited ? (cs.utilisation ?? 0) : nil, palette: index, selected: on, height: 136)
                .contentShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        }
        .buttonStyle(.press)
        .modifier(MacDebtHover())
        .help(aria)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
        .contextMenu { cardMenu(a, cs, L) }
        .accessibilityAction(named: "Edit card") { router.open(.account(a, preset: nil)) }
        .accessibilityAction(named: "Add an installment plan") { router.open(.planForm(id: nil, acct: a.id)) }
        .modifier(MacDebtPayActions(owes: owes, full: { macPayCard(router, a, cs.owedOnCard, L) },
                                    minimum: { macPayCard(router, a, cs.minDue, L) },
                                    other: { macPayCard(router, a, nil, L) }))
    }

    // MARK: Add

    @ViewBuilder
    private var addItems: some View {
        Button { router.open(.loanForm(id: nil)) } label: { Label("Loan", systemImage: "building.columns") }
        Button { router.open(.account(nil, preset: .card)) } label: { Label("Credit card", systemImage: "creditcard") }
        Button { router.open(.planForm(id: nil, acct: nil)) } label: {
            Label("Installment plan", systemImage: "calendar.badge.plus")
        }
    }

    /// "+ Add a loan or card" (44pt glass pill) at the end of the list.
    private var addButton: some View {
        Menu { addItems } label: {
            MacDebtPillLabel(text: "+ Add a loan or card", height: 44, fontSize: 14, hPad: 18)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Add a loan, a credit card or an installment plan")
        .accessibilityLabel("Add a loan, card or installment plan")
    }

    /// "No debts or cards" (the empty state).
    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("💳").font(.system(size: 26)).accessibilityHidden(true)
            Text("No debts or cards").font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
            Text("Add a loan or card plan to see payments and a debt-free date.")
                .font(.geist(14)).foregroundStyle(MacDebtInk.soft).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Menu { addItems } label: {
                MacDebtPillLabel(text: "Add a loan or card", height: 44, fontSize: 14, hPad: 16)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }

    // MARK: Details

    /// The details' caption over what's open (22pt semibold).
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
            loanDetail(d, L).id(d.id)
        } else if let k = L.cards.firstIndex(where: { $0.id == id }) {
            cardDetail(L.cards[k], L, index: k).id(L.cards[k].id)
        } else if !Self.isEmpty(L) {
            payoffCard(L).padding(.bottom, 12).rise(0)
            MacSubCard(.payoff, note: "Faster and normal end, a bar per debt").padding(.bottom, 12).rise(0)
            orderCard(L).padding(.bottom, 12).rise(1)
        }
    }

    // MARK: Payoff plan

    /// "PAYOFF PLAN · ALL 5 DEBTS"; Debt-free by and Paid each month; the split; the order
    /// chips and what the order does; Extra each month; what the extra saves; the Budget note.
    private func payoffCard(_ L: Ledger) -> some View {
        let s = summary(L)
        let avalanche = L.strategy != "snowball"
        let note: String = avalanche ? "Pays the least interest overall." : "Clears small debts first, so you see progress sooner."
        let cap: String = s.count == 0 ? "Payoff plan"
            : s.count == 1 ? "Payoff plan · 1 debt" : "Payoff plan · all \(s.count) debts"
        let saves = savesNote(L)
        return VStack(alignment: .leading, spacing: 0) {
            Cap(cap)
            HStack(alignment: .top, spacing: 12) {
                MacDebtBigFigure(label: s.freeLabel, value: s.free, hot: s.stuck)
                MacDebtBigFigure(label: "Paid each month", value: s.monthly, hot: false)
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
                .help("Avalanche: the highest rate gets the extra first")
                Chip("Smallest first", on: !avalanche, height: 38, fontSize: 13, hPad: 14) {
                    store.setStrategy("snowball")
                }
                .help("Snowball: the smallest balance gets the extra first")
            }
            .padding(.top, 14)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Payoff order")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            extraStepper(L).padding(.top, 14)
            if let saves {
                Text(saves).font(.geist(12, .medium)).foregroundStyle(Tok.cap)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            Text("The monthly total is the Debt payments bill in Budget, so both stay the same number.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .glassCard()
    }

    /// What the extra does (nil when there's no extra). Like with like: both sides roll freed
    /// payments over to the next debt, one with the extra and one without.
    private func savesNote(_ L: Ledger) -> String? {
        let debts = L.allDebts
        let extra = L.extraPayment
        guard !debts.isEmpty, extra > 0.005 else { return nil }
        let plan = L.payoffFaster
        let base = L.debtPlan(rollover: true, extra: 0)
        guard base.months > plan.months else { return nil }
        if base.months >= 720 {
            return "Without the extra \(L.money.f(extra)) the balance never comes down."
        }
        let n = base.months - plan.months
        let kept: Double = max(0, base.interest - plan.interest)
        return "The extra clears it all \(n) month" + (n == 1 ? "" : "s") + " sooner and saves \(L.money.f(kept)) interest."
    }

    /// "Extra each month" with the round − and + (250 a step) around the amount; click it to type it.
    private func extraStepper(_ L: Ledger) -> some View {
        let extra = L.extraPayment
        return HStack(spacing: 10) {
            Text("Extra each month").font(.geist(15)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: "Pay \(L.money.num(250)) less", size: 40) {
                store.setExtra(max(0, typed.take(extra) - 250))
            }
            .disabled(typed.now(extra) <= 0)
            .help("\(L.money.f(250)) less each month")
            TypeAmount(value: extra, shown: L.money.f(extra), label: "Extra each month", entry: typed,
                       minWidth: 88, height: 40, less: { store.setExtra(max(0, extra - 250)) },
                       more: { store.setExtra(extra + 250) }, set: { store.setExtra($0) })
            RoundButton(icon: "plus", label: "Pay \(L.money.num(250)) more", size: 40) { store.setExtra(typed.take(extra) + 250) }
                .help("\(L.money.f(250)) more each month")
        }
        .frame(minHeight: 40)
    }

    /// "Pay off in this order": a numbered row per debt still owing, in the plan's order. Click
    /// a card or a loan to open it (a card's installment plan opens in the side panel); the
    /// interest still to pay at the foot.
    private func orderCard(_ L: Ledger) -> some View {
        let debts = L.allDebts
        let plan = L.payoffNormal
        let fast = L.payoffFaster
        let rows: [DebtLine] = plan.order.compactMap { id in debts.first(where: { $0.id == id }) }
        let never = !debts.isEmpty && plan.months >= 720
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pay off in this order").padding(.top, 4).padding(.bottom, 6)
                .help("Loans and card plans at their installment and rate; credit cards at the minimum on what’s on the card.")
            if rows.isEmpty {
                MacDebtSoftNote("Nothing owed.")
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, line in
                Button { openLine(line, L) } label: {
                    MacDebtLineRow(title: orderTitle(line, L), sub: "\(L.money.f(line.balance)) · \(MacDebtText.aprLine(line.apr))",
                                   value: paidOffText(line, plan, L), first: k == 0, value2: fasterText(line, fast, L)) {
                        MacDebtNumberTile(n: k + 1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .modifier(MacDebtHover())
                .accessibilityHint("Opens it")
            }
            if !rows.isEmpty {
                MacDebtLineRow(title: "Interest still to pay", sub: "Paying the set payments", value: never ? "—" : L.money.f(plan.interest),
                               first: false) { EmptyView() }
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private func openLine(_ line: DebtLine, _ L: Ledger) {
        if L.cards.contains(where: { $0.id == line.id }) || L.loans.contains(where: { $0.id == line.id }) {
            pick(line.id)
        } else {
            router.open(.loan(line.id))
        }
    }

    private func orderTitle(_ line: DebtLine, _ L: Ledger) -> String {
        if let a = L.cards.first(where: { $0.id == line.id }) {
            return MacDebtText.cardFaceName(a, L, owner: L.cards.count >= 4)
        }
        if let p = L.plans.first(where: { $0.id == line.id }) { return MacDebtText.planTitle(p) }
        return line.name
    }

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

    @ViewBuilder
    private func loanDetail(_ d: Debt, _ L: Ledger) -> some View {
        let st = L.loanState(d)
        let done = st.balance <= 0.005
        VStack(alignment: .leading, spacing: 0) {
            loanCard(d, st, L).padding(.bottom, 12).rise(0)
            if !done {
                MacDebtHoldPay(loan: d, ledger: L, height: 48)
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
                    .help("Schedule, payments, settle early and delete")
                    .accessibilityHint("Schedule, payments, settle early, edit and delete")
                GlowButton("Edit loan", height: 44, fontSize: 14, hPad: 18) { router.open(.loanForm(id: d.id)) }
            }
            if extraOpen && !done {
                MacDebtExtraPanel(loan: d, ledger: L) {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { extraOpen = false }
                }
                .glassCard()
                .padding(.top, 12)
                .transition(.opacity)
            }
        }
    }

    /// The big ring (120pt) beside "Left to pay", the amount and "31 of 60 payments made";
    /// Each month, Next payment, Ends and Rate two by two under them.
    private func loanCard(_ d: Debt, _ st: LoanState, _ L: Ledger) -> some View {
        let f = MacDebtText.paidFraction(st)
        let done = st.balance <= 0.005
        let made: String = st.termMonths.map { "\(st.installmentsPaid) of \($0) payments made" }
            ?? "\(Int((st.progress * 100).rounded()))% repaid"
        let next: String = done ? "—" : (st.nextDue.map { MacDebtText.monthDay($0) } ?? "—")
        let late: Bool = !done && (st.nextDue.map { L.daysUntil($0) < 0 } ?? false)
        let ends: String = st.endsYm.map { DateKit.monthLabel($0, short: true) } ?? (done ? "Paid off" : "Not at this rate")
        let meta: String = m2LoanMeta(d)
        let facts: [MacDebtFact] = [
            MacDebtFact(label: "Each month", value: L.money.f(st.installment)),
            MacDebtFact(label: late ? "Overdue since" : "Next payment", value: next, hot: late),
            MacDebtFact(label: "Ends", value: ends),
            MacDebtFact(label: "Rate", value: st.simple ? "Not set" : MacDebtText.rateLabel(st)),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 18) {
                MacDebtRing(fraction: f, size: 120)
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
                    if !meta.isEmpty {
                        Text(meta).font(.geist(12)).foregroundStyle(Tok.sub)
                            .lineLimit(1)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            MacDebtFacts(facts: facts).padding(.top, 14)
            if st.simple {
                GlowButton("Add the loan details for a full schedule", height: 40, fontSize: 14, hPad: 16) {
                    router.open(.loanForm(id: d.id))
                }
                .padding(.top, 14)
            }
        }
        .glassCard()
    }

    /// "Last payments": the three newest (click one to edit it).
    private func lastPayments(_ d: Debt, _ L: Ledger) -> some View {
        let rows = Self.paymentRows(d, L)
        let before = d.paidBefore ?? 0
        let empty: String = before > 0
            ? "No payments logged in Tandem yet (\(before) were paid before)."
            : "No payments logged yet."
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Last payments").padding(.top, 4).padding(.bottom, 6)
            if rows.isEmpty {
                MacDebtSoftNote(empty)
            }
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, r in
                Button { router.edit(r.tx) } label: {
                    MacDebtLineRow(title: r.title, sub: r.sub, value: r.amount, first: k == 0) {
                        EmptyView()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .modifier(MacDebtHover())
                .contextMenu {
                    Button("Edit") { router.edit(r.tx) }
                    Button("Delete", role: .destructive) { router.delete(r.tx, store) }
                }
                .accessibilityHint("Opens the payment to edit it")
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private struct PayRow: Identifiable {
        var tx: Tx
        var title: String
        var sub: String
        var amount: String
        var id: String { tx.id }
    }

    /// The loan's three newest entries. Installments are numbered after the ones paid before
    /// ("Payment 31"); an extra payment says so.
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
            return PayRow(tx: t, title: title, sub: MacDebtText.monthDay(t.date), amount: L.money.f(t.amt))
        }
    }

    private static func earlier(_ a: Tx, _ b: Tx) -> Bool {
        if a.date != b.date { return a.date < b.date }
        return (a.createdAt ?? .distantPast) < (b.createdAt ?? .distantPast)
    }

    // MARK: Card details

    @ViewBuilder
    private func cardDetail(_ a: Account, _ L: Ledger, index: Int) -> some View {
        let cs = L.cardState(a)
        VStack(alignment: .leading, spacing: 0) {
            bigFace(a, cs, L, index: index).padding(.bottom, 14).rise(0)
            owedCard(a, cs, L).padding(.bottom, 12).rise(1)
            payPill(a, cs, L).padding(.bottom, 14)
            if !L.plansOnCard(a.id).isEmpty {
                plansCard(a, L).padding(.bottom, 12).rise(2)
            }
            FlowRow(spacing: 8) {
                GlowButton("Edit card", height: 44, fontSize: 14, hPad: 18) { router.open(.account(a, preset: nil)) }
                GlowButton("Add an installment plan", height: 44, fontSize: 14, hPad: 18) {
                    router.open(.planForm(id: nil, acct: a.id))
                }
                .help("A purchase on this card split into monthly installments")
                GlowButton("Entries", height: 44, fontSize: 14, hPad: 18) {
                    router.go(.activity)
                    router.activityAccount = a.id
                }
                .help("This card’s entries in Activity")
            }
        }
    }

    /// The big face (1.586, at most 360 wide): the name, "Limit AED 15,000", the masked number,
    /// who holds it and the limit bar.
    private func bigFace(_ a: Account, _ cs: CardPlanState, _ L: Ledger, index: Int) -> some View {
        let many = L.cards.count >= 4
        let limit: Double = cs.limit ?? 0
        let used: Double = cs.utilisation ?? 0
        let who: String = a.who == .joint ? "Shared card" : L.name(a.who)
        let name = MacDebtText.cardFaceName(a, L, owner: many)
        let last4 = a.last4 ?? ""
        let aria: String = name + (last4.isEmpty ? "" : " ending \(last4)")
            + (limit > 0 ? ", limit \(L.money.f(limit)), \(Int((used * 100).rounded()))% used" : "")
        return MacPayCardFace(name: name,
                              tagLabel: limit > 0 ? "Limit" : "Owed",
                              tagValue: L.money.f(limit > 0 ? limit : cs.owedOnCard),
                              last4: last4, foot: who, used: limit > 0 ? used : nil,
                              palette: index, big: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(aria)
    }

    /// "Owed this statement" over the amount, what share of the limit it uses (red past 30%),
    /// what's still to be billed in plans, then Statement due, Minimum, Interest and Limit left.
    private func owedCard(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        let limit: Double = cs.limit ?? 0
        let ratio: Double = cs.utilisation ?? 0
        let used = Int((ratio * 100).rounded())
        let warn = limit > 0 && ratio > 0.3
        let owes = cs.owedOnCard > 0.005
        let barNote: String = limit > 0
            ? "\(used)% of the \(L.money.f(limit)) limit used" + (warn ? ", above the 30% lenders like" : "")
            : "No limit set"
        let facts: [MacDebtFact] = [
            MacDebtFact(label: "Statement due", value: cs.nextDue.map { MacDebtText.monthDay($0) } ?? "Not set"),
            MacDebtFact(label: "Minimum", value: L.money.f(owes ? cs.minDue : 0)),
            MacDebtFact(label: "Interest", value: MacDebtText.aprLine(cs.apr)),
            MacDebtFact(label: "Limit left", value: limit > 0 ? L.money.f(max(0, limit - cs.owed)) : "No limit"),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            Text("Owed this statement").font(.geist(13)).foregroundStyle(Tok.sub2)
            Text(L.money.f(cs.owedOnCard)).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: cs.owedOnCard)
            Text(barNote).font(.geist(12)).foregroundStyle(warn ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            if cs.planRemaining > 0.005 {
                Text("Plus \(L.money.f(cs.planRemaining)) in plans, still to be billed")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            MacDebtFacts(facts: facts).padding(.top, 14)
            if cs.nextDue == nil && owes {
                GlowButton("Set the due day", height: 40, fontSize: 14, hPad: 16) { router.open(.account(a, preset: nil)) }
                    .padding(.top, 14)
            }
        }
        .glassCard()
    }

    /// Cards keep the entry panel: the 48pt Pay pill opens Pay in full, Minimum or Other
    /// amount, each opening a new entry as a transfer to the card. What paying only the
    /// minimum costs under it. Nothing owed: a note.
    @ViewBuilder
    private func payPill(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        if cs.owedOnCard > 0.005 {
            VStack(alignment: .leading, spacing: 8) {
                Menu { payItems(a, cs, L) } label: {
                    MacDebtPillLabel(text: "Pay \(L.money.f(cs.owedOnCard))", height: 48, fontSize: 16, hPad: 26,
                                     weight: .medium, full: true)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .frame(maxWidth: .infinity)
                .help("Pay in full, the minimum or another amount")
                .accessibilityLabel("Pay \(a.name), \(L.money.f(cs.owedOnCard)) on the card")
                .accessibilityHint("Pay in full, the minimum or another amount")
                Text(minimumNote(cs, L)).font(.geist(12)).foregroundStyle(cs.minOnly.never ? Tok.hot : Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        } else {
            let anyActive = L.plansOnCard(a.id).contains { !L.planState($0).done }
            Text(anyActive ? "Nothing on the card. The plans bill themselves each month." : "Nothing owed on this card.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    /// "2 installment plans": each plan (opens it in the side panel).
    private func plansCard(_ a: Account, _ L: Ledger) -> some View {
        let plans = L.plansOnCard(a.id)
        let title: String = "\(plans.count) installment plan" + (plans.count == 1 ? "" : "s")
        return VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.top, 4).padding(.bottom, 6)
            ForEach(Array(plans.enumerated()), id: \.element.id) { k, p in
                MacDebtPlanRow(plan: p, ledger: L, first: k == 0)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Card payments (entry panel)

    @ViewBuilder
    private func cardMenu(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        if cs.owedOnCard > 0.005 { payItems(a, cs, L) }
        Button { router.open(.account(a, preset: nil)) } label: { Label("Edit card", systemImage: "pencil") }
        Button { router.open(.planForm(id: nil, acct: a.id)) } label: {
            Label("Add an installment plan", systemImage: "calendar.badge.plus")
        }
        Button { router.go(.activity); router.activityAccount = a.id } label: { Label("Entries", systemImage: "tray") }
    }

    /// Pay in full, Minimum and Other amount, under what paying only the minimum costs.
    @ViewBuilder
    private func payItems(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        Section(minimumNote(cs, L)) {
            Button { macPayCard(router, a, cs.owedOnCard, L) } label: {
                Label("Pay in full, \(L.money.f(cs.owedOnCard))", systemImage: "checkmark.circle")
            }
            Button { macPayCard(router, a, cs.minDue, L) } label: {
                Label("Minimum, \(L.money.f(cs.minDue))", systemImage: "arrow.right.circle")
            }
            Button { macPayCard(router, a, nil, L) } label: { Label("Other amount", systemImage: "number") }
        }
    }

    /// "Only the minimum: 14 months and AED 320 interest. Next month’s interest at the minimum
    /// AED 52. Includes AED 700 of installments."
    private func minimumNote(_ cs: CardPlanState, _ L: Ledger) -> String {
        let months = cs.minOnly.months
        var s: String = cs.minOnly.never
            ? "Paying only the minimum, it’s never paid off."
            : "Only the minimum: \(months) month" + (months == 1 ? "" : "s") + " and \(L.money.f(cs.minOnly.interest)) interest."
        if cs.interestIfMin > 0.005 {
            s += " Next month’s interest at the minimum: \(L.money.f(cs.interestIfMin))."
        }
        if cs.billedThisCycle > 0.005 {
            s += " The minimum includes \(L.money.f(cs.billedThisCycle)) of installments, due in full."
        }
        return s
    }
}

// MARK: Words

/// The Debt boards' wording for loans, cards and plans.
enum MacDebtText {
    private static let shortMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// "Jan 5"
    static func monthDay(_ iso: String) -> String {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return iso }
        return "\(shortMonths[p[1] - 1]) \(p[2])"
    }

    /// "12 of 60 paid · ends Mar 2030"
    static func progress(_ st: LoanState) -> String {
        if st.balance <= 0.005 { return "All repaid" }
        let ends = st.endsYm.map { "ends " + DateKit.monthLabel($0, short: true) } ?? "not paid off at this rate"
        if let term = st.termMonths { return "\(st.installmentsPaid) of \(term) paid · \(ends)" }
        return "\(Int((st.progress * 100).rounded()))% repaid · \(ends)"
    }

    /// Installments made of the term ("31 of 60" → 52%), else what's repaid; paid off is full.
    static func paidFraction(_ st: LoanState) -> Double {
        if st.balance <= 0.005 { return 1 }
        if let term = st.termMonths, term > 0 { return Money.pct(Double(st.installmentsPaid) / Double(term)) }
        return Money.pct(st.progress)
    }

    /// "Reducing 3.9%", "Flat 4.5%".
    static func rateLabel(_ st: LoanState) -> String {
        (st.rateType == "flat" ? "Flat " : "Reducing ") + m2Pct(st.rate) + "%"
    }

    /// "Reducing 3.9% · ends Dec 2029", "Paid off".
    static func loanHeadLine(_ st: LoanState) -> String {
        if st.balance <= 0.005 { return "Paid off" }
        if st.simple { return "Add the loan details for a schedule" }
        guard let ends = st.endsYm else { return rateLabel(st) }
        return rateLabel(st) + " · ends " + DateKit.monthLabel(ends, short: true)
    }

    /// The card's own name; with four or more cards the owner goes in front when the name
    /// doesn't say it already ("Bashar · Travel card").
    static func cardFaceName(_ a: Account, _ L: Ledger, owner: Bool) -> String {
        let who = L.name(a.who)
        if owner && !a.name.localizedCaseInsensitiveContains(who) { return who + " · " + a.name }
        return a.name
    }

    /// "Due Dec 28 · 21% used"
    static func cardDue(_ cs: CardPlanState) -> String {
        var parts: [String] = [cs.nextDue.map { "Due " + monthDay($0) } ?? "No due day set"]
        if let used = cs.utilisation, (cs.limit ?? 0) > 0 { parts.append("\(Int((used * 100).rounded()))% used") }
        return parts.joined(separator: " · ")
    }

    /// "3.9% a year", "No interest".
    static func aprLine(_ apr: Double) -> String {
        if apr <= 0.005 { return "No interest" }
        let p: String = apr >= 10 ? String(Int(apr.rounded())) : m2Pct((apr * 10).rounded() / 10)
        return p + "% a year"
    }

    /// "Phone" → "Phone installments".
    static func planTitle(_ p: Debt) -> String {
        p.name.lowercased().contains("installment") ? p.name : p.name + " installments"
    }

    /// "6 of 12 · AED 290 a month", "Closed early", "All 12 billed".
    static func planLine(_ ps: PlanState, _ money: Money) -> String {
        if ps.closed { return "Closed early" }
        if ps.done { return "All \(ps.term) billed" }
        return "\(ps.billed) of \(ps.term) · \(money.f(ps.st.installment)) a month"
    }

    /// A picture for what was bought, else the category's.
    static func planEmoji(_ p: Debt, _ L: Ledger) -> String {
        let n = p.name.lowercased()
        let words: [(String, String)] = [
            ("phone", "📱"), ("laptop", "💻"), ("macbook", "💻"), ("computer", "💻"),
            ("sofa", "🛋️"), ("couch", "🛋️"), ("fridge", "🧊"), ("flight", "🧳"), ("ticket", "🧳"),
            ("hotel", "🏨"), ("watch", "⌚"), ("console", "🎮"), ("playstation", "🎮"),
            ("tv", "📺"), ("camera", "📷"), ("bike", "🚲"), ("furniture", "🪑"), ("gold", "🪙"),
        ]
        for w in words where n.contains(w.0) { return w.1 }
        return Catalog.emoji(m2PlanCategory(p, L))
    }
}

// MARK: Loan payments

/// Hold to pay a loan's next installment (through its bill when it has one, else a loan
/// payment). Done = an installment was paid this month and none is overdue; clicking the done
/// state deletes that payment (with Undo). Pulses while an installment is overdue.
@MainActor
struct MacDebtHoldPay: View {
    var loan: Debt
    var ledger: Ledger
    var height: CGFloat = 48
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        let L = ledger
        let st = L.loanState(loan)
        let paid: Tx? = Self.paidThisMonth(loan, L)
        let bill = L.loanBill(loan)
        let dueYm: String = String((st.nextDue ?? "").prefix(7))
        let viaBill: Bool = bill != nil && st.nextDue != nil && !(bill?.paid[dueYm] ?? false)
        let amt: Double = viaBill ? (bill?.amt ?? st.installment) : st.installment
        let amount: String = L.money.f(amt)
        let paidAmount: String = paid.map { L.money.f($0.amt) } ?? amount
        let late: Bool = st.nextDue.map { L.daysUntil($0) < 0 } ?? false
        HoldButton("Hold to pay \(amount)", doneTitle: "Paid \(paidAmount) · click to undo", done: paid != nil,
                   kind: .glass, full: true, pulse: late, voiceLabel: "Pay \(loan.name)",
                   height: height, fontSize: 16,
                   onConfirm: { store.payInstallment(loan) },
                   onUndo: {
                       if let t = paid { router.delete(t, store) }
                   })
            .help(bill == nil ? "Hold to log the installment as an expense" : "Hold to mark its bill paid")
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

/// A loan's extra payment: the amount, what it saves (interest and months), and Hold to pay it
/// (logged as an extra payment).
@MainActor
struct MacDebtExtraPanel: View {
    var loan: Debt
    var ledger: Ledger
    var onPaid: () -> Void = {}
    @Environment(HouseholdStore.self) private var store
    @State private var extra = ""

    var body: some View {
        let d = loan
        let L = ledger
        let st = L.loanState(d)
        let amount: Double = max(0, m2Parse(extra) ?? 0)
        let effect = Loans.prepayEffect(d, Ledger.payments(of: d.id, in: L.tx), today: L.todayIso, amount)
        let preview: String = "Saves \(L.money.f(effect.interestSaved)) interest and \(effect.monthsSaved) month"
            + (effect.monthsSaved == 1 ? "" : "s")
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("Extra payment").font(.geist(15)).foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                GlassField(placeholder: "\(L.money.currency) 0", text: $extra)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 160)
                    .accessibilityLabel("Extra payment")
            }
            Text(amount > 0 ? preview : "Goes straight off what you owe; the installment stays the same.")
                .font(.geist(12)).foregroundStyle(amount > 0 ? Tok.text : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            if amount > st.balance + 0.005 {
                Text("That’s more than the \(L.money.f(st.balance)) still owed. Settle early, under Loan details, pays it off.")
                    .font(.geist(12)).foregroundStyle(Tok.hot)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            if amount > 0 {
                HoldButton("Hold to pay \(L.money.f(min(amount, st.balance))) extra", doneTitle: "Paid", done: false,
                           kind: .glass, full: true, voiceLabel: "Extra payment on \(d.name)", height: 46, fontSize: 16,
                           onConfirm: {
                               store.payLoan(d, amount: min(amount, m2Cents(st.balance)), part: "extra")
                               extra = ""
                               onPaid()
                           })
                    .padding(.top, 12)
            }
        }
    }
}

// MARK: Paid ring, payment card (Debt7)

/// The loan's paid ring: a 64pt ring (5pt stroke), mint on a faint track, the percent over
/// "PAID"; the details' big one is the same drawing at 120pt.
struct MacDebtRing: View {
    var fraction: Double
    var size: CGFloat = 64
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let big = size > 80
        let k = size / 64
        let lw = 5 * k
        let f = Money.pct(fraction)
        ZStack {
            Circle().inset(by: 6 * k)
                .stroke(Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.12), lineWidth: lw)
            Circle().inset(by: 6 * k)
                .trim(from: 0, to: f)
                .stroke(Color.dyn(0x9FE8CF, 0x1F7A5C), style: StrokeStyle(lineWidth: lw, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduce ? nil : Motion.grow, value: f)
            VStack(spacing: 3) {
                Text("\(Int((f * 100).rounded()))%").font(.geist(big ? 24 : 14, .semibold)).foregroundStyle(Tok.text)
                Text("PAID").font(.geist(9, .medium)).tracking(em: 0.06, size: 9).foregroundStyle(Tok.sub)
            }
        }
        .frame(width: size, height: size)
    }
}

/// The card faces' diagonal gradients (135°, stops 0 / 60% / 100%), in turn: green, blue,
/// copper, violet. The same in Night and Paper.
enum MacPayCardPalette {
    static let stops: [(UInt32, UInt32, UInt32)] = [
        (0x2A7A62, 0x0F3A2E, 0x0A231C),
        (0x3E6596, 0x1B2F4D, 0x0F1A2C),
        (0xB07650, 0x5A3420, 0x2E1A10),
        (0x8A72C9, 0x4A3A7E, 0x231B40),
    ]

    static func colors(_ i: Int) -> [Color] {
        let s = stops[((i % stops.count) + stops.count) % stops.count]
        return [Color(hex: s.0), Color(hex: s.1), Color(hex: s.2)]
    }
}

/// A credit card drawn as a payment card: 20pt corners, the diagonal gradient with a sheen, a
/// light under the top edge and a soft drop shadow. The name with the "Owed AED 3,150" tag; the
/// gold chip and the two network circles; the masked number with the due line and the limit
/// bar. `height` high in the list (136pt); `big` keeps the 1.586 ratio, at most 360pt wide.
/// `selected` draws the 2pt lime ring outside.
struct MacPayCardFace: View {
    var name: String
    var tagLabel: String
    var tagValue: String
    var last4: String
    var foot: String
    /// Share of the limit used (0…1); nil hides the limit bar.
    var used: Double?
    var palette: Int
    var big = false
    var selected = false
    var height: CGFloat = 152

    private static let ink = Color(hex: 0xF7FAF8)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .circular)
        content
            .padding(.vertical, big ? 18 : 14)
            .padding(.horizontal, big ? 20 : 16)
            .frame(maxWidth: .infinity, maxHeight: big ? .infinity : nil, alignment: .topLeading)
            .frame(height: big ? nil : height)
            .background { face }
            .clipShape(shape)
            .overlay {
                // inset 0 1px 0 rgba(255,255,255,.22)
                shape.stroke(Color.white.opacity(0.22), lineWidth: 1)
                    .mask(alignment: .top) { Rectangle().frame(height: 3) }
                    .offset(y: 0.5)
                    .clipShape(shape)
            }
            .background {
                // 0 10px 24px rgba(0,0,0,.35)
                shape.fill(Color.black.opacity(0.35)).blur(radius: 12).offset(y: 10)
            }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 24, style: .circular)
                        .stroke(Color(hex: 0xD8F59A), lineWidth: 2)
                        .padding(-4)
                }
            }
            .modifier(MacPayCardRatio(big: big))
    }

    private var tag: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(tagLabel).font(.geist(11, .medium)).foregroundStyle(Self.ink.opacity(0.75))
            Text(tagValue).font(.geist(18, .semibold)).foregroundStyle(Self.ink)
                .lineLimit(1)
                .padding(.top, 2)
        }
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.08, paper: 0.07)))
        .fixedSize()
    }

    private var chipRow: some View {
        HStack(alignment: .center) {
            RoundedRectangle(cornerRadius: 6, style: .circular)
                .fill(LinearGradient(colors: [Color(hex: 0xE9D49A), Color(hex: 0xB8964F)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .circular).strokeBorder(Color.black.opacity(0.25), lineWidth: 1))
                .frame(width: big ? 40 : 34, height: big ? 30 : 26)
            Spacer(minLength: 8)
            ZStack(alignment: .leading) {
                Circle().fill(Self.ink.opacity(0.55)).frame(width: 24, height: 24)
                Circle().fill(Self.ink.opacity(0.3)).frame(width: 24, height: 24).offset(x: 14)
            }
            .frame(width: 38, height: 24, alignment: .leading)
        }
        .accessibilityHidden(true)
    }

    private var footRows: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(last4.isEmpty ? "••••" : "•••• " + last4)
                    .font(.system(size: big ? 19 : 15, weight: .medium, design: .monospaced))
                    .tracking(em: 0.12, size: big ? 19 : 15)
                    .foregroundStyle(Self.ink)
                    .lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Text(foot).font(.geist(11)).foregroundStyle(Self.ink.opacity(0.75))
                    .lineLimit(1).truncationMode(.tail)
            }
            if let used {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Self.ink.opacity(0.22))
                        Capsule().fill(Self.ink)
                            .frame(width: g.size.width * CGFloat(Money.pct(used)))
                    }
                }
                .frame(height: 5)
                .accessibilityHidden(true)
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Text(name).font(.geist(14, .semibold)).foregroundStyle(Self.ink)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 1)
                tag
            }
            Spacer(minLength: 8)
            chipRow
            Spacer(minLength: 8)
            footRows
        }
    }

    private var face: some View {
        GeometryReader { g in
            let w = max(g.size.width, 1)
            let h = max(g.size.height, 1)
            let c = MacPayCardPalette.colors(palette)
            ZStack {
                LinearGradient(stops: [.init(color: c[0], location: 0), .init(color: c[1], location: 0.6),
                                       .init(color: c[2], location: 1)],
                               startPoint: Self.cssStart(135, w, h), endPoint: Self.cssEnd(135, w, h))
                LinearGradient(stops: [.init(color: Color.white.opacity(0.18), location: 0),
                                       .init(color: Color.white.opacity(0), location: 0.42)],
                               startPoint: Self.cssStart(115, w, h), endPoint: Self.cssEnd(115, w, h))
            }
        }
    }

    /// Where a CSS `linear-gradient(<deg>, …)` starts in a w × h box.
    static func cssStart(_ deg: Double, _ w: CGFloat, _ h: CGFloat) -> UnitPoint {
        let a = deg * .pi / 180
        let dx = CGFloat(sin(a))
        let dy = CGFloat(-cos(a))
        let len = abs(w * dx) + abs(h * dy)
        return UnitPoint(x: 0.5 - dx * len / (2 * w), y: 0.5 - dy * len / (2 * h))
    }

    static func cssEnd(_ deg: Double, _ w: CGFloat, _ h: CGFloat) -> UnitPoint {
        let s = cssStart(deg, w, h)
        return UnitPoint(x: 1 - s.x, y: 1 - s.y)
    }
}

/// The big card keeps the payment-card ratio and never grows past 360pt.
private struct MacPayCardRatio: ViewModifier {
    var big: Bool
    func body(content: Content) -> some View {
        if big {
            content
                .aspectRatio(1.586, contentMode: .fit)
                .frame(maxWidth: 360, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            content
        }
    }
}

// MARK: Pieces

/// A card's installment plan under its card: the picture tile, "Phone installments" over
/// "6 of 12 · AED 290 a month", what's still to be billed. Opens it in the side panel.
@MainActor
struct MacDebtPlanRow: View {
    var plan: Debt
    var ledger: Ledger
    var first: Bool
    @Environment(MacRouter.self) private var router

    var body: some View {
        let ps = ledger.planState(plan)
        let ratio: Double = ps.closed ? 1 : Double(ps.billed) / Double(max(ps.term, 1))
        Button { router.open(.loan(plan.id)) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ListRow(title: MacDebtText.planTitle(plan), sub: MacDebtText.planLine(ps, ledger.money), first: first) {
                    IconTile(icon: MacDebtText.planEmoji(plan, ledger))
                } trailing: {
                    Text(ps.done ? "Done" : ledger.money.f(ps.remaining)).font(.geist(15)).foregroundStyle(Tok.text)
                        .lineLimit(1).fixedSize()
                }
                GlowBar(ratio: ratio, height: 4)
            }
            .padding(.bottom, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .modifier(MacDebtHover())
        .help("Schedule, close early, edit and delete")
        .accessibilityHint("Shows the installment plan")
    }
}

/// A list group's heading (11pt medium, .08em, uppercase, soft; the total on the right).
private struct MacDebtLay: View {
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
        .padding(.top, top).padding(.bottom, 10).padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The Payoff plan item's figures: 12pt label over the 19pt value.
private struct MacDebtSmallFigure: View {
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

/// The payoff card's figures: 12pt label over the 28pt value.
private struct MacDebtBigFigure: View {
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

/// One fact in a details card.
struct MacDebtFact {
    var label: String
    var value: String
    var hot = false
}

/// Facts two by two (12 apart): 12pt label over the 16pt value.
private struct MacDebtFacts: View {
    var facts: [MacDebtFact]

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
        let f = facts[i]
        return VStack(alignment: .leading, spacing: 2) {
            Text(f.label).font(.geist(12)).foregroundStyle(f.hot ? Tok.hot : Tok.sub).lineLimit(1)
            Text(f.value).font(.geist(16, .medium)).foregroundStyle(f.hot ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A row in a details card (10 above and below, a hairline above all but the first): an
/// optional leading tile, the title over its line, the value on the right.
private struct MacDebtLineRow<Leading: View>: View {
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
                Rectangle().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)).frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The payoff order's number tile (36pt, 12pt corners).
private struct MacDebtNumberTile: View {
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

/// A soft note inside a card.
private struct MacDebtSoftNote: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
    }
}

/// VoiceOver's way to the card's payments (when something is owed).
private struct MacDebtPayActions: ViewModifier {
    var owes: Bool
    var full: () -> Void
    var minimum: () -> Void
    var other: () -> Void

    func body(content: Content) -> some View {
        if owes {
            content
                .accessibilityAction(named: "Pay in full", full)
                .accessibilityAction(named: "Pay the minimum", minimum)
                .accessibilityAction(named: "Pay another amount", other)
        } else {
            content
        }
    }
}

/// A list item's glass, and when it's the picked one the 1.5pt ring in the text colour.
private struct MacDebtItemGlass: View {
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

/// A glass (or lit) pill as a menu's label (menus can't take a button style).
struct MacDebtPillLabel: View {
    var text: String
    var icon: String? = nil
    var kind: GlowKind = .glass
    var height: CGFloat = 44
    var fontSize: CGFloat = 14
    var hPad: CGFloat = 18
    var weight: GeistWeight = .semibold
    var full = false
    var body: some View {
        HStack(spacing: 8) {
            if let icon { LineGlyph(name: icon, size: 14, weight: 2.6) }
            Text(text).font(.geist(fontSize, weight)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(GlowKind.text(kind))
        .padding(.horizontal, hPad)
        .frame(maxWidth: full ? .infinity : nil, minHeight: height)
        .background { GlowFill(kind: kind) }
        .contentShape(Capsule())
    }
}

/// Under the pointer, a list item or row lifts a little.
struct MacDebtHover: ViewModifier {
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content
            .brightness(hover ? 0.035 : 0)
            .onHover { h in
                if reduce { hover = h } else { withAnimation(.easeOut(duration: 0.12)) { hover = h } }
            }
    }
}

/// Colours the Debt boards use that have no token.
private enum MacDebtInk {
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
}
