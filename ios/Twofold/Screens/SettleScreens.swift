import SwiftUI

/// Settle up (Us two › Full view, Today's settle card): who paid for shared things, who owes
/// whom with hold to settle (and Undo), and every settle-up so far with who marked it.
/// Full width: on the open Duo the two halves are who paid (left) and the decision (right).
@MainActor
struct SettleView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    /// The history row whose Undo is being confirmed.
    @State private var undoing: SettleRecord?

    var body: some View {
        if let L = store.ledger() {
            let s = L.settleUp
            Page(title: "Settle up", cap: "Us two", route: .settle) {
                if store.offline {
                    Banner(icon: "icloud.slash", text: "Settle up waits for a connection, so you both see the same total before any money moves.", kind: .warn)
                }
                if s.split {
                    TwoUp {
                        paidCard(s, L).rise(0)
                    } right: {
                        decisionCard(s, L).rise(1)
                    }
                } else {
                    jointPotCard.rise(0)
                }
                historyCard(L).rise(2)
            }
            .confirmationDialog("Undo this settle-up?", isPresented: undoBinding, titleVisibility: .visible, presenting: undoing) { r in
                Button("Undo settle-up", role: .destructive) { undo(r) }
            } message: { r in
                Text(undoMessage(r, L))
            }
        }
    }

    private var undoBinding: Binding<Bool> {
        Binding(get: { undoing != nil }, set: { if !$0 { undoing = nil } })
    }

    // MARK: Cards

    /// Left half: what each of you paid for shared things, the split, the biggest shared costs.
    private func paidCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let pA: Double = s.paid[.a] ?? 0
        let pB: Double = s.paid[.b] ?? 0
        let pJ: Double = s.paid[.joint] ?? 0
        let segments: [(value: Double, color: Color)] = [(value: pA, color: Tok.personA), (value: pB, color: Tok.personB), (value: pJ, color: Tok.sub2)]
        let shared: [Tx] = Array(L.monthExpenses.filter { !Catalog.isPocketMoney($0.cat) }.sorted { $0.amt > $1.amt }.prefix(4))
        return VStack(alignment: .leading, spacing: 0) {
            Text("Who paid for shared things").font(.geist(15)).foregroundStyle(Tok.sub)
            BigAmount(currency: L.money.currency, value: L.money.num(pA + pB + pJ), size: 30).padding(.top, 4)
            SplitBar(segments: segments).padding(.top, 14)
            FlowRow(spacing: 14) {
                legend(L.name(.a), pA, Tok.personA, L)
                legend(L.name(.b), pB, Tok.personB, L)
                legend("Joint account", pJ, Tok.sub2, L)
            }
            .padding(.top, 10)
            Text("Settle up counts what you each paid from personal cards. Pocket money is left out.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
            Button { openUsTwo() } label: {
                Text("Split \(s.rule). Change it on Us two or in Settings.")
                    .font(.geist(13, .medium)).foregroundStyle(Tok.cap).multilineTextAlignment(.leading)
                    .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .padding(.top, 4)
            Cap("Biggest shared costs").padding(.top, 10).padding(.bottom, 4)
            ForEach(Array(shared.enumerated()), id: \.element.id) { k, t in
                ListRow(title: t.name, sub: L.name(t.who) + " · " + DateKit.dayLabel(t.date), first: k == 0) {
                    IconTile(icon: Catalog.emoji(t.cat), tint: Tok.pastel(t.cat))
                } trailing: {
                    AmountText(text: L.money.f(t.amt))
                }
            }
            if shared.isEmpty {
                Text("No shared spending this month yet.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 6)
            }
        }
        .glassCard()
    }

    private func legend(_ name: String, _ v: Double, _ color: Color, _ L: Ledger) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text("\(name) \(L.money.f(v))").font(.geist(13)).foregroundStyle(Tok.sub2)
        }
        .accessibilityElement(children: .combine)
    }

    /// Right half: who owes whom and hold to settle (tap again to undo).
    private func decisionCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let done: Bool = router.settleUndo.map { $0.ym == L.ym } ?? false
        let amount: String = L.money.f(abs(s.owe).rounded())
        return VStack(spacing: 0) {
            Text(done ? "Settled for \(L.monthName)" : s.line)
                .font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Text(s.square && !done ? s.sub + " Settle-up fills in as you both pay for shared things." : s.sub)
                .font(.geist(15)).foregroundStyle(Tok.sub2).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            if !s.square || done {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled · tap to undo", done: done, kind: .primary,
                           full: true, pulse: !done && !store.offline,
                           onConfirm: { if !store.offline { router.settle(s, ym: L.ym, store) } },
                           onUndo: { undoLatest() })
                    .disabled(store.offline && !done)
                    .opacity(store.offline && !done ? 0.45 : 1)
                    .padding(.top, 22)
                Text("Hold once the money has moved between you. Shared spending after this still counts.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            } else {
                IconTile(icon: "🤝", size: 52).padding(.top, 18)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .glassCard()
    }

    /// One joint pot: nothing to settle.
    private var jointPotCard: some View {
        EmptyState(icon: "🤝", title: "Nothing to settle",
                   text: "You use one joint pot, so everything you both add lands in the same budget. Change how you split on Us two.",
                   action: (label: "Open Us two", run: { openUsTwo() }))
            .glassCard()
    }

    /// Every settle-up, newest first, each with Undo behind a confirmation.
    private func historyCard(_ L: Ledger) -> some View {
        let log = L.settleHistory
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Settled before").padding(.bottom, 4)
            if log.isEmpty {
                EmptyState(icon: "clock.arrow.circlepath", title: "No settle-ups yet",
                           text: "When one of you settles up, it shows here for both of you, with when and who marked it.")
            } else {
                ForEach(Array(log.enumerated()), id: \.element.id) { k, r in
                    SettleLogRow(record: r, ledger: L, first: k == 0, onUndo: { undoing = r })
                }
            }
            Text("You both see this list, and each entry says who marked it.")
                .font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 8)
        }
        .glassCard(padding: 18)
    }

    // MARK: Actions

    private func undoMessage(_ r: SettleRecord, _ L: Ledger) -> String {
        if abs(r.amount) < 1 { return "It leaves the history for both of you." }
        return "\(L.money.f(abs(r.amount).rounded())) shows as owed again for the \(DateKit.monthName(r.ym)) budget, and it leaves the history for both of you."
    }

    private func undo(_ r: SettleRecord) {
        store.undoSettle(r)
        if router.settleUndo?.id == r.id { router.settleUndo = nil }
        undoing = nil
    }

    /// The hold button's own undo: the settle-up just made.
    private func undoLatest() {
        guard let r = router.settleUndo else { return }
        store.undoSettle(r)
        router.settleUndo = nil
    }

    /// Back to Us two when that's where this page was opened from, else opens it.
    private func openUsTwo() {
        let p = router.path
        if p.count >= 2, p[p.count - 2] == .us {
            router.back()
        } else {
            router.open(.us)
        }
    }
}

