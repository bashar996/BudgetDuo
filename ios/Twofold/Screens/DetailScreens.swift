import SwiftUI
import UIKit
import UniformTypeIdentifiers

// The More pages: Activity, Accounts, Reports, Us two and Settings (Settle up is in
// SettleScreens.swift, Net worth in NetWorthView.swift). Each is a `Page` with the More chips;
// on the open Duo the cards sit in two halves.

// MARK: - Accounts

/// Every account folded by owner (Joint, A, B, Cash) with totals, the balance history
/// (worked out from the entries, never stored) and, on the open Duo, the picked account
/// beside the list with its chart, actions and card plans.
@MainActor
struct AccountsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Open Duo: the account shown on the right (nil = the first one).
    @State private var selected: String?
    /// Owner groups folded shut.
    @State private var folded: Set<String> = []

    var body: some View {
        if let L = store.ledger() {
            Page(title: "Accounts", cap: "More", route: .accounts) {
                AcctAddMenu()
            } content: {
                if L.accounts.isEmpty {
                    emptyCard.rise(0)
                } else {
                    TwoUp {
                        totalCard(L).rise(0)
                        listCard(L).rise(1)
                        footnote(L)
                    } right: {
                        if router.isWide { rightColumn(L) }
                    }
                }
            }
        }
    }

    private var emptyCard: some View {
        EmptyState(icon: "🏦", title: "No accounts yet",
                   text: "Add your current account, cash, cards and savings. Balances follow from what you log.",
                   action: (label: "Add an account", run: { router.form = .account(nil) }))
            .glassCard()
    }

    /// All accounts together: the total, its history and Move money.
    private func totalCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            AcctHistory(ledger: L, ids: L.accounts.map(\.id), title: "Across all accounts", current: L.accountsTotal)
            if L.accounts.count > 1 {
                GlowButton("Move money between accounts", icon: "arrow.left.arrow.right", compact: true) {
                    router.add(store, L) { $0.type = .transfer }
                }
                .padding(.top, 14)
            }
        }
        .glassCard()
    }

    /// The picked account on the open Duo.
    @ViewBuilder
    private func rightColumn(_ L: Ledger) -> some View {
        let id: String? = selected ?? L.accounts.first?.id
        if let id, let a = L.accounts.first(where: { $0.id == id }) {
            AcctDetail(account: a, ledger: L, showEntries: true)
                .glassCard()
                .id(a.id)
                .rise(2)
        }
    }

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

    private func listCard(_ L: Ledger) -> some View {
        let gs = groups(L)
        let heads = gs.count > 1
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(gs.enumerated()), id: \.element.id) { gi, g in
                if heads { groupHeader(g, L, first: gi == 0) }
                if !heads || !folded.contains(g.id) {
                    ForEach(Array(g.accounts.enumerated()), id: \.element.id) { k, a in
                        accountRow(a, L, first: !heads && k == 0)
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func groupHeader(_ g: AcctGroup, _ L: Ledger, first: Bool) -> some View {
        let open = !folded.contains(g.id)
        let sum: Double = g.accounts.map { L.balance($0) }.reduce(0, +)
        let count = "\(g.accounts.count) account" + (g.accounts.count == 1 ? "" : "s")
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                if open { _ = folded.insert(g.id) } else { _ = folded.remove(g.id) }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.sub)
                    .rotationEffect(.degrees(open ? 90 : 0))
                Text(g.name).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text(count).font(.geist(12)).foregroundStyle(Tok.sub)
                Spacer(minLength: 8)
                Text(L.money.f(sum)).font(.geist(14, .medium)).foregroundStyle(sum < 0 ? Tok.hot : Tok.text).lineLimit(1).fixedSize()
            }
            .frame(minHeight: 48)
            .overlay(alignment: .top) { if !first { Hairline() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(g.name), \(count), \(L.money.f(sum))")
        .accessibilityValue(open ? "Open" : "Folded")
        .accessibilityHint(open ? "Folds the group" : "Shows its accounts")
        .accessibilityAddTraits(.isButton)
    }

    private func accountRow(_ a: Account, _ L: Ledger, first: Bool) -> some View {
        let bal = L.balance(a)
        let picked = router.isWide && (selected ?? L.accounts.first?.id) == a.id
        return Button { tap(a) } label: {
            ListRow(title: a.name, sub: acctSub(a, L), first: first, selected: picked) {
                IconTile(icon: acctIcon(a.type), tint: Tok.pastel(a.type.rawValue))
            } trailing: {
                AmountText(text: L.money.f(bal), color: bal < 0 ? Tok.hot : Tok.text)
            }
        }
        .buttonStyle(.press)
        .contextMenu {
            Button { router.form = .account(a) } label: { Label("Edit account", systemImage: "pencil") }
            Button { router.open(.activity(account: a.id)) } label: { Label("Entries", systemImage: "list.bullet") }
        }
        .accessibilityHint(router.isWide ? "Shows its balance history, with Edit and its entries" : "Shows its entries, with Edit")
    }

    private func tap(_ a: Account) {
        if router.isWide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { selected = a.id }
        } else {
            router.open(.activity(account: a.id))
        }
    }

    private func footnote(_ L: Ledger) -> some View {
        let n = L.accounts.count
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(n) account\(n == 1 ? "" : "s") · \(L.money.f(L.accountsTotal)) · Cards show as money owed")
            Text(router.isWide ? "Tap an account for its history; touch and hold to edit it." : "Tap an account for its entries and to edit it.")
            Button { router.go(.savings, .worth) } label: {
                Text("The full picture is under Net worth").font(.geist(12, .medium)).foregroundStyle(Tok.cap)
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press)
        }
        .font(.geist(12)).foregroundStyle(Tok.sub)
        .padding(.horizontal, 4)
    }
}

private struct AcctGroup: Identifiable {
    let id: String
    let name: String
    let accounts: [Account]
}

private func acctIcon(_ t: AccountType) -> String {
    switch t {
    case .current: return "🏦"
    case .cash: return "👛"
    case .card: return "💳"
    case .save: return "🫙"
    case .invest: return "📈"
    }
}

/// "Credit card · Emirates NBD · •• 0937 · Joint"
private func acctSub(_ a: Account, _ L: Ledger) -> String {
    let parts: [String?] = [a.type.label, a.bank, a.last4.map { "•• \($0)" }, L.name(a.who)]
    return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
}

/// The + at the top of Accounts: a new account, credit card or investment.
@MainActor
private struct AcctAddMenu: View {
    @Environment(Router.self) private var router
    var body: some View {
        Menu {
            Button { router.form = .account(nil) } label: { Label("Account", systemImage: "building.columns") }
            Button { router.form = .newCard } label: { Label("Credit card", systemImage: "creditcard") }
            Button { router.form = .newInvestment } label: { Label("Investment", systemImage: "chart.line.uptrend.xyaxis") }
        } label: {
            Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).foregroundStyle(Tok.text)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Tok.glassGradient).overlay(Circle().strokeBorder(Tok.stroke, lineWidth: 1)))
                .contentShape(Circle())
        }
        .accessibilityLabel("Add an account")
        .accessibilityHint("An account, a credit card or an investment")
    }
}

