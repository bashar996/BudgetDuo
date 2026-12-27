import SwiftUI

/// Settle up (Us two › Full view, Today's settle card), as Duo5WideSettle: who paid for shared
/// things (left half) and who owes whom with hold to settle and Undo (right half), the two
/// cards as tall as each other, then every settle-up so far with when and who marked it.
/// Folded: the same cards in one column. Offline: Duo5StatesOffline's "Settle up waits for a
/// connection" card first, and the hold is off until the connection is back.
@MainActor
struct SettleView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    /// The history row whose Undo is being confirmed.
    @State private var undoing: SettleRecord?

    var body: some View {
        if let L = store.ledger() {
            let s = L.settleUp
            Page(title: "Settle up · \(L.monthName)", cap: router.titleUnder(.settle, or: "Us two"), route: .settle, focused: true) {
                if store.offline {
                    ReportsStateCard(title: "Settle up waits for a connection",
                                     text: "So you both see the same total before any money moves.", titleSize: 16)
                        .rise(0)
                }
                if s.split {
                    if router.isWide {
                        ReportsRatioRow(ratio: 1, spacing: 14) {
                            paidCard(s, L)
                            decisionCard(s, L)
                        }
                        .rise(0)
                    } else {
                        paidCard(s, L).rise(0)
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
        let shared: [Tx] = Array(L.monthExpenses.filter { !Catalog.isPocketMoney($0.cat) }.sorted { $0.amt > $1.amt }.prefix(4))
        let barLabel = "\(L.name(.a)) \(L.money.f(pA)), \(L.name(.b)) \(L.money.f(pB)), Joint account \(L.money.f(pJ))"
        return VStack(alignment: .leading, spacing: 0) {
            Text("Who paid for shared things").font(.geist(15)).foregroundStyle(Tok.sub2)
            Text(L.money.f(pA + pB + pJ))
                .font(.geist(30, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 4)
            SetSplitBar(parts: [pA, pB, pJ])
                .padding(.top, 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(barLabel)
            HStack(alignment: .top, spacing: 0) {
                legend(L.name(.a), pA, L)
                Spacer(minLength: 8)
                legend(L.name(.b), pB, L)
                Spacer(minLength: 8)
                legend("Joint account", pJ, L)
            }
            .padding(.top, 8)
            Text("Settle up counts what you each paid from personal cards. Pocket money is left out.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            // 13pt text 14 below, the caption 16 below it; the 44pt tap area takes up the difference.
            Button { openUsTwo() } label: {
                Text("Split \(s.rule). Change it on Us two or in Settings.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint("Opens Us two")
            .padding(.top, 0.5)
            Cap("Biggest shared costs").padding(.top, 2.5)
            ForEach(shared) { t in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(t.name).font(.geist(14)).foregroundStyle(Tok.text).lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(L.money.f(t.amt)) · \(L.name(t.who))").font(.geist(14)).foregroundStyle(SetTok.soft)
                        .lineLimit(1).fixedSize()
                }
                .padding(.top, 9)
                .padding(.bottom, 10)
                .overlay(alignment: .bottom) { Rectangle().fill(SetTok.line).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
            if shared.isEmpty {
                Text("No shared spending this month yet.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 9)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard()
    }

    /// "Bashar AED 4,690": 13pt, spread across the row under the bar, wrapping when narrow.
    private func legend(_ name: String, _ v: Double, _ L: Ledger) -> some View {
        Text("\(name) \(L.money.f(v))").font(.geist(13)).foregroundStyle(SetTok.soft)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Right half, centred: who owes whom (26pt 600), what each covered, hold to settle (58pt
    /// glass pill; when done, tap it to undo) and the note under it. All square: the handshake
    /// and "You're all square" (Duo5StatesEmpty), no button.
    private func decisionCard(_ s: SettleUp, _ L: Ledger) -> some View {
        let done: Bool = router.settleUndo.map { $0.ym == L.ym } ?? false
        let amount: String = L.money.f(abs(s.owe).rounded())
        let payee: String = s.owe > 0 ? L.name(.a) : L.name(.b)
        let showHold: Bool = !s.square || done
        let sub: String = s.square && !done ? s.sub + " Settle-up fills in as you both pay for shared things." : s.sub
        return VStack(spacing: 0) {
            if !showHold {
                Text("🤝").font(.system(size: 26)).padding(.bottom, 8).accessibilityHidden(true)
            }
            Text(s.line)
                .font(.geist(26, .semibold)).tracking(em: -0.02, size: 26).foregroundStyle(Tok.text)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(sub)
                .font(.geist(15)).foregroundStyle(SetTok.soft).lineSpacing(4).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            if showHold {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled · tap to undo", done: done,
                           holdingTitle: "Keep holding", kind: .glass, full: true,
                           voiceLabel: done ? nil : "Settle \(amount) with \(payee)",
                           height: 58, fontSize: 16,
                           onConfirm: { if !store.offline { router.settle(s, ym: L.ym, store) } },
                           onUndo: { undoLatest() })
                    .disabled(store.offline && !done)
                    .opacity(store.offline && !done ? 0.45 : 1)
                    .padding(.top, 22)
                Text("Hold once the money has moved between you. Shared spending after this still counts.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassCard()
    }

    /// One joint pot: nothing to settle.
    private var jointPotCard: some View {
        ReportsStateCard(icon: "🤝", title: "Nothing to settle",
                         text: "You use one joint pot, so everything you both add lands in the same budget. Change how you split on Us two.",
                         action: (label: "Open Us two", run: { openUsTwo() }))
    }

    /// "Settled before": every settle-up, newest first, each with Undo behind a confirmation.
    private func historyCard(_ L: Ledger) -> some View {
        let log = L.settleHistory
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Settled before")
            if log.isEmpty {
                Text("No settle-ups yet. When one of you settles up, it shows here for both of you, with when and who marked it.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            } else {
                ForEach(Array(log.enumerated()), id: \.element.id) { k, r in
                    SettleLogRow(record: r, ledger: L, first: k == 0, onUndo: { undoing = r })
                }
            }
            Text("You both see this list, and each entry says who marked it.")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .glassCard()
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
        // Us two's list, or its Settle up page (folded and upright).
        let below: Route? = p.count >= 2 ? p[p.count - 2] : nil
        var fromUs: Bool = below == .us
        if case .usItem? = below { fromUs = true }
        if fromUs {
            router.back()
        } else {
            router.open(.us)
        }
    }
}

/// One settle-up in the history, as on Duo5WideSettle / Duo5MoreUstwo: the day (58pt column,
/// 13pt), who paid whom how much (14pt) and who marked it when, for which budget month (12pt),
/// 10 above and below and a hairline under it; with an optional Undo at the end.
/// Used by Settle up and Us two.
struct SettleLogRow: View {
    var record: SettleRecord
    var ledger: Ledger
    /// Kept for callers; every row has its border below, as on the boards.
    var first = false
    var onUndo: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(SettleLogRow.dayText(record.at)).font(.geist(13)).foregroundStyle(Tok.sub)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(width: 58, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(14)).foregroundStyle(Tok.text).fixedSize(horizontal: false, vertical: true)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if let onUndo {
                // A quiet link: as tall as the row's text, so the row keeps the board's height;
                // the touch area reaches 6pt past it on every side.
                Button(action: onUndo) {
                    Text("Undo").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minWidth: 44, minHeight: 36)
                        .contentShape(Rectangle().inset(by: -6))
                }
                .buttonStyle(.press)
                .accessibilityLabel("Undo")
                .accessibilityHint("Undoes: \(title)")
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(SetTok.line).frame(height: 1) }
    }

    /// "Bashar paid Eman AED 610", or "All square, nothing moved".
    private var title: String {
        let amt = abs(record.amount)
        if amt < 1 { return "All square, nothing moved" }
        let payer = record.payer
        let other: Who = payer == .b ? .a : .b
        return "\(ledger.name(payer)) paid \(ledger.name(other)) \(ledger.money.f(amt.rounded()))"
    }

    /// "Marked by Eman · November budget"; today's with the time ("Marked by Bashar at 10:05 ·
    /// December budget"), as on Duo5WideSettle. The board's "split 50 / 50" isn't kept with a
    /// settle-up, so the budget month stands in its place.
    private var sub: String {
        let by = "Marked by \(ledger.name(record.by))"
        let time: String = Calendar.current.isDateInToday(record.at)
            ? " at " + record.at.formatted(date: .omitted, time: .shortened) : ""
        return by + time + " · \(DateKit.monthName(record.ym)) budget"
    }

    /// "Today", "Yesterday", "Nov 30" (with the year when it isn't this year).
    static func dayText(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInYesterday(d) { return "Yesterday" }
        let m: Int = cal.component(.month, from: d)
        let day: Int = cal.component(.day, from: d)
        let month: String = (1...12).contains(m) ? String(DateKit.months[m - 1].prefix(3)) : ""
        let thisYear = cal.component(.year, from: Date()) == cal.component(.year, from: d)
        return "\(month) \(day)" + (thisYear ? "" : " \(cal.component(.year, from: d))")
    }
}

/// The Settle up boards' colours that have no token (Night value, Paper value).
private enum SetTok {
    /// Legend, amounts and the owe text (--k11).
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
    /// The rows' bottom border (--k9).
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.084)
    /// The split bar: the two of you as on the rail's avatars, and the joint account (--k10).
    static let parts: [Color] = [Color(hex: 0xC8F3E1), Color(hex: 0xF7C9B8),
                                 Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.3, paper: 0.92)]
}

/// Who paid, as one 14pt bar in three parts 2pt apart, the ends rounded.
private struct SetSplitBar: View {
    var parts: [Double]

    var body: some View {
        GeometryReader { g in
            let shown: [Int] = parts.indices.filter { parts[$0] > 0 }
            let total: Double = shown.reduce(0) { $0 + parts[$1] }
            let gaps: CGFloat = CGFloat(max(shown.count - 1, 0)) * 2
            let avail: CGFloat = max(0, g.size.width - gaps)
            if total <= 0 {
                Rectangle().fill(SetTok.parts[2])
            } else {
                HStack(spacing: 2) {
                    ForEach(shown, id: \.self) { i in
                        Rectangle().fill(SetTok.parts[min(i, SetTok.parts.count - 1)])
                            .frame(width: avail * CGFloat(parts[i] / total))
                    }
                }
            }
        }
        .frame(height: 14)
        .clipShape(Capsule())
    }
}
