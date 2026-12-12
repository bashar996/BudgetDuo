import SwiftUI
import UIKit
import UniformTypeIdentifiers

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
