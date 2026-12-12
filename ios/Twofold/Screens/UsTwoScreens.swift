import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Us two

/// How you share money (joint pot, 50/50, by income or a custom split), settle up with its
/// latest history, who paid for shared things, pay and payday, pocket money, the money-date
/// checklist and the invite code.
@MainActor
struct UsTwoView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @State private var copied = false

    private static let splitOptions: [String] = ["One joint pot"] + Household.splitRules

    var body: some View {
        if let L = store.ledger() {
            let s = L.settleUp
            Page(title: "Us two", cap: "More", route: .us) {
                if !store.partnerJoined { joiningCard(L).rise(0) }
                TwoUp {
                    splitCard(s, L).rise(1)
                    if s.split { settleCard(s, L).rise(2) }
                    if s.split || !L.settleHistory.isEmpty { historyCard(L).rise(3) }
                    if s.split { whoPaidCard(s, L).rise(4) }
                } right: {
                    incomeCard(L).rise(2)
                    pocketCard(L).rise(3)
                    moneyDateCard(L).rise(4)
                    if store.partnerJoined { inviteCard.rise(5) }
                }
            }
        }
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

    private func coins(_ L: Ledger) -> some View {
        ZStack(alignment: .topLeading) {
            coin(L.household.nameA, Tok.personA)
            coin(L.household.nameB, Tok.personB)
                .overlay(Circle().strokeBorder(Tok.bg, lineWidth: 2))
                .offset(x: 14, y: 14)
        }
        .frame(width: 46, height: 46, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func coin(_ name: String, _ color: Color) -> some View {
        Text(String(name.trimmingCharacters(in: .whitespaces).first ?? "?").uppercased())
            .font(.geist(13, .semibold)).foregroundStyle(Tok.onLit)
            .frame(width: 32, height: 32)
            .background(Circle().fill(color))
    }

    private func splitCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let h = L.household
        let choice = splitChoice(h)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                coins(L)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(h.nameA) and \(h.nameB)").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    Text(syncText).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            Cap("How you split shared spending").padding(.top, 16)
            FlowRow(spacing: 8) {
                ForEach(Self.splitOptions, id: \.self) { o in
                    Chip(o, on: choice == o, compact: true) { pick(o, h) }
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
                    .font(.geist(15)).foregroundStyle(Tok.sub2).padding(.top, 14)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard()
    }

    /// Custom: A's share in steps of 5%.
    private func customRow(_ h: Household, _ L: Ledger) -> some View {
        let pct = Int(min(100, max(0, h.splitPct ?? 50)).rounded())
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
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
            HStack {
                Text("\(h.nameA) \(L.money.f(personal * rA))")
                Spacer(minLength: 8)
                Text("\(h.nameB) \(L.money.f(personal * (1 - rA)))")
            }
            .font(.geist(15, .medium)).foregroundStyle(Tok.text)
            Text(note + " \(L.money.f(personal)) shared from personal cards in \(L.monthName).")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: Settle up

    private func settleCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let done: Bool = router.settleUndo.map { $0.ym == L.ym } ?? false
        let amount: String = L.money.f(abs(s.owe).rounded())
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Cap("Settle up · split \(s.rule)")
                Spacer(minLength: 8)
                Button { router.open(.settle) } label: {
                    Text("Full view").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityHint("Opens Settle up with every settle-up so far")
            }
            Text(done ? "Settled for \(L.monthName)" : s.line).font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(s.sub).font(.geist(14)).foregroundStyle(Tok.sub2).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
            if !s.square || done {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled · tap to undo", done: done, kind: .primary,
                           full: true, pulse: !done && !store.offline,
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

    /// The latest settle-ups; all of them (with Undo) on Settle up.
    private func historyCard(_ L: Ledger) -> some View {
        let log = Array(L.settleHistory.prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            CardHeader(title: "Settled before", action: (label: "See all", run: { router.open(.settle) }))
            ForEach(Array(log.enumerated()), id: \.element.id) { k, r in
                SettleLogRow(record: r, ledger: L, first: k == 0)
            }
            if log.isEmpty {
                Text("Nothing settled yet. Each settle-up shows here with who marked it.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("You both see this list, and each entry says who marked it.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
        }
        .glassCard(padding: 18)
    }

    /// Who paid for shared things this month (pocket money left out).
    private func whoPaidCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let order: [Who] = [.a, .b, .joint]
        let segments: [(value: Double, color: Color)] = order.map { (value: s.paid[$0] ?? 0, color: Tok.person($0)) }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Who paid for shared things")
            SplitBar(segments: segments, height: 12).padding(.top, 12).padding(.bottom, 6)
            ForEach(Array(order.enumerated()), id: \.offset) { k, w in
                ListRow(title: L.name(w) + (w == .joint ? " account" : ""), first: k == 0) {
                    Circle().fill(Tok.person(w)).frame(width: 12, height: 12)
                } trailing: {
                    AmountText(text: L.money.f(s.paid[w] ?? 0), color: Tok.sub2)
                }
            }
            Text("Pocket money is left out.").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
        }
        .glassCard(padding: 18)
    }

    // MARK: Pay, pocket money, money date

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
            Cap("Income coming in").padding(.bottom, 4)
            ForEach(Array(people.enumerated()), id: \.offset) { k, w in
                let inc: Income? = L.household.incomes.first(where: { $0.who == w })
                Button { router.form = .pay(w) } label: {
                    ListRow(title: L.name(w), sub: payNote(inc, L), first: k == 0) {
                        IconTile(icon: "💼")
                    } trailing: {
                        AmountText(text: L.money.f(inc?.amt ?? 0), color: Tok.cap)
                    }
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits \(L.name(w))’s pay and payday")
            }
        }
        .glassCard(padding: 18)
    }

    private func pocketCard(_ L: Ledger) -> some View {
        let ids: [String] = ["allowA", "allowB"]
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Pocket money").padding(.bottom, 4)
            ForEach(ids, id: \.self) { id in
                if let r = L.rows.first(where: { $0.id == id }) {
                    Button { router.form = .budget(id) } label: { pocketRow(r, name: id == "allowA" ? L.household.nameA : L.household.nameB, L) }
                        .buttonStyle(.press)
                        .accessibilityHint("Edits the pocket money limit")
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func pocketRow(_ r: BudgetRow, name: String, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline) {
                Text(name).font(.geist(15)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                Text(r.left < 0 ? "\(L.money.f(-r.left)) over" : "\(L.money.f(r.left)) left")
                    .font(.geist(17, .medium)).foregroundStyle(r.left < 0 ? Tok.hot : Tok.text)
            }
            GlowBar(ratio: r.ratio, hot: r.left < 0 || r.ratio > 0.9).padding(.top, 8)
            Text("\(L.money.f(r.spent)) of \(L.money.f(r.avail)) spent").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func moneyDateCard(_ L: Ledger) -> some View {
        let checks = Catalog.moneyDateChecks
        let done = checks.indices.filter { L.household.checks["\(L.ym):\($0)"] ?? false }.count
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Money date")
            Text("\(done) of \(checks.count) done this month").font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 4).padding(.bottom, 6)
            ForEach(Array(checks.enumerated()), id: \.offset) { k, t in
                checkRow(key: "\(L.ym):\(k)", text: t, on: L.household.checks["\(L.ym):\(k)"] ?? false, first: k == 0)
            }
        }
        .glassCard(padding: 18)
    }

    private func checkRow(key: String, text: String, on: Bool, first: Bool) -> some View {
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
            .frame(minHeight: 50)
            .overlay(alignment: .top) { if !first { Hairline() } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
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

    private var copyButton: some View {
        GlowButton(copied ? "Copied" : "Copy", icon: copied ? "checkmark" : "doc.on.doc", compact: true) { copyCode() }
            .accessibilityLabel(copied ? "Invite code copied" : "Copy the invite code")
    }

    private var shareButton: some View {
        ShareLink(item: inviteText) {
            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold))
                Text("Share")
            }
        }
        .buttonStyle(GlowStyle(kind: .glass, compact: true))
        .accessibilityLabel("Share the invite")
    }

    private var inviteCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Invite code")
            Text(store.householdId).font(.system(size: 26, weight: .semibold, design: .monospaced)).tracking(2)
                .foregroundStyle(Tok.text).textSelection(.enabled).padding(.top, 10)
                .lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 8) {
                copyButton
                shareButton
            }
            .padding(.top, 14)
            Text("You’re both in. Everything syncs between your phones.").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 10)
        }
        .glassCard()
    }

    /// Partner not joined yet: the code to share and the Start here steps.
    private func joiningCard(_ L: Ledger) -> some View {
        let partner = store.me == .b ? L.household.nameA : L.household.nameB
        let steps = L.setupSteps
        let done = steps.filter(\.done).count
        return TwoUp {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Waiting for \(partner)")
                Text("Invite code \(store.householdId)").font(.geist(20, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
                    .textSelection(.enabled)
                Text("Until \(partner) joins, what you add is yours alone. Shared budgets and settle-up start once you’re both in.")
                    .font(.geist(14)).foregroundStyle(Tok.sub2).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                ShareLink(item: inviteText) {
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold))
                        Text("Share the invite")
                    }
                }
                .buttonStyle(GlowStyle(kind: .primary, full: true))
                .padding(.top, 14)
                copyButton.padding(.top, 8)
            }
            .glassCard()
        } right: {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Getting set up · \(done) of \(steps.count)").padding(.bottom, 4)
                ForEach(Array(steps.enumerated()), id: \.offset) { k, st in
                    ListRow(title: st.title, sub: st.done ? "Done" : nil, first: k == 0, leading: {
                        Image(systemName: st.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18)).foregroundStyle(st.done ? Tok.cap : Tok.sub)
                    })
                }
            }
            .glassCard(padding: 18)
        }
    }
}