/// One settle-up in the history: when, who paid whom how much, the budget month and who
/// marked it, with an optional Undo. Used by Settle up and Us two.
struct SettleLogRow: View {
    var record: SettleRecord
    var ledger: Ledger
    var first = false
    var onUndo: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(SettleLogRow.dayText(record.at)).font(.geist(13)).foregroundStyle(Tok.sub)
                .frame(width: 66, alignment: .leading)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(15)).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let onUndo {
                Button("Undo", action: onUndo)
                    .buttonStyle(GlowStyle(kind: .glass, compact: true))
                    .accessibilityLabel("Undo")
                    .accessibilityHint("Undoes: \(title)")
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Hairline() } }
    }

    /// "Bashar paid Eman AED 610", or "All square, nothing moved".
    private var title: String {
        let amt = abs(record.amount)
        if amt < 1 { return "All square, nothing moved" }
        let payer = record.payer
        let other: Who = payer == .b ? .a : .b
        return "\(ledger.name(payer)) paid \(ledger.name(other)) \(ledger.money.f(amt.rounded()))"
    }

    /// "December budget · Marked by Eman at 10:05"
    private var sub: String {
        let time: String = record.at.formatted(date: .omitted, time: .shortened)
        return "\(DateKit.monthName(record.ym)) budget · Marked by \(ledger.name(record.by)) at \(time)"
    }

    /// "Today", "Yesterday", "30 Nov" (with the year when it isn't this year).
    static func dayText(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        let iso = DateKit.iso(d)
        let thisYear = cal.component(.year, from: Date()) == cal.component(.year, from: d)
        return Period.dayMonth(iso) + (thisYear ? "" : " " + String(iso.prefix(4)))
    }
}
