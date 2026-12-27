import SwiftUI

// MARK: Shared form pieces (glass sheets)

/// Small soft label above a field.
struct FormLabel: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.geist(13, .medium)).foregroundStyle(Tok.sub).padding(.bottom, 6)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The glass text field used in every form (48pt, 16 corner).
struct CreamField: View {
    var placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Tok.sub))
            .font(.geist(15, .medium))
            .foregroundStyle(Tok.text)
            .keyboardType(keyboard)
            .glassField()
    }
}

/// A picker chip in forms (the glass `Chip`; lit when picked).
struct CreamChip: View {
    var label: String
    var on: Bool
    var action: () -> Void
    var body: some View {
        Chip(label, on: on, action: action)
    }
}

/// Day-of-month picker: − day +
struct DayStepper: View {
    var label: String
    @Binding var day: Int
    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(.geist(15)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            RoundButton(icon: "minus", label: "Earlier day", size: 44) { day = max(1, day - 1) }
            Text("\(day)").font(.geist(20, .medium)).foregroundStyle(Tok.text).frame(minWidth: 36)
                .contentTransition(.numericText())
            RoundButton(icon: "plus", label: "Later day", size: 44) { day = min(31, day + 1) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityValue("Day \(day)")
        .accessibilityAdjustableAction { dir in
            if dir == .increment { day = min(31, day + 1) } else if dir == .decrement { day = max(1, day - 1) }
        }
    }
}

/// Title on top, fields in the middle (scrolling), Save / Delete pinned at the bottom
/// (above the keyboard while typing), so they're reachable at any detent and text size.
struct FormSheetFrame<Content: View>: View {
    var kicker: String
    var title: String
    var saveTitle = "Save"
    var canSave = true
    var onSave: () -> Void
    var onDelete: (() -> Void)? = nil
    var deleteMessage = ""
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            buttons
        }
        .foregroundStyle(Tok.text)
        .keyboardDoneBar()
        .glassSheetBackground()
        .presentationCornerRadius(30)
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Cap(kicker)
                Text(title).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
        }
        .padding(.horizontal, 20).padding(.top, 22)
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            if let onDelete {
                GlowButton("Delete", icon: "trash", kind: .danger) { confirm = true }
                    .confirmationDialog("Delete \(title.lowercased())?", isPresented: $confirm, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { onDelete(); dismiss() }
                    } message: { Text(deleteMessage) }
            }
            GlowButton(saveTitle, kind: .primary, full: true) { onSave(); dismiss() }
                .disabled(!canSave)
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
    }
}

func parseAmount(_ s: String) -> Double? {
    Double(s.replacingOccurrences(of: ",", with: "").trimmingCharacters(in: .whitespaces))
}

/// "1250" or "1250.50" for a form field (forms' own copy, so they don't lean on another file).
private func formNum(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(format: "%.2f", x) }

struct FormHost: View {
    var form: FormSheet
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    var body: some View {
        switch form {
        case .account(let a): AccountForm(editing: a)
        case .bill(let b): BillForm(editing: b)
        case .pot(let g): PotSheet(editing: g)
        case .pay(let w): PayForm(who: w)
        case .budget(let c): BudgetSheet(cat: c)
        // Store and router handed in again inside the stack (see ShellTabStack in MainView).
        case .settings: NavigationStack { SettingsView(showBack: false).environment(store).environment(router) }.glassSheetBackground()
        case .newCategory: BudgetSheet(cat: nil)
        case .debt(let d): LoanForm(editing: d)
        case .planned(let p): PlannedForm(editing: p)
        case .trip(let t): TripForm(editing: t)
        case .newCard: AccountForm(editing: nil, preset: .card)
        case .newCardEnding(let d): AccountForm(editing: nil, preset: .card, digits: d)
        case .newInvestment: AccountForm(editing: nil, preset: .invest)
        case .asset(let a): AssetForm(editing: a)
        case .tripSpend(let t): TripSpendSheet(trip: t)
        case .cardPlan(let d, let card): PlanForm(editing: d, card: card)
        }
    }
}

// MARK: Bottom sheets that fit their content (category, pot)

private struct SheetHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Glass bottom sheet with 30pt top corners, as tall as what's in it. The system
/// caps the height at the large detent; anything taller (a small phone, large text,
/// the keyboard up) scrolls as a whole, so the buttons at the end stay reachable.
/// It can also be dragged up to the full height.
struct FitSheet<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var height: CGFloat = 420
    /// The fitted height until it's dragged up to `.large`.
    @State private var detent: PresentationDetent = .height(420)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 34)
                .background(GeometryReader { g in Color.clear.preference(key: SheetHeightKey.self, value: g.size.height) })
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .onPreferenceChange(SheetHeightKey.self) { h in
            guard h > 0, h != height else { return }
            let fitted = detent != .large
            height = h
            if fitted { detent = .height(h) }
        }
        .foregroundStyle(Tok.text)
        .keyboardDoneBar()
        .presentationDetents([.height(height), .large], selection: $detent)
        .presentationContentInteraction(.scrolls)
        .glassSheetBackground()
        .presentationCornerRadius(30)
        .presentationDragIndicator(.visible)
    }
}

