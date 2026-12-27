import SwiftUI

// Budget › Parents' rent: your parents' 12 monthly cheques, on a page and with a set-up of their
// own (apart from your own rent's Rent jar page, `RentJarView`).
//
// The numbers are `RentJar` (Model/RentJar.swift): a bill (`Household.parentsBill`) whose month is
// paid as the bill is marked paid, in books of 12 from `parentsFrom`. Each cheque can be paid from
// the bill's day to `parentsDayTo` (the 1st to the 3rd, say) and is late only after that. The
// category that is their rent (`Household.parentsCat`, else the bill's own) is never a jar, and
// what's in it counts once, with the cheques.
//
// Open Duo: the Rent25 frame (`Way25Panes`): the left pane, up to the hinge, has the title, the
// caption naming where Back goes (Budget, Plan ahead or Rent jar) and the status pill, then the
// card with the 12 cheques (4 across) and this month's cheque with hold to Pay. The right pane:
// when it's paid and what's next, what counts as their rent (and anything logged in it by hand),
// and Change parents' rent. Folded (rail) and upright (bottom bar): one column in the same order;
// upright shows Back beside the title and the 12 cheques 6 across. Not set up, a set-up card.

/// Budget › Parents' rent.
@MainActor
struct ParentsRentView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.railShown) private var railShown
    @State private var setup = false

    /// Upright (bottom bar): the 12 cheques go 6 across.
    private var upright: Bool { !router.isWide && !railShown }

    /// Entries logged by hand shown on the page; the rest are in Activity.
    private static let handShown = 5

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
            } else {
                Color.clear
            }
        }
        .sheet(isPresented: $setup) {
            ParentsSetupSheet().environment(store).environment(router)
        }
    }

    private func page(_ L: Ledger) -> some View {
        let cards: RentCards = RentJar.cards(L)
        let book: ParentsBook? = cards.parents
        return Way25Panes(title: "Parents' rent", cap: router.titleUnder(.rentParents, or: "Budget")) {
            if book != nil { statusPill(L, cards) }
        } left: {
            if let b = book {
                bookCard(L, cards, b).rise(0)
            } else {
                setupCard.rise(0)
            }
        } right: {
            if let b = book {
                whenCard(L, cards, b).rise(1)
                countedCard(L, b).rise(2)
                GlowButton("Change parents' rent", kind: .outline, compact: true) { setup = true }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityHint("The bill, the first of the 12 cheques, the days it can be paid and its category")
            } else {
                howCard.rise(1)
            }
        }
        // Green while it's paid or still in time, amber once this month's is late.
        .environment(\.pageGlow, cards.parentsLate ? PageGlow.rentBehind : PageGlow.rentOnTrack)
    }

    // MARK: Words

    /// "Feb 1"
    private func day(_ iso: String) -> String { RentJar.shortDay(iso) }

    /// "Feb"
    private func month(_ ym: String) -> String { DateKit.monthName(ym, short: true) }

    /// This month's state in a few words, and whether it's fine (✓) or wants doing (!).
    private func state(_ L: Ledger, _ c: RentCards) -> (text: String, ok: Bool) {
        let name: String = DateKit.monthName(c.month)
        if c.parentsPaid { return (text: "\(name) paid", ok: true) }
        if c.parentsLate { return (text: "\(name) late", ok: false) }
        guard let due = c.due, let by = c.payBy else { return (text: "Nothing due this month", ok: true) }
        if by == L.todayIso { return (text: "Due today", ok: false) }
        if due <= L.todayIso { return (text: "Due by \(day(by))", ok: false) }
        return (text: "On track", ok: true)
    }

    private func statusPill(_ L: Ledger, _ c: RentCards) -> some View {
        let s = state(L, c)
        return Way25Pill(text: s.text, ok: s.ok)
    }

    // MARK: Left pane

    /// The bill's card (".card" 18 × 16): 🏡, its name (17pt semibold) over "2,000 a month ·
    /// between the 1st and the 3rd", "4 of 12"; the 12 cheques (4 across, 6 upright, 8 apart, 64
    /// tall); this month's cheque.
    private func bookCard(_ L: Ledger, _ cards: RentCards, _ b: ParentsBook) -> some View {
        let m = L.money
        let cols = upright ? 6 : 4
        let grid: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: cols)
        let when: String = RentJar.between(from: b.from, to: b.to)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("🏡").font(.system(size: 30)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.bill.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(2).minimumScaleFactor(0.85)
                    Text("\(m.num(b.bill.amt)) a month · \(when)").font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(b.bill.name), \(m.f(b.bill.amt)) a month, paid \(when)")
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(b.count)").font(.geist(24, .semibold))
                        .contentTransition(.numericText())
                    Text(" of 12").font(.geist(15, .medium)).foregroundStyle(Tok.sub)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(b.count) of 12 paid")
            }
            LazyVGrid(columns: grid, spacing: 8) {
                ForEach(Array(b.months.enumerated()), id: \.element) { k, ym in
                    leaf(L, b, k, ym)
                }
            }
            .padding(.top, 14)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Parents' rent, 12 monthly cheques")
            thisMonth(L, cards, b)
                .padding(.top, 16)
        }
        .padding(.vertical, 18).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    private func leaf(_ L: Ledger, _ b: ParentsBook, _ k: Int, _ ym: String) -> some View {
        let paid = b.paid[k]
        let kind: Way25LeafKind = paid ? .done : (k == b.nextIndex ? .next : .later)
        let word: String = paid ? "paid" : (kind == .next ? "next" : "later")
        return Way25Leaf(kind: kind, title: month(ym), height: 64)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cheque \(k + 1) of 12, \(DateKit.monthName(ym)), \(L.money.f(b.bill.amt)), \(word)")
    }

    /// This month's cheque: "December's cheque" over "Cheque 4 of 12 · AED 2,000 · pay Dec 1–3"
    /// (or paid, and the next one; late, by when it was due), with ✓ Paid, or Pay (hold, as on
    /// Budget's checklist, with its Undo) while it isn't. A cheque missed before this month is said
    /// plainly ("October's cheque not paid"), never called "next".
    private func thisMonth(_ L: Ledger, _ cards: RentCards, _ b: ParentsBook) -> some View {
        let m = L.money
        let row: BillRow? = L.billRows.first { $0.bill.id == b.bill.id }
        let n: Int = cards.parentsNumber ?? 1
        let name: String = DateKit.monthName(cards.month)
        let paid: Bool = cards.parentsPaid
        let amount: Double = row?.planned ?? b.bill.amt
        let cur: Int? = b.months.firstIndex(of: cards.month)
        let after: Int? = b.months.indices.first { (i: Int) -> Bool in !b.paid[i] && i > (cur ?? -1) }
        let nextLine: String = after.map { (i: Int) -> String in
            " · next, cheque \(i + 1) in \(DateKit.monthName(b.months[i]))"
        } ?? ""
        let missed: [Int] = cur.map { (c: Int) -> [Int] in (0..<c).filter { !b.paid[$0] } } ?? []
        var missedLine: String = ""
        if let first = missed.first {
            let firstName: String = DateKit.monthName(b.months[first])
            let more: Int = missed.count - 1
            missedLine = more == 0 ? ". \(firstName)'s cheque not paid"
                : ". \(firstName)'s and \(more) more " + (more == 1 ? "cheque" : "cheques") + " not paid"
        }
        let due: String = dueWords(L, cards)
        let paidSub: String = "Cheque \(n) of 12 paid" + nextLine + missedLine
        let dueSub: String = "Cheque \(n) of 12 · \(m.f(amount))" + due + missedLine
        let sub: String = paid ? paidSub : dueSub
        let spoken: String = "\(name)'s cheque to your parents, " + sub
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(name)'s cheque").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(sub).font(.geist(12)).foregroundStyle(cards.parentsLate ? Tok.hot : Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            if paid {
                Way25Pill(text: "Paid", ok: true)
            } else if let r = row {
                HoldButton("Pay", doneTitle: "Paid", done: false, holdingTitle: "Keep holding", full: true,
                           voiceLabel: "Pay \(name)'s cheque to your parents, \(m.f(amount))", height: 44, fontSize: 14, hPad: 14,
                           onConfirm: { BillPayKit.pay(r, L, store, router) })
                    .frame(minWidth: 96)
                    .fixedSize()
                    .accessibilityHint("Logs the payment from your main account")
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// " · pay Dec 1–3", " · due by Dec 3", " · due today, its last day", " · late, it was due by
    /// Dec 3"; "" when it isn't due this month.
    private func dueWords(_ L: Ledger, _ c: RentCards) -> String {
        guard let due = c.due, let by = c.payBy else { return "" }
        if c.parentsLate { return " · late, it was due by \(day(by))" }
        if by == L.todayIso { return " · due today, its last day" }
        if due <= L.todayIso { return " · due by \(day(by))" }
        if by == due { return " · due \(day(due))" }
        let last: Int = Int(by.suffix(2)) ?? 0
        return " · pay \(day(due))–\(last)"
    }

    /// Nothing picked yet.
    private var setupCard: some View {
        EmptyState(icon: "🏡", title: "Parents' rent by cheque?",
                   text: "Pick the bill you pay your parents each month: its 12 cheques, the days it can be paid, and the category that's their rent, so it's never a jar.",
                   action: (label: "Set up parents' rent", run: { setup = true }))
            .glassCard(padding: 22, radius: 34)
    }

    // MARK: Right pane

    /// "Each month": the days it can be paid (and when it's late), and the next cheque.
    private func whenCard(_ L: Ledger, _ c: RentCards, _ b: ParentsBook) -> some View {
        let when: String = RentJar.between(from: b.from, to: b.to)
        let lateFrom: String = b.to >= 28 ? "the day after the \(RentJar.ordinal(b.to))" : "the \(RentJar.ordinal(b.to + 1))"
        let cur: Int? = b.months.firstIndex(of: c.month)
        let next: Int? = b.months.indices.first { (i: Int) -> Bool in !b.paid[i] && i > (cur ?? -1) }
        let nextText: String = next.map { (i: Int) -> String in "Cheque \(i + 1) in \(DateKit.monthName(b.months[i]))" }
            ?? (b.nextIndex == nil ? "All 12 paid in this book" : "The rest of this book is paid")
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Each month")
            line("📅", "Paid \(when)", "Late only from \(lateFrom)")
                .padding(.top, 12)
            line("🧾", nextText, "Next cheque")
                .padding(.top, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// What counts as their rent: the category (never a jar) and, when there are any, the entries
    /// logged in it by hand (tap one to edit it).
    private func countedCard(_ L: Ledger, _ b: ParentsBook) -> some View {
        let h: Household = L.household
        let pc: ParentsCat? = L.parentsCat
        let catName: String = pc.map { L.categoryName($0.id) } ?? "No category"
        let billCat: String = L.categoryName(b.bill.cat)
        let filed: String? = pc.map { (p: ParentsCat) -> String? in
            p.id == b.bill.cat ? nil : "The bill itself is filed under \(billCat); its cheques count here, once."
        } ?? nil
        let hand: [Tx] = L.tx.filter { RentJar.isParentsHand($0, h, cat: pc?.id) }
            .sorted { $0.date == $1.date ? $0.id > $1.id : $0.date > $1.date }
        let shown: [Tx] = Array(hand.prefix(ParentsRentView.handShown))
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Counted as")
            line("🏷️", catName, pc == nil ? "Pick a category in Change parents' rent" : "Never a jar on Budget")
                .padding(.top, 12)
            if let f = filed {
                note(f).padding(.top, 8)
            }
            if !shown.isEmpty {
                Text("Logged by hand").font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                    .padding(.top, 16)
                    .accessibilityAddTraits(.isHeader)
                ForEach(shown) { t in
                    handRow(L, t)
                }
                if hand.count > shown.count {
                    let more: Int = hand.count - shown.count
                    Button { router.open(.activity(account: nil)) } label: {
                        Text("\(more) more in Activity").font(.geist(13, .medium)).foregroundStyle(Tok.text)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Opens Activity")
                }
                note("They count with your parents' rent, once: in a month with a cheque paid, the cheque is that month's rent.")
                    .padding(.top, 6)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// One entry logged by hand: its name over its date, the amount; tap to edit it.
    private func handRow(_ L: Ledger, _ t: Tx) -> some View {
        let m = L.money
        let name: String = t.name.isEmpty ? L.categoryName(t.cat) : t.name
        return Button { router.edit(t) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(DateKit.dateLabel(t.date)).font(.geist(12)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(m.f(t.amt)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(DateKit.dateLabel(t.date)), \(m.f(t.amt)), logged by hand")
        .accessibilityHint("Opens the entry to edit it")
        .accessibilityAddTraits(.isButton)
    }

    /// Not set up: how it works.
    private var howCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("How it works")
            line("🧾", "12 monthly cheques", "Each one paid as the bill is marked paid")
                .padding(.top, 12)
            line("📅", "Any day in its window", "The 1st to the 3rd, say; late only after it")
                .padding(.top, 12)
            line("🏷️", "One category is their rent", "Never a jar, and counted once")
                .padding(.top, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// The emoji (24) and a line (15pt semibold) over its note (12pt), as Rent25's ".flow .f".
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

// MARK: Set-up sheet

/// Parents' rent's own set-up (apart from your own rent's `RentSetupSheet`): the bill, the month of
/// the first of its 12 cheques, the days each cheque can be paid (from the bill's own day, written
/// to the bill field by field, to `parentsDayTo`) and the category that is their rent
/// (`parentsCat`; left out when it's the bill's own, so it follows the bill). Remove takes Parents'
/// rent off Budget; the bill, its paid cheques and the entries stay as they are, and a bill day
/// this sheet moved goes back to what it was (`parentsBillDay`).
///
/// When budget months don't start on the 1st, the first day stays on the same side of the start
/// day as the bill's own day: crossing it would move a budget month's due date into the other
/// calendar month, and the month's paid cheque (`paid.<ym>`) would read wrongly.
@MainActor
struct ParentsSetupSheet: View {
    @Environment(HouseholdStore.self) private var store
    @State private var bill: String?
    @State private var from = ""
    @State private var dayFrom = 1
    @State private var dayTo = 1 + RentJar.parentsGrace
    /// The category picked; nil: the bill's own.
    @State private var cat: String?
    @State private var loaded = false

    var body: some View {
        let L = store.ledger()
        let h: Household? = L?.household
        let bills: [Bill] = (L?.bills ?? []).filter { !$0.sub && $0.debtId == nil }
        let isSet: Bool = !((h?.parentsBill ?? "").isEmpty)
        let remove: (() -> Void)? = isSet ? { removeAll(L) } : nil
        let picked: Bill? = bills.first { $0.id == bill }
        let start: Int = h.map { Period.startDay(of: $0) } ?? 1
        FormSheetFrame(kicker: isSet ? "Change parents' rent" : "Set up parents' rent", title: "Parents' rent",
                       canSave: picked != nil, onSave: { save(L) }, onDelete: remove,
                       deleteMessage: "Parents' rent goes from Budget. The bill, its paid cheques and your entries stay as they are.") {
            FormLabel("The bill")
            note("The bill you pay your parents each month, 12 cheques a year. Add it under Bills first if it isn't there.")
                .padding(.bottom, 8)
            FlowRow(spacing: 8) {
                ForEach(bills) { b in
                    CreamChip(label: b.name, on: bill == b.id) { pick(b, L) }
                }
            }
            if bills.isEmpty {
                note("No bills yet.")
            }
            if let b = picked {
                monthStepper.padding(.top, 14)
                FormLabel("When it can be paid").padding(.top, 22)
                OrdinalDayStepper(label: "From the", day: $dayFrom, range: fromRange(b, h))
                OrdinalDayStepper(label: "Late after the", day: $dayTo, range: dayFrom...31)
                    .padding(.top, 8)
                if start > 1 {
                    note(startNote(b, h, start: start))
                }
                note("Parents' rent: \(RentJar.between(from: dayFrom, to: max(dayFrom, dayTo))). It's late only after the \(RentJar.ordinal(max(dayFrom, dayTo))).")
                FormLabel("Counted as").padding(.top, 22)
                note("The category that is your parents' rent. It's never a jar on Budget, and what's in it, older entries too, counts once, with the cheques.")
                    .padding(.bottom, 8)
                catChips(L, b)
            }
        }
        .presentationDetents([.large])
        .onAppear { load(L) }
        .onChange(of: dayFrom) { _, new in
            if dayTo < new { dayTo = new }
        }
    }

    /// The categories that can be their rent (not pocket money or Subscriptions); the bill's own
    /// says so.
    private func catChips(_ L: Ledger?, _ b: Bill) -> some View {
        let rows: [BudgetRow] = (L?.rows ?? []).filter { $0.group != .personal && RentJar.canBeParentsCat($0.id) }
        let on: String = cat ?? b.cat
        return FlowRow(spacing: 8) {
            ForEach(rows) { r in
                CreamChip(label: r.id == b.cat ? "\(r.name) (the bill's)" : r.name, on: on == r.id) { cat = r.id }
                    .accessibilityValue(on == r.id ? "Picked" : "")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Category that is your parents' rent")
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
    }

    /// The bill's own day before this sheet moved it (`parentsBillDay`), else its day.
    private func baseDay(_ b: Bill, _ h: Household?) -> Int {
        if let h, h.parentsBill == b.id, let d = h.parentsBillDay { return d }
        return b.day
    }

    /// The days the first day can be: any with calendar months; else the same side of the budget
    /// month's start day as the bill's own day.
    private func fromRange(_ b: Bill, _ h: Household?) -> ClosedRange<Int> {
        let start: Int = h.map { Period.startDay(of: $0) } ?? 1
        guard start > 1 else { return 1...31 }
        return baseDay(b, h) < start ? 1...(start - 1) : start...31
    }

    /// "Your budget months start on the 25th, so its first day stays from the 1st to the 24th."
    private func startNote(_ b: Bill, _ h: Household?, start: Int) -> String {
        let r = fromRange(b, h)
        let span: String = "from the \(RentJar.ordinal(r.lowerBound)) to the \(RentJar.ordinal(r.upperBound))"
        return "Your budget months start on the \(RentJar.ordinal(start)), so its first day stays \(span), in the same budget month as before."
    }

    /// "First of the 12 cheques": − Sep 2026 +
    private var monthStepper: some View {
        HStack(spacing: 10) {
            Text("First of the 12 cheques").font(.geist(15)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            RoundButton(icon: "minus", label: "A month earlier", size: 44) { from = DateKit.addMonths(from, -1) }
            Text(DateKit.monthLabel(from, short: true)).font(.geist(16, .medium)).foregroundStyle(Tok.text)
                .frame(minWidth: 84)
            RoundButton(icon: "plus", label: "A month later", size: 44) { from = DateKit.addMonths(from, 1) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("First of the 12 cheques")
        .accessibilityValue(DateKit.monthLabel(from))
        .accessibilityAdjustableAction { dir in
            if dir == .increment { from = DateKit.addMonths(from, 1) } else if dir == .decrement { from = DateKit.addMonths(from, -1) }
        }
    }

    private func pick(_ b: Bill, _ L: Ledger?) {
        let changed: Bool = bill != b.id
        bill = b.id
        if from.count < 7 { from = L?.calendarYm ?? DateKit.ym(Date()) }
        guard changed else { return }
        let days: (from: Int, to: Int)
        if let h = L?.household {
            days = RentJar.parentsDays(h, bill: b)
        } else {
            days = (from: b.day, to: b.day + RentJar.parentsGrace)
        }
        let r: ClosedRange<Int> = fromRange(b, L?.household)
        dayFrom = min(r.upperBound, max(r.lowerBound, days.from))
        dayTo = max(dayFrom, min(31, days.to))
        // A category picked for another bill stays picked; else it's this bill's own.
        if cat == b.cat { cat = nil }
    }

    private func load(_ L: Ledger?) {
        guard !loaded, let L else { return }
        loaded = true
        let h = L.household
        bill = h.parentsBill
        if let b = RentJar.parents(h, bills: L.bills, today: L.todayIso) {
            from = b.months[0]
            dayFrom = b.from
            dayTo = b.to
        } else {
            from = h.parentsFrom.map { String($0.prefix(7)) } ?? L.calendarYm
        }
        if from.count < 7 { from = L.calendarYm }
        cat = L.parentsCat.flatMap { (p: ParentsCat) -> String? in p.chosen ? p.id : nil }
    }

    /// Field by field (`updateHousehold`; the bill's day with `setBillDay`), so what the other
    /// phone set elsewhere stays. Your own rent's fields aren't touched. The bill's own day before
    /// it was first moved is kept (`parentsBillDay`); another bill picked gets its day back.
    private func save(_ L: Ledger?) {
        guard let id = bill, let L, let b = L.bills.first(where: { $0.id == id }) else { return }
        let h: Household = L.household
        var fields: [AnyHashable: Any] = [:]
        var drop: [String] = []
        fields["parentsBill"] = id
        fields["parentsFrom"] = from
        let r: ClosedRange<Int> = fromRange(b, h)
        let first: Int = min(r.upperBound, max(r.lowerBound, dayFrom))
        fields["parentsDayTo"] = max(first, dayTo)
        if let c = cat, c != b.cat {
            fields["parentsCat"] = c
        } else {
            drop.append("parentsCat")
        }
        // The bill picked before gets back the day this sheet gave it.
        let oldId: String? = h.parentsBill
        var original: Int? = oldId == id ? h.parentsBillDay : nil
        if let o = oldId, o != id, let d = h.parentsBillDay, let old = L.bills.first(where: { $0.id == o }), old.day != d {
            store.setBillDay(o, day: d)
        }
        if b.day != first {
            if original == nil { original = b.day }
            store.setBillDay(id, day: first)
        }
        if let d = original, d != first {
            fields["parentsBillDay"] = d
        } else {
            drop.append("parentsBillDay")
        }
        store.updateHousehold(fields)
        store.removeHouseholdFields(drop)
    }

    /// Parents' rent's set-up only: your own rent stays, and the bill keeps everything but a day
    /// this sheet moved, which goes back (`parentsBillDay`).
    private func removeAll(_ L: Ledger?) {
        if let L, let id = L.household.parentsBill, let d = L.household.parentsBillDay,
           let b = L.bills.first(where: { $0.id == id }), b.day != d {
            store.setBillDay(id, day: d)
        }
        store.removeHouseholdFields(["parentsBill", "parentsFrom", "parentsCat", "parentsDayTo", "parentsBillDay"])
    }
}
