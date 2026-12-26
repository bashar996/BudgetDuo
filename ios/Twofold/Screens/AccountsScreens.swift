import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Accounts

/// Accounts (Duo5SplitAccounts / Duo5SplitAccountsMany; folded Fold5Split, upright Up5Split):
/// the list on the left, the details on the right.
/// The list: All accounts (the total and how it moved over the chart's range), with many
/// accounts a search field, then the accounts in groups (".grph": caption and the group's
/// total), each its own glass card; credit cards are drawn as payment cards. A few accounts
/// group by kind (Bank accounts, Investments, Cards, Cash), many by owner (Joint, each of you,
/// Cash). "+ Add an account" adds an account, a credit card or an investment, or moves money
/// between accounts.
/// The details: All accounts shows the balance history (3M / 6M / 1Y) and who holds what. An
/// account: its balance, owner, its own history, the latest entries (See all in Activity),
/// Add entry, Transfer, Edit and Import statement. A card: its face, what's owed, Pay (in full,
/// the minimum or another amount, each opening the keypad), its installment plans, Add entry,
/// Edit card, Add a plan and Import statement. Touch and hold an account for Edit and Entries.
/// Open Duo: a tap shows the item on the right (tap it again for All accounts). Folded and
/// upright (Fold5Split): a tap opens the details as their own page (`Route.accountItem`, ""
/// for All accounts; "Accounts" above its name), so there's one Back: the rail's when folded,
/// beside the title upright. If that account is deleted (here or on the other phone) the page
/// goes back to Accounts; unfolded to the open Duo, it shows the two panes with it picked.
/// Under All accounts, "Match your bank" opens the monthly check (Match25, MatchScreens.swift).
@MainActor
struct AccountsView: View {
    /// `Route.accountItem`: this account's details on their own page (folded and upright); ""
    /// is All accounts. nil: the list.
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The account whose details show (nil: All accounts).
    @State private var selected: String?
    @State private var query = ""
    @State private var range: MSRange = .six