/// One account: its balance history, + Entry, Transfer out, Edit, Entries, Import statement
/// and, for a card, its installment plans. Accounts (open Duo) and Activity for one account.
@MainActor
private struct AcctDetail: View {
    var account: Account
    var ledger: Ledger
    var showEntries: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let a = account
        let L = ledger
        VStack(alignment: .leading, spacing: 0) {
            AcctHistory(ledger: L, ids: [a.id], title: a.type.label + " · " + a.name, current: L.balance(a))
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

/// The balance, how it moved over the range, the line chart and the 3M / 6M / 1Y chips.
private struct AcctHistory: View {
    var ledger: Ledger
    var ids: [String]
    var title: String
    var current: Double
    @State private var range: AcctRange = .six

    var body: some View {
        let L = ledger
        let today: Date = DateKit.date(L.todayIso)
        let start: Date = DateKit.cal.date(byAdding: .month, value: -range.months, to: today) ?? today
        let series: [Double] = acctSeries(L, ids: Set(ids), from: start, to: today)
        let first: Double = series.first ?? current
        let last: Double = series.last ?? current
        let labels: [String] = acctMonthLabels(today: today, months: range.months)
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.geist(15)).foregroundStyle(Tok.sub).lineLimit(2)
            BigAmount(currency: L.money.currency, value: L.money.num(current), size: 34, color: current < 0 ? Tok.hot : Tok.text)
                .padding(.top, 2)
            Text(changeText(last - first, since: DateKit.monthName(DateKit.ym(start)), money: L.money))
                .font(.geist(13)).foregroundStyle(last - first < 0 ? Tok.hot : Tok.cap).padding(.top, 2)
            AcctLineChart(values: series)
                .frame(height: 96)
                .padding(.top, 12)
                .accessibilityElement()
                .accessibilityLabel("Balance history, \(range.spoken)")
                .accessibilityValue("From \(L.money.f(first)) to \(L.money.f(last))")
            monthRow(labels)
            HStack(spacing: 8) {
                ForEach(AcctRange.allCases) { r in
                    Chip(r.rawValue, on: range == r, compact: true) { range = r }
                        .accessibilityLabel(r.spoken)
                }
            }
            .padding(.top, 12)
        }
    }

