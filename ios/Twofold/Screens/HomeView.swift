import SwiftUI
import UIKit

/// Today. Open Duo (Duo5Home): the coins, numbers and Log spending are the still scene on the
/// left half (OverviewScene, below); this view is the right half's cards, scrolling on their
/// own: settle up (hold to settle), Spent today, Coming up (hold to pay), This month and
/// Insights, with Start here and the invite on top until they're done. Folded and ordinary
/// iPhones (Cover5, the slim rail on the right) and upright: the room with the coins, Safe to
/// spend / Spent and Log spending, the next bill (hold to pay), then the same cards in one column.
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
        if let L = store.ledger() { page(L) }
    }

    private var other: Who { store.me == .a ? .b : .a }

    @ViewBuilder private func page(_ L: Ledger) -> some View {
        if halfPane {
            // Duo5Home's right section: 18 from the top, 16 on the left, 8 before the rail,
            // cards 14 apart.
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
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
    /// rail's 72pt, and the room runs on behind the rail. Upright (no rail) the room is the
    /// earlier, symmetric cover across the full width.
    private func folded(_ L: Ledger) -> some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let screen: CGFloat = w + (railShown ? ShellRail.foldedReserve : 0)
            let top: CGFloat = g.safeAreaInsets.top
            let sx: CGFloat = screen / 466
            let sy: CGFloat = min(1.1, max(0.8, sx))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TodayCover(L: L, width: w, sx: sx, sy: sy, rail: railShown)
                    VStack(alignment: .leading, spacing: 14) {
                        nextBill(L)
                        setupCards(L)
                        cards(L, folded: true)
                    }
                    // Cover5: the card from 16 to 80 off the right edge (8 before the rail).
                    .padding(.leading, 16)
                    .padding(.trailing, railShown ? 8 : 16)
                }
                .padding(.bottom, 24 + barInset)
                .background(alignment: .topLeading) {
                    TodayBackdrop(kind: railShown ? .coverRail : .cover, lead: top)
                        .frame(width: screen, height: 678 * sy + top)
                        .offset(y: -top)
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

    /// The next bill on the cover: date tile, name, "Next bill · AED 33", Hold to pay.
    @ViewBuilder private func nextBill(_ L: Ledger) -> some View {
        if let b = upcoming(L).first {
            let late: Bool = !b.isPaid && L.daysUntil(b.due) < 0
            let amt: String = L.money.f(b.bill.amt)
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

    /// Invite (partner not joined) and Start here, at the top until they're done.
    @ViewBuilder private func setupCards(_ L: Ledger) -> some View {
        if !store.partnerJoined {
            TodayInviteCard(name: L.name(other), code: store.householdId).rise(0)
        }
        if !L.setupDone {
            TodayStartHere(L: L).rise(0)
        }
    }

    /// The board's order: settle up, Spent today, Coming up, Insights. This month (a summary
    /// the board has no card for) sits before Insights, which talk about the same month.
    @ViewBuilder private func cards(_ L: Ledger, folded: Bool) -> some View {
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

    /// "Spent today ›" (opens Reports), the day's total 40 semibold, "Today · 4 entries", a
    /// line, then each entry with its tile and a bar as long as its share of the biggest one
    /// (the biggest in the warm colour), and See all entries.
    private func spentToday(_ L: Ledger) -> some View {
        let today: [Tx] = L.tx.filter { $0.date == L.todayIso }
        let spent: Double = today.filter { $0.type == .expense }.reduce(0) { $0 + $1.amt }
        let shown: [Tx] = Array(today.prefix(8))
        let top: Double = max(shown.map(\.amt).max() ?? 1, 0.01)
        let biggest: String? = shown.count > 1 ? shown.filter { $0.type == .expense }.max(by: { $0.amt < $1.amt })?.id : nil
        let earlier: [Tx] = today.isEmpty ? Array(L.monthTx.prefix(3)) : []
        let countText: String = "Today · \(today.count) entr\(today.count == 1 ? "y" : "ies")"
        return VStack(alignment: .leading, spacing: 0) {
            Button { router.open(.reports) } label: {
                HStack(spacing: 4) {
                    Text("Spent today").font(.geist(16, .medium))
                    TodayChevron().stroke(style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .frame(width: 14, height: 14)
                }
                .foregroundStyle(Tok.sub2)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .padding(.vertical, -8)
            .accessibilityHint("Opens Reports")
            Text(L.money.f(spent)).font(.geist(40, .semibold)).tracking(em: -0.02, size: 40).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .padding(.top, 4)
            Text(countText).font(.geist(15)).foregroundStyle(Tok.sub).padding(.top, 2)
            Rectangle().fill(TodayTok.divider).frame(height: 1).padding(.top, 16).padding(.bottom, 4)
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
                    TodaySpentRow(tx: t, L: L, share: t.amt / top, hot: t.id == biggest)
                }
            }
            link("See all entries") { router.open(.activity(account: nil)) }
        }
        .glassCard(padding: 22, radius: 34)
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
                link("All bills") { router.open(.bills) }
            }
        }
        .glassCard(padding: 22, radius: 34)
    }

    private func billRow(_ b: BillRow, _ L: Ledger) -> some View {
        let late = !b.isPaid && L.daysUntil(b.due) < 0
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
        let amt = L.money.f(b.bill.amt)
        if b.isPaid { return "Paid · \(amt)" }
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

    private func pay(_ b: BillRow, _ L: Ledger) {
        guard !b.isPaid else { return }
        justPaid.insert(b.id)
        store.togglePaid(b, account: L.mainAccountId)
    }

    private func unpay(_ b: BillRow, _ L: Ledger) {
        guard b.isPaid else { return }
        store.togglePaid(b, account: L.mainAccountId)
    }

    // This month (kept from before; the board has no card for it, so it takes the board's card
    // look: "This month ›" like "Spent today ›", the figure, a bar, who spent, what's safe a day)

    private func thisMonth(_ L: Ledger) -> some View {
        let ratio: Double = L.totalSpent / max(L.totalAvail, 1)
        let catCount = L.rows.filter { $0.spent > 0 }.count
        let sub: String = "of \(L.money.f(L.totalAvail)) · \(catCount) categor\(catCount == 1 ? "y" : "ies") used"
        let safe = L.safeToSpend
        let perDay: String? = safe > 0 ? "About \(L.money.f(safe / Double(L.daysLeft))) a day for \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s"), bills covered"
            : (L.totalLimit > 0 ? "Budgets are used up for now. Bills are still covered." : nil)
        return Button { router.open(.reports) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text("This month").font(.geist(16, .medium))
                    TodayChevron().stroke(style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .frame(width: 14, height: 14)
                }
                .foregroundStyle(Tok.sub2)
                .frame(minHeight: 28)
                Text(L.money.f(L.totalSpent)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .padding(.top, 2)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 2)
                GlowBar(ratio: ratio, hot: ratio > 1).padding(.top, 12)
                HStack(spacing: 8) {
                    whoSpent(L, .a)
                    whoSpent(L, .b)
                    whoSpent(L, .joint)
                }
                .padding(.top, 14)
                if let perDay {
                    Text(perDay).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 12)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .glassCard(padding: 22, radius: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityHint("Opens Reports")
    }

    private func whoSpent(_ L: Ledger, _ w: Who) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(Tok.person(w)).frame(width: 8, height: 8)
                Text(L.name(w)).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            Text(L.money.f(L.spent(by: w))).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
    /// Safe to spend's figure (k18 / cover k19).
    static let safe = Color.dyn(0xE8FFF4, 0x16201B)
    /// Body text in the settle card (k23).
    static let body = Color.dyn(0xBAC3BE, 0x46504A)
    /// An entry's amount beside its bar (k35).
    static let amount = Color.dyn(0xCFEFE2, 0x2C3A33)
    /// The line under "Today · 4 entries" (k26).
    static let divider = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.1, paper: 0.65)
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

/// Log spending as on the boards: the lit pill with the board's plus (and, on the Duo, a
/// trailing chevron). Duo: 56 tall, at least 250 wide, 17pt. Cover: 52 tall, at least 230, 16pt.
/// Pulses until something is logged today.
@MainActor
private struct TodayLogButton: View {
    var L: Ledger
    var large: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let nothingToday = !L.tx.contains { $0.date == L.todayIso }
        let stroke = StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
        Button { router.add(store, L) } label: {
            HStack(spacing: 10) {
                TodayPlus().stroke(style: stroke).frame(width: large ? 18 : 16, height: large ? 18 : 16)
                Text("Log spending").font(.geist(large ? 17 : 16, .semibold))
                if large {
                    TodayChevron().stroke(style: stroke).frame(width: 14, height: 14)
                }
            }
            // Width and height less the pill's own 26pt sides.
            .frame(minWidth: (large ? 250 : 230) - 52, minHeight: large ? 56 : 52)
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

/// One of today's entries: 40pt pastel tile, the name, then a bar as long as its share of the
/// biggest entry (78% at most) with "92 AED" beside it. Tap to edit; touch and hold for Edit and
/// Delete (with Undo).
@MainActor
private struct TodaySpentRow: View {
    var tx: Tx
    var L: Ledger
    var share: Double
    var hot: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    private var icon: String {
        tx.type == .transfer ? Catalog.emoji("transfer") : tx.type == .income ? Catalog.emoji("income") : Catalog.emoji(tx.cat)
    }

    private var amount: String {
        (tx.type == .income ? "+" : "") + L.money.num(tx.amt) + " " + L.money.currency
    }

    private var amountColor: Color {
        hot ? Tok.hot : tx.type == .income ? Tok.cap : TodayTok.amount
    }

    var body: some View {
        let pending = store.pendingTx.contains(tx.id)
        Button { router.edit(tx) } label: {
            HStack(spacing: 12) {
                Text(icon).font(.system(size: 19))
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(TodayPastel.color(tx.cat)))
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(tx.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                        if pending {
                            Text("waiting to sync").font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                        }
                    }
                    GeometryReader { g in
                        HStack(spacing: 10) {
                            GrowFill(ratio: 1, style: hot ? Tok.hotGradient : Tok.accentGradient)
                                .frame(maxWidth: max(6, g.size.width * 0.78 * CGFloat(min(1, max(0, share)))))
                                .frame(height: 6)
                            Text(amount).font(.geist(14)).foregroundStyle(amountColor)
                                .lineLimit(1).fixedSize()
                        }
                    }
                    .frame(height: 18)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 10)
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

/// The top of folded Today (Cover5, 466 wide; positions scaled by `sx` across and `sy` down):
/// the two-ring mark, "Twofold" 20 semibold, "Today · 19 days left", the streak in a glass
/// pill; the coins on their pedestal; Safe to spend and Spent at 330; Log spending at 410. 482
/// tall: the next bill's card follows. The room itself is drawn behind the scroll content
/// (TodayBackdrop). With the rail the room is 400 of the 466 (coins centred at 200), the
/// numbers and Log spending are centred in the 394 left of the rail and the header ends 84 from
/// the right; without it (upright) everything is centred in the page.
@MainActor
private struct TodayCover: View {
    var L: Ledger
    /// The page's width (the screen less the rail's strip, when it shows).
    var width: CGFloat
    var sx: CGFloat
    var sy: CGFloat
    var rail: Bool
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let w = width
        let k = min(sx, sy)
        // Where the coins stand, and the band the numbers and Log spending centre in.
        let coinX: CGFloat = rail ? 200 * sx : w / 2
        let band: CGFloat = rail ? 394 * sx : w
        ZStack(alignment: .topLeading) {
            TodayCoinGlow()
                .frame(width: 192 * k, height: 58 * k)
                .position(x: coinX, y: 289 * sy)
            TodayCoinShadow()
                .frame(width: 134 * k, height: 13 * k)
                .position(x: coinX, y: 300.5 * sy)
            CoinPair(width: 230 * k)
                .position(x: coinX, y: 250.5 * sy)
            header
                .padding(.leading, 22)
                .padding(.trailing, rail ? 12 : 22)
                .padding(.top, 20)
                .frame(width: w, alignment: .leading)
            numbers
                .frame(width: band)
                .padding(.top, 330 * sy)
            TodayLogButton(L: L, large: false)
                .frame(width: band)
                .padding(.top, 410 * sy)
        }
        .frame(width: w, height: 482 * sy, alignment: .topLeading)
    }

    private var header: some View {
        let sync: String = store.syncing ? " · syncing" : ""
        let line: String = "Today · \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s") left" + sync
        let n = ShellActions.streak(L)
        return HStack(spacing: 10) {
            TwofoldMark(width: 28)
            // "Twofold" 20/600 on a 20pt line, the note 3pt under it.
            VStack(alignment: .leading, spacing: 3) {
                Text("Twofold").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                    .lineBox(1, size: 20)
                    .accessibilityAddTraits(.isHeader)
                Text(line).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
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

    /// Two columns, each centred: caption, then the figure 32 regular.
    @ViewBuilder private var numbers: some View {
        if L.totalAvail > 0 || L.totalSpent > 0 {
            let safe = L.safeToSpend
            HStack(alignment: .top, spacing: 0) {
                stat("Safe to spend", L.money.num(safe), full: L.money.f(safe), color: safe < 0 ? Tok.hot : TodayTok.safe)
                stat("Spent", L.money.num(L.totalSpent), full: L.money.f(L.totalSpent), color: Tok.text)
            }
            .frame(maxWidth: .infinity)
        } else {
            // Nothing budgeted yet: what Safe to spend needs (two short lines, so Log spending
            // keeps its place).
            VStack(spacing: 8) {
                Cap("Safe to spend")
                Button { router.select(.budget) } label: {
                    HStack(spacing: 4) {
                        Text("Set this month’s budget to see it").font(.geist(15, .medium))
                        TodayChevron().stroke(style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                            .frame(width: 12, height: 12)
                    }
                    .foregroundStyle(Tok.cap)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.vertical, -10)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func stat(_ label: String, _ value: String, full: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Cap(label)
            Text(value).font(.geist(32)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(full)")
    }
}

// MARK: - The open Duo's left half

/// The still scene on the left half of the open Duo, behind all five tabs (Duo5Home's
/// "Overview" section, the same on every tab board): the mark, "Twofold", "December · 19 days
/// left"; the coins on their pedestal; Safe to spend / Spent / Biggest and the note under them;
/// Log spending 30pt from the bottom. It doesn't scroll and stays put while you switch tabs.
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
                    .padding(.top, 20)
                stats(L, width: w)
                    .padding(.top, 412 * sy)
                TodayLogButton(L: L, large: true)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 30)
            }
            .frame(width: w, height: h, alignment: .top)
        }
        .clipped()
        .background(TodayBackdrop().ignoresSafeArea())
    }

    private func header(_ L: Ledger) -> some View {
        let cap: String = "\(L.monthName) · \(L.daysLeft) day\(L.daysLeft == 1 ? "" : "s") left"
        return HStack(alignment: .center, spacing: 10) {
            TwofoldMark()
            // "Twofold" 24/600 on a 24pt line (Duo5Home), the note 4pt under it.
            VStack(alignment: .leading, spacing: 4) {
                Text("Twofold").font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
                    .lineBox(1, size: 24)
                    .accessibilityAddTraits(.isHeader)
                Text(cap).font(.geist(12)).foregroundStyle(Tok.sub)
            }
        }
    }

    /// Safe to spend / Spent / Biggest in columns 1.15 : 1 : 0.9 (22 in from the sides), the
    /// note 13 under them. Nothing budgeted yet: what Safe to spend needs.
    @ViewBuilder private func stats(_ L: Ledger, width w: CGFloat) -> some View {
        if L.totalAvail > 0 || L.totalSpent > 0 {
            let safe = L.safeToSpend
            let cw: CGFloat = max(0, w - 44) / 3.05
            let used: Int = Int((L.totalSpent / max(L.totalAvail, 1) * 100).rounded())
            VStack(spacing: 13) {
                HStack(alignment: .top, spacing: 0) {
                    stat("Safe to spend", L.money.num(safe), full: L.money.f(safe), color: safe < 0 ? Tok.hot : TodayTok.safe)
                        .frame(width: cw * 1.15)
                    stat("Spent", L.money.num(L.totalSpent), full: L.money.f(L.totalSpent), color: Tok.text)
                        .frame(width: cw)
                    biggest(L)
                        .frame(width: cw * 0.9)
                }
                Text("\(L.money.currency) · \(used)% of the month’s budget used")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22)
            }
        } else {
            VStack(spacing: 8) {
                Cap("Safe to spend")
                Text("Set this month’s budget to see it").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center)
                GlowButton("Set your budget", compact: true) { router.select(.budget) }
            }
            .padding(.horizontal, 22)
        }
    }

    private func stat(_ label: String, _ value: String, full: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Cap(label)
            Text(value).font(.geist(32)).tracking(em: -0.02, size: 32).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(full)")
    }

    /// The three categories with the most spending this month: 34pt tiles (11 corner), each
    /// 8pt over the last and ringed in the page colour.
    private func biggest(_ L: Ledger) -> some View {
        let top: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(3))
        let names: String = top.map(\.name).joined(separator: ", ")
        return VStack(spacing: 8) {
            Cap("Biggest")
            HStack(spacing: -8) {
                ForEach(top) { r in
                    Text(Catalog.emoji(r.id)).font(.system(size: 17))
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(TodayPastel.color(r.id)))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Tok.bg, lineWidth: 2))
                }
                if top.isEmpty {
                    Text("—").font(.geist(32)).foregroundStyle(Tok.dim)
                }
            }
            .frame(minHeight: 34)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(top.isEmpty ? "Biggest: nothing spent yet" : "Biggest: \(names)")
    }
}
