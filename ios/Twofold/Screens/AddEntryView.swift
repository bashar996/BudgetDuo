import SwiftUI

/// Full-screen entry with the keypad (Duo5Add).
/// Open Duo / wide: the left half has the type chips, the date, the amount, the name and the
/// category grid; the right half has who, the account, the keypad and Save.
/// Folded / phone: one column. The top (type, amount, name) stays put, the categories, who,
/// account and date scroll in between, and the keypad and Save are pinned at the bottom, so
/// Save is never pushed off, even on an iPhone SE. While the name is being typed the keypad
/// steps aside, so the system keyboard never covers Save.
@MainActor
struct AddEntryView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var d: EntryDraft
    @State private var confirmDelete = false
    /// "All" categories sheet (24 or more categories).
    @State private var allCategories = false
    /// Which account list the "All" sheet is picking for.
    @State private var accountSheet: AddAccountPick?
    @State private var pickingDate = false
    /// Typing the name (the system keyboard is up).
    @FocusState private var naming: Bool

    init(draft: EntryDraft) { _d = State(initialValue: draft) }

    private static let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]
    private static let typeChoices: [(TxType, String)] = [(.expense, "Expense"), (.income, "Income"), (.transfer, "Move")]
    /// From this many categories on, the grid shows 5 recent ones and an "All" tile.
    private static let manyCategories = 24

    var body: some View {
        GeometryReader { geo in
            if let L = store.ledger() {
                if geo.size.width >= 700 {
                    wide(L)
                } else {
                    narrow(L, height: geo.size.height)
                }
            }
        }
        .background(PageBackground())
        .foregroundStyle(Tok.text)
        .sensoryFeedback(.impact(weight: .light), trigger: d.amt)
        .animation(Motion.pick(reduce, Motion.quick), value: naming)
        .confirmationDialog("Delete this entry?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let t = store.tx.first(where: { $0.id == d.txId }) { router.delete(t, store) }
                dismiss()
            }
        } message: {
            Text("It disappears from both phones.")
        }
        .sheet(isPresented: $allCategories) { categorySheet }
        .sheet(item: $accountSheet) { p in accountPickSheet(p) }
        .sheet(isPresented: $pickingDate) {
            AddDateSheet(date: $d.date)
        }
    }

    // MARK: Layouts

    private func wide(_ L: Ledger) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                topBar(L, dateInBar: true)
                amountPanel(L, size: 64)
                nameField
                errorLine
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { pickSection(L) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 20)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
            .padding(.horizontal, 20).padding(.top, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            VStack(alignment: .leading, spacing: 14) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        whoSection(L)
                        accountSection(L)
                        deleteLink
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.immediately)
                if !naming {
                    keypad.transition(.opacity)
                }
                saveButton(L)
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func narrow(_ L: Ledger, height: CGFloat) -> some View {
        let compact = height < 760
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                topBar(L, dateInBar: false)
                amountPanel(L, size: compact ? 46 : 58)
                nameField
                errorLine
            }
            .padding(.horizontal, 16).padding(.top, 8)
            // Everything between the name and the keypad scrolls in the height that's left;
            // the keypad and Save stay at the bottom.
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    pickSection(L)
                    whoSection(L)
                    accountSection(L)
                    dateChips
                    deleteLink
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .scrollIndicators(.visible)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
            .frame(maxHeight: .infinity)
            VStack(spacing: 10) {
                if !naming {
                    keypad.transition(.opacity)
                }
                saveButton(L)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
            .background {
                LinearGradient(colors: [Tok.bg.opacity(0), Tok.bg.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
            }
        }
    }

    // MARK: Pot, titles

    private var pot: Goal? { d.pot.flatMap { id in store.goals.first { $0.id == id } } }

    private var title: String {
        if let pot { return (d.potDir == .out ? "Withdraw from " : "Add to ") + pot.name }
        if !d.txId.isEmpty { return "Edit entry" }
        switch d.type {
        case .transfer: return "Move money"
        case .income: return "New income"
        case .expense: return "New expense"
        }
    }

    private var saveLabel: String {
        if let pot { return d.potDir == .out ? "Withdraw" : "Add to \(pot.name)" }
        if !d.txId.isEmpty { return "Save changes" }
        switch d.type {
        case .transfer: return "Move money"
        case .income: return "Save income"
        case .expense: return "Save expense"
        }
    }

    // MARK: Top: close, type, date

    private func topBar(_ L: Ledger, dateInBar: Bool) -> some View {
        HStack(spacing: 8) {
            RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
            if pot == nil {
                HStack(spacing: 6) {
                    ForEach(AddEntryView.typeChoices, id: \.0) { t in
                        Chip(t.1, on: d.type == t.0, compact: true) { pickType(t.0, L) }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Entry type")
            } else {
                Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 4)
            if dateInBar { dateMenu }
        }
    }

    private func pickType(_ t: TxType, _ L: Ledger) {
        d.type = t; d.error = ""
        if t == .income { d.cat = "income" } else if d.cat == "income" || d.cat == "transfer" { d.cat = L.catOr("groceries") }
    }

    // MARK: Amount and name

    /// The typed amount with thousands separators: "1,250.5".
    private var shownAmount: String {
        let raw = d.amt.isEmpty ? "0" : d.amt
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first ?? "0") ?? 0
        let grouped = Money(currency: "").num(Double(whole))
        return parts.count > 1 ? grouped + "." + String(parts[1]) : grouped
    }

    private var amountValue: Double { Double(d.amt) ?? 0 }

    private func amountPanel(_ L: Ledger, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Cap(L.money.currency, color: Tok.sub)
                Spacer()
                if !d.txId.isEmpty || pot != nil {
                    Text(title).font(.geist(12, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
                }
            }
            Text(shownAmount)
                .font(.geist(size)).tracking(em: -0.03, size: size)
                .foregroundStyle(d.amt.isEmpty ? Tok.dim : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.4)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .glassCard(padding: 16, radius: 26)
        .contentShape(Rectangle())
        .onTapGesture { naming = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Amount \(L.money.currency) \(shownAmount)")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var placeholder: String {
        if pot != nil || d.type == .transfer { return "Add a note" }
        return d.type == .income ? "Where from?" : "What was it? e.g. Carrefour"
    }

    private var nameField: some View {
        TextField("", text: $d.name, prompt: Text(placeholder).foregroundStyle(Tok.sub))
            .font(.geist(15, .medium)).foregroundStyle(Tok.text)
            .focused($naming)
            .submitLabel(.done)
            .onSubmit { naming = false }
            .onChange(of: d.name) { _, _ in d.error = "" }
            .padding(.horizontal, 20).frame(minHeight: 48)
            .background(Capsule().fill(Tok.field).overlay(Capsule().strokeBorder(naming ? Tok.cap : Tok.fieldBorder, lineWidth: naming ? 1.5 : 1)))
            .accessibilityLabel(d.type == .expense ? "Name of the place" : placeholder)
    }

    @ViewBuilder
    private var errorLine: some View {
        if !d.error.isEmpty {
            Text(d.error).font(.geist(13, .semibold)).foregroundStyle(Tok.hot)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    // MARK: Category (or where the money moves to)

    @ViewBuilder
    private func pickSection(_ L: Ledger) -> some View {
        if pot == nil {
            switch d.type {
            case .expense: categorySection(L)
            case .transfer: moveToSection(L)
            case .income: EmptyView()
            }
        }
        links
    }

    private func categorySection(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Cap("Category")
                Spacer(minLength: 8)
                if let left = leftText(L) {
                    Text(left.text).font(.geist(12, .medium)).foregroundStyle(left.over ? Tok.hot : Tok.cap)
                        .lineLimit(2).multilineTextAlignment(.trailing)
                }
            }
            let many = L.rows.count >= AddEntryView.manyCategories
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 12) {
                ForEach(many ? recentCategories(L) : L.rows) { r in
                    CategoryTile(icon: Catalog.emoji(r.id), name: r.name, on: d.cat == r.id) { d.cat = r.id; d.error = "" }
                }
                if many {
                    CategoryTile(icon: "⋯", name: "All \(L.rows.count)", on: false) { naming = false; allCategories = true }
                        .accessibilityLabel("All \(L.rows.count) categories")
                }
            }
        }
    }

    /// "AED 220 left in Dining out (after this)", or how far over it goes.
    private func leftText(_ L: Ledger) -> (text: String, over: Bool)? {
        guard let row = L.rows.first(where: { $0.id == d.cat }) else { return nil }
        if row.avail <= 0 && row.spent <= 0 { return ("No limit set for \(row.name)", false) }
        var left = row.left
        let inMonth = L.period.contains(DateKit.iso(d.date))
        var typed = 0.0
        if inMonth {
            typed = amountValue
            // An entry being edited already counts in what's spent.
            if let old = store.tx.first(where: { $0.id == d.txId }), old.type == .expense, old.cat == row.id, L.period.contains(old.date) {
                left += old.amt
            }
        }
        left -= typed
        let after = typed > 0 ? " after this" : ""
        if left >= 0 { return ("\(L.money.f(left)) left in \(row.name)\(after)", false) }
        return ("\(L.money.f(-left)) over in \(row.name)\(after)", true)
    }

    /// The five categories used most recently (the picked one always among them).
    private func recentCategories(_ L: Ledger) -> [BudgetRow] {
        var ids: [String] = []
        let recent = L.tx.filter { $0.type == .expense }.sorted { $0.date > $1.date }
        for t in recent where !ids.contains(t.cat) && L.rows.contains(where: { $0.id == t.cat }) {
            ids.append(t.cat)
            if ids.count == 5 { break }
        }
        for r in L.rows where ids.count < 5 && !ids.contains(r.id) { ids.append(r.id) }
        if !ids.contains(d.cat), L.rows.contains(where: { $0.id == d.cat }) {
            ids.insert(d.cat, at: 0)
            ids = Array(ids.prefix(5))
        }
        return ids.compactMap { id in L.rows.first { $0.id == id } }
    }

    private func moveToSection(_ L: Ledger) -> some View {
        let dests = L.accounts.filter { $0.id != d.acct }
        return VStack(alignment: .leading, spacing: 10) {
            Cap("To")
            if dests.isEmpty {
                Text("Add a second account to move money between them.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                accountChips(L, options: dests, selected: d.to, purpose: .to) { d.to = $0; d.error = "" }
            }
        }
    }

    /// What this entry is tied to (a bill it pays, a loan payment), kept when it's saved.
    @ViewBuilder
    private var links: some View {
        let bill = d.billId.flatMap { id in store.bills.first { $0.id == id } }
        let loan = d.debtId.flatMap { id in store.debts.first { $0.id == id } }
        if bill != nil || loan != nil {
            FlowRow(spacing: 6) {
                if let bill { Tag("Pays the bill \(bill.name)", .ok) }
                if let loan { Tag("Payment on \(loan.name)", .ok) }
            }
            .padding(.top, 10)
        }
    }

    // MARK: Who, account, date

    private func whoSection(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Cap("Who")
            FlowRow(spacing: 8) {
                ForEach([Who.a, .b, .joint]) { w in
                    Chip(L.name(w), on: d.who == w) { d.who = w }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Who")
        }
    }

    @ViewBuilder
    private func accountSection(_ L: Ledger) -> some View {
        if L.accounts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Cap("Account")
                GlowButton("Add an account first", icon: "plus", compact: true) {
                    dismiss()
                    router.form = .account(nil)
                }
            }
        } else if pot != nil {
            let liquid = L.accounts.filter { $0.type == .current || $0.type == .cash }
            let out = d.potDir == .out
            VStack(alignment: .leading, spacing: 10) {
                Cap(out ? "Into" : "From")
                accountChips(L, options: liquid, selected: out ? d.to : d.acct, purpose: .pot) { id in
                    if out { d.to = id } else { d.acct = id }
                    d.error = ""
                }
            }
        } else if d.type == .transfer {
            VStack(alignment: .leading, spacing: 10) {
                Cap("From")
                accountChips(L, options: L.accounts, selected: d.acct, purpose: .from) { id in
                    d.acct = id; d.error = ""
                    if d.to == id { d.to = "" }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Cap(d.type == .income ? "Paid into" : "Paid from")
                accountChips(L, options: L.accounts.filter { $0.type != .invest }, selected: d.acct, purpose: .paidFrom) { id in
                    d.acct = id; d.error = ""
                }
            }
        }
    }

    private func accountLabel(_ a: Account) -> String {
        if let l4 = a.last4, !l4.isEmpty { return a.name + " ··" + l4 }
        return a.name
    }

    /// Up to three accounts as chips; more: the two used most recently (and the picked one)
    /// plus an "All" chip that opens the list with search and owner chips.
    @ViewBuilder
    private func accountChips(_ L: Ledger, options: [Account], selected: String, purpose: AddAccountPick,
                              pick: @escaping (String) -> Void) -> some View {
        if options.count <= 3 {
            FlowRow(spacing: 8) {
                ForEach(options) { a in Chip(accountLabel(a), on: selected == a.id) { pick(a.id) } }
            }
        } else {
            let shown = recentAccounts(L, options: options, selected: selected)
            FlowRow(spacing: 8) {
                ForEach(shown) { a in Chip(accountLabel(a), on: selected == a.id) { pick(a.id) } }
                Chip("All \(options.count)", on: false) { naming = false; accountSheet = purpose }
                    .accessibilityLabel("All \(options.count) accounts")
            }
        }
    }

    private func recentAccounts(_ L: Ledger, options: [Account], selected: String) -> [Account] {
        let allowed = Set(options.map(\.id))
        var ids: [String] = []
        if allowed.contains(selected) { ids.append(selected) }
        let recent = L.tx.sorted { $0.date > $1.date }
        for t in recent where ids.count < 2 {
            for id in [t.acct, t.to ?? ""] where allowed.contains(id) && !ids.contains(id) && ids.count < 2 { ids.append(id) }
        }
        for a in options where ids.count < 2 && !ids.contains(a.id) { ids.append(a.id) }
        return ids.compactMap { id in options.first { $0.id == id } }
    }

    private var dateText: String {
        let cal = DateKit.cal
        if cal.isDateInToday(d.date) { return "Today" }
        if cal.isDateInYesterday(d.date) { return "Yesterday" }
        return DateKit.dayLabel(DateKit.iso(d.date))
    }

    private func setDay(_ offset: Int) {
        d.date = DateKit.cal.date(byAdding: .day, value: offset, to: Date()) ?? Date()
    }

    /// Wide: a date chip in the top bar that opens Today / Yesterday / Pick a date.
    private var dateMenu: some View {
        Menu {
            Button("Today") { setDay(0) }
            Button("Yesterday") { setDay(-1) }
            Button("Pick a date…") { pickingDate = true }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar").font(.system(size: 13, weight: .semibold))
                Text(dateText).font(.geist(13, .medium)).lineLimit(1)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .foregroundStyle(Tok.text)
            .background(Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1)))
            .contentShape(Capsule())
        }
        .accessibilityLabel("Date: \(dateText). Change date")
    }

    /// Phone: the date as three chips in the scrolling part.
    private var dateChips: some View {
        let cal = DateKit.cal
        let today = cal.isDateInToday(d.date)
        let yesterday = cal.isDateInYesterday(d.date)
        let other = !today && !yesterday
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Date")
            FlowRow(spacing: 8) {
                Chip("Today", on: today) { setDay(0) }
                Chip("Yesterday", on: yesterday) { setDay(-1) }
                Chip(other ? dateText : "Pick a date", on: other) { naming = false; pickingDate = true }
                    .accessibilityLabel(other ? "Date: \(dateText). Change date" : "Pick a date")
            }
        }
    }

    @ViewBuilder
    private var deleteLink: some View {
        if !d.txId.isEmpty {
            GlowButton("Delete entry", icon: "trash", kind: .danger, compact: true) { confirmDelete = true }
                .padding(.top, 4)
        }
    }

    // MARK: Keypad and Save

    private var keypad: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 8) {
            ForEach(AddEntryView.keys, id: \.self) { k in
                Button { key(k) } label: { keyFace(k) }
                    .buttonStyle(KeyStyle())
                    .accessibilityLabel(k == "⌫" ? "Delete digit" : k == "." ? "Decimal point" : k)
            }
        }
    }

    @ViewBuilder
    private func keyFace(_ k: String) -> some View {
        if k == "⌫" {
            Image(systemName: "delete.left").font(.system(size: 20, weight: .medium))
        } else {
            Text(k)
        }
    }

    private func saveButton(_ L: Ledger) -> some View {
        let has = amountValue > 0
        let label = has ? saveLabel + " · " + L.money.currency + " " + shownAmount : "Type an amount"
        return GlowButton(label, kind: .primary, full: true) { save() }
            .disabled(!has)
    }

    private func key(_ k: String) {
        naming = false
        var a = d.amt
        if k == "⌫" {
            if !a.isEmpty { a.removeLast() }
        } else if k == "." {
            if !a.contains(".") { a = (a.isEmpty ? "0" : a) + "." }
        } else if a == "0" {
            a = k
        } else if let dot = a.firstIndex(of: ".") {
            if a.distance(from: dot, to: a.endIndex) < 3 { a += k }
        } else if a.count < 7 {
            a += k
        }
        withAnimation(Motion.pick(reduce, .snappy(duration: 0.15))) { d.amt = a }
        d.error = ""
    }

    // MARK: Save

    private func save() {
        naming = false
        guard let L = store.ledger() else { return }
        guard let amt = Double(d.amt), amt > 0 else { d.error = "Enter an amount first"; return }
        guard !d.acct.isEmpty else { d.error = L.accounts.isEmpty ? "Add an account first" : "Pick an account"; return }
        let isX = d.type == .transfer, isInc = d.type == .income
        if isX && (d.acct.isEmpty || d.to.isEmpty || d.acct == d.to) { d.error = "Pick two different accounts"; return }
        let cat = isX ? "transfer" : isInc ? "income" : (d.cat == "income" || d.cat == "transfer") ? L.catOr("groceries") : d.cat
        let trimmed = d.name.trimmingCharacters(in: .whitespaces)
        let name = trimmed.isEmpty ? (isX ? "Transfer" : isInc ? "Income" : L.categoryName(cat)) : trimmed
        let existing = store.tx.first { $0.id == d.txId }
        let t = Tx(id: d.txId, date: DateKit.iso(d.date), name: name, cat: cat, amt: amt, who: d.who, type: d.type,
                   note: d.note, billId: d.billId, acct: d.acct, to: isX ? d.to : nil, pot: isX ? d.pot : nil,
                   potDir: isX ? d.potDir : nil, createdAt: existing?.createdAt,
                   debtId: d.type == .expense ? d.debtId : nil, debtPart: d.type == .expense ? d.debtPart : nil,
                   importId: existing?.importId, source: existing?.source)
        store.save(t)
        dismiss()
    }

    // MARK: Sheets

    @ViewBuilder
    private var categorySheet: some View {
        if let L = store.ledger() {
            AddCategorySheet(rows: L.rows, selected: d.cat) { id in d.cat = id; d.error = "" }
        }
    }

    @ViewBuilder
    private func accountPickSheet(_ p: AddAccountPick) -> some View {
        if let L = store.ledger() {
            let out = d.potDir == .out
            switch p {
            case .paidFrom:
                AddAccountSheet(title: d.type == .income ? "Paid into" : "Paid from", accounts: L.accounts.filter { $0.type != .invest },
                                selected: d.acct, ledger: L) { id in d.acct = id; d.error = "" }
            case .from:
                AddAccountSheet(title: "Move from", accounts: L.accounts, selected: d.acct, ledger: L) { id in
                    d.acct = id; d.error = ""
                    if d.to == id { d.to = "" }
                }
            case .to:
                AddAccountSheet(title: "Move to", accounts: L.accounts.filter { $0.id != d.acct }, selected: d.to, ledger: L) { id in
                    d.to = id; d.error = ""
                }
            case .pot:
                AddAccountSheet(title: out ? "Into" : "From", accounts: L.accounts.filter { $0.type == .current || $0.type == .cash },
                                selected: out ? d.to : d.acct, ledger: L) { id in
                    if out { d.to = id } else { d.acct = id }
                    d.error = ""
                }
            }
        }
    }
}