    init(item: String? = nil) {
        self.item = item
        _selected = State(initialValue: (item?.isEmpty ?? true) ? nil : item)
    }

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let hist = history(L, ids: L.accounts.map(\.id))
            // This account's page while it's gone (folded or upright): go back to Accounts.
            let gone: Bool = !wide && !itemExists(L)
            // A ZStack (not a Group) so the modifiers below sit on one view that stays put when
            // the page switches between the item's page and the panes (folding, unfolding).
            ZStack {
                if item != nil && !wide && !gone {
                    ItemPage(cap: "Accounts", title: detailLine(L)) {
                        details(L, hist)
                    }
                } else {
                    SplitPage(title: "Accounts", cap: "More", route: .accounts, note: MSKit.count(L.accounts.count, "account"),
                              spacing: 0) {
                        list(L, hist)
                    } detail: {
                        if wide { details(L, hist) }
                    }
                }
            }
            .onAppear { if gone { leaveItem() } }
            .onChange(of: gone) { _, now in
                if now { leaveItem() }
            }
        }
    }

    /// What this page shows still exists (always true on the list; All accounts while there
    /// are accounts).
    private func itemExists(_ L: Ledger) -> Bool {
        guard item != nil else { return true }
        guard let id = selected else { return !L.accounts.isEmpty }
        return L.accounts.contains { $0.id == id }
    }

    /// Off this account's page, once (only when it's the page on top).
    private func leaveItem() {
        if let item, router.path.last == Route.accountItem(item) { router.back() }
    }

    /// The balance of `ids` from the first of the range's first month to today.
    private func history(_ L: Ledger, ids: [String]) -> MSHistory {
        let today: Date = DateKit.date(L.todayIso)
        let firstYm: String = DateKit.addMonths(DateKit.ym(today), -(range.months - 1))
        let start: Date = DateKit.date(firstYm + "-01")
        let s: (base: Double, values: [Double]) = acctSeries(L, ids: Set(ids), from: start, to: today)
        return MSHistory(base: s.base, values: s.values, since: DateKit.monthName(firstYm),
                         labels: msMonthLabels(today: today, months: range.months))
    }

    // MARK: List

    @ViewBuilder
    private func list(_ L: Ledger, _ hist: MSHistory) -> some View {
        if L.accounts.isEmpty {
            AcctEmptyCard(icon: "🏦", title: "No accounts yet",
                          text: "Add your current account, cash, cards and savings. Balances follow from what you log.",
                          label: "Add an account") { router.form = .account(nil) }
                .rise(0)
        } else {
            let many = isMany(L)
            let all = groups(L, many: many)
            let shown = filtered(all, L, many: many)
            MSOverviewCard(cap: "All accounts", big: L.money.f(L.accountsTotal),
                           note: overviewNote(L, hist, many: many, groups: all.count), on: wide && selected == nil) {
                pick(nil)
            }
            .rise(0)
            // Match your bank, once a month (Match25; Way25Map: Accounts › Match your bank).
            MatchBankEntry(ledger: L) { router.open(.matchBank) }
                .rise(0)
            if many {
                SearchField(text: $query, prompt: "Search \(L.accounts.count) accounts")
                    .accessibilityLabel("Search accounts")
                    .padding(.bottom, 10)
            }
            ForEach(shown) { g in
                let whole: AcctGroup = all.first { $0.id == g.id } ?? g
                MSGroupHead(title: g.name, sum: L.money.f(groupSum(whole, L)))
                ForEach(g.accounts) { a in accountRow(a, L) }
            }
            if shown.isEmpty {
                Text("No accounts match “\(query)”")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.bottom, 10)
            }
            AcctAddMenu(canMove: L.accounts.count > 1) { router.add(store, L) { $0.type = .transfer } }
                .padding(.top, 4)
        }
    }

    /// A few accounts: by kind (Bank accounts, Investments, Cards), then Cash. Many: by owner
    /// (Joint, each of you), then Cash. Empty groups are left out.
    private func groups(_ L: Ledger, many: Bool) -> [AcctGroup] {
        var out: [AcctGroup] = []
        func add(_ id: String, _ name: String, _ list: [Account]) {
            if !list.isEmpty { out.append(AcctGroup(id: id, name: name, accounts: list)) }
        }
        if many {
            let rest: [Account] = L.accounts.filter { $0.type != .cash }
            for w in [Who.joint, .a, .b] { add(w.rawValue, L.name(w), rest.filter { $0.who == w }) }
        } else {
            add("bank", "Bank accounts", L.accounts.filter { $0.type == .current || $0.type == .save })
            add("invest", "Investments", L.accounts.filter { $0.type == .invest })
            add("cards", "Cards", L.accounts.filter { $0.type == .card })
        }
        add("cash", "Cash", L.accounts.filter { $0.type == .cash })
        return out
    }

    /// Duo5SplitAccountsMany: the search field and the owner groups once there are many accounts.
    private func isMany(_ L: Ledger) -> Bool {
        let owners: Int = Set(L.accounts.filter { $0.type != .cash }.map(\.who)).count
        let cash: Int = L.accounts.contains { $0.type == .cash } ? 1 : 0
        return L.accounts.count > 5 && owners + cash > 1
    }

    private var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private func filtered(_ gs: [AcctGroup], _ L: Ledger, many: Bool) -> [AcctGroup] {
        guard many && searching else { return gs }
        let q = query.trimmingCharacters(in: .whitespaces)
        return gs.compactMap { (g: AcctGroup) -> AcctGroup? in
            let list: [Account] = g.accounts.filter { a in
                let hay: [String] = [a.name, a.bank ?? "", a.last4 ?? "", a.type.label, L.name(a.who)]
                return hay.contains { $0.localizedCaseInsensitiveContains(q) }
            }
            return list.isEmpty ? nil : AcctGroup(id: g.id, name: g.name, accounts: list)
        }
    }

    private func groupSum(_ g: AcctGroup, _ L: Ledger) -> Double {
        g.accounts.reduce(0.0) { $0 + L.balance($1) }
    }

    /// "4 accounts · up AED 6,480 since July" (many: "11 accounts · 4 groups · …").
    private func overviewNote(_ L: Ledger, _ hist: MSHistory, many: Bool, groups: Int) -> String {
        var parts: [String] = [MSKit.count(L.accounts.count, "account")]
        if many { parts.append(MSKit.count(groups, "group")) }
        parts.append(MSKit.moved(hist.change, since: hist.since, money: L.money))
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func accountRow(_ a: Account, _ L: Ledger) -> some View {
        // Folded and upright nothing is picked (a tap opens the account's own page).
        let on = wide && selected == a.id
        Group {
            if a.type == .card {
                Button { pick(a.id) } label: { cardFace(a, L, on: on) }
                    .buttonStyle(PressStyle(scale: 0.98))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(cardSpoken(a, L))
            } else {
                let bal = L.balance(a)
                Button { pick(a.id) } label: {
                    MSItemFace(icon: acctIcon(a.type), title: a.name, sub: acctSub(a, L), amount: L.money.num(bal),
                               amountColor: bal < 0 ? Tok.hot : Tok.text, on: on)
                }
                .buttonStyle(PressStyle(scale: 0.98))
            }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(wide && on ? "Shows all accounts again. Touch and hold to edit it"
                           : wide ? "Shows its details. Touch and hold to edit it" : "Opens its details. Touch and hold to edit it")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: a.type == .card ? 20 : 34, style: .continuous))
        .contextMenu {
            Button { router.form = .account(a) } label: { Label("Edit account", systemImage: "pencil") }
            Button { router.open(.activity(account: a.id)) } label: { Label("Entries", systemImage: "list.bullet") }
        }
        .padding(.bottom, 10)
    }

    /// The card in the list: "Owed AED 3,150", the last four digits, "Due Dec 28 · 21% used"
    /// and the limit used as the thin bar.
    private func cardFace(_ a: Account, _ L: Ledger, on: Bool) -> some View {
        let cs = L.cardState(a)
        return MSPayCard(name: cardName(a, L), tagLabel: "Owed", tagValue: L.money.f(cs.owedOnCard), last4: a.last4 ?? "",
                         foot: cardFoot(cs), ratio: cs.utilisation ?? 0, palette: palette(a, L), on: on)
    }

    private func cardFoot(_ cs: CardPlanState) -> String {
        var parts: [String] = []
        if let d = cs.nextDue { parts.append("Due " + MSKit.monthDay(d)) }
        if let u = cs.utilisation { parts.append("\(Int((u * 100).rounded()))% used") }
        return parts.isEmpty ? "Credit card" : parts.joined(separator: " · ")
    }

    private func cardSpoken(_ a: Account, _ L: Ledger) -> String {
        let cs = L.cardState(a)
        var s = cardName(a, L)
        if let l4 = a.last4, !l4.isEmpty { s += " ending \(l4)" }
        s += ", \(L.money.f(cs.owedOnCard)) owed"
        if let u = cs.utilisation { s += ", \(Int((u * 100).rounded()))% of the limit used" }
        if let d = cs.nextDue { s += ", due \(MSKit.monthDay(d))" }
        return s
    }

    /// With many accounts a card that doesn't say whose it is gets the owner in front ("Bashar · Card").
    private func cardName(_ a: Account, _ L: Ledger) -> String {
        guard isMany(L), a.who != .joint else { return a.name }
        let owner = L.name(a.who)
        return a.name.localizedCaseInsensitiveContains(owner) ? a.name : owner + " · " + a.name
    }

    /// Each card keeps its colour: green, blue, copper, violet, in the order the cards were added.
    private func palette(_ a: Account, _ L: Ledger) -> Int {
        L.cards.firstIndex { $0.id == a.id } ?? 0
    }

    /// Open Duo: shows the item on the right (again: All accounts). Folded and upright: opens
    /// its details as their own page.
    private func pick(_ id: String?) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                selected = (id != nil && selected == id) ? nil : id
            }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.accountItem(id ?? "")) }
        }
    }

    /// Folded and upright: the item's page title (the account, or All accounts).
    private func detailLine(_ L: Ledger) -> String {
        guard let id = selected, let a = L.accounts.first(where: { $0.id == id }) else { return "All accounts" }
        return cardOr(a, L)
    }

    // MARK: Details

    @ViewBuilder
    private func details(_ L: Ledger, _ hist: MSHistory) -> some View {
        if !L.accounts.isEmpty {
            let a: Account? = selected.flatMap { id in L.accounts.first { $0.id == id } }
            MSDetailStack {
                if let a {
                    if a.type == .card { cardDetails(a, L) } else { accountDetails(a, L) }
                } else {
                    MSChartCard(title: "Balance history · all accounts", history: hist, range: $range, money: L.money)
                        .rise(1)
                    ownersCard(L).rise(2)
                }
            }
        }
    }

    private func cardOr(_ a: Account, _ L: Ledger) -> String {
        a.type == .card ? cardName(a, L) : a.name
    }

    /// "Who holds what": Shared, then each of you, with how many accounts and their total.
    private func ownersCard(_ L: Ledger) -> some View {
        var rows: [(name: String, n: Int, sum: Double)] = []
        for w in [Who.joint, .a, .b] {
            let list: [Account] = L.accounts.filter { $0.who == w }
            if list.isEmpty { continue }
            rows.append((name: w == .joint ? "Shared" : L.name(w), n: list.count, sum: list.reduce(0.0) { $0 + L.balance($1) }))
        }
        return MSRowsCard(cap: "Who holds what") {
            ForEach(Array(rows.enumerated()), id: \.offset) { k, r in
                ListRow(title: r.name, sub: MSKit.count(r.n, "account"), first: k == 0, trailing: {
                    AmountText(text: L.money.f(r.sum), color: r.sum < 0 ? Tok.hot : Tok.text)
                })
            }
        }
    }

    // An account (not a card).

    @ViewBuilder
    private func accountDetails(_ a: Account, _ L: Ledger) -> some View {
        let bal = L.balance(a)
        let recent: [Tx] = Array(L.tx.filter { $0.acct == a.id || $0.to == a.id }.prefix(3))
        let lead: String = (a.last4?.isEmpty == false) ? "··" + (a.last4 ?? "") : a.type.label
        let whose: String = a.who == .joint ? "Shared by you both" : L.name(a.who) + "’s"
        MSDetailMain(icon: acctIcon(a.type), title: a.name, sub: lead + " · " + whose, onEdit: { router.form = .account(a) },
                     bigCap: a.type == .invest ? "Value today" : "Balance", big: L.money.f(bal),
                     bigColor: bal < 0 ? Tok.hot : Tok.text, facts: accountFacts(a, L, recent))
            .id(a.id)
            .rise(0)
        MSChartCard(title: "Over time", history: history(L, ids: [a.id]), range: $range, money: L.money)
            .rise(1)
        MSRowsCard(cap: "Recent", more: (label: "See all in Activity", run: { router.open(.activity(account: a.id)) })) {
            ForEach(Array(recent.enumerated()), id: \.element.id) { k, t in recentRow(t, a, L, first: k == 0) }
            if recent.isEmpty { MSKit.note("Nothing logged in \(a.name) yet.") }
        }
        .rise(2)
        MSActions(items: [
            MSAction("Add entry") { router.add(store, L) { $0.acct = a.id } },
            MSAction("Transfer") { router.add(store, L) { $0.type = .transfer; $0.acct = a.id; $0.to = "" } },
            MSAction("Edit") { router.form = .account(a) },
            MSAction("Import statement") { router.open(.importStatement) },
        ])
    }

    private func accountFacts(_ a: Account, _ L: Ledger, _ recent: [Tx]) -> [(String, String)] {
        var f: [(String, String)] = [("Owner", L.name(a.who)), ("Updated", recent.first.map { dayLabel($0.date, L) } ?? "Nothing logged yet")]
        if let g = L.gain(a) { f.append(("Gain", (g >= 0 ? "+" : "") + L.money.f(g))) }
        if let apy = a.apy, apy > 0 { f.append(("Interest", "\(fmt(apy))% a year")) }
        return f
    }

    private func dayLabel(_ iso: String, _ L: Ledger) -> String {
        iso == L.todayIso ? "Today" : MSKit.monthDay(iso)
    }

    /// An entry as it moved this account: "Carrefour", "Today · Groceries", "−412" (money in, "+", mint).
    private func recentRow(_ t: Tx, _ a: Account, _ L: Ledger, first: Bool) -> some View {
        let d: Double = acctEffect(t, [a.id])
        let icon: String = t.type == .transfer ? Catalog.emoji("transfer") : t.type == .income ? Catalog.emoji("income") : Catalog.emoji(t.cat)
        let amount: String = (d > 0 ? "+" : "") + L.money.num(d)
        return Button { router.edit(t) } label: {
            ListRow(title: t.name, sub: dayLabel(t.date, L) + " · " + L.categoryName(t.cat), first: first) {
                IconTile(icon: icon)
            } trailing: {
                AmountText(text: amount, color: d > 0 ? Tok.cap : Tok.text)
            }
        }
        .buttonStyle(.press)
        .accessibilityHint("Edits the entry")
    }

    // A credit card.

    @ViewBuilder
    private func cardDetails(_ a: Account, _ L: Ledger) -> some View {
        let cs = L.cardState(a)
        let name = cardName(a, L)
        let l4: String = a.last4 ?? ""
        let limit: Double = a.limit ?? 0
        let limitText: String = limit > 0 ? L.money.f(limit) : "None set"
        let use: Int = Int(((cs.utilisation ?? 0) * 100).rounded())
        let plans: [Debt] = L.plansOnCard(a.id)
        let bar: MSBar? = cs.utilisation.map { MSBar(ratio: $0, note: "\(use)% of the \(limitText) limit used") }
        let facts: [(String, String)] = [("Statement due", cs.nextDue.map { MSKit.monthDay($0) } ?? "Not set"),
                                         ("Minimum", L.money.f(cs.minDue))]
        MSDetailMain(icon: "💳", title: l4.isEmpty ? name : "\(name) ··\(l4)",
                     sub: limit > 0 ? "Credit card · limit \(limitText)" : "Credit card", onEdit: { router.form = .account(a) },
                     bigCap: "Owed this statement", big: L.money.f(cs.owedOnCard),
                     bigColor: cs.owedOnCard > 0.005 ? Tok.hot : Tok.text, bar: bar, facts: facts,
                     later: cs.planRemaining > 0.005 ? L.money.f(cs.planRemaining) : nil) {
            MSPayCard(name: name, tagLabel: "Limit", tagValue: limitText, last4: l4,
                      foot: a.who == .joint ? "Shared card" : L.name(a.who), ratio: cs.utilisation ?? 0,
                      palette: palette(a, L), big: true)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name)\(l4.isEmpty ? "" : " ending \(l4)"), limit \(limitText), \(use)% used")
                .padding(.top, 14)
        }
        .id(a.id)
        .rise(0)
        payPill(a, cs, L)
        MSRowsCard(cap: MSKit.count(plans.count, "installment plan"),
                   more: (label: "See card entries in Activity", run: { router.open(.activity(account: a.id)) })) {
            ForEach(Array(plans.enumerated()), id: \.element.id) { k, p in
                PlanRowButton(plan: p, ledger: L, line: 0, topLine: k > 0)
            }
            if plans.isEmpty {
                MSKit.note("Bought something in monthly installments on this card? Add it as a plan and each installment is posted here in its month.")
            }
        }
        .rise(1)
        MSActions(items: [
            MSAction("Add entry") { router.add(store, L) { $0.acct = a.id } },
            MSAction("Edit card") { router.form = .account(a) },
            MSAction("Add a plan") { router.form = .cardPlan(nil, a.id) },
            MSAction("Import statement") { router.open(.importStatement) },
        ])
    }

    /// "Pay AED 3,150" (the board's 48pt full-width pill, ".gg" 16pt medium). Cards keep the
    /// keypad (as Debts): Pay in full, Minimum or Other amount, each opening Add entry as
    /// a move from the everyday account to the card, the amount filled in.
    @ViewBuilder
    private func payPill(_ a: Account, _ cs: CardPlanState, _ L: Ledger) -> some View {
        if cs.owedOnCard > 0.005 {
            let text = L.money.f(cs.owedOnCard)
            Menu {
                Button { payCard(a, cs.owedOnCard, L) } label: { Label("Pay in full, \(text)", systemImage: "checkmark.circle") }
                Button { payCard(a, cs.minDue, L) } label: {
                    Label("Minimum, \(L.money.f(cs.minDue))", systemImage: "arrow.right.circle")
                }
                Button { payCard(a, nil, L) } label: { Label("Other amount", systemImage: "number") }
            } label: {
                Text("Pay \(text)").font(.geist(16, .medium)).foregroundStyle(Tok.ggText).lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background { GlowFill(kind: .glass) }
                    .contentShape(Capsule())
            }
            .accessibilityLabel("Pay \(a.name), \(text) on the card")
            .accessibilityHint("Pay in full, the minimum or another amount")
        }
    }

    /// Opens the keypad as a move from the everyday account to the card (empty for another amount).
    private func payCard(_ a: Account, _ amount: Double?, _ L: Ledger) {
        let from: String? = L.mainAccountId == a.id ? L.accounts.first(where: { $0.type != .card })?.id : L.mainAccountId
        router.add(store, L) { d in
            d.type = .transfer
            d.acct = from ?? ""
            d.to = a.id
            if let amount { d.amt = EntryDraft.keypadAmount(amount) }
            d.name = "\(a.name) payment"
        }
    }
}

