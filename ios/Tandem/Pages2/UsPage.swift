import SwiftUI

// Us two: how you split shared spending (one joint pot, 50/50, by income or a custom share),
// settle up (hold to settle, undo) with the settle history, who paid for shared things,
// income and payday, pocket money, the money-date checklist and the invite code.
// Electron: desktop/src/tabs/us.tsx. Boards: Duo5MoreUstwo, Duo5WideSettle.

@MainActor
struct MacUsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var copied = false
    @State private var undoing: SettleRecord?

    private static let splitChoices = ["One joint pot", "50/50", "By income", "Custom"]

    var body: some View {
        MacPageFrame(title: "Us two", cap: "Your household, together", content: {
            if let L = store.ledger() {
                page(L)
            }
        })
        .confirmationDialog("Undo this settle-up?", isPresented: Binding(get: { undoing != nil }, set: { if !$0 { undoing = nil } }),
                            titleVisibility: .visible, presenting: undoing) { r in
            Button("Undo settle-up", role: .destructive) {
                store.undoSettle(r)
                if router.settleUndo?.id == r.id { router.settleUndo = nil }
                undoing = nil
            }
            Button("Keep it", role: .cancel) { undoing = nil }
        } message: { r in
            Text("What was owed for \(DateKit.monthLabel(r.ym)) shows again, and it leaves the history for both of you.")
        }
    }

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        if store.awaitingPartner {
            Banner(icon: "person.badge.plus", text: "\(L.household.nameB) hasn’t joined yet. Share the invite code below.",
                   action: (label: copied ? "Copied" : "Copy code", run: { copy() }))
                .rise(0)
        }
        M2Masonry(minColumn: 340, maxColumns: 2) {
            splitCard(L).rise(0)
            settleCard(L).rise(1)
            whoPaidCard(L).rise(2)
            incomeCard(L).rise(3)
            pocketCard(L).rise(4)
            moneyDateCard(L).rise(5)
            historyCard(L).rise(5)
            inviteCard(L).rise(5)
        }
    }

    private func copy() {
        m2Copy(store.householdId)
        copied = true
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            copied = false
        }
    }

    // MARK: Split

    private func currentSplit(_ h: Household) -> String {
        if (h.splitMode ?? "One joint pot") == "One joint pot" { return "One joint pot" }
        return h.splitRule ?? "50/50"
    }

    private func pick(_ choice: String, _ h: Household) {
        switch choice {
        case "One joint pot":
            store.updateHousehold(["splitMode": "One joint pot"])
        case "Custom":
            store.updateHousehold(["splitMode": "Split shared costs", "splitRule": "Custom", "splitPct": h.splitPct ?? 50])
        default:
            store.updateHousehold(["splitMode": "Split shared costs", "splitRule": choice])
        }
    }

    private func setPct(_ v: Double) {
        store.updateHousehold(["splitRule": "Custom", "splitPct": max(0, min(100, v))])
    }

    private func splitCard(_ L: Ledger) -> some View {
        let h = L.household
        let cur = currentSplit(h)
        let s = L.settleUp
        let shared: Double = (s.paid[.a] ?? 0) + (s.paid[.b] ?? 0)
        let pct: Double = min(100, max(0, h.splitPct ?? 50))
        let shareA: Double = cur == "By income" ? (L.income > 0 ? s.incomeA / L.income : 0.5) : cur == "Custom" ? pct / 100 : 0.5
        let note: String
        switch cur {
        case "One joint pot": note = "One joint pot. Everything you both add lands in the same budget, and nobody owes anybody."
        case "By income": note = "Based on take-home pay: \(Int((shareA * 100).rounded()))% and \(Int(((1 - shareA) * 100).rounded()))%."
        case "Custom": note = "You set \(Int(pct.rounded()))% and \(Int((100 - pct).rounded()))%."
        default: note = "Shared spending split down the middle."
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text("\(h.nameA) & \(h.nameB)").font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
            Cap("How you split shared spending")
            FlowRow(spacing: 8) {
                ForEach(Self.splitChoices, id: \.self) { c in
                    Chip(c, on: cur == c, compact: true) { pick(c, h) }
                }
            }
            if cur == "Custom" {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(h.nameA)’s share").font(.geist(15, .medium))
                        Text("\(h.nameB) pays the other \(Int((100 - pct).rounded()))%").font(.geist(12)).foregroundStyle(Tok.sub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    M2Stepper(value: "\(Int(pct.rounded()))%", less: "Smaller share for \(h.nameA)", more: "Bigger share for \(h.nameA)",
                              onMinus: { setPct(pct - 5) }, onPlus: { setPct(pct + 5) })
                }
            }
            if cur != "One joint pot" {
                HStack {
                    Text(h.nameA).foregroundStyle(Tok.sub)
                    Text(L.money.f(shared * shareA)).fontWeight(.semibold)
                    Spacer()
                    Text(h.nameB).foregroundStyle(Tok.sub)
                    Text(L.money.f(shared * (1 - shareA))).fontWeight(.semibold)
                }
                .font(.geist(15))
                M2SplitBar(segments: [(value: shareA, color: Tok.personA), (value: 1 - shareA, color: Tok.personB)], height: 10)
            }
            M2Note(note)
        }
        .glassCard()
    }

    // MARK: Settle up

    private func settleCard(_ L: Ledger) -> some View {
        let s = L.settleUp
        let settledNow: Bool = router.settleUndo.map { $0.ym == L.ym } ?? false
        let amount: String = L.money.f(abs(s.owe).rounded())
        return VStack(alignment: .leading, spacing: 10) {
            Cap(s.split ? "Settle up · split \(s.rule)" : "Settle up")
            if s.split {
                Text(s.line).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                    .fixedSize(horizontal: false, vertical: true)
                M2Note(s.sub, color: Tok.sub2)
                if !s.square || settledNow {
                    HoldButton("Hold to settle \(amount)", doneTitle: "Settled · tap to undo", done: settledNow && s.square,
                               kind: .primary, full: true, pulse: true,
                               onConfirm: { router.settle(L.settleUp, ym: L.ym, store) },
                               onUndo: {
                                   if let r = router.settleUndo {
                                       store.undoSettle(r)
                                       router.settleUndo = nil
                                   }
                               })
                        .padding(.top, 4)
                }
                M2Note("Hold once the money has moved between you. Shared spending after this still counts.")
            } else {
                Text("You’re one joint pot").font(.geist(22, .semibold))
                M2Note("Nothing to settle: everything you both add lands in the same budget. Pick 50/50, by income or a custom split to share costs paid from personal cards.")
            }
        }
        .glassCard()
    }

    private func historyLine(_ r: SettleRecord, _ L: Ledger) -> (title: String, sub: String) {
        let payer = r.payer
        let other: Who = payer == .a ? .b : .a
        let title: String = abs(r.amount) < 1 ? "All square, nothing moved"
            : "\(L.name(payer)) paid \(L.name(other)) \(L.money.f(abs(r.amount).rounded()))"
        let time: String = r.at.formatted(date: .omitted, time: .shortened)
        let sub: String = "Marked by \(L.name(r.by)) at \(time) · for \(DateKit.monthLabel(r.ym))"
        return (title, sub)
    }

    private func historyCard(_ L: Ledger) -> some View {
        let list = L.settleHistory
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Settled before")
            ForEach(Array(list.enumerated()), id: \.element.id) { k, r in
                let line = historyLine(r, L)
                let day: String = Period.dayMonth(DateKit.iso(r.at))
                ListRow(title: line.title, sub: line.sub, first: k == 0, leading: {
                    Text(day).font(.geist(12, .medium)).foregroundStyle(Tok.sub).frame(width: 52, alignment: .leading)
                }, trailing: {
                    GlowButton("Undo", kind: .glass, compact: true) { undoing = r }
                        .accessibilityLabel("Undo: \(line.title)")
                })
            }
            if list.isEmpty {
                EmptyState(icon: "clock.arrow.circlepath", title: "No settle-ups yet",
                           text: "When one of you settles up, it shows here: who paid whom, how much and who marked it.")
            } else {
                M2Note("You both see this list, and each entry says who marked it.").padding(.top, 6)
            }
        }
        .glassCard()
    }

    // MARK: Who paid, income, pocket money

    private func whoPaidCard(_ L: Ledger) -> some View {
        let s = L.settleUp
        let order: [Who] = [.a, .b, .joint]
        let total: Double = order.reduce(0) { $0 + (s.paid[$1] ?? 0) }
        let segments: [(value: Double, color: Color)] = order.map { (value: s.paid[$0] ?? 0, color: Tok.person($0)) }
        return VStack(alignment: .leading, spacing: 6) {
            Cap("Who paid for shared things")
            Text(L.money.f(total)).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
            M2SplitBar(segments: segments).padding(.vertical, 6)
            ForEach(Array(order.enumerated()), id: \.element) { k, w in
                ListRow(title: L.name(w) + (w == .joint ? " account" : ""), first: k == 0, leading: {
                    M2Swatch(color: Tok.person(w))
                }, trailing: {
                    AmountText(text: L.money.f(s.paid[w] ?? 0))
                })
            }
            M2Note("Settle up counts what you each paid from personal cards. Pocket money is left out.").padding(.top, 4)
        }
        .glassCard()
    }

    private func payNote(_ inc: Income?, _ L: Ledger) -> String {
        guard let inc, inc.amt > 0 else { return "Set monthly pay and payday" }
        let share = Int((inc.amt / max(L.income, 1) * 100).rounded())
        return "Paid on day \(inc.day) · \(share)% of income"
    }

    private func incomeCard(_ L: Ledger) -> some View {
        let people: [Who] = [.a, .b]
        let segments: [(value: Double, color: Color)] = people.map { w in
            (value: L.household.incomes.filter { $0.who == w }.reduce(0) { $0 + $1.amt }, color: Tok.person(w))
        }
        return VStack(alignment: .leading, spacing: 6) {
            Cap("Income & payday")
            Text(L.money.f(L.income)).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
            M2SplitBar(segments: segments).padding(.vertical, 6)
            ForEach(Array(people.enumerated()), id: \.element) { k, w in
                let inc: Income? = L.household.incomes.first { $0.who == w }
                Button { router.open(.item(.income, who: w, id: nil)) } label: {
                    ListRow(title: L.name(w), sub: payNote(inc, L), first: k == 0, leading: {
                        InitialTile(name: L.name(w), size: 36)
                    }, trailing: {
                        AmountText(text: L.money.f(inc?.amt ?? 0))
                    })
                }
                .buttonStyle(.press)
                .accessibilityHint("Edits \(L.name(w))’s pay and payday")
            }
            M2Note("Pick a name to set pay and payday.").padding(.top, 4)
        }
        .glassCard()
    }

    private func pocketCard(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Cap("Pocket money")
            ForEach(["allowA", "allowB"], id: \.self) { id in
                if let r = L.rows.first(where: { $0.id == id }) {
                    Button { router.open(.budget(id)) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(id == "allowA" ? L.household.nameA : L.household.nameB).font(.geist(15))
                                Spacer()
                                Text(r.left < 0 ? "\(L.money.f(-r.left)) over" : "\(L.money.f(r.left)) left")
                                    .font(.geist(20)).tracking(em: -0.02, size: 20)
                                    .foregroundStyle(r.left < 0 ? Tok.hot : Tok.text)
                            }
                            GlowBar(ratio: r.ratio, hot: r.left < 0)
                            Text("\(L.money.f(r.spent)) of \(L.money.f(r.avail)) spent").font(.geist(12)).foregroundStyle(Tok.sub)
                        }
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityHint("Sets the pocket money limit")
                }
            }
            M2Note("No-questions-asked money for each of you.")
        }
        .glassCard()
    }

    // MARK: Money date and invite

    private func moneyDateCard(_ L: Ledger) -> some View {
        let checks = Catalog.moneyDateChecks
        let done: Int = checks.indices.filter { L.household.checks["\(L.ym):\($0)"] ?? false }.count
        return VStack(alignment: .leading, spacing: 4) {
            CardHeader(title: "Money date")
            Text("\(done) of \(checks.count) done this month").font(.geist(13)).foregroundStyle(Tok.sub)
            M2Note("Twenty minutes, a coffee, and you’re both on the same page.").padding(.bottom, 4)
            ForEach(Array(checks.enumerated()), id: \.offset) { k, t in
                let key = "\(L.ym):\(k)"
                let on: Bool = L.household.checks[key] ?? false
                Button { store.toggleCheck(key) } label: {
                    ListRow(title: t, first: k == 0, leading: {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(on ? Tok.cap : Tok.sub)
                            .frame(width: 28)
                    })
                    .strikethrough(on, color: Tok.sub)
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .glassCard()
    }

    @ViewBuilder
    private func inviteCard(_ L: Ledger) -> some View {
        if store.joinClosed {
            JoinClosedCard { store.openJoining() }
        } else {
            inviteCode(L)
        }
    }

    private func inviteCode(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Cap("Invite code")
            Text(store.householdId).font(.system(size: 26, weight: .semibold, design: .monospaced))
                .tracking(2).foregroundStyle(Tok.text).textSelection(.enabled)
            M2Note(store.partnerJoined ? "You’re both in. The code also adds a new device to this household."
                   : "\(L.household.nameB) types this code when they open Twofold to join your household.")
            GlowButton(copied ? "Copied" : "Copy code", icon: copied ? "checkmark" : "doc.on.doc", kind: .glass, compact: true) { copy() }
                .accessibilityLabel(copied ? "Copied" : "Copy invite code")
        }
        .glassCard()
    }
}
