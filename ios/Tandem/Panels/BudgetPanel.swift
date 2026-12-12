import SwiftUI

/// One category's limit card (Budget's right column, and the BudgetPanel): − and + in steps of
/// 50, the 3-month average, move money in from another category, rename or regroup, the latest
/// entries, and delete in two steps (with where its entries and bills go). Pocket money only has
/// the limit controls.
@MainActor
struct MacLimitEditor: View {
    var cat: String
    var ledger: Ledger
    /// In the side panel: Save closes it.
    var inPanel = false
    /// After a delete (the Budget page picks another category).
    var onDeleted: () -> Void = {}

    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name: String
    @State private var group: String
    @State private var limit: String
    @State private var from: String? = nil
    @State private var move = "200"
    @State private var deleting = false
    @State private var moveTo: String? = nil
    @State private var error = ""
    @State private var saved = false

    init(cat: String, ledger: Ledger, inPanel: Bool = false, onDeleted: @escaping () -> Void = {}) {
        self.cat = cat
        self.ledger = ledger
        self.inPanel = inPanel
        self.onDeleted = onDeleted
        let row = ledger.rows.first { $0.id == cat }
        _name = State(initialValue: row?.name ?? ledger.categoryName(cat))
        _group = State(initialValue: row?.group == .wants ? "wants" : "needs")
        _limit = State(initialValue: MacMoney.field(ledger.household.budgets[cat] ?? 0))
    }

    private var row: BudgetRow? { ledger.rows.first { $0.id == cat } }
    /// Every category can be renamed, moved and deleted except the two pocket-money ones.
    private var editable: Bool { (row?.group ?? .personal) != .personal }
    private var value: Double { max(0, MacMoney.parse(limit) ?? 0) }

    var body: some View {
        let del: (() -> Void)? = editable ? { delete() } : nil
        VStack(alignment: .leading, spacing: 16) {
            if deleting { deleteCard }
            limitBlock
            averageBlock
            moveBlock
            if editable { renameBlock }
            latestBlock
            MacPanelFooter(error: error, saveTitle: saved ? "Limit saved" : "Save limit",
                           deleteTitle: deleting ? "Confirm delete" : "Delete",
                           onDelete: del, shortcut: inPanel) { save() }
        }
        .onChange(of: limit) { _, _ in saved = false; error = "" }
        .onChange(of: from) { _, _ in saved = false }
    }

    // MARK: Limit

    private var limitBlock: some View {
        let L = ledger
        let spent: Double = L.spentByCat[cat] ?? 0
        let carry: Double = row?.carry ?? 0
        let sign: String = carry > 0 ? "+" : ""
        let carryNote: String = abs(carry) >= 1 ? " · rolled over " + sign + L.money.f(carry) : ""
        let spentLine: String = "Spent \(L.money.f(spent)) so far in \(L.periodName)" + carryNote
        return VStack(alignment: .leading, spacing: 12) {
            Cap("Limit for " + name)
            HStack(spacing: 14) {
                RoundButton(icon: "minus", label: "Lower by \(L.money.f(50))", size: 44) { limit = MacMoney.field(max(0, value - 50)) }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(L.money.currency).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                    TextField("", text: $limit, prompt: Text("0").foregroundStyle(Tok.dim))
                        .font(.geist(34)).foregroundStyle(Tok.text)
                        .multilineTextAlignment(.center)
                        .frame(minWidth: 80, maxWidth: 170)
                        .accessibilityLabel("Monthly limit")
                }
                .frame(maxWidth: .infinity)
                RoundButton(icon: "plus", label: "Raise by \(L.money.f(50))", size: 44) { limit = MacMoney.field(value + 50) }
            }
            Text(spentLine)
                .font(.geist(13)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            if let r = row, r.avail > 0 || r.spent > 0 {
                GlowBar(ratio: min(1, r.ratio), hot: r.ratio > 0.9)
            }
            if store.limitConflicts.contains(where: { $0.cat == cat }) {
                Tag("Two edits to this limit · pick one on Budget", .warn)
            }
        }
    }

    private var averageBlock: some View {
        let avg: Double = ledger.average(of: cat)
        return GlowButton("Use 3-month average · " + ledger.money.f(avg), kind: .outline, compact: true) {
            limit = MacMoney.field(avg)
        }
    }

    // MARK: Move money in

    private var moveBlock: some View {
        let L = ledger
        let sources: [BudgetRow] = Array(L.rows.filter { $0.id != cat && $0.left > 0 }.sorted { $0.left > $1.left }.prefix(6))
        let src: BudgetRow? = from.flatMap { id in L.rows.first { $0.id == id } }
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Move money in from")
            if sources.isEmpty {
                Text("No other category has room left this month.").font(.geist(13)).foregroundStyle(Tok.sub)
            } else {
                FlowRow(spacing: 8) {
                    ForEach(sources) { r in
                        Chip(r.name + " · " + L.money.f(r.left) + " left", on: from == r.id, compact: true) {
                            from = from == r.id ? nil : r.id
                        }
                    }
                }
            }
            if let src {
                HStack(spacing: 10) {
                    FieldLabel("Amount to move")
                    GlassField(placeholder: "0", text: $move).frame(maxWidth: 160)
                }
                let amt: Double = MacMoney.parse(move) ?? 0
                Text(L.money.f(amt) + " comes off " + src.name + " and goes on top of this one when you save.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            } else if !sources.isEmpty {
                Text("Optional. Pick one to move money in.").font(.geist(12)).foregroundStyle(Tok.sub)
            }
        }
    }

    // MARK: Rename