/// Which account the "All" list is picking.
private enum AddAccountPick: String, Identifiable {
    case paidFrom, from, to, pot
    var id: String { rawValue }
}

// MARK: All categories

/// Every category, by group, with group chips at the top (24 or more categories).
@MainActor
private struct AddCategorySheet: View {
    var rows: [BudgetRow]
    var selected: String
    var onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    /// nil: all groups.
    @State private var group: CatGroup?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("All \(rows.count) categories").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                GlowButton("Done", compact: true) { dismiss() }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    Chip("All", on: group == nil, compact: true) { group = nil }
                    ForEach(groups, id: \.0) { g in
                        Chip(g.1, on: group == g.0, compact: true) { group = g.0 }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(groups.filter { group == nil || $0.0 == group }, id: \.0) { g in
                        Cap(g.1).padding(.top, 8)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 10) {
                            ForEach(rows.filter { $0.group == g.0 }) { r in
                                CategoryTile(icon: Catalog.emoji(r.id), name: r.name, on: selected == r.id) {
                                    onPick(r.id)
                                    dismiss()
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 20).padding(.top, 22)
        .foregroundStyle(Tok.text)
        .presentationDetents([.medium, .large])
        .glassSheetBackground()
        .presentationCornerRadius(30)
        .presentationDragIndicator(.visible)
    }

    /// The groups that have categories, in the usual order.
    private var groups: [(CatGroup, String)] {
        Catalog.groups.filter { g in rows.contains { $0.group == g.0 } }
    }
}

// MARK: All accounts

/// Every account to pick from: search by name or last four digits, owner chips, grouped by owner.
@MainActor
private struct AddAccountSheet: View {
    var title: String
    var accounts: [Account]
    var selected: String
    var ledger: Ledger
    var onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    /// nil: everyone.
    @State private var owner: Who?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(title) · \(accounts.count) accounts").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                GlowButton("Done", compact: true) { dismiss() }
            }
            SearchField(text: $query, prompt: "Name or last 4 digits")
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    Chip("All", on: owner == nil, compact: true) { owner = nil }
                    ForEach([Who.joint, .a, .b]) { w in
                        Chip(ledger.name(w), on: owner == w, compact: true) { owner = w }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach([Who.joint, .a, .b]) { w in
                        let list = shown.filter { $0.who == w }
                        if !list.isEmpty {
                            Cap(ledger.name(w)).padding(.top, 12).padding(.bottom, 2)
                            ForEach(Array(list.enumerated()), id: \.element.id) { i, a in row(a, first: i == 0) }
                        }
                    }
                    if shown.isEmpty {
                        Text("No account matches.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 16)
                    }
                }
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 20).padding(.top, 22)
        .foregroundStyle(Tok.text)
        .presentationDetents([.medium, .large])
        .glassSheetBackground()
        .presentationCornerRadius(30)
        .presentationDragIndicator(.visible)
    }