private struct AcctGroup: Identifiable {
    let id: String
    let name: String
    let accounts: [Account]
}

private func acctIcon(_ t: AccountType) -> String {
    switch t {
    case .current, .save: return "🏦"
    case .cash: return "👛"
    case .card: return "💳"
    case .invest: return "📈"
    }
}

/// The board's short line: "··4821", a card's "··0937 · limit 15,000"; without the last four
/// digits, the kind of account and the bank ("Cash", "Savings · Emirates NBD").
private func acctSub(_ a: Account, _ L: Ledger) -> String {
    var parts: [String] = []
    if let l4 = a.last4, !l4.isEmpty {
        parts.append("··" + l4)
    } else {
        parts.append(a.type.label)
        if let b = a.bank, !b.isEmpty { parts.append(b) }
    }
    if a.type == .card, let lim = a.limit, lim > 0 { parts.append("limit " + L.money.num(lim)) }
    return parts.joined(separator: " · ")
}

/// "+ Add an account" at the end of the list (".gg" 44pt, 14pt, 18pt sides, 4pt above): a new
/// account, credit card or investment, and Move money between accounts.
@MainActor
private struct AcctAddMenu: View {
    var canMove: Bool
    var move: () -> Void
    @Environment(Router.self) private var router
    var body: some View {
        Menu {
            Button { router.form = .account(nil) } label: { Label("Account", systemImage: "building.columns") }
            Button { router.form = .newCard } label: { Label("Credit card", systemImage: "creditcard") }
            Button { router.form = .newInvestment } label: { Label("Investment", systemImage: "chart.line.uptrend.xyaxis") }
            if canMove {
                Divider()
                Button(action: move) { Label("Move money between accounts", systemImage: "arrow.left.arrow.right") }
            }
        } label: {
            Text("+ Add an account").font(.geist(14, .semibold)).foregroundStyle(Tok.ggText).lineLimit(1)
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .accessibilityLabel("Add an account")
        .accessibilityHint("An account, a credit card or an investment" + (canMove ? ", or move money between accounts" : ""))
    }
}

/// The 44pt round glass button face with an 18pt line icon (stroke 2.6).
private struct AcctRoundLabel: View {
    var icon: String
    var body: some View {
        LineGlyph(name: icon, size: 18, weight: 2.6)
            .foregroundStyle(Tok.ggText)
            .frame(width: 44, height: 44)
            .background { GlowFill(kind: .glass) }
            .contentShape(Circle())
    }
}

/// An empty page as on Duo5StatesEmpty: 18pt padding, the 26pt emoji, the title (17
/// semibold, 8 below), what goes here (14, 1.45 line height, 6 below) and one glass button
/// (44pt, 14pt, 16pt sides, 12 below).
private struct AcctEmptyCard: View {
    var icon: String
    var title: String
    var text: String
    var label: String
    var action: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(icon).font(.system(size: 26)).accessibilityHidden(true)
            Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                Text(label).font(.geist(14, .semibold)).foregroundStyle(Tok.ggText)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background { GlowFill(kind: .glass) }
                    .contentShape(Capsule())
            }
            .buttonStyle(.press)
            .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }
}

