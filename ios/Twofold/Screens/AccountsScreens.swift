import SwiftUI
import UIKit
import UniformTypeIdentifiers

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
struct AcctDetail: View {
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