    private var renameBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Cap("Rename or move group")
            GlassField(placeholder: "Name", text: $name)
            HStack(spacing: 8) {
                Chip("Needs", on: group == "needs", compact: true) { group = "needs" }
                Chip("Wants", on: group == "wants", compact: true) { group = "wants" }
            }
        }
    }

    // MARK: Latest

    @ViewBuilder private var latestBlock: some View {
        let latest: [Tx] = Array(ledger.monthExpenses.filter { $0.cat == cat }.prefix(4))
        if !latest.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Latest in this category").padding(.bottom, 4)
                ForEach(Array(latest.enumerated()), id: \.element.id) { pair in
                    TandemEntryRow(tx: pair.element, ledger: ledger, first: pair.offset == 0, showWho: false)
                }
            }
        }
    }

    // MARK: Delete

    private var usage: (entries: Int, bills: Int) { ledger.usage(of: cat) }

    private var deleteCard: some View {
        let u = usage
        let n = u.entries + u.bills
        var parts: [String] = []
        if u.entries > 0 { parts.append("\(u.entries) \(u.entries == 1 ? "entry" : "entries")") }
        if u.bills > 0 { parts.append("\(u.bills) \(u.bills == 1 ? "bill" : "bills")") }
        let verb: String = n == 1 ? " uses" : " use"
        let them: String = n == 1 ? "it" : "they"
        let info: String = n > 0
            ? parts.joined(separator: " and ") + verb + " this category. Where should " + them + " go?"
            : "Nothing uses this category yet, so it can go straight away."
        return VStack(alignment: .leading, spacing: 12) {
            Text("Delete this category?").font(.geist(17, .semibold))
            Text(info).font(.geist(14)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
            if n > 0 {
                FlowRow(spacing: 8) {
                    ForEach(ledger.rows.filter { $0.id != cat }) { r in
                        Chip(r.name, on: moveTo == r.id, compact: true) { moveTo = r.id; error = "" }
                    }
                    Chip("Leave uncategorised", on: moveTo == "none", compact: true) { moveTo = "none"; error = "" }
                }
                Text("Uncategorised entries stay in Activity but stop counting toward any budget.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
            GlowButton("Keep category", compact: true) { deleting = false; moveTo = nil; error = "" }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Tok.hot.opacity(0.08))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Tok.hot.opacity(0.35), lineWidth: 1)))
    }

    private func delete() {
        if !deleting { deleting = true; moveTo = nil; error = ""; return }
        let u = usage
        if u.entries + u.bills > 0 && moveTo == nil { error = "Choose where its entries should go."; return }
        let target: String? = (moveTo == nil || moveTo == "none") ? nil : moveTo
        store.deleteCategory(cat, moveTo: target)
        if MacActivityState.shared.cat == cat { MacActivityState.shared.cat = nil }
        if inPanel { router.close() } else { onDeleted() }
    }

    // MARK: Save

    private func save() {
        let nm = name.trimmingCharacters(in: .whitespaces)
        if editable {
            if nm.isEmpty { error = "Give it a name."; return }
            let clash = ledger.rows.contains { $0.id != cat && $0.name.lowercased() == nm.lowercased() }
            if clash { error = "You already have a category with that name."; return }
        }
        let current: Double = ledger.household.budgets[cat] ?? 0
        if abs(value - current) > 0.001 { store.setBudget(cat, value) }
        if let src = from, let amt = MacMoney.parse(move), amt > 0 {
            let room: Double = ledger.household.budgets[src] ?? 0
            let mv = min(amt, room)
            if mv > 0 { store.moveBudget(from: src, to: cat, amount: mv) }
        }
        if editable, let r = row {
            let oldGroup = r.group == .wants ? "wants" : "needs"
            if nm != r.name || group != oldGroup { store.updateCategory(cat, name: nm, group: group) }
        }
        if inPanel {
            router.close()
        } else {
            from = nil
            saved = true
        }
    }
}

/// A category's limit in the side panel (from Today, Reports, …).
@MainActor
struct BudgetPanel: View {
    var cat: String
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let L = store.ledger() {
            PanelFrame(title: L.categoryName(cat), cap: "Category") {
                MacLimitEditor(cat: cat, ledger: L, inPanel: true)
            }
        }
    }
}

/// New category: Needs or Wants, with a monthly limit.
@MainActor
struct CategoryPanel: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var group = "needs"
    @State private var limit = ""
    @State private var error = ""
    @FocusState private var focused: Bool

    var body: some View {
        let cur: String = store.household?.currency ?? ""
        PanelFrame(title: "New category", cap: "Budget") {
            FieldLabel("Name")
            TextField("", text: $name, prompt: Text("e.g. Pets").foregroundStyle(Tok.sub))
                .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                .focused($focused)
                .glassField()
            FieldLabel("Group").padding(.top, 4)
            HStack(spacing: 8) {
                Chip("Needs", on: group == "needs", compact: true) { group = "needs" }
                Chip("Wants", on: group == "wants", compact: true) { group = "wants" }
            }
            FieldLabel("Monthly limit (\(cur))").padding(.top, 4)
            GlassField(placeholder: "0", text: $limit)
        } footer: {
            MacPanelFooter(error: error, saveTitle: "Add category") { save() }
        }
        .onChange(of: name) { _, _ in error = "" }
        .onAppear { focused = true }
    }

    private func save() {
        let nm = name.trimmingCharacters(in: .whitespaces)
        if nm.isEmpty { error = "Give it a name."; return }
        let names: [String] = store.ledger()?.rows.map { $0.name.lowercased() } ?? []
        if names.contains(nm.lowercased()) { error = "You already have a category with that name."; return }
        store.addCategory(name: nm, group: group, limit: max(0, MacMoney.parse(limit) ?? 0))
        router.close()
    }
}