// MARK: - List-and-details kit

// The pieces Accounts, Net worth, Savings pots and Bills share (Duo5SplitAccounts / Networth /
// Pots / Bills). Numbers from the boards' CSS: `.icard` (the list's cards, 14 × 16, 10 below),
// `.grph` (group heads), `.pcard` (payment cards), the details' `.card`s, `.lrow`, `.chip`,
// `.gg` pills and `.thin` bars.

enum MSKit {
    /// "1 account", "4 accounts".
    static func count(_ n: Int, _ word: String) -> String { "\(n) \(word)" + (n == 1 ? "" : "s") }

    /// "Dec 14", as the boards write dates.
    static func monthDay(_ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        return "\(DateKit.monthName(String(iso.prefix(7)), short: true)) \(d)"
    }

    /// "up AED 6,480 since July", "down AED 120 since July" or "no change since July".
    static func moved(_ d: Double, since: String, money: Money) -> String {
        if abs(d) < 0.5 { return "no change since \(since)" }
        return (d > 0 ? "up " : "down ") + money.f(abs(d)) + " since \(since)"
    }

    /// A soft 12pt line inside a list card (nothing to show yet).
    @MainActor
    static func note(_ s: String) -> some View {
        Text(s).font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4).padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// ".thin" track: Night rgba(255,255,255,.1), Paper rgba(22,32,27,.1).
    static let track = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
}

/// The chart's range (3M / 6M / 1Y). A range runs from the first of its first month: 6M in
/// December is July to today, "since July".
enum MSRange: String, CaseIterable, Identifiable {
    case three = "3M", six = "6M", year = "1Y"
    var id: String { rawValue }
    var months: Int {
        switch self {
        case .three: return 3
        case .six: return 6
        case .year: return 12
        }
    }
    var spoken: String {
        switch self {
        case .three: return "3 months"
        case .six: return "6 months"
        case .year: return "1 year"
        }
    }
}

/// A value over the chart's range: where it stood before the range, then each point after.
struct MSHistory {
    var base: Double
    var values: [Double]
    /// "July": the range's first month.
    var since: String
    var labels: [String]
    var last: Double { values.last ?? base }
    var change: Double { last - base }
    var points: [Double] { [base] + values }
}

/// The list cards' face (".card.icard": 14 × 16 padding, 34pt corners, full width). Picked: a
/// 1.5pt ring in the text colour just inside the edge (inset 0 0 0 1.5px currentColor).
struct MSCardFace: ViewModifier {
    var on: Bool

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 34) }
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: 33, style: .circular)
                        .strokeBorder(Tok.text, lineWidth: 1.5)
                        .padding(1)
                        .transition(.opacity)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
    }
}