/// Glass 52pt input with the caption-colour ring while typing.
struct SheetField: View {
    var placeholder: String
    @Binding var text: String
    var size: CGFloat = 17
    var keyboard: UIKeyboardType = .default
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(Tok.sub))
            .font(.geist(size, .medium))
            .foregroundStyle(Tok.text)
            .keyboardType(keyboard)
            .focused($focused)
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(shape.fill(Tok.field))
            .overlay(shape.strokeBorder(focused ? Tok.cap : Tok.fieldBorder, lineWidth: focused ? 2 : 1))
            .animation(Motion.quick, value: focused)
    }
}

@MainActor
private func sheetLabel(_ text: String) -> some View {
    Text(text).font(.geist(13, .medium)).foregroundStyle(Tok.sub).padding(.top, 12).padding(.bottom, 6)
}

@MainActor
private func sheetError(_ text: String, center: Bool = false) -> some View {
    Text(text).font(.geist(13, .semibold)).foregroundStyle(Tok.hot)
        .multilineTextAlignment(center ? .center : .leading)
        .frame(maxWidth: .infinity, minHeight: 18, alignment: center ? .center : .leading)
}

/// A soft explanatory line under a field.
@MainActor
private func formNote(_ text: String) -> some View {
    Text(text).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 6)
        .fixedSize(horizontal: false, vertical: true)
}

