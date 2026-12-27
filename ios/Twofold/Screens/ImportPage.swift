import SwiftUI
import UniformTypeIdentifiers

/// Activity › Import a statement, as the list-and-details page (Duo5SplitImport). The list:
/// the statement's summary card ("2 to check"), the lines still waiting for a category, each
/// its own card ("Pick a category"), and + Choose another file; before any import, the dashed
/// drop card instead. The details: for the statement, what was read, sorted and skipped, the
/// Auto-sort / Skip duplicates switches, then Add (dimmed until each line has a category) or
/// See in Activity; for a line, its amount and the categories to pick from. After an import the
/// page stays on its result, with the shared Undo bar (Fix28Undo, `Router.imported`) until the
/// page closes; Undo leaves it saying "Taken back out". The result (fix 30): "42" at 120pt,
/// "entries added", tiles for the five biggest categories it added, then a card with the
/// statement and its spending and the lines Already logged; upright and folded it takes the
/// list's place (the statement's row opens its details), on the open Duo it heads the details.
/// A line's "Which category?" offers the three best guesses first (`guesses`), then All.
/// A file can be dropped anywhere on the list. Picking a file opens the import full screen
/// (`ImportFlowView`): which account (unless Activity was showing one), the PDF password, the
/// column check and the review.
/// Open Duo: list left, details right (the statement until you pick a line; picking the
/// picked line again goes back to the statement). Folded and upright: the list alone; picking
/// the statement card or a line opens its details as its own page (`Route.importItem`: -1 for
/// the statement, else the line's place in the waiting lines), so there's one Back: the
/// rail's when folded, beside the title upright. That page goes back to the list by itself
/// when what it shows is gone: the line was added, the import undone, or another import
/// took its place.
@MainActor
struct ImportPage: View {
    /// `Route.importItem`: the statement (-1) or one waiting line (its index) on its own page
    /// (folded and upright). Nil: the list.
    var item: Int?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The account the statement is for, when Import was opened from one account's Activity.
    @State private var acct = ""
    @State private var seeded = false
    @State private var picking = false
    @State private var dropping = false
    @State private var job: ImportJob?
    @State private var addedTick = 0
    /// The line whose details show (its index in the waiting lines; nil: the statement).
    @State private var sel: Int?
    /// A line's own page: the line it opened on, so another line that moves into its place
    /// (a new import) isn't shown instead.
    @State private var openedLine: String?
    /// Kept on this phone between imports.
    @AppStorage("twofold.import.autoSort") private var autoSort = true
    @AppStorage("twofold.import.skipDuplicates") private var skipDuplicates = true

    init(item: Int? = nil) {
        self.item = item
        _sel = State(initialValue: item.flatMap { $0 >= 0 ? $0 : nil })
    }

    private var recap: ImportRecap { ImportRecap.shared }
    private var wide: Bool { router.isWide && !halfPane }

    /// CSV, Excel and PDF (types the system doesn't know are left out).
    static let statementTypes: [UTType] = {
        let types: [UTType?] = [.commaSeparatedText, .tabSeparatedText, .plainText, .pdf,
                                UTType(filenameExtension: "xlsx"), UTType(filenameExtension: "xls")]
        return types.compactMap { $0 }
    }()

    var body: some View {
        Group {
            if let L = store.ledger() {
                let last = recap.last
                if let item, !wide {
                    ItemPage(cap: "Import a statement", title: itemTitle(L, last), spacing: 12) {
                        itemDetail(L, last, item)
                    }
                } else {
                    SplitPage(title: "Import a statement", cap: "Activity", route: .importStatement,
                              note: last.map { "\(importAccountLabel($0.acctId, L.accounts)) · \(DateKit.monthName($0.month))" },
                              spacing: 0) {
                        listPane(L, last)
                    } detail: {
                        if wide {
                            detailPane(L, last)
                        } else if last == nil {
                            // Before any import there's no card to open: the While importing
                            // switches stay under the drop card, as before.
                            switchesCard.rise(1)
                        }
                    }
                }
            }
        }
        .onAppear(perform: seed)
        .onChange(of: itemExists, initial: true) { _, exists in
            // The line was added, the import undone, or another import took its place: back to
            // the list rather than showing the wrong line.
            if !exists, let item, router.path.last == Route.importItem(item) { router.back() }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: ImportPage.statementTypes) { picked($0) }
        .fullScreenCover(item: $job, onDismiss: reopenPicker) { j in
            ImportFlowView(job: j) { _, _ in
                sel = nil
                // A new import: an item's page (open Duo, unfolded on it) no longer fits it.
                leaveItemPages()
                // Fix28Undo: the result stays on this page ("42 added"), with the Undo bar until
                // the page closes; See in Activity shows what came in.
            }
        }
        .sensoryFeedback(.success, trigger: addedTick)
    }

