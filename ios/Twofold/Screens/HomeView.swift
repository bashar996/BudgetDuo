import SwiftUI
import UIKit

/// Today. Open Duo (Duo5Home): the coins, numbers and Log spending are the still scene on the
/// left half (OverviewScene, below); this view is the right half's cards, scrolling on their
/// own: Just in (Today26, when something needs an answer), settle up (hold to settle), Spent
/// today, Coming up (hold to pay), This month and Insights, with Start here and the invite on top
/// until they're done, on the money date its card first (Date25) and on payday the payday card
/// (Pay26). Folded and ordinary iPhones (Cover5, the slim rail on the right) and upright: the room
/// with the coins, Safe today (Safe25) and Log spending, the next bill (hold to pay), then the
/// same cards in one column.
@MainActor
struct TodayView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    /// Bills paid from this screen, kept in the list (as "Paid", tap to undo) until you leave.
    @State private var justPaid: Set<String> = []
    /// The settle-up recorded from this screen (tap the done button to undo).
    @State private var settled: SettleRecord?

    var body: some View {
        if let L = store.ledger() {
            page(L)
                // The money date reminder follows the household's day and time on this phone
                // (only once notifications are allowed; it never asks here).
                .task(id: "\(MoneyDate.weekday(L.household))-\(MoneyDate.minute(L.household))") {
                    await MoneyDateReminder.refresh(L.household)
                }
                // The payday reminder follows the household's payday (Pay26), the same way.
                .task(id: "payday-\(Payday.day(L.household))-\(Payday.hasPay(L.household))-\(PaydayReminder.stamp(L))") {
                    await PaydayReminder.refresh(L)
                }
        }
    }

    private var other: Who { store.me == .a ? .b : .a }

    @ViewBuilder private func page(_ L: Ledger) -> some View {
        if halfPane {
            // Duo5Home's right section: 18 from the top, 16 on the left, 8 before the rail,
            // cards 14 apart.
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    monthJarCard(L)
                    setupCards(L)
                    cards(L, folded: false)
                }
                .padding(.leading, 16).padding(.trailing, 8).padding(.top, 18).padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .pageBackground()
            .foregroundStyle(Tok.text)
            .toolbar(.hidden, for: .navigationBar)
        } else {
            folded(L)
        }
    }

    // MARK: Folded (Cover5)

    /// The cover's 466×678 board (the whole screen, the rail's strip included), scaled to the
    /// screen's width; vertical positions follow the same scale, kept between 0.8 and 1.1 so
    /// nothing crowds or drifts apart. With the rail (Cover5) the page is the screen less the
    /// rail's 72pt, and the room runs on behind the rail. Ordinary iPhones (no rail) get the
    /// earlier, symmetric cover across the full width. The Duo held upright (fix 33i, Safe25Up's
    /// 626×900 board, scaled to the width) has the taller room, 24pt sides and the 260 × 56
    /// Log spending.
    private func folded(_ L: Ledger) -> some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let screen: CGFloat = w + (railShown ? ShellRail.foldedReserve : 0)
            let top: CGFloat = g.safeAreaInsets.top
            let sx: CGFloat = screen / 466
            let sy: CGFloat = min(1.1, max(0.8, sx))
            let upright: Bool = !railShown && w >= ShellPosture.uprightWidth
            let side: CGFloat = upright ? 24 : 16
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TodayCover(L: L, width: w, sx: sx, sy: sy, rail: railShown, upright: upright)
                    VStack(alignment: .leading, spacing: 14) {
                        nextBill(L)
                        monthJarCard(L)
                        setupCards(L)
                        cards(L, folded: true)
                    }
                    // Cover5: the card from 16 to 80 off the right edge (8 before the rail);
                    // Safe25Up: 24 from each side.
                    .padding(.leading, side)
                    .padding(.trailing, railShown ? 8 : side)
                }
                .padding(.bottom, 24 + barInset)
                .background(alignment: .topLeading) {
                    backdrop(screen: screen, top: top, sy: sy, upright: upright)
                }
            }
            .scrollIndicators(.hidden)
            // The room carries on behind the rail (the scroll view would cut it at the page's edge).
            .scrollClipDisabled(railShown)
            .background(Tok.bg.ignoresSafeArea())
        }
        // The scroll view reaches up under the status bar (it still insets its content by it),
        // so the room carries on behind the clock.
        .ignoresSafeArea(.container, edges: .top)
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// The room behind the cover. Upright on the Duo, Safe25Up's board (its 44pt status bar
    /// lined up with the top of the safe area) at the page's width.
    @ViewBuilder
    private func backdrop(screen: CGFloat, top: CGFloat, sy: CGFloat, upright: Bool) -> some View {
        if upright {
            let s: CGFloat = TodayCover.uprightScale(screen)
            let lead: CGFloat = max(0, top - 44 * s)
            TodayBackdrop(kind: .upright, lead: lead)
                .frame(width: screen, height: 900 * s + lead)
                .offset(y: -top)
        } else {
            TodayBackdrop(kind: railShown ? .coverRail : .cover, lead: top)
                .frame(width: screen, height: 678 * sy + top)
                .offset(y: -top)
        }
    }

    /// The next bill on the cover: date tile, name, "Next bill · AED 33", Hold to pay.
    @ViewBuilder private func nextBill(_ L: Ledger) -> some View {
        if let b = upcoming(L).first {
            let late: Bool = !b.isPaid && L.isLate(b.bill, due: b.due)
            let amt: String = L.money.f(b.planned)
            let sub: String = b.isPaid ? "Paid · \(amt)" : late ? "Overdue · \(amt)" : "Next bill · \(amt)"
            HStack(spacing: 12) {
                HStack(spacing: 12) {
                    TodayDateTile(day: b.dueDay, month: b.monthShort, hot: late)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.bill.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                        Text(sub).font(.geist(12)).foregroundStyle(late ? Tok.hot : Tok.sub).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                payButton(b, L, title: "Hold to pay", minWidth: 100)
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .glassCard(padding: 0, radius: 28)
            .rise(0)
        }
    }

    // MARK: Cards

    /// Month in a jar (Month27Today): the first 3 days of a budget month, the month that just
    /// ended, until its page is opened on this phone (`MonthJarSeen`). No notification.
    @ViewBuilder private func monthJarCard(_ L: Ledger) -> some View {
        if L.dayIndex <= 3 {
            let key: String = MonthJarBuilder.lastFinished(household: L.household, today: L.todayIso)
            if !MonthJarSeen.isOpened(key),
               let jar = MonthJarBuilder.build(key: key, household: L.household, tx: L.tx, today: L.todayIso, billCat: L.parentsBillCat) {
                TodayMonthJarCard(title: jar.title) {
                    router.open(.monthJar(key))
                    MonthJarSeen.mark(key)
                }
                .rise(0)
            }
        }
    }

    /// Invite (partner not joined) and Start here, at the top until they're done.
    @ViewBuilder private func setupCards(_ L: Ledger) -> some View {
        if store.awaitingPartner {
            TodayInviteCard(name: L.name(other), code: store.householdId).rise(0)
        }
        if !L.setupDone {
            TodayStartHere(L: L).rise(0)
        }
    }

    /// The board's order: settle up, Spent today, Coming up, Insights. This month (a summary
    /// the board has no card for) sits before Insights, which talk about the same month. On
    /// the money date the money date's card comes first.
    @ViewBuilder private func cards(_ L: Ledger, folded: Bool) -> some View {
        // Just in (Today26Duo): what it asks; only when something needs an answer
        // (JustInScreens.swift).
        TodayJustInCard(L: L).rise(0)
        // The money date (Date25), on the day: first, with Start.
        if MoneyDate.isDay(L.todayIso, L.household) { TodayMoneyDateCard(L: L).rise(0) }
        // Payday (Pay26), on the day only: pour the pay into the jars.
        if Payday.isDay(L.todayIso, L.household) { TodayPaydayCard(L: L).rise(0) }
        if L.settleUp.split { settleCard(L).rise(1) }
        spentToday(L).rise(2)
        comingUp(L, skipFirst: folded).rise(3)
        thisMonth(L).rise(4)
        if L.household.coachTips ?? true {
            let tips = L.coachTips
            if !tips.isEmpty { TodayInsights(tips: tips).rise(5) }
        }
    }

    // Settle up

    private func isSettled(_ L: Ledger) -> Bool {
        guard let r = settled else { return false }
        return router.settleUndo?.id == r.id || L.settleHistory.contains { $0.id == r.id }
    }

    /// The two of you, "Bashar owes Eman AED 245" (18 semibold), what each covered (15, 1.4
    /// line height), Hold to settle, Open settle-up. Card padding 20.
    private func settleCard(_ L: Ledger) -> some View {
        let s = L.settleUp
        let done = isSettled(L)
        let amount: String = L.money.f(abs(s.owe).rounded())
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                TodayPair(nameA: L.household.nameA, nameB: L.household.nameB)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.line).font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(s.sub).font(.geist(15)).lineSpacing(2).foregroundStyle(TodayTok.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if store.offline && !done {
                Text("Settle up waits for a connection, so you both see the same total before any money moves.")
                    .font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 16)
                    .fixedSize(horizontal: false, vertical: true)
            } else if !s.square || done {
                HoldButton("Hold to settle \(amount)", doneTitle: "Settled · tap to undo", done: done, full: true, pulse: !done,
                           onConfirm: { settle(s, L) }, onUndo: { undoSettle() })
                    .padding(.top, 16)
            }
            link("Open settle-up", top: 4) { router.open(.settle) }
        }
        .glassCard(padding: 20, radius: 34)
    }

    private func settle(_ s: SettleUp, _ L: Ledger) {
        guard !s.square else { return }
        router.settle(s, ym: L.ym, store)
        settled = router.settleUndo
    }

    private func undoSettle() {
        guard let r = settled else { return }
        store.undoSettle(r)
        if router.settleUndo?.id == r.id { router.settleUndo = nil }
        settled = nil
    }

    // Spent today

    /// Fix28Today: "Spent today ›" (15, soft; opens Reports), the day's total 40/600 without
    /// AED, then each entry: a 38pt soft tile, the name with a lime-to-cyan bar under it as long
    /// as its share of the biggest one, and the amount on the right in one column in the text
    /// colour. See all entries stays.
    private func spentToday(_ L: Ledger) -> some View {
        let today: [Tx] = L.tx.filter { $0.date == L.todayIso }
        let spent: Double = today.filter { $0.type == .expense }.reduce(0) { $0 + $1.amt }
        let shown: [Tx] = Array(today.prefix(8))
        let top: Double = max(shown.map(\.amt).max() ?? 1, 0.01)
        let earlier: [Tx] = today.isEmpty ? Array(L.monthTx.prefix(3)) : []
        let count: String = "\(today.count) entr\(today.count == 1 ? "y" : "ies")"
        return VStack(alignment: .leading, spacing: 0) {
            Button { router.open(.reports) } label: {
                HStack(spacing: 4) {
                    Text("Spent today").font(.geist(15))
                    TodayChevron().stroke(style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        .frame(width: 12, height: 12)
                }
                .foregroundStyle(Tok.sub2)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .padding(.vertical, -10)
            .accessibilityHint("Opens Reports")
            Text(L.money.num(spent)).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40).foregroundStyle(Tok.text)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.top, 8).padding(.bottom, 8)
                .accessibilityLabel("Spent today, \(L.money.f(spent)), \(count)")
            if today.isEmpty {
                EmptyState(icon: "🧾", title: "Nothing logged today",
                           text: "Your entries show here as you log them, newest first.",
                           action: (label: "Log spending", run: { router.add(store, L) }))
                if !earlier.isEmpty {
                    Cap("Earlier this month").padding(.top, 4)
                    ForEach(Array(earlier.enumerated()), id: \.element.id) { i, t in
                        EntryButton(tx: t, ledger: L, first: i == 0)
                    }
                }
            } else {
                ForEach(shown) { t in
                    TodaySpentRow(tx: t, L: L, share: t.amt / top)
                }
            }
            link("See all entries", top: 2) { router.open(.activity(account: nil)) }
        }
        .padding(.top, 18).padding(.horizontal, 20).padding(.bottom, 8)
        .glassCard(padding: 0, radius: 34)
    }

    // Coming up

    /// Bills still to pay this month, plus the ones paid from this screen (shown as Paid).
    private func upcoming(_ L: Ledger) -> [BillRow] {
        L.billRows.filter { !$0.isPaid || justPaid.contains($0.id) }
    }

    /// "Coming up", then up to three bills 12 apart: date tile, name, "In 2 days · AED 33",
    /// Pay (hold). Folded, the first one is already on the cover, so this lists the ones after it.
    private func comingUp(_ L: Ledger, skipFirst: Bool) -> some View {
        let all: [BillRow] = upcoming(L)
        let rows: [BillRow] = Array((skipFirst ? Array(all.dropFirst()) : all).prefix(3))
        return VStack(alignment: .leading, spacing: 0) {
            TodayTitle(text: "Coming up")
            if L.bills.isEmpty {
                EmptyState(icon: "📅", title: "No bills yet",
                           text: "Add rent, phone and subscriptions once, and Twofold reminds you before each one is due.",
                           action: (label: "Add a bill", run: { router.form = .bill(nil) }))
            } else if rows.isEmpty {
                Text(all.isEmpty ? "Every bill for this month is paid." : "Nothing else due this month.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
                    .padding(.top, 12)
            } else {
                ForEach(rows) { b in
                    billRow(b, L).padding(.top, 12)
                }
            }
            if !L.bills.isEmpty {
                link("All bills") { router.openBills() }
            }
        }
        .glassCard(padding: 22, radius: 34)
    }

    private func billRow(_ b: BillRow, _ L: Ledger) -> some View {
        let late = !b.isPaid && L.isLate(b.bill, due: b.due)
        return HStack(spacing: 12) {
            HStack(spacing: 12) {
                TodayDateTile(day: b.dueDay, month: b.monthShort, hot: late)
                VStack(alignment: .leading, spacing: 2) {
                    Text(b.bill.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                    Text(billNote(b, L)).font(.geist(12)).foregroundStyle(late ? Tok.hot : Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            payButton(b, L, title: "Pay", minWidth: 92)
        }
    }

    /// "In 2 days · AED 33" (the board's wording), "Due today", "Overdue", "Paid".
    private func billNote(_ b: BillRow, _ L: Ledger) -> String {
        let amt = L.money.f(b.planned)
        if b.isPaid { return "Paid · \(amt)" }
        // Your parents' rent, paid any day of its window (`Ledger.payBy`).
        if L.payBy(b.bill, due: b.due) != b.due { return "\(L.billStatus(b)) · \(amt)" }
        let n = L.daysUntil(b.due)
        let when: String = n < 0 ? "Overdue" : n == 0 ? "Due today" : n == 1 ? "Tomorrow" : "In \(n) days"
        return "\(when) · \(amt)"
    }

    /// Hold to pay; once paid it reads "Paid" and a tap undoes it. At least `minWidth` wide
    /// (92 in the list, 100 on the cover), growing for "Keep holding".
    private func payButton(_ b: BillRow, _ L: Ledger, title: String, minWidth: CGFloat) -> some View {
        HoldButton(title, doneTitle: "Paid", done: b.isPaid, holdingTitle: "Keep holding", compact: true, full: true,
                   voiceLabel: b.bill.name, onConfirm: { pay(b, L) }, onUndo: { unpay(b, L) })
            .frame(minWidth: minWidth)
            .fixedSize(horizontal: true, vertical: false)
    }

    /// Fix28Undo: paying and un-paying both show the one Undo bar (`BillPayKit`).
    private func pay(_ b: BillRow, _ L: Ledger) {
        guard !b.isPaid else { return }
        justPaid.insert(b.id)
        BillPayKit.pay(b, L, store, router)
    }

    private func unpay(_ b: BillRow, _ L: Ledger) {
        guard b.isPaid else { return }
        BillPayKit.unpay(b, L, store, router)
    }

    // The month (Fix28Today): "December so far ›" with "of 7,000" on the right, what's been
    // spent 40/600, a 6pt bar, then three blocks (up to 96 high, each as tall as that person's
    // spending: mint, lilac, mint to lilac) with the figure inside and the name under. Counted
    // from the spending jars (`SpendingJars`), the same as Safe today's Month and Spent and
    // Budget's top card, so left + spent is the jars' limit. Fix28: no daily amount here; Safe
    // today is the one daily amount in the app. The used-up sentence stays.

    private func thisMonth(_ L: Ledger) -> some View {
        let m = L.money
        let total: Double = SpendingJars.total(L)
        let spent: Double = SpendingJars.spent(L)
        let ratio: Double = spent / max(total, 1)
        let over: Bool = total > 0 && spent > total + 0.5
        var by: [Who: Double] = [:]
        for w in Who.allCases { by[w] = SpendingJars.spent(L, by: w) }
        let most: Double = max(by.values.max() ?? 0, 0.01)
        let usedUp: String? = L.safeToSpend <= 0 && L.totalLimit > 0 ? "Budgets are used up for now. Bills are still covered." : nil
        let spoken: String = Who.allCases.map { (w: Who) -> String in L.name(w) + " " + m.f(by[w] ?? 0) }.joined(separator: ", ")
        let aria: String = "\(L.monthName) so far: \(m.f(spent)) spent of \(m.f(total)) in the spending jars. " + spoken
            + (usedUp.map { ". " + $0 } ?? "")
        return Button { router.open(.reports) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HStack(spacing: 4) {
                        Text("\(L.monthName) so far").font(.geist(15)).lineLimit(1)
                        TodayChevron().stroke(style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                            .frame(width: 12, height: 12)
                    }
                    Spacer(minLength: 8)
                    Text("of " + m.num(total)).font(.geist(15)).lineLimit(1).monospacedDigit()
                }
                .foregroundStyle(Tok.sub2)
                Text(m.num(spent)).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                    .foregroundStyle(over ? Tok.hot : Tok.text)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .padding(.top, 8)
                GlowBar(ratio: min(1, ratio), hot: over).padding(.top, 14)
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Who.allCases) { (w: Who) in
                        let amt: Double = by[w] ?? 0
                        TodayWhoBlock(who: w, figure: m.num(amt), share: amt / most)
                    }
                }
                .frame(height: 96, alignment: .bottom)
                .padding(.top, 16)
                HStack(spacing: 10) {
                    ForEach(Who.allCases) { (w: Who) in
                        Text(L.name(w)).font(.geist(12)).foregroundStyle(Tok.sub)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 8)
                if let usedUp {
                    Text(usedUp).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 12)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 18).padding(.horizontal, 20)
            .glassCard(padding: 0, radius: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens Reports")
    }

    /// A card's link: 14pt in the caption colour, centred, 44 tall.
    private func link(_ title: String, top: CGFloat = 6, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.geist(14)).foregroundStyle(Tok.cap)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .padding(.top, top)
    }
}

// MARK: - Small parts

/// Colours from the board with no token.
private enum TodayTok {
    /// Body text in the settle card (k23).
    static let body = Color.dyn(0xBAC3BE, 0x46504A)
    /// A bill's date tile (k27 / cover k20).
    static let tile = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.07, paper: 0.53)
}

/// The boards' pastel tiles, solid (the same pick as `Tok.pastel`).
private enum TodayPastel {
    static let hex: [UInt32] = [0xBDEFD9, 0xF3E9C6, 0xF7E08A, 0xF7C9B8, 0xF5A0A4, 0xC8F3E1, 0xD7C6FF, 0x8FE3F0]
    static func color(_ key: String) -> Color {
        let h = key.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffff }
        return Color(hex: hex[h % hex.count])
    }
}

/// Month27Today's card: a small full jar (62 × 78), "December in a jar" (19/600) over "The lid
/// is on" (14, soft), the chevron; 14 × 18 inside.
private struct TodayMonthJarCard: View {
    var title: String
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 16) {
                TodayJarIcon()
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.geist(19, .semibold)).tracking(em: -0.015, size: 19)
                        .foregroundStyle(Tok.text)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Text("The lid is on").font(.geist(14)).foregroundStyle(Tok.text.opacity(0.72))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 18, weight: 2.2)
                    .foregroundStyle(Tok.text).opacity(0.7)
            }
            .padding(.vertical, 14).padding(.horizontal, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground() }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) is ready. The lid is on")
        .accessibilityHint("Opens the month in a jar")
        .accessibilityAddTraits(.isButton)
    }
}