/// A sheet's small kicker and big title.
@MainActor
private func sheetTitle(_ kicker: String?, _ title: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        if let kicker { Cap(kicker) }
        Text(title).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Category (bottom sheet)

/// Tap a category on Budget (or "+ New category"): name, Needs / Wants, which jar it
/// goes in (or Bills), monthly limit. Pocket money only has the limit. Delete swaps the sheet's content for
/// the "where should its entries go?" step. A new category marked "A bill" (Fix28Quick) goes on
/// to the bill form, filled in with its name, category and amount, so it becomes a real bill in
/// Bills and on Budget's checklist.
@MainActor
struct BudgetSheet: View {
    /// nil: a new category.
    var cat: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var group = "needs"
    @State private var limit: Double = 0
    @State private var text = "0"
    @State private var error = ""
    @State private var deleting = false
    /// "" nothing picked yet, "none" leave uncategorised, otherwise a category id.
    @State private var moveTo = ""
    /// "Or move money in from": the category giving up part of its limit ("" none).
    @State private var moveFrom = ""
    @State private var moveText = ""
    @State private var loaded = false
    /// "Goes in": a jar id or "bill" you picked; "" follows the default for the group.
    @State private var jar = ""
    /// The amount typed is a weekly one (saved as the month's share: × days in the month ÷ 7).
    @State private var weekly = false
    @FocusState private var typing: Bool

    var body: some View {
        if let L = store.ledger() {
            FitSheet {
                if deleting, let id = cat {
                    deleteStep(L, id)
                } else {
                    form(L)
                }
            }
            .onAppear { load(L) }
        }
    }

    private var isPocketMoney: Bool { cat.map(Catalog.isPocketMoney) ?? false }

    private func form(_ L: Ledger) -> some View {
        let id = cat ?? ""
        let isNew = cat == nil
        let lock = isPocketMoney
        return VStack(alignment: .leading, spacing: 0) {
            if lock {
                sheetTitle("Monthly limit", L.categoryName(id))
            } else {
                Cap(isNew ? "New category" : "Edit category")
                VStack(alignment: .leading, spacing: 10) {
                    SheetField(placeholder: "Category name", text: $name, size: 18)
                    HStack(spacing: 8) {
                        groupChip("Needs", "needs")
                        groupChip("Wants", "wants")
                    }
                    // Budget (Bud6): each item is its own jar, part of the weekly jar (refills on
                    // Mondays), or a bill in the checklist.
                    Text("Goes in").font(.geist(13, .medium)).foregroundStyle(Tok.sub).padding(.top, 6)
                    FlowLayout(spacing: 6) {
                        Chip("Its own jar", on: placeKind(L) == .own) { jar = ownJar(L); error = "" }
                        Chip("The weekly jar", on: placeKind(L) == .weekly) { jar = "wk"; error = "" }
                        Chip("A bill", on: placeKind(L) == .bill) { jar = "bill"; error = "" }
                    }
                    // Your parents' rent's category counts with the bills, once, never as a jar.
                    if let c = cat, c == L.parentsBillCat {
                        Text("It's your parents' rent (Parents' rent › Change), so Budget counts it with the bills, never as a jar.")
                            .font(.geist(12)).foregroundStyle(Tok.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("Amount").font(.geist(13, .medium)).foregroundStyle(Tok.sub).padding(.top, 6)
                    HStack(spacing: 8) {
                        Chip("Each month", on: !weekly) { per(false, L) }
                        Chip("Each week", on: weekly) { per(true, L) }
                    }
                }
                .padding(.top, 10)
            }
            limitStepper(L)
            Text(stepperNote(L, id: id, isNew: isNew))
                .font(.geist(13.5)).foregroundStyle(Tok.sub).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            if !isNew { extras(L, id) }
            sheetError(error, center: true).padding(.top, 6)
            formButtons(L, id: id, isNew: isNew)
            if !isNew && !lock {
                Button { deleting = true; moveTo = ""; error = "" } label: {
                    Text("Delete category").font(.geist(14, .medium)).foregroundStyle(Tok.hot)
                        .frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.top, 8)
            }
        }
    }

    private func limitStepper(_ L: Ledger) -> some View {
        HStack {
            RoundButton(icon: "minus", label: "Less", size: 58) { set(limit - 50) }
            Spacer()
            VStack(spacing: 0) {
                Text(L.money.currency).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                TextField("0", text: $text)
                    .font(.geist(52)).tracking(em: -0.03, size: 52)
                    .foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center).keyboardType(.numberPad).focused($typing)
                    .onChange(of: text) { _, v in if typing { limit = max(0, parseAmount(v) ?? 0) } }
                    .accessibilityLabel(weekly ? "Weekly amount" : "Monthly limit")
            }
            Spacer()
            RoundButton(icon: "plus", label: "More", size: 58) { set(limit + 50) }
        }
        .padding(.top, 14).padding(.bottom, 12)
    }

    private func formButtons(_ L: Ledger, id: String, isNew: Bool) -> some View {
        let avg = isNew ? 0 : L.jarAverage(of: id)
        return HStack(spacing: 8) {
            GlowButton("3-month avg · \(L.money.num(avg))", kind: .outline, full: true) { set(weekly ? avg * 7 / days(L) : avg) }
            GlowButton("Save", kind: .primary, full: true) { save(L) }
        }
        .padding(.top, 6)
    }

    /// Existing categories: move money in from one with room, and the latest entries
    /// (as the Mac's category panel).
    private func extras(_ L: Ledger, _ id: String) -> some View {
        // As the jars count it: your parents' cheques are their bill's (`Ledger.jarRows`).
        let from = Array(L.jarRows.filter { $0.id != id && $0.left > 0 }.sorted { $0.left > $1.left }.prefix(6))
        let latest = Array(L.jarExpenses.filter { $0.cat == id }.prefix(4))
        return VStack(alignment: .leading, spacing: 0) {
            if !from.isEmpty {
                sheetLabel("Or move money in from")
                FlowLayout(spacing: 6) {
                    ForEach(from) { r in
                        CreamChip(label: "\(r.name) · \(L.money.f(r.left))", on: moveFrom == r.id) {
                            moveFrom = moveFrom == r.id ? "" : r.id; error = ""
                        }
                    }
                }
                if !moveFrom.isEmpty {
                    SheetField(placeholder: "Amount to move", text: $moveText, size: 16, keyboard: .decimalPad).padding(.top, 8)
                    formNote("Comes off \(L.categoryName(moveFrom))’s limit and goes on top of this one when you save.")
                }
            }
            if !latest.isEmpty {
                sheetLabel("Latest in this category")
                ForEach(Array(latest.enumerated()), id: \.element.id) { i, t in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(String(DateKit.dayLabel(t.date).dropFirst(4))).font(.geist(13)).foregroundStyle(Tok.sub)
                            .frame(width: 50, alignment: .leading)
                        Text(t.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        AmountText(text: L.money.f(t.amt))
                    }
                    .padding(.vertical, 9)
                    .overlay(alignment: .top) { if i > 0 { Hairline() } }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(.top, 4).padding(.bottom, 6)
    }

    private func deleteStep(_ L: Ledger, _ id: String) -> some View {
        let use = L.usage(of: id)
        let used = use.entries + use.bills > 0
        return VStack(alignment: .leading, spacing: 0) {
            sheetTitle("Delete category", "Delete \(name.isEmpty ? L.categoryName(id) : name)?")
            Text(usageText(entries: use.entries, bills: use.bills)).font(.geist(14.5)).foregroundStyle(Tok.text).padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
            if used {
                // "Leave uncategorised" first so it's always in view; every chip shows at once.
                FlowLayout(spacing: 6) {
                    CreamChip(label: "Leave uncategorised", on: moveTo == "none") { moveTo = "none"; error = "" }
                    ForEach(L.rows.filter { $0.id != id }) { r in
                        CreamChip(label: r.name, on: moveTo == r.id) { moveTo = r.id; error = "" }
                    }
                }
                .padding(.top, 14)
                formNote("Uncategorised entries stay in Activity but stop counting toward any budget.").padding(.top, 4)
            }
            sheetError(error).padding(.top, 10)
            HStack(spacing: 8) {
                GlowButton("Keep it", full: true) { deleting = false; moveTo = ""; error = "" }
                GlowButton("Delete", kind: .danger, full: true) {
                    if used && moveTo.isEmpty { error = "Choose where its entries should go."; return }
                    store.deleteCategory(id, moveTo: moveTo.isEmpty || moveTo == "none" ? nil : moveTo)
                    dismiss()
                }
            }
            .padding(.top, 6)
        }
    }

    private func usageText(entries: Int, bills: Int) -> String {
        let n = entries + bills
        if n == 0 { return "Nothing uses this category yet, so it can go straight away." }
        var parts: [String] = []
        if entries > 0 { parts.append("\(entries) " + (entries == 1 ? "entry" : "entries")) }
        if bills > 0 { parts.append("\(bills) " + (bills == 1 ? "bill" : "bills")) }
        let verb = n == 1 ? "uses" : "use"
        let them = n == 1 ? "it" : "they"
        return "\(parts.joined(separator: " and ")) \(verb) this category. Where should \(them) go?"
    }

    /// What this category goes in when nothing is picked: the default for its id and group.
    private func defaultJar(_ L: Ledger) -> String {
        let variable = cat.flatMap { id in L.rows.first { $0.id == id }?.variable } ?? true
        return Catalog.defaultJar(cat ?? "", group: group == "wants" ? .wants : .needs, variable: variable) ?? "bill"
    }

    private func shownJar(_ L: Ledger) -> String { jar.isEmpty ? defaultJar(L) : jar }

    /// The choice to store: nil when it's what the category gets by default anyway.
    private func jarToSave(_ L: Ledger) -> String? {
        let j = shownJar(L)
        return j == defaultJar(L) ? nil : j
    }

    private enum PlaceKind { case own, weekly, bill }

    /// Where the picked jar puts the item: its own jar, the weekly jar, or the bills.
    private func placeKind(_ L: Ledger) -> PlaceKind {
        switch shownJar(L) {
        case "wk": return .weekly
        case "bill": return .bill
        default: return .own
        }
    }

    /// "Its own jar": every jar id but the weekly one and the bills is shown as the item's own
    /// jar on Budget; keep the default when it is one, else the one for its group.
    private func ownJar(_ L: Ledger) -> String {
        let d = defaultJar(L)
        if d != "wk" && d != "bill" { return d }
        return group == "wants" ? "fun" : "home"
    }

    private func days(_ L: Ledger) -> Double { Double(max(1, L.periodDays)) }

    /// What's saved: the month's limit (a weekly amount × days in the month ÷ 7, to the unit).
    private func monthly(_ L: Ledger) -> Double {
        weekly ? (limit * days(L) / 7).rounded() : limit
    }

    /// Switches between a monthly and a weekly amount, keeping what it comes to.
    private func per(_ week: Bool, _ L: Ledger) {
        guard week != weekly else { return }
        let v: Double = week ? limit * 7 / days(L) : limit * days(L) / 7
        weekly = week
        set(v.rounded())
        error = ""
    }

    private func stepperNote(_ L: Ledger, id: String, isNew: Bool) -> String {
        if weekly { return "About \(L.money.f(monthly(L))) a month" }
        if isNew { return "What you plan to spend on it each month" }
        let spent: Double = L.jarRows.first { $0.id == id }?.spent ?? 0
        return "Spent \(L.money.f(spent)) so far this month"
    }

    private func groupChip(_ label: String, _ value: String) -> some View {
        Chip(label, on: group == value) { group = value; error = "" }
    }

    private func load(_ L: Ledger) {
        guard !loaded else { return }
        loaded = true
        if let id = cat {
            set(L.household.budgets[id] ?? 0)
            let row = L.rows.first { $0.id == id }
            name = row?.name ?? ""
            group = (row?.group ?? .needs) == .wants ? "wants" : "needs"
            jar = L.household.catJar?[id] ?? ""
        } else {
            set(0)
        }
    }

    private func save(_ L: Ledger) {
        let n = name.trimmingCharacters(in: .whitespaces)
        if !isPocketMoney {
            if n.isEmpty { error = "Give it a name."; return }
            if L.rows.contains(where: { $0.id != cat && $0.name.lowercased() == n.lowercased() }) {
                error = "You already have a category with that name."; return
            }
        }
        if let id = cat {
            if !isPocketMoney, let row = L.rows.first(where: { $0.id == id }), row.name != n || row.group.rawValue != group {
                store.updateCategory(id, name: n, group: group)
            }
            if !isPocketMoney, jarToSave(L) != L.household.catJar?[id] {
                store.setCategoryJar(id, jarToSave(L))
            }
            store.setBudget(id, monthly(L))
            if !moveFrom.isEmpty, let typed = parseAmount(moveText), typed > 0 {
                // Never more than the other category's limit (as the Mac).
                let mv = min(typed, L.household.budgets[moveFrom] ?? 0)
                if mv > 0 { store.moveBudget(from: moveFrom, to: id, amount: mv) }
            }
        } else {
            let amount: Double = monthly(L)
            let id = store.addCategory(name: n, group: group, limit: amount)
            if let j = jarToSave(L) { store.setCategoryJar(id, j) }
            if placeKind(L) == .bill {
                // A bill: on to the bill form (the sheet swaps), filled in, for its day.
                let draft = Bill(id: "", day: 1, name: n, amt: amount, cat: id, sub: false, paid: [:])
                router.form = .bill(draft)
                return
            }
        }
        dismiss()
    }

    private func set(_ v: Double) {
        limit = max(0, v)
        text = Money(currency: "").num(limit).replacingOccurrences(of: ",", with: "")
    }
}

// MARK: Pay

struct PayForm: View {
    var who: Who
    @Environment(HouseholdStore.self) private var store
    @State private var amt = ""
    @State private var day = 1

    var body: some View {
        let L = store.ledger()
        FormSheetFrame(kicker: "Income coming in", title: "\(L?.name(who) ?? "")’s pay", canSave: parseAmount(amt) != nil) {
            store.setIncome(who, amt: parseAmount(amt) ?? 0, day: day)
        } content: {
            FormLabel("Monthly take-home pay (\(L?.money.currency ?? ""))")
            CreamField(placeholder: "0", text: $amt, keyboard: .decimalPad)
            DayStepper(label: "Payday (day of the month)", day: $day).padding(.top, 16)
            formNote("Pay feeds “Left to assign” on the Budget tab. Log the actual salary as income when it lands.").padding(.top, 6)
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            if let inc = store.household?.incomes.first(where: { $0.who == who }) {
                amt = inc.amt > 0 ? formNum(inc.amt) : ""; day = inc.day
            }
        }
    }
}

// MARK: Account

@MainActor
struct AccountForm: View {
    var editing: Account?
    /// The type a new account starts as.
    var preset: AccountType? = nil
    /// Fix28Card: a new card's last four digits, filled in (Just in's "New card").
    var digits: String? = nil
    @Environment(HouseholdStore.self) private var store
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

    var body: some View {
        let L = store.ledger()
        let cur = L?.money.currency ?? ""
        FormSheetFrame(kicker: editing == nil ? "New account" : "Edit account", title: name.isEmpty ? "Account" : name,
                       canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && parseAmount(balance.isEmpty ? "0" : balance) != nil,
                       onSave: save, onDelete: editing.map { a in { store.deleteAccount(a.id) } },
                       deleteMessage: "Entries that used this account stay, but won’t count towards any balance.") {
            FormLabel("Name")
            CreamField(placeholder: "e.g. Joint current account", text: $name)
            FormLabel("Type").padding(.top, 16)
            FlowLayout(spacing: 6) {
                ForEach(AccountType.allCases) { t in CreamChip(label: t.label, on: type == t) { type = t } }
            }
            FormLabel("Whose").padding(.top, 16)
            HStack(spacing: 6) {
                ForEach([Who.joint, .a, .b]) { w in CreamChip(label: L?.name(w) ?? w.rawValue, on: who == w) { who = w } }
            }
            FormLabel(type == .card ? "Amount owed now (\(cur))" : "Current balance (\(cur))").padding(.top, 16)
            CreamField(placeholder: "0", text: $balance, keyboard: .decimalPad)
            if type == .card { cardFields }
            if type == .invest {
                FormLabel("Amount you put in (optional)").padding(.top, 16)
                CreamField(placeholder: "Optional", text: $cost, keyboard: .decimalPad)
                formNote("Net worth shows the gain: what it’s worth now minus what you put in.")
            }
            if type == .save || type == .invest {
                FormLabel("Interest a year (%)").padding(.top, 16)
                CreamField(placeholder: "Optional", text: $apy, keyboard: .decimalPad)
            }
            FormLabel("Bank").padding(.top, 16)
            CreamField(placeholder: "Optional", text: $bank)
            FormLabel("Last 4 digits").padding(.top, 16)
            CreamField(placeholder: "Optional", text: $last4, keyboard: .numberPad)
        }
        .presentationDetents([.large])
        .onAppear(perform: load)
    }

    @ViewBuilder
    private var cardFields: some View {
        FormLabel("Credit limit").padding(.top, 16)
        CreamField(placeholder: "Optional", text: $limit, keyboard: .decimalPad)
        FormLabel("Interest rate (APR %)").padding(.top, 16)
        CreamField(placeholder: "36 if left empty", text: $cardApr, keyboard: .decimalPad)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                FormLabel("Statement day")
                CreamField(placeholder: "Day 1–31", text: $statementDay, keyboard: .numberPad)
            }
            VStack(alignment: .leading, spacing: 0) {
                FormLabel("Due day")
                CreamField(placeholder: "Day 1–31", text: $dueDay, keyboard: .numberPad)
            }
        }
        .padding(.top, 16)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                FormLabel("Minimum %")
                CreamField(placeholder: "5", text: $minPct, keyboard: .decimalPad)
            }
            VStack(alignment: .leading, spacing: 0) {
                FormLabel("Minimum at least")
                CreamField(placeholder: "100", text: $minFloor, keyboard: .decimalPad)
            }
        }
        .padding(.top, 16)
        formNote("The minimum payment is that % of what’s owed, but never less than the amount on the right.")
    }

    private func load() {
        if editing == nil, let preset { type = preset }
        if editing == nil, let digits { last4 = digits }
        guard let a = editing, let L = store.ledger() else { return }
        name = a.name; type = a.type; who = a.who; bank = a.bank ?? ""; last4 = a.last4 ?? ""
        let b = L.balance(a)
        balance = formNum(a.type == .card ? -b : b)
        limit = a.limit.map(formNum) ?? ""; apy = a.apy.map(formNum) ?? ""; cardApr = a.apr.map(formNum) ?? ""; cost = a.cost.map(formNum) ?? ""
        statementDay = a.statementDay.map { String($0) } ?? ""; dueDay = a.dueDay.map { String($0) } ?? ""
        minPct = a.minPct.map(formNum) ?? ""; minFloor = a.minFloor.map(formNum) ?? ""
    }

    /// A day of the month typed in, or nil.
    private func day(_ s: String) -> Int? {
        guard let n = Int(s.trimmingCharacters(in: .whitespaces)), n > 0 else { return nil }
        return Swift.min(31, n)
    }

    private func save() {
        var entered = parseAmount(balance) ?? 0
        if type == .card { entered = -abs(entered) }
        // Keep the entries' effect and set the opening so today's balance is what was typed.
        var opening = entered
        if let a = editing, let L = store.ledger() { opening = a.opening + (entered - L.balance(a)) }
        store.save(Account(id: editing?.id ?? "", name: name.trimmingCharacters(in: .whitespaces), type: type, who: who,
                           bank: bank.isEmpty ? nil : bank, last4: last4.isEmpty ? nil : String(last4.suffix(4)),
                           opening: opening, limit: type == .card ? parseAmount(limit) : nil,
                           apy: (type == .save || type == .invest) ? parseAmount(apy) : nil,
                           apr: type == .card ? parseAmount(cardApr) : nil,
                           cost: type == .invest ? parseAmount(cost).flatMap { $0 > 0 ? $0 : nil } : nil,
                           createdAt: editing?.createdAt,
                           statementDay: type == .card ? day(statementDay) : nil,
                           dueDay: type == .card ? day(dueDay) : nil,
                           minPct: type == .card ? parseAmount(minPct).flatMap { $0 >= 0 ? $0 : nil } : nil,
                           minFloor: type == .card ? parseAmount(minFloor).flatMap { $0 >= 0 ? $0 : nil } : nil))
    }
}

// MARK: Bill

@MainActor
struct BillForm: View {
    var editing: Bill?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @State private var name = ""
    @State private var amt = ""
    @State private var day = 1
    @State private var cat = ""
    @State private var sub = false

    /// A new bill: nothing to edit, or a draft with no id yet (a new category marked "A bill"
    /// hands one in with its name, category and amount).
    private var isNew: Bool { (editing?.id ?? "").isEmpty }

    /// Delete, for a bill that's saved.
    private var deleteAction: (() -> Void)? {
        guard !isNew, let b = editing else { return nil }
        let id: String = b.id
        return { store.deleteBill(id) }
    }

    var body: some View {
        let L = store.ledger()
        FormSheetFrame(kicker: isNew ? "New bill" : "Edit bill", title: name.isEmpty ? "Bill" : name,
                       canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && (parseAmount(amt) ?? 0) > 0,
                       onSave: save, onDelete: deleteAction,
                       deleteMessage: "Payments already logged stay in Activity.") {
            FormLabel("Name")
            CreamField(placeholder: "e.g. Rent", text: $name)
            FormLabel("Amount each month (\(L?.money.currency ?? ""))").padding(.top, 16)
            CreamField(placeholder: "0", text: $amt, keyboard: .decimalPad)
            DayStepper(label: "Day of the month it’s due", day: $day).padding(.top, 12)
            FormLabel("Category").padding(.top, 12)
            FlowLayout(spacing: 6) {
                ForEach(L?.rows ?? []) { r in CreamChip(label: r.name, on: cat == r.id) { cat = r.id } }
            }
            SwitchRow(title: "Subscription", sub: "Shows in the subscriptions list with its renewal date", isOn: $sub, first: true)
                .padding(.top, 12)
            if let id = editing?.debtId, let loan = store.debts.first(where: { $0.id == id }) {
                formNote("Shows the installment of \(loan.name). Paying it here pays the loan; change the amount or day from the loan, on Debt.")
                    .padding(.top, 10)
                Button {
                    router.form = nil
                    router.open(.loan(id))
                } label: {
                    Text("Open the loan").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
            }
        }
        .presentationDetents([.large])
        .onAppear {
            if let b = editing {
                name = b.name; amt = b.amt > 0 ? formNum(b.amt) : ""; day = b.day; cat = b.cat; sub = b.sub
            } else if cat.isEmpty {
                // Utilities, or the first category left if it was deleted.
                cat = L?.catOr("utilities") ?? "utilities"
            }
        }
    }

    private func save() {
        // Start from the bill being edited, so a subscription keeps its cycle, pause, stop,
        // next price and icon.
        var b = editing ?? Bill(id: "", day: day, name: "", amt: 0, cat: cat, sub: sub, paid: [:])
        b.day = day
        b.name = name.trimmingCharacters(in: .whitespaces)
        b.amt = parseAmount(amt) ?? 0
        b.cat = cat
        b.sub = sub
        store.save(b)
    }
}

// MARK: Pot (bottom sheet)

@MainActor
struct PotSheet: View {
    var editing: Goal?
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var target = ""
    @State private var monthly = ""
    @State private var acct = ""
    @State private var roundUps = false
    /// Needed by a month ("yyyy-MM"; Plan ahead shows the goal on it).
    @State private var hasDue = false
    @State private var due = ""
    @State private var error = ""
    @State private var deleting = false
    @State private var loaded = false

    var body: some View {
        if let L = store.ledger() {
            FitSheet {
                if deleting, let g = editing {
                    deleteStep(L, g)
                } else {
                    form(L)
                }
            }
            .onAppear { load(L) }
        }
    }

    private func form(_ L: Ledger) -> some View {
        let savings = L.accounts.filter { $0.type == .save }
        return VStack(alignment: .leading, spacing: 0) {
            sheetTitle(nil, editing == nil ? "New savings pot" : "Edit pot")
            sheetLabel("Name")
            SheetField(placeholder: "e.g. New car", text: $name)
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    sheetLabel("Target (\(L.money.currency))")
                    SheetField(placeholder: "0", text: $target, keyboard: .decimalPad)
                }
                VStack(alignment: .leading, spacing: 0) {
                    sheetLabel("Auto-save each payday").lineLimit(1).minimumScaleFactor(0.8)
                    SheetField(placeholder: "0", text: $monthly, keyboard: .decimalPad)
                }
            }
            sheetLabel("Kept in")
            if savings.isEmpty {
                Text("No savings account yet. Add one under More → Accounts so the pot has a home.")
                    .font(.geist(13.5)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            } else {
                FlowLayout(spacing: 6) {
                    ForEach(savings) { a in CreamChip(label: a.name, on: acct == a.id) { acct = a.id; error = "" } }
                }
            }
            SwitchRow(title: "Needed by", sub: hasDue ? nil : "A month to reach it by, shown in Plan ahead",
                      isOn: neededBinding(L), first: true)
                .padding(.top, 10)
            if hasDue { dueStepper(L) }
            SwitchRow(title: "Round-ups go to this pot", sub: nil, isOn: $roundUps)
            sheetError(error).padding(.top, 10)
            GlowButton("Save", kind: .primary, full: true) { save(L) }.padding(.top, 6)
            if editing != nil {
                Button { deleting = true; error = "" } label: {
                    Text("Delete pot").font(.geist(14, .medium)).foregroundStyle(Tok.hot)
                        .frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.top, 8)
            }
        }
    }

    private func neededBinding(_ L: Ledger) -> Binding<Bool> {
        Binding(get: { hasDue }, set: { (on: Bool) in
            hasDue = on
            if on && due.isEmpty { due = DateKit.addMonths(L.calendarYm, 6) }
        })
    }

    /// The month it's needed by, a month at a time (never before this month).
    private func dueStepper(_ L: Ledger) -> some View {
        let month: String = DateKit.monthLabel(due)
        return HStack(spacing: 10) {
            RoundButton(icon: "minus", label: "A month earlier", size: 40) { due = DateKit.addMonths(due, -1) }
                .disabled(due <= L.calendarYm)
                .opacity(due <= L.calendarYm ? 0.42 : 1)
            Text(month).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Needed by \(month)")
            RoundButton(icon: "plus", label: "A month later", size: 40) { due = DateKit.addMonths(due, 1) }
        }
        .padding(.top, 2).padding(.bottom, 8)
    }

    private func deleteStep(_ L: Ledger, _ g: Goal) -> some View {
        let saved = L.saved(g)
        return VStack(alignment: .leading, spacing: 0) {
            sheetTitle("Delete pot", "Delete \(g.name)?")
            Text(saved > 0
                 ? "\(L.money.f(saved)) is set aside in this pot. The money stays in \(L.accountName(g.acct)); it just stops being earmarked."
                 : "Nothing is saved in this pot yet, so it can go straight away.")
                .font(.geist(14.5)).foregroundStyle(Tok.text).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                GlowButton("Keep it", full: true) { deleting = false }
                GlowButton("Delete", kind: .danger, full: true) {
                    store.deleteGoal(g.id)
                    if L.household.roundUpPot == g.id { store.setRoundUpPot(nil) }
                    dismiss()
                }
            }
            .padding(.top, 20)
        }
    }

    private func load(_ L: Ledger) {
        guard !loaded else { return }
        loaded = true
        if let g = editing {
            name = g.name; target = formNum(g.target); monthly = g.monthly > 0 ? formNum(g.monthly) : ""; acct = g.acct
            roundUps = L.household.roundUpPot == g.id
            if let ym = GoalArt.neededBy(g.due) { hasDue = true; due = ym }
        } else {
            acct = L.accounts.first { $0.type == .save }?.id ?? ""
        }
    }

    private func save(_ L: Ledger) {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { error = "Give it a name"; return }
        guard let t = parseAmount(target), t > 0 else { error = "Add a target amount"; return }
        guard !acct.isEmpty else { error = "Add a savings account first"; return }
        let m = max(0, parseAmount(monthly) ?? 0)
        // Auto-save is on for a new pot with a payday amount; 0 turns it off.
        let auto: Bool = m > 0 ? (editing.map { ($0.auto ?? false) || $0.monthly == 0 } ?? true) : false
        // New pots start at 0; an edited pot keeps what's in it.
        let g = Goal(id: editing?.id ?? "", name: n, target: t, startSaved: editing?.startSaved ?? 0, monthly: m,
                     acct: acct, due: hasDue && !due.isEmpty ? due : nil, auto: auto, createdAt: editing?.createdAt,
                     pic: editing?.pic)
        let id = store.save(g)
        if roundUps {
            if L.household.roundUpPot != id { store.setRoundUpPot(id) }
        } else if L.household.roundUpPot == id {
            store.setRoundUpPot(nil)
        }
        dismiss()
    }
}

