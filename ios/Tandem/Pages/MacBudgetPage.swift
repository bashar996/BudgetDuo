import SwiftUI

/// Budget: left to assign (or unbudgeted), the groups with their bars, the limit card beside
/// the list, two edits to one limit (pick one), the 50/30/20 check, rollover and New category.
/// With many categories the groups fold, with search and All / Over budget / Near limit.
@MainActor
struct MacBudgetPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var selected: String? = nil
    @State private var query = ""
    @State private var filter = "All"
    @State private var openGroups: Set<String> = ["needs", "wants"]
    @State private var showCheck = false

    var body: some View {
        if let L = store.ledger() {
            page(L)
        }
    }

    private func page(_ L: Ledger) -> some View {
        let rollover: Bool = L.household.rollover ?? false
        return MacPageFrame(title: "Budget", cap: L.budgetStyle + " budget") {
            HStack(spacing: 10) {
                GlowButton(rollover ? "Rollover on" : "Rollover off", icon: "arrow.uturn.forward", compact: true) {
                    store.updateHousehold(["rollover": !rollover])
                }
                .help(rollover ? "Unspent money rolls into next month" : "Each month starts fresh")
                GlowButton("New category", icon: "plus", compact: true) { router.open(.category) }
            }
        } content: {
            headerCard(L).rise(0)
            ForEach(store.limitConflicts) { c in conflictCard(L, c).rise(1) }
            if L.budgetStyle == "50/30/20" || showCheck { checkCard(L).rise(1) }
            HStack(alignment: .top, spacing: 20) {
                listCard(L).frame(maxWidth: .infinity).rise(2)
                editorCard(L).frame(width: 380).rise(3)
            }
            Text("Pick a category to rename it, change its limit, move money in or delete it.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
        }
    }

    private func current(_ L: Ledger) -> String? {
        if let s = selected, L.rows.contains(where: { $0.id == s }) { return s }
        if let c = store.limitConflicts.first?.cat { return c }
        return (L.watchRows.first ?? L.rows.first)?.id
    }

    // MARK: Header

    private func headerCard(_ L: Ledger) -> some View {
        let zero = L.isZeroBased
        let left = L.leftToAssign
        return HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                Cap(zero ? "Left to assign" : "Unbudgeted")
                BigAmount(currency: L.money.currency, value: L.money.num(left), size: 44, color: left < 0 ? Tok.hot : Tok.text)
                if !L.assignNote.isEmpty {
                    Text(L.assignNote).font(.geist(14)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 460, alignment: .leading)
                }
                HStack(spacing: 10) {
                    GlowButton("Reports", compact: true) { router.go(.reports) }
                    if L.budgetStyle != "50/30/20" {
                        GlowButton(showCheck ? "Hide 50/30/20" : "50/30/20", kind: .outline, compact: true) { showCheck.toggle() }
                    }
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                statRow("Monthly income", L.money.f(L.income), first: true) {
                    router.open(.item(.income, who: store.me, id: nil))
                }
                statRow("In categories", L.money.f(L.totalLimit), first: false, run: nil)
                statRow("To savings pots", L.money.f(L.goalsMonthly), first: false) { router.go(.savings) }
                statRow("Spent so far", L.money.f(L.totalSpent) + " of " + L.money.f(L.totalAvail), first: false, run: nil)
            }
            .frame(width: 330)
        }
        .glassCard()
    }

    @ViewBuilder
    private func statRow(_ title: String, _ value: String, first: Bool, run: (() -> Void)?) -> some View {
        if let run {
            Button(action: run) {
                ListRow(title: title, first: first, trailing: {
                    HStack(spacing: 6) {
                        AmountText(text: value)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Tok.sub)
                    }
                })
            }
            .buttonStyle(.press)
            .macHover()
        } else {
            ListRow(title: title, first: first, trailing: { AmountText(text: value, color: Tok.sub2) })
        }
    }

    // MARK: Two edits to one limit

    private func conflictCard(_ L: Ledger, _ c: LimitConflict) -> some View {
        let catName = L.categoryName(c.cat)
        let other: String = L.name(c.theirs.by)
        return VStack(alignment: .leading, spacing: 12) {
            Cap("Two edits to one limit", color: Tok.hot)
            Text("You and \(other) both changed the \(catName) limit while one of you was offline. Pick the one to keep.")
                .font(.geist(14)).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                conflictOption(L, title: "Your change", edit: c.mine) { store.resolveLimit(c, keepMine: true) }
                conflictOption(L, title: other + "’s change", edit: c.theirs) { store.resolveLimit(c, keepMine: false) }
            }
            Text("Entries never clash: if you both log at once, both entries stay. Only edits to the same thing ask.")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
    }

    private func conflictOption(_ L: Ledger, title: String, edit: LimitEdit, pick: @escaping () -> Void) -> some View {
        let when: String = edit.at.formatted(date: .abbreviated, time: .shortened)
        return Button(action: pick) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    Text(L.name(edit.by) + " · " + when + " · was " + L.money.f(edit.from)).font(.geist(12)).foregroundStyle(Tok.sub)
                }
                Spacer(minLength: 8)
                Text(L.money.f(edit.v)).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Tok.glassGradient)
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Tok.stroke, lineWidth: 1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("Keep \(title): \(L.money.f(edit.v))")
    }

    // MARK: 50/30/20

    private func checkCard(_ L: Ledger) -> some View {
        let income = L.income
        return VStack(alignment: .leading, spacing: 16) {
            CardHeader(title: "50 / 30 / 20 check")
            ForEach(L.styleBands) { b in
                let share: Double = income > 0 ? b.amount / income : 0
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(b.name).font(.geist(15, .medium))
                        Text(verbatim: "· \(Int((share * 100).rounded()))% of income, guide is \(Int(b.guide * 100))%")
                            .font(.geist(13)).foregroundStyle(Tok.sub)
                        Spacer(minLength: 8)
                        AmountText(text: L.money.f(b.amount))
                    }
                    GlowBar(ratio: min(1, share), hot: share > b.guide + 0.05, height: 8)
                        .overlay(alignment: .leading) {
                            GeometryReader { g in
                                Capsule().fill(Tok.text).frame(width: 2, height: 16)
                                    .position(x: g.size.width * CGFloat(b.guide), y: g.size.height / 2)
                            }
                            .accessibilityHidden(true)
                        }
                }
                .accessibilityElement(children: .combine)
            }
            if income == 0 {
                Text("Set your monthly pay under Us two to see the check.").font(.geist(13)).foregroundStyle(Tok.sub)
            }
        }
        .glassCard()
    }

    // MARK: Groups

    private func many(_ L: Ledger) -> Bool { L.rows.count >= 20 }

    private func keep(_ r: BudgetRow) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty && !r.name.lowercased().contains(q) { return false }
        switch filter {
        case "Over budget": return r.left < 0
        case "Near limit": return r.left >= 0 && r.ratio > 0.85 && r.avail > 0
        default: return true
        }
    }

    private func listCard(_ L: Ledger) -> some View {
        let isMany = many(L)
        let sel = current(L)
        return VStack(alignment: .leading, spacing: 10) {
            if isMany { finder(L) }
            ForEach(Catalog.groups, id: \.0) { g in
                groupBlock(L, g.0, g.1, many: isMany, sel: sel)
            }
            if isMany && !L.rows.contains(where: keep) {
                Text("Nothing matches.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.vertical, 8)
            }
        }
        .glassCard()
    }

    private func finder(_ L: Ledger) -> some View {
        let over = L.rows.filter { $0.left < 0 }.count
        let near = L.rows.filter { $0.left >= 0 && $0.ratio > 0.85 && $0.avail > 0 }.count
        let counts: [(String, Int)] = [("All", L.rows.count), ("Over budget", over), ("Near limit", near)]
        return VStack(alignment: .leading, spacing: 10) {
            SearchField(text: $query, prompt: "Search \(L.rows.count) categories")
            HStack(spacing: 8) {
                ForEach(counts, id: \.0) { f in
                    Chip("\(f.0) · \(f.1)", on: filter == f.0, compact: true) { filter = f.0 }
                }
            }
        }
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func groupBlock(_ L: Ledger, _ g: CatGroup, _ title: String, many isMany: Bool, sel: String?) -> some View {
        let all: [BudgetRow] = L.rows.filter { $0.group == g }
        let rows: [BudgetRow] = isMany ? all.filter(keep) : all
        if !rows.isEmpty {
            let spent: Double = all.reduce(0) { $0 + $1.spent }
            let avail: Double = all.reduce(0) { $0 + $1.avail }
            let filtering = filter != "All" || !query.trimmingCharacters(in: .whitespaces).isEmpty
            let open = !isMany || openGroups.contains(g.rawValue) || filtering
            VStack(alignment: .leading, spacing: 4) {
                if isMany {
                    Button {
                        if openGroups.contains(g.rawValue) { openGroups.remove(g.rawValue) } else { openGroups.insert(g.rawValue) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                                .rotationEffect(.degrees(open ? 90 : 0))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(title).font(.geist(15, .semibold))
                                Text("\(all.count) categories").font(.geist(12)).foregroundStyle(Tok.sub)
                            }
                            Spacer(minLength: 8)
                            Text(L.money.num(spent) + " of " + L.money.num(avail)).font(.geist(13, .medium)).foregroundStyle(Tok.sub2)
                        }
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .macHover()
                    .accessibilityValue(open ? "Open" : "Folded")
                } else {
                    HStack(alignment: .firstTextBaseline) {
                        Cap(title)
                        Spacer(minLength: 8)
                        Text(L.money.f(spent) + " of " + L.money.f(avail)).font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                    .padding(.top, 8)
                }
                if open {
                    ForEach(rows) { r in rowButton(L, r, on: sel == r.id) }
                }
            }
            .animation(Motion.quick, value: open)
        }
    }

    private func rowButton(_ L: Ledger, _ r: BudgetRow, on: Bool) -> some View {
        let over = r.left < 0
        let detail: String = L.money.f(r.spent) + " of " + L.money.f(r.avail) + " · " + (over ? L.money.f(-r.left) + " over" : L.money.f(r.left) + " left")
        let conflict = store.limitConflicts.contains { $0.cat == r.id }
        return Button { selected = r.id } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Text(Catalog.emoji(r.id)).font(.system(size: 14))
                    Text(r.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                    if conflict {
                        Circle().fill(Tok.hot).frame(width: 7, height: 7).accessibilityLabel("Two edits, pick one")
                    }
                    if abs(r.carry) >= 1 {
                        Tag("rolled " + (r.carry > 0 ? "+" : "") + L.money.num(r.carry))
                    }
                    Spacer(minLength: 8)
                    Text(verbatim: "\(Int((r.ratio * 100).rounded()))%").font(.geist(15, .medium)).foregroundStyle(over ? Tok.hot : Tok.text)
                }
                GlowBar(ratio: min(1, r.ratio), hot: r.ratio > 0.9)
                Text(detail).font(.geist(12)).foregroundStyle(over ? Tok.hot : Tok.sub)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Tok.cap.opacity(0.12))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Tok.cap.opacity(0.4), lineWidth: 1.5))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .macHover(radius: 16, inset: 0)
        .accessibilityLabel(r.name + ", " + detail)
        .accessibilityAddTraits(on ? .isSelected : [])
        .contextMenu {
            Button("Open in a panel") { router.open(.budget(r.id)) }
            Button("Show its entries") {
                MacActivityState.shared.reset()
                MacActivityState.shared.cat = r.id
                router.go(.activity)
            }
        }
    }

    // MARK: Limit card

    @ViewBuilder
    private func editorCard(_ L: Ledger) -> some View {
        if let cat = current(L) {
            MacLimitEditor(cat: cat, ledger: L) { selected = nil }
                .id(cat + "#\(store.limitConflicts.count)")
                .glassCard()
        } else {
            EmptyState(icon: "🗂️", title: "No categories", text: "Add one to start giving your money a job.",
                       action: (label: "New category", run: { router.open(.category) }))
                .glassCard()
        }
    }
}
