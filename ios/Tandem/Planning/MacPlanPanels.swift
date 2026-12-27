import SwiftUI

// The Plan screens' side panels (Round 29: set-up opens in Tandem's own side panel, never a sheet;
// Esc closes it, ⌘↩ saves):
// - Want to buy › Add ("Something new", from the iPhone's Fix28WantAdd): the price, the name with
//   its picture, the pictures, then one question: ❄️ Wait first (2 days, 1 week or payday), 🫙 Save up
//   (− "300 a month · Ready in Mar" +) or 🛍️ Buy now (Log spending, filled in). The button says what
//   happens: Put it on ice, Start saving or Log it now.
// - Want to buy › Edit (the iPhone's edit card): the picture, the name, the price (− 10 +, or type
//   it), how long it waits (waiting) or the months to go, need or want and the note (saving up), and
//   its jar. Remove is here too.
// - Studio cheques › a cheque (the iPhone's cheque sheet): its name, amount, the date it's due and
//   whether it's the handover. Delete takes it off the tower (what was put away for it goes too).

/// Which of the Plan screens' panels is open (`MacPanel.plan`).
enum MacPlanForm: Equatable {
    /// Want to buy › Add.
    case wantAdd
    /// Want to buy › Edit a thing (its id).
    case wantEdit(String)
    /// Studio cheques › a cheque (nil: a new one).
    case cheque(String?)

    var id: String {
        switch self {
        case .wantAdd: return "want-add"
        case .wantEdit(let i): return "want-\(i)"
        case .cheque(let i): return "cheque-\(i ?? "new")"
        }
    }
}

@MainActor
struct MacPlanFormPanel: View {
    var form: MacPlanForm

    var body: some View {
        switch form {
        case .wantAdd: MacWantAddPanel()
        case .wantEdit(let id): MacWantEditPanel(id: id).id(id)
        case .cheque(let id): MacStudioChequePanel(id: id).id(id ?? "new")
        }
    }
}

// MARK: Want to buy › Add

/// Add's one question.
private enum MacWantWay: CaseIterable {
    case wait, save, buy

    var icon: String {
        switch self {
        case .wait: return "❄️"
        case .save: return "🫙"
        case .buy: return "🛍️"
        }
    }

    var title: String {
        switch self {
        case .wait: return "Wait first"
        case .save: return "Save up"
        case .buy: return "Buy now"
        }
    }

    var action: String {
        switch self {
        case .wait: return "Put it on ice"
        case .save: return "Start saving"
        case .buy: return "Log it now"
        }
    }
}

