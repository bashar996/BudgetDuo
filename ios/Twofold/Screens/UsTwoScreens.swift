import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Us two

/// How you share money (joint pot, 50/50, by income or a custom split), settle up with its
/// latest history, who paid for shared things, the invite code; then pay and payday, pocket
/// money and the money-date checklist. As on Duo5MoreUstwo (+Paper); partner not joined yet
/// as on Duo5StatesJoining.
///
/// Open Duo: the board's two columns (split + settle on the left; settled before, who paid and
/// the invite code on the right) are kept exactly, so the cards the board has no place for
/// (pay, pocket money, money date) go under them, pay and pocket money on the left, the money
/// date on the right. Folded: one column in the board's order, then those three.
@MainActor
struct UsTwoView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @State private var copied = false

    private static let splitOptions: [String] = ["One joint pot"] + Household.splitRules

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            let s = L.settleUp
            Page(title: "Us two", cap: "More", route: .us) {
                if wide {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 14) { leftColumn(s, L) }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        VStack(alignment: .leading, spacing: 14) { rightColumn(s, L) }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 14) { oneColumn(s, L) }
                }
            }
        }
    }

    // MARK: Arrangement

    @ViewBuilder
    private func leftColumn(_ s: SettleUp, _ L: Ledger) -> some View {
        if !store.partnerJoined { waitingCard(L).rise(0) }
        splitCard(s, L).rise(1)
        if s.split { settleCard(s, L).rise(2) }
        incomeCard(L).rise(3)
        pocketCard(L).rise(4)
    }

    @ViewBuilder
    private func rightColumn(_ s: SettleUp, _ L: Ledger) -> some View {
        if !store.partnerJoined { setupCard(L).rise(0) }
        if s.split {
            historyCard(L).rise(1)
            whoPaidCard(s, L).rise(2)
        }
        if store.partnerJoined { inviteCard.rise(3) }
        moneyDateCard(L).rise(4)
    }

    @ViewBuilder
    private func oneColumn(_ s: SettleUp, _ L: Ledger) -> some View {
        if !store.partnerJoined {
            waitingCard(L).rise(0)
            setupCard(L).rise(0)
        }
        splitCard(s, L).rise(1)
        if s.split {
            settleCard(s, L).rise(2)
            historyCard(L).rise(3)
            whoPaidCard(s, L).rise(4)
        }
        if store.partnerJoined { inviteCard.rise(5) }
        incomeCard(L).rise(5)
        pocketCard(L).rise(5)
        moneyDateCard(L).rise(5)
    }

    // MARK: Split

    private func splitChoice(_ h: Household) -> String {
        if (h.splitMode ?? "One joint pot") == "One joint pot" { return "One joint pot" }
        return h.splitRule ?? "50/50"
    }

    private func pick(_ choice: String, _ h: Household) {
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

    private var syncText: String {
        if store.offline { return "Offline · changes sync when you’re back" }
        return store.syncing ? "Syncing…" : "Synced"
    }

    /// The two coins: B 32pt top left, E 32pt bottom right with a 2pt ring in the card colour.
    private func coins(_ h: Household) -> some View {
        ZStack(alignment: .topLeading) {
            coin(h.nameA, UsTok.coinA)
            coin(h.nameB, UsTok.coinB)
                .overlay(Circle().strokeBorder(UsTok.coinRing, lineWidth: 2))
                .offset(x: 14, y: 14)
        }
        .frame(width: 46, height: 46, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func coin(_ name: String, _ color: Color) -> some View {
        Text(String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased())
            .font(.geist(13, .semibold)).foregroundStyle(UsTok.ink)
            .frame(width: 32, height: 32)
            .background(Circle().fill(color))
    }

    private func splitCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let choice = splitChoice(h)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                coins(h)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(h.nameA) and \(h.nameB)").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    Text(syncText).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            .accessibilityElement(children: .combine)
            Cap("How you split shared spending").padding(.top, 16)
            FlowRow(spacing: 8) {
                ForEach(Self.splitOptions, id: \.self) { o in
                    Chip(o, on: choice == o, height: 38, hPad: 14) { pick(o, h) }
                }
            }
            .padding(.top, 8)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Split rule")
            if s.split {
                if choice == "Custom" { customRow(h, L) }
                sharesBlock(s, L)
            } else {
                Text("One joint pot. Everything you both add lands in the same budget, so there is nothing to settle.")
                    .font(.geist(15)).foregroundStyle(UsTok.soft).lineSpacing(3.5).padding(.top, 14)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard()
    }

    /// Custom: A's share in steps of 5% (the board shows only the result; the stepper sets it).
    private func customRow(_ h: Household, _ L: Ledger) -> some View {
        let pct = Int(min(100, max(0, h.splitPct ?? 50)).rounded())
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(L.name(.a)) pays \(pct)%").font(.geist(15)).foregroundStyle(Tok.text)
                Text("\(L.name(.b)) pays \(100 - pct)%").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MoStepper(value: "\(pct)%", less: "Less for \(L.name(.a))", more: "More for \(L.name(.a))",
                      canLess: pct > 0, canMore: pct < 100,
                      onLess: { setPct(pct - 5) }, onMore: { setPct(pct + 5) })
        }
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(L.name(.a))’s share of shared costs")
        .accessibilityValue("\(pct)%. \(L.name(.b)) \(100 - pct)%")
        .accessibilityAdjustableAction { dir in
            if dir == .increment { setPct(pct + 5) } else if dir == .decrement { setPct(pct - 5) }
        }
    }

    /// "Bashar **AED 4,935**": the name regular, the amount 600.
    private func shareText(_ name: String, _ amount: String) -> Text {
        Text(name + " ").font(.geist(15)) + Text(amount).font(.geist(15, .semibold))
    }

    private func sharesBlock(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let rA = shareA(s, h)
        let personal: Double = (s.paid[.a] ?? 0) + (s.paid[.b] ?? 0)
        let a = Int((rA * 100).rounded())
        let note: String
        switch h.splitRule ?? "50/50" {
        case "By income": note = L.income > 0 ? "Based on take-home pay, \(a)% and \(100 - a)%." : "Set your pay below to split by income."
        case "Custom": note = "You set \(a)% and \(100 - a)%."
        default: note = "Shared spending split down the middle."
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                shareText(h.nameA, L.money.f(personal * rA))
                Spacer(minLength: 8)
                shareText(h.nameB, L.money.f(personal * (1 - rA)))
            }
            .foregroundStyle(Tok.text)
            .lineLimit(1).minimumScaleFactor(0.8)
            Text(note + " \(L.money.f(personal)) shared from personal cards in \(L.monthName).")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: Settle up

    /// The settle-up made from here this month, while it can still be undone.
    private func undoRecord(_ L: Ledger) -> SettleRecord? {
        guard let r = router.settleUndo, r.ym == L.ym else { return nil }
        return r
    }

    private func settleCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let undo = undoRecord(L)
        let done = undo != nil
        let amount: String = L.money.f(abs(s.owe).rounded())
        let doneAmount: String = L.money.f(abs(undo?.amount ?? s.owe).rounded())
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Cap("Settle up · split \(s.rule)")
                Spacer(minLength: 8)
                Button { router.open(.settle) } label: {
                    Text("Full view").font(.geist(13)).foregroundStyle(Tok.cap).lineLimit(1)
                        .frame(minHeight: 32).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHint("Opens Settle up with every settle-up so far")
            }
            Text(s.line).font(.geist(20, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Text(s.sub).font(.geist(14)).foregroundStyle(UsTok.soft).lineSpacing(3.5).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
            if !s.square || done {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled \(doneAmount) · tap to undo", done: done,
                           holdingTitle: "Keep holding", kind: .glass, full: true, voiceLabel: "Settle up", height: 48,
                           onConfirm: { if !store.offline { router.settle(s, ym: L.ym, store) } },
                           onUndo: { undoLatest() })
                    .disabled(store.offline && !done)
                    .opacity(store.offline && !done ? 0.45 : 1)
                    .padding(.top, 12)
                Text(store.offline ? "Settle up waits for a connection, so you both see the same total before any money moves."
                                   : "Hold once the money has moved between you. Shared spending after this still counts.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard()
    }

    private func undoLatest() {
        guard let r = router.settleUndo else { return }
        store.undoSettle(r)
        router.settleUndo = nil
    }

    /// The latest settle-ups; all of them (with Undo) on Settle up, through Full view.
    private func historyCard(_ L: Ledger) -> some View {
        let log = Array(L.settleHistory.prefix(4))
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Settled before")
            ForEach(log) { r in historyRow(r, L) }
            if log.isEmpty {
                Text("Nothing settled yet. Each settle-up shows here with who marked it.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { UsRule() }
            }
            Text("You both see this list, and each entry says who marked it.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard()
    }

    /// One entry: the day (58pt, 13pt soft), then what moved (14pt) and who marked it (12pt).
    private func historyRow(_ r: SettleRecord, _ L: Ledger) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(Self.dayText(r.at)).font(.geist(13)).foregroundStyle(Tok.sub)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 58, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.logTitle(r, L)).font(.geist(14)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(Self.markedBy(r, L)).font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { UsRule() }
        .accessibilityElement(children: .combine)
    }

    /// "Bashar paid Eman AED 610", or "All square, nothing moved".
    private static func logTitle(_ r: SettleRecord, _ L: Ledger) -> String {
        let amt = abs(r.amount)
        if amt < 1 { return "All square, nothing moved" }
        let payer = r.payer
        let other: Who = payer == .b ? .a : .b
        return "\(L.name(payer)) paid \(L.name(other)) \(L.money.f(amt.rounded()))"
    }

    /// "Marked by Eman", with the time for today's ("Marked by Bashar at 10:05").
    private static func markedBy(_ r: SettleRecord, _ L: Ledger) -> String {
        let base = "Marked by \(L.name(r.by))"
        guard Calendar.current.isDateInToday(r.at) else { return base }
        return base + " at " + r.at.formatted(date: .omitted, time: .shortened)
    }

    /// "Today", "Yesterday", "Nov 30" (with the year when it isn't this year).
    private static func dayText(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        let m = cal.component(.month, from: d)
        let day = cal.component(.day, from: d)
        let y = cal.component(.year, from: d)
        let name: String = (1...12).contains(m) ? String(DateKit.months[m - 1].prefix(3)) : ""
        let thisYear = y == cal.component(.year, from: Date())
        return "\(name) \(day)" + (thisYear ? "" : " \(y)")
    }

    /// Who paid for shared things this month (pocket money left out).
    private func whoPaidCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let order: [Who] = [.a, .b, .joint]
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Who paid for shared things")
            paidBar(s).padding(.top, 12)
            ForEach(order, id: \.self) { w in
                HStack {
                    Text(L.name(w) + (w == .joint ? " account" : "")).font(.geist(14)).foregroundStyle(Tok.text)
                    Spacer(minLength: 8)
                    Text(L.money.f(s.paid[w] ?? 0)).font(.geist(14)).foregroundStyle(UsTok.soft).lineLimit(1)
                }
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) { UsRule() }
                .accessibilityElement(children: .combine)
            }
            Text("Pocket money is left out.").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
        }
        .glassCard()
    }

    /// One 12pt bar, round ends, the shares 2pt apart: A mint, B peach, joint soft white.
    private func paidBar(_ s: SettleUp) -> some View {
        let parts: [(value: Double, color: Color)] = [(s.paid[.a] ?? 0, UsTok.coinA), (s.paid[.b] ?? 0, UsTok.coinB),
                                                      (s.paid[.joint] ?? 0, UsTok.jointBar)]
        let shown = parts.filter { $0.value > 0 }
        let total: Double = shown.reduce(0) { $0 + $1.value }
        return GeometryReader { g in
            let avail: CGFloat = max(0, g.size.width - 2 * CGFloat(max(0, shown.count - 1)))
            HStack(spacing: 2) {
                ForEach(Array(shown.enumerated()), id: \.offset) { _, p in
                    Rectangle().fill(p.color).frame(width: avail * CGFloat(p.value / max(total, 1)))
                }
            }
        }
        .frame(height: 12)
        .background { if shown.isEmpty { Capsule().fill(Tok.line) } }
        .clipShape(Capsule())
        .accessibilityHidden(true)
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

    private var inviteCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Invite code")
            Text(store.householdId).font(.custom("GeistMono-Medium", fixedSize: 26))
                .tracking(em: 0.08, size: 26)
                .foregroundStyle(Tok.text).textSelection(.enabled)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(height: 26)
                .padding(.top, 10)
            HStack(spacing: 8) {
                Button { copyCode() } label: { Text(copied ? "Copied" : "Copy code") }
                    .buttonStyle(UsPillStyle())
                    .accessibilityLabel(copied ? "Invite code copied" : "Copy the invite code")
                // The board's second button is "Make a new code"; the code is the household's
                // id and can't be changed, so this slot shares the invite instead.
                ShareLink(item: inviteText) { Text("Share") }
                    .buttonStyle(UsPillStyle())
                    .accessibilityLabel("Share the invite")
            }
            .padding(.top, 14)
        }
        .glassCard()
    }

    /// Partner not joined yet (Duo5StatesJoining): the code, what that means, Share.
    private func waitingCard(_ L: Ledger) -> some View {
        let partner = store.me == .b ? L.household.nameA : L.household.nameB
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

    // MARK: Pay, pocket money, money date (not on the board: its list-card pattern)

    /// "Paid on day 25 · 60% of income", or a prompt when no pay is set.
    private func payNote(_ inc: Income?, _ L: Ledger) -> String {
        guard let inc, inc.amt > 0 else { return "Tap to set monthly pay" }
        let share: Double = inc.amt / max(L.income, 1) * 100
        let pct = Int(share.rounded())
        return "Paid on day \(inc.day) · \(pct)% of income"
    }

    private func incomeCard(_ L: Ledger) -> some View {
        let people: [Who] = [.a, .b]
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Income coming in").padding(.top, 10).padding(.bottom, 4)
            ForEach(people, id: \.self) { w in
                let inc: Income? = L.household.incomes.first(where: { $0.who == w })
                Button { router.form = .pay(w) } label: {
                    ListRow(title: L.name(w), sub: payNote(inc, L)) {
                        IconTile(icon: "💼")
                    } trailing: {
                        AmountText(text: L.money.f(inc?.amt ?? 0), color: Tok.cap)
                    }
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits \(L.name(w))’s pay and payday")
            }
        }
        .glassCard(vertical: 8, horizontal: 18)
    }

    private func pocketCard(_ L: Ledger) -> some View {
        let ids: [String] = ["allowA", "allowB"]
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pocket money").padding(.top, 10).padding(.bottom, 4)
            ForEach(ids, id: \.self) { id in
                if let r = L.rows.first(where: { $0.id == id }) {
                    Button { router.form = .budget(id) } label: { pocketRow(r, name: id == "allowA" ? L.household.nameA : L.household.nameB, L) }
                        .buttonStyle(.press)
                        .accessibilityHint("Edits the pocket money limit")
                }
            }
        }
        .glassCard(vertical: 8, horizontal: 18)
    }

    private func pocketRow(_ r: BudgetRow, name: String, _ L: Ledger) -> some View {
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
        .overlay(alignment: .top) { Hairline() }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func moneyDateCard(_ L: Ledger) -> some View {
        let checks = Catalog.moneyDateChecks
        let done = checks.indices.filter { L.household.checks["\(L.ym):\($0)"] ?? false }.count
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Money date · \(done) of \(checks.count) done").padding(.top, 10).padding(.bottom, 4)
            ForEach(Array(checks.enumerated()), id: \.offset) { k, t in
                checkRow(key: "\(L.ym):\(k)", text: t, on: L.household.checks["\(L.ym):\(k)"] ?? false)
            }
        }
        .glassCard(vertical: 8, horizontal: 18)
    }

    private func checkRow(key: String, text: String, on: Bool) -> some View {
        Button { store.toggleCheck(key) } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(on ? AnyShapeStyle(Tok.litGradient) : AnyShapeStyle(Color.clear))
                    RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(on ? Color.clear : Tok.stroke, lineWidth: 1.5)
                    if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.onLit) }
                }
                .frame(width: 24, height: 24)
                Text(text).font(.geist(15)).foregroundStyle(on ? Tok.sub : Tok.text).strikethrough(on)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 7)
            .frame(minHeight: 50)
            .overlay(alignment: .top) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Private look