/// The card's jar (the board's 62 × 78 drawing): the lilac lid, the glass, and the sand to the
/// top: bills at the bottom, then the six tones in wavy bands.
private struct TodayJarIcon: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let edge: Color = scheme == .light ? Color(hex: 0x6E7C75) : Color(hex: 0xDDE8E3)
        Canvas { ctx, size in
            let k: CGFloat = min(size.width / 62, size.height / 78)
            ctx.scaleBy(x: k, y: k)
            let glass: Path = TodayJarIcon.glass()
            var inside = ctx
            inside.clip(to: glass)
            inside.fill(Path(CGRect(x: 0, y: 22, width: 62, height: 56)), with: .color(MonthJarInk.sand(5)))
            // (top of the band, the wave's lift, the tone): the board's five bands over the cream.
            let bands: [(CGFloat, CGFloat, Int)] = [(27, -4, 4), (32, 4, 3), (37, -4, 2), (42, 4, 1), (47, -4, 0)]
            for b in bands {
                inside.fill(TodayJarIcon.band(top: b.0, lift: b.1), with: .color(MonthJarInk.sand(b.2)))
            }
            inside.fill(TodayJarIcon.band(top: 58, lift: 3), with: .color(MonthJarInk.bills))
            ctx.stroke(glass, with: .color(edge), lineWidth: 2)
            var shine = Path()
            shine.move(to: CGPoint(x: 10, y: 28))
            shine.addLine(to: CGPoint(x: 10, y: 58))
            ctx.stroke(shine, with: .color(Color.white.opacity(0.7)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            let lid = Path(roundedRect: CGRect(x: 9, y: 4, width: 44, height: 13), cornerRadius: 5)
            ctx.fill(lid, with: .color(Color(hex: 0xC9A8F7)))
        }
        .frame(width: 62, height: 78)
        .accessibilityHidden(true)
    }

    /// "M14 16H48A10 10 0 0 1 58 26V60A14 14 0 0 1 44 74H18A14 14 0 0 1 4 60V26A10 10 0 0 1 14 16Z"
    static func glass() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 14, y: 16))
        p.addLine(to: CGPoint(x: 48, y: 16))
        p.addArc(tangent1End: CGPoint(x: 58, y: 16), tangent2End: CGPoint(x: 58, y: 26), radius: 10)
        p.addLine(to: CGPoint(x: 58, y: 60))
        p.addArc(tangent1End: CGPoint(x: 58, y: 74), tangent2End: CGPoint(x: 44, y: 74), radius: 14)
        p.addLine(to: CGPoint(x: 18, y: 74))
        p.addArc(tangent1End: CGPoint(x: 4, y: 74), tangent2End: CGPoint(x: 4, y: 60), radius: 14)
        p.addLine(to: CGPoint(x: 4, y: 26))
        p.addArc(tangent1End: CGPoint(x: 4, y: 16), tangent2End: CGPoint(x: 14, y: 16), radius: 10)
        p.closeSubpath()
        return p
    }

    /// "M0 top q15 lift 31 0 t31 0 V78 H0 Z": a wavy top down to the bottom.
    static func band(top: CGFloat, lift: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: top))
        p.addQuadCurve(to: CGPoint(x: 31, y: top), control: CGPoint(x: 15, y: top + lift))
        p.addQuadCurve(to: CGPoint(x: 62, y: top), control: CGPoint(x: 47, y: top - lift))
        p.addLine(to: CGPoint(x: 62, y: 78))
        p.addLine(to: CGPoint(x: 0, y: 78))
        p.closeSubpath()
        return p
    }
}

