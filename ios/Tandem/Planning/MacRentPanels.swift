import SwiftUI

// The two rent set-ups in Tandem's side panel (Round 29: set-up opens in the side panel, never
// a sheet; Esc closes it, ⌘↩ saves): your own rent (`MacRentSetupPanel`, as the iPhone's
// RentSetupSheet) and your parents' rent (`MacParentsSetupPanel`, as ParentsSetupSheet, PR #43).
// Both write field by field, so what the other phone set elsewhere stays.

/// Your own rent only: the cheque, how often it's due and its next date (whose day is the cheque
/// day, `rentDay`), and when the share goes in: payday (`rentSaveDay` left out, so it follows the
/// pay) or a day of its own. Remove takes the jar off Budget (what went in stays recorded).
@MainActor
struct MacRentSetupPanel: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var amt = ""
    @State private var every = RentJar.defaultEvery
    @State private var date = Date()
    @State private var onPayday = true
    @State private var saveDay = 1
    @State private var loaded = false
    @State private var error = ""
    @State private var confirmRemove = false
    /// The next cheque's date and the cheque day as loaded: a day past a short month's end (the
    /// 31st shown as Feb 28) stays the 31st unless another date is picked.
    @State private var startIso = ""
    @State private var startDay = 0
    @FocusState private var focused: Bool

    var body: some View {
        if let L = store.ledger() {
            let h = L.household
            let isSet: Bool = RentJar.isSet(h)
            let payday: Int = Payday.day(h)
            let hasPay: Bool = Payday.hasPay(h)
            let remove: (() -> Void)? = isSet ? { confirmRemove = true } : nil
            PanelFrame(title: "Rent cheques", cap: isSet ? "Change the rent jar" : "Set up the rent jar") {
                Text("Your own rent only. Your parents' rent has a set-up of its own.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                FieldLabel("One rent cheque (\(L.money.currency))")
                TextField("", text: $amt, prompt: Text("e.g. 19500").foregroundStyle(Tok.placeholder))
                    .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .focused($focused)
                    .glassField()
                    .accessibilityLabel("One rent cheque")
                FieldLabel("How often it's due").padding(.top, 4)
                FlowRow(spacing: 8) {
                    ForEach(MacBKRent.choices, id: \.self) { n in
                        Chip(everyLabel(n), on: every == n, compact: true) { every = n }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("How often it's due")
                FieldLabel("Next rent cheque").padding(.top, 4)
                DatePicker("Next rent cheque", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .font(.geist(15, .medium))
                    .tint(Tok.cap)
                    .glassField()
                    .help("Its day is the day every rent cheque is dated")
                note("Rent cheque: \(chequeLine)")
                FieldLabel("Put the share in on").padding(.top, 8)
                FlowRow(spacing: 8) {
                    Chip(hasPay ? "Payday (\(RentJar.ordinal(payday)))" : "Payday", on: onPayday, compact: true) { onPayday = true }
                        .help("The share goes in when your pay comes in, and follows your payday if it changes")
                    Chip("Another day", on: !onPayday, compact: true) {
                        if onPayday { saveDay = payday }
                        onPayday = false
                    }
                    .help("Pick the day of the month the share goes in")
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Put the share in on")
                if !onPayday {
                    MacBKRow(label: "Each month on the", first: true) {
                        MacBKStepper(label: "Each month on the", value: RentJar.ordinal(saveDay), say: "the \(RentJar.ordinal(saveDay))",
                                     less: "A day earlier", more: "A day later", canLess: saveDay > 1, canMore: saveDay < 31,
                                     minus: { saveDay = max(1, saveDay - 1) }, plus: { saveDay = min(31, saveDay + 1) })
                    }
                }
                note(shareNote(L, payday: payday, hasPay: hasPay))
            } footer: {
                MacPanelFooter(error: error, saveTitle: isSet ? "Save" : "Set it up", canSave: canSave,
                               deleteTitle: "Remove", onDelete: remove) { save() }
            }
            .onAppear { load(L) }
            .onChange(of: amt) { _, _ in error = "" }
            .confirmationDialog("Take the rent jar off Budget?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { removeAll() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("What went in stays recorded; bills and entries stay as they are.")
            }
        }
    }

    private var canSave: Bool { (MacMoney.parse(amt) ?? 0) > 0 }

    /// The cheque day: the picked date's day (the loaded one while the date is as loaded).
    private var chequeDay: Int {
        if startDay > 0 && DateKit.iso(date) == startIso { return startDay }
        return DateKit.cal.component(.day, from: date)
    }

    /// "every 3 months on the 10th".
    private var chequeLine: String {
        let often: String = every == 1 ? "every month" : (every == 12 ? "once a year" : "every \(every) months")
        return "\(often) on the \(RentJar.ordinal(chequeDay))"
    }

    private func everyLabel(_ n: Int) -> String {
        switch n {
        case 1: return "Every month"
        case 12: return "Once a year"
        default: return "Every \(n) months"
        }
    }

    private func shareNote(_ L: Ledger, payday: Int, hasPay: Bool) -> String {
        let when: String
        if onPayday {
            when = hasPay ? "each payday (the \(RentJar.ordinal(payday)))" : "each payday (set your pay under Budget › Income)"
        } else {
            when = "on the \(RentJar.ordinal(saveDay)) of each month"
        }
        guard let a = MacMoney.parse(amt), a > 0 else {
            return "A share of it goes into the jar \(when), so the cheque is covered when it comes."
        }
        let share: Double = a / Double(max(1, every))
        return "\(L.money.f(share)) goes into the jar \(when)."
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func load(_ L: Ledger) {
        guard !loaded else { return }
        loaded = true
        let h = L.household
        if let a = h.rentAmt, a > 0 { amt = MacMoney.field(a) }
        every = RentJar.every(h)
        if let s = RentJar.state(h, today: L.todayIso) {
            date = DateKit.date(s.next)
        } else if let d = h.rentDate, d.count >= 10 {
            date = DateKit.date(d)
        }
        if RentJar.isSet(h) {
            startIso = DateKit.iso(date)
            startDay = RentJar.chequeDay(h)
        }
        onPayday = RentJar.followsPayday(h)
        saveDay = RentJar.saveDay(h)
        focused = !RentJar.isSet(h)
    }

    /// Field by field, so what the other phone set elsewhere stays.
    private func save() {
        guard let a = MacMoney.parse(amt), a > 0 else {
            error = "Type the amount of one rent cheque."
            return
        }
        var fields: [AnyHashable: Any] = [:]
        var drop: [String] = []
        fields["rentAmt"] = a
        fields["rentEvery"] = every
        fields["rentDate"] = DateKit.iso(date)
        fields["rentDay"] = chequeDay
        if onPayday {
            drop.append("rentSaveDay")
        } else {
            fields["rentSaveDay"] = max(1, min(31, saveDay))
        }
        store.updateHousehold(fields)
        store.removeHouseholdFields(drop)
        router.close()
    }

    /// Your own rent's set-up only: what went in (`rentIn`) and your parents' rent stay.
    private func removeAll() {
        store.removeHouseholdFields(["rentAmt", "rentEvery", "rentDate", "rentDay", "rentSaveDay"])
        router.close()
    }
}

/// Parents' rent's own set-up: the bill, the month of the first of its 12 cheques, the days each
/// cheque can be paid (from the bill's own day, written to the bill, to `parentsDayTo`) and the
/// category that is their rent (`parentsCat`; left out when it's the bill's own). Remove takes
/// Parents' rent off Budget; the bill, its paid cheques and the entries stay, and a bill day
/// this set-up moved goes back (`parentsBillDay`).
@MainActor
struct MacParentsSetupPanel: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var bill: String?
    @State private var from = ""
    @State private var dayFrom = 1
    @State private var dayTo = 1 + RentJar.parentsGrace
    /// The category picked; nil: the bill's own.
    @State private var cat: String?
    @State private var loaded = false
    @State private var confirmRemove = false

    var body: some View {
        if let L = store.ledger() {
            let h = L.household
            let bills: [Bill] = MacBKParents.bills(L)
            let isSet: Bool = !((h.parentsBill ?? "").isEmpty)
            let remove: (() -> Void)? = isSet ? { confirmRemove = true } : nil
            let picked: Bill? = bills.first { $0.id == bill }
            let start: Int = Period.startDay(of: h)
            PanelFrame(title: "Parents’ rent", cap: isSet ? "Change parents’ rent" : "Set up parents’ rent") {
                FieldLabel("The bill")
                note("The bill you pay your parents each month, 12 cheques a year. Add it under Bills first if it isn't there.")
                FlowRow(spacing: 8) {
                    ForEach(bills) { b in
                        Chip(b.name, on: bill == b.id, compact: true) { pick(b, L) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("The bill")
                if bills.isEmpty {
                    note("No bills yet.")
                    GlowButton("Add a bill", compact: true) { router.open(.item(.bill, who: nil, id: nil)) }
                }
                if let b = picked {
                    MacBKRow(label: "First of the 12 cheques", first: true) {
                        MacBKStepper(label: "First of the 12 cheques", value: DateKit.monthLabel(from, short: true),
                                     say: DateKit.monthLabel(from), less: "A month earlier", more: "A month later",
                                     minus: { from = DateKit.addMonths(from, -1) }, plus: { from = DateKit.addMonths(from, 1) })
                    }
                    .padding(.top, 6)
                    FieldLabel("When it can be paid").padding(.top, 6)
                    let r: ClosedRange<Int> = MacBKParents.fromRange(b, h)
                    VStack(spacing: 0) {
                        MacBKRow(label: "From the", first: true) {
                            MacBKStepper(label: "From the", value: RentJar.ordinal(dayFrom), say: "the \(RentJar.ordinal(dayFrom))",
                                         less: "A day earlier", more: "A day later",
                                         canLess: dayFrom > r.lowerBound, canMore: dayFrom < r.upperBound,
                                         minus: { setFrom(dayFrom - 1, r) }, plus: { setFrom(dayFrom + 1, r) })
                        }
                        MacBKRow(label: "Late after the") {
                            MacBKStepper(label: "Late after the", value: RentJar.ordinal(dayTo), say: "the \(RentJar.ordinal(dayTo))",
                                         less: "A day earlier", more: "A day later", canLess: dayTo > dayFrom, canMore: dayTo < 31,
                                         minus: { dayTo = max(dayFrom, dayTo - 1) }, plus: { dayTo = min(31, dayTo + 1) })
                        }
                    }
                    if start > 1 { note(startNote(r, start: start)) }
                    note("Parents' rent: \(RentJar.between(from: dayFrom, to: max(dayFrom, dayTo))). It's late only after the \(RentJar.ordinal(max(dayFrom, dayTo))).")
                    FieldLabel("Counted as").padding(.top, 6)
                    note("The category that is your parents' rent. It's never a jar on Budget, and what's in it, older entries too, counts once, with the cheques.")
                    catChips(L, b)
                }
            } footer: {
                MacPanelFooter(error: "", saveTitle: isSet ? "Save" : "Set it up", canSave: picked != nil,
                               deleteTitle: "Remove", onDelete: remove) { save(L) }
            }
            .onAppear { load(L) }
            .confirmationDialog("Take parents’ rent off Budget?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    MacBKParents.remove(store, L)
                    router.close()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The bill, its paid cheques and your entries stay as they are.")
            }
        }
    }

    private func setFrom(_ d: Int, _ r: ClosedRange<Int>) {
        dayFrom = min(r.upperBound, max(r.lowerBound, d))
        if dayTo < dayFrom { dayTo = dayFrom }
    }

    private func catChips(_ L: Ledger, _ b: Bill) -> some View {
        let rows: [BudgetRow] = MacBKParents.cats(L)
        let on: String = cat ?? b.cat
        return FlowRow(spacing: 8) {
            ForEach(rows) { r in
                Chip(r.id == b.cat ? "\(r.name) (the bill's)" : r.name, on: on == r.id, compact: true) { cat = r.id }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Category that is your parents' rent")
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.geist(13)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func startNote(_ r: ClosedRange<Int>, start: Int) -> String {
        let span: String = "from the \(RentJar.ordinal(r.lowerBound)) to the \(RentJar.ordinal(r.upperBound))"
        return "Your budget months start on the \(RentJar.ordinal(start)), so its first day stays \(span), in the same budget month as before."
    }

    private func pick(_ b: Bill, _ L: Ledger) {
        let changed: Bool = bill != b.id
        bill = b.id
        if from.count < 7 { from = L.calendarYm }
        guard changed else { return }
        let days = RentJar.parentsDays(L.household, bill: b)
        let r: ClosedRange<Int> = MacBKParents.fromRange(b, L.household)
        dayFrom = min(r.upperBound, max(r.lowerBound, days.from))
        dayTo = max(dayFrom, min(31, days.to))
        // A category picked for another bill stays picked; else it's this bill's own.
        if cat == b.cat { cat = nil }
    }

    private func load(_ L: Ledger) {
        guard !loaded else { return }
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

    private func save(_ L: Ledger) {
        guard let id = bill else { return }
        MacBKParents.save(store, L, bill: id, from: from, dayFrom: dayFrom, dayTo: dayTo, cat: cat)
        router.close()
    }
}
