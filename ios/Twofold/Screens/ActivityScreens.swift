import SwiftUI
import UIKit
import Observation
import UniformTypeIdentifiers

// MARK: - Activity

/// Every entry of a budget month, as the list-and-details page (Duo5SplitActivity, Fold5Split,
/// Up5Split). The list: the month's summary card, the search, then a glass card per entry under
/// each day ("Today −AED 371"), and + Add an entry. The details: for the summary, the month
/// (spent, came in, how many), who to show (All, each of you, Joint), the filters (category,
/// account, amount and the month, each a menu on its chip), the biggest entries, Import a
/// statement and Export CSV; for an entry, what it was, who, the account, the category, whether
/// it's shared, the same place before, then Edit, Make it Joint ("Paid together, nothing owed":
/// a Joint entry is left out of settling up) and Delete. An entry card can also be
/// touched and held for Edit and Delete (with Undo). Opened for one account (Accounts), it starts
/// filtered to that account. Open Duo: list left, details right (the month until you pick;
/// picking the open entry again goes back to the month). Folded and upright: the list alone;
/// picking an entry (or the month's summary card) opens its details as their own page
/// (`Route.activityItem`, `ItemPage`, with the account and month the list showed), so there's one
/// Back to the list: the rail's when folded, beside the title upright. The list and the pages it
/// opens share one search and set of filters (`ActFilters`), so the month page's filters still
/// filter the list; deleting the entry on its page goes back.
@MainActor
struct ActivityView: View {
    var account: String?
    /// `Route.activityItem`: this entry on its own page (folded and upright); nil with
    /// `itemRoute` set: the month's summary on its own page.
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The search, who, account, category, amount and month, shared with the item pages this
    /// list opens (and, on an item page, with the list it came from).
    @State private var f: ActFilters
    /// The entry whose details show (nil: the month).
    @State private var sel: String?
    /// The route this view was opened on when it's an item's page (nil: the list).
    private let itemRoute: Route?

    /// `month` set: the item's page (`Route.activityItem`), showing `item` (nil: the month's
    /// summary) for that account filter and budget month. Otherwise the list.
    init(account: String? = nil, month: String? = nil, item: String? = nil) {
        self.account = account
        self.item = item
        let route: Route? = month.map { Route.activityItem(account: account, month: $0, tx: item) }
        self.itemRoute = route
        _sel = State(initialValue: item)
        let shared: ActFilters? = route.flatMap { ActHandoff.filters[$0] }
        _f = State(initialValue: shared ?? ActFilters(acct: account, month: month ?? DateKit.ym(Date()), seeded: month != nil))
    }

    private var wide: Bool { router.isWide && !halfPane }
    /// Folded and upright, opened on an item: its own page.
    private var onItemPage: Bool { itemRoute != nil && !wide }

    // The filters, read and set through the shared `ActFilters`.
    private var query: String { get { f.query } nonmutating set { f.query = newValue } }
    private var who: Who? { get { f.who } nonmutating set { f.who = newValue } }
    private var acct: String? { get { f.acct } nonmutating set { f.acct = newValue } }
    private var cat: String? { get { f.cat } nonmutating set { f.cat = newValue } }
    private var amount: ActAmount { get { f.amount } nonmutating set { f.amount = newValue } }
    /// The budget month shown (its key, "yyyy-MM"; see `Period`).
    private var month: String { get { f.month } nonmutating set { f.month = newValue } }

    var body: some View {
        if let L = store.ledger() {
            let p = Period(key: month, start: L.cycleStart)
            let inMonth: [Tx] = L.tx.filter { p.contains($0.date) && (acct == nil || $0.acct == acct || $0.to == acct) }
            let picked: Tx? = sel.flatMap { id in L.tx.first { $0.id == id } }
            Group {
                if onItemPage {
                    ItemPage(cap: backCap, title: itemTitle(picked), spacing: 12) {
                        if item == nil {
                            overviewDetail(L, p, inMonth)
                        } else if let t = picked {
                            entryDetail(t, L)
                        }
                    }
                } else {
                    SplitPage(title: "Activity", cap: "More", route: .activity(account: account),
                              note: headNote(L, p, inMonth.count), spacing: 0) {
                        listPane(L, p, inMonth, filtered(L, p), picked)
                    } detail: {
                        // Folded and upright the details are their own page.
                        if wide { detailPane(L, p, inMonth, picked) }
                    }
                }
            }
            .onAppear {
                if !f.seeded { acct = account; month = L.ym; f.seeded = true }
                // Shown again (Back from a page above) after its entry was deleted: go back too.
                if !itemExists(L), let r = itemRoute, router.path.last == r { router.back() }
            }
            .onChange(of: itemExists(L)) { _, exists in
                // Deleted here or on the other phone: back to where it was opened from.
                if !exists, let r = itemRoute, router.path.last == r { router.back() }
            }
        }
    }

