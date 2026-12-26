import SwiftUI
import UIKit

/// Full-screen entry with the keypad (Duo5Add / Duo5AddPaper).
/// Open Duo (`router.isWide`): the left half is the stage (dark room, walls, pedestal, noise)
/// with ×, Expense / Income / Move, the date chip, the LCD amount screen, the name field and
/// the category tiles; the right half has Who, Paid from, the 3×4 keypad and Save.
/// Folded / phone: one column in the board's order. The top (bar, amount, name) stays put,
/// categories, who and the account scroll in between, and the keypad and Save are pinned at
/// the bottom, so Save is never pushed off, even on an iPhone SE. While the name is being
/// typed the keypad steps aside, so the system keyboard never covers Save.
/// Save saves the entry and closes the screen (the owner kept "after Save, the keypad closes"
/// on the Compare board); VoiceOver hears "Saved AED 64 to Dining out". A new spend that repeats
/// last month's at the same payee (`BillAsk.match`) then asks "Is this a subscription?" (Ask25*,
/// `router.billAsk`, shown by `ShellToasts`).
@MainActor
struct AddEntryView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var d: EntryDraft
    @State private var confirmDelete = false
    /// "Saved AED 64 to Dining out" in the status pill, for 2.6s after a save.
    @State private var savedNote: String?
    /// Counts saves: plays Save's burst and a success tap before the screen closes.
    @State private var saves = 0
    /// Saved and about to close (after Save's burst): a second tap doesn't save twice.
    @State private var closing = false
    /// "All" categories (24 or more categories): the board's sheet inside the left half on the
    /// open Duo, a system sheet on a phone.
    @State private var allCategories = false
    /// Which account list the "All" sheet is picking for.
    @State private var accountSheet: AddAccountPick?
    @State private var pickingDate = false
    /// The Today / Yesterday / Pick a date pill under the date chip.
    @State private var dateOpen = false
    /// Typing the name (the system keyboard is up).
    @FocusState private var naming: Bool

    init(draft: EntryDraft) { _d = State(initialValue: draft) }

    private static let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]
    private static let typeChoices: [(TxType, String)] = [(.expense, "Expense"), (.income, "Income"), (.transfer, "Move")]
    /// From this many categories on, the grid shows 5 recent ones and an "All" tile.
    private static let manyCategories = 24
    /// The board's tile grid: 6 across, 6pt between columns.
    private static let grid6 = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)

    var body: some View {
        GeometryReader { geo in
            if let L = store.ledger() {
                if router.isWide {
                    wide(L, geo)
                } else {
                    narrow(L, geo)
                }
            }
        }
        .background(Tok.bg.ignoresSafeArea())
        .foregroundStyle(Tok.text)
        .overlay {
            // Tapping anywhere else closes the date pill.
            if dateOpen {
                Color.black.opacity(0.001).ignoresSafeArea()
                    .onTapGesture { dateOpen = false }
                    .accessibilityHidden(true)
            }
        }
        .overlayPreferenceValue(AddDateAnchor.self) { a in datePopover(a) }
        .sensoryFeedback(.impact(weight: .light), trigger: d.amt)
        .sensoryFeedback(.success, trigger: saves)
        .task(id: saves) {
            guard saves > 0 else { return }
            do { try await Task.sleep(for: .seconds(2.6)) } catch { return }
            savedNote = nil
        }
        .animation(Motion.pick(reduce, Motion.quick), value: savedNote)
        .animation(Motion.pick(reduce, Motion.quick), value: naming)
        .animation(Motion.pick(reduce, Motion.quick), value: dateOpen)
        .animation(Motion.pick(reduce, Motion.quick), value: d.error)
        .animation(Motion.pick(reduce), value: allCategories)
        .animation(Motion.pick(reduce), value: accountSheet)
        .confirmationDialog("Delete this entry?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let t = store.tx.first(where: { $0.id == d.txId }) { router.delete(t, store) }
                dismiss()
            }
        } message: {
            Text("It disappears from both phones.")
        }
        .sheet(isPresented: phoneCategorySheet) { categorySheet }
        .sheet(item: phoneAccountSheet) { p in accountPickSheet(p) }
        .sheet(isPresented: $pickingDate) {
            AddDateSheet(date: $d.date)
        }
    }

    /// On a phone the "All" lists are system sheets; on the open Duo they open inside a half.
    private var phoneCategorySheet: Binding<Bool> {
        Binding(get: { allCategories && !router.isWide }, set: { if !$0 { allCategories = false } })
    }

    private var phoneAccountSheet: Binding<AddAccountPick?> {
        Binding(get: { router.isWide ? nil : accountSheet }, set: { accountSheet = $0 })
    }

    // MARK: Layouts

    /// The open Duo: two halves split on the hinge, with the board's 10pt hinge strip between.
    private func wide(_ L: Ledger, _ geo: GeometryProxy) -> some View {
        let lead = geo.safeAreaInsets.leading
        let trail = geo.safeAreaInsets.trailing
        let hinge = (lead + geo.size.width + trail) / 2 - lead
        let leftW = max(300, min(geo.size.width - 300, hinge - 5))
        return HStack(spacing: 0) {
            leftHalf(L, topInset: geo.safeAreaInsets.top)
                .frame(width: leftW)
            AddHinge().frame(width: 10)
            rightHalf(L, height: geo.size.height)
                .frame(maxWidth: .infinity)
        }
    }

    /// Left half (board section "Entry"): 18pt top, 20pt sides.
    private func leftHalf(_ L: Ledger, topInset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                topBar(L)
                amountDisplay(L, compact: false).padding(.top, 22)
                nameField.padding(.top, 16)
            }
            .padding(.horizontal, 20).padding(.top, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { pickSection(L) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { AddStage(originY: topInset).ignoresSafeArea() }
        .overlay(alignment: .top) {
            // The board's "All 24 categories" sheet rises inside this half, from 150pt down.
            if allCategories {
                AddPanelSheet { categoryList(L) }
                    .padding(.top, 150)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom))
            } else if accountSheet == .to {
                AddPanelSheet { accountList(.to, L) }
                    .padding(.top, 150)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom))
            }
        }
    }

    /// Right half (board section "Who, account and amount"): 22pt all round, the page's soft
    /// light at the top. The keys are 72pt like the board's, smaller only when the half is short.
    private func rightHalf(_ L: Ledger, height: CGFloat) -> some View {
        let editing = !d.txId.isEmpty
        // Everything but the keys: padding, Who, Paid from, the gaps, Save (and Delete).
        let fixed: CGFloat = editing ? 349 : 295
        let keyH = max(52, min(72, (height - fixed - 30) / 4))
        return VStack(alignment: .leading, spacing: 0) {
            whoSection(L)
            accountSection(L).padding(.top, 20)
            if !naming {
                keypad(keyH: keyH, font: 28, gap: 10)
                    .padding(.top, 22)
                    .transition(.opacity)
            }
            saveButton(L).padding(.top, 16)
            if editing {
                deleteLink.padding(.top, 10)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PageBackground())
        .overlay(alignment: .top) {
            // Where the board shows its status pill.
            errorPill.padding(.top, 14).padding(.horizontal, 22)
        }
        .overlay(alignment: .top) {
            if let p = accountSheet, p != .to {
                AddPanelSheet { accountList(p, L) }
                    .padding(.top, 96)
                    .ignoresSafeArea(edges: .bottom)
                    .transition(.move(edge: .bottom))
            }
        }
    }

    /// Folded / phone: one column. Top fixed, the middle scrolls, keypad and Save pinned.
    /// The board's own key size off the open Duo (`.key`: 56pt, 24pt digits, 10 apart), 48pt
    /// on short screens; the board's 132pt amount screen when there's room for it (800pt and
    /// up), else a shorter one, so the categories, Who and Paid from keep some room between.
    private func narrow(_ L: Ledger, _ geo: GeometryProxy) -> some View {
        let compact = geo.size.height < 800
        let shortKeys = geo.size.height < 700
        let keyH: CGFloat = shortKeys ? 48 : 56
        // Where the name field's top lands, so the pedestal sits behind it as on the board (232).
        let fieldTop: CGFloat = compact ? 172 : 214
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                topBar(L)
                amountDisplay(L, compact: compact).padding(.top, compact ? 10 : 16)
                nameField.padding(.top, compact ? 10 : 14)
            }
            .padding(.horizontal, 16).padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    pickSection(L)
                    whoSection(L)
                    accountSection(L)
                    deleteLink
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 16)
            }
            .scrollIndicators(.visible)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.immediately)
            .frame(maxHeight: .infinity)
            VStack(spacing: shortKeys ? 10 : 14) {
                if !naming {
                    keypad(keyH: keyH, font: 24, gap: shortKeys ? 8 : 10)
                        .transition(.opacity)
                }
                saveButton(L)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
            .background {
                LinearGradient(colors: [Tok.bg.opacity(0), Tok.bg.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .top) { errorPill.offset(y: -50).padding(.horizontal, 16) }
        }
        .background { AddStage(originY: geo.safeAreaInsets.top + fieldTop - 232).ignoresSafeArea() }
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

    /// The board: "Save expense", "Save income", "Save move" (then " · AED 64").
    private var saveLabel: String {
        if let pot { return d.potDir == .out ? "Withdraw" : "Add to \(pot.name)" }
        if !d.txId.isEmpty { return "Save changes" }
        switch d.type {
        case .transfer: return "Save move"
        case .income: return "Save income"
        case .expense: return "Save expense"
        }
    }

    // MARK: Top: close, type, date

    /// × · Expense Income Move · date. Shrinks the chips, then goes to two rows, when the
    /// width is short (a small iPhone or large text).
    private func topBar(_ L: Ledger) -> some View {
        ViewThatFits(in: .horizontal) {
            topRow(L, chip: 14, pad: 16)
            topRow(L, chip: 13, pad: 12)
            topRow(L, chip: 13, pad: 10)
            topTwoRows(L)
        }
    }

    private func topRow(_ L: Ledger, chip: CGFloat, pad: CGFloat) -> some View {
        HStack(spacing: 0) {
            closeButton
            if pot == nil {
                typeChips(L, size: chip, pad: pad, fill: false).padding(.leading, 12)
            } else {
                potTitle.padding(.leading, 12)
            }
            Spacer(minLength: 8)
            dateChip(size: chip, pad: pad)
        }
    }

    private func topTwoRows(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                closeButton
                Spacer(minLength: 8)
                dateChip(size: 13, pad: 12)
            }
            if pot == nil {
                typeChips(L, size: 13, pad: 10, fill: true)
            } else {
                potTitle
            }
        }
    }

    private var potTitle: some View {
        Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
    }

    private func typeChips(_ L: Ledger, size: CGFloat, pad: CGFloat, fill: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(AddEntryView.typeChoices, id: \.0) { t in
                AddChip(t.1, on: d.type == t.0, size: size, pad: pad, fill: fill) { pickType(t.0, L) }
                    .fixedSize(horizontal: !fill, vertical: false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Entry type")
    }

    /// The board's 44pt round glass ×. (On the board it gets squeezed to 38pt wide when the
    /// bar is full; here it does the same rather than push the date chip off.)
    private var closeButton: some View {
        Button { dismiss() } label: {
            AddCrossIcon()
                .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .frame(width: 18, height: 18)
                .frame(minWidth: 36, idealWidth: 36, maxWidth: 44)
                .frame(height: 44)
                .foregroundStyle(AddInk.glassInk)
                .background { AddGlassFill(shape: Ellipse()) }
                .contentShape(Ellipse())
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityLabel("Close")
    }

    private func pickType(_ t: TxType, _ L: Ledger) {
        d.type = t; d.error = ""
        if t == .income { d.cat = "income" } else if d.cat == "income" || d.cat == "transfer" { d.cat = L.catOr("groceries") }
    }

    // MARK: Date

    private var dateText: String {
        let cal = DateKit.cal
        if cal.isDateInToday(d.date) { return "Today" }
        if cal.isDateInYesterday(d.date) { return "Yesterday" }
        return DateKit.dayLabel(DateKit.iso(d.date))
    }

    private func setDay(_ offset: Int) {
        d.date = DateKit.cal.date(byAdding: .day, value: offset, to: Date()) ?? Date()
    }

    private func dateChip(size: CGFloat, pad: CGFloat) -> some View {
        AddChip(dateText, on: false, size: size, pad: pad, icon: true) {
            naming = false
            dateOpen.toggle()
        }
        .fixedSize()
        .anchorPreference(key: AddDateAnchor.self, value: .bounds) { $0 }
        .accessibilityLabel("Date: \(dateText). Change date")
        .accessibilityAddTraits(dateOpen ? .isSelected : [])
    }

    private var dateOptions: [AddDateOption] {
        let cal = DateKit.cal
        let today = cal.isDateInToday(d.date)
        let yesterday = cal.isDateInYesterday(d.date)
        let y = cal.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        return [
            AddDateOption(id: "today", label: "Today", on: today) { setDay(0); dateOpen = false },
            AddDateOption(id: "yesterday", label: "Yesterday · " + DateKit.dayLabel(DateKit.iso(y)), on: yesterday) {
                setDay(-1); dateOpen = false
            },
            AddDateOption(id: "pick", label: "Pick a date…", on: !today && !yesterday) {
                dateOpen = false; naming = false; pickingDate = true
            },
        ]
    }

    /// The board's date pill: 190pt wide, 10pt under the chip, its right edge on the chip's.
    @ViewBuilder
    private func datePopover(_ a: Anchor<CGRect>?) -> some View {
        GeometryReader { g in
            if dateOpen, let a {
                let r = g[a]
                VStack(spacing: 6) {
                    ForEach(dateOptions) { o in
                        AddChip(o.label, on: o.on, size: 14, height: 40, pad: 16, fill: true, leading: true, action: o.pick)
                    }
                }
                .padding(8)
                .frame(width: 190)
                .background { AddPillFill(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                .offset(x: max(8, r.maxX - 190), y: r.minY + 52)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Date")
                .accessibilityAddTraits(.isModal)
            }
        }
        .allowsHitTesting(dateOpen)
    }

    // MARK: Amount and name

    /// The typed amount with thousands separators: "1,250.5" ("0" before anything is typed).
    private var shownAmount: String {
        let raw = d.amt.isEmpty ? "0" : d.amt
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        let whole = Int(parts.first ?? "0") ?? 0
        let grouped = Money(currency: "").num(Double(whole))
        return parts.count > 1 ? grouped + "." + String(parts[1]) : grouped
    }

    /// The faint seven-segment "88,888" behind the digits: at least five 8s, one under every
    /// digit typed, with the same commas and decimals, so the two line up from the right.
    private var ghostDigits: String {
        let raw = d.amt.isEmpty ? "0" : d.amt
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        let wholeCount = max(5, parts.first?.count ?? 1)
        let grouped = Money(currency: "").num(Double(String(repeating: "8", count: wholeCount)) ?? 88_888)
        return parts.count > 1 ? grouped + "." + String(repeating: "8", count: parts[1].count) : grouped
    }

    private var amountValue: Double { Double(d.amt) ?? 0 }

    private func amountDisplay(_ L: Ledger, compact: Bool) -> some View {
        AddAmountDisplay(currency: L.money.currency, amount: shownAmount, ghost: ghostDigits,
                         title: d.txId.isEmpty ? nil : "Edit entry", compact: compact)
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

    /// The board's field: 48pt capsule, 20pt in, faint glass.
    private var nameField: some View {
        TextField("", text: $d.name, prompt: Text(placeholder).foregroundStyle(AddInk.placeholder))
            .font(.geist(15, .medium)).foregroundStyle(AddInk.fieldText)
            .focused($naming)
            .submitLabel(.done)
            .onSubmit { naming = false }
            .onChange(of: d.name) { _, _ in d.error = "" }
            .padding(.horizontal, 20).frame(height: 48)
            .background {
                Capsule().fill(LinearGradient(colors: [AddInk.fieldTop, AddInk.fieldBottom], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(naming ? Tok.cap : Tok.fieldBorder, lineWidth: naming ? 1.5 : 1))
            }
            .accessibilityLabel(d.type == .expense ? "What was it?" : placeholder)
    }

    /// The board's status pill (`.pill`, 10 × 18, 14pt): "Saved AED 64 to Dining out" after a
    /// save, or what's missing (in the warm colour).
    @ViewBuilder
    private var errorPill: some View {
        if !d.error.isEmpty {
            Text(d.error).font(.geist(14, .medium)).foregroundStyle(Tok.hot)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background { AddPillFill(shape: Capsule()) }
                .transition(.opacity.combined(with: .move(edge: .top)))
                .accessibilityAddTraits(.updatesFrequently)
        } else if let savedNote {
            Text(savedNote).font(.geist(14)).foregroundStyle(Tok.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background { AddPillFill(shape: Capsule()) }
                .transition(.opacity.combined(with: .move(edge: .top)))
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
            case .income: incomeSection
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
                    Text(left.text).font(.geist(12)).foregroundStyle(left.over ? Tok.hot : Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            let many = L.rows.count >= AddEntryView.manyCategories
            LazyVGrid(columns: AddEntryView.grid6, spacing: 12) {
                ForEach(many ? recentCategories(L) : L.rows) { r in
                    AddTile(icon: Catalog.emoji(r.id), name: r.name, on: d.cat == r.id) { d.cat = r.id; d.error = "" }
                }
                if many {
                    AddTile(icon: "⋯", name: "All \(L.rows.count)", on: false) {
                        naming = false
                        allCategories = true
                    }
                    .accessibilityLabel("All \(L.rows.count) categories")
                }
            }
        }
    }

    /// Income has no budget category: the one lit "Income" tile says so in the board's grid
    /// (16pt from the caption, as the expense grid sits under its 16pt header row).
    private var incomeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Cap("Category")
            LazyVGrid(columns: AddEntryView.grid6, spacing: 12) {
                AddTile(icon: Catalog.emoji("income"), name: "Income", on: true) {}
                    .accessibilityLabel("Category: Income")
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

    /// Move: where the money goes, in the place the categories take for an expense.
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
            .padding(.top, 14)
        }
    }

    // MARK: Who, account

    /// "Who" (cap), 16pt, the three chips (Duo5Add: 22 → 50).
    private func whoSection(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Cap("Who")
            HStack(spacing: 8) {
                ForEach([Who.a, .b, .joint]) { w in
                    AddChip(L.name(w), on: d.who == w, fill: true) { d.who = w }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Who")
        }
    }

    @ViewBuilder
    private func accountSection(_ L: Ledger) -> some View {
        // "Paid from" (cap), 10pt, the chips (Duo5Add: 112 → 134).
        if L.accounts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Cap("Paid from")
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

    /// Up to three accounts as equal chips; more: the two used most recently (the picked one
    /// first) and an "All 11" chip that opens the list with search and owner chips.
    @ViewBuilder
    private func accountChips(_ L: Ledger, options: [Account], selected: String, purpose: AddAccountPick,
                              pick: @escaping (String) -> Void) -> some View {
        if options.count <= 3 {
            HStack(spacing: 8) {
                ForEach(options) { a in
                    AddChip(accountLabel(a), on: selected == a.id, pad: 10, fill: true) { pick(a.id) }
                }
            }
        } else {
            let shown = recentAccounts(L, options: options, selected: selected)
            HStack(spacing: 8) {
                ForEach(shown) { a in
                    AddChip(accountLabel(a), on: selected == a.id, size: 13, pad: 8, fill: true) { pick(a.id) }
                }
                AddChip("All \(options.count)", on: false, size: 13, pad: 12) {
                    naming = false
                    accountSheet = purpose
                }
                .fixedSize()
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

    @ViewBuilder
    private var deleteLink: some View {
        if !d.txId.isEmpty {
            GlowButton("Delete entry", icon: "trash", kind: .danger, compact: true, full: true) { confirmDelete = true }
        }
    }

    // MARK: Keypad and Save

    private func keypad(keyH: CGFloat, font: CGFloat, gap: CGFloat) -> some View {
        VStack(spacing: gap) {
            ForEach(0..<4, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(0..<3, id: \.self) { c in
                        let k = AddEntryView.keys[r * 3 + c]
                        Button { key(k) } label: { keyFace(k, font: font) }
                            .buttonStyle(AddKeyStyle(height: keyH, font: font))
                            .accessibilityLabel(k == "⌫" ? "Delete digit" : k == "." ? "Decimal point" : k)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func keyFace(_ k: String, font: CGFloat) -> some View {
        if k == "⌫" {
            Image(systemName: "delete.left").font(.system(size: font * 0.86, weight: .regular))
        } else {
            Text(k)
        }
    }

    /// The board's full-width primary pill, 58pt, 17pt label, breathing while there's an amount.
    private func saveButton(_ L: Ledger) -> some View {
        let has = amountValue > 0
        let label = has ? saveLabel + " · " + L.money.currency + " " + shownAmount : "Type an amount"
        return Button { save() } label: { Text(label) }
            .buttonStyle(AddSaveStyle())
            .disabled(!has)
            .glowPulse(has)
            .glowBurst(trigger: saves, paper: scheme == .light, reduceMotion: reduce)
    }

    private func key(_ k: String) {
        naming = false
        dateOpen = false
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
        guard !closing, let L = store.ledger() else { return }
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
                   importId: existing?.importId, source: existing?.source, via: existing?.via,
                   // Auto26: a new place's "Which jar?" stays until its category is changed.
                   ask: existing?.cat == cat ? existing?.ask : nil)
        // Ask25: a new spend at a payee paid about the same a month ago, not a bill yet, asks
        // "Is this a subscription?" once the keypad has closed (the card floats with the toasts).
        // Worked out before saving, so the history doesn't hold the new entry yet.
        let ask: BillAskMatch? = (existing == nil && d.type == .expense && d.billId == nil && d.debtId == nil && !trimmed.isEmpty)
            ? BillAsk.match(name: trimmed, amount: amt, date: t.date, cat: cat, history: store.tx, bills: L.bills,
                            declined: L.household.billAskNo ?? [])
            : nil
        store.save(t)
        // Wait26: a wait-list item bought and logged comes off the list.
        if existing == nil, let w = d.waitId, !w.isEmpty {
            store.removeHouseholdFields(["waitList.\(w)"])
        }
        if let ask {
            router.undo = nil; router.importUndo = nil; router.settleUndo = nil
            router.billAsk = BillAskPrompt(match: ask)
        }
        // After Save the keypad closes, for every entry (the owner's decision on the Compare
        // board: "after Save, the keypad closes (keep current)"), rather than the board's
        // stay-open-and-clear prototype.
        AccessibilityNotification.Announcement("Saved \(L.money.f(amt)) to \(savedTarget(t, L))").post()
        // Save's burst (glowBurst) and a success tap play first, then the keypad closes.
        // Reduce Motion: no burst, it closes at once.
        saves += 1
        if reduce { dismiss(); return }
        closing = true
        let close = dismiss
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            close()
        }
    }

    /// Where the money went, for "Saved AED 64 to …": the category, the account income went
    /// into, or the account money moved to.
    private func savedTarget(_ t: Tx, _ L: Ledger) -> String {
        switch t.type {
        case .expense: return L.categoryName(t.cat)
        case .income: return L.accountName(t.acct)
        case .transfer: return L.accountName(t.to ?? "")
        }
    }

    // MARK: All categories / all accounts

    private func categoryList(_ L: Ledger) -> AddCategoryList {
        AddCategoryList(rows: L.rows, selected: d.cat,
                        onPick: { id in d.cat = id; d.error = ""; allCategories = false },
                        onDone: { allCategories = false })
    }

    /// What an account list picks: its title, the accounts, the picked one, and what a pick does.
    private func accountPick(_ p: AddAccountPick, _ L: Ledger) -> (title: String, accounts: [Account], selected: String, pick: (String) -> Void) {
        let out = d.potDir == .out
        switch p {
        case .paidFrom:
            return (d.type == .income ? "Paid into" : "Paid from", L.accounts.filter { $0.type != .invest }, d.acct,
                    { id in d.acct = id; d.error = "" })
        case .from:
            return ("Move from", L.accounts, d.acct, { id in
                d.acct = id; d.error = ""
                if d.to == id { d.to = "" }
            })
        case .to:
            return ("Move to", L.accounts.filter { $0.id != d.acct }, d.to, { id in d.to = id; d.error = "" })
        case .pot:
            return (out ? "Into" : "From", L.accounts.filter { $0.type == .current || $0.type == .cash }, out ? d.to : d.acct,
                    { id in
                        if out { d.to = id } else { d.acct = id }
                        d.error = ""
                    })
        }
    }

    private func accountList(_ p: AddAccountPick, _ L: Ledger) -> AddAccountList {
        let a = accountPick(p, L)
        return AddAccountList(title: a.title, accounts: a.accounts, selected: a.selected, ledger: L,
                              onPick: { id in a.pick(id); accountSheet = nil },
                              onDone: { accountSheet = nil })
    }

    @ViewBuilder
    private var categorySheet: some View {
        if let L = store.ledger() {
            categoryList(L)
                .padding(.horizontal, 16).padding(.top, 22)
                .addSheetLook()
        }
    }

    @ViewBuilder
    private func accountPickSheet(_ p: AddAccountPick) -> some View {
        if let L = store.ledger() {
            accountList(p, L)
                .padding(.horizontal, 16).padding(.top, 22)
                .addSheetLook()
        }
    }
}

/// Which account the "All" list is picking.
private enum AddAccountPick: String, Identifiable {
    case paidFrom, from, to, pot
    var id: String { rawValue }
}

/// One line of the date pill.
private struct AddDateOption: Identifiable {
    let id: String
    let label: String
    let on: Bool
    let pick: () -> Void
}

/// Where the date chip is, so the pill can open under it above everything else.
private struct AddDateAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

private extension View {
    /// A phone sheet in the board's sheet colours.
    func addSheetLook() -> some View {
        self
            .foregroundStyle(Tok.text)
            .presentationDetents([.medium, .large])
            .glassSheetBackground()
            .presentationCornerRadius(30)
            .presentationDragIndicator(.visible)
    }
}

// MARK: - Colours (Duo5Add's CSS, Night then Paper)

private enum AddInk {
    /// `.chip` text.
    static let chipText = Color.dyn(0xD6DEDA, 0x2C3A33)
    /// `.tile` label, and when picked.
    static let tileText = Color.dyn(0xC9D2CD, 0x3F4944)
    static let tileTextOn = Color.dyn(0xFFFFFF, 0x16201B)
    /// `.key` digits.
    static let keyText = Color.dyn(0xF4FFF9, 0x16201B)
    static let keyDown = Color.dyn(0xEFFFF6, 0x18211D)
    static let keyGlow = Color.dyn(0xAAFAD7, 0x46C8A0, night: 0.35, paper: 0.35)
    /// `.gg` (×, Done).
    static let glassInk = Color.dyn(0xF4FFF9, 0x16201B)
    /// The name field (`.fld` with the board's own gradient).
    static let fieldText = Color.dyn(0xFFFFFF, 0x16201B)
    static let placeholder = Color.dyn(0x757575, 0x626B66)
    static let fieldTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 0.65)
    static let fieldBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.37)
    /// `.pill` (the date pill and the status pill).
    static let pillFill = Color.dyn(0x2A302D, 0xFFFFFF, night: 0.62, paper: 0.82)
    static let pillBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.12)
    static let pillShadow = Color.dyn(0x000000, 0x16201B, night: 0, paper: 0.25)
    /// `.sheet` and `.grab`.
    static let sheetBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.14, paper: 0.12)
    static let sheetShadow = Color.dyn(0x000000, 0x16201B, night: 0.6, paper: 0.25)
    static let grab = Color.dyn(0xFFFFFF, 0x16201B, night: 0.25, paper: 0.2)
    /// The 10pt strip on the hinge (`--k21`, `--k22`).
    static let hingeEdge = Color.dyn(0x000000, 0xC9CCC2)
    static let hingeMid = Color.dyn(0x191D1B, 0xF4F2EA)
    /// The amount screen. The bezel and the green glass are the same in both looks; only the
    /// shadows soften in Paper (`--k15`, `--k16`, `--k17`).
    static let bezelShadow = Color.dyn(0x000000, 0x16201B, night: 0.75, paper: 0.22)
    static let bezelGlow = Color.dyn(0x96F0C8, 0x50C8A0, night: 0.12, paper: 0.096)
    static let screenInset = Color.dyn(0x000000, 0x16201B, night: 0.35, paper: 0.1)
    static let lcdInk = Color(hex: 0x121813)
    static let lcdSoft = Color(hex: 0x101612, opacity: 0.7)
    static let lcdGhost = Color(hex: 0x101612, opacity: 0.07)
    static let lcdShadow = Color(hex: 0x101612, opacity: 0.15)
    /// The stage (`--k3`…`--k6`, the walls' and pedestal's fills).
    static let stageBase = Color.dyn(0x050807, 0xEEEADF)
    static let stageTop = Color.dyn(0x10201A, 0xDCE8DA)
    static let stageGlow = Color.dyn(0x6EBE96, 0x78C8A0, night: 0.30, paper: 0.33)
    static let wallLeftA = Color.dyn(0x0A0E0C, 0xCBD3C7)
    static let wallLeftB = Color.dyn(0x1A231F, 0xE3E7DE)
    static let wallRight = Color.dyn(0x151C19, 0xD6DCD1)
    static let pedestalTop = Color.dyn(0x2A332F, 0xFFFFFF)
    static let pedestalBottom = Color.dyn(0x070908, 0xDADED3)
    static let pedestalLight = Color.dyn(0xC8FFE6, 0x16201B, night: 0.10, paper: 0.07)
    /// `.scrl`: lists fade out over their last 12%.
    static var listFade: LinearGradient {
        LinearGradient(stops: [.init(color: .black, location: 0.88), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Stage

/// The still stage behind the left half (and behind the top of the phone layout): the dark
/// green room with its glow and stars, the two curved walls and the pedestal, all with the
/// board's grain. Drawn in the board's coordinates: x stretched to the width, y 1:1 from
/// `originY` (where the board's y = 0 falls), so the pedestal stays behind the name field.
/// Below 256pt it fades into the page. Nothing moves.
private struct AddStage: View {
    var originY: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let night = scheme == .dark
        Canvas { ctx, size in
            let sx = size.width / 445
            let oy = originY
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: oy + y) }
            // The walls start at the canvas top even when the board's 0 sits lower.
            let ext = min(0, -oy)

            // The room: radial-gradient(130% 85% at 50% 0%), then the glow (55% 40% at 50% 27%).
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(AddInk.stageBase))
            AddDraw.ellipse(ctx, center: pt(222.5, 0), rx: size.width * 1.3, ry: 626 * 0.85,
                            stops: [.init(color: AddInk.stageTop, location: 0), .init(color: AddInk.stageBase, location: 0.72)])
            AddDraw.ellipse(ctx, center: pt(222.5, 626 * 0.27), rx: size.width * 0.55, ry: 626 * 0.4,
                            stops: [.init(color: AddInk.stageGlow, location: 0), .init(color: AddInk.stageGlow.opacity(0), location: 0.7)])

            // Stars (Night only), in the board's 222×189 box from x 111.
            if night {
                for s in AddStage.stars {
                    let c = pt(111 + 222 * s.x, 189 * s.y)
                    let r = s.r * 0.75
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                             with: .color(Color.white.opacity(s.a)))
                }
            }

            // The grain's opacity per shape (Paper sets every grain layer to .22).
            func grain(_ n: Double) -> Double { night ? n : 0.22 }
            // Left wall: M0 0 H151 C118 42 169 85 136 130 C106 177 159 212 121 255 L0 283 Z
            var left = Path()
            left.move(to: pt(0, ext)); left.addLine(to: pt(151, ext)); left.addLine(to: pt(151, 0))
            left.addCurve(to: pt(136, 130), control1: pt(118, 42), control2: pt(169, 85))
            left.addCurve(to: pt(121, 255), control1: pt(106, 177), control2: pt(159, 212))
            left.addLine(to: pt(0, 283)); left.closeSubpath()
            ctx.fill(left, with: .linearGradient(Gradient(colors: [AddInk.wallLeftA, AddInk.wallLeftB]),
                                                 startPoint: pt(0, 0), endPoint: pt(151, 0)))
            AddDraw.grain(ctx, left, opacity: grain(0.5))

            // Right wall: M445 0 H298 C329 47 280 94 320 142 C352 184 307 224 343 264 L445 295 Z
            var right = Path()
            right.move(to: pt(445, ext)); right.addLine(to: pt(298, ext)); right.addLine(to: pt(298, 0))
            right.addCurve(to: pt(320, 142), control1: pt(329, 47), control2: pt(280, 94))
            right.addCurve(to: pt(343, 264), control1: pt(352, 184), control2: pt(307, 224))
            right.addLine(to: pt(445, 295)); right.closeSubpath()
            ctx.fill(right, with: .color(AddInk.wallRight))
            AddDraw.grain(ctx, right, opacity: grain(0.45))

            // Pedestal: M67 244 C129 226 316 226 378 242 L400 361 L44 361 Z
            var ped = Path()
            ped.move(to: pt(67, 244))
            ped.addCurve(to: pt(378, 242), control1: pt(129, 226), control2: pt(316, 226))
            ped.addLine(to: pt(400, 361)); ped.addLine(to: pt(44, 361)); ped.closeSubpath()
            ctx.fill(ped, with: .linearGradient(Gradient(colors: [AddInk.pedestalTop, AddInk.pedestalBottom]),
                                                startPoint: pt(0, 230), endPoint: pt(0, 361)))
            AddDraw.grain(ctx, ped, opacity: grain(0.4))
            // The light along its top edge.
            ctx.fill(Path(ellipseIn: CGRect(x: (222.5 - 131) * sx, y: oy + 231, width: 262 * sx, height: 12)),
                     with: .color(AddInk.pedestalLight))

            // The fade into the page: 370pt from y 256 (transparent, 88% at 45%, solid).
            let fade = CGRect(x: 0, y: oy + 256, width: size.width, height: 370)
            ctx.fill(Path(fade), with: .linearGradient(
                Gradient(stops: [.init(color: Tok.bg.opacity(0), location: 0), .init(color: Tok.bg.opacity(0.88), location: 0.45),
                                 .init(color: Tok.bg, location: 1)]),
                startPoint: CGPoint(x: 0, y: fade.minY), endPoint: CGPoint(x: 0, y: fade.maxY)))
            if fade.maxY < size.height {
                ctx.fill(Path(CGRect(x: 0, y: fade.maxY, width: size.width, height: size.height - fade.maxY)), with: .color(Tok.bg))
            }
        }
        .accessibilityHidden(true)
    }

    /// The board's 12 stars: position in the box (0…1), size (px) and opacity.
    private static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat, a: Double)] = [
        (0.12, 0.08, 1.4, 0.9), (0.30, 0.18, 1.0, 0.7), (0.46, 0.06, 1.6, 0.9), (0.62, 0.22, 1.0, 0.6),
        (0.78, 0.12, 1.3, 0.8), (0.20, 0.34, 1.0, 0.5), (0.54, 0.40, 1.2, 0.6), (0.70, 0.46, 1.0, 0.5),
        (0.38, 0.52, 1.0, 0.4), (0.86, 0.30, 1.0, 0.6), (0.08, 0.48, 1.0, 0.4), (0.58, 0.58, 1.4, 0.5),
    ]
}

/// Drawing helpers for the stage and the amount screen.
private enum AddDraw {
    /// A CSS elliptical radial gradient: radii `rx` × `ry` around `center`.
    static func ellipse(_ ctx: GraphicsContext, center: CGPoint, rx: CGFloat, ry: CGFloat, stops: [Gradient.Stop]) {
        guard rx > 0, ry > 0 else { return }
        var g = ctx
        g.translateBy(x: center.x, y: center.y)
        g.scaleBy(x: rx, y: ry)
        g.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
               with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: 1))
    }

    /// The board's `feTurbulence` grain (pale green-grey specks) tiled over a shape.
    static func grain(_ ctx: GraphicsContext, _ path: Path, opacity: Double) {
        guard let noise else { return }
        var c = ctx
        c.clip(to: path)
        c.opacity = opacity
        let img = c.resolve(Image(decorative: noise, scale: 2))
        let t: CGFloat = 96
        let b = path.boundingRect
        var y = (b.minY / t).rounded(.down) * t
        while y < b.maxY {
            var x = (b.minX / t).rounded(.down) * t
            while x < b.maxX {
                c.draw(img, in: CGRect(x: x, y: y, width: t, height: t))
                x += t
            }
            y += t
        }
    }

    /// 192×192 px of fixed noise, drawn at 96pt: colour (0.62, 0.72, 0.66), random alpha.
    static let noise: CGImage? = {
        let n = 192
        var px = [UInt8](repeating: 0, count: n * n * 4)
        var seed: UInt32 = 4
        for i in 0..<(n * n) {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let r = Double(seed >> 8) / Double(1 << 24)
            let a = max(0, min(1, 1.1 * r - 0.1))
            px[i * 4] = UInt8(158 * a)
            px[i * 4 + 1] = UInt8(184 * a)
            px[i * 4 + 2] = UInt8(168 * a)
            px[i * 4 + 3] = UInt8(255 * a)
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()
}

/// The hinge strip between the halves (black edges, a soft grey middle; cream in Paper).
private struct AddHinge: View {
    var body: some View {
        LinearGradient(stops: [.init(color: AddInk.hingeEdge, location: 0), .init(color: AddInk.hingeMid, location: 0.5),
                               .init(color: AddInk.hingeEdge, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

// MARK: - Amount screen

/// The LCD: a pale green screen (372×112, 25 corner) in a dark 10pt bezel (34 corner), "AED"
/// top left, the amount in 66pt mono digits on the right over faint "88,888" segments.
private struct AddAmountDisplay: View {
    var currency: String
    var amount: String
    var ghost: String
    var title: String?
    var compact: Bool

    var body: some View {
        let screen = RoundedRectangle(cornerRadius: compact ? 22 : 25, style: .continuous)
        let bezel = RoundedRectangle(cornerRadius: compact ? 30 : 34, style: .continuous)
        let label: CGFloat = compact ? 12 : 13
        ZStack(alignment: .topLeading) {
            AddLCDGlass()
            // inset 0 3px 10px: the screen sits a little under the bezel.
            screen.stroke(AddInk.screenInset, lineWidth: 10).blur(radius: 5).offset(y: 3)
            // inset 0 -2px 0 white .35: the lit lower lip.
            screen.strokeBorder(LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.8),
                                                       .init(color: .white.opacity(0.35), location: 1)],
                                               startPoint: .top, endPoint: .bottom), lineWidth: 2)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(currency).font(.geist(label, .semibold)).tracking(em: 0.12, size: label)
                Spacer(minLength: 8)
                if let title {
                    Text(title.uppercased()).font(.geist(label, .semibold)).tracking(em: 0.12, size: label).lineLimit(1)
                }
            }
            .foregroundStyle(AddInk.lcdSoft)
            .padding(.horizontal, 20).padding(.top, compact ? 12 : 16)
            digits
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.horizontal, compact ? 18 : 22)
        }
        .frame(height: compact ? 84 : 112)
        .clipShape(screen)
        .padding(compact ? 8 : 10)
        .background {
            bezel.fill(LinearGradient(colors: [Color(hex: 0x2B3330), Color(hex: 0x0C0F0E)], startPoint: .top, endPoint: .bottom))
                .overlay(bezel.strokeBorder(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0)],
                                                           startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.1)), lineWidth: 1))
                .shadow(color: AddInk.bezelShadow, radius: 22, y: 22)
                .shadow(color: AddInk.bezelGlow, radius: 20)
        }
        .frame(maxWidth: 392)
        .frame(maxWidth: .infinity)
    }

    /// The biggest size that fits (the board's 66pt first).
    @ViewBuilder
    private var digits: some View {
        if compact {
            ViewThatFits(in: .horizontal) { row(50); row(42); row(36); row(30) }
        } else {
            ViewThatFits(in: .horizontal) { row(66); row(56); row(46); row(38); row(30) }
        }
    }

    private func row(_ s: CGFloat) -> some View {
        ZStack(alignment: .trailing) {
            Text(ghost).foregroundStyle(AddInk.lcdGhost)
            Text(amount).foregroundStyle(AddInk.lcdInk)
                .shadow(color: AddInk.lcdShadow, radius: 0, x: 2, y: 3)
                .contentTransition(.numericText())
        }
        .font(AddLCDFont.font(s))
        .tracking(-0.02 * s)
        .lineLimit(1)
        .fixedSize()
    }
}

/// radial-gradient(120% 90% at 30% 20%, #C9D8CC, #9DB0A3 60%, #7E9386).
private struct AddLCDGlass: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0x7E9386)))
            AddDraw.ellipse(ctx, center: CGPoint(x: size.width * 0.3, y: size.height * 0.2),
                            rx: size.width * 1.2, ry: size.height * 0.9,
                            stops: [.init(color: Color(hex: 0xC9D8CC), location: 0), .init(color: Color(hex: 0x9DB0A3), location: 0.6),
                                    .init(color: Color(hex: 0x7E9386), location: 1)])
        }
        .accessibilityHidden(true)
    }
}