@MainActor
private struct MacWantAddPanel: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var amount = ""
    @State private var name = ""
    @State private var icon = WantList.defaultIcon
    @State private var way: MacWantWay = .wait
    @State private var length: WaitLength = .twoDays
    @State private var months = 3
    @State private var err = ""
    @FocusState private var priceFocused: Bool

    private var value: Double { max(0, MacMoney.parse(amount) ?? 0) }

    var body: some View {
        let L = store.ledger()
        PanelFrame(title: "Something new", cap: "Want to buy", content: {
            if let L {
                MacWantPriceField(text: $amount, currency: L.money.currency, focus: $priceFocused)
                MacWantNameField(name: $name, icon: $icon)
                pictures
                ways
                detail(L)
            }
        }, footer: {
            MacPanelFooter(error: err, saveTitle: way.action, canSave: value >= 0.005, onSave: {
                if let L { save(L) }
            })
            .help(L.map { hint($0) } ?? "")
        })
        .onAppear { priceFocused = true }
    }

    /// The five pictures and More, the picked one ringed.
    private var pictures: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return HStack(spacing: 8) {
            ForEach(0..<WantList.pictures.count, id: \.self) { (k: Int) in
                let pic: String = WantList.pictures[k].icon
                let on: Bool = icon == pic
                Button { pickPicture(pic) } label: {
                    Text(pic).font(.system(size: 26))
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(shape.fill(MacPlanInk.wash))
                        .overlay(shape.strokeBorder(on ? MacPlanInk.ring : MacPlanInk.line, lineWidth: on ? 2.5 : 1))
                        .contentShape(shape)
                }
                .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
                .accessibilityLabel(WantList.pictures[k].name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Menu {
                ForEach(WantList.morePictures, id: \.self) { (e: String) in
                    Button(e) { pickPicture(e) }
                }
            } label: {
                let more: Bool = !WantList.pictures.contains { $0.icon == icon } && icon != WantList.defaultIcon
                Text(more ? icon : "⋯").font(.system(size: more ? 26 : 22, weight: .semibold))
                    .foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(shape.fill(MacPlanInk.wash))
                    .overlay(shape.strokeBorder(more ? MacPlanInk.ring : MacPlanInk.line, lineWidth: more ? 2.5 : 1))
                    .contentShape(shape)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("More pictures")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Picture")
    }

    private func pickPicture(_ e: String) {
        MacMotion.run(reduce, Motion.quick) { icon = e }
    }

    /// Wait first, Save up, Buy now; the picked one lit.
    private var ways: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(spacing: 8) {
            ForEach(MacWantWay.allCases, id: \.self) { (w: MacWantWay) in
                let on: Bool = way == w
                Button {
                    MacMotion.run(reduce, Motion.quick) { way = w }
                } label: {
                    VStack(spacing: 8) {
                        Text(w.icon).font(.system(size: 24)).accessibilityHidden(true)
                        Text(w.title).font(.geist(14, .semibold))
                            .foregroundStyle(on ? MacPlanInk.pickInk : Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 84)
                    .background {
                        if on {
                            shape.fill(MacPlanInk.picked)
                        } else {
                            shape.fill(MacPlanInk.wash).overlay(shape.strokeBorder(MacPlanInk.line, lineWidth: 1))
                        }
                    }
                    .contentShape(shape)
                }
                .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
                .accessibilityLabel(w.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("How")
    }

    /// How long it waits, the months to save over, or what Buy now does.
    @ViewBuilder
    private func detail(_ L: Ledger) -> some View {
        Group {
            switch way {
            case .wait:
                HStack(spacing: 8) {
                    ForEach(WaitLength.allCases) { (l: WaitLength) in
                        Chip(l.label, on: length == l, compact: true) {
                            MacMotion.run(reduce, Motion.quick) { length = l }
                        }
                        .accessibilityLabel(l == .payday ? "Until payday" : l.label)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("How long to wait")
            case .save:
                MacWantMonthsRow(amount: value, months: $months, nowYm: L.calendarYm, money: L.money)
            case .buy:
                Text("Opens Log spending, filled in").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .macPlanCard(vertical: 12, horizontal: 14)
    }

    private func hint(_ L: Ledger) -> String {
        switch way {
        case .wait:
            let due: String = WaitList.due(from: L.todayIso, length: length, payday: StudioPlan.payday(L.household))
            return "Puts it on ice until \(length == .payday ? "payday" : WaitList.dayWord(due, today: L.todayIso))"
        case .save:
            return "Starts saving up for it, a coin a month"
        case .buy:
            return "Opens Log spending with it filled in"
        }
    }

    private func save(_ L: Ledger) {
        let price: Double = value
        guard price >= 0.005 else {
            err = "Type the price first."
            priceFocused = true
            return
        }
        let trimmed: String = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title: String = trimmed.isEmpty ? "Something" : trimmed
        let cat: String = L.catOr(WantList.category(for: icon))
        switch way {
        case .wait:
            MacWantMoves.addWaiting(name: title, icon: icon, price: price, cat: cat, length: length, L, store)
            router.close()
        case .save:
            MacWantMoves.addSaving(name: title, icon: icon, price: price, cat: cat, months: months, L, store)
            router.close()
        case .buy:
            let w = WantBuy(id: WantList.newId("b"), source: .fresh, name: title, icon: icon, amt: price, cat: cat, saved: 0)
            // Log spending takes the panel's place.
            MacWantMoves.buy(w, L, store, router)
        }
    }
}

/// The price, big, with its currency (Add's LCD, as a field you type in).
private struct MacWantPriceField: View {
    @Binding var text: String
    var currency: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(currency).font(.geist(14, .medium)).foregroundStyle(Tok.sub)
            TextField("", text: $text, prompt: Text("0").foregroundStyle(Tok.placeholder))
                .textFieldStyle(.plain)
                .font(.geistMono(40))
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Tok.text)
                .focused(focus)
                .accessibilityLabel("Price in \(currency)")
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 80)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Tok.field))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Tok.fieldBorder, lineWidth: 1))
    }
}

/// The picture (pick another) and the name.
private struct MacWantNameField: View {
    @Binding var name: String
    @Binding var icon: String

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(WantList.pictures.map { $0.icon } + WantList.morePictures, id: \.self) { (e: String) in
                    Button(e) { icon = e }
                }
            } label: {
                Text(icon).font(.system(size: 20)).frame(width: 36, height: 40).contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Picture, \(icon)")
            .accessibilityHint("Picks another picture")
            TextField("", text: $name, prompt: Text("What do you want?").foregroundStyle(Tok.placeholder))
                .textFieldStyle(.plain)
                .font(.geist(16, .medium))
                .foregroundStyle(Tok.text)
                .accessibilityLabel("Name")
        }
        .padding(.leading, 10).padding(.trailing, 14)
        .frame(minHeight: 50)
        .background(Capsule().fill(Tok.field))
        .overlay(Capsule().strokeBorder(Tok.fieldBorder, lineWidth: 1))
    }
}