    /// The item page's caption: the page Back returns to ("Activity", or "Spending calendar"
    /// when an entry was opened from the day above that calendar).
    private var backCap: String {
        guard let r = itemRoute else { return "Activity" }
        return router.titleUnder(r, or: "Activity")
    }

    /// The item page's title: the entry's name, or "Overview" for the month.
    private func itemTitle(_ picked: Tx?) -> String {
        if item == nil { return "Overview" }
        return picked?.name ?? "Deleted entry"
    }

    /// The entry this page was opened on still exists (always true for the list and the month).
    private func itemExists(_ L: Ledger) -> Bool {
        guard itemRoute != nil, let item else { return true }
        return L.tx.contains { $0.id == item }
    }

    /// "86 entries in December"
    private func headNote(_ L: Ledger, _ p: Period, _ n: Int) -> String {
        "\(n) \(n == 1 ? "entry" : "entries") in \(monthWord(L))"
    }

    private func monthWord(_ L: Ledger) -> String {
        month.prefix(4) == L.ym.prefix(4) ? DateKit.monthName(month) : DateKit.monthLabel(month)
    }

    private func pick(_ id: String?) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                sel = (id != nil && sel == id) ? nil : id
            }
        } else {
            // Folded and upright: the entry (or the month) on its own page, sharing these filters.
            let r = Route.activityItem(account: acct, month: month, tx: id)
            ActHandoff.filters = [r: f]
            withAnimation(Motion.pick(reduce)) { router.open(r) }
        }
    }

    // MARK: List

    private func listPane(_ L: Ledger, _ p: Period, _ inMonth: [Tx], _ list: [Tx], _ picked: Tx?) -> some View {
        let spent: Double = inMonth.filter { $0.type == .expense }.reduce(0) { $0 + $1.amt }
        let cap: String = acct.map { "\(L.accountName($0)) · \(monthWord(L))" } ?? "Spent in \(monthWord(L))"
        let n = inMonth.count
        return VStack(alignment: .leading, spacing: 0) {
            // Folded and upright nothing stays picked: each card opens its own page.
            MpOverviewCard(cap: cap, big: L.money.f(spent), note: compareNote(L, p, spent), selected: wide && picked == nil) {
                pick(nil)
            }
            .rise(0)
            if L.tx.isEmpty {
                emptyCard.padding(.bottom, 10).rise(1)
            } else {
                SearchField(text: $f.query, prompt: "Search \(n) \(n == 1 ? "entry" : "entries")")
                    .accessibilityLabel("Search entries")
                    .padding(.bottom, 10)
                    .rise(1)
                if list.isEmpty {
                    noMatchCard.padding(.bottom, 10).rise(2)
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(actDays(list)) { d in
                        MpGroupHead(title: dayTitle(d.id, L), sum: daySum(d, L))
                        ForEach(d.entries) { t in
                            ActEntryCard(tx: t, ledger: L, selected: wide && picked?.id == t.id) { pick(t.id) }
                        }
                    }
                }
            }
            Button("+ Add an entry") { addEntry(L) }
                .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                .padding(.top, 4)
        }
    }

    /// "AED 1,180 less than November so far" (this month, at the same point of last month), or
    /// against the whole month before for an earlier month.
    private func compareNote(_ L: Ledger, _ p: Period, _ spent: Double) -> String {
        let prev = p.previous
        let prevName = DateKit.monthName(prev.key)
        let before: [Tx] = L.tx.filter { $0.type == .expense && prev.contains($0.date) && (acct == nil || $0.acct == acct) }
        guard !before.isEmpty else { return "" }
        if month == L.ym {
            let idx = L.dayIndex
            let soFar: Double = before.filter { prev.dayIndex($0.date) <= idx }.reduce(0) { $0 + $1.amt }
            let diff = soFar - spent
            if abs(diff) < 1 { return "About the same as \(prevName) so far" }
            return "\(L.money.f(abs(diff))) \(diff > 0 ? "less" : "more") than \(prevName) so far"
        }
        let whole: Double = before.reduce(0) { $0 + $1.amt }
        let diff = whole - spent
        if abs(diff) < 1 { return "About the same as \(prevName)" }
        return "\(L.money.f(abs(diff))) \(diff > 0 ? "less" : "more") than \(prevName)"
    }

    /// The day's net: "−AED 371", or "AED 16,954" when more came in.
    private func daySum(_ d: ActDay, _ L: Ledger) -> String {
        let net: Double = d.entries.reduce(0) { s, t in
            t.type == .income ? s + t.amt : t.type == .expense ? s - t.amt : s
        }
        return (net < -0.5 ? "−" : "") + L.money.f(abs(net))
    }

    private func addEntry(_ L: Ledger) {
        router.add(store, L) { d in
            if let a = acct, L.accounts.contains(where: { $0.id == a && $0.type != .invest }) { d.acct = a }
        }
    }

    /// Duo5StatesEmpty's "No entries yet".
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

    // MARK: Details

    /// Open Duo: the right pane (folded and upright, `ItemPage` shows the same parts).
    private func detailPane(_ L: Ledger, _ p: Period, _ inMonth: [Tx], _ picked: Tx?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let t = picked {
                entryDetail(t, L)
            } else {
                overviewDetail(L, p, inMonth)
            }
        }
    }

    @ViewBuilder
    private func overviewDetail(_ L: Ledger, _ p: Period, _ inMonth: [Tx]) -> some View {
        let spent: Double = inMonth.filter { $0.type == .expense }.reduce(0) { $0 + $1.amt }
        let came: Double = inMonth.filter { $0.type == .income }.reduce(0) { $0 + $1.amt }
        let n = inMonth.count
        let title: String = month == L.ym ? "\(monthWord(L)) so far" : monthWord(L)
        MpHeadCard(icon: "🧾", title: title,
                   sub: "\(n) \(n == 1 ? "entry" : "entries") · search by place, note or amount",
                   bigCap: "Spent", big: L.money.f(spent),
                   facts: [MpFact(label: "Came in", value: L.money.f(came)), MpFact(label: "Entries", value: "\(n)")])
            .rise(0)
        filterCard(L, p).rise(1)
        biggestCard(L, inMonth).rise(2)
    }

    /// "Show entries by" (All, each of you, Joint) and "Filter" (category, account, amount,
    /// date: each chip opens its menu and lights up once set), then Clear.
    private func filterCard(_ L: Ledger, _ p: Period) -> some View {
        let note: String
        if let w = who {
            note = w == .joint ? "Only Joint entries" : "Only \(L.name(w))’s entries"
        } else {
            note = "Everyone"
        }
        let anyFilter = cat != nil || acct != nil || amount != .all || month != L.ym
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Show entries by")
            FlowRow(spacing: 8) {
                Chip("All", on: who == nil, compact: true) { who = nil }
                ForEach(Who.allCases) { w in
                    Chip(L.name(w), on: who == w, compact: true) { who = w }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Show entries by")
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
            Cap("Filter").padding(.top, 16)
            FlowRow(spacing: 8) {
                categoryMenu(L)
                accountMenu(L)
                amountMenu(L)
                dateMenu(L, p)
                if anyFilter {
                    Button { withAnimation(Motion.fade) { clearFilters(L) } } label: { MpChipFace(text: "Clear", on: false) }
                        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
                        .accessibilityLabel("Clear filters")
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Filter")
        }
        .glassCard()
    }

    /// The month's three biggest spends, then Import a statement and Export CSV.
    private func biggestCard(_ L: Ledger, _ inMonth: [Tx]) -> some View {
        let top: [Tx] = Array(inMonth.filter { $0.type == .expense }.sorted { $0.amt > $1.amt }.prefix(3))
        let shown = filtered(L, Period(key: month, start: L.cycleStart))
        return MpRowsCard(title: "Biggest this month") {
            ForEach(Array(top.enumerated()), id: \.element.id) { k, t in
                Button { pick(t.id) } label: {
                    ListRow(title: t.name, sub: DateKit.dayLabel(t.date) + " · " + L.categoryName(t.cat), first: k == 0) {
                        IconTile(icon: actIcon(t))
                    } trailing: {
                        AmountText(text: "−" + L.money.num(t.amt))
                    }
                }
                .buttonStyle(PressStyle(scale: 0.98))
            }
            if top.isEmpty {
                Text("Nothing spent yet this month.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 10)
            }
            FlowRow(spacing: 8) {
                Button("Import a statement") { router.open(.importStatement) }
                    .buttonStyle(FlowPillStyle(height: 40, fontSize: 14, hPad: 16))
                    .accessibilityHint("Adds entries from a bank statement: CSV, Excel or PDF")
                ShareLink(item: ReportFile(name: "twofold-\(month).csv", text: L.activityCSV(shown)),
                          preview: SharePreview("Twofold entries · \(DateKit.monthLabel(month))")) {
                    Text("Export CSV")
                }
                .buttonStyle(FlowPillStyle(height: 40, fontSize: 14, hPad: 16))
                .accessibilityHint("Shares the entries shown as a spreadsheet file")
            }
            .padding(.top, 8).padding(.bottom, 4)
        }
    }

    @ViewBuilder
    private func entryDetail(_ t: Tx, _ L: Ledger) -> some View {
        let pending = store.pendingTx.contains(t.id)
        let kind: String = t.type == .income ? "Income" : t.type == .transfer ? "Transfer" : L.categoryName(t.cat)
        let sub: String = dayTitle(t.date, L) + " · " + kind + (pending ? " · ☁️ waiting to sync" : "")
        let account: String = t.type == .transfer ? L.accountName(t.acct) + " → " + L.accountName(t.to) : L.accountName(t.acct)
        let shared: String = t.who != .joint ? "No" : (t.type == .expense ? "Paid together, nothing owed" : "Yes, Joint")
        let base: [MpFact] = [MpFact(label: "Who", value: L.name(t.who)), MpFact(label: "Account", value: account),
                              MpFact(label: "Category", value: kind), MpFact(label: "Shared", value: shared)]
        let note: String = t.note ?? ""
        let facts: [MpFact] = note.isEmpty ? base : base + [MpFact(label: "Note", value: note)]
        MpHeadCard(icon: actIcon(t), title: t.name, sub: sub,
                   bigCap: t.type == .income ? "Came in" : t.type == .transfer ? "Moved" : "Spent",
                   big: L.money.f(t.amt), bigColor: t.type == .income ? Tok.cap : Tok.text, facts: facts) {
            Button("Edit") { router.edit(t) }
                .buttonStyle(FlowPillStyle(height: 38, fontSize: 13, hPad: 14))
                .accessibilityLabel("Edit \(t.name)")
        }
        .rise(0)
        samePlaceCard(t, L).rise(1)
        let canJoint: Bool = t.type == .expense && t.who != .joint
        VStack(alignment: .leading, spacing: 8) {
            FlowRow(spacing: 8) {
                Button("Edit") { router.edit(t) }
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                if canJoint {
                    // Joint = paid together: settling up only counts what each of you paid
                    // (`Ledger.settleUp`), so nobody owes anything for it.
                    Button("Make it Joint") {
                        var u = t
                        u.who = .joint
                        store.save(u)
                    }
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                    .accessibilityHint("Paid together, nothing owed. Moves it to Joint.")
                }
                Button("Delete") {
                    if onItemPage {
                        // Its own page: the entry's gone, so back to where it was opened from (Undo
                        // shows there).
                        router.delete(t, store)
                        if let r = itemRoute, router.path.last == r { withAnimation(Motion.pick(reduce)) { router.back() } }
                    } else {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { sel = nil }
                        router.delete(t, store)
                    }
                }
                .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                .accessibilityHint("Deletes it, with Undo for a few seconds")
            }
            if canJoint {
                // Fix28Quick: what Make it Joint means, under the buttons (the button's hint says it
                // for VoiceOver).
                Text("Paid together, nothing owed").font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
        }
        .rise(2)
    }

    /// "Same place before": up to three earlier entries with the same name.
    @ViewBuilder
    private func samePlaceCard(_ t: Tx, _ L: Ledger) -> some View {
        let key = t.name.trimmingCharacters(in: .whitespaces).lowercased()
        let before: [Tx] = Array(L.tx.filter { $0.id != t.id && $0.name.trimmingCharacters(in: .whitespaces).lowercased() == key }
            .sorted { $0.date > $1.date }.prefix(3))
        if !before.isEmpty {
            MpRowsCard(title: "Same place before") {
                ForEach(Array(before.enumerated()), id: \.element.id) { k, b in
                    Button { pick(b.id) } label: {
                        ListRow(title: shortDay(b.date), sub: L.categoryName(b.cat), first: k == 0) {
                            IconTile(icon: "📅")
                        } trailing: {
                            AmountText(text: signed(b, L), color: b.type == .income ? Tok.cap : Tok.text)
                        }
                    }
                    .buttonStyle(PressStyle(scale: 0.98))
                }
            }
        }
    }

    // MARK: Filter menus

    private func categoryMenu(_ L: Ledger) -> some View {
        let name: String? = cat.map { L.categoryName($0) }
        return Menu {
            Button { cat = nil } label: { actMenuItem("All categories", on: cat == nil) }
            ForEach(L.rows) { r in
                Button { cat = r.id } label: { actMenuItem(r.name, on: cat == r.id) }
            }
        } label: {
            MpChipFace(text: name ?? "Category", on: name != nil)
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
            MpChipFace(text: name ?? "Account", on: name != nil)
        }
        .accessibilityLabel("Account filter")
        .accessibilityValue(name ?? "All accounts")
    }

    private func amountMenu(_ L: Ledger) -> some View {
        let set = amount != .all
        return Menu {
            ForEach(ActAmount.allCases) { m in
                Button { amount = m } label: { actMenuItem(m.title(L.money), on: amount == m) }
            }
        } label: {
            MpChipFace(text: set ? amount.title(L.money) : "Amount", on: set)
        }
        .accessibilityLabel("Amount filter")
        .accessibilityValue(amount.title(L.money))
    }

    /// The month: previous and next, or any of the last two years. Lit when it isn't this month.
    private func dateMenu(_ L: Ledger, _ p: Period) -> some View {
        let atLatest = month >= L.ym
        let recent: [String] = (0..<24).map { Period.shift(L.ym, -$0) }
        let other = month != L.ym
        let label: String = other ? (p.start > 1 ? monthWord(L) + " (" + p.rangeLabel + ")" : monthWord(L)) : "Date"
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
            MpChipFace(text: label, on: other)
        }
        .accessibilityLabel("Month")
        .accessibilityValue(DateKit.monthLabel(month))
        .accessibilityHint("Shows another month")
    }

    // MARK: Data

    private func dayTitle(_ iso: String, _ L: Ledger) -> String {
        if iso == L.todayIso { return "Today" }
        if iso == Period.addDays(L.todayIso, -1) { return "Yesterday" }
        return DateKit.dayLabel(iso)
    }

    /// "Dec 5"
    private func shortDay(_ iso: String) -> String {
        let parts = iso.split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]), (1...12).contains(m) else { return iso }
        return String(DateKit.months[m - 1].prefix(3)) + " \(d)"
    }

    private func signed(_ t: Tx, _ L: Ledger) -> String {
        switch t.type {
        case .income: return "+" + L.money.num(t.amt)
        case .expense: return "−" + L.money.num(t.amt)
        case .transfer: return L.money.num(t.amt)
        }
    }

    private func clearFilters(_ L: Ledger) {
        cat = nil
        acct = nil
        amount = .all
        month = L.ym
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
        let who: Who? = self.who, cat: String? = self.cat, acct: String? = self.acct, amount: ActAmount = self.amount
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

/// Activity's search and filters. The list owns one and hands it to each item page it opens
/// (folded and upright), so the month page's "Show entries by" and Filter chips still filter the
/// list underneath, as they did when the details sat under the list.
@MainActor
@Observable
private final class ActFilters {
    var query: String = ""
    var who: Who? = nil
    var acct: String? = nil
    var cat: String? = nil
    var amount: ActAmount = .all
    /// The budget month shown (its key, "yyyy-MM"; see `Period`).
    var month: String
    /// The account and month have been set (from the page's account and the ledger's month).
    var seeded: Bool

    init(acct: String?, month: String, seeded: Bool) {
        self.acct = acct
        self.month = month
        self.seeded = seeded
    }
}

/// The filters the list hands to the item page it's opening, by that page's route (read once,
/// when the page is made; a page opened any other way starts from its route's account and month).
@MainActor
private enum ActHandoff {
    static var filters: [Route: ActFilters] = [:]
}

/// The entry's emoji: its category's, or income / transfer.
private func actIcon(_ t: Tx) -> String {
    t.type == .transfer ? Catalog.emoji("transfer") : t.type == .income ? Catalog.emoji("income") : Catalog.emoji(t.cat)
}

// MARK: - Rows

/// One entry as its own glass card (Duo5SplitActivity): the tile, the name, "category · who"
/// (and "☁️ waiting to sync" until it syncs, Duo5StatesOffline), and a signed figure ("−64",
/// money in "+18,500" in the caption colour). Tap shows its details; touch and hold for Edit
/// and Delete.
@MainActor
private struct ActEntryCard: View {
    var tx: Tx
    var ledger: Ledger
    var selected: Bool
    var action: () -> Void
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        MpItemCard(icon: actIcon(tx), title: tx.name, sub: sub, amount: amount,
                   amountColor: tx.type == .income ? Tok.cap : Tok.text, selected: selected, action: action)
            .contextMenu {
                Button { router.edit(tx) } label: { Label("Edit", systemImage: "pencil") }
                Button(role: .destructive) { router.delete(tx, store) } label: { Label("Delete", systemImage: "trash") }
            }
            .accessibilityHint("Shows its details. Touch and hold to edit or delete it.")
    }

    private var amount: String {
        let m = ledger.money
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
        } else if tx.type == .income {
            base = "Income · " + ledger.name(tx.who)
        } else {
            base = ledger.categoryName(tx.cat) + " · " + ledger.name(tx.who)
        }
        if store.pendingTx.contains(tx.id) { base += " · ☁️ waiting to sync" }
        return base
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

// MARK: - List and details parts

// The pieces of the Duo5Split* / Fold5Split* / Up5Split* pages that Activity, Import, Us two
// and Settings share. Numbers from the boards' CSS: `.icard` (list cards), `.grph` (group
// heads), the details' `.card`s, `.lrow`, `.sw-row`, `.chip` and `.gg` pills.

/// What the narrow layout scrolls to when an item is picked.
enum MpAnchor {
    static let detail = "mp.detail"
}

/// The list cards' face (".card.icard": 14 × 16 padding, 34pt corners, full width). Picked: a
/// 1.5pt ring in the text colour just inside the edge (inset 0 0 0 1.5px currentColor).
struct MpCardFace: ViewModifier {
    var selected: Bool

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 14).padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 34) }
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 33, style: .circular)
                        .strokeBorder(Tok.text, lineWidth: 1.5)
                        .padding(1)
                        .transition(.opacity)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .circular))
    }
}