    private func pick(_ k: Int?) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                sel = (k != nil && sel == k) ? nil : k
            }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.importItem(k ?? -1)) }
        }
    }

    // MARK: Item page (folded and upright)

    private static func key(_ r: ImportRow) -> String { "\(r.importId)|\(r.id)" }

    /// The waiting line this page shows, while it's still there (and still the same line).
    private func itemLine(_ last: ImportRecap.Last?) -> ImportRow? {
        guard let item, item >= 0, let left = last?.left, item < left.count else { return nil }
        let r = left[item]
        if let openedLine, Self.key(r) != openedLine { return nil }
        return r
    }

    /// What this page shows still exists (the list: always).
    private var itemExists: Bool {
        guard let item else { return true }
        guard let last = recap.last else { return false }
        return item < 0 || itemLine(last) != nil
    }

    /// The page's title: the line's name, or the statement's ("Joint statement").
    private func itemTitle(_ L: Ledger, _ last: ImportRecap.Last?) -> String {
        if let item, item >= 0 { return itemLine(last)?.name ?? "Import a statement" }
        guard let last else { return "Import a statement" }
        return "\(importAccountLabel(last.acctId, L.accounts)) statement"
    }

    /// The same details the open Duo's right side shows for the statement or the line.
    @ViewBuilder
    private func itemDetail(_ L: Ledger, _ last: ImportRecap.Last?, _ k: Int) -> some View {
        if let last {
            if k < 0 {
                statementDetail(L, last)
            } else if let r = itemLine(last) {
                lineDetail(L, last, k, r)
            }
        }
    }

    /// Leaves an item's page (back to the list under it).
    private func leaveItemPages() {
        while case .importItem? = router.path.last { router.back() }
    }

    // MARK: List

    private func listPane(_ L: Ledger, _ last: ImportRecap.Last?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            siblingChips.padding(.bottom, 12)
            if let last, last.left.isEmpty, !wide {
                // Fix28Undo (upright): what came in, the statement, and its details a tap away.
                doneCard(L, last).rise(0)
                statementCard(L, last, opens: true).padding(.top, 10).rise(1)
                FlowRow(spacing: 8) {
                    if !last.takenBack {
                        Button("See in Activity") { backToActivity(last.acctId) }
                            .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                    }
                    Button("+ Choose another file") { picking = true }
                        .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                        .accessibilityHint("Adds entries from a bank statement: CSV, Excel or PDF")
                }
                .padding(.top, 14)
                .rise(2)
            } else if let last {
                let missing = last.left.filter { $0.cat == nil }.count
                let big: String = last.takenBack ? "0 added" : missing > 0 ? "\(missing) to check"
                    : last.left.isEmpty ? "\(last.added) added" : "\(last.left.count) ready"
                MpOverviewCard(cap: "\(importAccountLabel(last.acctId, L.accounts)) statement", big: big,
                               note: last.takenBack ? "Taken back out" : summaryNote(last),
                               selected: wide && sel == nil) { pick(nil) }
                    .rise(0)
                if !last.left.isEmpty {
                    MpGroupHead(title: "Pick a category", sum: missing > 0 ? "\(missing) left" : "done")
                    ForEach(Array(last.left.enumerated()), id: \.offset) { k, r in
                        MpItemCard(icon: r.cat.map { Catalog.emoji($0) } ?? "❓", title: r.name,
                                   sub: r.cat.map { L.categoryName($0) } ?? "Pick a category",
                                   amount: L.money.f(abs(r.row.amount)),
                                   amountColor: r.cat == nil ? Tok.text : Tok.cap,
                                   selected: wide && sel == k) { pick(k) }
                            .rise(min(k + 1, 5))
                    }
                }
                Button("+ Choose another file") { picking = true }
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                    .padding(.top, 4)
                    .accessibilityHint("Adds entries from a bank statement: CSV, Excel or PDF")
            } else {
                dropCard.rise(0)
            }
        }
        .onDrop(of: ImportPage.statementTypes, isTargeted: $dropping) { dropped($0) }
    }

    /// "79 sorted on their own · 2 duplicates skipped"
    private func summaryNote(_ last: ImportRecap.Last) -> String {
        var parts = ["\(last.added) sorted on \(last.added == 1 ? "its" : "their") own"]
        if last.dupes > 0 { parts.append("\(last.dupes) \(last.dupes == 1 ? "duplicate" : "duplicates") skipped") }
        return parts.joined(separator: " · ")
    }

    /// The board's chips for Activity and Import (".gg.navchip"; Import is the open one).
    /// The router gives this page no sibling group, so they sit at the top of the list.
    private var siblingChips: some View {
        HStack(spacing: 8) {
            NavChip(label: "Activity", current: false) { backToActivity(nil) }
            NavChip(label: "Import", current: true) {}
        }
        .padding(.horizontal, wide ? 4 : 2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Activity pages")
    }

    /// Back to Activity when that's where Import was opened from, else Activity in its place.
    /// From an item's page, that page is left first, so Activity takes Import's place.
    private func backToActivity(_ account: String?) {
        withAnimation(Motion.spring) {
            leaveItemPages()
            let p = router.path
            let fromActivity: Bool = {
                guard p.count >= 2 else { return false }
                switch p[p.count - 2] {
                case .activity, .activityItem: return true
                default: return false
                }
            }()
            if account == nil, fromActivity {
                router.back()
            } else {
                router.swap(.activity(account: account))
            }
        }
    }

    /// Before any import: the dashed drop card (22 × 18, centred): 📥 at 26pt, the 16pt title,
    /// the CSV / PDF / Excel tags and Choose a statement. A file dropped on it is imported like
    /// a picked one.
    private var dropCard: some View {
        VStack(spacing: 0) {
            Text("📥").font(.system(size: 26)).frame(height: 34).accessibilityHidden(true)
            Text("Drop a bank statement here").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                Tag("CSV")
                Tag("PDF")
                Tag("Excel")
            }
            .padding(.top, 10)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("CSV, PDF or Excel")
            Button("Choose a statement") { picking = true }
                .buttonStyle(FlowPillStyle(height: 46, fontSize: 15, hPad: 22, kind: .primary))
                .accessibilityHint("Adds entries from a bank statement: CSV, Excel or PDF")
                .padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22).padding(.horizontal, 18)
        .background { ImpDashedCard(lit: dropping) }
        .padding(.bottom, 10)
    }

    // MARK: Details

    /// The open Duo's right side.
    private func detailPane(_ L: Ledger, _ last: ImportRecap.Last?) -> some View {
        let line: ImportRow? = {
            guard let k = sel, let left = last?.left, k < left.count else { return nil }
            return left[k]
        }()
        return VStack(alignment: .leading, spacing: 12) {
            if let last, let k = sel, let r = line {
                lineDetail(L, last, k, r)
            } else if let last {
                statementDetail(L, last)
            } else {
                startDetail(L)
            }
        }
    }

    @ViewBuilder
    private func statementDetail(_ L: Ledger, _ last: ImportRecap.Last) -> some View {
        if last.left.isEmpty {
            doneCard(L, last).rise(0)
            statementCard(L, last, opens: false).rise(1)
            // What the statement page showed before the done card: lines found, sorted on its own.
            statementFacts(last).rise(1)
        } else {
            statementHead(L, last).rise(0)
        }
        switchesCard.rise(2)
        statementButtons(last).rise(3)
    }

    /// "83 entries found · 79 sorted on their own" (12pt soft, under the statement card).
    private func statementFacts(_ last: ImportRecap.Last) -> some View {
        let sorted: Int = last.takenBack ? 0 : last.added
        let found: String = "\(last.rows) \(last.rows == 1 ? "entry" : "entries") found"
        let own: String = "\(sorted) sorted on \(sorted == 1 ? "its" : "their") own"
        return Text(found + " · " + own)
            .font(.geist(12))
            .foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18)
            .padding(.top, -4)
    }

    /// While lines wait for a category: the statement, "2 to check" and what was sorted.
    private func statementHead(_ L: Ledger, _ last: ImportRecap.Last) -> some View {
        let missing = last.left.filter { $0.cat == nil }.count
        let ready = missing == 0
        let rowsWord = last.rows == 1 ? "entry" : "entries"
        let big: String = last.takenBack ? "0 added" : !ready ? "\(missing) to check"
            : last.left.isEmpty ? "\(last.added) added" : "\(last.left.count) \(last.left.count == 1 ? "entry" : "entries")"
        let bigCap: String = last.takenBack ? "Taken back out"
            : !ready ? "Almost ready" : last.left.isEmpty ? "Added to Activity" : "Ready to add"
        return MpHeadCard(icon: "📥", title: "\(importAccountLabel(last.acctId, L.accounts)) statement",
                   sub: "\(DateKit.monthName(last.month)), \(last.rows) \(rowsWord) found",
                   bigCap: bigCap,
                   big: big, bigColor: ready && !last.takenBack ? Tok.cap : Tok.text,
                   facts: [MpFact(label: "Sorted on its own", value: "\(last.takenBack ? 0 : last.added)"),
                           MpFact(label: "Skipped as duplicates", value: "\(last.dupes)")])
    }

    /// Add (dimmed until each line has a category), See in Activity, or, once taken back out,
    /// Choose another file.
    private func statementButtons(_ last: ImportRecap.Last) -> some View {
        let missing = last.left.filter { $0.cat == nil }.count
        return FlowRow(spacing: 8) {
            if last.takenBack {
                // Fix28Undo: nothing of it is in Activity any more; another file starts again.
                Button("Choose another file") { picking = true }
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
            } else if last.left.isEmpty {
                Button("See in Activity") { backToActivity(last.acctId) }
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
            } else {
                let n = last.left.count
                let title = missing > 0
                    ? "Pick \(missing) \(missing == 1 ? "category" : "categories") first"
                    : "Add \(n) \(n == 1 ? "entry" : "entries")"
                Button(title) { if missing == 0 { addLeft() } }
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18, kind: missing == 0 ? .primary : .glass))
                    .opacity(missing > 0 ? 0.55 : 1)
                    .accessibilityAddTraits(missing > 0 ? .isStaticText : [])
            }
        }
    }

    // MARK: Done (Fix28Undo)

    /// "42" (120pt), "entries added" and tiles for the five biggest categories it added (54pt,
    /// 18 corners); after Undo "0" and "Taken back out", the tiles faded.
    private func doneCard(_ L: Ledger, _ last: ImportRecap.Last) -> some View {
        let n: Int = last.takenBack ? 0 : last.added
        let words: String = last.takenBack ? "Taken back out" : (n == 1 ? "entry added" : "entries added")
        let cats: [String] = last.biggest(5)
        let names: String = cats.map { (c: String) -> String in L.categoryName(c) }.joined(separator: ", ")
        return VStack(spacing: 0) {
            Text("\(n)")
                .font(.geist(120, .semibold))
                .tracking(em: -0.06, size: 120)
                .foregroundStyle(Tok.text)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(.vertical, -10)
                .contentTransition(.numericText())
            Text(words)
                .font(.geist(16))
                .foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .padding(.top, 14)
            if !cats.isEmpty {
                HStack(spacing: 8) {
                    ForEach(cats, id: \.self) { (c: String) in
                        ImpCatTile(emoji: Catalog.emoji(c))
                    }
                }
                .frame(maxWidth: .infinity)
                .opacity(last.takenBack ? 0.4 : 1)
                .padding(.top, 20)
                .padding(.bottom, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(last.takenBack ? "Was in " + names : "Mostly " + names)
            }
        }
        .frame(maxWidth: .infinity)
        .glassCard(vertical: 32, horizontal: 24)
        .accessibilityElement(children: .combine)
        .animation(Motion.pick(reduce, Motion.spring), value: last.takenBack)
    }

    /// The statement and its spending, then the lines left out as already logged (".jl" rows,
    /// 58 high, 38pt tiles). From the list, the statement's row opens its details.
    private func statementCard(_ L: Ledger, _ last: ImportRecap.Last, opens: Bool) -> some View {
        let title: String = "\(DateKit.monthName(last.month)) statement"
        let account: String = importAccountLabel(last.acctId, L.accounts)
        let total: String = L.money.num(last.spent)
        let dupes: Int = last.dupes
        let statement = ImpDoneRow(icon: "📄", tint: 0xBDEFD9, title: title, sub: account, value: total,
                                   label: "\(title), \(account), \(L.money.f(last.spent)) spent")
        return VStack(spacing: 0) {
            if opens {
                Button { pick(nil) } label: { statement }
                    .buttonStyle(PressStyle(scale: 0.98))
                    .accessibilityHint("Shows the statement's details")
            } else {
                statement
            }
            Rectangle().fill(Tok.stroke).frame(height: 1).accessibilityHidden(true)
            ImpDoneRow(icon: "👯", tint: 0xF3E9C6, title: "Already logged", sub: "Left out", value: "\(dupes)",
                       label: "Already logged: \(dupes) left out as duplicates")
        }
        .glassCard(vertical: 6, horizontal: 18)
    }

    /// One waiting line: its amount, and the categories to pick from (lit once picked).
    @ViewBuilder
    private func lineDetail(_ L: Ledger, _ last: ImportRecap.Last, _ k: Int, _ r: ImportRow) -> some View {
        let date: String = r.row.date.isEmpty ? "" : DateKit.dayLabel(r.row.date) + " · "
        MpHeadCard(icon: r.cat.map { Catalog.emoji($0) } ?? "❓", title: r.name,
                   sub: date + importAccountLabel(last.acctId, L.accounts),
                   bigCap: "Amount", big: L.money.f(abs(r.row.amount)))
            .rise(0)
        let best: [String] = guesses(L, r)
        VStack(alignment: .leading, spacing: 0) {
            Cap("Which category?")
            if !best.isEmpty {
                Text("Best guesses").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 12)
                FlowRow(spacing: 8) {
                    ForEach(best, id: \.self) { (c: String) in
                        Chip(Catalog.emoji(c) + " " + L.categoryName(c), on: r.cat == c) { setLeft(k, c) }
                    }
                }
                .padding(.top, 8)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Best guesses for \(r.name)")
                Text("All").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 16)
            }
            FlowRow(spacing: 8) {
                ForEach(L.rows) { c in
                    Chip(c.name, on: r.cat == c.id, compact: true) { setLeft(k, c.id) }
                }
                Chip("Other", on: r.cat == "other", compact: true) { setLeft(k, "other") }
            }
            .padding(.top, best.isEmpty ? 12 : 8)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(best.isEmpty ? "Category for \(r.name)" : "All categories for \(r.name)")
            Text(r.cat == nil ? "Pick one and Twofold learns it." : "Next time, Twofold sorts this one on its own.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
        }
        .glassCard()
        .rise(1)
    }

    /// "Which category?": the three best guesses for a line, from the rules Twofold already has:
    /// Log spending's place match (an earlier spend of the same name, or a Just in rule), the
    /// import's own history and keyword rules, and the well-known names; then, to make three, the
    /// categories used most. Only categories the household has.
    private func guesses(_ L: Ledger, _ r: ImportRow) -> [String] {
        let ids: [String] = L.rows.map(\.id)
        let catIds: Set<String> = Set(ids)
        let has: (String) -> Bool = { (c: String) -> Bool in catIds.contains(c) }
        var out: [String] = []
        func add(_ c: String?) {
            guard let c, has(c), !out.contains(c), out.count < 3 else { return }
            out.append(c)
        }
        let place: PlaceHit? = PlaceMatch.find(r.name, in: L.tx, rules: L.household.autoCats, jars: catIds, accounts: [])
        add(place?.cat)
        let history: [String: String] = StmtCategory.historyIndex(L.tx, has: has)
        add(StmtCategory.suggest(raw: r.row.desc, name: r.name, history: history, has: has)?.cat)
        add(AutoLog.guess(r.name))
        add(AutoLog.guess(r.row.desc))
        guard out.count < 3 else { return out }
        var counts: [String: Int] = [:]
        for t in L.tx where t.type == .expense && has(t.cat) {
            counts[t.cat, default: 0] += 1
        }
        let rank: [String: Int] = Dictionary(ids.enumerated().map { (p: (offset: Int, element: String)) -> (String, Int) in (p.element, p.offset) },
                                             uniquingKeysWith: { (a: Int, _: Int) -> Int in a })
        let used: [String] = ids.filter { (c: String) -> Bool in (counts[c] ?? 0) > 0 }.sorted { (a: String, b: String) -> Bool in
            let ca: Int = counts[a] ?? 0
            let cb: Int = counts[b] ?? 0
            if ca != cb { return ca > cb }
            return (rank[a] ?? 0) < (rank[b] ?? 0)
        }
        for c in used { add(c) }
        return out
    }

    /// Before any import: what Import does, the switches, and Choose a statement.
    @ViewBuilder
    private func startDetail(_ L: Ledger) -> some View {
        MpHeadCard(icon: "📥", title: "Bank statements", sub: "CSV, PDF or Excel, from any bank",
                   bigCap: "For", big: acct.isEmpty ? "Any account" : importAccountLabel(acct, L.accounts))
            .rise(0)
        switchesCard.rise(1)
        Button("Choose a statement") { picking = true }
            .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18, kind: .primary))
            .rise(2)
    }

    /// "While importing": the two switches (".card" 12 × 18).
    private var switchesCard: some View {
        MpRowsCard(title: "While importing") {
            SwitchRow(title: "Auto-sort into categories", sub: "Learns from what you fix", isOn: $autoSort, first: true)
            SwitchRow(title: "Skip duplicates", sub: "Same amount, date and place", isOn: $skipDuplicates)
        }
    }

    // MARK: Last import actions

    private func setLeft(_ k: Int, _ cat: String) {
        guard var last = recap.last, k < last.left.count else { return }
        last.left[k].cat = cat
        last.left[k].catHow = "user"
        last.left[k].on = true
        if last.left[k].status == .needsCat {
            last.left[k].status = .new
            last.left[k].note = ""
        }
        withAnimation(Motion.fade) { recap.last = last }
    }

    /// Adds the waiting lines; Undo import then takes back the whole import with them.
    private func addLeft() {
        guard var last = recap.last, !last.left.isEmpty, last.left.allSatisfy({ $0.cat != nil }) else { return }
        let entries = last.left.map { ImportPlanner.entry($0, acctId: last.acctId) }
        let u = store.importEntries(entries)
        let merged = ImportUndo(txIds: last.undo.txIds + u.txIds, bills: last.undo.bills + u.bills)
        router.imported(merged, store)
        last.undo = merged
        last.added += entries.count
        last.out.merge(ImportRecap.byCategory(entries), uniquingKeysWith: +)
        last.left = []
        sel = nil
        withAnimation(Motion.spring) { recap.last = last }
        addedTick += 1
    }

    // MARK: Picking the file

    /// Starts on the account Activity was showing when it was opened from one account;
    /// otherwise the import asks which account first.
    private func seed() {
        guard !seeded, let L = store.ledger() else { return }
        seeded = true
        if let item, item >= 0, let left = recap.last?.left, item < left.count {
            openedLine = Self.key(left[item])
        }
        let usable = Set(L.accounts.filter { $0.type != .invest }.map(\.id))
        // An item's page sits on the list: look under the list.
        var path = router.path
        while case .importItem? = path.last { path.removeLast() }
        // Opened from one account's Activity (its list or its month's page): that account.
        if path.count >= 2 {
            switch path[path.count - 2] {
            case .activity(let a?), .activityItem(let a?, _, _):
                if usable.contains(a) { acct = a }
            default:
                break
            }
        }
    }

    /// "Choose another file" on a file that couldn't be read: open the picker again.
    private func reopenPicker() {
        guard recap.pickAgain else { return }
        recap.pickAgain = false
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            picking = true
        }
    }

    /// Reads the picked file (inside its security scope) and opens the import flow.
    private func picked(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let e):
            if (e as? CocoaError)?.code != .userCancelled { store.error = e.localizedDescription }
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                // Let the file picker finish closing before the import screen opens.
                start(data, name: url.lastPathComponent, delay: 350)
            } catch {
                store.error = "That file couldn’t be opened (\(error.localizedDescription))."
            }
        }
    }

    /// A statement dropped on the list.
    private func dropped(_ providers: [NSItemProvider]) -> Bool {
        let types = ImportPage.statementTypes
        guard let p = providers.first,
              let type = p.registeredContentTypes.first(where: { t in types.contains { t.conforms(to: $0) } })
        else { return false }
        var name = p.suggestedName ?? "statement"
        if (name as NSString).pathExtension.isEmpty, let ext = type.preferredFilenameExtension {
            name += "." + ext
        }
        let fileName = name
        _ = p.loadDataRepresentation(for: type) { data, error in
            Task { @MainActor in
                if let data {
                    start(data, name: fileName, delay: 0)
                } else {
                    store.error = "That file couldn’t be opened (\(error?.localizedDescription ?? "no data"))."
                }
            }
        }
        return true
    }

    private func start(_ data: Data, name: String, delay: Int) {
        guard data.count <= StmtFile.maxBytes else {
            store.error = "That file is too big for a statement (over 40 MB)."
            return
        }
        let next = ImportJob(name: name, data: data, account: acct.isEmpty ? nil : acct,
                             autoSort: autoSort, skipDuplicates: skipDuplicates)
        Task {
            if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
            job = next
        }
    }
}

