import SwiftUI

/// Plan ahead › Bills & subscriptions. Open Duo: the calendar on the left, the bills and the
/// subscriptions on the right; folded: the calendar card, then the lists.
/// Each bill: hold Pay to mark it paid this month (adds its expense), tap Paid to undo; tap
/// the bill to edit it; touch and hold for Edit, Mark paid / unpaid and Delete. Picking a day
/// on the calendar (`router.billDay`) shows only that day's bills.
@MainActor
struct BillsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var deleting: Bill?
    @State private var reviewing = false

    var body: some View {
        Page(title: "Bills & subscriptions", cap: "Plan ahead", route: .bills) {
            RoundButton(icon: "plus", label: "Add bill", size: 44) { router.form = .bill(nil) }
        } content: {
            if let L = store.ledger() {
                TwoUp {
                    BillCalendar(L: L, hint: "Tap a day to see its bills").rise(0)
                    totalsCard(L).rise(1)
                } right: {
                    billsCard(L).rise(2)
                    subsCard(L).rise(3)
                }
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

    // MARK: Totals

    private func totalsCard(_ L: Ledger) -> some View {
        let late: Int = L.unpaidBills.filter { $0.due < L.todayIso }.count
        let count: String = "\(L.bills.count) bill" + (L.bills.count == 1 ? "" : "s")
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Still due this month")
            BigAmount(currency: L.money.currency, value: L.money.num(L.unpaidTotal)).padding(.top, 6)
            Text("\(L.money.f(L.paidTotal)) paid so far · \(count)").font(.geist(13)).foregroundStyle(Tok.sub)
                .padding(.top, 4)
            if late > 0 {
                Tag("\(late) overdue", .warn).padding(.top, 10)
            }
        }
        .glassCard()
    }

    // MARK: Bills

    private func billsCard(_ L: Ledger) -> some View {
        let day = router.billDay
        let rows: [BillRow] = L.billRows.filter { day == nil || $0.dueDay == day }
        // The picked day's month (a budget month can run across two months).
        let dayIso: String? = day.flatMap { L.period.date(forDay: $0) }
        let dayMonth: String = dayIso.map { DateKit.monthName(String($0.prefix(7)), short: true) } ?? L.monthShort
        let dayName: String = day.map { dayIso == L.todayIso ? "Today" : "\($0) \(dayMonth)" } ?? ""
        let title: String = day == nil ? "All bills · \(L.monthName)"
            : dayName + (rows.isEmpty ? " · nothing due" : " · \(rows.count) due")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Cap(title)
                Spacer(minLength: 8)
                if let day {
                    Chip("Show all", on: false, compact: true) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { router.billDay = nil }
                    }
                    .accessibilityLabel("Only bills on \(day) \(dayMonth). Show all bills")
                }
            }
            .frame(minHeight: 44)
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, b in
                billRow(b, L, first: k == 0)
            }
            if L.bills.isEmpty {
                EmptyState(icon: "📅", title: "No bills yet", text: "Add the ones that come every month, and pay them here when they’re due.",
                           action: (label: "Add bill", run: { router.form = .bill(nil) }))
            } else if rows.isEmpty {
                PlanSoftNote("Nothing due on \(dayName).")
                GlowButton("Add a bill", icon: "plus", compact: true) { router.form = .bill(nil) }
                    .padding(.top, 4)
            } else {
                Text("Hold Pay to mark a bill paid; tap Paid to undo. Tap a bill to edit it; touch and hold it to delete it.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(padding: 18)
    }

    private func billRow(_ b: BillRow, _ L: Ledger, first: Bool) -> some View {
        let late = !b.isPaid && b.due < L.todayIso
        let sub: String = "\(L.billStatus(b)) · \(L.money.f(b.bill.amt))" + (b.bill.sub ? " · subscription" : "")
        return HStack(spacing: 12) {
            Button { router.form = .bill(b.bill) } label: {
                HStack(spacing: 12) {
                    DateTile(day: b.dueDay, month: b.monthShort, hot: late)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(b.bill.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(2)
                        Text(sub).font(.geist(12)).foregroundStyle(late ? Tok.hot : Tok.sub).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the bill")
            .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contextMenu {
                Button { router.form = .bill(b.bill) } label: { Label("Edit", systemImage: "pencil") }
                Button { store.togglePaid(b, account: L.mainAccountId) } label: {
                    Label(b.isPaid ? "Mark unpaid" : "Mark paid", systemImage: b.isPaid ? "arrow.uturn.backward" : "checkmark")
                }
                Button(role: .destructive) { deleting = b.bill } label: { Label("Delete", systemImage: "trash") }
            }
            HoldButton("Pay", doneTitle: "Paid", done: b.isPaid, compact: true, pulse: late,
                       voiceLabel: "Pay \(b.bill.name)",
                       onConfirm: { store.togglePaid(b, account: L.mainAccountId) },
                       onUndo: { store.togglePaid(b, account: L.mainAccountId) })
        }
        .padding(.vertical, 7)
        .frame(minHeight: 54)
        .overlay(alignment: .top) { if !first { Hairline() } }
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
        let yearly: String = "\(L.money.f(monthly * 12)) a year in all"
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Cap("Subscriptions · \(L.money.f(monthly)) a month")
                Spacer(minLength: 8)
                if !subs.isEmpty {
                    GlowButton(reviewing ? "Done" : "Review", kind: .outline, compact: true) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { reviewing.toggle() }
                    }
                    .accessibilityHint(reviewing ? "Ends the review" : "Shows what each costs a year, with Delete")
                }
            }
            .frame(minHeight: 44)
            ForEach(Array(subs.enumerated()), id: \.element.id) { k, b in
                subRow(b, L, first: k == 0)
            }
            if subs.isEmpty {
                PlanSoftNote("No subscriptions yet. Switch on Subscription when you add a bill such as streaming or music.")
            } else {
                Text(reviewing ? yearly + ". Cancelled one? Delete it here so it stops counting." : yearly)
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(padding: 18)
    }

    private func subRow(_ b: Bill, _ L: Ledger, first: Bool) -> some View {
        let next = renewal(b, L)
        let when: String = (next.late ? "Overdue since " : "Renews ") + Period.dayMonth(next.iso)
        let sub: String = reviewing ? "\(when) · \(L.money.f(b.amt * 12)) a year" : when
        return HStack(spacing: 10) {
            Button { router.form = .bill(b) } label: {
                ListRow(title: b.name, sub: sub, first: true) {
                    IconTile(icon: Catalog.emoji(b.cat), tint: Tok.pastel(b.cat))
                } trailing: {
                    AmountText(text: L.money.f(b.amt), color: next.late ? Tok.hot : Tok.text)
                }
            }
            .buttonStyle(.press)
            .accessibilityHint("Edits the subscription")
            if reviewing {
                RoundButton(icon: "trash", label: "Delete \(b.name)", kind: .danger, size: 44) { deleting = b }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { if !first { Hairline() } }
    }
}