/// The list's first card, the page's summary: a 13pt soft caption, the 28pt 600 figure and a
/// 13pt note in the caption colour, 2pt apart. 10pt below it.
struct MpOverviewCard: View {
    var cap: String
    var big: String
    var note: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(cap).font(.geist(13)).foregroundStyle(Tok.sub2).lineLimit(1)
                Text(big).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                if !note.isEmpty {
                    Text(note).font(.geist(13)).foregroundStyle(Tok.cap)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .modifier(MpCardFace(selected: selected))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .padding(.bottom, 10)
    }
}

/// One item as its own glass card: the 36pt tile, the 16pt name, the 12pt note 3pt under it,
/// an optional 6pt bar 8pt under that, and the 16pt 500 figure on the right; 12pt gaps, 10pt
/// below the card.
struct MpItemCard: View {
    var icon: String
    var title: String
    var sub: String? = nil
    var amount: String = ""
    var amountColor: Color = Tok.text
    /// 0…1: the thin bar under the note (pots, budgets).
    var bar: Double? = nil
    var selected = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                    if let sub, !sub.isEmpty {
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2).padding(.top, 3)
                    }
                    if let bar {
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1))
                            GlowBar(ratio: min(1, max(0, bar)))
                        }
                        .frame(height: 6)
                        .padding(.top, 8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !amount.isEmpty {
                    Text(amount).font(.geist(16, .medium)).foregroundStyle(amountColor)
                        .lineLimit(1).fixedSize()
                }
            }
            .modifier(MpCardFace(selected: selected))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .padding(.bottom, 10)
    }
}