/// The board sets the digits in Geist Mono 500 (`font: 500 66px/1 'Geist Mono'`), bundled
/// with the app (its zero has the slash the board shows).
private enum AddLCDFont {
    static func font(_ s: CGFloat) -> Font { .geistMono(s, .medium) }
}

// MARK: - Chips, tiles, keys, buttons

private enum AddFillKind { case chip, tile, key }

/// The board's glass for `.chip`, `.tile .ic` and `.key`, and the lit state of chips and tiles
/// (mint glass with a glow in Night, ink with a mint underglow in Paper).
private struct AddFill<S: InsettableShape>: View {
    var shape: S
    var on: Bool
    var kind: AddFillKind = .chip
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if on {
            lit
        } else {
            plain
        }
    }

    @ViewBuilder
    private var lit: some View {
        if scheme == .dark {
            shape.fill(Tok.litGradient)
                .shadow(color: Color(hex: 0x96F0C8, opacity: kind == .tile ? 0.32 : 0.3), radius: 11)
        } else {
            shape.fill(Color(hex: 0x18211D))
                .overlay(shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0xA0F5D2, opacity: 0), location: 0.5),
                                                           .init(color: Color(hex: 0xA0F5D2, opacity: 0.6), location: 1)],
                                                   startPoint: .top, endPoint: .bottom)))
                .shadow(color: Color(hex: 0x288C6E, opacity: 0.4), radius: 7, y: 6)
        }
    }

    @ViewBuilder
    private var plain: some View {
        let night = scheme == .dark
        let top: Color = night ? .white.opacity(kind == .tile ? 0.1 : 0.09) : .white
        let bottom: Color = night ? .white.opacity(0.03) : .white.opacity(kind == .chip ? 0.7 : 0.66)
        let nightBorder: Double = kind == .chip ? 0.13 : kind == .tile ? 0.12 : 0.1
        let border: Color = night ? .white.opacity(nightBorder) : Color(hex: 0x16201B, opacity: kind == .chip ? 0.14 : 0.12)
        let lift: Color = (!night && kind == .key) ? Color(hex: 0x16201B, opacity: 0.16) : .clear
        shape.fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(border, lineWidth: 1))
            .shadow(color: lift, radius: 5, y: 4)
    }
}