    private func monthRow(_ labels: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { k, l in
                Text(l).frame(maxWidth: .infinity, alignment: k == 0 ? .leading : (k == labels.count - 1 ? .trailing : .center))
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

/// The end-of-day balance of `ids` for every day from `from` to `to`: opening balances plus
/// every entry touching them up to that day.
private func acctSeries(_ L: Ledger, ids: Set<String>, from: Date, to: Date) -> [Double] {
    let fromIso = DateKit.iso(from)
    let toIso = DateKit.iso(to)
    var bal: Double = L.accounts.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.opening }
    var byDay: [String: Double] = [:]
    for t in L.tx {
        let d = acctEffect(t, ids)
        if d == 0 || t.date > toIso { continue }
        if t.date < fromIso { bal += d } else { byDay[t.date, default: 0] += d }
    }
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
    return out
}

/// "Oct Nov Dec" for 3M, six months for 6M, five spread over the year for 1Y.
private func acctMonthLabels(today: Date, months: Int) -> [String] {
    let ym = DateKit.ym(today)
    let all: [String] = (0..<months).reversed().map { DateKit.monthName(DateKit.addMonths(ym, -$0), short: true) }
    if all.count <= 6 { return all }
    return [0, 3, 6, 9, all.count - 1].map { all[$0] }
}

/// The balance line with a soft fill under it.
private struct AcctLineChart: View {
    var values: [Double]
    var body: some View {
        GeometryReader { g in
            let pts: [CGPoint] = acctPoints(values, size: g.size)
            ZStack {
                acctArea(pts, height: g.size.height)
                    .fill(LinearGradient(colors: [Tok.cap.opacity(0.32), Tok.cap.opacity(0)], startPoint: .top, endPoint: .bottom))
                acctLine(pts)
                    .stroke(Tok.cap, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

private func acctPoints(_ values: [Double], size: CGSize) -> [CGPoint] {
    guard !values.isEmpty, size.width > 0 else { return [] }
    // At most about 120 points; the last day always included.
    let step = max(1, values.count / 120)
    var picked: [Double] = stride(from: 0, to: values.count, by: step).map { values[$0] }
    if (values.count - 1) % step != 0, let last = values.last { picked.append(last) }
    let lo: Double = picked.min() ?? 0
    let hi: Double = picked.max() ?? 0
    let span: Double = hi - lo
    let n = picked.count
    var pts: [CGPoint] = []
    for k in 0..<n {
        let x: CGFloat = n > 1 ? size.width * CGFloat(k) / CGFloat(n - 1) : size.width / 2
        let r: Double = span > 0 ? (picked[k] - lo) / span : 0.5
        let y: CGFloat = 6 + (size.height - 12) * CGFloat(1 - r)
        pts.append(CGPoint(x: x, y: y))
    }
    return pts
}

private func acctLine(_ pts: [CGPoint]) -> Path {
    var p = Path()
    guard let first = pts.first else { return p }
    p.move(to: first)
    for q in pts.dropFirst() { p.addLine(to: q) }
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

// MARK: - Reports

/// Last 7 days, who spent, where it went, top places and the six-month trend, with the
/// report download and the month's entries as CSV. Half and half on the open Duo, with
/// Full view to spread the report across the width.
@MainActor
struct ReportsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var full = false

    var body: some View {
        if let L = store.ledger() {
            Page(title: "Reports", cap: "More", route: .reports) {
                if router.isWide && !L.tx.isEmpty { fullToggle }
            } content: {
                if L.tx.isEmpty {
                    emptyCard(L).rise(0)
                } else if router.isWide && full {
                    fullLayout(L)
                } else {
                    TwoUp {
                        weekCard(L).rise(0)
                        whoCard(L).rise(1)
                    } right: {
                        whereCard(L, twoCol: false).rise(2)
                        placesCard(L).rise(3)
                        trendCard(L).rise(4)
                    }
                }
            }
        }
    }

    private var fullToggle: some View {
        GlowButton(full ? "Half view" : "Full view",
                   icon: full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", compact: true) {
            withAnimation(Motion.pick(reduce)) { full.toggle() }
        }
        .accessibilityHint(full ? "Shows the report in two halves" : "Spreads the report across the whole screen")
    }

    private func emptyCard(_ L: Ledger) -> some View {
        EmptyState(icon: "📊", title: "Reports start after your first week",
                   text: "There isn’t enough spending yet to compare. Check back once a few entries are in.",
                   action: (label: "Log spending", run: { router.add(store, L) }))
            .glassCard()
    }

    /// Full view: the week and who spent side by side, where it went across the width.
    private func fullLayout(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            RepRatioRow(ratio: 1.55, spacing: 14) {
                weekCard(L)
                whoCard(L)
            }
            .rise(0)
            whereCard(L, twoCol: true).rise(1)
            HStack(alignment: .top, spacing: 14) {
                trendCard(L)
                placesCard(L)
            }
            .rise(2)
        }
    }

    private func weekCard(_ L: Ledger) -> some View {
        let wk = L.lastSevenDays
        let total: Double = wk.reduce(0) { $0 + $1.value }
        let maxV: Double = max(1, wk.map(\.value).max() ?? 1)
        let hi: Int? = wk.first(where: { $0.value == maxV && $0.value > 0 })?.id
        return VStack(alignment: .leading, spacing: 0) {
            Text("Last 7 days").font(.geist(16)).foregroundStyle(Tok.sub)
            BigAmount(currency: L.money.currency, value: L.money.num(total), size: 34).padding(.top, 2)
            Text("Everyday spending; bills and loan payments left out").font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(wk) { b in
                    RepBar(label: b.label, value: b.value, ratio: b.value / maxV, hi: b.id == hi, money: L.money)
                }
            }
            .frame(height: 150)
            .padding(.top, 14)
        }
        .glassCard()
    }

    private func whoCard(_ L: Ledger) -> some View {
        let order: [Who] = [.a, .b, .joint]
        let vals: [Double] = order.map { L.spent(by: $0) }
        let top: Double = max(1, vals.max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Who spent").font(.geist(16)).foregroundStyle(Tok.sub)
            Text(L.periodLabel).font(.geist(12)).foregroundStyle(Tok.sub).padding(.bottom, 4)
            ForEach(Array(order.enumerated()), id: \.offset) { k, w in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle().fill(Tok.person(w)).frame(width: 10, height: 10)
                        Text(L.name(w)).font(.geist(15)).foregroundStyle(Tok.text)
                    }
                    HStack(spacing: 10) {
                        GlowBar(ratio: vals[k] / top, height: 8)
                        Text(L.money.f(vals[k])).font(.geist(14)).foregroundStyle(Tok.sub2).lineLimit(1).fixedSize()
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(L.name(w)): \(L.money.f(vals[k]))")
            }
        }
        .glassCard()
    }

    private func whereCard(_ L: Ledger, twoCol: Bool) -> some View {
        let top: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(twoCol ? 8 : 5))
        let first: Double = max(1, top.first?.spent ?? 1)
        let total: Double = max(L.totalSpent, 1)
        let cols: [GridItem] = [GridItem(.flexible(), spacing: 28, alignment: .top), GridItem(.flexible(), alignment: .top)]
        return VStack(alignment: .leading, spacing: 0) {
            Text("Where it went").font(.geist(16)).foregroundStyle(Tok.sub)
            Text(L.periodLabel).font(.geist(12)).foregroundStyle(Tok.sub)
            if top.isEmpty {
                Text("No spending recorded this month yet.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 10)
            } else if twoCol {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 0) {
                    ForEach(top) { r in whereRow(r, first: first, total: total, L) }
                }
            } else {
                ForEach(top) { r in whereRow(r, first: first, total: total, L) }
            }
            downloads(L).padding(.top, 14)
        }
        .glassCard()
    }

    private func whereRow(_ r: BudgetRow, first: Double, total: Double, _ L: Ledger) -> some View {
        let pct = Int((r.spent / total * 100).rounded())
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(r.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                Spacer(minLength: 8)
                Text("\(pct)%").font(.geist(13)).foregroundStyle(Tok.sub)
                Text(L.money.f(r.spent)).font(.geist(15, .medium)).foregroundStyle(Tok.sub2).lineLimit(1).fixedSize()
            }
            GlowBar(ratio: r.spent / first, height: 5)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(r.name): \(L.money.f(r.spent)), \(pct)% of spending")
    }

    /// Download this month's report, and the month's entries as CSV.
    private func downloads(_ L: Ledger) -> some View {
        HStack(spacing: 8) {
            ShareLink(item: ReportFile(name: L.reportFileName, text: L.reportCSV),
                      preview: SharePreview("Twofold report · \(L.periodLabel)")) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle").font(.system(size: 14, weight: .semibold))
                    Text("Download report")
                }
            }
            .buttonStyle(GlowStyle(kind: .glass, compact: true))
            .accessibilityHint("Shares this month’s report as a spreadsheet file")
            ShareLink(item: ReportFile(name: "twofold-\(L.ym).csv", text: L.activityCSV(L.monthTx)),
                      preview: SharePreview("Twofold entries · \(L.periodLabel)")) {
                Text("CSV")
            }
            .buttonStyle(GlowStyle(kind: .glass, compact: true))
            .accessibilityLabel("Entries as CSV")
            .accessibilityHint("Shares this month’s entries as a spreadsheet file")
        }
    }

    private func placesCard(_ L: Ledger) -> some View {
        let places = repTopPlaces(L)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Top places").font(.geist(16)).foregroundStyle(Tok.sub).padding(.bottom, 4)
            ForEach(Array(places.enumerated()), id: \.offset) { k, p in
                ListRow(title: p.name, sub: "\(p.count) time\(p.count == 1 ? "" : "s") this month", first: k == 0) {
                    InitialTile(name: p.name)
                } trailing: {
                    AmountText(text: L.money.f(p.total))
                }
            }
            if places.isEmpty {
                Text("Places show here once you log some everyday spending.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 6)
            }
        }
        .glassCard()
    }

    private func trendCard(_ L: Ledger) -> some View {
        let months: [RepMonth] = repSixMonths(L)
        let top: Double = max(1, months.map(\.value).max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Six-month trend").font(.geist(16)).foregroundStyle(Tok.sub)
            Text(repTrendText(months)).font(.geist(13)).foregroundStyle(Tok.sub2).padding(.top, 2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(months) { m in
                    RepBar(label: m.label, value: m.value, ratio: m.value / top, hi: m.current, money: L.money, showValue: false)
                }
            }
            .frame(height: 110)
            .padding(.top, 14)
        }
        .glassCard()
    }
}

/// This budget month's report as a CSV file for the share sheet (Save to Files, Mail, …).
struct ReportFile: Transferable {
    var name: String
    var text: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { (file: ReportFile) in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(file.name)
            try file.text.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}

/// One bar (a day or a month): grows from the bottom; the highlighted one is lit with the accent.
private struct RepBar: View {
    var label: String
    var value: Double
    var ratio: Double
    var hi: Bool
    var money: Money
    var showValue = true

    var body: some View {
        VStack(spacing: 6) {
            if showValue {
                Text(hi ? money.num(value) : " ").font(.geist(11, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(1).fixedSize().opacity(hi ? 1 : 0)
            }
            GeometryReader { g in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(hi ? AnyShapeStyle(Tok.accentGradient) : AnyShapeStyle(Tok.stroke))
                        .frame(height: max(6, g.size.height * CGFloat(min(1, max(0, ratio)))))
                }
            }
            Text(label).font(.geist(11)).foregroundStyle(hi ? Tok.text : Tok.sub)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(money.f(value))")
    }
}

private struct RepPlace {
    let name: String
    let total: Double
    let count: Int
}

/// The three places with the most everyday spending this budget month.
private func repTopPlaces(_ L: Ledger) -> [RepPlace] {
    var totals: [String: RepPlace] = [:]
    for t in L.monthExpenses where Ledger.isEveryday(t) {
        let name = t.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { continue }
        let key = name.lowercased()
        let cur = totals[key] ?? RepPlace(name: name, total: 0, count: 0)
        totals[key] = RepPlace(name: cur.name, total: cur.total + t.amt, count: cur.count + 1)
    }
    return Array(totals.values.sorted { $0.total > $1.total }.prefix(3))
}

private struct RepMonth: Identifiable {
    let id: String
    let label: String
    let value: Double
    let current: Bool
}

/// Spending in each of the last six budget months, this one last.
private func repSixMonths(_ L: Ledger) -> [RepMonth] {
    (0..<6).reversed().map { (k: Int) -> RepMonth in
        let p = L.period.shifted(-k)
        let v: Double = L.tx.filter { $0.type == .expense && p.contains($0.date) }.reduce(0) { $0 + $1.amt }
        return RepMonth(id: p.key, label: DateKit.monthName(p.key, short: true), value: v, current: k == 0)
    }
}

/// Last month against the four before it.
private func repTrendText(_ months: [RepMonth]) -> String {
    guard months.count == 6 else { return "" }
    let last = months[4].value
    let before: [Double] = months[0..<4].map(\.value).filter { $0 > 0 }
    guard last > 0, !before.isEmpty else { return "A trend shows once there are a few months of spending in." }
    let avg: Double = before.reduce(0, +) / Double(before.count)
    let pct = Int(((last - avg) / avg * 100).rounded())
    if abs(pct) < 1 { return "Last month was about the same as the months before it." }
    return pct < 0 ? "Down \(-pct)%: last month was lower than the months before it."
                   : "Up \(pct)%: last month was higher than the months before it."
}

/// Two views side by side, the first `ratio` times as wide as the second (Reports, Full view).
private struct RepRatioRow: Layout {
    var ratio: CGFloat = 1.55
    var spacing: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w: CGFloat = proposal.width ?? 600
        let ws = widths(w, subviews.count)
        var h: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            h = max(h, s.sizeThatFits(ProposedViewSize(width: ws[i], height: nil)).height)
        }
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ws = widths(bounds.width, subviews.count)
        var x = bounds.minX
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: ws[i], height: nil))
            x += ws[i] + spacing
        }
    }

    private func widths(_ total: CGFloat, _ n: Int) -> [CGFloat] {
        guard n >= 2 else { return Array(repeating: total, count: max(n, 0)) }
        let avail = max(0, total - spacing)
        let a = avail * ratio / (ratio + 1)
        return [a, avail - a] + Array(repeating: CGFloat(0), count: n - 2)
    }
}

