import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Accounts

/// Duo5MoreAccounts / Duo5MoreAccountsMany: the balance across all accounts with its history
/// (worked out from the entries, never stored), 3M / 6M / 1Y, the + for a new account, card or
/// investment; then the accounts: a flat list, or with many accounts a search field and the
/// accounts folded by owner (Joint, each of you, Cash) with each group's total; the line
/// "4 accounts · AED 48,210 · Cards show as money owed" under it. Cards flow in the boards'
/// two balanced columns (`ColumnFlow`).
///
/// Picking an account (open Duo) lights its row and turns the first card into that account:
/// its history, + Entry, Transfer out, Edit, Entries, Import and a card's installment plans;
/// the × on it goes back to all accounts. Folded, an account opens its own Activity page.
@MainActor
struct AccountsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Open Duo: the account shown in the first card (nil = all accounts).
    @State private var selected: String?
    /// Owner groups folded shut.
    @State private var folded: Set<String> = []
    @State private var query = ""

    var body: some View {
        if let L = store.ledger() {
            Page(title: "Accounts", cap: "More", route: .accounts) {
                if L.accounts.isEmpty {
                    AcctEmptyCard(icon: "🏦", title: "No accounts yet",
                                  text: "Add your current account, cash, cards and savings. Balances follow from what you log.",
                                  label: "Add an account") { router.form = .account(nil) }
                        .rise(0)
                } else {
                    content(L)
                }
            }
        }
    }

    private func content(_ L: Ledger) -> some View {
        let gs = groups(L)
        let many = isMany(L, gs)
        return ColumnFlow {
            topCard(L).rise(0)
            if many {
                SearchField(text: $query, prompt: "Search \(L.accounts.count) accounts")
                    .accessibilityLabel("Search accounts")
                    .rise(1)
            }
            listCard(L, gs, many: many).rise(2)
            footnote(L, gs, many: many)
        }
    }

    // MARK: First card

    /// All accounts together, or (open Duo) the picked account.
    @ViewBuilder
    private func topCard(_ L: Ledger) -> some View {
        if router.isWide, let id = selected, let a = L.accounts.first(where: { $0.id == id }) {
            AcctDetail(account: a, ledger: L, showEntries: true, onClose: { pick(nil) })
                .glassCard()
                .id(a.id)
                .transition(.opacity)
        } else {
            AcctHistory(ledger: L, ids: L.accounts.map(\.id), title: "Across all accounts", current: L.accountsTotal) {
                AcctAddMenu(canMove: L.accounts.count > 1) { router.add(store, L) { $0.type = .transfer } }
            }
            .glassCard()
            .transition(.opacity)
        }
    }

    // MARK: List

    /// Joint, each of you, then Cash; empty groups left out.
    private func groups(_ L: Ledger) -> [AcctGroup] {
        let cash = L.accounts.filter { $0.type == .cash }
        let rest = L.accounts.filter { $0.type != .cash }
        var out: [AcctGroup] = []
        for w in [Who.joint, .a, .b] {
            let list = rest.filter { $0.who == w }
            if !list.isEmpty { out.append(AcctGroup(id: w.rawValue, name: L.name(w), accounts: list)) }
        }
        if !cash.isEmpty { out.append(AcctGroup(id: "cash", name: "Cash", accounts: cash)) }
        return out
    }

    /// The board shows a flat list for a few accounts and the folding owner groups (with the
    /// search field) once there are many.
    private func isMany(_ L: Ledger, _ gs: [AcctGroup]) -> Bool {
        L.accounts.count > 5 && gs.count > 1
    }

    private func matches(_ a: Account, _ L: Ledger) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return true }
        let hay: [String] = [a.name, a.bank ?? "", a.last4 ?? "", a.type.label, L.name(a.who)]
        return hay.contains { $0.localizedCaseInsensitiveContains(q) }
    }

    /// ".card" with 8 × 18 padding. Few: rows only, a hairline above each (the first too, as
    /// on the board). Many: a ".grp" header per owner, then its rows while it's open.
    private func listCard(_ L: Ledger, _ gs: [AcctGroup], many: Bool) -> some View {
        let searching = many && !query.trimmingCharacters(in: .whitespaces).isEmpty
        let shown: [AcctGroup] = gs.compactMap { g in
            let list = searching ? g.accounts.filter { matches($0, L) } : g.accounts
            return list.isEmpty ? nil : AcctGroup(id: g.id, name: g.name, accounts: list)
        }
        return VStack(alignment: .leading, spacing: 0) {
            if many {
                ForEach(Array(shown.enumerated()), id: \.element.id) { gi, g in
                    let open = searching || !folded.contains(g.id)
                    let whole: AcctGroup = gs.first(where: { $0.id == g.id }) ?? g
                    groupHeader(g, L, first: gi == 0, open: open, whole: whole)
                    if open {
                        ForEach(g.accounts) { a in accountRow(a, L) }
                    }
                }
                if shown.isEmpty {
                    Text("No accounts match “\(query)”")
                        .font(.geist(14)).foregroundStyle(Tok.sub)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                }
            } else {
                ForEach(L.accounts) { a in accountRow(a, L) }
            }
        }
        .glassCard(vertical: 8, horizontal: 18)
    }

    /// ".grp": the 14pt chevron (stroke 2.6, turned down while open), the owner (15 semibold)
    /// with "3 accounts" under it, and the group's total (15 medium). `whole` is the group
    /// before a search narrowed it (its count and total stay the same).
    private func groupHeader(_ g: AcctGroup, _ L: Ledger, first: Bool, open: Bool, whole: AcctGroup) -> some View {
        let sum: Double = whole.accounts.map { L.balance($0) }.reduce(0, +)
        let n = whole.accounts.count
        let count = "\(n) account" + (n == 1 ? "" : "s")
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                if folded.contains(g.id) { _ = folded.remove(g.id) } else { _ = folded.insert(g.id) }
            }
        } label: {
            HStack(spacing: 12) {
                LineGlyph(name: "chevron.right", size: 14, weight: 2.6)
                    .foregroundStyle(Tok.text)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .animation(reduce ? Motion.fade : .easeOut(duration: 0.25), value: open)
                VStack(alignment: .leading, spacing: 3) {
                    Text(g.name).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(count).font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L.money.f(sum)).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(1).fixedSize()
            }
            .padding(.vertical, 7)
            .frame(minHeight: 50)
            .overlay(alignment: .top) { if !first { Hairline() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(isSearching)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(g.name), \(count), \(L.money.f(sum))")
        .accessibilityValue(open ? "Open" : "Folded")
        .accessibilityHint(open ? "Folds the group" : "Shows its accounts")
        .accessibilityAddTraits(.isButton)
    }

    /// While searching every group with a match stays open.
    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private func accountRow(_ a: Account, _ L: Ledger) -> some View {
        let bal = L.balance(a)
        let picked = router.isWide && selected == a.id
        return Button { tap(a) } label: {
            AcctRow(icon: acctIcon(a.type), title: a.name, sub: acctSub(a, L),
                    amount: L.money.num(bal), hot: bal < 0, selected: picked)
        }
        .buttonStyle(.press)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button { router.form = .account(a) } label: { Label("Edit account", systemImage: "pencil") }
            Button { router.open(.activity(account: a.id)) } label: { Label("Entries", systemImage: "list.bullet") }
        }
        .accessibilityHint(router.isWide
            ? (picked ? "Shows all accounts again; touch and hold to edit it" : "Shows its balance history, with Edit and its entries")
            : "Shows its entries, with Edit")
    }

    private func tap(_ a: Account) {
        if router.isWide {
            pick(selected == a.id ? nil : a.id)
        } else {
            router.open(.activity(account: a.id))
        }
    }

    private func pick(_ id: String?) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { selected = id }
    }

    /// "4 accounts · AED 48,210 · Cards show as money owed" (12pt, 4pt sides), and the way on
    /// to Net worth.
    private func footnote(_ L: Ledger, _ gs: [AcctGroup], many: Bool) -> some View {
        let n = L.accounts.count
        let head = "\(n) account\(n == 1 ? "" : "s")" + (many ? " in \(gs.count) groups" : "")
        return VStack(alignment: .leading, spacing: 0) {
            Text("\(head) · \(L.money.f(L.accountsTotal)) · Cards show as money owed")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
            Button { router.go(.savings, .worth) } label: {
                Text("The full picture is under Net worth").font(.geist(12, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 32).contentShape(Rectangle())
            }
            .buttonStyle(.press)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct AcctGroup: Identifiable {
    let id: String
    let name: String
    let accounts: [Account]
}

/// An account row (".lrow" with 6pt in on the left): the 36pt glass tile, the name (15) and its
/// line (12, soft), the balance (15 regular; owed in the warning colour). Picked: the mint wash,
/// 14pt corners and ring, 10pt in on both sides (".lrow[aria-pressed=true]").
private struct AcctRow: View {
    var icon: String
    var title: String
    var sub: String
    var amount: String
    var hot: Bool
    var selected: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        HStack(spacing: 12) {
            IconTile(icon: icon)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15))
                    .foregroundStyle(selected ? Color.dyn(0xFFFFFF, 0x16201B) : Tok.text).lineLimit(1)
                if !sub.isEmpty { Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(amount).font(.geist(15)).foregroundStyle(hot ? Tok.hot : Tok.text).lineLimit(1).fixedSize()
        }
        .padding(.vertical, 7)
        .padding(.leading, selected ? 10 : 6)
        .padding(.trailing, selected ? 10 : 0)
        .frame(minHeight: 50)
        .background {
            if selected {
                // Night: rgba(159,232,207,.13), inset 0 0 0 1px rgba(159,232,207,.35).
                // Paper: rgba(27,107,82,.1), inset 0 0 0 1.5px #1B6B52.
                let s = RoundedRectangle(cornerRadius: 14, style: .circular)
                s.fill(paper ? Color(hex: 0x1B6B52, opacity: 0.1) : Color(hex: 0x9FE8CF, opacity: 0.13))
                    .overlay(s.strokeBorder(paper ? Color(hex: 0x1B6B52) : Color(hex: 0x9FE8CF, opacity: 0.35), lineWidth: paper ? 1.5 : 1))
            }
        }
        .overlay(alignment: .top) { if !selected { Hairline() } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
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

/// The + in the corner of the total (".gg.rb", 44pt, the 18pt plus at stroke 2.6): a new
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
            AcctRoundLabel(icon: "plus")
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

private enum AcctRange: String, CaseIterable, Identifiable {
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
    @State private var range: AcctRange = .six

    var body: some View {
        let L = ledger
        let today: Date = DateKit.date(L.todayIso)
        let firstYm: String = DateKit.addMonths(DateKit.ym(today), -(range.months - 1))
        let start: Date = DateKit.date(firstYm + "-01")
        let hist: (base: Double, values: [Double]) = acctSeries(L, ids: Set(ids), from: start, to: today)
        let last: Double = hist.values.last ?? current
        let change: Double = last - hist.base
        let labels: [String] = acctMonthLabels(today: today, months: range.months)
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
                ForEach(AcctRange.allCases) { r in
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
private func acctMonthLabels(today: Date, months: Int) -> [String] {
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

private func acctPoints(_ values: [Double], size: CGSize) -> [CGPoint] {
    guard !values.isEmpty, size.width > 0 else { return [] }
    // About 30 points (the last day always included), so the curve reads as a trend.
    let step: Int = max(1, Int((Double(values.count) / 30).rounded(.up)))
    var picked: [Double] = stride(from: 0, to: values.count, by: step).map { values[$0] }
    if (values.count - 1) % step != 0, let last = values.last { picked.append(last) }
    let lo: Double = picked.min() ?? 0
    let hi: Double = picked.max() ?? 0
    let span: Double = hi - lo
    let n = picked.count
    let top: CGFloat = 16
    let usable: CGFloat = max(0, size.height - 34)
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
