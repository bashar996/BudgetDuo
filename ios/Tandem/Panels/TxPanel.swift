import SwiftUI

/// Add or edit an entry (Duo5Add, as a side panel): Expense / Income / Move, the amount, the
/// place, the category grid with what's left in it, who, paid from (and to, for a move), pot
/// deposits and withdrawals, the date, a note, and Delete with Undo. A loan payment or bill
/// payment keeps its link (from the entry, or from the preset it was opened with).
@MainActor
struct TxPanel: View {
    var tx: Tx?
    var preset: TxPreset?

    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var type: TxType = .expense
    @State private var amount = ""
    @State private var name = ""
    @State private var cat = ""
    @State private var who: Who = .joint
    @State private var acct = ""
    @State private var to = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var pot: String? = nil
    @State private var potDir: PotDirection? = nil
    @State private var billId: String? = nil
    @State private var debtId: String? = nil
    @State private var debtPart: String? = nil
    @State private var error = ""
    @State private var seeded = false
    @State private var allCats = false
    @State private var catGroup: CatGroup? = nil
    @State private var pickingDate = false
    @State private var allAccounts = false
    @FocusState private var amountFocused: Bool

    var body: some View {
        if let L = store.ledger() {
            let del: (() -> Void)? = tx == nil ? nil : { delete() }
            PanelFrame(title: title(L), cap: tx == nil ? "Log spending" : "Entry") {
                content(L)
            } footer: {
                MacPanelFooter(error: error, saveTitle: tx == nil ? "Save entry" : "Save changes", onDelete: del) { save(L) }
            }
            .onAppear { seed(L) }
            .onChange(of: amount) { _, _ in error = "" }
            .onChange(of: acct) { _, _ in error = "" }
            .onChange(of: to) { _, _ in error = "" }
        }
    }

    private func goal(_ L: Ledger) -> Goal? { pot.flatMap { id in L.goals.first { $0.id == id } } }

