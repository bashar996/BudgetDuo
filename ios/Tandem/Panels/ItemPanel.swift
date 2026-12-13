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
    // A planned buy: its month ("yyyy-MM", empty for none), need or want, note, icon, what's
    // saved so far, and both votes while it's new.
    @State private var month = ""
    @State private var buyKind = "want"
    @State private var note = ""
    @State private var icon = MacBuys.newIcon
    @State private var savedText = ""
    @State private var voteA = false
    @State private var voteB = false
    @State private var confirmBuy = false
    @Environment(\.accessibilityReduceMotion) private var reduce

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
            .confirmationDialog("Mark \(name.isEmpty ? "it" : name) bought?", isPresented: $confirmBuy, titleVisibility: .visible) {
                Button("Mark bought") { buy(L) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Logs \(L.money.f(planned?.cost ?? 0)) as a Shopping expense today and takes it off the plan.")
            }
        }
    }

    private var cap: String {
        switch kind {
        case .income: return "Pay"
        case .bill: return "Bill"
        case .planned: return editing ? "Planned buy" : "New planned buy"
        case .event: return "Trip or event"
        }
    }

    private func title(_ L: Ledger) -> String {
        switch kind {
        case .income: return L.name(w) + "’s pay"
        case .bill: return editing ? "Edit bill" : "New bill"
        case .planned: return editing ? (planned?.name ?? "Planned buy") : "Plan a buy"
        case .event: return editing ? "Edit trip or event" : "New trip or event"
        }
    }

    private var deleteTitle: String { "Delete " + (name.isEmpty ? "this" : name) + "?" }
    private var deleteMessage: String {
        switch kind {
        case .bill: return "Payments already logged stay in Activity."
        case .event: return "What you logged on it stays in Activity."
        case .planned: return "It comes off the plan."
        default: return "This can’t be undone."
        }
    }

    // MARK: Fields

    @ViewBuilder
    private func fields(_ L: Ledger) -> some View {
        if kind == .planned {
            plannedFields(L)
        } else {
            otherFields(L)
        }
    }

    @ViewBuilder
    private func otherFields(_ L: Ledger) -> some View {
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
            EmptyView()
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
            if let p = planned {
                name = p.name
                amount = p.cost > 0 ? MacMoney.field(p.cost) : ""
                month = MacBuys.month(p) ?? ""
                buyKind = p.kind == "need" ? "need" : "want"
                note = p.note ?? ""
                icon = MacBuys.icon(p)
                savedText = MacBuys.saved(p) > 0 ? MacMoney.field(MacBuys.saved(p)) : ""
            } else {
                month = DateKit.addMonths(L.calendarYm, 3)
                voteA = store.me == .a
                voteB = store.me == .b
            }
        case .event:
            if let t = trip { name = t.name; amount = MacMoney.field(t.budget); when = t.when }
        }
    }

    private func save(_ L: Ledger) {
        let nm = name.trimmingCharacters(in: .whitespaces)
        if kind != .income && nm.isEmpty { error = "Give it a name."; return }
        let parsed: Double? = MacMoney.parse(amount)
        // A planned buy's cost is optional (0 until you know it).
        if kind != .planned {
            guard let v = parsed, v >= 0 else { error = "Add an amount."; return }
        }
        let amt: Double = max(0, parsed ?? 0)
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
            // The whole buy: votes as stored now (a new one's from here).
            var p = planned ?? Planned(id: "", name: nm, cost: amt, A: voteA, B: voteB)
            p.name = nm
            p.cost = amt
            p.month = month.isEmpty ? nil : month
            p.kind = buyKind
            let t = note.trimmingCharacters(in: .whitespacesAndNewlines)
            p.note = t.isEmpty ? nil : t
            p.icon = icon
            let s = max(0, MacMoney.parse(savedText) ?? 0)
            p.saved = s > 0 ? s : nil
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

    // MARK: Planned buy

    /// The planned buy (Plan7's sheet): the icon (click to pick another) and the name; Cost
    /// (− amount +, 100 a step, optional); When (the next 12 months, or none); Need or Want;
    /// an optional note; what's saved so far; the monthly set-aside with its little jar, live
    /// as you change them; whether it fits; both votes and, once you've both said yes, Bought it.
    @ViewBuilder
    private func plannedFields(_ L: Ledger) -> some View {
        let cur = planned
        let cost: Double = max(0, MacMoney.parse(amount) ?? 0)
        let saved: Double = max(0, MacMoney.parse(savedText) ?? 0)
        let months: Int = MacBuys.monthsLeft(L, month.isEmpty ? L.calendarYm : month)
        let per: Double = MacBuys.perMonth(cost: cost, saved: saved, months: months)
        let color: Color = cur.map { MacBuys.color(of: $0, L) } ?? MacBuys.newColor
        HStack(alignment: .bottom, spacing: 12) {
            Menu {
                ForEach(MacBuys.icons, id: \.self) { e in
                    Button(e) { icon = e }
                }
            } label: {
                MacBuyIcon(icon: icon, color: color, size: 52)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Pick an icon")
            .accessibilityLabel("Icon, \(icon)")
            .accessibilityHint("Picks another icon")
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel("What it is")
                GlassField(placeholder: "e.g. New sofa", text: $name)
            }
        }
        Cap("Cost").padding(.top, 6)
        HStack(spacing: 8) {
            RoundButton(icon: "minus", label: "\(L.money.f(100)) less", size: 44) { stepCost(-100) }
                .disabled(cost <= 0)
                .help("\(L.money.f(100)) less")
            GlassField(placeholder: "\(L.money.currency) · optional", text: $amount)
                .multilineTextAlignment(.center)
                .accessibilityLabel("Cost in \(L.money.currency)")
            RoundButton(icon: "plus", label: "\(L.money.f(100)) more", size: 44) { stepCost(100) }
                .help("\(L.money.f(100)) more")
        }
        Cap("When").padding(.top, 6)
        FlowRow(spacing: 6) {
            ForEach(MacBuys.monthChoices(L, keeping: month), id: \.self) { m in
                Chip(DateKit.monthName(m, short: true), on: month == m, compact: true) {
                    withAnimation(Motion.pick(reduce, Motion.quick)) { month = m }
                }
                .help(DateKit.monthLabel(m))
                .accessibilityLabel(DateKit.monthLabel(m))
            }
            Chip("No month", on: month.isEmpty, compact: true) {
                withAnimation(Motion.pick(reduce, Motion.quick)) { month = "" }
            }
            .help("Plan ahead shows it once you’ve both said yes, in the month it fits")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Month you expect to buy it")
        HStack(spacing: 8) {
            Chip("Need", on: buyKind == "need") { buyKind = "need" }
            Chip("Want", on: buyKind == "want") { buyKind = "want" }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Need or want")
        Cap("Note · optional").padding(.top, 6)
        GlassField(placeholder: "Colour, size, where to buy", text: $note)
        Cap("Saved so far").padding(.top, 6)
        GlassField(placeholder: "\(L.money.currency) 0", text: $savedText)
            .accessibilityLabel("Saved so far, in \(L.money.currency)")
        setAside(L, per: per, cost: cost, saved: saved).padding(.top, 4)
        if cost > 0 {
            Text(L.verdict(Planned(id: "", name: name, cost: cost, A: false, B: false)))
                .font(.geist(13)).foregroundStyle(Tok.sub2)
                .fixedSize(horizontal: false, vertical: true)
        }
        votes(L, cur).padding(.top, 4)
    }

    private func stepCost(_ d: Double) {
        let now: Double = max(0, MacMoney.parse(amount) ?? 0)
        let next: Double = max(0, now + d)
        amount = next > 0 ? MacMoney.field(next) : ""
    }

    /// The jar, "AED 400 a month" over "until January · AED 1,200 saved", on the lime-to-cyan
    /// wash. It follows the cost, month and saved as you change them.
    private func setAside(_ L: Ledger, per: Double, cost: Double, saved: Double) -> some View {
        let fill: Double = cost > 0 ? saved / cost : 0
        let big: String = cost <= 0 ? "Add a cost" : (month.isEmpty ? "Pick a month" : L.money.f(per))
        let until: String = month.isEmpty ? "No month yet" : "until " + DateKit.monthName(month)
        let line: String = until + " · \(L.money.f(saved)) saved"
        let ready: Bool = cost > 0 && !month.isEmpty
        let aria: String = ready ? "Set aside \(L.money.f(per)) a month, \(line)" : big
        let wash = LinearGradient(colors: [MacAheadInk.resA, MacAheadInk.resB], startPoint: .topLeading, endPoint: .bottomTrailing)
        return HStack(spacing: 14) {
            MacBuyJar(level: fill).frame(width: 34, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(big).font(.geist(24, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                    if ready {
                        Text(" a month").font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                    }
                }
                Text(line).font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14).padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 20, style: .circular).fill(wash))
        .animation(Motion.pick(reduce, Motion.quick), value: per)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    /// Each of you says yes (a stored buy's vote goes straight in); once you both have, Bought it.
    private func votes(_ L: Ledger, _ cur: Planned?) -> some View {
        let yesA: Bool = cur?.A ?? voteA
        let yesB: Bool = cur?.B ?? voteB
        let canBuy: Bool = cur != nil && yesA && yesB && (cur?.cost ?? 0) > 0
        let nameA = L.household.nameA
        let nameB = L.household.nameB
        return VStack(alignment: .leading, spacing: 8) {
            Cap("You both vote")
            FlowRow(spacing: 8) {
                Chip((yesA ? "✓ " : "") + nameA, on: yesA, compact: true) { vote(.a, cur) }
                    .accessibilityLabel(yesA ? "\(nameA) said yes" : "\(nameA) hasn’t said yes")
                Chip((yesB ? "✓ " : "") + nameB, on: yesB, compact: true) { vote(.b, cur) }
                    .accessibilityLabel(yesB ? "\(nameB) said yes" : "\(nameB) hasn’t said yes")
                if canBuy {
                    GlowButton("Bought it", icon: "checkmark", kind: .glass, compact: true) { confirmBuy = true }
                        .help("Logs it as a Shopping expense today and takes it off the plan")
                }
            }
            if let c = cur, !canBuy {
                let n: String = MacBuys.voteNote(L, c, both: "add a cost to mark it bought")
                Text(String(n.prefix(1).uppercased() + n.dropFirst()))
                    .font(.geist(12)).foregroundStyle(Tok.sub)
            }
        }
    }

    private func vote(_ who: Who, _ cur: Planned?) {
        if let p = cur {
            store.vote(p, who: who)
            return
        }
        if who == .a { voteA.toggle() } else { voteB.toggle() }
    }

    private func buy(_ L: Ledger) {
        if let p = planned { store.buyPlanned(p, account: L.mainAccountId ?? "") }
        router.close()
    }
}