/// `.chip`: 42pt glass pill, 14pt medium, 16pt in. `fill` stretches it (Who, accounts),
/// `leading` puts the label on the left (the date pill), `icon` adds the calendar.
private struct AddChip: View {
    var label: String
    var on: Bool
    var size: CGFloat
    var height: CGFloat
    var pad: CGFloat
    var fill: Bool
    var leading: Bool
    var icon: Bool
    var action: () -> Void

    init(_ label: String, on: Bool, size: CGFloat = 14, height: CGFloat = 42, pad: CGFloat = 16, fill: Bool = false,
         leading: Bool = false, icon: Bool = false, action: @escaping () -> Void) {
        self.label = label; self.on = on; self.size = size; self.height = height; self.pad = pad
        self.fill = fill; self.leading = leading; self.icon = icon; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if icon {
                    AddCalendarIcon()
                        .stroke(style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                        .frame(width: 15, height: 15)
                }
                Text(label).font(.geist(size, .medium)).lineLimit(1)
            }
            .padding(.horizontal, pad)
            .frame(maxWidth: fill ? .infinity : nil, minHeight: height, alignment: leading ? .leading : .center)
            .foregroundStyle(on ? Tok.onLit : AddInk.chipText)
            .background { AddFill(shape: Capsule(), on: on, kind: .chip) }
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// `.tile`: 52pt glass square (18 corner) with the emoji, the 11pt name under it.
private struct AddTile: View {
    var icon: String
    var name: String
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(icon).font(.system(size: 20))
                    .foregroundStyle(on ? Tok.onLit : AddInk.tileText)
                    .frame(width: 52, height: 52)
                    .background { AddFill(shape: RoundedRectangle(cornerRadius: 18, style: .continuous), on: on, kind: .tile) }
                Text(name).font(.geist(11, .medium)).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(on ? AddInk.tileTextOn : AddInk.tileText)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// `.key`: glass pill (72pt and 28pt on the open Duo), lit mint (ink in Paper) while pressed.
private struct AddKeyStyle: ButtonStyle {
    var height: CGFloat
    var font: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        AddKeyBody(configuration: configuration, height: height, font: font)
    }
}

private struct AddKeyBody: View {
    let configuration: ButtonStyleConfiguration
    let height: CGFloat
    let font: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let down = configuration.isPressed
        configuration.label
            .font(.geist(font))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .foregroundStyle(down ? Tok.onLit : AddInk.keyText)
            .background {
                if down {
                    Capsule().fill(AddInk.keyDown).shadow(color: AddInk.keyGlow, radius: 14)
                } else {
                    AddFill(shape: Capsule(), on: false, kind: .key)
                }
            }
            .contentShape(Capsule())
            .scaleEffect(down && !reduce ? 0.94 : 1)
            .animation(Motion.quick, value: down)
    }
}

/// `.gb` at the board's Save size: 58pt, 17pt semibold.
private struct AddSaveStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { AddSaveBody(configuration: configuration) }
}