/// A card's heading as on the board: 16pt in the soft colour (not a caption).
private struct TodayTitle: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(16)).foregroundStyle(Tok.sub2).accessibilityAddTraits(.isHeader)
    }
}

/// `M9 5l7 7-7 7` (24pt grid).
struct TodayChevron: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = min(rect.width, rect.height) / 24
        let ox = rect.minX + (rect.width - 24 * s) / 2, oy = rect.minY + (rect.height - 24 * s) / 2
        p.move(to: CGPoint(x: ox + 9 * s, y: oy + 5 * s))
        p.addLine(to: CGPoint(x: ox + 16 * s, y: oy + 12 * s))
        p.addLine(to: CGPoint(x: ox + 9 * s, y: oy + 19 * s))
        return p
    }
}

/// `M12 5v14M5 12h14` (24pt grid).
private struct TodayPlus: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = min(rect.width, rect.height) / 24
        let ox = rect.minX + (rect.width - 24 * s) / 2, oy = rect.minY + (rect.height - 24 * s) / 2
        p.move(to: CGPoint(x: ox + 12 * s, y: oy + 5 * s)); p.addLine(to: CGPoint(x: ox + 12 * s, y: oy + 19 * s))
        p.move(to: CGPoint(x: ox + 5 * s, y: oy + 12 * s)); p.addLine(to: CGPoint(x: ox + 19 * s, y: oy + 12 * s))
        return p
    }
}