// MARK: Planned buy (Plan7*)

/// The planned-buy sheet as a bottom sheet (folded, upright and ordinary iPhones; the open Duo
/// shows the same `PlanBuySheet` down the right side of Plan ahead). ".sheet8": 18 at the
/// sides, 24 under, the content 25 under the top (the board's 10, the grab and its 10). As tall
/// as what's in it (as `FitSheet`), and it can be dragged up to the full height.
@MainActor
struct PlannedForm: View {
    var editing: Planned?
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 640
    @State private var detent: PresentationDetent = .height(640)

    var body: some View {
        ScrollView {
            PlanBuySheet(editing: editing) { dismiss() }
                .padding(.horizontal, 18).padding(.top, 25).padding(.bottom, 24)
                .background(GeometryReader { g in Color.clear.preference(key: SheetHeightKey.self, value: g.size.height) })
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .onPreferenceChange(SheetHeightKey.self) { h in
            guard h > 0, h != height else { return }
            let fitted = detent != .large
            height = h
            if fitted { detent = .height(h) }
        }
        .keyboardDoneBar()
        .presentationDetents([.height(height), .large], selection: $detent)
        .presentationContentInteraction(.scrolls)
        .glassSheetBackground()
        .presentationDragIndicator(.visible)
    }
}

// MARK: Trip or event

@MainActor
struct TripForm: View {
    var editing: Trip?
    @Environment(HouseholdStore.self) private var store
    @State private var name = ""
    @State private var when = ""
    @State private var budget = ""
    @State private var spent = ""

