import SwiftUI

/// Plan ahead › Bills & subscriptions (Duo5SplitBills; folded and upright as Fold5Split /
/// Up5Split): the list on the left, the details on the right.
/// The list: what's still to pay this month (how many are paid, what's next), then the bills
/// still to pay as glass cards: Overdue, This week, Later in the month, and the subscriptions
/// with when each renews; "+ Add a bill". Touch and hold a bill for Edit, Mark paid / unpaid
/// and Delete (confirmed).
/// The details: the month (still to pay, paid so far, what's next); Pick a day (the days with
/// bills still due; the picked day's bills under the chips, Hold to mark them paid, tap Paid to
/// undo); the bills already paid (tap one for its details); and the month calendar, where any
/// day can be picked (`router.billDay`, shared with the chips). A bill: when it's due and what
/// it costs, Hold to pay (logs the payment; tap Paid to undo), how it repeats and its status
/// (a subscription what it costs a year), the months before, Edit and Delete.
/// Open Duo: a tap shows the bill on the right (tap it again for the month). Folded and
/// upright (Fold5Split): a tap opens the details in place of the list, with Back to the list.
@MainActor
struct BillsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The bill whose details show (nil: the month).
    @State private var selected: String?
    @State private var deleting: Bill?
    /// Folded and upright: the details are open in place of the list.
    @State private var narrowOpen = false

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            Group {
                if !wide && narrowOpen {
                    MSNarrowDetail(cap: "Bills & subscriptions", line: detailLine(L), back: { closeDetail() }) {
                        details(L)
                    }
                    .transition(.opacity)
                } else {
                    SplitPage(title: "Bills & subscriptions", cap: "Plan ahead", route: .bills, note: headNote(L), spacing: 0) {
                        list(L)
                    } detail: {
                        if wide { details(L) }
                    }
                }
            }
            .confirmationDialog("Delete \(deleting?.name ?? "this bill")?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { b in
                Button("Delete", role: .destructive) {
                    if selected == b.id { selected = nil }
                    store.deleteBill(b.id)
                }
            } message: { _ in
                Text("Payments already logged stay in Activity.")
            }
        }
    }

    /// Folded: what the details show, under the page's caption.
    private func detailLine(_ L: Ledger) -> String {
        selected.flatMap { id in L.billRows.first { $0.bill.id == id }?.bill.name } ?? "Overview"
    }

    /// "13 bills, 3 subscriptions".
    private func headNote(_ L: Ledger) -> String {
        let live: [Bill] = L.bills.filter { !L.billEnded($0) }
        if live.isEmpty { return "No bills yet" }
        let subs: Int = live.filter(\.sub).count
        return MSKit.count(live.count - subs, "bill") + ", " + MSKit.count(subs, "subscription")
    }

    // MARK: List

    @ViewBuilder
    private func list(_ L: Ledger) -> some View {
        if L.bills.isEmpty {
            BillsEmptyCard { router.form = .bill(nil) }.rise(0)
        } else {
            let rows: [BillRow] = L.billRows
            let unpaid: [BillRow] = rows.filter { !$0.isPaid && !$0.bill.sub }
            let late: [BillRow] = unpaid.filter { $0.due < L.todayIso }
            let week: [BillRow] = unpaid.filter { $0.due >= L.todayIso && L.daysUntil($0.due) <= 7 }
            let later: [BillRow] = unpaid.filter { L.daysUntil($0.due) > 7 }
            let subs: [BillRow] = rows.filter(\.bill.sub).sorted { renewal($0.bill, L).iso < renewal($1.bill, L).iso }
            MSOverviewCard(cap: "Still to pay in \(L.monthName)", big: L.money.f(L.unpaidTotal), note: overviewNote(L),
                           on: selected == nil) {
                pick(nil)
            }
            .rise(0)
            group("Overdue", late, L)
            group("This week", week, L)
            group("Later in \(L.monthName)", later, L)
            group("Subscriptions", subs, L)
            GlowButton("+ Add a bill", compact: true, height: 44, fontSize: 14, hPad: 18) { router.form = .bill(nil) }
                .padding(.top, 4)
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ rows: [BillRow], _ L: Ledger) -> some View {
        if !rows.isEmpty {
            MSGroupHead(title: title, sum: L.money.f(rows.reduce(0.0) { $0 + $1.bill.amt }))
            ForEach(rows) { r in billCard(r, L) }
        }
    }

    /// "3 paid · next is Internet on Dec 14" (with "2 overdue" when some are).
    private func overviewNote(_ L: Ledger) -> String {
        let rows = L.billRows
        let paid = rows.filter(\.isPaid).count
        let late = rows.filter { !$0.isPaid && $0.due < L.todayIso }.count
        var parts: [String] = ["\(paid) paid"]
        if late > 0 { parts.append("\(late) overdue") }
        if let next = rows.first(where: { !$0.isPaid && $0.due >= L.todayIso }) {
            parts.append("next is \(next.bill.name) on \(MSKit.monthDay(next.due))")
        } else if late == 0 {
            parts.append("nothing left to pay")
        }
        return parts.joined(separator: " · ")
    }

    /// "Due Dec 14 · Utilities", "Overdue since Dec 2 · …", a subscription's "Renews Dec 18".
    private func line(_ r: BillRow, _ L: Ledger) -> (text: String, late: Bool) {
        if r.bill.sub {
            let n = renewal(r.bill, L)
            return ((n.late ? "Overdue since " : "Renews ") + MSKit.monthDay(n.iso) + " · Subscription", n.late)
        }
        let late = !r.isPaid && r.due < L.todayIso
        let when: String = r.isPaid ? "Paid" : (late ? "Overdue since " : "Due ") + MSKit.monthDay(r.due)
        return (when + " · " + L.categoryName(r.bill.cat), late)
    }

    private func billCard(_ r: BillRow, _ L: Ledger) -> some View {
        let b = r.bill
        let on = selected == b.id
        let l = line(r, L)
        return Button { pick(b.id) } label: {
            MSItemFace(icon: Catalog.emoji(b.cat), title: b.name, sub: l.text, amount: L.money.num(b.amt),
                       amountColor: l.late ? Tok.hot : Tok.text, hot: l.late, on: on)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(wide && on ? "Shows the month again. Touch and hold for more" : "Shows the bill. Touch and hold for more")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 34, style: .continuous))
        .contextMenu {
            Button { router.form = .bill(b) } label: { Label("Edit", systemImage: "pencil") }
            Button { store.togglePaid(r, account: L.mainAccountId) } label: {
                Label(r.isPaid ? "Mark unpaid" : "Mark paid", systemImage: r.isPaid ? "arrow.uturn.backward" : "checkmark")
            }
            Button(role: .destructive) { deleting = b } label: { Label("Delete", systemImage: "trash") }
        }
        .padding(.bottom, 10)
    }

    /// Open Duo: show the item on the right (again: the overview). Folded: open its details.
    private func pick(_ id: String?) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if wide {
                selected = (id != nil && selected == id) ? nil : id
            } else {
                selected = id
                narrowOpen = true
            }
        }
    }

    private func closeDetail() {
        withAnimation(Motion.pick(reduce, Motion.quick)) { narrowOpen = false }
    }

    /// When a subscription next comes due: this month's date while it's unpaid (it may be
    /// overdue), next month's once it's paid.
    private func renewal(_ b: Bill, _ L: Ledger) -> (iso: String, late: Bool) {
        let due = L.period.billDue(day: b.day)
        let paid = b.paid[String(due.prefix(7))] ?? false
        if paid { return (L.period.shifted(1).billDue(day: b.day), false) }
        return (due, due < L.todayIso)
    }

    // MARK: Details

    @ViewBuilder
    private func details(_ L: Ledger) -> some View {
        if !L.bills.isEmpty {
            let row: BillRow? = selected.flatMap { id in L.billRows.first { $0.bill.id == id } }
            MSDetailStack {
                if let row {
                    billDetails(row, L)
                } else {
                    month(L)
                }
            }
        }
    }

    // The month.

    @ViewBuilder
    private func month(_ L: Ledger) -> some View {
        let rows: [BillRow] = L.billRows
        let live: [Bill] = L.bills.filter { !L.billEnded($0) }
        let subs: Int = live.filter(\.sub).count
        let next: BillRow? = rows.first { !$0.isPaid && $0.due >= L.todayIso } ?? rows.first { !$0.isPaid }
        let paid: [BillRow] = rows.filter(\.isPaid)
        let late: Int = rows.filter { !$0.isPaid && $0.due < L.todayIso }.count
        let total: Double = rows.reduce(0.0) { $0 + $1.bill.amt }
        MSDetailMain(icon: "📅", title: "Bills in \(L.monthName)",
                     sub: MSKit.count(live.count - subs, "bill") + " and " + MSKit.count(subs, "subscription"),
                     bigCap: "Still to pay", big: L.money.f(L.unpaidTotal),
                     facts: [("Paid so far", L.money.f(L.paidTotal)),
                             ("Next", next.map { "\($0.bill.name), \(MSKit.monthDay($0.due))" } ?? "Nothing left")])
            .rise(0)
        dayCard(L).rise(1)
        if !paid.isEmpty {
            MSRowsCard(cap: "Already paid") {
                ForEach(Array(paid.enumerated()), id: \.element.id) { k, r in
                    Button { withAnimation(Motion.pick(reduce, Motion.quick)) { selected = r.bill.id } } label: {
                        ListRow(title: r.bill.name, sub: "Paid · due \(MSKit.monthDay(r.due))", first: k == 0) {
                            IconTile(icon: Catalog.emoji(r.bill.cat))
                        } trailing: {
                            AmountText(text: L.money.num(r.bill.amt), color: Tok.sub)
                        }
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Shows the bill, where Paid can be undone")
                }
            }
            .rise(2)
        }
        BillCalendar(L: L, picked: pickedDay(L), note: "\(L.money.f(total)) due this month", overdue: late) { d in
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                router.billDay = (d == pickedDay(L)) ? nil : d
            }
        }
        .rise(3)
    }

    /// The days with bills still to pay, in order.
    private func dueDays(_ L: Ledger) -> [Int] {
        var out: [Int] = []
        for r in L.billRows where !r.isPaid && !out.contains(r.dueDay) { out.append(r.dueDay) }
        return out
    }

    /// The day picked on the chips or the calendar, else the first day with a bill still to pay.
    private func pickedDay(_ L: Ledger) -> Int? {
        router.billDay ?? dueDays(L).first
    }

    private func dayName(_ d: Int, _ L: Ledger) -> String {
        L.period.date(forDay: d).map { MSKit.monthDay($0) } ?? "Day \(d)"
    }

    /// "Pick a day" (".card" 22pt): a chip per day with bills still due (38pt, 13pt, 14pt
    /// sides, 8pt apart, wrapping, 12 below the caption); under them (10 below, 12pt soft) that
    /// day's bills; then Hold to mark them paid.
    private func dayCard(_ L: Ledger) -> some View {
        let days: [Int] = dueDays(L)
        let day: Int? = pickedDay(L)
        let rows: [BillRow] = L.billRows.filter { $0.dueDay == day }
        let note: String
        if let day {
            note = rows.isEmpty ? "Nothing due on \(dayName(day, L))"
                : rows.map { "\($0.bill.name) \(L.money.f($0.bill.amt))" + ($0.isPaid ? " (paid)" : "") }.joined(separator: " · ")
        } else {
            note = "Everything this month is paid"
        }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pick a day")
            if !days.isEmpty {
                FlowRow(spacing: 8) {
                    ForEach(days, id: \.self) { d in
                        Chip(dayName(d, L), on: d == day, compact: true) {
                            withAnimation(Motion.pick(reduce, Motion.quick)) { router.billDay = d }
                        }
                    }
                }
                .padding(.top, 12)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Pick a day")
            }
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .accessibilityAddTraits(.updatesFrequently)
            if let day, !rows.isEmpty {
                markPaid(L, rows: rows, day: day).padding(.top, 12)
            }
        }
        .glassCard()
    }

    /// Hold to mark every bill of the day paid (each logs its payment); tap Paid to undo.
    private func markPaid(_ L: Ledger, rows: [BillRow], day: Int) -> some View {
        let unpaid: [BillRow] = rows.filter { !$0.isPaid }
        let late: Bool = unpaid.contains { $0.due < L.todayIso }
        let acct: String? = L.mainAccountId
        let what: String = rows.count == 1 ? rows[0].bill.name : "\(rows.count) bills on \(dayName(day, L))"
        return HoldButton("Mark paid", doneTitle: "Paid", done: unpaid.isEmpty, compact: true, pulse: late,
                          voiceLabel: "Mark \(what) paid", height: 40, fontSize: 14,
                          onConfirm: { for r in unpaid { store.togglePaid(r, account: acct) } },
                          onUndo: { for r in rows where r.isPaid { store.togglePaid(r, account: acct) } })
    }

    // One bill.

    @ViewBuilder
    private func billDetails(_ r: BillRow, _ L: Ledger) -> some View {
        let b = r.bill
        let late = !r.isPaid && r.due < L.todayIso
        let md = MSKit.monthDay(r.due)
        let cap: String = r.isPaid ? "Paid · was due \(md)" : (late ? "Overdue since \(md)" : "Due \(md)")
        let amount = L.money.f(b.amt)
        let acct: String? = L.mainAccountId
        MSDetailMain(icon: Catalog.emoji(b.cat), title: b.name,
                     sub: (b.sub ? "Subscription" : "Monthly") + " · " + L.categoryName(b.cat),
                     onEdit: { router.form = .bill(b) }, bigCap: cap, big: amount, bigColor: late ? Tok.hot : Tok.text,
                     facts: facts(r, L))
            .id(b.id)
            .rise(0)
        HoldButton("Hold to pay \(amount)", doneTitle: "Paid \(amount)", done: r.isPaid, holdingTitle: "Keep holding",
                   full: true, pulse: late, voiceLabel: "Pay \(b.name), \(amount)", height: 48, fontSize: 16,
                   onConfirm: { store.togglePaid(r, account: acct) },
                   onUndo: { store.togglePaid(r, account: acct) })
        historyCard(b, L).rise(1)
        MSActions(items: [
            MSAction("Edit") { router.form = .bill(b) },
            MSAction("Delete") { deleting = b },
        ])
    }

    private func facts(_ r: BillRow, _ L: Ledger) -> [(String, String)] {
        var f: [(String, String)] = [("Repeats", "Every month on the \(ordinal(r.bill.day))"), ("Status", L.billStatus(r))]
        if r.bill.sub { f.append(("A year", L.money.f(r.bill.amt * 12))) }
        return f
    }

    private func ordinal(_ n: Int) -> String {
        let tens = (n / 10) % 10
        let ones = n % 10
        let suffix: String = tens == 1 ? "th" : ones == 1 ? "st" : ones == 2 ? "nd" : ones == 3 ? "rd" : "th"
        return "\(n)\(suffix)"
    }

    /// The three months before this one: paid or not, as recorded.
    private func historyCard(_ b: Bill, _ L: Ledger) -> some View {
        var months: [(name: String, paid: Bool)] = []
        for k in 1...3 {
            let key = String(L.period.shifted(-k).billDue(day: b.day).prefix(7))
            if let p = b.paid[key] { months.append((name: DateKit.monthName(key, short: true), paid: p)) }
        }
        return MSRowsCard(cap: "Last 3 months") {
            ForEach(Array(months.enumerated()), id: \.offset) { k, m in
                ListRow(title: m.name, sub: m.paid ? "Paid" : "Not paid", first: k == 0) {
                    IconTile(icon: "📅")
                } trailing: {
                    AmountText(text: L.money.num(b.amt), color: m.paid ? Tok.text : Tok.sub)
                }
            }
            if months.isEmpty {
                MSKit.note("Nothing recorded for the months before yet.")
            }
        }
    }
}

// MARK: - Pieces

/// The board's inline pills: ".gg" 40pt, 14pt semibold, 16pt sides. Pressed: .96 (.go .95).
private struct BillsPillStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var height: CGFloat = 40
    var size: CGFloat = 14
    var pad: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, height: height, size: size, pad: pad)
    }

    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let height: CGFloat
        let size: CGFloat
        let pad: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(size, .semibold))
                .lineLimit(1)
                .foregroundStyle(GlowKind.text(kind))
                .padding(.horizontal, pad)
                .frame(minHeight: height)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? (kind == .outline ? 0.95 : 0.96) : 1)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}

/// No bills yet (Duo5StatesEmpty): the 26pt emoji, 17pt semibold title (8pt below), the 14pt
/// note (line height 1.45, 6pt below) and a 44pt glass button 12pt below, in an 18pt card.
private struct BillsEmptyCard: View {
    var add: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("📅").font(.system(size: 26)).accessibilityHidden(true)
            Text("No bills yet").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text("Add rent, phone and subscriptions once, and Twofold reminds you before each one is due.")
                .font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Button("Add a bill", action: add)
                .buttonStyle(BillsPillStyle(height: 44))
                .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }
}
