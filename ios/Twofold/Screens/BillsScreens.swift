import SwiftUI

/// Plan ahead › Bills & subscriptions (Duo5MoreBills). Open Duo: the month card on the left;
/// the picked day's bills and the subscriptions on the right. Folded: the same cards in one
/// column. The page opens on the next day with a bill still to pay (as the board opens on
/// Dec 14); any day can be picked (`router.billDay`), and Show all (or picking the picked day
/// again) lists every bill of the month.
/// Day card: hold Mark paid to mark that day's bills paid (tap Paid to undo), Add a bill.
/// Each bill: tap to edit it; touch and hold for Edit, Mark paid / unpaid and Delete (confirmed).
/// Subscriptions: when each renews; Review shows what each costs a year, with Delete.
@MainActor
struct BillsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var deleting: Bill?
    @State private var reviewing = false
    /// Show all: no day picked, every bill of the month listed.
    @State private var showAll = false

    var body: some View {
        Page(title: "Bills & subscriptions", cap: "Plan ahead", route: .bills) {
            RoundButton(icon: "plus", label: "Add a bill", size: 44) { router.form = .bill(nil) }
        } content: {
            if let L = store.ledger() {
                content(L)
            }
        }
        .confirmationDialog("Delete \(deleting?.name ?? "this bill")?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { b in
            Button("Delete", role: .destructive) { store.deleteBill(b.id) }
        } message: { _ in
            Text("Payments already logged stay in Activity.")
        }
    }

    @ViewBuilder
    private func content(_ L: Ledger) -> some View {
        let day: Int? = pickedDay(L)
        let rows: [BillRow] = L.billRows
        let total: Double = rows.reduce(0.0) { $0 + $1.bill.amt }
        let late: Int = rows.filter { !$0.isPaid && $0.due < L.todayIso }.count
        TwoUp {
            BillCalendar(L: L, picked: day, note: "\(L.money.f(total)) due this month", overdue: late) { d in
                pick(d, current: day)
            }
            .rise(0)
        } right: {
            if L.bills.isEmpty {
                BillsEmptyCard { router.form = .bill(nil) }.rise(1)
            } else {
                dayCard(L, day: day).rise(1)
                subsCard(L).rise(2)
            }
        }
    }

    // MARK: Picking a day

    /// The lit day: the one picked, else the next day with a bill still to pay (else today);
    /// nil while every bill shows.
    private func pickedDay(_ L: Ledger) -> Int? {
        if showAll { return nil }
        if let d = router.billDay { return d }
        if let next = L.billRows.first(where: { !$0.isPaid && $0.due >= L.todayIso }) { return next.dueDay }
        return L.period.contains(L.todayIso) ? Int(L.todayIso.suffix(2)) : nil
    }

    private func pick(_ d: Int, current: Int?) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if current == d {
                showAll = true
                router.billDay = nil
            } else {
                showAll = false
                router.billDay = d
            }
        }
    }

    private func showEvery() {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            showAll = true
            router.billDay = nil
        }
    }

    // MARK: The day's bills

    /// "DEC 14 · 2 DUE" (Today when it's today; payday noted), or the month with Show all.
    private func dayTitle(_ L: Ledger, day: Int?, rows: [BillRow]) -> String {
        guard let day else {
            let n = rows.count
            return "\(L.monthName) · \(n) bill" + (n == 1 ? "" : "s")
        }
        let iso: String? = L.period.date(forDay: day)
        let name: String = iso.map { $0 == L.todayIso ? "Today" : BillCalendar.monthDay($0) } ?? "Day \(day)"
        let payday: String = iso.map { BillCalendar.isPayday($0, L) ? " · payday" : "" } ?? ""
        let unpaid = rows.filter { !$0.isPaid }.count
        let state: String = rows.isEmpty ? "nothing due" : unpaid == 0 ? "all paid" : "\(unpaid) due"
        return name + payday + " · " + state
    }

    private func dayCard(_ L: Ledger, day: Int?) -> some View {
        let rows: [BillRow] = L.billRows.filter { day == nil || $0.dueDay == day }
        return VStack(alignment: .leading, spacing: 0) {
            Cap(dayTitle(L, day: day, rows: rows))
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.vertical, 4)
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, b in
                billRow(b, L, first: k == 0, showDate: day == nil)
            }
            FlowRow(spacing: 8) {
                if let day, !rows.isEmpty {
                    markPaid(L, rows: rows, day: day)
                }
                Button("Add a bill") { router.form = .bill(nil) }
                    .buttonStyle(BillsPillStyle())
                if day != nil {
                    Button("Show all") { showEvery() }
                        .buttonStyle(BillsPillStyle())
                        .accessibilityHint("Lists every bill this month")
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 4)
        }
        .glassCard(vertical: 12, horizontal: 18)
        .animation(Motion.pick(reduce, Motion.quick), value: day)
    }

    /// Hold to mark every bill of the day paid (each logs its payment); tap Paid to undo.
    private func markPaid(_ L: Ledger, rows: [BillRow], day: Int) -> some View {
        let unpaid: [BillRow] = rows.filter { !$0.isPaid }
        let late: Bool = unpaid.contains { $0.due < L.todayIso }
        let acct: String? = L.mainAccountId
        let what: String = rows.count == 1 ? rows[0].bill.name : "\(rows.count) bills on \(L.monthShort) \(day)"
        return HoldButton("Mark paid", doneTitle: "Paid", done: unpaid.isEmpty, compact: true, pulse: late,
                          voiceLabel: "Mark \(what) paid", height: 40, fontSize: 14,
                          onConfirm: { for r in unpaid { store.togglePaid(r, account: acct) } },
                          onUndo: { for r in rows where r.isPaid { store.togglePaid(r, account: acct) } })
    }

    private func billRow(_ b: BillRow, _ L: Ledger, first: Bool, showDate: Bool) -> some View {
        let late = !b.isPaid && b.due < L.todayIso
        let status: String = late ? "Overdue since \(BillCalendar.monthDay(b.due))" : L.billStatus(b)
        let date: String = showDate && !late ? BillCalendar.monthDay(b.due) + " · " : ""
        let sub: String = date + status + " · " + L.categoryName(b.bill.cat)
        return Button { router.form = .bill(b.bill) } label: {
            BillsRow(title: b.bill.name, sub: sub, amount: L.money.f(b.bill.amt), hot: late, soft: b.isPaid, first: first) {
                EmptyView()
            }
        }
        .buttonStyle(.press)
        .accessibilityHint("Edits the bill. Touch and hold for more")
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button { router.form = .bill(b.bill) } label: { Label("Edit", systemImage: "pencil") }
            Button { store.togglePaid(b, account: L.mainAccountId) } label: {
                Label(b.isPaid ? "Mark unpaid" : "Mark paid", systemImage: b.isPaid ? "arrow.uturn.backward" : "checkmark")
            }
            Button(role: .destructive) { deleting = b.bill } label: { Label("Delete", systemImage: "trash") }
        }
    }

    // MARK: Subscriptions

    /// When a subscription next comes due: this month's date while it's unpaid (it may be
    /// overdue), next month's once it's paid.
    private func renewal(_ b: Bill, _ L: Ledger) -> (iso: String, late: Bool) {
        let due = L.period.billDue(day: b.day)
        let paid = b.paid[String(due.prefix(7))] ?? false
        if paid { return (L.period.shifted(1).billDue(day: b.day), false) }
        return (due, due < L.todayIso)
    }

    private func subsCard(_ L: Ledger) -> some View {
        let subs: [Bill] = L.bills.filter { $0.sub && !L.billEnded($0) }
            .sorted { renewal($0, L).iso < renewal($1, L).iso }
        let monthly: Double = subs.reduce(0.0) { $0 + $1.amt }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Cap("Subscriptions · \(L.money.f(monthly)) a month")
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 8)
                if !subs.isEmpty {
                    Button(reviewing ? "Done" : "Review") {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { reviewing.toggle() }
                    }
                    .buttonStyle(BillsPillStyle(kind: .outline, height: 36, size: 13, pad: 14))
                    .accessibilityHint(reviewing ? "Ends the review" : "Shows what each costs a year, with Delete")
                }
            }
            .padding(.vertical, 4)
            ForEach(Array(subs.enumerated()), id: \.element.id) { k, b in
                subRow(b, L, first: k == 0)
            }
            if subs.isEmpty {
                Text("No subscriptions yet. Switch on Subscription when you add a bill such as streaming or music.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4).padding(.bottom, 8)
            } else if reviewing {
                Text("\(L.money.f(monthly * 12)) a year in all. Cancelled one? Delete it here so it stops counting.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6).padding(.bottom, 6)
                    .transition(.opacity)
            }
        }
        .glassCard(vertical: 12, horizontal: 18)
    }

    private func subRow(_ b: Bill, _ L: Ledger, first: Bool) -> some View {
        let next = renewal(b, L)
        let when: String = (next.late ? "Overdue since " : "Renews ") + BillCalendar.monthDay(next.iso)
        let sub: String = reviewing ? "\(when) · \(L.money.f(b.amt * 12)) a year" : when
        return HStack(spacing: 10) {
            Button { router.form = .bill(b) } label: {
                BillsRow(title: b.name, sub: sub, amount: L.money.f(b.amt), hot: next.late, soft: false, first: true) {
                    IconTile(icon: Catalog.emoji(b.cat))
                }
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the subscription")
            if reviewing {
                RoundButton(icon: "trash", label: "Delete \(b.name)", kind: .danger, size: 40) { deleting = b }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { if !first { Hairline() } }
    }
}

// MARK: - Pieces

/// The board's list row (".lrow"): optional 36pt tile, title 15pt regular, note 12pt (3pt
/// below), the amount 15pt regular on the right; at least 50pt with 7pt above and below; a
/// hairline above every row but the first. `hot`: overdue (note and amount red). `soft`: paid.
private struct BillsRow<Leading: View>: View {
    var title: String
    var sub: String
    var amount: String
    var hot: Bool
    var soft: Bool
    var first: Bool
    @ViewBuilder var leading: Leading

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(2)
                Text(sub).font(.geist(12)).foregroundStyle(hot ? Tok.hot : Tok.sub).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(amount).font(.geist(15)).foregroundStyle(hot ? Tok.hot : soft ? Tok.sub : Tok.text)
                .lineLimit(1).fixedSize()
        }
        .padding(.vertical, 7)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The board's inline pills: ".gg" 40pt, 14pt semibold, 16pt sides (Add a bill, Show all) and
/// ".go" 36pt, 13pt, 14pt sides (Review). Pressed: .96 (.go .95).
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