// MARK: - Us two

/// How you share money (joint pot, 50/50, by income or a custom split), settle up with its
/// latest history, who paid for shared things, pay and payday, pocket money, the money-date
/// checklist and the invite code.
@MainActor
struct UsTwoView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @State private var copied = false

    private static let splitOptions: [String] = ["One joint pot"] + Household.splitRules

    var body: some View {
        if let L = store.ledger() {
            let s = L.settleUp
            Page(title: "Us two", cap: "More", route: .us) {
                if !store.partnerJoined { joiningCard(L).rise(0) }
                TwoUp {
                    splitCard(s, L).rise(1)
                    if s.split { settleCard(s, L).rise(2) }
                    if s.split || !L.settleHistory.isEmpty { historyCard(L).rise(3) }
                    if s.split { whoPaidCard(s, L).rise(4) }
                } right: {
                    incomeCard(L).rise(2)
                    pocketCard(L).rise(3)
                    moneyDateCard(L).rise(4)
                    if store.partnerJoined { inviteCard.rise(5) }
                }
            }
        }
    }

    // MARK: Split

    private func splitChoice(_ h: Household) -> String {
        if (h.splitMode ?? "One joint pot") == "One joint pot" { return "One joint pot" }
        return h.splitRule ?? "50/50"
    }

    private func pick(_ choice: String, _ h: Household) {
        if choice == "One joint pot" {
            store.updateHousehold(["splitMode": "One joint pot"])
        } else if choice == "Custom" {
            store.updateHousehold(["splitMode": "Split shared costs", "splitRule": "Custom", "splitPct": h.splitPct ?? 50])
        } else {
            store.updateHousehold(["splitMode": "Split shared costs", "splitRule": choice])
        }
    }

    private func setPct(_ v: Int) {
        let x = max(0, min(100, v))
        store.updateHousehold(["splitMode": "Split shared costs", "splitRule": "Custom", "splitPct": Double(x)])
    }

    /// A's share of shared costs (0…1), as `Ledger.settleUp` works it out.
    private func shareA(_ s: SettleUp, _ h: Household) -> Double {
        switch h.splitRule ?? "50/50" {
        case "By income":
            let total = s.incomeA + s.incomeB
            return s.incomeA / (total != 0 ? total : 1)
        case "Custom":
            return min(100, max(0, h.splitPct ?? 50)) / 100
        default:
            return 0.5
        }
    }

    private var syncText: String {
        if store.offline { return "Offline · changes sync when you’re back" }
        return store.syncing ? "Syncing…" : "Synced"
    }

    private func coins(_ L: Ledger) -> some View {
        ZStack(alignment: .topLeading) {
            coin(L.household.nameA, Tok.personA)
            coin(L.household.nameB, Tok.personB)
                .overlay(Circle().strokeBorder(Tok.bg, lineWidth: 2))
                .offset(x: 14, y: 14)
        }
        .frame(width: 46, height: 46, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func coin(_ name: String, _ color: Color) -> some View {
        Text(String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased())
            .font(.geist(13, .semibold)).foregroundStyle(Tok.onLit)
            .frame(width: 32, height: 32)
            .background(Circle().fill(color))
    }

    private func splitCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let choice = splitChoice(h)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                coins(L)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(h.nameA) and \(h.nameB)").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    Text(syncText).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            Cap("How you split shared spending").padding(.top, 16)
            FlowRow(spacing: 8) {
                ForEach(Self.splitOptions, id: \.self) { o in
                    Chip(o, on: choice == o, compact: true) { pick(o, h) }
                }
            }
            .padding(.top, 8)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Split rule")
            if s.split {
                if choice == "Custom" { customRow(h, L) }
                sharesBlock(s, L)
            } else {
                Text("One joint pot. Everything you both add lands in the same budget, so there is nothing to settle.")
                    .font(.geist(15)).foregroundStyle(Tok.sub2).padding(.top, 14)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard()
    }

    /// Custom: A's share in steps of 5%.
    private func customRow(_ h: Household, _ L: Ledger) -> some View {
        let pct = Int(min(100, max(0, h.splitPct ?? 50)).rounded())
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(L.name(.a)) pays \(pct)%").font(.geist(15)).foregroundStyle(Tok.text)
                Text("\(L.name(.b)) pays \(100 - pct)%").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MoStepper(value: "\(pct)%", less: "Less for \(L.name(.a))", more: "More for \(L.name(.a))",
                      canLess: pct > 0, canMore: pct < 100,
                      onLess: { setPct(pct - 5) }, onMore: { setPct(pct + 5) })
        }
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(L.name(.a))’s share of shared costs")
        .accessibilityValue("\(pct)%. \(L.name(.b)) \(100 - pct)%")
        .accessibilityAdjustableAction { dir in
            if dir == .increment { setPct(pct + 5) } else if dir == .decrement { setPct(pct - 5) }
        }
    }

    private func sharesBlock(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let rA = shareA(s, h)
        let personal: Double = (s.paid[.a] ?? 0) + (s.paid[.b] ?? 0)
        let a = Int((rA * 100).rounded())
        let note: String
        switch h.splitRule ?? "50/50" {
        case "By income": note = L.income > 0 ? "Based on take-home pay, \(a)% and \(100 - a)%." : "Set your pay below to split by income."
        case "Custom": note = "You set \(a)% and \(100 - a)%."
        default: note = "Shared spending split down the middle."
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(h.nameA) \(L.money.f(personal * rA))")
                Spacer(minLength: 8)
                Text("\(h.nameB) \(L.money.f(personal * (1 - rA)))")
            }
            .font(.geist(15, .medium)).foregroundStyle(Tok.text)
            Text(note + " \(L.money.f(personal)) shared from personal cards in \(L.monthName).")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: Settle up

    private func settleCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let done: Bool = router.settleUndo.map { $0.ym == L.ym } ?? false
        let amount: String = L.money.f(abs(s.owe).rounded())
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Cap("Settle up · split \(s.rule)")
                Spacer(minLength: 8)
                Button { router.open(.settle) } label: {
                    Text("Full view").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHint("Opens Settle up with every settle-up so far")
            }
            Text(done ? "Settled for \(L.monthName)" : s.line).font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(s.sub).font(.geist(14)).foregroundStyle(Tok.sub2).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
            if !s.square || done {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled · tap to undo", done: done, kind: .primary,
                           full: true, pulse: !done && !store.offline,
                           onConfirm: { if !store.offline { router.settle(s, ym: L.ym, store) } },
                           onUndo: { undoLatest() })
                    .disabled(store.offline && !done)
                    .opacity(store.offline && !done ? 0.45 : 1)
                    .padding(.top, 12)
                Text(store.offline ? "Settle up waits for a connection, so you both see the same total before any money moves."
                                   : "Hold once the money has moved between you. Shared spending after this still counts.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard()
    }

    private func undoLatest() {
        guard let r = router.settleUndo else { return }
        store.undoSettle(r)
        router.settleUndo = nil
    }

    /// The latest settle-ups; all of them (with Undo) on Settle up.
    private func historyCard(_ L: Ledger) -> some View {
        let log = Array(L.settleHistory.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Settled before", action: (label: "See all", run: { router.open(.settle) }))
            ForEach(Array(log.enumerated()), id: \.element.id) { k, r in
                SettleLogRow(record: r, ledger: L, first: k == 0)
            }
            if log.isEmpty {
                Text("Nothing settled yet. Each settle-up shows here with who marked it.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("You both see this list, and each entry says who marked it.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
        }
        .glassCard(padding: 18)
    }

    /// Who paid for shared things this month (pocket money left out).
    private func whoPaidCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let order: [Who] = [.a, .b, .joint]
        let segments: [(value: Double, color: Color)] = order.map { (value: s.paid[$0] ?? 0, color: Tok.person($0)) }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Who paid for shared things")
            SplitBar(segments: segments, height: 12).padding(.top, 12).padding(.bottom, 6)
            ForEach(Array(order.enumerated()), id: \.offset) { k, w in
                ListRow(title: L.name(w) + (w == .joint ? " account" : ""), first: k == 0) {
                    Circle().fill(Tok.person(w)).frame(width: 12, height: 12)
                } trailing: {
                    AmountText(text: L.money.f(s.paid[w] ?? 0), color: Tok.sub2)
                }
            }
            Text("Pocket money is left out.").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
        }
        .glassCard(padding: 18)
    }

    // MARK: Pay, pocket money, money date

    /// "Paid on day 25 · 60% of income", or a prompt when no pay is set.
    private func payNote(_ inc: Income?, _ L: Ledger) -> String {
        guard let inc, inc.amt > 0 else { return "Tap to set monthly pay" }
        let share: Double = inc.amt / max(L.income, 1) * 100
        let pct = Int(share.rounded())
        return "Paid on day \(inc.day) · \(pct)% of income"
    }

    private func incomeCard(_ L: Ledger) -> some View {
        let people: [Who] = [.a, .b]
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Income coming in").padding(.bottom, 4)
            ForEach(Array(people.enumerated()), id: \.offset) { k, w in
                let inc: Income? = L.household.incomes.first(where: { $0.who == w })
                Button { router.form = .pay(w) } label: {
                    ListRow(title: L.name(w), sub: payNote(inc, L), first: k == 0) {
                        IconTile(icon: "💼")
                    } trailing: {
                        AmountText(text: L.money.f(inc?.amt ?? 0), color: Tok.cap)
                    }
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits \(L.name(w))’s pay and payday")
            }
        }
        .glassCard(padding: 18)
    }

    private func pocketCard(_ L: Ledger) -> some View {
        let ids: [String] = ["allowA", "allowB"]
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pocket money").padding(.bottom, 4)
            ForEach(ids, id: \.self) { id in
                if let r = L.rows.first(where: { $0.id == id }) {
                    Button { router.form = .budget(id) } label: { pocketRow(r, name: id == "allowA" ? L.household.nameA : L.household.nameB, L) }
                        .buttonStyle(.press)
                        .accessibilityHint("Edits the pocket money limit")
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func pocketRow(_ r: BudgetRow, name: String, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                Text(name).font(.geist(15)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                Text(r.left < 0 ? "\(L.money.f(-r.left)) over" : "\(L.money.f(r.left)) left")
                    .font(.geist(17, .medium)).foregroundStyle(r.left < 0 ? Tok.hot : Tok.text)
            }
            GlowBar(ratio: r.ratio, hot: r.left < 0 || r.ratio > 0.9).padding(.top, 8)
            Text("\(L.money.f(r.spent)) of \(L.money.f(r.avail)) spent").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func moneyDateCard(_ L: Ledger) -> some View {
        let checks = Catalog.moneyDateChecks
        let done = checks.indices.filter { L.household.checks["\(L.ym):\($0)"] ?? false }.count
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Money date")
            Text("\(done) of \(checks.count) done this month").font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 4).padding(.bottom, 6)
            ForEach(Array(checks.enumerated()), id: \.offset) { k, t in
                checkRow(key: "\(L.ym):\(k)", text: t, on: L.household.checks["\(L.ym):\(k)"] ?? false, first: k == 0)
            }
        }
        .glassCard(padding: 18)
    }

    private func checkRow(key: String, text: String, on: Bool, first: Bool) -> some View {
        Button { store.toggleCheck(key) } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(on ? AnyShapeStyle(Tok.litGradient) : AnyShapeStyle(Color.clear))
                    RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(on ? Color.clear : Tok.stroke, lineWidth: 1.5)
                    if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.onLit) }
                }
                .frame(width: 24, height: 24)
                Text(text).font(.geist(15)).foregroundStyle(on ? Tok.sub : Tok.text).strikethrough(on)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 50)
            .overlay(alignment: .top) { if !first { Hairline() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Invite

    private var inviteText: String { "Join our budget on Twofold with this code: \(store.householdId)" }

    private func copyCode() {
        UIPasteboard.general.string = store.householdId
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            copied = false
        }
    }

    private var copyButton: some View {
        GlowButton(copied ? "Copied" : "Copy", icon: copied ? "checkmark" : "doc.on.doc", compact: true) { copyCode() }
            .accessibilityLabel(copied ? "Invite code copied" : "Copy the invite code")
    }

    private var shareButton: some View {
        ShareLink(item: inviteText) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold))
                Text("Share")
            }
        }
        .buttonStyle(GlowStyle(kind: .glass, compact: true))
        .accessibilityLabel("Share the invite")
    }

    private var inviteCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Invite code")
            Text(store.householdId).font(.system(size: 26, weight: .semibold, design: .monospaced)).tracking(2)
                .foregroundStyle(Tok.text).textSelection(.enabled).padding(.top, 10)
                .lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 8) {
                copyButton
                shareButton
            }
            .padding(.top, 14)
            Text("You’re both in. Everything syncs between your phones.").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
        }
        .glassCard()
    }

    /// Partner not joined yet: the code to share and the Start here steps.
    private func joiningCard(_ L: Ledger) -> some View {
        let partner = store.me == .b ? L.household.nameA : L.household.nameB
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        return TwoUp {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Waiting for \(partner)")
                Text("Invite code \(store.householdId)").font(.geist(20, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                    .textSelection(.enabled)
                Text("Until \(partner) joins, what you add is yours alone. Shared budgets and settle-up start once you’re both in.")
                    .font(.geist(14)).foregroundStyle(Tok.sub2).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                ShareLink(item: inviteText) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold))
                        Text("Share the invite")
                    }
                }
                .buttonStyle(GlowStyle(kind: .primary, full: true))
                .padding(.top, 14)
                copyButton.padding(.top, 8)
            }
            .glassCard()
        } right: {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Getting set up · \(done) of \(steps.count)").padding(.bottom, 4)
                ForEach(Array(steps.enumerated()), id: \.offset) { k, st in
                    ListRow(title: st.title, sub: st.done ? "Done" : nil, first: k == 0, leading: {
                        Image(systemName: st.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18)).foregroundStyle(st.done ? Tok.cap : Tok.sub)
                    })
                }
            }
            .glassCard(padding: 18)
        }
    }
}