    var body: some View {
        let L = store.ledger()
        FormSheetFrame(kicker: editing == nil ? "Trip or event" : "Edit trip or event", title: name.isEmpty ? "Trip" : name,
                       canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && (parseAmount(budget) ?? 0) > 0,
                       onSave: save, onDelete: editing.map { t in { store.deleteTrip(t.id) } },
                       deleteMessage: "It comes off the plan.") {
            FormLabel("Name")
            CreamField(placeholder: "e.g. Eid break getaway", text: $name)
            FormLabel("When").padding(.top, 16)
            CreamField(placeholder: "e.g. Mar 2027", text: $when)
            FormLabel("Total budget (\(L?.money.currency ?? ""))").padding(.top, 16)
            CreamField(placeholder: "0", text: $budget, keyboard: .decimalPad)
            FormLabel("Spent so far").padding(.top, 16)
            CreamField(placeholder: "0", text: $spent, keyboard: .decimalPad)
        }
        .presentationDetents([.large])
        .onAppear {
            guard let t = editing else { return }
            name = t.name; when = t.when; budget = formNum(t.budget); spent = t.spent > 0 ? formNum(t.spent) : ""
        }
    }

    private func save() {
        store.save(Trip(id: editing?.id ?? "", name: name.trimmingCharacters(in: .whitespaces), when: when.trimmingCharacters(in: .whitespaces),
                        budget: parseAmount(budget) ?? 0, spent: parseAmount(spent) ?? 0, createdAt: editing?.createdAt))
    }
}

// MARK: Asset (Net worth)

/// A home, car, gold …: name, kind and what it's worth today (the Mac's asset panel).
@MainActor
struct AssetForm: View {
    var editing: Asset?
    @Environment(HouseholdStore.self) private var store
    @State private var name = ""
    @State private var kind = "property"
    @State private var value = ""

