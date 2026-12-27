import SwiftUI

/// Budget › Parents’ rent (board MacParents): your parents' twelve monthly cheques, counted with
/// the bills, never a jar (as in PR #43). Numbers: `RentJar.parents` and `RentJar.cards`.
/// - Left: the cheque's amount and its window ("every month, from the 1st to the 3rd"), how
///   many of the 12 are paid; the twelve cheques, 4 across (paid ones with the day they were
///   paid, this month's or the next one lit as cheque paper with its window, the rest dashed;
///   right-click a paid one for its payment).
/// - Right: the month the next cheque is in with its window lit, and Hold to pay this month's
///   cheque (Return works too; once paid, click to undo, and the window's Undo brings the
///   deleted payment back); the set-up rows (from the, late after the, each cheque, the
///   category), each written at once; "With the bills · Never a jar", and anything logged by
///   hand in their category.
/// - Change opens the full set-up (the bill, the first of the 12) in the side panel. Not set up:
///   how it works, and Set up in the side panel.
@MainActor
struct MacParentsRentPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    /// Entries logged by hand shown on the page; the rest are in Activity.
    private static let handShown = 3

    var body: some View {
        if let L = store.ledger() {
            let cards: RentCards = RentJar.cards(L)
            MacScreen(glow: cards.parentsLate ? PageGlow.rentBehind : PageGlow.rentOnTrack, minHeight: 700) {
                MacBKNarrow { narrow in
                    page(L, cards, narrow: narrow)
                }
            }
        }
    }

    @ViewBuilder
    private func page(_ L: Ledger, _ cards: RentCards, narrow: Bool) -> some View {
        let cols: [MacCol] = narrow ? [.flex(1, min: 380), .fixed(290)] : [.flex(1, min: 420), .fixed(340)]
        MacColumns(cols, spacing: narrow ? 12 : MacScreenMetrics.gap) {
            if let b = cards.parents {
                VStack(spacing: 14) {
                    headCard(L, b).rise(0)
                    leaves(L, cards, b).rise(1)
                }
                MacBKFitScroll(alignment: .top) {
                    VStack(spacing: 14) {
                        calendarCard(L, cards, b).rise(1)
                        setupCard(L, b).rise(2)
                        countedCard(L, b).rise(3)
                    }
                }
            } else {
                EmptyState(icon: "🏡", title: "Parents’ rent by cheque?",
                           text: "Pick the bill you pay your parents each month: its 12 cheques, the days it can be paid, and the category that's their rent, so it's never a jar.",
                           action: (label: "Set up parents’ rent", run: { router.open(.parentsSetup) }))
                    .glassCard(padding: 22, radius: 24)
                    .frame(maxHeight: .infinity, alignment: .top)
                howCard.frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    // MARK: Words

    private func day(_ iso: String) -> String { RentJar.shortDay(iso) }

    /// "from the 1st to the 3rd", "on the 1st".
    private func window(_ b: ParentsBook) -> String {
        b.from == b.to ? "on the \(RentJar.ordinal(b.from))" : "from the \(RentJar.ordinal(b.from)) to the \(RentJar.ordinal(b.to))"
    }

    /// This month's state in a few words, for the pill over the calendar.
    private func state(_ L: Ledger, _ c: RentCards) -> (text: String, kind: MacBKPill.Kind) {
        if c.parentsPaid { return (text: "Next", kind: .ice) }
        let name: String = DateKit.monthName(c.month)
        if c.parentsLate { return (text: "! \(name) late", kind: .warn) }
        guard let due = c.due, let by = c.payBy else { return (text: "Nothing due", kind: .ok) }
        if by == L.todayIso { return (text: "! Due today", kind: .warn) }
        if due <= L.todayIso { return (text: "Due by \(day(by))", kind: .warn) }
        return (text: "Next", kind: .ice)
    }

    // MARK: Left

    /// 🏡, the cheque (46pt) over "every month, from the 1st to the 3rd", and "4 of 12 cheques
    /// paid" on the right.
    private func headCard(_ L: Ledger, _ b: ParentsBook) -> some View {
        let m = L.money
        let row: BillRow? = L.billRows.first { $0.bill.id == b.bill.id }
        let amount: Double = row?.planned ?? b.bill.amt
        return HStack(spacing: 18) {
            Text("🏡").font(.system(size: 46)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(m.num(amount)).font(.geist(46, .semibold)).tracking(em: -0.04, size: 46)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text("every month, \(window(b))").font(.geist(13)).foregroundStyle(Tok.sub)
                    .lineLimit(2).minimumScaleFactor(0.85)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(b.bill.name), \(m.f(amount)) every month, paid \(window(b))")
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(b.count)").font(.geist(46, .semibold)).tracking(em: -0.04, size: 46)
                        .contentTransition(.numericText())
                    Text(" of 12").font(.geist(20, .semibold)).foregroundStyle(Tok.sub)
                }
                Text("cheques paid").font(.geist(13)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(b.count) of 12 cheques paid")
        }
        .padding(.vertical, 16).padding(.horizontal, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
        .macAnimation(Motion.spring, value: b.count)
    }

    /// The twelve cheques, 4 across and 3 down, sharing the rest of the column.
    private func leaves(_ L: Ledger, _ c: RentCards, _ b: ParentsBook) -> some View {
        let lit: Int? = litIndex(c, b)
        return VStack(spacing: 12) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { col in
                        leaf(L, b, r * 4 + col, lit: lit)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Parents' rent, 12 monthly cheques")
    }

    /// The cheque that's lit: this month's while it isn't paid, else the next one not paid.
    private func litIndex(_ c: RentCards, _ b: ParentsBook) -> Int? {
        let cur: Int? = b.months.firstIndex(of: c.month)
        if let i = cur, !b.paid[i] { return i }
        let after: Int? = b.months.indices.first { (i: Int) -> Bool in !b.paid[i] && i > (cur ?? -1) }
        return after ?? b.nextIndex
    }

    /// The cheque's payment for `ym`, when there's one.
    private func payment(_ L: Ledger, _ b: ParentsBook, _ ym: String) -> Tx? {
        L.tx.first { $0.id == "bill-\(b.bill.id)-\(ym)" }
    }

    @ViewBuilder
    private func leaf(_ L: Ledger, _ b: ParentsBook, _ k: Int, lit: Int?) -> some View {
        let ym: String = b.months[k]
        let paid: Bool = b.paid[k]
        let kind: MacBKLeafKind = paid ? .done : (k == lit ? .next : .later)
        let pay: Tx? = paid ? payment(L, b, ym) : nil
        let paidOn: Int? = pay.flatMap { Int($0.date.suffix(2)) }
        let small: String? = leafSmall(kind, b, paidOn: paidOn)
        let word: String = leafWord(kind, b, paidOn: paidOn)
        MacBKLeaf(kind: kind, title: DateKit.monthName(ym, short: true), small: small, big: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cheque \(k + 1) of 12, \(DateKit.monthName(ym)), \(L.money.f(b.bill.amt)), \(word)")
            .contextMenu {
                if let t = pay {
                    Button("Show the payment") { router.edit(t) }
                }
                Button("Edit the bill") { router.open(.item(.bill, who: nil, id: b.bill.id)) }
                Button("Change parents’ rent…") { router.open(.parentsSetup) }
            }
    }

    /// "Paid 2", "1 to 3", nothing.
    private func leafSmall(_ kind: MacBKLeafKind, _ b: ParentsBook, paidOn: Int?) -> String? {
        switch kind {
        case .done: return paidOn.map { "Paid \($0)" } ?? "Paid"
        case .next: return b.from == b.to ? "on the \(RentJar.ordinal(b.from))" : "\(b.from) to \(b.to)"
        case .later: return nil
        }
    }

    private func leafWord(_ kind: MacBKLeafKind, _ b: ParentsBook, paidOn: Int?) -> String {
        switch kind {
        case .done: return paidOn.map { "paid on the \(RentJar.ordinal($0))" } ?? "paid"
        case .next: return "next, paid \(window(b))"
        case .later: return "to come"
        }
    }

    // MARK: Right

    /// The month the next cheque is in (its window lit), its state, and Hold to pay this month's
    /// cheque. Once it's paid: "✓ December is paid · click to undo".
    private func calendarCard(_ L: Ledger, _ c: RentCards, _ b: ParentsBook) -> some View {
        let m = L.money
        let row: BillRow? = L.billRows.first { $0.bill.id == b.bill.id }
        let shownYm: String = calendarMonth(c, b)
        let s = state(L, c)
        let amount: Double = row?.planned ?? b.bill.amt
        let name: String = DateKit.monthName(c.month)
        let windowSay: String = "The cheque can be paid \(window(b)) of \(DateKit.monthName(shownYm))"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(DateKit.monthName(shownYm)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MacBKPill(text: s.text, kind: s.kind)
            }
            .accessibilityElement(children: .combine)
            MacBKMonth(ym: shownYm, from: b.from, to: b.to, todayIso: L.todayIso)
                .padding(.top, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(windowSay)
                .accessibilityAddTraits(.isImage)
            Group {
                if let r = row {
                    HoldButton("Hold to pay \(m.num(amount))", doneTitle: "✓ \(name) is paid · click to undo", done: c.parentsPaid,
                               holdingTitle: "Keep holding", kind: .primary, full: true,
                               voiceLabel: "Pay \(name)'s cheque to your parents, \(m.f(amount))", height: 48, fontSize: 15,
                               onConfirm: { store.togglePaid(r, account: L.mainAccountId) },
                               onUndo: { unpay(L, r) })
                        .help(c.parentsPaid ? "Marks \(name)'s cheque not paid" : "Hold, or press Return, to pay \(m.f(amount))")
                        .accessibilityHint(c.parentsPaid ? "Deletes this month's payment, with Undo" : "Logs the payment from your main account")
                } else {
                    Text("No cheque due this budget month.").font(.geist(13)).foregroundStyle(Tok.sub)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
            }
            .padding(.top, 14)
            Text(chequeLine(L, c, b)).font(.geist(12)).foregroundStyle(c.parentsLate ? Tok.hot : Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// Paid with an entry: delete it (the window's Undo brings it back). Marked paid without
    /// one: mark it not paid.
    private func unpay(_ L: Ledger, _ r: BillRow) {
        guard r.isPaid else { return }
        if let t = MacBlend.payment(L, r) {
            router.delete(t, store)
        } else {
            store.togglePaid(r, account: L.mainAccountId)
        }
    }

    /// The month on the calendar: this month's cheque's while it isn't paid, else the next one's.
    private func calendarMonth(_ c: RentCards, _ b: ParentsBook) -> String {
        if !c.parentsPaid { return c.month }
        if let i = litIndex(c, b) { return b.months[i] }
        return DateKit.addMonths(c.month, 1)
    }

    /// "Cheque 4 of 12 · pay Dec 1–3", "Cheque 4 of 12 paid · next, cheque 5 in January", with
    /// any cheque missed before this month said plainly (never called "next").
    private func chequeLine(_ L: Ledger, _ c: RentCards, _ b: ParentsBook) -> String {
        let n: Int = c.parentsNumber ?? 1
        let cur: Int? = b.months.firstIndex(of: c.month)
        let after: Int? = b.months.indices.first { (i: Int) -> Bool in !b.paid[i] && i > (cur ?? -1) }
        let nextLine: String = after.map { (i: Int) -> String in " · next, cheque \(i + 1) in \(DateKit.monthName(b.months[i]))" } ?? ""
        let missed: [Int] = cur.map { (k: Int) -> [Int] in (0..<k).filter { !b.paid[$0] } } ?? []
        var missedLine: String = ""
        if let first = missed.first {
            let firstName: String = DateKit.monthName(b.months[first])
            let more: Int = missed.count - 1
            missedLine = more == 0 ? ". \(firstName)'s cheque not paid"
                : ". \(firstName)'s and \(more) more " + (more == 1 ? "cheque" : "cheques") + " not paid"
        }
        if c.parentsPaid { return "Cheque \(n) of 12 paid" + nextLine + missedLine }
        return "Cheque \(n) of 12" + dueWords(L, c) + missedLine
    }

    private func dueWords(_ L: Ledger, _ c: RentCards) -> String {
        guard let due = c.due, let by = c.payBy else { return "" }
        if c.parentsLate { return " · late, it was due by \(day(by))" }
        if by == L.todayIso { return " · due today, its last day" }
        if due <= L.todayIso { return " · due by \(day(by))" }
        if by == due { return " · due \(day(due))" }
        let last: Int = Int(by.suffix(2)) ?? 0
        return " · pay \(day(due))–\(last)"
    }

    /// "SET UP": from the, late after the (each written to the set-up at once), each cheque (the
    /// bill), the category (never a jar), and Change for the rest.
    private func setupCard(_ L: Ledger, _ b: ParentsBook) -> some View {
        let m = L.money
        let r: ClosedRange<Int> = MacBKParents.fromRange(b.bill, L.household)
        let catId: String? = L.parentsCat?.id
        let catName: String = catId.map { L.categoryName($0) } ?? "Pick one"
        let catEmoji: String = catId.map { Catalog.emoji($0) } ?? "🏷️"
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Cap("Set up")
                Spacer(minLength: 8)
                Button { router.open(.parentsSetup) } label: {
                    Text("Change").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 28).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("The bill, the first of the 12 cheques, the days and the category")
                .accessibilityLabel("Change parents’ rent")
                .accessibilityHint("Opens the set-up in the side panel")
            }
            .padding(.bottom, 4)
            MacBKRow(label: "From the", first: true) {
                MacBKStepper(label: "From the", value: RentJar.ordinal(b.from), say: "the \(RentJar.ordinal(b.from))",
                             less: "A day earlier", more: "A day later",
                             canLess: b.from > r.lowerBound, canMore: b.from < r.upperBound,
                             minus: { MacBKParents.change(store, L, dayFrom: b.from - 1) },
                             plus: { MacBKParents.change(store, L, dayFrom: b.from + 1) })
            }
            MacBKRow(label: "Late after the") {
                MacBKStepper(label: "Late after the", value: RentJar.ordinal(b.to), say: "the \(RentJar.ordinal(b.to))",
                             less: "A day earlier", more: "A day later", canLess: b.to > b.from, canMore: b.to < 31,
                             minus: { MacBKParents.change(store, L, dayTo: b.to - 1) },
                             plus: { MacBKParents.change(store, L, dayTo: b.to + 1) })
            }
            MacBKRow(label: "Each cheque") {
                Button { router.open(.item(.bill, who: nil, id: b.bill.id)) } label: {
                    Text(m.num(b.bill.amt)).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                        .monospacedDigit()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Edit \(b.bill.name)")
                .accessibilityLabel("Each cheque, \(m.f(b.bill.amt))")
                .accessibilityHint("Opens the bill")
            }
            MacBKRow(label: "Category") {
                catMenu(L, b, catId: catId, catName: catName, catEmoji: catEmoji)
            }
        }
        .padding(.top, 14).padding(.horizontal, 18).padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    private func catMenu(_ L: Ledger, _ b: ParentsBook, catId: String?, catName: String, catEmoji: String) -> some View {
        Menu {
            ForEach(MacBKParents.cats(L)) { (c: BudgetRow) in
                Button {
                    let pick: String? = c.id == b.bill.cat ? nil : c.id
                    MacBKParents.change(store, L, cat: .some(pick))
                } label: {
                    Text(catTitle(c, picked: c.id == catId, billCat: b.bill.cat))
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(catEmoji + " " + catName).lineLimit(1)
                LineGlyph(name: "chevron.down", size: 10, weight: 2.4)
            }
            .font(.geist(13, .medium)).foregroundStyle(Tok.ggText)
            .padding(.horizontal, 13).frame(minHeight: 32)
            .background { GlowFill(kind: .glass) }
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("The category that is your parents' rent")
        .accessibilityLabel("Category, \(catName)")
        .accessibilityHint("Pick the category that is your parents' rent. It's never a jar.")
    }

    /// "✓ 🏡 Parents’ rent (the bill's)".
    private func catTitle(_ c: BudgetRow, picked: Bool, billCat: String) -> String {
        let tick: String = picked ? "✓ " : ""
        let own: String = c.id == billCat ? " (the bill's)" : ""
        return tick + Catalog.emoji(c.id) + " " + c.name + own
    }

    /// "🧾 ✓ With the bills · 🫙 Never a jar", the category's note, and anything logged by hand in
    /// it (click one to edit it).
    private func countedCard(_ L: Ledger, _ b: ParentsBook) -> some View {
        let h: Household = L.household
        let pc: ParentsCat? = L.parentsCat
        let billCat: String = L.categoryName(b.bill.cat)
        var filed: String? = nil
        if let p = pc, p.id != b.bill.cat {
            filed = "The bill itself is filed under \(billCat); its cheques count in \(L.categoryName(p.id)), once."
        }
        let hand: [Tx] = L.tx.filter { RentJar.isParentsHand($0, h, cat: pc?.id) }
            .sorted { $0.date == $1.date ? $0.id > $1.id : $0.date > $1.date }
        let shown: [Tx] = Array(hand.prefix(MacParentsRentPage.handShown))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text("🧾").font(.system(size: 26))
                    MacBKTick()
                }
                .accessibilityHidden(true)
                Text("With the bills").font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                Text("🫙").font(.system(size: 26)).opacity(0.45).accessibilityHidden(true)
                Text("Never a jar").font(.geist(13, .semibold)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Counted with the bills, never a jar on Budget")
            if pc == nil {
                note("Pick its category under Set up.").padding(.top, 10)
            } else if let f = filed {
                note(f).padding(.top, 10)
            }
            if !shown.isEmpty {
                Text("Logged by hand").font(.geist(12, .medium)).foregroundStyle(Tok.sub)
                    .padding(.top, 14)
                    .accessibilityAddTraits(.isHeader)
                ForEach(shown) { t in handRow(L, t) }
                if hand.count > shown.count {
                    Button {
                        MacActivityState.shared.reset()
                        if let c = pc?.id { MacActivityState.shared.cat = c }
                        router.go(.activity)
                    } label: {
                        Text("\(hand.count - shown.count) more in Activity").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Opens Activity")
                }
                note("They count with your parents' rent, once: in a month with a cheque paid, the cheque is that month's rent.")
                    .padding(.top, 6)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    private func handRow(_ L: Ledger, _ t: Tx) -> some View {
        let m = L.money
        let name: String = t.name.isEmpty ? L.categoryName(t.cat) : t.name
        return Button { router.edit(t) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.geist(14, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(DateKit.dateLabel(t.date)).font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(m.f(t.amt)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macHover(radius: 12, inset: 6)
        .contextMenu {
            Button("Edit") { router.edit(t) }
            Button("Delete", role: .destructive) { router.delete(t, store) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(DateKit.dateLabel(t.date)), \(m.f(t.amt)), logged by hand")
        .accessibilityHint("Opens the entry to edit it")
        .accessibilityAddTraits(.isButton)
    }

    /// Not set up: how it works.
    private var howCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap("How it works")
            line("🧾", "12 monthly cheques", "Each one paid as the bill is marked paid")
            line("📅", "Any day in its window", "The 1st to the 3rd, say; late only after it")
            line("🏷️", "One category is their rent", "Never a jar, and counted once")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    private func line(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(icon).font(.system(size: 24)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(sub)")
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
    }
}
