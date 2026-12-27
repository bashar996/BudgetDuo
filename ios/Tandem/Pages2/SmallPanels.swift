import SwiftUI

// Side panels: log spending on a trip (ContribPanel), a savings pot (PotPanel), an account
// (AccountPanel) and an asset (AssetPanel). Each public panel wraps a form keyed by what it
// edits, so opening another item always starts from that item's values.
// Electron: desktop/src/panels/{ContribPanel,PotPanel,AcctPanel,AssetPanel}.tsx.

/// Delete + Save at the bottom of a panel, with the error line above.
@MainActor
struct M2PanelFooter: View {
    var err: String
    var saveTitle: String = "Save"
    var canDelete = false
    var deleteTitle: String = "Delete"
    var onDelete: () -> Void = {}
    var onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !err.isEmpty {
                Text(err).font(.geist(13, .medium)).foregroundStyle(Tok.hot)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
            }
            HStack(spacing: 10) {
                if canDelete {
                    GlowButton(deleteTitle, kind: .danger, action: onDelete)
                }
                GlowButton(saveTitle, kind: .primary, full: true, action: onSave)
                    .keyboardShortcut(.defaultAction)
                    .background {
                        // ⌘↩ saves too, as in every side panel (Return already does).
                        Button("Save", action: onSave)
                            .keyboardShortcut(.return, modifiers: .command)
                            .opacity(0)
                            .frame(width: 0, height: 0)
                            .accessibilityHidden(true)
                    }
            }
        }
    }
}

// MARK: Log spending on a trip

@MainActor
struct ContribPanel: View {
    var trip: Trip
    var body: some View {
        M2ContribForm(trip: trip).id(trip.id)
    }
}

@MainActor
private struct M2ContribForm: View {
    var trip: Trip
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var amt = ""
    @State private var acct = ""
    @State private var err = ""

    var body: some View {
        let L = store.ledger()
        let live: Trip = L?.trips.first { $0.id == trip.id } ?? trip
        let accounts: [Account] = (L?.accounts ?? []).filter { $0.type != .invest }
        PanelFrame(title: "Spend on \(live.name)", cap: "Log spend", content: {
            M2Field(label: "Amount (\(L?.money.currency ?? ""))", placeholder: "0", text: $amt)
            FlowRow(spacing: 8) {
                ForEach([100.0, 250, 500, 1000], id: \.self) { v in
                    Chip("+" + Money(currency: "").num(v), on: false, compact: true) {
                        err = ""
                        amt = m2Plain((m2Parse(amt) ?? 0) + v)
                    }
                }
            }
            if !accounts.isEmpty {
                FieldLabel("Paid from").padding(.top, 6)
                FlowRow(spacing: 8) {
                    ForEach(accounts) { a in Chip(a.name, on: acct == a.id, compact: true) { acct = a.id } }
                }
            }
            if let L {
                GlowBar(ratio: live.budget > 0 ? live.spent / live.budget : 0, hot: live.spent > live.budget).padding(.top, 8)
                M2Note("\(L.money.f(live.spent)) of \(L.money.f(live.budget)) spent so far. It’s logged as a \(L.categoryName(L.catOr("travel"))) expense today.")
            }
        }, footer: {
            M2PanelFooter(err: err, saveTitle: "Log spend", onSave: save)
        })
        .onAppear { if acct.isEmpty { acct = L?.mainAccountId ?? "" } }
    }

    private func save() {
        guard let v = m2Parse(amt), v > 0 else { err = "Add an amount first."; return }
        guard let L = store.ledger() else { return }
        store.spendOnTrip(trip, amount: v, account: acct.isEmpty ? (L.mainAccountId ?? "") : acct)
        router.close()
    }
}

// MARK: Savings pot

@MainActor
struct PotPanel: View {
    var goal: Goal?
    var body: some View {
        M2PotForm(goal: goal).id(goal?.id ?? "new")
    }
}

@MainActor
private struct M2PotForm: View {
    var goal: Goal?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var target = ""
    @State private var monthly = ""
    @State private var acct = ""
    @State private var hasDue = false
    @State private var due = ""
    @State private var roundUps = false
    @State private var err = ""
    @State private var confirmDelete = false
    @State private var loaded = false

