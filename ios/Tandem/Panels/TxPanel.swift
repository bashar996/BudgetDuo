import SwiftUI

/// Log spending, and adding or editing any entry, in the side panel (board MacLog, Night, Paper
/// and Small; ⌘N, + Log). Top to bottom: Expense / Income / Move, the amount with the day on its
/// left (Today, Yesterday or a date you pick), the place with the places you spent at most
/// recently, the jars, who, and paid from as the cards themselves (and to, for a move); pot
/// deposits and withdrawals, loan and bill payments keep their link; a note; Delete with Undo
/// when editing.
///
/// The place fills the rest in (`PlaceMatch`, as the iPhone's Log spending): a known place brings
/// back its latest spend's jar, person and card ("✨ Like last time"); a new one picks no jar and
/// Save waits until one is picked. Nothing picked by hand (or given by the page that opened the
/// panel) is changed by a later match. The jar is never previewed before saving (the owner's
/// rule): what's left in it shows after saving, in the bar at the bottom of the window
/// (`MacSavedBar`), with "A subscription?" when the spend repeats last month's (`BillAsk`). There
/// is no Undo after logging a spend (also the owner's rule); Delete, when editing, has Undo.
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
    /// The place typed, when it's known (`PlaceMatch.find`): "✨ Like last time".
    @State private var hit: PlaceHit? = nil
    /// The places spent at most recently, for the pill under the place.
    @State private var recents: [String] = []
    /// Jar, who and paid from picked by hand (or by the page that opened the panel).
    @State private var picks: PlacePicks = []
    @FocusState private var amountFocused: Bool
    @FocusState private var naming: Bool

    var body: some View {
        if let L = store.ledger() {
            let del: (() -> Void)? = tx == nil ? nil : { delete() }
            PanelFrame(title: title(L), cap: tx == nil ? nil : "Entry") {
                content(L)
            } footer: {
                MacPanelFooter(error: error, saveTitle: "Save", onDelete: del) { save(L) }
            }
            .onAppear {
                MacSaved.shared.clear()
                seed(L)
            }
            .onChange(of: amount) { _, _ in error = "" }
            .onChange(of: acct) { _, _ in error = "" }
            .onChange(of: to) { _, _ in error = "" }
            .onChange(of: name) { _, _ in refill() }
        }
    }

    private func goal(_ L: Ledger) -> Goal? { pot.flatMap { id in L.goals.first { $0.id == id } } }

    private func title(_ L: Ledger) -> String {
        if let g = goal(L) { return (potDir == .out ? "Withdraw from " : "Add to ") + g.name }
        if tx != nil { return "Edit entry" }
        switch type {
        case .expense: return "Log spending"
        case .income: return "Log income"
        case .transfer: return "Move money"
        }
    }

    /// A new spend fills itself in from the place (not when editing, not a pot move).
    private var fillsIn: Bool { tx == nil && type == .expense && pot == nil }

    /// A spend still needs its jar before it can be saved.
    private var needsJar: Bool { type == .expense && pot == nil && cat.isEmpty }

    // MARK: Content

    @ViewBuilder
    private func content(_ L: Ledger) -> some View {
        let g = goal(L)
        if g == nil {
            MacSegment(options: [(id: TxType.expense, label: "Expense"), (id: TxType.income, label: "Income"),
                                 (id: TxType.transfer, label: "Move")],
                       selected: type, height: 36) { setType($0) }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Entry type")
        }
        amountField(L)
        if pickingDate || !isTodayOrYesterday { datePicker }
        if let g { potInfo(L, g) }
        loanInfo(L)
        placeBlock(L)
        if type == .expense && g == nil { jars(L) }
        if type != .transfer {
            Cap(type == .income ? "Who earned it" : "Who").padding(.top, 2)
            MacSegment(options: [Who.joint, Who.a, Who.b].map { (id: $0, label: L.name($0)) }, selected: who, height: 42, fontSize: 14) { w in
                who = w
                picks.insert(.who)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(type == .income ? "Who earned it" : "Who spent it")
        }
        Group {
            accountBlock(L, g)
            GlassField(placeholder: "Note (optional)", text: $note)
            if tx == nil && g == nil {
                Button("Have a statement? Import it instead") { router.open(.importStatement(acct: acct.isEmpty ? nil : acct)) }
                    .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 44)
            }
        }
    }

    private func setType(_ t: TxType) {
        type = t
        if t == .transfer, to.isEmpty || to == acct, let L = store.ledger() {
            to = L.accounts.first { $0.id != acct }?.id ?? ""
        }
        refill()
    }

    // MARK: Amount and day

    private var isTodayOrYesterday: Bool { DateKit.cal.isDateInToday(date) || DateKit.cal.isDateInYesterday(date) }

    private var dayLabel: String {
        if DateKit.cal.isDateInToday(date) { return "Today" }
        if DateKit.cal.isDateInYesterday(date) { return "Yesterday" }
        return DateKit.dayLabel(DateKit.iso(date))
    }

    /// The board's amount box: the day on the left (a menu: Today, Yesterday, Pick a date), the
    /// amount on the right in Geist Mono.
    private func amountField(_ L: Ledger) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Menu {
                Button("Today") { date = Date(); pickingDate = false }
                Button("Yesterday") {
                    date = DateKit.cal.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                    pickingDate = false
                }
                Button("Pick a date…") { pickingDate = true }
            } label: {
                HStack(spacing: 4) {
                    Text(dayLabel).font(.geist(14)).foregroundStyle(Tok.sub)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(Tok.dim)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("The day it happened")
            .accessibilityLabel("Day, \(dayLabel)")
            TextField("", text: $amount, prompt: Text("0").foregroundStyle(Tok.dim))
                .textFieldStyle(.plain)
                .font(.geistMono(50))
                .tracking(em: -0.03, size: 50)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Tok.text)
                .focused($amountFocused)
                .accessibilityLabel("Amount in \(L.money.currency)")
        }
        .padding(.horizontal, 18).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(MacEveryTok.wash)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(amountFocused ? MacEveryTok.ring : MacEveryTok.line, lineWidth: 1.5)))
    }

    private var datePicker: some View {
        HStack(spacing: 10) {
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.field)
                .labelsHidden()
                .font(.geist(14))
                .glassField()
                .frame(maxWidth: 220)
            Spacer(minLength: 0)
        }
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

    // MARK: The place (Round 28, `PlaceMatch`)

    private var placeholder: String {
        switch type {
        case .income: return "Where from? e.g. Salary"
        case .transfer: return "What for? (optional)"
        case .expense: return "Where? e.g. Carrefour"
        }
    }

    @ViewBuilder
    private func placeBlock(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Text(fillsIn ? (hit.map { Catalog.emoji($0.cat) } ?? "📍") : (type == .income ? "💼" : "✏️"))
                    .font(.system(size: 18))
                    .accessibilityHidden(true)
                TextField("", text: $name, prompt: Text(placeholder).foregroundStyle(Tok.placeholder))
                    .textFieldStyle(.plain)
                    .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .focused($naming)
                    .onSubmit { naming = false }
                    .accessibilityLabel(type == .expense ? "Place" : placeholder)
                if fillsIn && hit != nil {
                    likeLastTime
                }
            }
            .padding(.leading, 14).padding(.trailing, fillsIn && hit != nil ? 8 : 14)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(MacEveryTok.wash)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(naming ? MacEveryTok.ring : MacEveryTok.line, lineWidth: 1.5)))
            if fillsIn && !recents.isEmpty {
                let typed: String = PlaceMatch.key(name)
                let picked: String? = recents.first { !typed.isEmpty && PlaceMatch.key($0) == typed }
                MacSegment(options: recents.map { (id: $0, label: recentLabel($0, L)) }, selected: picked, height: 38) { n in
                    name = n
                    naming = false
                    refill()
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Recent places")
            }
        }
    }

    /// "✨ Like last time" inside the place (lime to sky, dark ink in both looks).
    private var likeLastTime: some View {
        Text("✨ Like last time")
            .font(.geist(12, .semibold)).foregroundStyle(MacEveryTok.ink)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 12).frame(height: 26)
            .background(Capsule().fill(MacEveryTok.limeCyan))
            .accessibilityLabel("Like last time: jar, who and paid from are filled in from the last time")
    }

    /// "🥙 Falafel corner": the place with its jar's emoji when it's known.
    private func recentLabel(_ n: String, _ L: Ledger) -> String {
        let h: PlaceHit? = PlaceMatch.find(n, in: L.tx, rules: L.household.autoCats, jars: Set(L.rows.map(\.id)),
                                           accounts: paidFromIds(L))
        return (h.map { Catalog.emoji($0.cat) + " " } ?? "") + n
    }

    /// The accounts a spend can be paid from.
    private func paidFromIds(_ L: Ledger) -> Set<String> {
        Set(L.accounts.filter { $0.type != .invest }.map(\.id))
    }

    /// The place changed (or the type): a known place brings back its jar, person and account;
    /// a new one clears the jar and goes back to this Mac's person and the last account. Anything
    /// picked by hand stays.
    private func refill() {
        guard fillsIn, let L = store.ledger() else {
            if hit != nil { hit = nil }
            return
        }
        let accts: Set<String> = paidFromIds(L)
        let jarIds: Set<String> = Set(L.rows.map(\.id))
        let found: PlaceHit? = PlaceMatch.find(name, in: L.tx, rules: L.household.autoCats, jars: jarIds, accounts: accts)
        if found != hit { hit = found }
        let last: String = PlaceMatch.lastAccount(L.tx, me: store.me, allowed: accts) ?? (L.mainAccountId ?? acct)
        let next: PlaceChoice = PlaceMatch.apply(found, to: PlaceChoice(cat: cat, who: who, acct: acct), picks: picks,
                                                 me: store.me, lastAcct: last)
        if next.cat != cat { cat = next.cat }
        if next.who != who { who = next.who }
        if next.acct != acct { acct = next.acct }
    }

    // MARK: Jars

    private func recentCats(_ L: Ledger, count: Int = 7) -> [BudgetRow] {
        var seen: [String] = []
        for t in L.tx where t.type == .expense && !seen.contains(t.cat) {
            if L.rows.contains(where: { $0.id == t.cat }) { seen.append(t.cat) }
            if seen.count >= count { break }
        }
        if !cat.isEmpty && !seen.contains(cat) && L.rows.contains(where: { $0.id == cat }) { seen.insert(cat, at: 0) }
        if seen.count < count {
            for r in L.rows where !seen.contains(r.id) {
                seen.append(r.id)
                if seen.count >= count { break }
            }
        }
        return Array(seen.prefix(count)).compactMap { id in L.rows.first { $0.id == id } }
    }

    /// "Jar" and every jar as a tile (four to a row). No "left after this": the jar is never
    /// previewed before saving; a spend with no jar yet says so instead.
    @ViewBuilder
    private func jars(_ L: Ledger) -> some View {
        let many = L.rows.count >= 24
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4)
        HStack(alignment: .firstTextBaseline) {
            Cap("Jar")
            Spacer(minLength: 8)
            if needsJar {
                let unnamed: Bool = name.trimmingCharacters(in: .whitespaces).isEmpty
                Text(unnamed || hit != nil || !fillsIn ? "Pick one" : "New place, so pick one")
                    .font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            }
        }
        .padding(.top, 2)
        if many && !allCats {
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(recentCats(L)) { r in jarTile(r) }
                jarTile(icon: "⋯", name: "All \(L.rows.count)", on: false) { allCats = true }
                    .accessibilityLabel("All \(L.rows.count) jars")
            }
        } else {
            if many {
                FlowRow(spacing: 6) {
                    Chip("All", on: catGroup == nil, compact: true) { catGroup = nil }
                    ForEach(Catalog.groups, id: \.0) { g in
                        Chip(g.1, on: catGroup == g.0, compact: true) { catGroup = g.0 }
                    }
                    Button("Fewer") { allCats = false; catGroup = nil }
                        .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 38)
                }
            }
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(L.rows.filter { catGroup == nil || $0.group == catGroup }) { r in jarTile(r) }
            }
        }
    }

    private func jarTile(_ r: BudgetRow) -> some View {
        jarTile(icon: Catalog.emoji(r.id), name: r.name, on: cat == r.id) {
            cat = r.id
            picks.insert(.jar)
            error = ""
        }
        .help(r.name)
    }

    /// One jar (`.jt button`): its emoji over its name; picked, pale mint with dark ink.
    private func jarTile(icon: String, name: String, on: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button(action: action) {
            VStack(spacing: 4) {
                Text(icon).font(.system(size: 22))
                Text(name).font(.geist(12, on ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundStyle(on ? MacEveryTok.ink : Tok.text)
            }
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                if on {
                    shape.fill(LinearGradient(colors: [Color(hex: 0xF6FFFA), Color(hex: 0xC8F3E1)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(hex: 0x96F0C8, opacity: 0.3), radius: 10)
                } else {
                    shape.fill(MacEveryTok.wash).overlay(shape.strokeBorder(MacEveryTok.line, lineWidth: 1.5))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.95, animation: Motion.bounce))
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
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
                Cap(isX ? "From" : type == .income ? "Into account" : "Paid from").padding(.top, 2)
                accountPicker(list, selection: Binding(get: { acct }, set: { (v: String) in acct = v; picks.insert(.acct) }))
            }
            if isX && !(g != nil && potDir != .out) {
                Cap("To").padding(.top, 2)
                accountPicker(list.filter { $0.id != acct }, selection: $to)
            }
        }
    }

    /// Up to four accounts as the cards themselves (two to a row); more as chips, and past six
    /// the three most used plus a menu with all of them.
    @ViewBuilder
    private func accountPicker(_ list: [Account], selection: Binding<String>) -> some View {
        if list.count <= 4 {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(list) { a in accountCard(a, on: selection.wrappedValue == a.id) { selection.wrappedValue = a.id } }
            }
        } else if list.count <= 6 || allAccounts {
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

    /// An account as its card (`.ac`): its colour, the name and the last four digits; picked,
    /// a lit ring round it.
    private func accountCard(_ a: Account, on: Bool, pick: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let digits: String = a.last4.map { $0.isEmpty ? "" : "··" + $0 } ?? ""
        return Button(action: pick) {
            VStack(alignment: .leading, spacing: 3) {
                Text(a.name).font(.geist(13, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                if !digits.isEmpty { Text(digits).font(.geistMono(12, .regular)).opacity(0.85) }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 13)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .background(shape.fill(LinearGradient(colors: TxPanel.cardColors(a.type), startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(shape.strokeBorder(on ? MacEveryTok.ring : Color.white.opacity(0.12), lineWidth: on ? 3 : 1))
            .shadow(color: on ? MacEveryTok.ringGlow : .clear, radius: 8)
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
        .help(label(a))
        .accessibilityLabel(a.name + (a.last4.map { $0.isEmpty ? "" : ", ending \($0)" } ?? ""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The board's card colours, by kind of account.
    static func cardColors(_ t: AccountType) -> [Color] {
        switch t {
        case .current: return [Color(hex: 0x2F7F68), Color(hex: 0x17473A)]
        case .card: return [Color(hex: 0x6B4FB0), Color(hex: 0x35245F)]
        case .save: return [Color(hex: 0x2F6F9F), Color(hex: 0x173A57)]
        case .cash: return [Color(hex: 0x9F7A2F), Color(hex: 0x57401A)]
        case .invest: return [Color(hex: 0x4F5F6B), Color(hex: 0x2A3238)]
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

    // MARK: Load, save, delete

    private func seed(_ L: Ledger) {
        guard !seeded else { return }
        seeded = true
        if let t = tx {
            type = t.type; amount = MacMoney.field(t.amt); name = t.name; cat = t.cat; who = t.who
            acct = t.acct; to = t.to ?? ""; date = DateKit.date(t.date); note = t.note ?? ""
            pot = t.pot; potDir = t.potDir; billId = t.billId; debtId = t.debtId; debtPart = t.debtPart
            picks = [.jar, .who, .acct]
            return
        }
        let p = preset ?? TxPreset()
        type = p.type ?? .expense
        amount = p.amt.map { MacMoney.field($0) } ?? ""
        name = p.name ?? ""
        // Round 28: a new spend picks no jar until the place (or a tap) does.
        cat = p.cat ?? ""
        who = p.who ?? store.me
        if p.cat != nil { picks.insert(.jar) }
        if p.who != nil { picks.insert(.who) }
        if let a = p.acct {
            acct = a
            picks.insert(.acct)
        } else {
            let last: String? = type == .expense ? PlaceMatch.lastAccount(L.tx, me: store.me, allowed: paidFromIds(L)) : nil
            acct = last ?? L.mainAccountId ?? ""
        }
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
        let skip: Set<String> = Set(L.rows.map { PlaceMatch.key($0.name) })
        recents = PlaceMatch.recent(L.tx, limit: 3, skip: skip)
        refill()
        amountFocused = true
    }

    private func save(_ L: Ledger) {
        guard let amt = MacMoney.parse(amount), amt > 0 else { error = "Add an amount first."; return }
        if L.accounts.isEmpty { error = "Add an account first, under Accounts."; return }
        let isX = type == .transfer, isInc = type == .income
        if isX && (acct.isEmpty || to.isEmpty || acct == to) { error = "Pick two different accounts."; return }
        if acct.isEmpty { error = "Pick an account."; return }
        // Round 28: a spend waits for its jar (never guessed for a new place).
        if needsJar { error = "Pick a jar first."; return }
        let catId: String
        if isX { catId = "transfer" }
        else if isInc { catId = "income" }
        else if cat == "income" || cat == "transfer" { catId = L.catOr("groceries") }
        else { catId = cat }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let nm: String = trimmed.isEmpty ? (isX ? "Transfer" : isInc ? "Income" : L.categoryName(catId)) : trimmed
        let existing: Tx? = tx.flatMap { t in store.tx.first { $0.id == t.id } } ?? tx
        let n = note.trimmingCharacters(in: .whitespaces)
        let linked = type == .expense && debtId != nil
        // Want to buy (Round 29): a new spend opened for a thing on the list puts it on the Bought
        // list once saved, under this entry's id (as the iPhone's `EntryDraft.want`).
        let want: WantBuy? = (tx == nil && type == .expense) ? preset?.want : nil
        let newId: String = tx?.id ?? (want != nil ? store.newTxId() : "")
        let t = Tx(id: newId, date: DateKit.iso(date), name: nm, cat: catId, amt: (amt * 100).rounded() / 100, who: who, type: type,
                   note: n.isEmpty ? nil : n, billId: billId, acct: acct, to: isX ? to : nil, pot: isX ? pot : nil,
                   potDir: isX ? potDir : nil, createdAt: existing?.createdAt,
                   debtId: linked ? debtId : nil, debtPart: linked ? (debtPart ?? "installment") : nil,
                   importId: existing?.importId, source: existing?.source, via: existing?.via,
                   ask: existing?.cat == catId ? existing?.ask : nil)
        // Ask25: a new spend at a payee paid about the same a month ago, not a bill yet, asks
        // "A subscription?" after saving. Worked out before saving, so the history doesn't hold
        // the new entry yet.
        let ask: BillAskMatch? = (existing == nil && type == .expense && billId == nil && debtId == nil && !trimmed.isEmpty)
            ? BillAsk.match(name: trimmed, amount: t.amt, date: t.date, cat: catId, history: store.tx, bills: L.bills,
                            declined: L.household.billAskNo ?? [])
            : nil
        // What the bar says, worked out before saving (what's left counts this spend once,
        // whether or not the sync has it yet).
        let g: Goal? = isX ? goal(L) : nil
        let saved: MacSavedNote = MacSaved.makeNote(for: t, L, old: existing, potName: g?.name, potOut: potDir == .out)
        store.save(t)
        if let want { MacWantMoves.bought(want, entry: t, store) }
        // No Undo after logging (the owner's rule). A Delete, Import or Settle Undo still showing
        // stays; the bar waits until it's gone.
        MacSaved.shared.show(saved, ask: ask)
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