/// A group's head in the list (".grph"): the caption on the left, a 12pt soft sum on the
/// right; 6pt above, 8pt below, 4pt in at the sides.
struct MpGroupHead: View {
    var title: String
    var sum: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Cap(title)
            Spacer(minLength: 8)
            if !sum.isEmpty {
                Text(sum).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            }
        }
        .padding(.top, 6).padding(.bottom, 8).padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A fact under the big figure: 12pt soft label, 15pt value 2pt under it.
struct MpFact: Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

/// The details' first card (".card" 22): the tile, the 17pt 600 name and its 12pt note, an
/// optional button on the right (Edit); 16pt below, the 13pt caption, the 32pt 600 figure,
/// then the facts in two columns (10pt apart) 14pt below.
struct MpHeadCard<Trailing: View>: View {
    var icon: String
    var title: String
    var sub: String
    var bigCap: String
    var big: String
    var bigColor: Color = Tok.text
    var facts: [MpFact] = []
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !sub.isEmpty {
                        Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            Text(bigCap).font(.geist(13)).foregroundStyle(Tok.sub2).padding(.top, 16)
            Text(big).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32).foregroundStyle(bigColor)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            if !facts.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .topLeading),
                                    GridItem(.flexible(), alignment: .topLeading)],
                          alignment: .leading, spacing: 10) {
                    ForEach(facts) { f in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.label).font(.geist(12)).foregroundStyle(Tok.sub)
                            Text(f.value).font(.geist(15)).foregroundStyle(Tok.text)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.top, 14)
            }
        }
        .glassCard()
    }
}