    private var shown: [Account] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return accounts.filter { a in
            if let owner, a.who != owner { return false }
            if q.isEmpty { return true }
            return a.name.lowercased().contains(q) || (a.last4 ?? "").contains(q) || (a.bank ?? "").lowercased().contains(q)
        }
    }

    private func row(_ a: Account, first: Bool) -> some View {
        let bal = ledger.balance(a)
        let sub = [a.last4.map { "··" + $0 }, a.type.label].compactMap { $0 }.joined(separator: " · ")
        return Button {
            onPick(a.id)
            dismiss()
        } label: {
            ListRow(title: a.name, sub: sub, first: first, selected: selected == a.id, trailing: {
                AmountText(text: ledger.money.f(bal), color: bal < 0 ? Tok.hot : Tok.cap)
            })
        }
        .buttonStyle(.press)
    }
}

// MARK: Pick a date

/// The calendar for "Pick a date".
@MainActor
private struct AddDateSheet: View {
    @Binding var date: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pick a date").font(.geist(17, .semibold)).foregroundStyle(Tok.text).accessibilityAddTraits(.isHeader)
                Spacer()
                GlowButton("Done", kind: .primary, compact: true) { dismiss() }
            }
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(Tok.cap)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.top, 22)
        .presentationDetents([.medium, .large])
        .glassSheetBackground()
        .presentationCornerRadius(30)
        .presentationDragIndicator(.visible)
    }
}

/// Wrapping row layout for chips (the same idea as `FlowRow` in Glass.swift; other screens use this name).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > w { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); maxX = max(maxX, x - spacing)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