/// Log spending as on the boards: the lit pill with the board's plus, and no other icon. Duo: 56 tall, at least 250 wide, 17pt. Cover: 52 tall, at least 230, 16pt.
/// Pulses until something is logged today.
@MainActor
private struct TodayLogButton: View {
    var L: Ledger
    var large: Bool
    /// The pill's least width; nil: 250 (large) or 230. Safe25Up: 260.
    var minWidth: CGFloat? = nil
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let nothingToday = !L.tx.contains { $0.date == L.todayIso }
        let stroke = StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
        Button { router.add(store, L) } label: {
            HStack(spacing: 10) {
                TodayPlus().stroke(style: stroke).frame(width: large ? 18 : 16, height: large ? 18 : 16)
                Text("Log spending").font(.geist(large ? 17 : 16, .semibold))
            }
            // Width and height less the pill's own 26pt sides.
            .frame(minWidth: (minWidth ?? (large ? 250 : 230)) - 52, minHeight: large ? 56 : 52)
        }
        .buttonStyle(GlowStyle(kind: .primary))
        .glowPulse(nothingToday)
        .fixedSize()
        .accessibilityLabel("Log spending")
    }
}

/// A bill's day and month in a 42pt tile (13 corner): day 15 semibold, month 9 in the caption colour.
private struct TodayDateTile: View {
    var day: Int
    var month: String
    var hot = false
    var body: some View {
        VStack(spacing: 2) {
            Text("\(day)").font(.geist(15, .semibold)).foregroundStyle(hot ? Tok.hot : Tok.text)
            Text(month.uppercased()).font(.geist(9, .semibold)).foregroundStyle(hot ? Tok.hot : Tok.cap)
        }
        .frame(width: 42, height: 42)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(TodayTok.tile))
        .accessibilityHidden(true)
    }
}