extension MpHeadCard where Trailing == EmptyView {
    init(icon: String, title: String, sub: String, bigCap: String, big: String, bigColor: Color = Tok.text,
         facts: [MpFact] = []) {
        self.init(icon: icon, title: title, sub: sub, bigCap: bigCap, big: big, bigColor: bigColor,
                  facts: facts, trailing: { EmptyView() })
    }
}

/// A details card of rows or switches (".card" 12 × 18): the caption 4pt above and below,
/// then the rows.
struct MpRowsCard<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap(title).padding(.vertical, 4)
            content
        }
        .glassCard(vertical: 12, horizontal: 18)
    }
}

/// Folded and upright, above the details: the page's name as a caption and what's shown
/// ("Overview", or the item) in 15pt soft text (Fold5Split's detail view).
struct MpDetailTitle: View {
    var cap: String
    var title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(cap)
            Text(title).font(.geist(15)).foregroundStyle(Tok.sub2).lineLimit(1)
        }
        .padding(.top, 18)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A chip's face for menus (a `Chip` is a button, and a menu needs its own label): ".chip"
/// at 38pt, 13pt medium, 14pt sides; lit (white-mint, Paper ink) when set.
struct MpChipFace: View {
    var text: String
    var on: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper = scheme == .light
        Text(text).font(.geist(13, .medium)).lineLimit(1)
            .padding(.horizontal, 14).frame(minHeight: 38)
            .foregroundStyle(on ? Tok.onLit : Tok.chipText)
            .background {
                if on {
                    Capsule().fill(Tok.litGradient)
                        .shadow(color: paper ? Tok.mint(0x288C6E, 0.5, paper: true) : Tok.mint(0x96F0C8, 0.3),
                                radius: paper ? 8 : 10, y: paper ? 6 : 0)
                } else {
                    Capsule()
                        .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.09, paper: 1),
                                                      Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)],
                                             startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.14), lineWidth: 1))
                }
            }
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.25), value: on)
    }
}

/// The details' stepper row (".card" with "Payday  −  1st  +"): the 15pt label, then 40pt
/// round glass buttons with − and + (16pt 600) 10pt from the value (600, at least 80pt wide).
struct MpStepper: View {
    var label: String
    var value: String
    var less: String
    var more: String
    var canLess = true
    var canMore = true
    var onLess: () -> Void
    var onMore: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                dot("−", less, canLess, onLess)
                Text(value).font(.geist(16, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                    .lineLimit(1).fixedSize().frame(minWidth: 80)
                    .contentTransition(.numericText())
                    .accessibilityHidden(true)
                dot("+", more, canMore, onMore)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func dot(_ glyph: String, _ name: String, _ on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(glyph).font(.geist(16, .semibold)).foregroundStyle(GlowKind.text(.glass))
                .frame(width: 40, height: 40)
                .background { GlowFill(kind: .glass) }
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .disabled(!on)
        .opacity(on ? 1 : 0.35)
        .accessibilityLabel(name)
    }
}