// MARK: - Activity

/// Every entry of a budget month: search, who chips, category / account / amount filters,
/// grouped by day, Import (opens Import a statement) and CSV export. Opened for one account
/// (Accounts), it starts filtered to it with the account's card on top.
@MainActor
struct ActivityView: View {
    var account: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @State private var query = ""
    @State private var who: Who?
    @State private var acct: String?
    @State private var cat: String?
    @State private var amount: ActAmount = .all
    /// The budget month shown (its key, "yyyy-MM"; see `Period`).
    @State private var month = DateKit.ym(Date())
    @State private var seeded = false

    init(account: String? = nil) {
        self.account = account
    }

    var body: some View {
        if let L = store.ledger() {
            let shown = Period(key: month, start: L.cycleStart)
            let list = filtered(L, shown)
            let days = actDays(list)
            Page(title: "Activity", cap: "More", route: .activity(account: account)) {
                if L.tx.isEmpty {
                    accountCard(L)
                    emptyCard(L).rise(0)
                } else if router.isWide {
                    wide(L, shown, list, days)
                } else {
                    controls(L, shown, list).rise(0)
                    accountCard(L)
                    ForEach(Array(days.enumerated()), id: \.element.id) { k, d in
                        dayCard(d, L).rise(k + 1)
                    }
                    footer(list)
                }
            }
            .onAppear {
                if !seeded { acct = account; month = L.ym; seeded = true }
            }
        }
    }