/// The two of you in the settle card: 32pt initials in a 46pt box, the second at the bottom
/// right, ringed in the card colour.
private struct TodayPair: View {
    var nameA: String
    var nameB: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            initial(nameA, Color(hex: 0xC8F3E1))
            initial(nameB, Color(hex: 0xF7C9B8))
                .overlay(Circle().strokeBorder(Color.dyn(0x1B201E, 0xF4F2EA), lineWidth: 2))
                .offset(x: 14, y: 14)
        }
        .frame(width: 46, height: 46, alignment: .topLeading)
    }

    private func initial(_ name: String, _ color: Color) -> some View {
        Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
            .font(.custom(GeistWeight.semibold.rawValue, fixedSize: 13))
            .foregroundStyle(Color(hex: 0x08110D))
            .frame(width: 32, height: 32)
            .background(Circle().fill(color))
    }
}

/// One of today's entries (Fix28Today ".ent"): a 38pt soft tile, the name (15) with a
/// lime-to-cyan bar under it as long as its share of the biggest entry, and the amount (14/500,
/// no AED) on the right in one column, in the text colour (an income keeps its "+"). Tap to
/// edit; touch and hold for Edit and Delete (with Undo).
@MainActor
private struct TodaySpentRow: View {
    var tx: Tx
    var L: Ledger
    var share: Double
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    private var icon: String {
        tx.type == .transfer ? Catalog.emoji("transfer") : tx.type == .income ? Catalog.emoji("income") : Catalog.emoji(tx.cat)
    }

