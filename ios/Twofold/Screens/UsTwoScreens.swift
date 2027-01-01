import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Us two

/// How you share money, as the list-and-details page (Duo5SplitUstwo, Fold5Split, Up5Split).
/// The list: shared this month and who owes whom, then Settle up; How you share (the split
/// rule, pay, pocket money, the money date); Together (the invite code). The details: for the
/// summary, what each of you paid and who paid for what; Settle up with hold to settle, Undo,
/// the settle-up record and Full view (Settle up full width); the split rule's chips (with the
/// custom share); each of your pay; each of your pocket money; the weekly money date (next
/// date, Open it, Move it, the last five dates); the invite code with Copy and Share. Partner
/// not joined yet (Duo5StatesJoining): the summary's details start with the invite and the
/// setup steps. Open Duo: list left, details right (the
/// summary until you pick; picking the picked card again returns to the summary). Folded and
/// upright: the list alone; picking a card (the summary card too) opens its details as its own
/// page (`Route.usItem`, "" for the summary), so there's one Back: the rail's when folded,
/// beside the title upright.
@MainActor
struct UsTwoView: View {
    /// `Route.usItem`: this card's details on their own page (folded and upright); "" is the
    /// summary card.
    var item: String?
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var copied = false
    /// Move it: the money date's day and time.
    @State private var dateSheet = false
    /// Whose details show (nil: the summary).
    @State private var sel: UsItem?

    init(item: String? = nil) {
        self.item = item
        _sel = State(initialValue: item.flatMap { UsItem(rawValue: $0) })
    }