    var body: some View {
        let cur = store.household?.currency ?? ""
        FormSheetFrame(kicker: editing == nil ? "New asset" : "Edit asset", title: name.isEmpty ? "Asset" : name,
                       canSave: !name.trimmingCharacters(in: .whitespaces).isEmpty && parseAmount(value) != nil,
                       onSave: save, onDelete: editing.map { a in { store.deleteAsset(a.id) } },
                       deleteMessage: "It comes off your net worth.") {
            FormLabel("Name")
            CreamField(placeholder: "e.g. Our flat", text: $name)
            FormLabel("Kind").padding(.top, 16)
            FlowLayout(spacing: 6) {
                ForEach(Asset.kinds, id: \.id) { k in CreamChip(label: k.label, on: kind == k.id) { kind = k.id } }
            }
            FormLabel("What it’s worth today (\(cur))").padding(.top, 16)
            CreamField(placeholder: "0", text: $value, keyboard: .decimalPad)
            formNote("Valued by hand; entries never move it. Update it now and then.")
        }
        .presentationDetents([.large])
        .onAppear {
            guard let a = editing else { return }
            name = a.name; kind = a.kind; value = formNum(a.value)
        }
    }

    private func save() {
        store.save(Asset(id: editing?.id ?? "", name: name.trimmingCharacters(in: .whitespaces), kind: kind,
                         value: parseAmount(value) ?? 0, createdAt: editing?.createdAt))
    }
}

// MARK: Spending on a trip (Plan ahead → Log spend)

/// Logs spending on a trip or event: a Travel expense today, added to what the trip has spent.
@MainActor
struct TripSpendSheet: View {
    var trip: Trip
    @Environment(HouseholdStore.self) private var store
    @State private var amt = ""
    @State private var acct = ""