    private var amount: String {
        (tx.type == .income ? "+" : "") + L.money.num(tx.amt)
    }

    var body: some View {
        let pending = store.pendingTx.contains(tx.id)
        let width: CGFloat = CGFloat(min(0.92, max(0, share)))
        Button { router.edit(tx) } label: {
            HStack(spacing: 12) {
                Text(icon).font(.system(size: 18))
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(TodayPastel.color(tx.cat)))
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text(tx.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                        if pending {
                            // Fix 33k: the cloud, as on Activity's rows.
                            Text("☁️ waiting to sync").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                        }
                    }
                    GeometryReader { g in
                        GrowFill(ratio: 1, style: Tok.accentGradient)
                            .frame(width: max(6, g.size.width * width), height: 6)
                    }
                    .frame(height: 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(amount).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                    .monospacedDigit()
                    .lineLimit(1).fixedSize()
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button { router.edit(tx) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { router.delete(tx, store) } label: { Label("Delete", systemImage: "trash") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tx.name), \(L.money.f(tx.amt))" + (pending ? ", waiting to sync" : ""))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Double-tap to edit")
    }
}

/// The month card's block for one of you (Fix28Today ".mb"): as tall as that person's share
/// of the biggest spender's (96 at most, never too short for its figure), 18 corners, mint for
/// the first, lilac for the second, mint to lilac for Joint; the figure (15/600, dark) inside
/// at the bottom. The name sits under it (the card draws it). VoiceOver reads the card.
private struct TodayWhoBlock: View {
    var who: Who
    var figure: String
    var share: Double

    private var fill: LinearGradient {
        switch who {
        case .a: return LinearGradient(colors: [Color(hex: 0xC8F3E1), Color(hex: 0x9FE8CF)], startPoint: .top, endPoint: .bottom)
        case .b: return LinearGradient(colors: [Color(hex: 0xEFD9FB), Color(hex: 0xDDB0F5)], startPoint: .top, endPoint: .bottom)
        case .joint: return LinearGradient(colors: [Color(hex: 0x9FE8CF), Color(hex: 0xDDB0F5)], startPoint: .leading, endPoint: .trailing)
        }
    }

    var body: some View {
        let low: CGFloat = 40
        let h: CGFloat = low + (96 - low) * CGFloat(min(1, max(0, share)))
        Text(figure).font(.custom(GeistWeight.semibold.rawValue, fixedSize: 15))
            .monospacedDigit()
            .foregroundStyle(Color(hex: 0x14231C))
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 6).padding(.bottom, 8)
            .frame(maxWidth: .infinity, minHeight: h, maxHeight: h, alignment: .bottom)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(fill))
            .accessibilityHidden(true)
    }
}

/// "Insights": the coach tips (Settings → Coach tips) as plain paragraphs, 15pt, 1.45 line height.
private struct TodayInsights: View {
    var tips: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TodayTitle(text: "Insights")
            ForEach(Array(tips.enumerated()), id: \.offset) { i, t in
                Text(t).font(.geist(15)).lineSpacing(3).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, i == 0 ? 8 : 10)
                    .accessibilityLabel("Tip \(i + 1): \(t)")
            }
        }
        .glassCard(padding: 22, radius: 34)
    }
}

/// Shown until the partner has joined: the invite code with Copy and Share (the board's card
/// look: a 16pt heading, then the code).
@MainActor
private struct TodayInviteCard: View {
    var name: String
    var code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TodayTitle(text: "Waiting for \(name)")
            Text("Invite code").font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 10)
            Text(code).font(.geist(26, .semibold)).tracking(4).foregroundStyle(Tok.text)
                .textSelection(.enabled)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityLabel("Invite code \(code)")
            Text("Until \(name) joins, what you add is yours alone. They install Twofold, create an account and choose “Join with a code”.")
                .font(.geist(15)).lineSpacing(2).foregroundStyle(TodayTok.body).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                GlowButton(copied ? "Copied" : "Copy code", icon: copied ? "checkmark" : "doc.on.doc", kind: .primary, compact: true) {
                    UIPasteboard.general.string = code
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        copied = false
                    }
                }
                ShareLink(item: "Join our budget on Twofold with this code: \(code)") {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(GlowStyle(kind: .glass, compact: true))
            }
            .padding(.top, 14)
        }
        .glassCard(padding: 22, radius: 34)
    }
}