    private static let splitOptions: [String] = ["One joint pot"] + Household.splitRules

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let s = L.settleUp
            if item != nil && !wide {
                ItemPage(cap: "Us two", title: sel?.title ?? "Overview") {
                    detailPane(s, L)
                }
            } else {
                SplitPage(title: "Us two", cap: "More", route: .us, note: "Split rule, settle up, invite", spacing: 0) {
                    listPane(s, L)
                } detail: {
                    if wide { detailPane(s, L) }
                }
            }
        }
    }

    private func pick(_ item: UsItem?) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) {
                sel = (item != nil && sel == item) ? nil : item
            }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.usItem(item?.rawValue ?? "")) }
        }
    }

    /// The card shows as picked: open Duo only (folded and upright, picking opens a page).
    private func isOn(_ item: UsItem?) -> Bool { wide && sel == item }

    // MARK: List

    private func listPane(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let shared: Double = (s.paid[.a] ?? 0) + (s.paid[.b] ?? 0) + (s.paid[.joint] ?? 0)
        let note: String = !s.split ? "One joint pot, nothing to settle" : s.square ? "All square" : s.line
        return VStack(alignment: .leading, spacing: 0) {
            MpOverviewCard(cap: "Shared this month", big: L.money.f(shared), note: note, selected: isOn(nil)) { pick(nil) }
                .rise(0)
            MpGroupHead(title: "Settle up")
            MpItemCard(icon: "⚖️", title: "Settle up", sub: settleSub(s, L),
                       amount: s.split ? (s.square ? "0" : L.money.num(abs(s.owe).rounded())) : "",
                       amountColor: s.square ? Tok.cap : Tok.text, selected: isOn(.settle)) { pick(.settle) }
                .rise(1)
            MpGroupHead(title: "How you share")
            MpItemCard(icon: "➗", title: "Split rule", sub: splitLabel(h), selected: isOn(.rule)) { pick(.rule) }
                .rise(2)
            MpItemCard(icon: "💼", title: "Pay", sub: paySub(L), selected: isOn(.pay)) { pick(.pay) }
                .rise(3)
            MpItemCard(icon: "👛", title: "Pocket money", sub: pocketSub(L), selected: isOn(.pocket)) { pick(.pocket) }
                .rise(4)
            MpItemCard(icon: "☕", title: "Money date", sub: dateSub(L), selected: isOn(.date)) { pick(.date) }
                .rise(5)
            MpGroupHead(title: "Together")
            MpItemCard(icon: "🔗", title: "Invite code",
                       sub: store.partnerJoined ? "For a new phone or partner"
                           : store.joinClosed ? "Joining is off" : "Waiting for \(partnerName(L))",
                       selected: isOn(.invite)) { pick(.invite) }
                .rise(5)
        }
    }

    private func settleSub(_ s: SettleUp, _ L: Ledger) -> String {
        guard s.split else { return "One joint pot · nothing to settle" }
        let last: String = L.settleHistory.first.map { "last on " + SettleLogRow.dayText($0.at) } ?? "not settled yet"
        return "Split \(s.rule.replacingOccurrences(of: " ", with: "")) · \(last)"
    }

    /// "One joint pot", "50/50", "By income", "65/35".
    private func splitLabel(_ h: Household) -> String {
        let choice = splitChoice(h)
        if choice == "Custom" {
            let a = Int(min(100, max(0, h.splitPct ?? 50)).rounded())
            return "\(a)/\(100 - a)"
        }
        return choice
    }

    private func paySub(_ L: Ledger) -> String {
        let a: Double = L.household.incomes.filter { $0.who == .a }.reduce(0) { $0 + $1.amt }
        let b: Double = L.household.incomes.filter { $0.who == .b }.reduce(0) { $0 + $1.amt }
        if a <= 0 && b <= 0 { return "Set your monthly pay" }
        return "\(L.name(.a)) \(L.money.f(a)) · \(L.name(.b)) \(L.money.f(b))"
    }

    private func pocketSub(_ L: Ledger) -> String {
        let a: Double = L.rows.first { $0.id == "allowA" }?.avail ?? 0
        let b: Double = L.rows.first { $0.id == "allowB" }?.avail ?? 0
        if abs(a - b) < 0.5 { return "\(L.money.f(a)) each" }
        return "\(L.name(.a)) \(L.money.f(a)) · \(L.name(.b)) \(L.money.f(b))"
    }

    /// "Sat Dec 27", or "Today" on the day.
    private func dateSub(_ L: Ledger) -> String {
        let next: String = nextDate(L)
        return next == L.todayIso ? "Today" : MoneyDate.shortDate(next)
    }

    /// The coming money date: today on the day, else the next one.
    private func nextDate(_ L: Ledger) -> String {
        let h = L.household
        if MoneyDate.isDay(L.todayIso, h) { return L.todayIso }
        return MoneyDate.next(after: L.todayIso, weekday: MoneyDate.weekday(h))
    }

    private func partnerName(_ L: Ledger) -> String {
        store.me == .b ? L.household.nameA : L.household.nameB
    }

    // MARK: Details

    private func detailPane(_ s: SettleUp, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch sel {
            case .none: overviewDetail(s, L)
            case .settle?: settleDetail(s, L)
            case .rule?: ruleDetail(s, L)
            case .pay?: payDetail(L)
            case .pocket?: pocketDetail(L)
            case .date?: dateDetail(L)
            case .invite?: inviteDetail(L)
            }
        }
    }

    /// " · offline, …" or " · syncing"; nothing once it's synced (no "synced" unless
    /// something's wrong).
    private var syncText: String {
        if store.offline { return " · offline, changes sync when you’re back" }
        return store.syncing ? " · syncing" : ""
    }

    @ViewBuilder
    private func overviewDetail(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let shared: Double = (s.paid[.a] ?? 0) + (s.paid[.b] ?? 0) + (s.paid[.joint] ?? 0)
        if store.awaitingPartner { waitingCard(L).rise(0) }
        if !store.partnerJoined { setupCard(L).rise(0) }
        MpHeadCard(icon: "🤝", title: "Us two",
                   sub: store.partnerJoined ? "\(h.nameA) and \(h.nameB)" + syncText : h.nameA + syncText,
                   bigCap: "Shared this month", big: L.money.f(shared),
                   facts: [MpFact(label: "\(L.name(.a)) paid", value: L.money.f(s.paid[.a] ?? 0)),
                           MpFact(label: "\(L.name(.b)) paid", value: L.money.f(s.paid[.b] ?? 0))])
            .rise(1)
        whoPaidCard(L).rise(2)
    }

    /// "Who paid for what": the biggest shared categories this month and how each split
    /// (pocket money left out).
    private func whoPaidCard(_ L: Ledger) -> some View {
        let rows = usShares(L)
        return MpRowsCard(title: "Who paid for what") {
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, r in
                ListRow(title: r.name, sub: shareText(r, L), first: k == 0) {
                    IconTile(icon: Catalog.emoji(r.id))
                } trailing: {
                    AmountText(text: L.money.num(r.total))
                }
            }
            if rows.isEmpty {
                Text("Nothing shared yet this month. Pocket money is left out.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10)
            }
        }
    }

    /// "Bashar 60% · Eman 40%", "Eman paid all", "Joint account paid all".
    private func shareText(_ r: UsShare, _ L: Ledger) -> String {
        let t = max(r.total, 0.01)
        if r.a <= 0 && r.b <= 0 { return "Joint account paid all" }
        if r.b <= 0 && r.joint <= 0 { return "\(L.name(.a)) paid all" }
        if r.a <= 0 && r.joint <= 0 { return "\(L.name(.b)) paid all" }
        let pa = Int((r.a / t * 100).rounded()), pb = Int((r.b / t * 100).rounded())
        var s = "\(L.name(.a)) \(pa)% · \(L.name(.b)) \(pb)%"
        if r.joint > 0 { s += " · Joint \(max(0, 100 - pa - pb))%" }
        return s
    }

    // MARK: Settle up

    /// The settle-up made from here this month, while it can still be undone.
    private func undoRecord(_ L: Ledger) -> SettleRecord? {
        guard let r = router.settleUndo, r.ym == L.ym else { return nil }
        return r
    }

    @ViewBuilder
    private func settleDetail(_ s: SettleUp, _ L: Ledger) -> some View {
        let undo = undoRecord(L)
        let done = undo != nil
        let amount: String = L.money.f(abs(s.owe).rounded())
        let doneAmount: String = L.money.f(abs(undo?.amount ?? s.owe).rounded())
        let owes: String = s.owe > 0 ? "\(L.name(.b)) owes \(L.name(.a))" : "\(L.name(.a)) owes \(L.name(.b))"
        let last: String = L.settleHistory.first.map { SettleLogRow.dayText($0.at) } ?? "Not yet"
        let even: Bool = !s.split || s.square || done
        let cap: String = !s.split ? "Nothing to settle" : even ? "All square" : owes
        MpHeadCard(icon: "⚖️", title: "Settle up", sub: s.split ? "Split \(s.rule)" : "One joint pot",
                   bigCap: cap, big: even ? L.money.f(0) : amount, bigColor: even ? Tok.cap : Tok.text,
                   facts: [MpFact(label: "Last settled", value: last),
                           MpFact(label: "Rule", value: s.split ? s.rule : "One joint pot")]) {
            Button("Full view") { router.open(.settle) }
                .buttonStyle(FlowPillStyle(height: 38, fontSize: 13, hPad: 14))
                .accessibilityHint("Opens Settle up across the whole screen, with every settle-up so far")
        }
        .rise(0)
        if s.split && (!s.square || done) {
            VStack(alignment: .leading, spacing: 8) {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled \(doneAmount) · tap to undo", done: done,
                           holdingTitle: "Keep holding", kind: .glass, full: true, voiceLabel: "Settle up", height: 48,
                           onConfirm: { if !store.offline { router.settle(s, ym: L.ym, store) } },
                           onUndo: { undoLatest() })
                    .disabled(store.offline && !done)
                    .opacity(store.offline && !done ? 0.45 : 1)
                if store.offline {
                    Text("Settle up waits for a connection, so you both see the same total before any money moves.")
                        .font(.geist(12)).foregroundStyle(Tok.sub).padding(.horizontal, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .rise(1)
        }
        if !s.split {
            FlowNoteCard(icon: "🤝", title: "Nothing to settle",
                         text: "You use one joint pot, so everything you both add lands in the same budget.",
                         button: "Change the split rule") { pick(.rule) }
                .rise(1)
        }
        recordCard(L).rise(2)
    }

    /// "Settle-up record": the latest four, each with who marked it (all of them, with Undo,
    /// on Settle up).
    private func recordCard(_ L: Ledger) -> some View {
        let log = Array(L.settleHistory.prefix(4))
        return MpRowsCard(title: "Settle-up record") {
            ForEach(Array(log.enumerated()), id: \.element.id) { k, r in
                ListRow(title: SettleLogRow.dayText(r.at), sub: logLine(r, L), first: k == 0, leading: {
                    IconTile(icon: "✅")
                })
            }
            if log.isEmpty {
                Text("Nothing settled yet. Each settle-up shows here with who marked it.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10)
            }
        }
    }

    /// "Bashar paid Eman AED 610 · marked by Eman", or "All square, nothing moved".
    private func logLine(_ r: SettleRecord, _ L: Ledger) -> String {
        let amt = abs(r.amount)
        if amt < 1 { return "All square, nothing moved" }
        let payer = r.payer
        let other: Who = payer == .b ? .a : .b
        return "\(L.name(payer)) paid \(L.name(other)) \(L.money.f(amt.rounded())) · marked by \(L.name(r.by))"
    }

    private func undoLatest() {
        guard let r = router.settleUndo else { return }
        store.undoSettle(r)
        router.settleUndo = nil
    }

    // MARK: Split rule

    private func splitChoice(_ h: Household) -> String {
        if (h.splitMode ?? "One joint pot") == "One joint pot" { return "One joint pot" }
        return h.splitRule ?? "50/50"
    }

    private func choose(_ choice: String, _ h: Household) {
        if choice == "One joint pot" {
            store.updateHousehold(["splitMode": "One joint pot"])
        } else if choice == "Custom" {
            store.updateHousehold(["splitMode": "Split shared costs", "splitRule": "Custom", "splitPct": h.splitPct ?? 50])
        } else {
            store.updateHousehold(["splitMode": "Split shared costs", "splitRule": choice])
        }
    }

    private func setPct(_ v: Int) {
        let x = max(0, min(100, v))
        store.updateHousehold(["splitMode": "Split shared costs", "splitRule": "Custom", "splitPct": Double(x)])
    }

    @ViewBuilder
    private func ruleDetail(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let choice = splitChoice(h)
        MpHeadCard(icon: "➗", title: "Split rule", sub: "How shared costs divide",
                   bigCap: "Now", big: choice == "One joint pot" ? "One pot" : s.rule)
            .rise(0)
        VStack(alignment: .leading, spacing: 0) {
            Cap("Pick a rule")
            FlowRow(spacing: 8) {
                ForEach(Self.splitOptions, id: \.self) { o in
                    Chip(o, on: choice == o, compact: true) { choose(o, h) }
                }
            }
            .padding(.top, 12)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Split rule")
            Text(ruleNote(choice, s, L)).font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
                .fixedSize(horizontal: false, vertical: true)
            if choice == "Custom" {
                let pct = Int(min(100, max(0, h.splitPct ?? 50)).rounded())
                MpStepper(label: "\(L.name(.a))’s share", value: "\(pct)%",
                          less: "Less for \(L.name(.a))", more: "More for \(L.name(.a))",
                          canLess: pct > 0, canMore: pct < 100,
                          onLess: { setPct(pct - 5) }, onMore: { setPct(pct + 5) })
                    .padding(.top, 14)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(L.name(.a))’s share of shared costs")
                    .accessibilityValue("\(pct)%. \(L.name(.b)) \(100 - pct)%")
                    .accessibilityAdjustableAction { dir in
                        if dir == .increment { setPct(pct + 5) } else if dir == .decrement { setPct(pct - 5) }
                    }
            }
        }
        .glassCard()
        .rise(1)
    }

    /// What the rule means, then each of your share of this month's shared spending.
    private func ruleNote(_ choice: String, _ s: SettleUp, _ L: Ledger) -> String {
        let personal: Double = (s.paid[.a] ?? 0) + (s.paid[.b] ?? 0)
        let rA: Double = shareA(s, L.household)
        let shares = " This month: \(L.name(.a)) \(L.money.f(personal * rA)), \(L.name(.b)) \(L.money.f(personal * (1 - rA)))."
        switch choice {
        case "One joint pot": return "Everything shared goes through the joint account, nothing to settle."
        case "By income":
            return (L.income > 0 ? "Each pays in line with what they earn." : "Set your pay to split by income.") + shares
        case "Custom":
            let a = Int((rA * 100).rounded())
            return "\(L.name(.a)) \(a), \(L.name(.b)) \(100 - a)." + shares
        default: return "Half each." + shares
        }
    }

    /// A's share of shared costs (0…1), as `Ledger.settleUp` works it out.
    private func shareA(_ s: SettleUp, _ h: Household) -> Double {
        switch h.splitRule ?? "50/50" {
        case "By income":
            let total = s.incomeA + s.incomeB
            return s.incomeA / (total != 0 ? total : 1)
        case "Custom":
            return min(100, max(0, h.splitPct ?? 50)) / 100
        default:
            return 0.5
        }
    }

    // MARK: Pay

    /// "Paid on day 25 · 60% of income", or a prompt when no pay is set.
    private func payNote(_ inc: Income?, _ L: Ledger) -> String {
        guard let inc, inc.amt > 0 else { return "Tap to set monthly pay" }
        let share: Double = inc.amt / max(L.income, 1) * 100
        return "Paid on day \(inc.day) · \(Int(share.rounded()))% of income"
    }

    @ViewBuilder
    private func payDetail(_ L: Ledger) -> some View {
        let people: [Who] = [.a, .b]
        MpHeadCard(icon: "💼", title: "Pay", sub: "Monthly take-home pay and payday",
                   bigCap: "Coming in each month", big: L.money.f(L.income), bigColor: Tok.cap)
            .rise(0)
        MpRowsCard(title: "Income coming in") {
            ForEach(Array(people.enumerated()), id: \.offset) { k, w in
                let inc: Income? = L.household.incomes.first(where: { $0.who == w })
                Button { router.form = .pay(w) } label: {
                    ListRow(title: L.name(w), sub: payNote(inc, L), first: k == 0) {
                        IconTile(icon: "💼")
                    } trailing: {
                        AmountText(text: L.money.f(inc?.amt ?? 0), color: Tok.cap)
                    }
                }
                .buttonStyle(PressStyle(scale: 0.98))
                .accessibilityHint("Edits \(L.name(w))’s pay and payday")
            }
        }
        .rise(1)
    }

    // MARK: Pocket money

    @ViewBuilder
    private func pocketDetail(_ L: Ledger) -> some View {
        let ra: BudgetRow? = L.rows.first { $0.id == "allowA" }
        let rb: BudgetRow? = L.rows.first { $0.id == "allowB" }
        let a: Double = ra?.avail ?? 0
        let b: Double = rb?.avail ?? 0
        MpHeadCard(icon: "👛", title: "Pocket money", sub: "Yours to spend, no questions",
                   bigCap: abs(a - b) < 0.5 ? "Each this month" : "This month",
                   big: abs(a - b) < 0.5 ? L.money.f(a) : "\(L.money.f(a)) · \(L.money.f(b))",
                   facts: [MpFact(label: "\(L.name(.a)) has left", value: leftText(ra, L)),
                           MpFact(label: "\(L.name(.b)) has left", value: leftText(rb, L))])
            .rise(0)
        MpRowsCard(title: "Spent so far") {
            ForEach(Array([ra, rb].enumerated()), id: \.offset) { k, r in
                if let r {
                    Button { router.form = .budget(r.id) } label: {
                        pocketRow(r, name: r.id == "allowA" ? L.name(.a) : L.name(.b), first: k == 0, L)
                    }
                    .buttonStyle(PressStyle(scale: 0.98))
                    .accessibilityHint("Changes the pocket money amount")
                }
            }
        }
        .rise(1)
        Menu {
            if let ra { Button(L.name(.a)) { router.form = .budget(ra.id) } }
            if let rb { Button(L.name(.b)) { router.form = .budget(rb.id) } }
        } label: {
            Text("Change amount").font(.geist(14, .semibold)).foregroundStyle(GlowKind.text(.glass))
                .padding(.horizontal, 18).frame(minHeight: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
        }
        .rise(2)
    }

    private func leftText(_ r: BudgetRow?, _ L: Ledger) -> String {
        guard let r else { return L.money.f(0) }
        return r.left < 0 ? "\(L.money.f(-r.left)) over" : L.money.f(r.left)
    }

    private func pocketRow(_ r: BudgetRow, name: String, first: Bool, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                Text(name).font(.geist(15)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                Text(r.left < 0 ? "\(L.money.f(-r.left)) over" : "\(L.money.f(r.left)) left")
                    .font(.geist(15, .medium)).foregroundStyle(r.left < 0 ? Tok.hot : Tok.text)
            }
            GlowBar(ratio: r.ratio, hot: r.left < 0 || r.ratio > 0.9).padding(.top, 8)
            Text("\(L.money.f(r.spent)) of \(L.money.f(r.avail)) spent").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Money date

    /// The weekly money date (Duo5SplitUstwo with Money date picked, Date25): the next date
    /// large, how it repeats and when; Open it (the four steps, any day) and Move it (the day
    /// and time for both of you, and this phone's reminder); what you look at, with this week's
    /// numbers; the last five dates.
    @ViewBuilder
    private func dateDetail(_ L: Ledger) -> some View {
        let h = L.household
        let wd: Int = MoneyDate.weekday(h)
        let next: String = nextDate(L)
        let time: String = MoneyDate.timeLabel(MoneyDate.minute(h))
        MpHeadCard(icon: "☕", title: "Money date", sub: "A short look at the week together",
                   bigCap: "Next", big: next == L.todayIso ? "Today" : MoneyDate.shortDate(next),
                   facts: [MpFact(label: "Repeats", value: "Every \(MoneyDate.dayName(wd))"),
                           MpFact(label: "Time", value: time)]) {
            Button("Open it") { router.open(.moneyDate) }
                .buttonStyle(FlowPillStyle(height: 38, fontSize: 13, hPad: 14))
                .accessibilityHint("Opens the money date: jars, bills ahead, debts, then your coin")
        }
        .rise(0)
        MpRowsCard(title: "What you look at") {
            ListRow(title: "This week’s jars", sub: jarsLine(L), first: true, leading: { IconTile(icon: "🫙") })
            ListRow(title: "Bills ahead", sub: billsLine(L), leading: { IconTile(icon: "📅") })
            ListRow(title: "Debts stepping down", sub: debtsLine(L), leading: { IconTile(icon: "💳") })
        }
        .rise(1)
        Button("Move it") { dateSheet = true }
            .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
            .accessibilityHint("Changes the day and time for both of you, and this phone’s reminder")
            .sheet(isPresented: $dateSheet) {
                MoneyDateTimeSheet()
                    .environment(store)
                    .environment(router)
            }
            .rise(2)
        MpRowsCard(title: "Your last dates") {
            MoneyDateLastFive(L: L)
                .padding(.top, 10).padding(.bottom, 6)
        }
        .rise(3)
    }

    /// "AED 3,732 left in the jars"
    private func jarsLine(_ L: Ledger) -> String {
        "\(L.money.f(SpendingJars.left(L))) left in the jars"
    }

    /// "3 due in the next 7 days · 1 late", or "Nothing due in the next 7 days".
    private func billsLine(_ L: Ledger) -> String {
        let n: Int = MoneyDate.upcoming(L).count
        let late: Int = MoneyDate.late(L).count
        let due: String = n == 0 ? "Nothing due in the next 7 days" : "\(n) due in the next 7 days"
        return late > 0 ? "\(due) · \(late) late" : due
    }

    /// "Down AED 3,060 since last month", "Up …", or "Month by month" with nothing to compare.
    private func debtsLine(_ L: Ledger) -> String {
        guard let down = MoneyDate.downSinceLastMonth(MoneyDate.debtMonths(L, count: 2)) else { return "Month by month" }
        if abs(down) < 0.5 { return "Same as last month" }
        return "\(down < 0 ? "Up" : "Down") \(L.money.f(abs(down))) since last month"
    }

    // MARK: Invite

    private var inviteText: String { "Join our budget on Twofold with this code: \(store.householdId)" }

    private func copyCode() {
        UIPasteboard.general.string = store.householdId
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            copied = false
        }
    }

    @ViewBuilder
    private func inviteDetail(_ L: Ledger) -> some View {
        if store.joinClosed {
            JoinClosedCard { store.openJoining() }.rise(0)
        } else {
            inviteCode(L)
        }
    }

    @ViewBuilder
    private func inviteCode(_ L: Ledger) -> some View {
        let h = L.household
        let joined: String = store.partnerJoined ? "\(h.nameA), \(h.nameB)" : L.name(store.me)
        MpHeadCard(icon: "🔗", title: "Invite code", sub: "For a new phone or partner",
                   bigCap: "Code", big: copied ? "Copied" : store.householdId,
                   facts: [MpFact(label: "Joined", value: joined),
                           MpFact(label: "Works for", value: "This budget, any phone")])
            .rise(0)
        FlowRow(spacing: 8) {
            Button(copied ? "Copied" : "Copy code") { copyCode() }
                .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                .accessibilityLabel(copied ? "Invite code copied" : "Copy the invite code")
            // The board's second button is "New code"; the code is the household's id and
            // can't be changed, so this slot shares the invite instead.
            ShareLink(item: inviteText) { Text("Share") }
                .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 18))
                .accessibilityLabel("Share the invite")
        }
        .rise(1)
    }

    /// Partner not joined yet (Duo5StatesJoining): the code, what that means, Share.
    private func waitingCard(_ L: Ledger) -> some View {
        let partner = partnerName(L)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Cap("Waiting for \(partner)")
                Spacer(minLength: 8)
                // Copy isn't on the board: a link in the caption row, kept to the caption's height.
                Button { copyCode() } label: {
                    Text(copied ? "Copied" : "Copy code").font(.geist(13)).foregroundStyle(Tok.cap).lineLimit(1)
                        .frame(minHeight: 32).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.vertical, -10)
                .accessibilityLabel(copied ? "Invite code copied" : "Copy the invite code")
            }
            Text("Invite code \(store.householdId)").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                .padding(.top, 8).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Text("Until \(partner) joins, what you add is yours alone. Shared budgets and settle-up start once you’re both in.")
                .font(.geist(14)).foregroundStyle(UsTok.soft).lineSpacing(3.5).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            ShareLink(item: inviteText) { Text("Share the invite") }
                .buttonStyle(GlowStyle(kind: .primary, full: true, height: 48, fontSize: 15))
                .padding(.top, 14)
        }
        .glassCard(padding: 20)
    }

    /// "Getting set up · 1 of 4" with a ✓ or ○ before each step.
    private func setupCard(_ L: Ledger) -> some View {
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Getting set up · \(done) of \(steps.count)").padding(.top, 10).padding(.bottom, 4)
            ForEach(Array(steps.enumerated()), id: \.offset) { _, st in
                ListRow(title: st.title, leading: {
                    Text(st.done ? "✓" : "○").font(.geist(15)).foregroundStyle(Tok.text)
                        .frame(width: 22, alignment: .leading)
                })
                .accessibilityValue(st.done ? "Done" : "Not done yet")
            }
        }
        .glassCard(vertical: 8, horizontal: 18)
    }
}

