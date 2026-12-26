import SwiftUI
import UIKit
import Observation
import UniformTypeIdentifiers

// MARK: - Activity

/// Every entry of a budget month, as the list-and-details page (Duo5SplitActivity, Fold5Split,
/// Up5Split; Fix28Find). The list: Filter at the right of the title; ‹ December › beside the
/// search (it changes the month); the month bars of one year (swipe sideways for another year;
/// the shown month lights up, and tapping a bar opens that month); "86 in December" and what
/// they spent; then a glass card per entry under each day ("Today −AED 371"), and + Add an entry.
/// With a search it looks at place, note, jar and amount in every month (`ActivitySearch`): the
/// month stepper steps aside, the months with a match light up, the line reads "3 found, all
/// months" with their total, and the matches follow newest first, each with its date. The
/// details: for the month (Filter opens it), what was spent, who to show (All, each of you,
/// Joint), the filters (category, account and amount, each a menu on its chip), the biggest
/// entries, Import a statement and Export CSV; for an entry, what it was, who, the account, the
/// category, whether it's shared, the same place before, then Edit, Make it Joint ("Paid
/// together, nothing owed": a Joint entry is left out of settling up) and Delete. An entry card
/// can also be touched and held for Edit and Delete (with Undo). Opened for one account
/// (Accounts), it starts filtered to that account. Open Duo: list left, details right (the month
/// until you pick; picking the open entry again goes back to the month). Folded and upright: the
/// list alone; picking an entry (or Filter) opens its details as their own page
/// (`Route.activityItem`, `ItemPage`, with the account and month), so there's one Back to the
/// list: the rail's when folded, beside the title upright. The list and the pages it opens share
/// one search and set of filters (`ActFilters`), so the month page's filters still filter the
/// list; deleting the entry on its page goes back.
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
    /// The year the month bars show (they swipe sideways, one year at a time).
    @State private var barYear: Int?

    /// `month` set: the item's page (`Route.activityItem`), showing `item` (nil: the month's
    /// summary) for that account filter and budget month. Otherwise the list.
    init(account: String? = nil, month: String? = nil, item: String? = nil) {
        self.account = account
        self.item = item
        let route: Route? = month.map { Route.activityItem(account: account, month: $0, tx: item) }
        self.itemRoute = route
        _sel = State(initialValue: item)
        let shared: ActFilters? = route.flatMap { ActHandoff.filters[$0] }
        let start: ActFilters = shared ?? ActFilters(acct: account, month: month ?? DateKit.ym(Date()), seeded: month != nil)
        _f = State(initialValue: start)
        _barYear = State(initialValue: DateKit.parts(start.month).0)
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
    /// A search is typed: the list shows every month's matches.
    private var searching: Bool { !ActivitySearch.key(query).isEmpty }

    var body: some View {
        if let L = store.ledger() {
            let p = Period(key: month, start: L.cycleStart)
            let inMonth: [Tx] = L.tx.filter { p.contains($0.date) && (acct == nil || $0.acct == acct || $0.to == acct) }
            let picked: Tx? = sel.flatMap { id in L.tx.first { $0.id == id } }
            // Open Duo: "Entry" over its name at the top of the right half (Fix28Find).
            let entryPane: (cap: String, title: String)? = wide ? picked.map { (t: Tx) -> (cap: String, title: String) in (cap: "Entry", title: t.name) } : nil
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
                    SplitPage(title: "Activity", cap: router.titleUnder(.activity(account: account), or: "More"),
                              route: .activity(account: account), spacing: 0,
                              pane: entryPane) {
                        filterButton
                    } list: {
                        listPane(L, p, shown(L, p), picked)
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

    private func monthWord(_ L: Ledger) -> String {
        month.prefix(4) == L.ym.prefix(4) ? DateKit.monthName(month) : DateKit.monthLabel(month)
    }

    /// `inMonth`: the budget month the entry is in, when it can be another than the one shown
    /// (a search's match).
    private func pick(_ id: String?, inMonth: String? = nil) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                sel = (id != nil && sel == id) ? nil : id
            }
        } else {
            // Folded and upright: the entry (or the month) on its own page, sharing these filters.
            let r = Route.activityItem(account: acct, month: inMonth ?? month, tx: id)
            ActHandoff.filters = [r: f]
            withAnimation(Motion.pick(reduce)) { router.open(r) }
        }
    }

    // MARK: List

    private func listPane(_ L: Ledger, _ p: Period, _ list: [Tx], _ picked: Tx?) -> some View {
        let sum: ActivitySearch.Summary = ActivitySearch.summary(list, start: L.cycleStart)
        return VStack(alignment: .leading, spacing: 0) {
            if L.tx.isEmpty {
                emptyCard.padding(.bottom, 10).rise(0)
            } else {
                searchRow(L).padding(.bottom, 12).rise(0)
                yearCard(L, sum).padding(.bottom, 12).rise(1)
                countLine(L, sum).rise(2)
                if list.isEmpty {
                    Group {
                        if searching { noneCard } else { noMatchCard }
                    }
                    .padding(.bottom, 10).rise(3)
                }
                if searching {
                    // Every month's matches, newest first, each with its date (and its note).
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(list) { t in
                            let key: String = Period.key(t.date, start: L.cycleStart)
                            ActEntryCard(tx: t, ledger: L, selected: wide && picked?.id == t.id,
                                         when: whenLabel(t.date, L)) { pick(t.id, inMonth: key) }
                        }
                    }
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(actDays(list)) { d in
                            MpGroupHead(title: dayTitle(d.id, L), sum: daySum(d, L))
                            ForEach(d.entries) { t in
                                ActEntryCard(tx: t, ledger: L, selected: wide && picked?.id == t.id) { pick(t.id) }
                            }
                        }
                    }
                }
            }
            Button("+ Add an entry") { addEntry(L) }
                .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                .padding(.top, 4)
        }
    }

    /// How many of the filters behind Filter are set (who, category, account, amount).
    private var filterCount: Int {
        var n = 0
        if who != nil { n += 1 }
        if cat != nil { n += 1 }
        if acct != nil { n += 1 }
        if amount != .all { n += 1 }
        return n
    }

    /// At the right of the title: opens the month's details, where who to show and the filters
    /// are ("Filter · 2" once two are set). Open Duo: shows them on the right.
    private var filterButton: some View {
        let n = filterCount
        return Button(n > 0 ? "Filter · \(n)" : "Filter") { pick(nil) }
            .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 16))
            .accessibilityLabel(n > 0 ? "Filter, \(n) on" : "Filter")
            .accessibilityHint("Shows the month, who to show, the filters, Import a statement and Export CSV")
    }

    /// ‹ December › (no search only), then the search.
    private func searchRow(_ L: Ledger) -> some View {
        HStack(spacing: 8) {
            if !searching {
                monthStepper(L).transition(.opacity)
            }
            SearchField(text: $f.query, prompt: "Search every month")
                .accessibilityLabel("Search every month")
        }
        .animation(reduce ? nil : Motion.quick, value: searching)
    }

    /// The month shown, with the previous and next month either side (back to the oldest month
    /// with an entry, on to this month). VoiceOver: one adjustable "Month" element.
    private func monthStepper(_ L: Ledger) -> some View {
        let first: String = ActivitySearch.earliest(L.tx, start: L.cycleStart, latest: L.ym)
        let canBack: Bool = month > first
        let canNext: Bool = month < L.ym
        let label: String = month.prefix(4) == L.ym.prefix(4) ? DateKit.monthName(month) : DateKit.monthLabel(month, short: true)
        return HStack(spacing: 0) {
            stepButton("chevron.left", on: canBack) { stepMonth(-1, L) }
            Text(label).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).fixedSize()
                .frame(minWidth: 42)
            stepButton("chevron.right", on: canNext) { stepMonth(1, L) }
        }
        .padding(.horizontal, 2)
        .frame(height: 44)
        .background(Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06))
            .overlay(Capsule().strokeBorder(Tok.fieldBorder, lineWidth: 1)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Month")
        .accessibilityValue(DateKit.monthLabel(month))
        .accessibilityHint("Swipe up or down to change the month")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: if canNext { stepMonth(1, L) }
            case .decrement: if canBack { stepMonth(-1, L) }
            @unknown default: break
            }
        }
    }

    private func stepButton(_ glyph: String, on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            LineGlyph(name: glyph, size: 16, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .disabled(!on)
        .opacity(on ? 1 : 0.35)
    }

    private func stepMonth(_ n: Int, _ L: Ledger) {
        let next: String = Period.shift(month, n)
        guard next <= L.ym else { return }
        month = next
    }

    /// The month bars of one year. No search: the month shown lights up. A search: the months
    /// with a match light up. Tapping a bar opens that month (and ends the search). The heights:
    /// what each month spent, after the other filters.
    private func yearCard(_ L: Ledger, _ sum: ActivitySearch.Summary) -> some View {
        let keep = keeps()
        let base: [Tx] = L.tx.filter { keep($0) }
        let spent: [String: Double] = ActivitySearch.spentByMonth(base, start: L.cycleStart)
        let years: [Int] = ActivitySearch.years(L.tx, start: L.cycleStart, latest: L.ym)
        let lit: Set<String> = searching ? sum.months : [month]
        let newest: String? = searching ? sum.newest : nil
        return ActYearBars(years: years, spent: spent, lit: lit, latest: L.ym, searching: searching,
                           money: L.money, year: $barYear) { k in
            query = ""
            month = k
        }
        .onChange(of: month) { _, m in
            // Stepped into another year: the bars follow.
            let y = DateKit.parts(m).0
            if barYear != y { withAnimation(Motion.pick(reduce, Motion.quick)) { barYear = y } }
        }
        .onChange(of: newest) { _, k in
            // A search with no match in the year on show: go to the year of the newest match.
            guard let k else { return }
            let y: Int = barYear ?? DateKit.parts(month).0
            let shownKeys: [String] = ActivitySearch.monthKeys(y)
            if !shownKeys.contains(where: { lit.contains($0) }) {
                withAnimation(Motion.pick(reduce, Motion.quick)) { barYear = DateKit.parts(k).0 }
            }
        }
        .onChange(of: searching) { _, on in
            // The search ended: back to the year of the month shown.
            if !on {
                let y = DateKit.parts(month).0
                if barYear != y { withAnimation(Motion.pick(reduce, Motion.quick)) { barYear = y } }
            }
        }
    }

    /// "12 in December" or "3 found, all months" (with the account when filtered to one), and
    /// what they spent (what came in when nothing was spent).
    private func countLine(_ L: Ledger, _ sum: ActivitySearch.Summary) -> some View {
        let n = sum.count
        var left: String = searching ? "\(n) found, all months" : "\(n) in \(monthWord(L))"
        if let a = acct { left += " · " + L.accountName(a) }
        let onlyIn: Bool = sum.spent < 0.5 && sum.cameIn >= 0.5
        if !onlyIn && sum.cameIn >= 0.5 { left += " · +" + L.money.num(sum.cameIn) + " in" }
        let right: String = onlyIn ? "+" + L.money.num(sum.cameIn) : L.money.num(sum.spent)
        let spoken: String = onlyIn ? L.money.f(sum.cameIn) + " came in" : L.money.f(sum.spent) + " spent"
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(left).font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(right).font(.geist(20, .semibold)).tracking(em: -0.02, size: 20).foregroundStyle(onlyIn ? Tok.cap : Tok.text)
                .lineLimit(1).fixedSize()
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 4).padding(.top, 2).padding(.bottom, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(left + ", " + spoken)
    }

    /// A match's date: "Oct 18", or "Mar 21, 2025" in another year.
    private func whenLabel(_ iso: String, _ L: Ledger) -> String {
        if iso == L.todayIso { return "Today" }
        let day = shortDay(iso)
        return iso.prefix(4) == L.todayIso.prefix(4) ? day : day + ", " + String(iso.prefix(4))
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
                     text: "Try another month, or clear the filters.",
                     button: "Clear filters") { clearAll() }
    }

    /// Fix28Find: a search with no match in any month.
    private var noneCard: some View {
        FlowNoteCard(icon: "🔍", title: "Nothing in any month",
                     text: filterCount > 0 ? "Try another word, or clear the search and filters." : "Try another word: a place, a note or a jar.",
                     button: filterCount > 0 ? "Clear search and filters" : "Clear search") { clearAll() }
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
        // Against the month before (it sat on the list's month card before Fix28Find).
        let against: String = compareNote(L, p, spent)
        let head: String = acct.map { L.accountName($0) } ?? ""
        let sub: String = [head, against].filter { !$0.isEmpty }.joined(separator: " · ")
        MpHeadCard(icon: "🧾", title: title,
                   sub: sub,
                   bigCap: "Spent", big: L.money.f(spent),
                   facts: [MpFact(label: "Came in", value: L.money.f(came)), MpFact(label: "Entries", value: "\(n)")])
            .rise(0)
        filterCard(L).rise(1)
        biggestCard(L, inMonth).rise(2)
    }

    /// "Show entries by" (All, each of you, Joint) and "Filter" (category, account and amount:
    /// each chip opens its menu and lights up once set), then Clear. The month is no longer a
    /// chip here: ‹ December › beside the search changes it (Fix28Find).
    private func filterCard(_ L: Ledger) -> some View {
        let note: String
        if let w = who {
            note = w == .joint ? "Only Joint entries" : "Only \(L.name(w))’s entries"
        } else {
            note = "Everyone"
        }
        let anyFilter = cat != nil || acct != nil || amount != .all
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
                if anyFilter {
                    Button { withAnimation(Motion.fade) { clearFilters() } } label: { MpChipFace(text: "Clear", on: false) }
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
        let shown: [Tx] = self.shown(L, Period(key: month, start: L.cycleStart))
        let file: String = searching ? "twofold-search.csv" : "twofold-\(month).csv"
        let what: String = searching ? "search" : DateKit.monthLabel(month)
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
                ShareLink(item: ReportFile(name: file, text: L.activityCSV(shown)),
                          preview: SharePreview("Twofold entries · \(what)")) {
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

    private func clearFilters() {
        cat = nil
        acct = nil
        amount = .all
    }

    private func clearAll() {
        query = ""
        who = nil
        cat = nil
        acct = nil
        amount = .all
    }

    /// The filters behind Filter (who, category, account, amount): everything but the search and
    /// the month.
    private func keeps() -> (Tx) -> Bool {
        let who: Who? = self.who, cat: String? = self.cat, acct: String? = self.acct, amount: ActAmount = self.amount
        return { (t: Tx) -> Bool in
            if let who, t.who != who { return false }
            if let cat, t.cat != cat { return false }
            if let acct, t.acct != acct && t.to != acct { return false }
            return amount.fits(t.amt)
        }
    }

    /// What the list shows, after the filters, newest day first (entries of one day keep their
    /// order, as the Mac's `filtered`). A search: its matches in every month (`ActivitySearch`:
    /// place, note, jar or amount). No search: the budget month's entries.
    private func shown(_ L: Ledger, _ p: Period) -> [Tx] {
        let keep = keeps()
        if searching {
            return ActivitySearch.run(L.tx, query: query, money: L.money, jar: { L.categoryName($0) }, keep: keep)
        }
        return ActivitySearch.newestFirst(L.tx.filter { p.contains($0.date) && keep($0) })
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
/// and Delete. A search's match (`when` set) also names its note ("Ikea · Shelf and lamps") and
/// starts its line with the date ("Oct 18 · Shopping · Bashar"), as matches come from every month.
@MainActor
private struct ActEntryCard: View {
    var tx: Tx
    var ledger: Ledger
    var selected: Bool
    /// A search's match: its date ("Oct 18", "Mar 21, 2025").
    var when: String? = nil
    var action: () -> Void
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        MpItemCard(icon: actIcon(tx), title: title, sub: sub, amount: amount,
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

    private var title: String {
        let note: String = (tx.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard when != nil, !note.isEmpty else { return tx.name }
        return tx.name + " · " + note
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
        if let when { base = when + " · " + base }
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

/// Fix28Find's month bars: one year a page, January to December, each bar as tall as what the
/// month spent (after the filters). Lit bars (the lime-to-sky glow, a bold name, no edge): the
/// month shown, or with a search the months with a match. Swipe sideways for another year (the
/// year, with ‹ › when there are more, sits above the bars). Tapping a bar opens that month;
/// months after this one stay dim unless a match is in them. VoiceOver reads each bar ("March
/// 2026, has a match" / "December 2026, shown, AED 2,400 spent").
@MainActor
private struct ActYearBars: View {
    var years: [Int]
    /// Spent per budget month, "yyyy-MM".
    var spent: [String: Double]
    var lit: Set<String>
    /// This budget month.
    var latest: String
    var searching: Bool
    var money: Money
    @Binding var year: Int?
    var open: (String) -> Void

    private static let barsHeight: CGFloat = 84

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(years, id: \.self) { y in
                    page(y)
                        .containerRelativeFrame(.horizontal)
                        .id(y)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $year)
        // Until the binding places it, the last page (this year) shows.
        .defaultScrollAnchor(.trailing)
        .scrollIndicators(.hidden)
        .frame(height: ActYearBars.barsHeight + 26)
        .glassCard(vertical: 14, horizontal: 16)
    }

    private func page(_ y: Int) -> some View {
        let keys: [String] = ActivitySearch.monthKeys(y)
        let values: [Double] = keys.map { spent[$0] ?? 0 }
        let top: Double = max(1, values.max() ?? 0)
        let hits: Int = keys.filter { lit.contains($0) }.count
        let earlier: Bool = (years.first ?? y) < y
        let later: Bool = (years.last ?? y) > y
        let months: String = hits == 1 ? "month" : "months"
        let hitLine: String = hits == 0 ? "No match this year" : "\(hits) \(months) with a match"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if earlier { LineGlyph(name: "chevron.left", size: 10, weight: 2.4).foregroundStyle(Tok.sub) }
                Text(String(y)).font(.geist(12, .semibold)).foregroundStyle(Tok.sub)
                if later { LineGlyph(name: "chevron.right", size: 10, weight: 2.4).foregroundStyle(Tok.sub) }
                Spacer(minLength: 8)
                if searching {
                    Text(hitLine)
                        .font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
            }
            .frame(height: 18)
            .accessibilityHidden(true)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(0..<12, id: \.self) { i in
                    bar(keys[i], values[i] / top, values[i])
                }
            }
            .frame(height: ActYearBars.barsHeight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Months of \(y)")
        .accessibilityHint(years.count > 1 ? "Scroll sideways for another year" : "")
    }

    private func bar(_ key: String, _ ratio: Double, _ amount: Double) -> some View {
        let on: Bool = lit.contains(key)
        let ahead: Bool = key > latest && !on
        let h: CGFloat = 8 + CGFloat(min(1, max(0, ratio))) * 56
        let name: String = DateKit.monthName(key, short: true)
        let spoken: String = DateKit.monthLabel(key) + barState(on, amount)
        return Button { open(key) } label: {
            VStack(spacing: 7) {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(on ? AnyShapeStyle(ActYearBars.litFill) : AnyShapeStyle(ActYearBars.offFill))
                    .overlay {
                        if !on {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(ActYearBars.offLine, lineWidth: 1)
                        }
                    }
                    .shadow(color: on ? Color(hex: 0xBEF5AA, opacity: 0.35) : .clear, radius: 8)
                    .frame(height: h)
                Text(name).font(.geist(11, on ? .semibold : .medium))
                    .foregroundStyle(on ? Tok.text : Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .disabled(ahead)
        .opacity(ahead ? 0.45 : 1)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(ahead ? "" : "Opens this month")
    }

    /// ", has a match" / ", no match" with a search; ", shown, AED 2,400 spent" without.
    private func barState(_ on: Bool, _ amount: Double) -> String {
        if searching { return on ? ", has a match" : ", no match" }
        let what: String = amount >= 0.5 ? money.f(amount) + " spent" : "nothing spent"
        return (on ? ", shown, " : ", ") + what
    }

    /// The board's lit bar (#D8F59A to #8FE3F0, the same in Night and Paper).
    private static let litFill = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
                                                startPoint: .top, endPoint: .bottom)
    private static let offFill = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    private static let offLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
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