/// The drop card's glass (".card" with border-style: dashed): the card's gradient, frost and
/// shadows, with a 1pt dashed edge instead of the solid one; the caption colour while a file
/// is held over it.
private struct ImpDashedCard: View {
    var lit: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid

    var body: some View {
        let paper = scheme == .light
        // Night: inset 0 1px 0 rgba(255,255,255,.1), 0 16px 34px -22px rgba(0,0,0,.8)
        // Paper: inset 0 1px 0 #fff, 0 10px 28px -18px rgba(22,32,27,.35)
        let shadows: [BoxShadow] = paper
            ? [.inner(.white, y: 1), BoxShadow(Color(hex: 0x16201B, opacity: 0.35), y: 10, blur: 28, spread: -18)]
            : [.inner(Color.white.opacity(0.1), y: 1), BoxShadow(Color.black.opacity(0.8), y: 16, blur: 34, spread: -22)]
        BoxSurface(shape: .rounded(34), shadows: shadows) {
            if solid {
                Tok.cardSolid
            } else {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial).opacity(paper ? 0.5 : 0.28)
                    Tok.cardGradient
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .circular)
                .inset(by: lit ? 0.75 : 0.5)
                .stroke(lit ? Tok.cap : Tok.cardBorder, style: StrokeStyle(lineWidth: lit ? 1.5 : 1, dash: [3, 3]))
        }
        .animation(.easeOut(duration: 0.2), value: lit)
    }
}

/// A tile on the done card (".fly i"): the category's emoji at 26pt on soft glass, 54pt square
/// with 18 corners, smaller when five don't fit the card.
private struct ImpCatTile: View {
    var emoji: String

    var body: some View {
        Text(emoji)
            .font(.system(size: 26))
            .frame(maxWidth: 54, maxHeight: 54)
            .aspectRatio(1, contentMode: .fit)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Tok.stroke, lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

/// A row on the done card's statement card (".jl"): a 38pt tile (13 corners, its own soft
/// colour) with the emoji at 19pt, the 15pt 500 name over a 12pt note, the 15pt 500 figure on
/// the right; at least 58 high.
private struct ImpDoneRow: View {
    var icon: String
    var tint: UInt32
    var title: String
    var sub: String
    var value: String
    var label: String

    var body: some View {
        HStack(spacing: 12) {
            Text(icon)
                .font(.system(size: 19))
                .frame(width: 38, height: 38)
                .background {
                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: tint))
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(value)
                .font(.geist(15, .medium))
                .foregroundStyle(Tok.text)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(minHeight: 58)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