    var body: some View {
        let L = store.ledger()
        let savings: [Account] = (L?.accounts ?? []).filter { $0.type == .save }
        PanelFrame(title: goal == nil ? "New savings pot" : "Edit pot", cap: "Savings", content: {
            M2Field(label: "Name", placeholder: "e.g. New car", text: $name)
            HStack(alignment: .top, spacing: 10) {
                M2Field(label: "Target (\(L?.money.currency ?? ""))", placeholder: "0", text: $target)
                M2Field(label: "Auto-save each payday", placeholder: "0", text: $monthly)
            }
            SwitchRow(title: "Needed by a date", sub: hasDue ? nil : "No deadline", isOn: $hasDue, first: true)
            if hasDue {
                HStack {
                    Text("Needed by").font(.geist(14)).foregroundStyle(Tok.sub)
                    Spacer()
                    M2Stepper(value: DateKit.monthLabel(due, short: true), less: "Earlier month", more: "Later month",
                              onMinus: { due = DateKit.addMonths(due, -1) }, onPlus: { due = DateKit.addMonths(due, 1) })
                }
            }
            FieldLabel("Kept in").padding(.top, 6)
            if savings.isEmpty {
                M2Note("No savings account yet. Add one under Accounts so the pot has a home.", color: Tok.hot)
                GlowButton("Add a savings account", icon: "plus", kind: .outline, compact: true) {
                    router.open(.account(nil, preset: .save), back: .pot(goal))
                }
            } else {
                FlowRow(spacing: 8) {
                    ForEach(savings) { a in Chip(a.name, on: acct == a.id, compact: true) { acct = a.id; err = "" } }
                }
            }
            SwitchRow(title: "Round-ups go to this pot", sub: "Also where extra money goes", isOn: $roundUps)
            if let g = goal, let L {
                M2Note("\(L.money.f(L.saved(g))) saved so far. Deposits and withdrawals change it; editing never does.")
            }
        }, footer: {
            M2PanelFooter(err: err, canDelete: goal != nil, onDelete: { confirmDelete = true }, onSave: save)
        })
        .onAppear(perform: load)
        .confirmationDialog(goal.map { "Delete \($0.name)?" } ?? "Delete pot?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete pot", role: .destructive, action: delete)
            Button("Keep it", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    private var deleteMessage: String {
        guard let g = goal, let L = store.ledger() else { return "" }
        let saved = L.saved(g)
        return saved > 0
            ? "\(L.money.f(saved)) is set aside in this pot. The money stays in \(L.accountName(g.acct)); it just stops being earmarked."
            : "Nothing is saved in this pot yet, so it can go straight away."
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        let L = store.ledger()
        due = DateKit.addMonths(L?.calendarYm ?? DateKit.ym(Date()), 12)
        if let g = goal {
            name = g.name
            target = m2Plain(g.target)
            monthly = g.monthly > 0 ? m2Plain(g.monthly) : ""
            acct = g.acct
            if let d = g.due, !d.isEmpty { hasDue = true; due = String(d.prefix(7)) }
            roundUps = L?.household.roundUpPot == g.id
        } else {
            acct = L?.accounts.first { $0.type == .save }?.id ?? ""
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { err = "Give it a name."; return }
        guard let t = m2Parse(target), t > 0 else { err = "Add a target amount."; return }
        guard !acct.isEmpty else { err = "Add a savings account first, so the pot has a home."; return }
        let m = max(0, m2Parse(monthly) ?? 0)
        // Auto-save is on for a new pot with a payday amount; 0 turns it off.
        let auto: Bool = m > 0 ? (goal.map { ($0.auto ?? false) || $0.monthly == 0 } ?? true) : false
        // New pots start at 0; an edited pot keeps what's in it.
        let g = Goal(id: goal?.id ?? "", name: n, target: t, startSaved: goal?.startSaved ?? 0, monthly: m,
                     acct: acct, due: hasDue ? due : nil, auto: auto, createdAt: goal?.createdAt,
                     pic: goal?.pic)
        let id = store.save(g)
        let current: String? = store.household?.roundUpPot
        if roundUps {
            if current != id { store.setRoundUpPot(id) }
        } else if current == id {
            store.setRoundUpPot(nil)
        }
        router.close()
    }

    private func delete() {
        guard let g = goal else { return }
        store.deleteGoal(g.id)
        if store.household?.roundUpPot == g.id { store.setRoundUpPot(nil) }
        router.panelBack = nil
        router.close()
    }
}

// MARK: Account

@MainActor
struct AccountPanel: View {
    var account: Account?
    var preset: AccountType?
    var body: some View {
        M2AccountForm(account: account, preset: preset).id((account?.id ?? "new") + (preset?.rawValue ?? ""))
    }
}

@MainActor
private struct M2AccountForm: View {
    var account: Account?
    var preset: AccountType?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var type: AccountType = .current
    @State private var who: Who = .joint
    @State private var bank = ""
    @State private var last4 = ""
    @State private var balance = ""
    @State private var limit = ""
    @State private var apy = ""
    @State private var cardApr = ""
    @State private var cost = ""
    @State private var statementDay = ""
    @State private var dueDay = ""
    @State private var minPct = ""
    @State private var minFloor = ""
    @State private var err = ""
    @State private var confirmDelete = false
    @State private var loaded = false

    var body: some View {
        let L = store.ledger()
        let cur: String = L?.money.currency ?? ""
        PanelFrame(title: account == nil ? "New account" : "Edit account", cap: "Accounts", content: {
            Group {
                M2Field(label: "Name", placeholder: "e.g. Joint current account", text: $name)
                FieldLabel("Type").padding(.top, 4)
                FlowRow(spacing: 8) {
                    ForEach(AccountType.allCases) { t in Chip(t.label, on: type == t, compact: true) { type = t; err = "" } }
                }
                FieldLabel("Whose is it").padding(.top, 4)
                HStack(spacing: 8) {
                    ForEach([Who.joint, .a, .b]) { w in Chip(L?.name(w) ?? w.rawValue, on: who == w, compact: true) { who = w } }
                }
            }
            M2Field(label: type == .card ? "Amount owed now (\(cur))" : "Balance now (\(cur))", placeholder: "0", text: $balance)
            if type == .card { cardFields(cur) }
            if type == .invest {
                M2Field(label: "Amount you put in (optional)", placeholder: "Optional", text: $cost)
                M2Note("Net worth shows the gain: what it’s worth now minus what you put in.")
            }
            if type == .save || type == .invest {
                M2Field(label: "Interest a year (%)", placeholder: "Optional", text: $apy)
            }
            HStack(alignment: .top, spacing: 10) {
                M2Field(label: "Bank or provider", placeholder: "Optional", text: $bank)
                M2Field(label: "Last 4 digits", placeholder: "Optional", text: $last4)
            }
            if account != nil {
                M2Note("Change the balance to what it is today; entries already logged keep counting.")
            }
        }, footer: {
            M2PanelFooter(err: err, canDelete: account != nil, onDelete: { confirmDelete = true }, onSave: save)
        })
        .onAppear(perform: load)
        .confirmationDialog(account.map { "Delete \($0.name)?" } ?? "Delete account?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete account", role: .destructive, action: delete)
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("Entries that used this account stay, but won’t count towards any balance.")
        }
    }

    @ViewBuilder
    private func cardFields(_ cur: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            M2Field(label: "Credit limit", placeholder: "Optional", text: $limit)
            M2Field(label: "Interest rate (APR %)", placeholder: "\(m2Pct(Loans.cardDefaults.apr)) if left empty", text: $cardApr)
        }
        HStack(alignment: .top, spacing: 10) {
            M2Field(label: "Statement day", placeholder: "Day 1–31", text: $statementDay)
            M2Field(label: "Payment due day", placeholder: "Day 1–31", text: $dueDay)
        }
        HStack(alignment: .top, spacing: 10) {
            M2Field(label: "Minimum %", placeholder: m2Pct(Loans.cardDefaults.minPct), text: $minPct)
            M2Field(label: "Minimum at least (\(cur))", placeholder: m2Plain(Loans.cardDefaults.minFloor), text: $minFloor)
        }
        M2Note("The minimum payment is that % of what’s owed, but never less than the amount on the right.")
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if account == nil, let preset { type = preset }
        guard let a = account, let L = store.ledger() else { return }
        name = a.name; type = a.type; who = a.who; bank = a.bank ?? ""; last4 = a.last4 ?? ""
        let b = L.balance(a)
        balance = m2Plain(a.type == .card ? -b : b)
        limit = a.limit.map(m2Plain) ?? ""
        apy = a.apy.map(m2Plain) ?? ""
        cardApr = a.apr.map(m2Plain) ?? ""
        cost = a.cost.map(m2Plain) ?? ""
        statementDay = a.statementDay.map { String($0) } ?? ""
        dueDay = a.dueDay.map { String($0) } ?? ""
        minPct = a.minPct.map(m2Plain) ?? ""
        minFloor = a.minFloor.map(m2Plain) ?? ""
    }

    /// A day of the month typed in: nil when empty, 0 when it isn't 1–31.
    private func day(_ s: String) -> Int? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return nil }
        guard let n = Int(t), n >= 1, n <= 31 else { return 0 }
        return n
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { err = "Give it a name."; return }
        let typed: Double
        if balance.trimmingCharacters(in: .whitespaces).isEmpty {
            typed = 0
        } else if let v = m2Parse(balance) {
            typed = v
        } else {
            err = "Add the balance as it stands today."
            return
        }
        let card = type == .card
        if card && (day(statementDay) == 0 || day(dueDay) == 0) {
            err = "Statement and due days are days of the month, 1 to 31."
            return
        }
        let entered: Double = card ? -abs(typed) : typed
        // Keep the entries' effect and set the opening so today's balance is what was typed.
        var opening = entered
        if let a = account, let L = store.ledger() { opening = a.opening + (entered - L.balance(a)) }
        let digits: String = String(last4.filter { $0.isASCII && $0.isNumber }.suffix(4))
        let b = bank.trimmingCharacters(in: .whitespaces)
        // Worked out one by one, so the initializer call stays cheap to type-check.
        let costIn: Double? = m2Parse(cost).flatMap { (v: Double) -> Double? in v > 0 ? v : nil }
        let minPctIn: Double? = m2Parse(minPct).flatMap { (v: Double) -> Double? in v >= 0 ? v : nil }
        let minFloorIn: Double? = m2Parse(minFloor).flatMap { (v: Double) -> Double? in v >= 0 ? v : nil }
        let acct = Account(id: account?.id ?? "", name: n, type: type, who: who,
                           bank: b.isEmpty ? nil : b, last4: digits.isEmpty ? nil : digits,
                           opening: opening, limit: card ? m2Parse(limit) : nil,
                           apy: (type == .save || type == .invest) ? m2Parse(apy) : nil,
                           apr: card ? m2Parse(cardApr) : nil,
                           cost: type == .invest ? costIn : nil,
                           createdAt: account?.createdAt,
                           statementDay: card ? day(statementDay) : nil,
                           dueDay: card ? day(dueDay) : nil,
                           minPct: card ? minPctIn : nil,
                           minFloor: card ? minFloorIn : nil)
        store.save(acct)
        router.close()
    }

    private func delete() {
        guard let a = account else { return }
        store.deleteAccount(a.id)
        router.panelBack = nil
        router.close()
    }
}