/// The list's first card, the page's summary (lit while the overview shows): a 13pt soft
/// caption, the 28pt 600 figure (−0.02em) and a 13pt note in the caption colour, 2pt apart;
/// 10pt below it.
struct MSOverviewCard: View {
    var cap: String
    var big: String
    var note: String
    var noteColor: Color = Tok.cap
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(cap).font(.geist(13)).foregroundStyle(Tok.sub2).lineLimit(1)
                Text(big).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                if !note.isEmpty {
                    Text(note).font(.geist(13)).foregroundStyle(noteColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .modifier(MSCardFace(on: on))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "" : "Shows the overview")
        .padding(.bottom, 10)
    }
}

/// A group's head (".grph": 6pt above, 8pt below, 4pt sides): the caption and, on the right,
/// the group's total (12pt, soft).
struct MSGroupHead: View {
    var title: String
    var sum: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Cap(title).lineLimit(1)
            Spacer(minLength: 8)
            if !sum.isEmpty {
                Text(sum).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            }
        }
        .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 8)
    }
}

/// One item as its own glass card: the 36pt tile, the 16pt name, the 12pt note 3pt under it,
/// an optional 6pt bar 8pt under that, and the 16pt 500 figure on the right; 12pt gaps.
struct MSItemFace: View {
    var icon: String
    var title: String
    var sub: String = ""
    var amount: String = ""
    var amountColor: Color = Tok.text
    var ratio: Double? = nil
    var hot = false
    var on = false