private struct AddSaveBody: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        configuration.label
            .font(.geist(17, .semibold))
            .lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(Tok.primaryText)
            .padding(.horizontal, 26)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background { GlowFill(kind: .primary) }
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
            .opacity(enabled ? 1 : 0.42)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// `.gg`: the × and Done glass (white glass with a mint underglow and a soft drop in Paper).
private struct AddGlassFill<S: InsettableShape>: View {
    var shape: S
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark {
            shape.fill(LinearGradient(colors: [.white.opacity(0.11), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        } else {
            shape.fill(LinearGradient(colors: [.white.opacity(0.96), .white.opacity(0.72)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0x3CAA8C, opacity: 0), location: 0.6),
                                                           .init(color: Color(hex: 0x3CAA8C, opacity: 0.3), location: 1)],
                                                   startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(Color(hex: 0x16201B, opacity: 0.16), lineWidth: 1))
                .shadow(color: Color(hex: 0x16201B, opacity: 0.2), radius: 6, y: 5)
        }
    }
}

/// `.pill`: frosted dark glass (white in Paper).
private struct AddPillFill<S: InsettableShape>: View {
    var shape: S
    var body: some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill(AddInk.pillFill))
            .overlay(shape.strokeBorder(AddInk.pillBorder, lineWidth: 1))
            .shadow(color: AddInk.pillShadow, radius: 11, y: 8)
    }
}