// MARK: Asset

@MainActor
struct AssetPanel: View {
    var id: String?
    var body: some View {
        M2AssetForm(id: id).id(id ?? "new")
    }
}

@MainActor
private struct M2AssetForm: View {
    var id: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var kind = "property"
    @State private var value = ""
    @State private var err = ""
    @State private var confirmDelete = false
    @State private var loaded = false

    private var editing: Asset? { id.flatMap { i in store.assets.first { $0.id == i } } }

    var body: some View {
        let cur: String = store.household?.currency ?? ""
        PanelFrame(title: editing == nil ? "New asset" : "Edit asset", cap: "Net worth", content: {
            M2Field(label: "Name", placeholder: "e.g. Our flat", text: $name)
            FieldLabel("Kind").padding(.top, 4)
            FlowRow(spacing: 8) {
                ForEach(Asset.kinds, id: \.id) { k in Chip(k.label, on: kind == k.id, compact: true) { kind = k.id } }
            }
            M2Field(label: "What it’s worth today (\(cur))", placeholder: "0", text: $value)
            M2Note("Valued by hand; entries never move it. Update it now and then.")
        }, footer: {
            M2PanelFooter(err: err, canDelete: editing != nil, onDelete: { confirmDelete = true }, onSave: save)
        })
        .onAppear(perform: load)
        .confirmationDialog(editing.map { "Delete \($0.name)?" } ?? "Delete asset?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Delete asset", role: .destructive, action: delete)
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("It comes off your net worth.")
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let a = editing else { return }
        name = a.name; kind = a.kind; value = m2Plain(a.value)
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { err = "Give it a name."; return }
        guard let v = m2Parse(value) else { err = "Add an amount."; return }
        let old = editing
        store.save(Asset(id: old?.id ?? "", name: n, kind: kind, value: v, createdAt: old?.createdAt))
        router.close()
    }

    private func delete() {
        guard let a = editing else { return }
        store.deleteAsset(a.id)
        router.panelBack = nil
        router.close()
    }
}
