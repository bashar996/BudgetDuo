import SwiftUI
import UniformTypeIdentifiers

/// Activity: every entry of a budget month, searchable, with who / category / account / type /
/// amount filters, grouped by day, CSV export and statement import. Opened from Accounts it
/// shows that account (`router.activityAccount`) with its balance and actions on top.
@MainActor
struct MacActivityPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var exporting = false
    @FocusState private var searchFocused: Bool

    private var state: MacActivityState { MacActivityState.shared }

    var body: some View {
        if let L = store.ledger() {
            content(L)
        }
    }

    private func content(_ L: Ledger) -> some View {
        let month: String = state.month ?? L.ym
        let shown = Period(key: month, start: L.cycleStart)
        let list: [Tx] = filtered(L, shown)
        let csv = MacCSVFile(text: L.activityCSV(list))
        return MacPageFrame(title: "Activity", cap: "Every entry, searchable") {
            HStack(spacing: 10) {
                monthSwitch(L, shown)
                GlowButton("Import", icon: "square.and.arrow.down", compact: true) {
                    router.open(.importStatement(acct: router.activityAccount))
                }
                .help("Import a statement: CSV, Excel or PDF")
                GlowButton("Export CSV", icon: "square.and.arrow.up", compact: true) { exporting = true }
                    .disabled(list.isEmpty)
                    .help("Saves the entries shown as a spreadsheet file")
            }
        } content: {
            if let id = router.activityAccount, let a = L.accounts.first(where: { $0.id == id }) {
                MacAccountCard(account: a, ledger: L).rise(0)
            }
            filters(L).rise(1)
            summary(L, list, shown)
            if list.isEmpty {
                empty(L).glassCard().rise(2)
            } else {
                days(L, list)
            }
        }
        .fileExporter(isPresented: $exporting, document: csv, contentType: .commaSeparatedText,
                      defaultFilename: "twofold-\(month).csv") { result in
            if case .failure(let e) = result, (e as? CocoaError)?.code != .userCancelled {
                store.error = "Couldn’t save the file (\(e.localizedDescription))."
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .tandemFocusSearch)) { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                searchFocused = true
            }
        }
    }

    // MARK: Month

    private func monthSwitch(_ L: Ledger, _ p: Period) -> some View {
        let atNow = p.key >= L.ym
        return HStack(spacing: 4) {
            Button { state.month = Period.shift(p.key, -1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold)).frame(width: 36, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("Previous month")
            VStack(spacing: 0) {
                Text(DateKit.monthLabel(p.key)).font(.geist(14, .medium))
                if p.start > 1 { Text(p.rangeLabel).font(.geist(11)).foregroundStyle(Tok.sub) }
            }
            .frame(minWidth: 116)
            .accessibilityElement(children: .combine)
            Button { state.month = atNow ? nil : Period.shift(p.key, 1) } label: {
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).frame(width: 36, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .disabled(atNow).opacity(atNow ? 0.3 : 1)
            .accessibilityLabel("Next month")
        }
        .foregroundStyle(Tok.text)
        .padding(.horizontal, 6)
        .background(Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1)))
    }

    // MARK: Filters

    private func filters(_ L: Ledger) -> some View {
        @Bindable var s = state
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .semibold)).foregroundStyle(Tok.sub)
                TextField("", text: $s.query, prompt: Text("Search places, notes, categories or amounts").foregroundStyle(Tok.sub))
                    .textFieldStyle(.plain)
                    .font(.geist(14)).foregroundStyle(Tok.text)
                    .autocorrectionDisabled()
                    .focused($searchFocused)
                    .onExitCommand { state.query = ""; searchFocused = false }
                if !state.query.isEmpty {
                    Button { state.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Tok.sub) }
                        .buttonStyle(.plain).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 16).frame(minHeight: 44)
            .background(Capsule().fill(Tok.field).overlay(Capsule().strokeBorder(searchFocused ? Tok.cap.opacity(0.6) : Tok.fieldBorder, lineWidth: 1)))
            FlowRow(spacing: 8) {
                Chip("Everyone", on: state.who == nil, compact: true) { state.who = nil }
                ForEach([Who.a, Who.b, Who.joint]) { w in
                    Chip(L.name(w), on: state.who == w, compact: true) { state.who = w }
                }
                categoryMenu(L)
                accountMenu(L)
                kindMenu
                sizeMenu(L)
                if anyFilter {
                    Button("Clear filters") { state.reset(); router.activityAccount = nil }
                        .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 38)
                }
            }
        }
    }

    private var anyFilter: Bool {
        !state.query.isEmpty || state.who != nil || state.cat != nil || state.kind != nil || state.size != nil || router.activityAccount != nil
    }

    private func menuLabel(_ text: String, on: Bool) -> some View {
        HStack(spacing: 6) {
            Text(text).font(.geist(13, .medium)).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(on ? Tok.onLit : Tok.sub2)
        .padding(.horizontal, 14).frame(minHeight: 38)
        .background {
            if on {
                Capsule().fill(Tok.litGradient)
            } else {
                Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
            }
        }
        .contentShape(Capsule())
    }

    private func categoryMenu(_ L: Ledger) -> some View {
        let name: String = state.cat.map { L.categoryName($0) } ?? "All categories"
        return Menu {
            Button("All categories") { state.cat = nil }
            Divider()
            ForEach(L.rows) { r in Button(r.name) { state.cat = r.id } }
            Divider()
            Button("Income") { state.cat = "income" }
            Button("Transfers") { state.cat = "transfer" }
        } label: { menuLabel(name, on: state.cat != nil) }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Category: \(name)")
    }

    private func accountMenu(_ L: Ledger) -> some View {
        let name: String = router.activityAccount.map { L.accountName($0) } ?? "All accounts"
        return Menu {
            Button("All accounts") { router.activityAccount = nil }
            Divider()
            ForEach(L.accounts.filter { $0.type != .invest }) { a in Button(a.name) { router.activityAccount = a.id } }
        } label: { menuLabel(name, on: router.activityAccount != nil) }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Account: \(name)")
    }

    private static let kinds: [(id: String, label: String)] = [("out", "Money out"), ("in", "Money in"), ("move", "Moves")]

    private var kindMenu: some View {
        let name: String = MacActivityPage.kinds.first { $0.id == state.kind }?.label ?? "All types"
        return Menu {
            Button("All types") { state.kind = nil }
            Divider()
            ForEach(MacActivityPage.kinds, id: \.id) { k in Button(k.label) { state.kind = k.id } }
        } label: { menuLabel(name, on: state.kind != nil) }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Type: \(name)")
    }

    private func sizes(_ L: Ledger) -> [(id: String, label: String)] {
        [("small", "Under " + L.money.f(100)), ("mid", L.money.f(100) + " to " + L.money.num(1000)), ("big", "Over " + L.money.f(1000))]
    }

    private func sizeMenu(_ L: Ledger) -> some View {
        let list = sizes(L)
        let name: String = list.first { $0.id == state.size }?.label ?? "Any amount"
        return Menu {
            Button("Any amount") { state.size = nil }
            Divider()
            ForEach(list, id: \.id) { k in Button(k.label) { state.size = k.id } }
        } label: { menuLabel(name, on: state.size != nil) }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Amount: \(name)")
    }

    // MARK: List

    private func summary(_ L: Ledger, _ list: [Tx], _ p: Period) -> some View {
        let out: Double = list.filter { $0.type == .expense }.reduce(0) { $0 + $1.amt }
        let into: Double = list.filter { $0.type == .income }.reduce(0) { $0 + $1.amt }
        let count = "\(list.count) \(list.count == 1 ? "entry" : "entries") in \(p.label())"
        return HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(count).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
            Spacer(minLength: 8)
            if into > 0 { Text("In " + L.money.f(into)).font(.geist(13, .medium)).foregroundStyle(Tok.cap) }
            Text("Out " + L.money.f(out)).font(.geist(13, .medium)).foregroundStyle(Tok.text)
        }
        .accessibilityElement(children: .combine)
    }

    private func days(_ L: Ledger, _ list: [Tx]) -> some View {
        let groups: [(key: String, value: [Tx])] = Dictionary(grouping: list, by: \.date).sorted { $0.key > $1.key }
        let cols = [GridItem(.adaptive(minimum: 380), spacing: 20, alignment: .top)]
        return LazyVGrid(columns: cols, alignment: .leading, spacing: 20) {
            ForEach(Array(groups.enumerated()), id: \.element.key) { pair in
                dayCard(L, pair.element.key, pair.element.value).rise(min(pair.offset + 2, 6))
            }
        }
    }

    private func dayCard(_ L: Ledger, _ date: String, _ items: [Tx]) -> some View {
        let net: Double = items.reduce(0.0) { $0 + ($1.type == .income ? $1.amt : $1.type == .expense ? -$1.amt : 0) }
        let label: String = date == L.todayIso ? "Today" : DateKit.dayLabel(date)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Cap(label)
                Spacer(minLength: 8)
                Text((net > 0 ? "+" : "") + L.money.f(net)).font(.geist(12, .medium)).foregroundStyle(Tok.sub)
            }
            .padding(.bottom, 2)
            ForEach(Array(items.enumerated()), id: \.element.id) { pair in
                TandemEntryRow(tx: pair.element, ledger: L, first: pair.offset == 0)
            }
        }
        .glassCard(padding: 18, radius: 26)
    }

    private func empty(_ L: Ledger) -> some View {
        let none = L.tx.isEmpty
        let action: (label: String, run: () -> Void)
        if none {
            action = (label: "Import a statement", run: { router.open(.importStatement(acct: router.activityAccount)) })
        } else {
            action = (label: "Clear filters", run: { state.reset(); router.activityAccount = nil })
        }
        let text: String = none ? "Log what you spend, or import a bank statement to fill the month in one go."
                                : "Try another month, or clear the search and filters."
        return EmptyState(icon: "🧾", title: none ? "No entries yet" : "Nothing matches", text: text, action: action)
    }

    /// The month's entries after the search and filters, newest first (the Mac's `filtered`).
    private func filtered(_ L: Ledger, _ p: Period) -> [Tx] {
        let q = state.query.trimmingCharacters(in: .whitespaces).lowercased()
        let who = state.who, cat = state.cat, acct = router.activityAccount, kind = state.kind, size = state.size
        return L.tx.filter { (t: Tx) -> Bool in
            if !p.contains(t.date) { return false }
            if let who, t.who != who { return false }
            if let cat, t.cat != cat { return false }
            if let acct, t.acct != acct && t.to != acct { return false }
            if let kind {
                if kind == "out" && t.type != .expense { return false }
                if kind == "in" && t.type != .income { return false }
                if kind == "move" && t.type != .transfer { return false }
            }
            if let size {
                if size == "small" && t.amt >= 100 { return false }
                if size == "mid" && (t.amt < 100 || t.amt > 1000) { return false }
                if size == "big" && t.amt <= 1000 { return false }
            }
            if q.isEmpty { return true }
            let note: String = t.note ?? ""
            let amount: String = MacMoney.field(t.amt)
            let text: String = [t.name, note, L.categoryName(t.cat), amount].joined(separator: " ")
            return text.lowercased().contains(q)
        }
    }
}