/// The board's small Done button (`.gg`, 36pt, 13pt).
private struct AddDoneButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("Done").font(.geist(13, .semibold)).foregroundStyle(AddInk.glassInk)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background { AddGlassFill(shape: Capsule()) }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.95))
    }
}

/// The board's × (M6 6l12 12M18 6L6 18 in 24×24).
private struct AddCrossIcon: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        var path = Path()
        path.move(to: p(6, 6)); path.addLine(to: p(18, 18))
        path.move(to: p(18, 6)); path.addLine(to: p(6, 18))
        return path
    }
}

/// The board's calendar (M5 5h14v15H5z M5 10h14 M9 3v4 M15 3v4 in 24×24).
private struct AddCalendarIcon: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        var path = Path()
        path.addRect(CGRect(origin: p(5, 5), size: CGSize(width: 14 * s, height: 15 * s)))
        path.move(to: p(5, 10)); path.addLine(to: p(19, 10))
        path.move(to: p(9, 3)); path.addLine(to: p(9, 7))
        path.move(to: p(15, 3)); path.addLine(to: p(15, 7))
        return path
    }
}

// MARK: - Sheets

/// The board's in-panel sheet (`.sheet`): 30pt top corners, the grab bar, rising from the
/// bottom of a half on the open Duo.
private struct AddPanelSheet<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
        VStack(spacing: 0) {
            Capsule().fill(AddInk.grab).frame(width: 40, height: 5).padding(.bottom, 12)
                .accessibilityHidden(true)
            content
        }
        .padding(.horizontal, 16).padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            shape.fill(LinearGradient(colors: [Tok.sheetTop, Tok.sheetBottom], startPoint: .top, endPoint: .bottom))
                .overlay(shape.stroke(AddInk.sheetBorder, lineWidth: 1))
                .shadow(color: AddInk.sheetShadow, radius: 20, y: -12)
                .ignoresSafeArea(edges: .bottom)
        }
        .foregroundStyle(Tok.text)
        .accessibilityAddTraits(.isModal)
    }
}