    /// Open Duo: the controls and the first days on the left, the rest on the right.
    private func wide(_ L: Ledger, _ p: Period, _ list: [Tx], _ days: [ActDay]) -> some View {
        let cut = actSplit(days, lead: account == nil ? 6 : 14)
        let left: [ActDay] = Array(days.prefix(cut))
        let right: [ActDay] = Array(days.dropFirst(cut))
        return HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                controls(L, p, list).rise(0)
                accountCard(L)
                ForEach(Array(left.enumerated()), id: \.element.id) { k, d in dayCard(d, L).rise(k + 1) }
                if right.isEmpty { footer(list) }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(right.enumerated()), id: \.element.id) { k, d in dayCard(d, L).rise(k + 2) }
                if !right.isEmpty { footer(list) }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private func emptyCard(_ L: Ledger) -> some View {
        VStack(spacing: 0) {
            EmptyState(icon: "🧾", title: "No entries yet",
                       text: "Log what you spend, or import a bank statement to fill the month in one go.",
                       action: (label: "Import a statement", run: { router.open(.importStatement) }))
            GlowButton("Log spending", icon: "plus", compact: true) { router.add(store, L) }
        }
        .glassCard()
    }

    @ViewBuilder
    private func accountCard(_ L: Ledger) -> some View {
        if let id = account, let a = L.accounts.first(where: { $0.id == id }) {
            AcctDetail(account: a, ledger: L, showEntries: false).glassCard()
        }
    }

    // MARK: Controls

