import SwiftUI

/// Bills: what's still due, the budget month's calendar on the left (any day can be picked,
/// dots on bill days) and the lists on the right: the picked day, every bill with hold to pay,
/// and subscriptions with their renewal dates.
@MainActor
struct MacBillsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var deleting: Bill? = nil
    @State private var reviewing = false

    var body: some View {
        if let L = store.ledger() {
            page(L)
        }
    }

    private func page(_ L: Ledger) -> some View {
        MacPageFrame(title: "Bills", cap: "Bills & subscriptions") {
            GlowButton("New bill", icon: "plus", compact: true) { router.open(.item(.bill, who: nil, id: nil)) }
        } content: {
            summary(L).rise(0)
            if L.bills.isEmpty {
                EmptyState(icon: "📅", title: "No bills yet",
                           text: "Add rent, phone and subscriptions once, and they come up here every month, ready to pay.",
                           action: (label: "Add a bill", run: { router.open(.item(.bill, who: nil, id: nil)) }))
                    .glassCard().rise(1)
            }
            HStack(alignment: .top, spacing: 20) {
                calendar(L).frame(width: 400).rise(1)
                VStack(spacing: 20) {
                    dayCard(L).rise(2)
                    if !L.billRows.isEmpty { allCard(L).rise(3) }
                    subsCard(L).rise(4)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .confirmationDialog(deleting.map { "Delete \($0.name)?" } ?? "Delete bill?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { b in
            Button("Delete", role: .destructive) { store.deleteBill(b.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Payments already logged stay in Activity.")
        }
    }

    // MARK: Summary

    private func summary(_ L: Ledger) -> some View {
        let subsMonth: Double = L.bills.filter(\.sub).reduce(0) { $0 + $1.amt }
        return HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Cap("Still due · " + L.periodName)
                BigAmount(currency: L.money.currency, value: L.money.num(L.unpaidTotal), size: 44)
                Text(L.money.f(L.paidTotal) + " paid so far across \(L.billRows.count) bill" + (L.billRows.count == 1 ? "" : "s") + ".")
                    .font(.geist(14)).foregroundStyle(Tok.sub2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                ListRow(title: "This month", first: true, trailing: { AmountText(text: L.money.f(L.paidTotal + L.unpaidTotal)) })
                ListRow(title: "Paid", trailing: { AmountText(text: L.money.f(L.paidTotal), color: Tok.cap) })
                ListRow(title: "Subscriptions a year", trailing: { AmountText(text: L.money.f(subsMonth * 12)) })
            }
            .frame(width: 300)
        }
        .glassCard()
    }

    // MARK: Calendar

    private static let weekdays: [String] = ["M", "T", "W", "T", "F", "S", "S"]

    private func pickedDay(_ L: Ledger) -> Int { router.billDay ?? L.todayDay }

    private func calendar(_ L: Ledger) -> some View {
        let p = L.period
        let dates: [String] = p.dates
        let first: Date = DateKit.date(p.from)
        // Monday first.
        let lead: Int = (DateKit.cal.component(.weekday, from: first) + 5) % 7
        let cells: [String?] = Array(repeating: nil, count: lead) + dates.map { Optional($0) }
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        let due: Double = L.billRows.reduce(0) { $0 + $1.bill.amt }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(p.label()).font(.geist(16, .semibold))
                Spacer(minLength: 8)
                Text(L.money.f(due) + " this month").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Text(MacBillsPage.weekdays[i]).font(.geist(11, .medium)).foregroundStyle(Tok.sub)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { pair in
                    if let iso = pair.element {
                        dayCell(L, iso, isFirst: pair.offset == lead)
                    } else {
                        Color.clear.frame(height: 44).accessibilityHidden(true)
                    }
                }
            }
            legend
        }
        .glassCard()
    }

    private func dayCell(_ L: Ledger, _ iso: String, isFirst: Bool) -> some View {
        let day: Int = Int(iso.suffix(2)) ?? 1
        let bills: [BillRow] = L.billRows.filter { $0.due == iso }
        let unpaid = bills.filter { !$0.isPaid }
        let late = !unpaid.isEmpty && iso < L.todayIso
        let dm: Int = DateKit.daysIn(String(iso.prefix(7)))
        let payday = L.household.incomes.contains { $0.amt > 0 && min($0.day, dm) == day }
        let isToday = iso == L.todayIso
        let on = pickedDay(L) == day
        let mon: String = L.cycleStart > 1 && (isFirst || day == 1) ? DateKit.monthName(String(iso.prefix(7)), short: true) : ""
        let dot: Color = late ? Tok.hot : (unpaid.isEmpty ? Tok.dim : Tok.accentA)
        var label = DateKit.dayLabel(iso)
        let plural: String = bills.count == 1 ? "" : "s"
        let state: String = late ? ", overdue" : (unpaid.isEmpty ? ", paid" : " due")
        if !bills.isEmpty { label += ", \(bills.count) bill" + plural + state }
        if payday { label += ", payday" }
        return Button { router.billDay = day } label: {
            VStack(spacing: 3) {
                HStack(spacing: 2) {
                    Text("\(day)").font(.geist(13, .medium))
                    if !mon.isEmpty { Text(mon).font(.geist(9)).opacity(0.7) }
                }
                HStack(spacing: 3) {
                    ForEach(0..<min(bills.count, 3), id: \.self) { _ in
                        Circle().fill(on ? Tok.onLit : dot).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .foregroundStyle(on ? Tok.onLit : (isToday ? Tok.cap : Tok.text))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background {
                let s = RoundedRectangle(cornerRadius: 14, style: .continuous)
                if on {
                    s.fill(Tok.litGradient).shadow(color: Tok.glow.opacity(0.3), radius: 8)
                } else if isToday {
                    s.strokeBorder(Tok.cap, lineWidth: 1.5)
                } else if payday {
                    s.strokeBorder(Tok.stroke, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .macHover(radius: 14, inset: 0)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var legend: some View {
        HStack(spacing: 14) {
            legendItem(Circle().fill(Tok.accentA).frame(width: 7, height: 7), "due")
            legendItem(Circle().fill(Tok.dim).frame(width: 7, height: 7), "paid")
            legendItem(Circle().fill(Tok.hot).frame(width: 7, height: 7), "overdue")
            legendItem(RoundedRectangle(cornerRadius: 3).strokeBorder(Tok.sub, style: StrokeStyle(lineWidth: 1, dash: [2, 2])).frame(width: 11, height: 11), "payday")
            legendItem(RoundedRectangle(cornerRadius: 3).strokeBorder(Tok.cap, lineWidth: 1.5).frame(width: 11, height: 11), "today")
        }
        .font(.geist(11)).foregroundStyle(Tok.sub)
        .accessibilityHidden(true)
    }

    private func legendItem<S: View>(_ mark: S, _ text: String) -> some View {
        HStack(spacing: 5) { mark; Text(text) }
    }

    // MARK: Lists

    private func dayCard(_ L: Ledger) -> some View {
        let day = pickedDay(L)
        let iso: String? = L.period.date(forDay: day)
        let bills: [BillRow] = iso.map { d in L.billRows.filter { $0.due == d } } ?? []
        let dm: Int = iso.map { DateKit.daysIn(String($0.prefix(7))) } ?? 31
        let pays: [Income] = L.household.incomes.filter { $0.amt > 0 && min($0.day, dm) == day }
        let title: String = (iso.map { $0 == L.todayIso ? "Today" : DateKit.dayLabel($0) } ?? "Day \(day)")
            + (bills.isEmpty ? " · nothing due" : " · \(bills.count) due")
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Cap(title)
                Spacer(minLength: 8)
                if router.billDay != nil && router.billDay != L.todayDay {
                    Button("Back to today") { router.billDay = nil }
                        .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 36)
                }
            }
            ForEach(Array(bills.enumerated()), id: \.element.id) { pair in
                billRow(L, pair.element, first: pair.offset == 0)
            }
            ForEach(pays, id: \.who) { inc in
                ListRow(title: "Payday · " + L.name(inc.who), sub: "Expected pay", first: bills.isEmpty && inc.who == pays.first?.who, leading: {
                    IconTile(icon: Catalog.emoji("income"), tint: Tok.pastel("income"))
                }, trailing: {
                    AmountText(text: "+" + L.money.f(inc.amt), color: Tok.cap)
                })
            }
            if bills.isEmpty && pays.isEmpty {
                Text("Nothing on this day. Pick another day on the calendar, or add a bill here.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 6)
            }
            GlowButton("Add a bill on the \(day)\(ordinal(day))", icon: "plus", compact: true) {
                router.billDay = day
                router.open(.item(.bill, who: nil, id: nil))
            }
            .padding(.top, 8)
        }
        .glassCard()
    }

    private func ordinal(_ n: Int) -> String {
        if (11...13).contains(n % 100) { return "th" }
        switch n % 10 {
        case 1: return "st"
        case 2: return "nd"
        case 3: return "rd"
        default: return "th"
        }
    }

    private func allCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Every bill this month")
            ForEach(Array(L.billRows.enumerated()), id: \.element.id) { pair in
                billRow(L, pair.element, first: pair.offset == 0)
            }
            Text("Hold Pay to log the payment; click Paid to undo it. Right-click a bill to edit or delete it.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
        }
        .glassCard()
    }

    private func billRow(_ L: Ledger, _ b: BillRow, first: Bool) -> some View {
        let status = L.billStatus(b)
        let late = status == "Overdue"
        let loan: String = b.bill.debtId == nil ? "" : " · loan installment"
        let subNote: String = b.bill.sub ? " · subscription" : ""
        let line: String = status + " · " + L.money.f(b.bill.amt) + subNote + loan
        return HStack(spacing: 12) {
            Button { router.open(.item(.bill, who: nil, id: b.bill.id)) } label: {
                ListRow(title: b.bill.name, sub: line, first: first, leading: {
                    DateTile(day: b.dueDay, month: b.monthShort, hot: late)
                })
            }
            .buttonStyle(.press)
            .macHover()
            HoldButton("Pay", doneTitle: "Paid", done: b.isPaid, compact: true, pulse: late,
                       onConfirm: { store.togglePaid(b, account: L.mainAccountId) },
                       onUndo: { store.togglePaid(b, account: L.mainAccountId) })
                .fixedSize()
                .accessibilityLabel(b.isPaid ? "\(b.bill.name) paid" : "Pay \(b.bill.name)")
        }
        .contextMenu {
            Button("Edit") { router.open(.item(.bill, who: nil, id: b.bill.id)) }
            Button(b.isPaid ? "Mark unpaid" : "Mark paid") { store.togglePaid(b, account: L.mainAccountId) }
            if let id = b.bill.debtId { Button("Open the loan") { router.open(.loan(id)) } }
            Button("Delete", role: .destructive) { deleting = b.bill }
        }
    }

    // MARK: Subscriptions

    /// When a subscription renews next: its due date this budget month, or next month's once paid.
    private func renews(_ L: Ledger, _ b: Bill) -> String {
        let this: String = L.period.billDue(day: b.day)
        let paid = b.paid[String(this.prefix(7))] ?? false
        let next: String = paid ? L.period.shifted(1).billDue(day: b.day) : this
        return Period.dayMonth(next)
    }

    private func subsCard(_ L: Ledger) -> some View {
        let subs: [Bill] = L.bills.filter(\.sub).sorted { $0.day < $1.day }
        let month: Double = subs.reduce(0) { $0 + $1.amt }
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Cap("Subscriptions · " + L.money.f(month) + " a month")
                Spacer(minLength: 8)
                if !subs.isEmpty {
                    GlowButton(reviewing ? "Done" : "Review", kind: .outline, compact: true) { reviewing.toggle() }
                }
            }
            ForEach(Array(subs.enumerated()), id: \.element.id) { pair in
                let b = pair.element
                HStack(spacing: 10) {
                    Button { router.open(.item(.bill, who: nil, id: b.id)) } label: {
                        ListRow(title: b.name, sub: "Renews " + renews(L, b) + " · " + L.money.f(b.amt * 12) + " a year", first: pair.offset == 0, leading: {
                            IconTile(icon: Catalog.emoji(b.cat), tint: Tok.pastel(b.cat))
                        }, trailing: {
                            AmountText(text: L.money.f(b.amt))
                        })
                    }
                    .buttonStyle(.press)
                    .macHover()
                    if reviewing {
                        GlowButton("Cancel it", kind: .danger, compact: true) { deleting = b }
                            .accessibilityLabel("Remove \(b.name)")
                    }
                }
            }
            if subs.isEmpty {
                Text("Mark a bill as a subscription (streaming, music, cloud storage) and it shows here with its renewal date.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            } else if reviewing {
                Text("Still using each one? Cancelling removes the bill here; cancel the service itself with the company too.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard()
    }
}
