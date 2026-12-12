import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Activity

/// Every entry of a budget month (Duo5MoreActivity / Fold5MoreActivity / Up5MoreActivity).
/// Open Duo: the boards' two flowing columns: search, the who chips, the count line (with
/// Import), then a card per day. Folded: the search card with Import, one list card, and the
/// count line under it. The count line is a sentence whose words work: the month opens the
/// month menu (previous / next / any month), "category", "account", "amount" (and "person"
/// folded) open their filters, and "Export CSV" shares the entries shown. Tap an entry to
/// edit it; touch and hold for Edit and Delete (with Undo). Opened for one account
/// (Accounts), it starts filtered to it with the account's card above the days.
@MainActor
struct ActivityView: View {
    var account: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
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

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let shown = Period(key: month, start: L.cycleStart)
            let total = L.tx.filter { shown.contains($0.date) }.count
            let list = filtered(L, shown)
            Page(title: "Activity", cap: "More", route: .activity(account: account), spacing: wide ? 14 : 12) {
                if L.tx.isEmpty {
                    ColumnFlow {
                        accountCard(L)
                        emptyCard.rise(0)
                    }
                } else if wide {
                    wideLayout(L, shown, list, total)
                } else {
                    foldedLayout(L, shown, list, total)
                }
            }
            .onAppear {
                if !seeded { acct = account; month = L.ym; seeded = true }
            }
        }
    }

    // MARK: Open Duo (Duo5MoreActivity)

    /// `.cols`: search, who chips, the count line and the day cards flow down the first
    /// column and on into the second, 14pt apart.
    private func wideLayout(_ L: Ledger, _ p: Period, _ list: [Tx], _ total: Int) -> some View {
        let days = actDays(list)
        return ColumnFlow {
            SearchField(text: $query, prompt: "Search places, notes, amounts")
                .accessibilityLabel("Search entries")
                .rise(0)
            whoChips(L).rise(0)
            countRow(L, p, list, total).rise(0)
            accountCard(L)
            ForEach(Array(days.enumerated()), id: \.element.id) { k, d in
                dayCard(d, L).rise(min(k + 1, 6))
            }
            if list.isEmpty { noMatchCard.rise(1) }
        }
    }

    /// The who chips (".chip": 38pt, 14pt medium, 14pt sides, 8pt apart).
    private func whoChips(_ L: Ledger) -> some View {
        FlowRow(spacing: 8) {
            Chip("All", on: who == nil, height: 38, fontSize: 14, hPad: 14) { who = nil }
            ForEach(Who.allCases) { w in
                Chip(L.name(w), on: who == w, height: 38, fontSize: 14, hPad: 14) { who = w }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Who")
    }

    /// "7 of 64 entries in December · Filters: category, account, amount" (12pt, soft) and
    /// the Import pill (".gg": 40pt, 14pt, 16pt sides), 10pt apart, 4pt in at the sides.
    private func countRow(_ L: Ledger, _ p: Period, _ list: [Tx], _ total: Int) -> some View {
        HStack(alignment: .center, spacing: 10) {
            sentence(L, p, list, total, folded: false)
                .frame(maxWidth: .infinity, alignment: .leading)
            importButton(height: 40, fontSize: 14, hPad: 16)
        }
        .padding(.horizontal, 4)
    }

    /// A day (".card" 12 × 18): the day as a caption (4pt above and below), then its entries.
    private func dayCard(_ d: ActDay, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(dayTitle(d.id, L))
                .frame(height: 12, alignment: .leading)
                .padding(.vertical, 4)
            ForEach(Array(d.entries.enumerated()), id: \.element.id) { k, t in
                ActEntryRow(tx: t, ledger: L, first: k == 0, folded: false)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    // MARK: Folded (Fold5MoreActivity / Up5MoreActivity)

    private func foldedLayout(_ L: Ledger, _ p: Period, _ list: [Tx], _ total: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            searchCard.rise(0)
            accountCard(L)
            if list.isEmpty {
                noMatchCard.rise(1)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { k, t in
                        ActEntryRow(tx: t, ledger: L, first: k == 0, folded: true)
                    }
                }
                .glassCard(vertical: 6, horizontal: 18)
                .rise(1)
            }
            sentence(L, p, list, total, folded: true)
                .padding(.horizontal, 6)
        }
    }

    /// The folded search (".card" 12 × 16): ⌕, "Search entries" (14pt), and Import (".gg"
    /// 34pt, 13pt, 12pt sides), 10pt apart.
    private var searchCard: some View {
        HStack(spacing: 10) {
            Text("⌕").font(.system(size: 16)).foregroundStyle(Tok.sub).accessibilityHidden(true)
            TextField("", text: $query, prompt: Text("Search entries").foregroundStyle(Tok.sub))
                .font(.geist(14)).foregroundStyle(Tok.text)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel("Search entries")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Tok.sub)
                        .frame(width: 30, height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
            importButton(height: 34, fontSize: 13, hPad: 12)
        }
        .glassCard(vertical: 12, horizontal: 16)
    }

    // MARK: Shared parts

    private func importButton(height: CGFloat, fontSize: CGFloat, hPad: CGFloat) -> some View {
        Button("Import") { router.open(.importStatement) }
            .buttonStyle(FlowPillStyle(height: height, fontSize: fontSize, hPad: hPad))
            .accessibilityLabel("Import statement")
            .accessibilityHint("Adds entries from a bank statement: CSV, Excel or PDF")
    }

    @ViewBuilder
    private func accountCard(_ L: Ledger) -> some View {
        if let id = account, let a = L.accounts.first(where: { $0.id == id }) {
            AcctDetail(account: a, ledger: L, showEntries: false).glassCard()
        }
    }

    /// Duo5StatesEmpty's "No entries yet" (".card" 18: 26pt emoji, 17pt title 8 below, 14pt
    /// text 6 below, the 44pt pill 12 below).
    private var emptyCard: some View {
        FlowNoteCard(icon: "🧾", title: "No entries yet",
                     text: "Log what you spend, or import a bank statement to fill the month in one go.",
                     button: "Import a statement") { router.open(.importStatement) }
    }

    private var noMatchCard: some View {
        FlowNoteCard(icon: "🔎", title: "Nothing matches",
                     text: "Try another month, or clear the search and filters.",
                     button: "Clear search and filters") { clearAll() }
    }

    // MARK: The count sentence

    /// The count line as words that wrap like the board's text; the month, the filter names
    /// and Export CSV are menus and links inside it.
    private func sentence(_ L: Ledger, _ p: Period, _ list: [Tx], _ total: Int, folded: Bool) -> some View {
        let n = list.count
        let noun = total == 1 ? "entry" : "entries"
        let lead: String = n == total ? "\(total) \(noun) in" : "\(n) of \(total) \(noun) in"
        let anyFilter = cat != nil || acct != nil || amount != .all || (folded && who != nil)
        return ActWords(hSpacing: 3.2, vSpacing: 1) {
            ForEach(Array(words(lead).enumerated()), id: \.offset) { _, w in plain(w) }
            monthMenu(L, p)
            if !folded, let w = who {
                plain("·")
                plain(L.name(w))
            }
            plain("·")
            if folded {
                plain("filter")
                plain("by")
                personMenu(L, trail: ",")
                categoryMenu(L, trail: ",")
                accountMenu(L, trail: "")
                plain("or")
                amountMenu(L, trail: "")
            } else {
                plain("Filters:")
                categoryMenu(L, trail: ",")
                accountMenu(L, trail: ",")
                amountMenu(L, trail: "")
            }
            if anyFilter {
                plain("·")
                Button { withAnimation(Motion.fade) { clearFilters() } } label: { link("Clear", on: true) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear filters")
            }
            plain("·")
            ShareLink(item: ReportFile(name: "twofold-\(month).csv", text: L.activityCSV(list)),
                      preview: SharePreview("Twofold entries · \(p.label())")) {
                link("Export CSV", on: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Export CSV")
            .accessibilityHint("Shares the entries shown as a spreadsheet file")
        }
        .accessibilityElement(children: .contain)
    }

    private func words(_ s: String) -> [String] {
        s.split(separator: " ").map(String.init)
    }

    private func plain(_ s: String) -> some View {
        Text(s).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize()
    }

    /// A word you can tap: the soft text with a dotted underline; a filter that's set shows
    /// its value in the caption colour.
    private func link(_ s: String, on: Bool) -> some View {
        let color: Color = on ? Tok.cap : Tok.sub
        return Text(s).font(.geist(12, on ? .medium : .regular))
            .foregroundStyle(color)
            .underline(true, pattern: .dot, color: color.opacity(0.6))
            .fixedSize()
            .contentShape(Rectangle().inset(by: -8))
    }

    /// The month word: previous and next month, or any of the last two years.
    private func monthMenu(_ L: Ledger, _ p: Period) -> some View {
        let atLatest = month >= L.ym
        let sameYear = month.prefix(4) == L.ym.prefix(4)
        let name = sameYear ? DateKit.monthName(month) : DateKit.monthLabel(month)
        let label = p.start > 1 ? name + " (" + p.rangeLabel + ")" : name
        let recent: [String] = (0..<24).map { Period.shift(L.ym, -$0) }
        return Menu {
            Button { month = Period.shift(month, -1) } label: { Label("Previous month", systemImage: "chevron.left") }
            if !atLatest {
                Button { month = Period.shift(month, 1) } label: { Label("Next month", systemImage: "chevron.right") }
            }
            Divider()
            ForEach(recent, id: \.self) { m in
                Button { month = m } label: { actMenuItem(DateKit.monthLabel(m), on: m == month) }
            }
        } label: {
            link(label, on: false)
        }
        .accessibilityLabel("Month")
        .accessibilityValue(DateKit.monthLabel(month))
        .accessibilityHint("Shows another month")
    }

    private func personMenu(_ L: Ledger, trail: String) -> some View {
        let name: String? = who.map { L.name($0) }
        return Menu {
            Button { who = nil } label: { actMenuItem("Everyone", on: who == nil) }
            ForEach(Who.allCases) { w in
                Button { who = w } label: { actMenuItem(L.name(w), on: who == w) }
            }
        } label: {
            link((name ?? "person") + trail, on: name != nil)
        }
        .accessibilityLabel("Person filter")
        .accessibilityValue(name ?? "Everyone")
    }

    private func categoryMenu(_ L: Ledger, trail: String) -> some View {
        let name: String? = cat.map { L.categoryName($0) }
        return Menu {
            Button { cat = nil } label: { actMenuItem("All categories", on: cat == nil) }
            ForEach(L.rows) { r in
                Button { cat = r.id } label: { actMenuItem(r.name, on: cat == r.id) }
            }
        } label: {
            link((name ?? "category") + trail, on: name != nil)
        }
        .accessibilityLabel("Category filter")
        .accessibilityValue(name ?? "All categories")
    }

    private func accountMenu(_ L: Ledger, trail: String) -> some View {
        let name: String? = acct.map { L.accountName($0) }
        let accts = L.accounts.filter { $0.type != .invest }
        return Menu {
            Button { acct = nil } label: { actMenuItem("All accounts", on: acct == nil) }
            ForEach(accts) { a in
                Button { acct = a.id } label: { actMenuItem(a.name, on: acct == a.id) }
            }
        } label: {
            link((name ?? "account") + trail, on: name != nil)
        }
        .accessibilityLabel("Account filter")
        .accessibilityValue(name ?? "All accounts")
    }

    private func amountMenu(_ L: Ledger, trail: String) -> some View {
        let set = amount != .all
        return Menu {
            ForEach(ActAmount.allCases) { m in
                Button { amount = m } label: { actMenuItem(m.title(L.money), on: amount == m) }
            }
        } label: {
            link((set ? amount.title(L.money) : "amount") + trail, on: set)
        }
        .accessibilityLabel("Amount filter")
        .accessibilityValue(amount.title(L.money))
    }

    // MARK: Data

    private func dayTitle(_ iso: String, _ L: Ledger) -> String {
        if iso == L.todayIso { return "Today" }
        if iso == Period.addDays(L.todayIso, -1) { return "Yesterday" }
        return DateKit.dayLabel(iso)
    }

    /// Clears the filters named in the count line (folded, that includes the person).
    private func clearFilters() {
        cat = nil
        acct = nil
        amount = .all
        if !wide { who = nil }
    }

    private func clearAll() {
        query = ""
        who = nil
        cat = nil
        acct = nil
        amount = .all
    }

    /// The budget month's entries after the search and filters, newest day first (as the
    /// Mac's `filtered`); entries of one day keep their order.
    private func filtered(_ L: Ledger, _ p: Period) -> [Tx] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = L.tx.filter { (t: Tx) -> Bool in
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
        let indexed: [(offset: Int, element: Tx)] = Array(list.enumerated())
        let sorted = indexed.sorted { a, b in
            a.element.date != b.element.date ? a.element.date > b.element.date : a.offset < b.offset
        }
        return sorted.map { $0.element }
    }

    /// "1250" or "1250.5": so "1250" and "1,250" both find an amount.
    private func fmtAmount(_ x: Double) -> String {
        x == x.rounded() ? String(Int(x)) : String(x)
    }
}

// MARK: - Rows

/// One entry (".lrow"). Open: the glass tile, the name, "category · who" and a signed figure
/// ("−64", money in "+18,500" in the caption colour). Folded: no tile, "who · day time" and
/// the amount with its currency ("AED 48"). An entry not yet synced adds "☁️ waiting to sync"
/// (Duo5StatesOffline). Tap to edit; touch and hold for Edit and Delete.
@MainActor
private struct ActEntryRow: View {
    var tx: Tx
    var ledger: Ledger
    var first: Bool
    var folded: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        Button { router.edit(tx) } label: {
            if folded {
                ListRow(title: tx.name, sub: sub, first: first, trailing: { amountText })
            } else {
                ListRow(title: tx.name, sub: sub, first: first) {
                    IconTile(icon: icon)
                } trailing: {
                    amountText
                }
            }
        }
        .buttonStyle(.press)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button { router.edit(tx) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { router.delete(tx, store) } label: { Label("Delete", systemImage: "trash") }
        }
        .accessibilityHint("Opens the entry to edit. Touch and hold to delete it.")
    }

    private var icon: String {
        tx.type == .transfer ? Catalog.emoji("transfer") : tx.type == .income ? Catalog.emoji("income") : Catalog.emoji(tx.cat)
    }

    private var amountText: some View {
        Text(amount).font(.geist(15)).foregroundStyle(tx.type == .income ? Tok.cap : Tok.text)
            .lineLimit(1).fixedSize()
    }

    private var amount: String {
        let m = ledger.money
        if folded {
            return (tx.type == .income ? "+" : "") + m.f(tx.amt)
        }
        switch tx.type {
        case .income: return "+" + m.num(tx.amt)
        case .expense: return "−" + m.num(tx.amt)
        case .transfer: return m.num(tx.amt)
        }
    }

    private var sub: String {
        var base: String
        if tx.type == .transfer {
            base = ledger.accountName(tx.acct) + " → " + ledger.accountName(tx.to)
            if folded { base += " · " + day }
        } else if folded {
            base = ledger.name(tx.who) + " · " + day
        } else {
            base = ledger.categoryName(tx.cat) + " · " + ledger.name(tx.who)
        }
        if store.pendingTx.contains(tx.id) { base += " · ☁️ waiting to sync" }
        return base
    }

    /// "Today 12:40", "Yesterday", "Sat 21 Nov".
    private var day: String {
        let word: String
        if tx.date == ledger.todayIso {
            word = "Today"
        } else if tx.date == Period.addDays(ledger.todayIso, -1) {
            word = "Yesterday"
        } else {
            word = DateKit.dayLabel(tx.date)
        }
        guard let c = tx.createdAt, DateKit.iso(c) == tx.date else { return word }
        return word + " " + ActEntryRow.time.string(from: c)
    }

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "H:mm"
        return f
    }()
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

/// Words laid out left to right and wrapped like text: `hSpacing` is the space between
/// words, `vSpacing` the extra room between lines.
private struct ActWords: Layout {
    var hSpacing: CGFloat = 3.2
    var vSpacing: CGFloat = 1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > maxW { x = 0; y += rowH + vSpacing; rowH = 0 }
            x += sz.width + hSpacing
            rowH = max(rowH, sz.height)
            widest = max(widest, x - hSpacing)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX, x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + vSpacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + hSpacing
            rowH = max(rowH, sz.height)
        }
    }
}