    var body: some View {
        let L = store.ledger()
        let accounts = (L?.accounts ?? []).filter { $0.type != .invest }
        FormSheetFrame(kicker: "Log spend", title: trip.name, saveTitle: "Log spend",
                       canSave: (parseAmount(amt) ?? 0) > 0, onSave: save) {
            FormLabel("Amount (\(L?.money.currency ?? ""))")
            CreamField(placeholder: "0", text: $amt, keyboard: .decimalPad)
            FlowLayout(spacing: 6) {
                ForEach([100.0, 250, 500, 1000], id: \.self) { v in
                    CreamChip(label: "+" + Money(currency: "").num(v), on: false) {
                        amt = formNum((parseAmount(amt) ?? 0) + v)
                    }
                    .accessibilityLabel("Add \(Money(currency: "").num(v))")
                }
            }
            .padding(.top, 10)
            if !accounts.isEmpty {
                FormLabel("Paid from").padding(.top, 16)
                FlowLayout(spacing: 6) {
                    ForEach(accounts) { a in CreamChip(label: a.name, on: acct == a.id) { acct = a.id } }
                }
            }
            if let L {
                formNote("\(L.money.f(trip.spent)) of \(L.money.f(trip.budget)) spent so far. It’s logged as a \(L.categoryName(L.catOr("travel"))) expense today.")
                    .padding(.top, 8)
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { if acct.isEmpty { acct = L?.mainAccountId ?? "" } }
    }

    private func save() {
        store.spendOnTrip(trip, amount: parseAmount(amt) ?? 0, account: acct)
    }
}