    private func title(_ L: Ledger) -> String {
        if let g = goal(L) { return (potDir == .out ? "Withdraw from " : "Add to ") + g.name }
        return tx == nil ? "New entry" : "Edit entry"
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ L: Ledger) -> some View {
        let g = goal(L)
        if g == nil { typeChips }
        amountField(L)
        if let g { potInfo(L, g) }
        loanInfo(L)
        GlassField(placeholder: type == .income ? "Where from? e.g. Salary" : "What was it? e.g. Carrefour", text: $name)
        if type == .expense { categories(L) }
        if type != .transfer {
            Cap(type == .income ? "Who earned it" : "Who spent it").padding(.top, 4)
            MacWhoChips(ledger: L, who: $who)
        }
        Group {
            accountBlock(L, g)
            dateBlock
            GlassField(placeholder: "Note (optional)", text: $note)
            if tx == nil && g == nil {
                Button("Have a statement? Import it instead") { router.open(.importStatement(acct: acct.isEmpty ? nil : acct)) }
                    .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 44)
            }
        }
    }

    private var typeChips: some View {
        HStack(spacing: 8) {
            Chip("Expense", on: type == .expense, compact: true) { setType(.expense) }
            Chip("Income", on: type == .income, compact: true) { setType(.income) }
            Chip("Move", on: type == .transfer, compact: true) { setType(.transfer) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Entry type")
    }

    private func setType(_ t: TxType) {
        type = t
        if t == .transfer, to.isEmpty || to == acct, let L = store.ledger() {
            to = L.accounts.first { $0.id != acct }?.id ?? ""
        }
    }

    private func amountField(_ L: Ledger) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(L.money.currency).font(.geist(18, .medium)).foregroundStyle(Tok.sub)
            TextField("", text: $amount, prompt: Text("0").foregroundStyle(Tok.dim))
                .font(.geist(48)).tracking(em: -0.03, size: 48)
                .foregroundStyle(Tok.text)
                .focused($amountFocused)
                .accessibilityLabel("Amount in \(L.money.currency)")
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Tok.field)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(amountFocused ? Tok.cap.opacity(0.55) : Tok.fieldBorder, lineWidth: 1)))
    }

    private func potInfo(_ L: Ledger, _ g: Goal) -> some View {
        let text: String = potDir == .out
            ? "Comes out of \(g.name) in \(L.accountName(g.acct)). \(L.money.f(L.saved(g))) is in the pot right now."
            : "Goes into \(g.name), kept in \(L.accountName(g.acct))."
        return Text(text).font(.geist(13)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func loanInfo(_ L: Ledger) -> some View {
        if type == .expense, let id = debtId, let loan = L.debts.first(where: { $0.id == id }) {
            Text(loanText(loan)).font(.geist(13)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
        }
        if let b = billId, let bill = L.bills.first(where: { $0.id == b }) {
            Text("Pays the bill \(bill.name). Deleting it marks the bill unpaid again.")
                .font(.geist(13)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func loanText(_ loan: Debt) -> String {
        let part: String = debtPart ?? "installment"
        if Loans.isPlan(loan) {
            let what: String
            switch part {
            case "fee": what = "Processing fee"
            case "extra": what = "Early closure"
            default: what = "Installment"
            }
            return what + " of the \(loan.name) installment plan, posted by Tandem. Deleting it won’t post it again."
        }
        let what: String = part == "extra" ? "Extra payment" : "Installment"
        return what + " on \(loan.name). Changing or deleting it updates the loan."
    }

    // MARK: Categories

    private func leftText(_ L: Ledger) -> String {
        guard let r = L.rows.first(where: { $0.id == cat }) else { return "" }
        if r.avail <= 0 { return "No limit set for \(r.name)" }
        return r.left < 0 ? L.money.f(-r.left) + " over in " + r.name : L.money.f(r.left) + " left in " + r.name
    }

    private func recentCats(_ L: Ledger) -> [BudgetRow] {
        var seen: [String] = []
        for t in L.tx where t.type == .expense && !seen.contains(t.cat) {
            if L.rows.contains(where: { $0.id == t.cat }) { seen.append(t.cat) }
            if seen.count >= 5 { break }
        }
        if !cat.isEmpty && !seen.contains(cat) && L.rows.contains(where: { $0.id == cat }) { seen.insert(cat, at: 0) }
        if seen.count < 5 {
            for r in L.rows where !seen.contains(r.id) {
                seen.append(r.id)
                if seen.count >= 5 { break }
            }
        }
        let ids = Array(seen.prefix(5))
        return ids.compactMap { id in L.rows.first { $0.id == id } }
    }

    @ViewBuilder
    private func categories(_ L: Ledger) -> some View {
        let many = L.rows.count >= 24
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 5)
        HStack(alignment: .firstTextBaseline) {
            Cap("Category")
            Spacer(minLength: 8)
            Text(leftText(L)).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
        }
        .padding(.top, 4)
        if many && !allCats {
            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(recentCats(L)) { r in tile(r) }
                CategoryTile(icon: "⋯", name: "All \(L.rows.count)", on: false) { allCats = true }
            }
        } else {
            if many {
                HStack(spacing: 6) {
                    Chip("All", on: catGroup == nil, compact: true) { catGroup = nil }
                    ForEach(Catalog.groups, id: \.0) { g in
                        Chip(g.1, on: catGroup == g.0, compact: true) { catGroup = g.0 }
                    }
                    Spacer(minLength: 0)
                    Button("Fewer") { allCats = false; catGroup = nil }
                        .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                }
            }
            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(L.rows.filter { catGroup == nil || $0.group == catGroup }) { r in tile(r) }
            }
        }
    }

    private func tile(_ r: BudgetRow) -> some View {
        CategoryTile(icon: Catalog.emoji(r.id), name: r.name, on: cat == r.id) { cat = r.id; error = "" }
            .help(r.name)
    }

    // MARK: Accounts

    private func pickable(_ L: Ledger, _ g: Goal?) -> [Account] {
        if g != nil { return L.accounts.filter { $0.type == .current || $0.type == .cash } }
        return L.accounts
    }

    @ViewBuilder
    private func accountBlock(_ L: Ledger, _ g: Goal?) -> some View {
        let list = pickable(L, g)
        let isX = type == .transfer
        if L.accounts.isEmpty {
            Text("Add an account first, under Accounts.").font(.geist(13)).foregroundStyle(Tok.hot)
            GlowButton("Add an account", icon: "plus", compact: true) {
                router.go(.accounts)
                router.open(.account(nil, preset: nil))
            }
        } else {
            if !(g != nil && potDir == .out) {
                Cap(isX ? "From" : type == .income ? "Into account" : "Paid from").padding(.top, 4)
                accountChips(list, selection: $acct)
            }
            if isX && !(g != nil && potDir != .out) {
                Cap("To").padding(.top, 4)
                accountChips(list.filter { $0.id != acct }, selection: $to)
            }
        }
    }

    /// Up to six accounts as chips; with more, the three most used plus a menu with all of them.
    @ViewBuilder
    private func accountChips(_ list: [Account], selection: Binding<String>) -> some View {
        if list.count <= 6 || allAccounts {
            FlowRow(spacing: 8) {
                ForEach(list) { a in
                    Chip(label(a), on: selection.wrappedValue == a.id, compact: true) { selection.wrappedValue = a.id }
                }
            }
        } else {
            let recent: [Account] = recentAccounts(list, current: selection.wrappedValue)
            FlowRow(spacing: 8) {
                ForEach(recent) { a in
                    Chip(label(a), on: selection.wrappedValue == a.id, compact: true) { selection.wrappedValue = a.id }
                }
                Menu {
                    ForEach(list) { a in Button(label(a)) { selection.wrappedValue = a.id } }
                } label: {
                    HStack(spacing: 6) {
                        Text("All \(list.count)").font(.geist(13, .medium))
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Tok.sub2)
                    .padding(.horizontal, 14).frame(minHeight: 38)
                    .background(Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1)))
                    .contentShape(Capsule())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("All accounts")
            }
        }
    }

    private func label(_ a: Account) -> String { a.name + (a.last4.map { $0.isEmpty ? "" : " ·· " + $0 } ?? "") }

    private func recentAccounts(_ list: [Account], current: String) -> [Account] {
        var ids: [String] = []
        if !current.isEmpty { ids.append(current) }
        for t in store.tx where ids.count < 3 {
            if !ids.contains(t.acct), list.contains(where: { $0.id == t.acct }) { ids.append(t.acct) }
        }
        for a in list where ids.count < 3 && !ids.contains(a.id) { ids.append(a.id) }
        return ids.compactMap { id in list.first { $0.id == id } }
    }

    // MARK: Date

    private var dateBlock: some View {
        let cal = DateKit.cal
        let isToday = cal.isDateInToday(date)
        let isYesterday = cal.isDateInYesterday(date)
        let other = !isToday && !isYesterday
        return VStack(alignment: .leading, spacing: 8) {
            Cap("Date").padding(.top, 4)
            HStack(spacing: 8) {
                Chip("Today", on: isToday, compact: true) { date = Date(); pickingDate = false }
                Chip("Yesterday", on: isYesterday, compact: true) {
                    date = cal.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                    pickingDate = false
                }
                Chip(other ? DateKit.dayLabel(DateKit.iso(date)) : "Pick a date", on: other || pickingDate, compact: true) { pickingDate = true }
            }
            if pickingDate || other {
                DatePicker("Date", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.field)
                    .labelsHidden()
                    .font(.geist(14))
                    .glassField()
                    .frame(maxWidth: 220)
            }
        }
    }

    // MARK: Load, save, delete

    private func seed(_ L: Ledger) {
        guard !seeded else { return }
        seeded = true
        if let t = tx {
            type = t.type; amount = MacMoney.field(t.amt); name = t.name; cat = t.cat; who = t.who
            acct = t.acct; to = t.to ?? ""; date = DateKit.date(t.date); note = t.note ?? ""
            pot = t.pot; potDir = t.potDir; billId = t.billId; debtId = t.debtId; debtPart = t.debtPart
            return
        }
        let p = preset ?? TxPreset()
        type = p.type ?? .expense
        amount = p.amt.map { MacMoney.field($0) } ?? ""
        name = p.name ?? ""
        cat = p.cat ?? L.catOr("groceries")
        who = p.who ?? store.me
        acct = p.acct ?? L.mainAccountId ?? ""
        to = p.to ?? ""
        date = p.date.map { DateKit.date($0) } ?? Date()
        pot = p.pot; potDir = p.potDir; billId = p.billId; debtId = p.debtId; debtPart = p.debtPart
        if let g = goal(L) {
            // A pot move: a transfer into (or out of) the pot's account.
            type = .transfer
            let cash: [Account] = L.accounts.filter { $0.type == .current || $0.type == .cash }
            let other: String = (cash.first { $0.id != g.acct } ?? cash.first)?.id ?? ""
            if potDir == .out {
                if p.acct == nil { acct = g.acct }
                if p.to == nil { to = other }
            } else {
                if potDir == nil { potDir = .into }
                if p.to == nil { to = g.acct }
                if p.acct == nil { acct = other }
            }
        } else if type == .transfer && to.isEmpty {
            to = L.accounts.first { $0.id != acct }?.id ?? ""
        }
        amountFocused = true
    }

    private func save(_ L: Ledger) {
        guard let amt = MacMoney.parse(amount), amt > 0 else { error = "Add an amount first."; return }
        if L.accounts.isEmpty { error = "Add an account first, under Accounts."; return }
        let isX = type == .transfer, isInc = type == .income
        if isX && (acct.isEmpty || to.isEmpty || acct == to) { error = "Pick two different accounts."; return }
        if acct.isEmpty { error = "Pick an account."; return }
        let catId: String
        if isX { catId = "transfer" }
        else if isInc { catId = "income" }
        else if cat.isEmpty || cat == "income" || cat == "transfer" { catId = L.catOr("groceries") }
        else { catId = cat }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let nm: String = trimmed.isEmpty ? (isX ? "Transfer" : isInc ? "Income" : L.categoryName(catId)) : trimmed
        let existing: Tx? = tx.flatMap { t in store.tx.first { $0.id == t.id } } ?? tx
        let n = note.trimmingCharacters(in: .whitespaces)
        let linked = type == .expense && debtId != nil
        let t = Tx(id: tx?.id ?? "", date: DateKit.iso(date), name: nm, cat: catId, amt: (amt * 100).rounded() / 100, who: who, type: type,
                   note: n.isEmpty ? nil : n, billId: billId, acct: acct, to: isX ? to : nil, pot: isX ? pot : nil,
                   potDir: isX ? potDir : nil, createdAt: existing?.createdAt,
                   debtId: linked ? debtId : nil, debtPart: linked ? (debtPart ?? "installment") : nil,
                   importId: existing?.importId, source: existing?.source, via: existing?.via,
                   ask: existing?.cat == catId ? existing?.ask : nil)
        store.save(t)
        router.close()
    }

    private func delete() {
        guard let t = tx else { return }
        let current: Tx = store.tx.first { $0.id == t.id } ?? t
        let back: MacPanel? = router.panelBack
        router.delete(current, store)
        // Back to the panel this entry was opened from (a loan's payments), else closed.
        router.panelBack = nil
        router.panel = back
    }
}