    private func controls(_ L: Ledger, _ p: Period, _ list: [Tx]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            monthRow(L, p)
            SearchField(text: $query, prompt: "Search places, notes, amounts")
            whoChips(L)
            countRow(L, p, list)
            filterRow(L)
        }
    }

    private func monthRow(_ L: Ledger, _ p: Period) -> some View {
        let atLatest = month >= L.ym
        return HStack(spacing: 8) {
            RoundButton(icon: "chevron.left", label: "Previous month", size: 44) { month = Period.shift(month, -1) }
            VStack(spacing: 0) {
                Text(DateKit.monthLabel(month)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                if p.start > 1 {
                    Text(p.rangeLabel).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            RoundButton(icon: "chevron.right", label: "Next month", size: 44) { month = Period.shift(month, 1) }
                .disabled(atLatest).opacity(atLatest ? 0.35 : 1)
        }
    }

    private func whoChips(_ L: Ledger) -> some View {
        FlowRow(spacing: 8) {
            Chip("Everyone", on: who == nil, compact: true) { who = nil }
            ForEach(Who.allCases) { w in
                Chip(L.name(w), on: who == w, compact: true) { who = w }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Who")
    }

    private func countRow(_ L: Ledger, _ p: Period, _ list: [Tx]) -> some View {
        let n = list.count
        let whoPart: String = who.map { " · " + L.name($0) } ?? ""
        let text = "\(n) entr\(n == 1 ? "y" : "ies") in \(DateKit.monthName(month))" + whoPart
        return HStack(spacing: 8) {
            Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity, alignment: .leading)
            GlowButton("Import", icon: "square.and.arrow.down", compact: true) { router.open(.importStatement) }
                .accessibilityLabel("Import statement")
                .accessibilityHint("Adds entries from a bank statement: CSV, Excel or PDF")
            ShareLink(item: ReportFile(name: "twofold-\(month).csv", text: L.activityCSV(list)),
                      preview: SharePreview("Twofold entries · \(p.label())")) {
                Text("CSV")
            }
            .buttonStyle(GlowStyle(kind: .glass, compact: true))
            .accessibilityLabel("Export CSV")
            .accessibilityHint("Shares the entries shown as a spreadsheet file")
        }
    }

    /// Filters: category, account, amount (each a menu; lit when set).
    private func filterRow(_ L: Ledger) -> some View {
        FlowRow(spacing: 8) {
            Text("Filters:").font(.geist(12)).foregroundStyle(Tok.sub).frame(minHeight: 38)
            categoryMenu(L)
            accountMenu(L)
            amountMenu(L)
            if cat != nil || acct != nil || amount != .all {
                Button("Clear") { cat = nil; acct = nil; amount = .all }
                    .font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                    .frame(minWidth: 44, minHeight: 38)
                    .buttonStyle(.press)
                    .accessibilityLabel("Clear filters")
            }
        }
    }

    private func categoryMenu(_ L: Ledger) -> some View {
        let name: String? = cat.map { L.categoryName($0) }
        return Menu {
            Button { cat = nil } label: { actMenuItem("All categories", on: cat == nil) }
            ForEach(L.rows) { r in
                Button { cat = r.id } label: { actMenuItem(r.name, on: cat == r.id) }
            }
        } label: {
            ActMenuLabel(text: name ?? "Category", on: cat != nil)
        }
        .accessibilityLabel("Category filter")
        .accessibilityValue(name ?? "All categories")
    }

    private func accountMenu(_ L: Ledger) -> some View {
        let name: String? = acct.map { L.accountName($0) }
        let accts = L.accounts.filter { $0.type != .invest }
        return Menu {
            Button { acct = nil } label: { actMenuItem("All accounts", on: acct == nil) }
            ForEach(accts) { a in
                Button { acct = a.id } label: { actMenuItem(a.name, on: acct == a.id) }
            }
        } label: {
            ActMenuLabel(text: name ?? "Account", on: acct != nil)
        }
        .accessibilityLabel("Account filter")
        .accessibilityValue(name ?? "All accounts")
    }

    private func amountMenu(_ L: Ledger) -> some View {
        Menu {
            ForEach(ActAmount.allCases) { m in
                Button { amount = m } label: { actMenuItem(m.title(L.money), on: amount == m) }
            }
        } label: {
            ActMenuLabel(text: amount == .all ? "Amount" : amount.title(L.money), on: amount != .all)
        }
        .accessibilityLabel("Amount filter")
        .accessibilityValue(amount.title(L.money))
    }

    // MARK: Days

    private func dayCard(_ d: ActDay, _ L: Ledger) -> some View {
        let net: Double = d.entries.reduce(0.0) { $0 + ($1.type == .income ? $1.amt : $1.type == .expense ? -$1.amt : 0) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Cap(dayTitle(d.id, L))
                Spacer(minLength: 8)
                Text((net > 0 ? "+" : "") + L.money.f(net)).font(.geist(12, .medium)).foregroundStyle(net > 0 ? Tok.cap : Tok.sub)
            }
            .padding(.vertical, 4)
            ForEach(Array(d.entries.enumerated()), id: \.element.id) { k, t in
                EntryButton(tx: t, ledger: L, first: k == 0)
            }
        }
        .glassCard(padding: 16)
    }

    private func dayTitle(_ iso: String, _ L: Ledger) -> String {
        if iso == L.todayIso { return "Today" }
        if iso == Period.addDays(L.todayIso, -1) { return "Yesterday" }
        return DateKit.dayLabel(iso)
    }

    @ViewBuilder
    private func footer(_ list: [Tx]) -> some View {
        if list.isEmpty {
            EmptyState(icon: "magnifyingglass", title: "Nothing matches",
                       text: "Try another month, or clear the search and filters.",
                       action: (label: "Clear search and filters", run: { clearAll() }))
                .glassCard()
        } else {
            Text("Tap an entry to edit it; touch and hold to delete it.").font(.geist(12)).foregroundStyle(Tok.sub)
                .padding(.horizontal, 4)
        }
    }

    private func clearAll() {
        query = ""
        who = nil
        cat = nil
        acct = nil
        amount = .all
    }

    /// The budget month's entries after the search and filters, newest first (as the Mac's `filtered`).
    private func filtered(_ L: Ledger, _ p: Period) -> [Tx] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return L.tx.filter { (t: Tx) -> Bool in
            if !p.contains(t.date) { return false }
            if let who, t.who != who { return false }
            if let cat, t.cat != cat { return false }
            if let acct, t.acct != acct && t.to != acct { return false }
            if !amount.fits(t.amt) { return false }
            if q.isEmpty { return true }
            let note: String = t.note ?? ""
            let text: String = [t.name, note, L.categoryName(t.cat), L.money.num(t.amt), fmtAmount(t.amt)].joined(separator: " ")
            return text.lowercased().contains(q)
        }
    }

    /// "1250" or "1250.5": so "1250" and "1,250" both find an amount.
    private func fmtAmount(_ x: Double) -> String {
        x == x.rounded() ? String(Int(x)) : String(x)
    }
}

private struct ActDay: Identifiable {
    /// "yyyy-MM-dd"
    let id: String
    let entries: [Tx]
}

/// Entries by day, newest day first (entries keep their order).
private func actDays(_ list: [Tx]) -> [ActDay] {
    var order: [String] = []
    var by: [String: [Tx]] = [:]
    for t in list {
        if by[t.date] == nil { order.append(t.date) }
        by[t.date, default: []].append(t)
    }
    return order.sorted(by: >).map { ActDay(id: $0, entries: by[$0] ?? []) }
}

/// Where the open Duo's left column stops: about half the rows (the controls count as `lead`),
/// in reading order, like the boards' two columns.
private func actSplit(_ days: [ActDay], lead: Int) -> Int {
    let weights: [Int] = days.map { $0.entries.count + 2 }
    let total = weights.reduce(lead, +)
    var acc = lead
    for (i, w) in weights.enumerated() {
        if acc * 2 >= total { return i }
        acc += w
    }
    return days.count
}

private enum ActAmount: CaseIterable, Identifiable {
    case all, small, mid, big
    var id: Self { self }

    func title(_ m: Money) -> String {
        switch self {
        case .all: return "Any amount"
        case .small: return "Under \(m.f(100))"
        case .mid: return "\(m.f(100)) to \(m.f(1000))"
        case .big: return "Over \(m.f(1000))"
        }
    }

    func fits(_ x: Double) -> Bool {
        switch self {
        case .all: return true
        case .small: return x < 100
        case .mid: return x >= 100 && x <= 1000
        case .big: return x > 1000
        }
    }
}

@ViewBuilder
private func actMenuItem(_ text: String, on: Bool) -> some View {
    if on {
        Label(text, systemImage: "checkmark")
    } else {
        Text(text)
    }
}

/// A filter menu's chip: glass, lit when the filter is set.
private struct ActMenuLabel: View {
    var text: String
    var on: Bool
    var body: some View {
        HStack(spacing: 6) {
            Text(text).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
        }
        .font(.geist(13, .medium))
        .padding(.horizontal, 14)
        .frame(minHeight: 38)
        .foregroundStyle(on ? Tok.onLit : Tok.sub2)
        .background {
            if on {
                Capsule().fill(Tok.litGradient).shadow(color: Tok.glow.opacity(0.3), radius: 10)
            } else {
                Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
            }
        }
        .contentShape(Capsule())
    }
}

// MARK: - Settings

/// Names, currency, budget style, rollover, month start day, cash cushion and the split
/// (shared by both of you); the look and accent (this phone only, and only here); coach tips,
/// the invite code, first-time setup, sign out and leave.
@MainActor
struct SettingsView: View {
    /// False when shown as a sheet (the `.settings` form): no sibling chips, and links close it first.
    var showBack = true
    @Environment(HouseholdStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var nameA = ""
    @State private var nameB = ""
    @State private var currency = "AED"
    @State private var loaded = false
    @State private var editingNames = false
    @State private var showSetup = false
    @State private var confirmLeave = false

    var body: some View {
        Page(title: "Settings", cap: "More", route: showBack ? Route.settings : nil) {
            TwoUp {
                if let L = store.ledger() { householdCard(L).rise(0) }
            } right: {
                lookCard.rise(1)
                if let L = store.ledger() { moreCard(L).rise(2) }
            }
            accountCard.rise(3)
            Text("Look is just on this phone. Everything else is shared by both of you, and shows the same on iPad and on Tandem for desktop.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .confirmationDialog("Leave this budget on this phone?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { Task { await session.leaveHousehold(uid: store.uid) } }
        } message: {
            Text("Nothing is deleted. You can join again with the invite code.")
        }
        .onAppear { loadNames() }
    }

    private func loadNames() {
        guard !loaded, let h = store.household else { return }
        nameA = h.nameA; nameB = h.nameB; currency = h.currency; loaded = true
    }

    private var namesValid: Bool {
        !nameA.trimmingCharacters(in: .whitespaces).isEmpty && !nameB.trimmingCharacters(in: .whitespaces).isEmpty
    }

    // MARK: Household (shared)

    private func householdCard(_ L: Ledger) -> some View {
        let h = L.household
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Household · shared by both of you").padding(.bottom, 4)
            namesRows(h)
            styleRow(h)
            SwitchRow(title: "Roll over what’s left",
                      sub: (h.rollover ?? false) ? "Unspent budget moves to next month" : "Each month starts fresh",
                      isOn: Binding(get: { h.rollover ?? false }, set: { store.updateHousehold(["rollover": $0]) }))
            cycleRow(Period.clamp(h.cycleStart))
            cushionRow(h)
            Button { goUsTwo() } label: {
                ListRow(title: "Default split", sub: "Set in Us two", trailing: {
                    HStack(spacing: 6) {
                        Text(splitLabel(h)).font(.geist(14)).foregroundStyle(Tok.sub2)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                    }
                })
            }
            .buttonStyle(.press)
            .accessibilityHint("Opens Us two")
        }
        .glassCard(padding: 18)
    }

    @ViewBuilder
    private func namesRows(_ h: Household) -> some View {
        Button { toggleNames(h) } label: {
            ListRow(title: "Names", sub: "\(h.nameA) and \(h.nameB)", first: true, trailing: {
                Text(editingNames ? "Close" : "Edit").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
            })
        }
        .buttonStyle(.press)
        .accessibilityHint(editingNames ? "Closes without saving" : "Edits your names and the currency")
        Button { if !editingNames { toggleNames(h) } } label: {
            ListRow(title: "Currency", trailing: {
                Text(h.currency).font(.geist(15, .medium)).foregroundStyle(Tok.text)
            })
        }
        .buttonStyle(.press)
        if editingNames { namesEditor }
    }

    private func toggleNames(_ h: Household) {
        if !editingNames { nameA = h.nameA; nameB = h.nameB; currency = h.currency; loaded = true }
        withAnimation(Motion.pick(reduce, Motion.quick)) { editingNames.toggle() }
    }

    private var namesEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            GlassField(placeholder: "Partner who started the budget", text: $nameA)
                .accessibilityLabel("Partner who started the budget")
            GlassField(placeholder: "Partner who joined", text: $nameB)
                .accessibilityLabel("Partner who joined")
            Cap("Currency").padding(.top, 6)
            FlowRow(spacing: 6) {
                ForEach(Catalog.currencies, id: \.self) { c in
                    Chip(c, on: currency == c, compact: true) { currency = c }
                }
            }
            GlowButton("Save names and currency", kind: .primary, full: true) {
                store.updateSettings(nameA: nameA.trimmingCharacters(in: .whitespaces),
                                     nameB: nameB.trimmingCharacters(in: .whitespaces), currency: currency)
                withAnimation(Motion.pick(reduce, Motion.quick)) { editingNames = false }
            }
            .disabled(!namesValid)
            .padding(.top, 6)
        }
        .padding(.vertical, 10)
    }

    private func styleRow(_ h: Household) -> some View {
        let style = h.budgetStyle ?? "Zero-based"
        let note: String = style == "Zero-based" ? "Every bit of income gets a job: Budget shows what’s left to assign."
            : style == "50/30/20" ? "Budget checks needs, wants and savings against 50%, 30% and 20% of income."
            : "Just limits per category: Budget shows what’s unbudgeted."
        return VStack(alignment: .leading, spacing: 8) {
            Text("Budget style").font(.geist(15)).foregroundStyle(Tok.text)
            FlowRow(spacing: 6) {
                ForEach(Household.budgetStyles, id: \.self) { v in
                    Chip(v, on: style == v, compact: true) { store.updateHousehold(["budgetStyle": v]) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Budget style")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }

    /// Month starts on the 1st…28th, with the budget month it gives today (shared through
    /// the household document as the integer `cycleStart`, 1–28).
    private func cycleRow(_ cycle: Int) -> some View {
        let current = Period(containing: DateKit.iso(Date()), start: cycle)
        let hint: String = "This budget month: " + current.rangeLabel
        return ListRow(title: "Month starts on the", sub: hint, trailing: {
            MoStepper(value: setOrdinal(cycle), less: "Earlier day", more: "Later day",
                      canLess: cycle > 1, canMore: cycle < 28,
                      onLess: { setCycle(cycle - 1) }, onMore: { setCycle(cycle + 1) })
        })
        .accessibilityLabel("Budget month starts on the")
        .accessibilityValue("\(setOrdinal(cycle)). \(hint)")
        .accessibilityAdjustableAction { dir in
            if dir == .increment { setCycle(cycle + 1) } else if dir == .decrement { setCycle(cycle - 1) }
        }
    }

    private func setCycle(_ day: Int) {
        let d = max(1, min(28, day))
        guard d != Period.clamp(store.household?.cycleStart) else { return }
        store.updateHousehold(["cycleStart": d])
    }

    private func cushionRow(_ h: Household) -> some View {
        let cushion = h.cushion ?? 5000
        let money = Money(currency: h.currency)
        return ListRow(title: "Cash cushion", sub: "Plan ahead warns below this", trailing: {
            MoStepper(value: money.num(cushion), less: "Less", more: "More",
                      canLess: cushion > 0, canMore: true,
                      onLess: { store.updateHousehold(["cushion": max(0, cushion - 500)]) },
                      onMore: { store.updateHousehold(["cushion": cushion + 500]) })
        })
        .accessibilityLabel("Cash cushion")
        .accessibilityValue(money.f(cushion))
        .accessibilityAdjustableAction { dir in
            if dir == .increment { store.updateHousehold(["cushion": cushion + 500]) }
            else if dir == .decrement { store.updateHousehold(["cushion": max(0, cushion - 500)]) }
        }
    }

    private func splitLabel(_ h: Household) -> String {
        if (h.splitMode ?? "One joint pot") == "One joint pot" { return "Joint pot" }
        let rule = h.splitRule ?? "50/50"
        if rule == "Custom" {
            let a = Int(min(100, max(0, h.splitPct ?? 50)).rounded())
            return "\(a)/\(100 - a)"
        }
        return rule
    }

    // MARK: Look (this phone)

    private var lookCard: some View {
        let look = Look.shared
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Look · just on this phone")
            FlowRow(spacing: 8) {
                ForEach(LookMode.allCases) { m in
                    Chip(m.title, on: look.mode == m, compact: true) {
                        withAnimation(Motion.fade) { look.setMode(m) }
                    }
                }
            }
            .padding(.top, 10)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Look")
            Text(look.mode.note).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Hairline().padding(.top, 12)
            HStack(spacing: 8) {
                Text("Accent").font(.geist(15)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                HStack(spacing: 0) {
                    ForEach(Accent.allCases) { a in swatch(a, on: look.accent == a) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Accent colour")
            }
            .padding(.top, 4)
        }
        .glassCard(padding: 18)
    }

    /// A circle filled with the accent's two stops; a ring when it's the one picked.
    private func swatch(_ a: Accent, on: Bool) -> some View {
        Button { withAnimation(Motion.fade) { Look.shared.setAccent(a) } } label: {
            Circle()
                .fill(LinearGradient(colors: [Color(hex: a.night.0), Color(hex: a.night.1)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 28, height: 28)
                .padding(4)
                .overlay(Circle().strokeBorder(on ? Tok.text : Color.clear, lineWidth: 2))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(a.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Tips, invite, setup

    private func moreCard(_ L: Ledger) -> some View {
        let h = L.household
        let tips = h.coachTips ?? true
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        return VStack(alignment: .leading, spacing: 0) {
            SwitchRow(title: "Coach tips", sub: tips ? "Short tips on Today" : "Coach tips hidden",
                      isOn: Binding(get: { tips }, set: { store.updateHousehold(["coachTips": $0]) }), first: true)
            inviteRow
            Button { withAnimation(Motion.pick(reduce, Motion.quick)) { showSetup.toggle() } } label: {
                ListRow(title: "Run first-time setup again", sub: "Start here steps · \(done) of \(steps.count) done", trailing: {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                        .rotationEffect(.degrees(showSetup ? 90 : 0))
                })
            }
            .buttonStyle(.press)
            .accessibilityValue(showSetup ? "Open" : "Closed")
            if showSetup { setupSteps(L) }
        }
        .glassCard(padding: 18)
    }

    private var inviteText: String { "Join our budget on Twofold with this code: \(store.householdId)" }

    private var inviteRow: some View {
        let note = store.partnerJoined ? "You’re both in" : "Your partner joins with this code"
        return HStack(spacing: 8) {
            Button { goUsTwo() } label: {
                ListRow(title: "Invite code", sub: "\(store.householdId) · \(note)", trailing: {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                })
            }
            .buttonStyle(.press)
            .accessibilityHint("Opens Us two, with Copy")
            ShareLink(item: inviteText) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)).foregroundStyle(Tok.text)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Tok.glassGradient).overlay(Circle().strokeBorder(Tok.stroke, lineWidth: 1)))
                    .contentShape(Circle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("Share the invite code")
        }
    }

    private func setupSteps(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(L.setupSteps.enumerated()), id: \.offset) { k, st in
                Button { runStep(k, L) } label: {
                    ListRow(title: st.title, sub: st.done ? "Done" : nil) {
                        Image(systemName: st.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18)).foregroundStyle(st.done ? Tok.cap : Tok.sub)
                    } trailing: {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Tok.sub)
                    }
                }
                .buttonStyle(.press)
            }
        }
        .padding(.leading, 10)
    }

    /// Opens what each Start here step needs.
    private func runStep(_ k: Int, _ L: Ledger) {
        switch k {
        case 0: router.form = .account(nil)
        case 1: router.form = .pay(store.me)
        case 2:
            if !showBack { dismiss() }
            router.go(.budget)
        default:
            if !showBack { dismiss() }
            router.add(store, L)
        }
    }

    /// Us two holds the split and the invite code with Copy.
    private func goUsTwo() {
        if showBack {
            router.swap(.us)
        } else {
            dismiss()
            router.go(.more, .us)
        }
    }

    // MARK: Sign out

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlowButton("Sign out", icon: "rectangle.portrait.and.arrow.right", full: true) { session.signOut() }
            GlowButton("Leave this budget", kind: .danger, full: true) { confirmLeave = true }
                .accessibilityHint("Asks first. Nothing is deleted.")
        }
        .glassCard(padding: 18)
    }
}

/// “1st”, “2nd”, “3rd”, “4th” … “28th”.
private func setOrdinal(_ n: Int) -> String {
    let tens = (n / 10) % 10
    let suffix: String
    if tens == 1 {
        suffix = "th"
    } else {
        switch n % 10 {
        case 1: suffix = "st"
        case 2: suffix = "nd"
        case 3: suffix = "rd"
        default: suffix = "th"
        }
    }
    return "\(n)\(suffix)"
}

/// Round − and + with the value between (Settings steppers, Us two's custom split).
private struct MoStepper: View {
    var value: String
    var less: String
    var more: String
    var canLess = true
    var canMore = true
    var onLess: () -> Void
    var onMore: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            RoundButton(icon: "minus", label: less, size: 44, action: onLess)
                .disabled(!canLess).opacity(canLess ? 1 : 0.35)
            Text(value).font(.geist(15, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                .lineLimit(1).fixedSize().frame(minWidth: 44)
                .contentTransition(.numericText())
                .accessibilityHidden(true)
            RoundButton(icon: "plus", label: more, size: 44, action: onMore)
                .disabled(!canMore).opacity(canMore ? 1 : 0.35)
        }
    }
}