/// Opened from Accounts: the account's balance with + Entry, Transfer out, Edit and Import,
/// and for a card its installment plans.
@MainActor
struct MacAccountCard: View {
    var account: Account
    var ledger: Ledger
    @Environment(MacRouter.self) private var router

    var body: some View {
        let L = ledger, a = account
        let bal = L.balance(a)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Cap(a.type.label + (a.last4.map { " ·· " + $0 } ?? ""))
                    Text(a.name).font(.geist(17, .medium))
                    BigAmount(currency: L.money.currency, value: L.money.num(bal), color: bal < 0 ? Tok.hot : Tok.text)
                }
                Spacer(minLength: 12)
                Button { router.activityAccount = nil } label: {
                    Text("Show all accounts").font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            FlowRow(spacing: 8) {
                GlowButton("Entry", icon: "plus", kind: .primary, compact: true) { router.add(TxPreset(acct: a.id)) }
                GlowButton("Transfer out", compact: true) { router.add(TxPreset(type: .transfer, acct: a.id)) }
                GlowButton("Import statement", compact: true) { router.open(.importStatement(acct: a.id)) }
                GlowButton("Edit", compact: true) { router.open(.account(a, preset: nil)) }
                    .accessibilityLabel("Edit \(a.name)")
            }
            if a.type == .card { plans(L, a) }
        }
        .glassCard()
    }

    private func plans(_ L: Ledger, _ a: Account) -> some View {
        let list = L.plansOnCard(a.id)
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Installment plans", action: (label: "Add a plan", run: { router.open(.planForm(id: nil, acct: a.id)) }))
            ForEach(Array(list.enumerated()), id: \.element.id) { pair in
                let p = pair.element
                let ps = L.planState(p)
                let billed: String = "\(ps.billed) of \(ps.term) billed · " + L.money.f(ps.remaining) + " still to bill"
                Button { router.open(.loan(p.id)) } label: {
                    ListRow(title: p.name, sub: ps.done ? "Done" : billed,
                            first: pair.offset == 0, trailing: {
                        AmountText(text: L.money.f(ps.st.installment) + " a month", color: Tok.sub2)
                    })
                }
                .buttonStyle(.press)
                .macHover()
            }
            if list.isEmpty {
                Text("Bought something in monthly installments on this card? Add it as a plan and each installment is posted here in its month.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