/// The empty-start checklist; each step ticks itself off.
@MainActor
private struct TodayStartHere: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let steps = L.setupSteps
        let doneCount = steps.filter(\.done).count
        VStack(alignment: .leading, spacing: 0) {
            TodayTitle(text: "Start here")
            Text("\(doneCount) of \(steps.count) done").font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 2).padding(.bottom, 6)
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                Button { go(i) } label: { stepRow(s.title, done: s.done, first: i == 0) }
                    .buttonStyle(.press)
                    .accessibilityLabel(s.title)
                    .accessibilityValue(s.done ? "Done" : "Not done")
            }
        }
        .glassCard(padding: 22, radius: 34)
    }

    private func stepRow(_ title: String, done: Bool, first: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(done ? AnyShapeStyle(Tok.accentGradient) : AnyShapeStyle(Color.clear))
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(done ? Color.clear : Tok.stroke, lineWidth: 1.5)
                if done {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Tok.onLit)
                }
            }
            .frame(width: 24, height: 24)
            Text(title).font(.geist(15)).foregroundStyle(done ? Tok.sub : Tok.text).strikethrough(done)
                .frame(maxWidth: .infinity, alignment: .leading)
            TodayChevron().stroke(Tok.sub, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                .frame(width: 14, height: 14)
                .opacity(done ? 0 : 1)
        }
        .frame(minHeight: 50)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .contentShape(Rectangle())
    }

    private func go(_ i: Int) {
        switch i {
        case 0: router.form = .account(nil)
        case 1: router.form = .pay(store.me)
        case 2: router.select(.budget)
        default:
            if L.accounts.isEmpty { router.form = .account(nil) } else { router.add(store, L) }
        }
    }
}

// MARK: - Folded: the cover

/// The top of folded Today (Cover5 with Safe25Fold / Safe25Up; positions scaled by `sx` across
/// and `sy` down): the two-ring mark, "Today" 20 semibold, "Saturday, Dec 12 · 19 days left",
/// the streak in a glass pill; the coins on their pedestal; Safe today (`SafeTodaySlot`) from
/// 312; Log spending 16 under it, then 20 before the next bill's card. The room itself is drawn
/// behind the scroll content (TodayBackdrop). With the rail the room is 400 of the 466 (coins
/// centred at 200), Safe today and Log spending are centred in the 394 left of the rail and the
/// header ends 84 from the right; without it (upright) everything is centred in the page.
/// The Duo held upright (fix 33i) follows Safe25Up instead (626 wide, its 44pt status bar at the
/// top of the safe area, scaled to the width): the header 8 down and 24 in from each side, the
/// coins centred at 278, Safe today from 448 (486 wide), Log spending 260 × 56 16 under it, the
/// next bill's card 14 under that.
@MainActor
private struct TodayCover: View {
    var L: Ledger
    /// The page's width (the screen less the rail's strip, when it shows).
    var width: CGFloat
    var sx: CGFloat
    var sy: CGFloat
    var rail: Bool
    /// The Duo held upright: Safe25Up's taller scene.
    var upright = false
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    /// Safe25Up's 626pt board to the page's width.
    static func uprightScale(_ width: CGFloat) -> CGFloat { min(1.15, max(0.85, width / 626)) }