/// "All 24 categories": group chips, then every category by group (24 or more categories).
private struct AddCategoryList: View {
    var rows: [BudgetRow]
    var selected: String
    var onPick: (String) -> Void
    var onDone: () -> Void
    /// nil: all groups.
    @State private var group: CatGroup?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("All \(rows.count) categories").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                AddDoneButton(action: onDone)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    AddChip("All", on: group == nil, size: 13, height: 34, pad: 12) { group = nil }
                    ForEach(groups, id: \.0) { g in
                        AddChip(g.1, on: group == g.0, size: 13, height: 34, pad: 12) { group = g.0 }
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 6)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(groups.filter { group == nil || $0.0 == group }, id: \.0) { g in
                        Cap(g.1).padding(.top, 12).padding(.bottom, 8)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 10) {
                            ForEach(rows.filter { $0.group == g.0 }) { r in
                                AddTile(icon: Catalog.emoji(r.id), name: r.name, on: selected == r.id) { onPick(r.id) }
                            }
                        }
                    }
                }
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .mask { AddInk.listFade }
            .padding(.top, 2)
        }
    }

    /// The groups that have categories, in the usual order.
    private var groups: [(CatGroup, String)] {
        Catalog.groups.filter { g in rows.contains { $0.group == g.0 } }
    }
}