    var body: some View {
        HStack(spacing: 12) {
            IconTile(icon: icon)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                if !sub.isEmpty {
                    Text(sub).font(.geist(12)).foregroundStyle(hot ? Tok.hot : Tok.sub).lineLimit(1).padding(.top, 3)
                }
                if let ratio {
                    MSThinBar(ratio: ratio).padding(.top, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !amount.isEmpty {
                Text(amount).font(.geist(16, .medium)).foregroundStyle(amountColor)
                    .lineLimit(1).fixedSize()
                    .contentTransition(.numericText())
            }
        }
        .modifier(MSCardFace(on: on))
        .accessibilityElement(children: .combine)
    }
}

/// ".thin": a 6pt (or 8pt) track with the accent bar (warm when `hot`) growing in from the left.
struct MSThinBar: View {
    var ratio: Double
    var hot = false
    var height: CGFloat = 6

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(MSKit.track)
            if hot {
                GrowFill(ratio: Money.pct(ratio), style: Tok.hotGradient)
            } else {
                GrowFill(ratio: Money.pct(ratio), style: Tok.accentGradient)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A credit card drawn as a payment card (".pcard"): 20pt corners, the card's diagonal colour
/// (135°) with a white sheen from the top left (115°, .18 → 0 at 42%), a soft drop and a 1pt
/// light along the top. Top: the name (14pt 600) and the tag: "Owed" 11pt right-aligned above
/// the amount 18pt 600. Middle: the gold chip (34 × 26) and the two network circles. Foot: the
/// last four digits in mono (15pt, .12em) with the due date (11pt) and the 5pt limit bar.
/// The list's card is 152pt high (14 × 16 in); `big` is the details' card: 1.586 wide to high,
/// at most 360pt, 18 × 20 in, the digits 19pt and the chip 40 × 30. Picked: a 2pt lime ring
/// 3pt outside the edge.
struct MSPayCard: View {
    var name: String
    var tagLabel: String
    var tagValue: String
    var last4: String
    var foot: String
    var ratio: Double
    var palette: Int
    var big = false
    var on = false

    /// The boards' card colours: 0%, 60%, 100% along the diagonal.
    static let palettes: [[UInt32]] = [
        [0x2A7A62, 0x0F3A2E, 0x0A231C], [0x3E6596, 0x1B2F4D, 0x0F1A2C],
        [0xB07650, 0x5A3420, 0x2E1A10], [0x8A72C9, 0x4A3A7E, 0x231B40],
    ]
    private static let ink = Color(hex: 0xF7FAF8)
    private static let soft = Color(hex: 0xF7FAF8, opacity: 0.75)

    var body: some View {
        let p: [UInt32] = MSPayCard.palettes[((palette % 4) + 4) % 4]
        let face = VStack(alignment: .leading, spacing: 0) {
            top
            Spacer(minLength: 6)
            middle
            Spacer(minLength: 6)
            bottom
        }
        .padding(.vertical, big ? 18 : 14).padding(.horizontal, big ? 20 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { surface(p) }
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        if big {
            face.aspectRatio(1.586, contentMode: .fit)
                .frame(maxWidth: 360, alignment: .leading)
        } else {
            face.frame(height: 152)
                .overlay {
                    if on {
                        RoundedRectangle(cornerRadius: 24, style: .circular)
                            .stroke(Color(hex: 0xD8F59A), lineWidth: 2)
                            .padding(-4)
                            .transition(.opacity)
                    }
                }
        }
    }

    private var top: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(name).font(.geist(14, .semibold)).foregroundStyle(MSPayCard.ink).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Fix 33b: "Owed" (11pt) above the amount (18/600), right-aligned, 2pt apart.
            VStack(alignment: .trailing, spacing: 2) {
                Text(tagLabel).font(.geist(11, .medium)).foregroundStyle(MSPayCard.soft)
                    .lineBox(1.2, size: 11)
                Text(tagValue).font(.geist(18, .semibold)).foregroundStyle(MSPayCard.ink)
                    .lineBox(1.15, size: 18)
            }
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }

    private var middle: some View {
        HStack(spacing: 0) {
            let chip = RoundedRectangle(cornerRadius: 6, style: .circular)
            chip.fill(LinearGradient(colors: [Color(hex: 0xE9D49A), Color(hex: 0xB8964F)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(chip.strokeBorder(Color.black.opacity(0.25), lineWidth: 1))
                .frame(width: big ? 40 : 34, height: big ? 30 : 26)
            Spacer(minLength: 0)
            ZStack(alignment: .leading) {
                Circle().fill(Color(hex: 0xF7FAF8, opacity: 0.55)).frame(width: 24, height: 24)
                Circle().fill(Color(hex: 0xF7FAF8, opacity: 0.3)).frame(width: 24, height: 24).offset(x: 14)
            }
            .frame(width: 38, height: 24, alignment: .leading)
        }
        .accessibilityHidden(true)
    }

    private var bottom: some View {
        let size: CGFloat = big ? 19 : 15
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(last4.isEmpty ? "••••" : "•••• " + last4)
                    .font(.system(size: size, weight: .medium, design: .monospaced))
                    .tracking(em: 0.12, size: size)
                    .foregroundStyle(MSPayCard.ink)
                    .lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Text(foot).font(.geist(11)).foregroundStyle(MSPayCard.soft).lineLimit(1)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0xF7FAF8, opacity: 0.22))
                GrowFill(ratio: Money.pct(ratio), style: MSPayCard.ink)
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
    }

    private func surface(_ p: [UInt32]) -> some View {
        BoxSurface(shape: .rounded(20), shadows: [BoxShadow(Color.black.opacity(0.35), y: 10, blur: 24),
                                                  .inner(Color.white.opacity(0.22), y: 1)]) {
            ZStack {
                LinearGradient(stops: [.init(color: Color(hex: p[0]), location: 0),
                                       .init(color: Color(hex: p[1]), location: 0.6),
                                       .init(color: Color(hex: p[2]), location: 1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                LinearGradient(stops: [.init(color: Color.white.opacity(0.18), location: 0),
                                       .init(color: Color.white.opacity(0), location: 0.42)],
                               startPoint: UnitPoint(x: 0, y: 0.27), endPoint: UnitPoint(x: 1, y: 0.73))
            }
        }
    }
}

/// The details' cards, 12pt apart. (The open board has them touching, a board slip; the
/// folded boards and the other pages keep 12.)
struct MSDetailStack<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The bar under the big figure (8pt) and its 12pt note.
struct MSBar {
    var ratio: Double
    var note: String
    var hot = false
}

/// The details' first card (".card", 22pt): the tile with the name (17pt 600) and its line
/// (12pt, 2 below), Edit (".gg" 38pt, 13pt, 14pt sides); then anything extra (a card's face);
/// the caption (13pt soft, 16 above), the figure (32pt 600, −0.02em), the optional bar with
/// its note, and the facts two to a row (12pt label, 15pt value; 10pt apart, 14 above). A card
/// with installments still to bill shows them as their own line under the figure (`later`).
struct MSDetailMain<Extra: View>: View {
    var icon: String
    var title: String
    var sub: String
    var onEdit: (() -> Void)? = nil
    var editLabel = "Edit"
    var bigCap: String
    var big: String
    var bigColor: Color = Tok.text
    var bar: MSBar? = nil
    var facts: [(String, String)] = []
    /// A card: its installments still to be billed (not part of the figure), nil: none.
    var later: String? = nil
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    if !sub.isEmpty {
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let onEdit {
                    GlowButton(editLabel, compact: true, height: 38, fontSize: 13, hPad: 14, action: onEdit)
                        .accessibilityLabel("\(editLabel) \(title)")
                }
            }
            extra
            Text(bigCap).font(.geist(13)).foregroundStyle(Tok.sub2).padding(.top, 16)
            Text(big).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32).foregroundStyle(bigColor)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            if let later {
                LaterInstallmentsLine(amount: later).padding(.top, 10)
            }
            if let bar {
                MSThinBar(ratio: bar.ratio, hot: bar.hot, height: 8).padding(.top, 8)
                Text(bar.note).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            if !facts.isEmpty {
                MSFacts(facts: facts).padding(.top, 14)
            }
        }
        .glassCard()
    }
}

extension MSDetailMain where Extra == EmptyView {
    init(icon: String, title: String, sub: String, onEdit: (() -> Void)? = nil, editLabel: String = "Edit",
         bigCap: String, big: String, bigColor: Color = Tok.text, bar: MSBar? = nil, facts: [(String, String)] = []) {
        self.init(icon: icon, title: title, sub: sub, onEdit: onEdit, editLabel: editLabel, bigCap: bigCap, big: big,
                  bigColor: bigColor, bar: bar, facts: facts, extra: { EmptyView() })
    }
}

/// A card's installments still to be billed, as their own line beside "Owed this statement"
/// (Fix28Quick 4; Accounts and Debts): "📆 Installments later" and the amount (600), 15pt, in a
/// 46pt row (16pt corners, 14pt sides, a 6% fill and a 1pt edge), so the statement figure is
/// the same on both pages.
struct LaterInstallmentsLine: View {
    var amount: String

    var body: some View {
        HStack(spacing: 8) {
            Text("📆").font(.system(size: 15)).accessibilityHidden(true)
            Text("Installments later").font(.geist(15)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(amount).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Tok.stroke, lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Installments later, \(amount), billed in the months ahead, not part of this statement")
    }
}

/// Facts two to a row (`grid-template-columns: 1fr 1fr; gap: 10px`).
struct MSFacts: View {
    var facts: [(String, String)]

    var body: some View {
        let rows: [Int] = Array(stride(from: 0, to: facts.count, by: 2))
        VStack(alignment: .leading, spacing: 10) {
            ForEach(rows, id: \.self) { k in
                HStack(alignment: .top, spacing: 10) {
                    cell(facts[k])
                    if k + 1 < facts.count {
                        cell(facts[k + 1])
                    } else {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                    }
                }
            }
        }
    }

    private func cell(_ f: (String, String)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(f.0).font(.geist(12)).foregroundStyle(Tok.sub)
            Text(f.1).font(.geist(15)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A list card in the details (".card" 12 × 18): the caption (4pt above and below), rows
/// (".lrow", ".sw-row") and an optional link pill (".gg" 40pt, 14pt, 16pt sides; 8 above, 4 below).
struct MSRowsCard<Content: View>: View {
    var cap: String
    var more: (label: String, run: () -> Void)? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(cap).padding(.vertical, 4)
            content
            if let more {
                GlowButton(more.label, compact: true, height: 40, fontSize: 14, hPad: 16, action: more.run)
                    .padding(.top, 8).padding(.bottom, 4)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }
}

/// A link on its own under a card (".gg" 40pt, 14pt, 16pt sides).
struct MSLink: View {
    var title: String
    var action: () -> Void
    var body: some View {
        GlowButton(title, compact: true, height: 40, fontSize: 14, hPad: 16, action: action)
    }
}

/// "Move money" (".card" 22pt): the label (15pt), − (".gg.rb" 40pt), the step (16pt 600, at
/// least 80pt wide) and +; the note under it (12pt soft, 8 above).
struct MSStepCard: View {
    var label: String
    var value: String
    var note: String
    var lessLabel: String
    var moreLabel: String
    var canLess = true
    var less: () -> Void
    var more: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                RoundButton(icon: "minus", label: lessLabel, size: 40, action: less)
                    .disabled(!canLess)
                    .opacity(canLess ? 1 : 0.42)
                Text(value).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(minWidth: 80)
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
                RoundButton(icon: "plus", label: moreLabel, size: 40, action: more)
            }
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .glassCard()
    }
}

struct MSAction {
    var title: String
    var run: () -> Void
    init(_ title: String, _ run: @escaping () -> Void) { self.title = title; self.run = run }
}

/// The actions under the details (".gg" 44pt, 14pt, 18pt sides, 8pt apart, wrapping).
struct MSActions: View {
    var items: [MSAction]
    var body: some View {
        FlowRow(spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, x in
                GlowButton(x.title, compact: true, height: 44, fontSize: 14, hPad: 18, action: x.run)
            }
        }
    }
}

/// A chart card (".card" 22pt): the caption, the 110pt line chart (12 below), the month labels
/// spread edge to edge (11pt, 4 below) and the 3M / 6M / 1Y chips (36pt, 14pt, 14pt sides;
/// 12 below).
struct MSChartCard: View {
    var title: String
    var history: MSHistory
    @Binding var range: MSRange
    var money: Money
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(title)
            MSLineChart(values: history.points)
                .frame(height: 110)
                .padding(.top, 12)
                .accessibilityElement()
                .accessibilityLabel("\(title), \(range.spoken)")
                .accessibilityValue("From \(money.f(history.base)) to \(money.f(history.last))")
            HStack(spacing: 0) {
                ForEach(Array(history.labels.enumerated()), id: \.offset) { k, l in
                    if k > 0 { Spacer(minLength: 4) }
                    Text(l)
                }
            }
            .font(.geist(11)).foregroundStyle(Tok.sub)
            .padding(.top, 4)
            .accessibilityHidden(true)
            HStack(spacing: 8) {
                ForEach(MSRange.allCases) { r in
                    Chip(r.rawValue, on: range == r, height: 36, fontSize: 14, hPad: 14) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { range = r }
                    }
                    .accessibilityLabel(r.spoken)
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Range")
        }
        .glassCard()
    }
}

/// The boards' chart (`viewBox 0 0 300 96` stretched to 110pt): a 2.4pt line (mint; deep mint
/// on Paper) over a mint fill (.35 → 0), keeping 16/96 of the height clear above and 18/96 below.
struct MSLineChart: View {
    var values: [Double]
    var body: some View {
        GeometryReader { g in
            let pts: [CGPoint] = acctPoints(values, size: g.size, top: g.size.height * 16 / 96, bottom: g.size.height * 18 / 96)
            ZStack {
                acctArea(pts, height: g.size.height)
                    .fill(LinearGradient(colors: [Color(hex: 0x9FE8CF, opacity: 0.35), Color(hex: 0x9FE8CF, opacity: 0)],
                                         startPoint: .top, endPoint: .bottom))
                acctLine(pts)
                    .stroke(Color.dyn(0x9FE8CF, 0x1F7A5C), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

// MARK: - One account (Activity)

/// One account: its balance history, + Entry, Transfer out, Edit, Entries, Import statement
/// and, for a card, its installment plans. Accounts (open Duo, the picked account, with the ×
/// back to all accounts) and Activity for one account.
@MainActor
struct AcctDetail: View {
    var account: Account
    var ledger: Ledger
    var showEntries: Bool
    /// Accounts on the open Duo: the × in the corner goes back to all accounts.
    var onClose: (() -> Void)? = nil
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let a = account
        let L = ledger
        VStack(alignment: .leading, spacing: 0) {
            AcctHistory(ledger: L, ids: [a.id], title: a.type.label + " · " + a.name, current: L.balance(a)) {
                if let close = onClose {
                    Button(action: close) { AcctRoundLabel(icon: "xmark") }
                        .buttonStyle(.press)
                        .accessibilityLabel("All accounts")
                        .accessibilityHint("Shows the balance across all accounts again")
                }
            }
            actions(a, L).padding(.top, 16)
            if a.type == .card { cardPlans(a, L) }
        }
    }

    private func actions(_ a: Account, _ L: Ledger) -> some View {
        FlowRow(spacing: 8) {
            GlowButton("Entry", icon: "plus", kind: .primary, compact: true) { router.add(store, L) { $0.acct = a.id } }
                .accessibilityLabel("Add an entry to \(a.name)")
            GlowButton("Transfer out", icon: "arrow.up.right", compact: true) {
                router.add(store, L) { $0.type = .transfer; $0.acct = a.id; $0.to = "" }
            }
            GlowButton("Edit", icon: "pencil", compact: true) { router.form = .account(a) }
                .accessibilityLabel("Edit \(a.name)")
            if showEntries {
                GlowButton("Entries", icon: "list.bullet", compact: true) { router.open(.activity(account: a.id)) }
                    .accessibilityLabel("Entries in \(a.name)")
            }
            GlowButton("Import statement", icon: "square.and.arrow.down", compact: true) { router.open(.importStatement) }
                .accessibilityHint("Adds entries from a CSV, Excel or PDF statement")
        }
    }

    /// A card's installment plans: what each still has to bill and the next one (each opens
    /// its own page), and + Installment plan.
    private func cardPlans(_ a: Account, _ L: Ledger) -> some View {
        let plans = L.plansOnCard(a.id)
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Installment plans").padding(.top, 20).padding(.bottom, 2)
            ForEach(plans) { p in PlanRowButton(plan: p, ledger: L, line: 0.1) }
            if plans.isEmpty {
                Text("Bought something in monthly installments on this card? Add it as a plan and each installment is posted here in its month.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button { router.form = .cardPlan(nil, a.id) } label: {
                Label("Installment plan", systemImage: "plus").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("Add an installment plan")
        }
    }
}

/// The top of the board's first card: "Across all accounts" (15, soft), the balance (34
/// semibold, −0.02em), how it moved since the range began (13, mint), the 44pt corner button;
/// the 96pt line chart (12 below), the month labels spread edge to edge (11, 4 below) and the
/// 3M / 6M / 1Y chips (36pt, 14pt, 14pt sides; 12 below). A range runs from the first of its
/// first month: 6M in December is July to today, "since July".
private struct AcctHistory<Corner: View>: View {
    var ledger: Ledger
    var ids: [String]
    var title: String
    var current: Double
    @ViewBuilder var corner: Corner
    @State private var range: MSRange = .six

    var body: some View {
        let L = ledger
        let today: Date = DateKit.date(L.todayIso)
        let firstYm: String = DateKit.addMonths(DateKit.ym(today), -(range.months - 1))
        let start: Date = DateKit.date(firstYm + "-01")
        let hist: (base: Double, values: [Double]) = acctSeries(L, ids: Set(ids), from: start, to: today)
        let last: Double = hist.values.last ?? current
        let change: Double = last - hist.base
        let labels: [String] = msMonthLabels(today: today, months: range.months)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.geist(15)).foregroundStyle(Tok.sub2).lineLimit(2)
                    Text(L.money.f(current)).font(.geist(34, .semibold)).tracking(em: -0.02, size: 34)
                        .foregroundStyle(current < 0 ? Tok.hot : Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                        .padding(.top, 2)
                    Text(changeText(change, since: DateKit.monthName(firstYm), money: L.money))
                        .font(.geist(13)).foregroundStyle(change < -0.5 ? Tok.hot : Tok.cap).padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                corner
            }
            AcctLineChart(values: [hist.base] + hist.values)
                .frame(height: 96)
                .padding(.top, 12)
                .accessibilityElement()
                .accessibilityLabel("Balance history, \(range.spoken)")
                .accessibilityValue("From \(L.money.f(hist.base)) to \(L.money.f(last))")
            monthRow(labels)
            HStack(spacing: 8) {
                ForEach(MSRange.allCases) { r in
                    Chip(r.rawValue, on: range == r, height: 36, fontSize: 14, hPad: 14) { range = r }
                        .accessibilityLabel(r.spoken)
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Range")
        }
    }

    /// `justify-content: space-between`: first at the left edge, last at the right.
    private func monthRow(_ labels: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { k, l in
                if k > 0 { Spacer(minLength: 4) }
                Text(l)
            }
        }
        .font(.geist(11)).foregroundStyle(Tok.sub)
        .padding(.top, 4)
        .accessibilityHidden(true)
    }

    /// "+AED 6,480 since July", "−AED 120 since July" or "No change since July".
    private func changeText(_ d: Double, since: String, money: Money) -> String {
        if abs(d) < 0.5 { return "No change since \(since)" }
        return (d > 0 ? "+" : "") + money.f(d) + " since \(since)"
    }
}

/// How an entry moves the accounts in `ids`, as `Ledger` works out balances: expenses take
/// from the account, income adds, a transfer (pot moves included) leaves one and lands in `to`.
private func acctEffect(_ t: Tx, _ ids: Set<String>) -> Double {
    var d = 0.0
    switch t.type {
    case .expense:
        if ids.contains(t.acct) { d -= t.amt }
    case .income:
        if ids.contains(t.acct) { d += t.amt }
    case .transfer:
        if ids.contains(t.acct) { d -= t.amt }
        if let to = t.to, ids.contains(to) { d += t.amt }
    }
    return d
}

/// The balance of `ids` just before `from` (`base`: opening balances plus every earlier entry)
/// and at the end of every day from `from` to `to`.
private func acctSeries(_ L: Ledger, ids: Set<String>, from: Date, to: Date) -> (base: Double, values: [Double]) {
    let fromIso = DateKit.iso(from)
    let toIso = DateKit.iso(to)
    var bal: Double = L.accounts.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.opening }
    var byDay: [String: Double] = [:]
    for t in L.tx {
        let d = acctEffect(t, ids)
        if d == 0 || t.date > toIso { continue }
        if t.date < fromIso { bal += d } else { byDay[t.date, default: 0] += d }
    }
    let base: Double = bal
    let cal = DateKit.cal
    var out: [Double] = []
    var day = DateKit.date(fromIso)
    let end = DateKit.date(toIso)
    while day <= end && out.count < 400 {
        bal += byDay[DateKit.iso(day)] ?? 0
        out.append(bal)
        guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
        day = next
    }
    return (base: base, values: out)
}

/// "Oct Nov Dec" for 3M, six months for 6M, and for 1Y "Jan Apr Jul Oct Dec" (as the board).
func msMonthLabels(today: Date, months: Int) -> [String] {
    let ym = DateKit.ym(today)
    let all: [String] = (0..<months).reversed().map { DateKit.monthName(DateKit.addMonths(ym, -$0), short: true) }
    if all.count <= 6 { return all }
    return [0, 3, 6, 9, all.count - 1].map { all[$0] }
}

/// The balance line (2.4pt, round caps; mint, deep mint on Paper) as a smooth curve over a
/// soft mint fill (.35 → 0). As on the board the line keeps 16pt clear above and 18pt below.
private struct AcctLineChart: View {
    var values: [Double]
    var body: some View {
        GeometryReader { g in
            let pts: [CGPoint] = acctPoints(values, size: g.size)
            ZStack {
                acctArea(pts, height: g.size.height)
                    .fill(LinearGradient(colors: [Color(hex: 0x9FE8CF, opacity: 0.35), Color(hex: 0x9FE8CF, opacity: 0)],
                                         startPoint: .top, endPoint: .bottom))
                acctLine(pts)
                    .stroke(Color.dyn(0x9FE8CF, 0x1F7A5C), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

private func acctPoints(_ values: [Double], size: CGSize, top: CGFloat = 16, bottom: CGFloat = 18) -> [CGPoint] {
    guard !values.isEmpty, size.width > 0 else { return [] }
    // About 30 points (the last day always included), so the curve reads as a trend.
    let step: Int = max(1, Int((Double(values.count) / 30).rounded(.up)))
    var picked: [Double] = stride(from: 0, to: values.count, by: step).map { values[$0] }
    if (values.count - 1) % step != 0, let last = values.last { picked.append(last) }
    let lo: Double = picked.min() ?? 0
    let hi: Double = picked.max() ?? 0
    let span: Double = hi - lo
    let n = picked.count
    let usable: CGFloat = max(0, size.height - top - bottom)
    var pts: [CGPoint] = []
    for k in 0..<n {
        let x: CGFloat = n > 1 ? size.width * CGFloat(k) / CGFloat(n - 1) : 0
        let r: Double = span > 0 ? (picked[k] - lo) / span : 0.5
        let y: CGFloat = top + usable * CGFloat(1 - r)
        pts.append(CGPoint(x: x, y: y))
    }
    if pts.count == 1, let p = pts.first { pts.append(CGPoint(x: size.width, y: p.y)) }
    return pts
}

/// Catmull-Rom through the points as cubic curves, the control points held between each
/// pair's heights so the curve never overshoots.
private func acctLine(_ pts: [CGPoint]) -> Path {
    var p = Path()
    guard let first = pts.first else { return p }
    p.move(to: first)
    guard pts.count > 1 else { return p }
    for i in 0..<(pts.count - 1) {
        let p0 = pts[max(0, i - 1)]
        let p1 = pts[i]
        let p2 = pts[i + 1]
        let p3 = pts[min(pts.count - 1, i + 2)]
        let lo: CGFloat = min(p1.y, p2.y)
        let hi: CGFloat = max(p1.y, p2.y)
        let c1y: CGFloat = min(hi, max(lo, p1.y + (p2.y - p0.y) / 6))
        let c2y: CGFloat = min(hi, max(lo, p2.y - (p3.y - p1.y) / 6))
        let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: c1y)
        let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: c2y)
        p.addCurve(to: p2, control1: c1, control2: c2)
    }
    return p
}

private func acctArea(_ pts: [CGPoint], height: CGFloat) -> Path {
    var p = acctLine(pts)
    guard let first = pts.first, let last = pts.last else { return p }
    p.addLine(to: CGPoint(x: last.x, y: height))
    p.addLine(to: CGPoint(x: first.x, y: height))
    p.closeSubpath()
    return p
}