    var body: some View {
        let w = width
        let k = min(sx, sy)
        let s: CGFloat = TodayCover.uprightScale(w)
        // Safe25Up's y (status bar included) on the page.
        let uy = { (y: CGFloat) -> CGFloat in (y - 44) * s }
        // Where the coins stand, and the band the numbers and Log spending centre in.
        let coinX: CGFloat = rail ? 200 * sx : w / 2
        let band: CGFloat = rail ? 394 * sx : w
        // Safe25Fold: the block runs 20 in from the left to 16 before the band's end; the
        // cover and Safe25Up: a centred column about 486 wide.
        let column: CGFloat = upright ? min(w - 48, 486 * s) : min(w - 40, 486)
        let safeWidth: CGFloat = rail ? max(0, band - 36) : max(0, column)
        let glow: CGSize = upright ? CGSize(width: 236 * s, height: 71 * s) : CGSize(width: 192 * k, height: 58 * k)
        let shade: CGSize = upright ? CGSize(width: 165 * s, height: 17 * s) : CGSize(width: 134 * k, height: 13 * k)
        let pair: CGFloat = upright ? 283 * s : 230 * k
        let glowY: CGFloat = upright ? uy(324.5) : 289 * sy
        let shadeY: CGFloat = upright ? uy(340.5) : 300.5 * sy
        let pairY: CGFloat = upright ? uy(278.5) : 250.5 * sy
        let sceneH: CGFloat = upright ? uy(448) : 312 * sy
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                TodayCoinGlow()
                    .frame(width: glow.width, height: glow.height)
                    .position(x: coinX, y: glowY)
                TodayCoinShadow()
                    .frame(width: shade.width, height: shade.height)
                    .position(x: coinX, y: shadeY)
                CoinPair(width: pair)
                    .position(x: coinX, y: pairY)
                header
                    .padding(.leading, upright ? 24 : 22)
                    .padding(.trailing, rail ? 12 : (upright ? 24 : 22))
                    .padding(.top, upright ? 8 : 20)
                    .frame(width: w, alignment: .leading)
            }
            .frame(width: w, height: sceneH, alignment: .topLeading)
            // Safe today (Safe25), then Log spending 16 under it; the next bill's card follows.
            SafeTodaySlot(L: L)
                .frame(width: safeWidth)
                .frame(width: band)
            TodayLogButton(L: L, large: upright, minWidth: upright ? 260 : nil)
                .frame(width: band)
                .padding(.top, 16)
        }
        .padding(.bottom, upright ? 14 : 20)
        .frame(width: w, alignment: .topLeading)
    }

    private var header: some View {
        // Sync shows only when something is wrong (SyncIssueLine), never "syncing".
        let line: String = "\(SafeToday.dayTitle(L.todayIso)) · \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s") left"
        let n = ShellActions.streak(L)
        return HStack(spacing: 10) {
            TwofoldMark(width: 28)
            // "Today" 20/600 on a 20pt line (Safe25Fold), the date 3pt under it.
            VStack(alignment: .leading, spacing: 3) {
                Text("Today").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                    .lineBox(1, size: 20)
                    .accessibilityAddTraits(.isHeader)
                Text(line).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if n > 0 {
                TodayStreak(days: n, flame: CGSize(width: 14, height: 18), size: 14, gap: 4)
                    .padding(.vertical, 8).padding(.horizontal, 12)
                    .shellPill(radius: 18)
            }
        }
        .frame(maxWidth: .infinity)
    }

}

// MARK: - The open Duo's left half

/// The still scene on the left half of the open Duo, behind all five tabs (Duo5Home's
/// "Overview" section with Safe25Duo): the mark, "Today", "Saturday, Dec 12 · 19 days left" and
/// Biggest on the right; the coins on their pedestal; Safe today with the week's jars and
/// Week · Month · Spent (`SafeTodaySlot`); Log spending 30pt from the bottom. It doesn't scroll and stays put while you switch tabs.
/// Positions follow the board (445×626), stretched to the half's size.
@MainActor
struct OverviewScene: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if let L = store.ledger() {
            scene(L)
        } else {
            TodayBackdrop().ignoresSafeArea()
        }
    }

    private func scene(_ L: Ledger) -> some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width, h: CGFloat = g.size.height
            let sx: CGFloat = w / 445, sy: CGFloat = h / 626
            let k: CGFloat = min(sx, sy)
            ZStack(alignment: .top) {
                TodayCoinGlow()
                    .frame(width: 224 * k, height: 67 * k)
                    .position(x: w / 2, y: 344.5 * sy)
                TodayCoinShadow()
                    .frame(width: 157 * k, height: 16 * k)
                    .position(x: w / 2, y: 360 * sy)
                CoinPair(width: 269 * k)
                    .position(x: w / 2, y: 302 * sy)
                header(L)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 24)
                    .padding(.trailing, 22)
                    .padding(.top, 20)
                // Safe25Duo: Safe today from 388, 24 in from each side.
                SafeTodaySlot(L: L)
                    .padding(.horizontal, 24)
                    .padding(.top, 388 * sy)
                TodayLogButton(L: L, large: true)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 30)
            }
            .frame(width: w, height: h, alignment: .top)
        }
        .clipped()
        .background(TodayBackdrop().ignoresSafeArea())
    }

    /// Safe25Duo: the mark, "Today" 24 semibold, "Saturday, Dec 12 · 19 days left"; Biggest on
    /// the right.
    private func header(_ L: Ledger) -> some View {
        let cap: String = "\(SafeToday.dayTitle(L.todayIso)) · \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s") left"
        return HStack(alignment: .top, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                TwofoldMark()
                // "Today" 24/600 on a 24pt line, the note 4pt under it.
                VStack(alignment: .leading, spacing: 4) {
                    Text(sceneTitle).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
                        .lineBox(1, size: 24)
                        .accessibilityAddTraits(.isHeader)
                    Text(cap).font(.geist(12)).foregroundStyle(Tok.sub)
                        .lineLimit(2)
                    SyncIssueLine()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            biggest(L)
        }
    }

    /// Fix 24: beside Savings and More the scene is the app's ("Twofold"); beside Today, Budget and
    /// Plan ahead it says "Today".
    private var sceneTitle: String {
        router.tab == .savings || router.tab == .more ? "Twofold" : "Today"
    }

    /// The three categories with the most spending this month: 34pt tiles (11 corner), each
    /// 8pt over the last and ringed in the page colour, under "Biggest" (right-aligned).
    private func biggest(_ L: Ledger) -> some View {
        let top: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(3))
        let names: String = top.map(\.name).joined(separator: ", ")
        return VStack(alignment: .trailing, spacing: 8) {
            Cap("Biggest")
            HStack(spacing: -8) {
                ForEach(top) { r in
                    Text(Catalog.emoji(r.id)).font(.system(size: 17))
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(TodayPastel.color(r.id)))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Tok.bg, lineWidth: 2))
                }
                if top.isEmpty {
                    Text("—").font(.geist(20)).foregroundStyle(Tok.dim)
                }
            }
            .frame(minHeight: 34)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(top.isEmpty ? "Biggest: nothing spent yet" : "Biggest: \(names)")
    }
}