// MARK: - Private parts

/// The items in Us two's list; the raw value is the card's `Route.usItem` key.
private enum UsItem: String, Hashable {
    case settle, rule, pay, pocket, date, invite

    var title: String {
        switch self {
        case .settle: return "Settle up"
        case .rule: return "Split rule"
        case .pay: return "Pay"
        case .pocket: return "Pocket money"
        case .date: return "Money date"
        case .invite: return "Invite code"
        }
    }
}

/// One category's shared spending this month by who paid.
private struct UsShare: Identifiable {
    let id: String
    let name: String
    var a: Double = 0
    var b: Double = 0
    var joint: Double = 0
    var total: Double { a + b + joint }
}

/// The four categories with the most shared spending this month (pocket money left out).
@MainActor
private func usShares(_ L: Ledger) -> [UsShare] {
    var by: [String: UsShare] = [:]
    for t in L.monthExpenses where !Catalog.isPocketMoney(t.cat) {
        var s = by[t.cat] ?? UsShare(id: t.cat, name: L.categoryName(t.cat))
        switch t.who {
        case .a: s.a += t.amt
        case .b: s.b += t.amt
        case .joint: s.joint += t.amt
        }
        by[t.cat] = s
    }
    return Array(by.values.sorted { $0.total > $1.total }.prefix(4))
}

/// Colours the Us two boards set inline (the same in Night and Paper unless two are given).
private enum UsTok {
    /// Body text on the cards (--k11).
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
}