/// Colours the Us two board sets inline (the same in Night and Paper unless two are given).
private enum UsTok {
    /// The coins and the who-paid bar: #C8F3E1 and #F7C9B8 with #08110D letters.
    static let coinA = Color(hex: 0xC8F3E1)
    static let coinB = Color(hex: 0xF7C9B8)
    static let ink = Color(hex: 0x08110D)
    /// The ring on the second coin (--k10).
    static let coinRing = Color.dyn(0x1B201E, 0xF4F2EA)
    /// Body text on the cards (--k11).
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
    /// The rule under each history and who-paid row (--k12).
    static let rowLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.084)
    /// The joint share of the bar (--k13).
    static let jointBar = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.3, paper: 0.92)
}

/// The 1pt rule under a history or who-paid row.
private struct UsRule: View {
    var body: some View { Rectangle().fill(UsTok.rowLine).frame(height: 1) }
}

/// The invite card's glass pills (".gg": 42pt, 14pt semibold, 16pt sides).
private struct UsPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        UsPill(configuration: configuration)
    }

    private struct UsPill: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.accessibilityReduceMotion) private var reduce
        var body: some View {
            configuration.label
                .font(.geist(14, .semibold)).lineLimit(1)
                .foregroundStyle(GlowKind.text(.glass))
                .padding(.horizontal, 16)
                .frame(minHeight: 42)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}