/// A group in the account list: an owner, or cash.
private enum AddOwner: Hashable {
    case who(Who), cash
    static func of(_ a: Account) -> AddOwner { a.type == .cash ? .cash : .who(a.who) }
}

/// "Paid from · 11 accounts": search by name or last four digits, owner chips, the accounts
/// grouped by owner (Joint, A, B, Cash) with their balances.
private struct AddAccountList: View {
    var title: String
    var accounts: [Account]
    var selected: String
    var ledger: Ledger
    var onPick: (String) -> Void
    var onDone: () -> Void
    @State private var query = ""
    /// nil: everyone.
    @State private var owner: AddOwner?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("\(title) · \(accounts.count) accounts").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                AddDoneButton(action: onDone)
            }
            SearchField(text: $query, prompt: "Name or last 4 digits")
                .padding(.top, 12)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    AddChip("All", on: owner == nil, size: 13, height: 34, pad: 12) { owner = nil }
                    ForEach(groups, id: \.self) { g in
                        AddChip(name(g), on: owner == g, size: 13, height: 34, pad: 12) { owner = g }
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(groups.filter { owner == nil || owner == $0 }, id: \.self) { g in
                        let list = shown.filter { AddOwner.of($0) == g }
                        if !list.isEmpty {
                            Cap(name(g)).padding(.top, 12).padding(.bottom, 2)
                            ForEach(Array(list.enumerated()), id: \.element.id) { i, a in row(a, first: i == 0) }
                        }
                    }
                    if shown.isEmpty {
                        Text("No account matches.").font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 16)
                    }
                }
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .mask { AddInk.listFade }
        }
    }

    private var groups: [AddOwner] {
        let all: [AddOwner] = [.who(.joint), .who(.a), .who(.b), .cash]
        return all.filter { g in accounts.contains { AddOwner.of($0) == g } }
    }

    private func name(_ g: AddOwner) -> String {
        switch g {
        case .who(let w): return ledger.name(w)
        case .cash: return "Cash"
        }
    }

    private var shown: [Account] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return accounts.filter { a in
            if let owner, AddOwner.of(a) != owner { return false }
            if q.isEmpty { return true }
            return a.name.lowercased().contains(q) || (a.last4 ?? "").contains(q) || (a.bank ?? "").lowercased().contains(q)
        }
    }

    /// `.lrow`: name, "··4821 · Joint" under it, the balance (13pt) on the right.
    private func row(_ a: Account, first: Bool) -> some View {
        let bal = ledger.balance(a)
        let last4: String? = a.last4.flatMap { $0.isEmpty ? nil : "··" + $0 }
        let sub = [last4, name(AddOwner.of(a))].compactMap { $0 }.joined(separator: " · ")
        return Button {
            onPick(a.id)
        } label: {
            ListRow(title: a.name, sub: sub, first: first, selected: selected == a.id, trailing: {
                Text(ledger.money.num(bal)).font(.geist(13)).foregroundStyle(bal < 0 ? Tok.hot : Tok.sub)
                    .lineLimit(1).fixedSize()
            })
        }
        .buttonStyle(.press)
    }
}

// MARK: Pick a date

/// The calendar for "Pick a date…".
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
