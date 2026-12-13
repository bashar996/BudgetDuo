import SwiftUI

/// Pay (income and payday), a bill, a planned purchase, or a trip / event: name, amount and
/// one more field (as the Electron app's ItemPanel). Loans have their own form.
@MainActor
struct ItemPanel: View {
    var kind: ItemKind
    var who: Who?
    var id: String?

    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var amount = ""
    @State private var day = 1
    @State private var when = ""
    @State private var cat = ""
    @State private var sub = false
    @State private var error = ""
    @State private var seeded = false
    @State private var confirmDelete = false

    private var w: Who { who ?? store.me }
    private var bill: Bill? { kind == .bill ? id.flatMap { i in store.bills.first { $0.id == i } } : nil }
    private var planned: Planned? { kind == .planned ? id.flatMap { i in store.planned.first { $0.id == i } } : nil }
    private var trip: Trip? { kind == .event ? id.flatMap { i in store.trips.first { $0.id == i } } : nil }
    private var editing: Bool { bill != nil || planned != nil || trip != nil }

    var body: some View {
        if let L = store.ledger() {
            let del: (() -> Void)? = editing ? { confirmDelete = true } : nil
            PanelFrame(title: title(L), cap: cap) {
                fields(L)
            } footer: {
                MacPanelFooter(error: error, saveTitle: "Save", onDelete: del) { save(L) }
            }
            .onAppear { seed(L) }
            .confirmationDialog(deleteTitle, isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) { remove() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(deleteMessage)
            }
        }
    }

    private var cap: String {
        switch kind {
        case .income: return "Pay"
        case .bill: return "Bill"
        case .planned: return "Planned purchase"
        case .event: return "Trip or event"
        }
    }

    private func title(_ L: Ledger) -> String {
        switch kind {
        case .income: return L.name(w) + "’s pay"
        case .bill: return editing ? "Edit bill" : "New bill"
        case .planned: return editing ? "Edit planned purchase" : "New planned purchase"
        case .event: return editing ? "Edit trip or event" : "New trip or event"
        }
    }

    private var deleteTitle: String { "Delete " + (name.isEmpty ? "this" : name) + "?" }
    private var deleteMessage: String {
        switch kind {
        case .bill: return "Payments already logged stay in Activity."
        case .event: return "What you logged on it stays in Activity."
        default: return "This can’t be undone."
        }
    }

    // MARK: Fields

    @ViewBuilder
    private func fields(_ L: Ledger) -> some View {
        let cur = L.money.currency
        if kind != .income {
            FieldLabel("Name")
            GlassField(placeholder: namePrompt, text: $name)
        }
        FieldLabel(amountLabel + " (" + cur + ")").padding(.top, 4)
        GlassField(placeholder: "0", text: $amount)
        switch kind {
        case .income:
            MacDayStepper(label: "Payday (day of the month)", day: $day).padding(.top, 4)
            Text("Take-home pay after tax. Budget and Plan ahead use it; the payday shows on the Bills calendar.")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        case .bill:
            MacDayStepper(label: "Day of the month it’s due", day: $day).padding(.top, 4)
            FieldLabel("Category").padding(.top, 4)
            FlowRow(spacing: 8) {
                ForEach(L.rows) { r in Chip(r.name, on: cat == r.id, compact: true) { cat = r.id } }
            }
            SwitchRow(title: "Subscription", sub: "Shows under Subscriptions with its renewal date", isOn: $sub, first: true)
                .padding(.top, 4)
            loanNote
        case .planned:
            Text("You both vote on it under Plan ahead; Mark bought logs it as an expense.")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        case .event:
            FieldLabel("When").padding(.top, 4)
            GlassField(placeholder: "e.g. Mar 2027", text: $when)
            if let t = trip, t.spent > 0 {
                Text("Spent so far: " + L.money.f(t.spent)).font(.geist(13)).foregroundStyle(Tok.sub)
            }
        }
    }

    @ViewBuilder private var loanNote: some View {
        if let b = bill, let debtId = b.debtId, let loan = store.debts.first(where: { $0.id == debtId }) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Shows the installment of \(loan.name). Paying it here pays the loan; change the amount or day from the loan.")
                    .font(.geist(13)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
                Button("Open the loan") {
                    let back: MacPanel? = router.panel
                    router.open(.loan(loan.id), back: back)
                }
                .buttonStyle(.plain).font(.geist(14, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 44)
            }
            .padding(.top, 6)
        }
    }

    private var namePrompt: String {
        switch kind {
        case .income: return ""
        case .bill: return "e.g. Rent"
        case .planned: return "e.g. New sofa"
        case .event: return "e.g. Summer trip"
        }
    }

    private var amountLabel: String {
        switch kind {
        case .income: return "Monthly take-home pay"
        case .bill: return "Amount each month"
        case .planned: return "Expected cost"
        case .event: return "Total budget"
        }
    }

    // MARK: Load and save

    private func seed(_ L: Ledger) {
        guard !seeded else { return }
        seeded = true
        switch kind {
        case .income:
            let inc = L.household.incomes.first { $0.who == w }
            name = L.name(w)
            amount = (inc?.amt ?? 0) > 0 ? MacMoney.field(inc?.amt ?? 0) : ""
            day = max(1, min(31, inc?.day ?? 1))
        case .bill:
            if let b = bill {
                name = b.name; amount = MacMoney.field(b.amt); day = b.day; cat = b.cat; sub = b.sub
            } else {
                cat = L.catOr("utilities")
                // From the Bills calendar: the day that was picked.
                if router.page == .bills, let d = router.billDay { day = d }
            }
        case .planned:
            if let p = planned { name = p.name; amount = MacMoney.field(p.cost) }
        case .event:
            if let t = trip { name = t.name; amount = MacMoney.field(t.budget); when = t.when }
        }
    }

    private func save(_ L: Ledger) {
        let nm = name.trimmingCharacters(in: .whitespaces)
        if kind != .income && nm.isEmpty { error = "Give it a name."; return }
        guard let amt = MacMoney.parse(amount), amt >= 0 else { error = "Add an amount."; return }
        let d = max(1, min(31, day))
        switch kind {
        case .income:
            store.setIncome(w, amt: amt, day: d)
        case .bill:
            // Start from the one being edited, so the iPhone's subscription fields (cycle, pause,
            // next price, icon) survive an edit here.
            var b = bill ?? Bill(id: "", day: d, name: nm, amt: amt, cat: "", sub: sub, paid: [:])
            b.day = d; b.name = nm; b.amt = amt; b.sub = sub
            b.cat = cat.isEmpty ? L.catOr("utilities") : cat
            store.save(b)
        case .planned:
            // Likewise the planned buy's month, need or want, saved so far, note and icon.
            var p = planned ?? Planned(id: "", name: nm, cost: amt, A: false, B: false)
            p.name = nm; p.cost = amt
            store.save(p)
        case .event:
            store.save(Trip(id: trip?.id ?? "", name: nm, when: when.trimmingCharacters(in: .whitespaces), budget: amt,
                            spent: trip?.spent ?? 0, createdAt: trip?.createdAt))
        }
        router.close()
    }

    private func remove() {
        if let b = bill { store.deleteBill(b.id) }
        else if let p = planned { store.deletePlanned(p.id) }
        else if let t = trip { store.deleteTrip(t.id) }
        router.close()
    }
}