// MARK: Want to buy › Edit

@MainActor
private struct MacWantEditPanel: View {
    var id: String
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = ""
    @State private var priceText = ""
    @State private var icon = WantList.defaultIcon
    @State private var length: WaitLength = .twoDays
    @State private var months = 2
    @State private var cat = "shopping"
    @State private var kind: String?
    @State private var note = ""
    @State private var loaded = false
    @State private var err = ""

    private var price: Double { max(0, MacMoney.parse(priceText) ?? 0) }

    var body: some View {
        let L = store.ledger()
        let thing: MacWantThing? = L.flatMap { MacWantLists($0).find(id) }
        PanelFrame(title: thing?.name ?? "Gone", cap: "Want to buy · Edit", content: {
            if let L, let x = thing {
                form(L, x)
            } else {
                M2Note("It's no longer on the list (bought, let go or removed, maybe on the other phone).")
            }
        }, footer: {
            if let L, let x = thing {
                MacPanelFooter(error: err, deleteTitle: "Remove", onDelete: { remove(x) }, onSave: { save(L, x) })
            }
        })
        .onAppear {
            if let L, let x = thing { load(L, x) }
        }
    }

    @ViewBuilder
    private func form(_ L: Ledger, _ x: MacWantThing) -> some View {
        let m = L.money
        Menu {
            ForEach(WantList.pictures.map { $0.icon } + WantList.morePictures, id: \.self) { (e: String) in
                Button(e) { icon = e }
            }
        } label: {
            Text(icon).font(.system(size: 60)).frame(maxWidth: .infinity, minHeight: 76).contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help("Pick another picture")
        .accessibilityLabel("Picture, \(icon)")
        .accessibilityHint("Picks another picture")
        M2Field(label: "Name", placeholder: "What is it?", text: $name)
        FieldLabel("Price (\(m.currency))").padding(.top, 2)
        HStack(spacing: 10) {
            RoundButton(icon: "minus", label: "\(m.f(10)) less", size: 40) { step(-10) }
            GlassField(placeholder: "0", text: $priceText)
                .multilineTextAlignment(.center)
            RoundButton(icon: "plus", label: "\(m.f(10)) more", size: 40) { step(10) }
        }
        if x.state == .waiting {
            FieldLabel("Wait for").padding(.top, 4)
            HStack(spacing: 8) {
                ForEach(WaitLength.allCases) { (l: WaitLength) in
                    Chip(l.label, on: length == l, compact: true) { length = l }
                        .accessibilityLabel(l == .payday ? "Until payday" : l.label)
                }
            }
        } else if x.state == .saving {
            FieldLabel("Ready in").padding(.top, 4)
            MacWantMonthsRow(amount: max(0, price - max(0, x.plan?.saved ?? 0)), months: $months, nowYm: L.calendarYm, money: m)
            FieldLabel("Need or want").padding(.top, 4)
            HStack(spacing: 8) {
                Chip("Need", on: kind == "need", compact: true) { kind = "need" }
                Chip("Want", on: kind != "need", compact: true) { kind = "want" }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Need or want")
            M2Field(label: "Note · optional", placeholder: "Colour, size, where to buy", text: $note)
        }
        FieldLabel("Jar").padding(.top, 4)
        jarChoices(L)
    }

    /// Shopping and your pocket money as chips, the jar it's in when that's another, and every other jar.
    private func jarChoices(_ L: Ledger) -> some View {
        let shopping: String = L.catOr("shopping")
        let pocket: String = store.me == .b ? "allowB" : "allowA"
        var quick: [String] = [shopping]
        if L.rows.contains(where: { $0.id == pocket }) { quick.append(pocket) }
        if !quick.contains(cat) { quick.append(cat) }
        return FlowRow(spacing: 8) {
            ForEach(quick, id: \.self) { (c: String) in
                Chip("\(Catalog.emoji(c)) \(c == pocket ? "Pocket" : L.categoryName(c))", on: cat == c, compact: true) { cat = c }
                    .accessibilityLabel(L.categoryName(c))
            }
            Menu {
                ForEach(L.rows) { (r: BudgetRow) in
                    Button("\(Catalog.emoji(r.id)) \(r.name)") { cat = r.id }
                }
            } label: {
                Text("More").font(.geist(13, .medium)).foregroundStyle(Tok.text)
                    .padding(.horizontal, 14).frame(minHeight: 38)
                    .background(Capsule().fill(MacPlanInk.wash).overlay(Capsule().strokeBorder(MacPlanInk.line, lineWidth: 1)))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Another jar")
        }
    }

    private func step(_ d: Double) {
        priceText = fmt(max(10, price + d))
    }

    private func load(_ L: Ledger, _ x: MacWantThing) {
        guard !loaded else { return }
        loaded = true
        name = x.name
        priceText = x.price >= 0.005 ? fmt(x.price) : ""
        icon = x.icon
        cat = x.cat
        if let w = x.wait { length = w.length }
        if let p = x.plan {
            months = WantList.monthsToGo(p, nowYm: L.calendarYm)
            kind = p.kind == "need" || p.kind == "want" ? p.kind : nil
            note = p.note ?? ""
        }
    }

    private func save(_ L: Ledger, _ x: MacWantThing) {
        guard price >= 0.005 else {
            err = "Set a price first."
            return
        }
        switch x.state {
        case .waiting:
            if let w = x.wait {
                MacWantMoves.edit(waiting: w, name: name, icon: icon, price: price, length: length, cat: cat, L, store)
            }
        case .saving:
            if let p = x.plan {
                MacWantMoves.edit(saving: p, name: name, icon: icon, price: price, months: months, kind: kind, note: note,
                                  cat: cat, L, store)
            }
        case .bought:
            break
        }
        router.close()
    }

    private func remove(_ x: MacWantThing) {
        if let w = x.wait {
            MacWantMoves.remove(waiting: w, store)
        } else if let p = x.plan {
            MacWantMoves.remove(saving: p, store)
        }
        router.close()
    }
}

// MARK: Studio cheques › a cheque

@MainActor
private struct MacStudioChequePanel: View {
    var id: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var name = "Studio"
    @State private var amt = ""
    @State private var date = Date()
    @State private var keys = false
    @State private var loaded = false
    @State private var err = ""
    @State private var confirmDelete = false

    private var cheque: StudioCheque? {
        guard let id else { return nil }
        return store.household?.studio?[id]
    }

    var body: some View {
        let cur: String = store.household?.currency ?? ""
        PanelFrame(title: id == nil ? "New cheque" : (name.isEmpty ? "Cheque" : name), cap: "Studio cheques", content: {
            M2Field(label: "Name", placeholder: "e.g. Studio", text: $name)
            M2Field(label: "Amount (\(cur))", placeholder: "0", text: $amt)
            HStack {
                Text("Due on").font(.geist(14)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                DatePicker("Due on", selection: $date, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.field)
            }
            .frame(minHeight: 44)
            SwitchRow(title: "Handover cheque", sub: "The last one, when you get the keys", isOn: $keys, first: true)
            if let c = cheque, c.saved >= 0.5 {
                M2Note("\(Money(currency: cur).f(c.saved)) put away for it so far. Deleting it takes that off the tower too.")
            }
        }, footer: {
            MacPanelFooter(error: err, canSave: (MacMoney.parse(amt) ?? 0) > 0,
                           onDelete: id == nil ? nil : { confirmDelete = true }, onSave: { save() })
        })
        .onAppear(perform: load)
        .confirmationDialog("Delete this cheque?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete() }
            Button("Keep it", role: .cancel) {}
        } message: {
            Text("It comes off the tower, with what was put away for it.")
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let c = cheque else { return }
        name = c.name
        amt = fmt(c.amt)
        date = DateKit.date(c.due)
        keys = c.keys ?? false
    }

    /// Field by field (`studio.<id>.…`), so what was put away (`put`) is never written over.
    private func save() {
        guard let value = MacMoney.parse(amt), value > 0 else {
            err = "Add the amount first."
            return
        }
        let cid: String = id ?? MacStudioChequePanel.newId()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let fields: [AnyHashable: Any] = [
            "studio.\(cid).id": cid,
            "studio.\(cid).name": trimmed.isEmpty ? "Studio" : trimmed,
            "studio.\(cid).amt": value,
            "studio.\(cid).due": DateKit.iso(date),
            "studio.\(cid).keys": keys,
        ]
        store.updateHousehold(fields)
        MacPlanPick.cheque = cid
        router.close()
    }

    private func delete() {
        guard let id else { return }
        store.removeHouseholdFields(["studio.\(id)"])
        router.close()
    }

    /// A short id that's safe in a field path (letters and digits only).
    private static func newId() -> String {
        let raw = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return "c" + String(raw.prefix(15))
    }
}
