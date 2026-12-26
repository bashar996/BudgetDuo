import SwiftUI

/// More › Bills (Bill8Duo, Bill8Fold, Bill8Up and their Paper twins).
/// - Left (open Duo) / top (folded, upright, ordinary iPhones): "More · December" over
///   "Bills" with a 🔁 Subs button (opens Subscriptions); the summary card (the % paid ring,
///   "AED X to go · AED Y paid", the colour bar of paid, late and still due, and the
///   "1 late · AED 389" pill), with the Bills | Spending switch above it (Spending opens the
///   spending calendar, `Route.spending`); then the calendar (`BillCalendar`): one coin a day, bigger when
///   more goes out, a week column with the heaviest week ahead in amber. Tap a day to see only
///   its charges (`router.billDay`), tap it again (or All days ✕) for every day.
/// - Right (open Duo) / below (narrow): "Coming up · Still to pay": Late, Next 7 days and Later
///   in the month, each row with its coin, day and weekday, name, amount and a Pay hold button;
///   the paid ones fold into one row of coins that opens them (each with a tick to undo);
///   "+ Add a bill". A picked day shows its total, its charges (paid ones with the tick) and,
///   on a payday, the salaries coming in.
/// - A charge (tap its row): its coin, name and amount, late pill, chips (date, how often,
///   the account it's paid from, category, a subscription's year), Hold to pay (tap Paid to
///   undo), the last 3 months, Edit (the bill form), Manage (a subscription: Subscriptions),
///   Delete (confirmed). Open Duo: on the right with "‹ All bills"; folded and upright: its own
///   page with Back. Touch and hold a row for Edit, Mark paid / unpaid and Delete.
/// Subscriptions are bills with `sub`: weekly ones charge every 7 days from `anchor`, yearly
/// ones once a year on it, monthly ones on `day`; paused ones (and loans paid off) show only
/// charges already paid; nothing after `stopAfter`. A weekly charge's payment is its own entry
/// ("bill-{id}-{yyyy-MM-dd}"), since the month-keyed `paid` map holds one flag a month; monthly
/// and yearly charges use `paid["yyyy-MM"]` and `store.togglePaid` as before.
@MainActor
struct BillsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The charge whose details show (`BillCharge.id`), nil: the list.
    @State private var selected: String?
    @State private var deleting: Bill?
    /// Folded and upright: the charge's details are open in place of the page.
    @State private var narrowOpen = false
    /// The paid ones are unfolded under their row of coins.
    @State private var showPaid = false

    private var wide: Bool { router.isWide && !halfPane }
    /// Folded (rail on the right): 16 left, 8 before the rail.
    private var tight: Bool { railShown || halfPane }
    /// Back beside the title: upright only (open and folded have it on the rail).
    private var showsBack: Bool { !router.isWide && !railShown && router.canGoBack }
    private var sizes: BillCalendar.Sizes { wide ? .open : (railShown ? .folded : .upright) }

    /// var(--b9): the hairline between rows.
    private static let rowLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// The ".gg" action pills: 44pt, 14pt, 16 sides.
    private static let pill = GlowStyle(compact: true, height: 44, fontSize: 14, hPad: 16)

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L, BillsMonth(L))
            }
        }
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Delete \(deleting?.name ?? "this bill")?",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { b in
            Button("Delete", role: .destructive) {
                if selected?.hasPrefix(b.id + "|") == true {
                    selected = nil
                    narrowOpen = false
                }
                store.deleteBill(b.id)
            }
        } message: { _ in
            Text("Payments already logged stay in Activity.")
        }
    }

    @ViewBuilder
    private func page(_ L: Ledger, _ M: BillsMonth) -> some View {
        if wide {
            wideBody(L, M)
        } else if narrowOpen, let c = M.charge(selected) {
            narrowDetail(c, L, M)
                .transition(.opacity)
        } else {
            narrowBody(L, M)
        }
    }

    // MARK: Layouts

    /// Bill8Duo: the calendar pane up to the hinge (18 top, 20 left, 14 right, 24 bottom), the
    /// list or details pane to the rail (18 top, 14 left, 12 right), each scrolling on its own.
    private func wideBody(_ L: Ledger, _ M: BillsMonth) -> some View {
        GeometryReader { g in
            // The left pane ends on the hinge: half the whole screen, minus the leading inset.
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    calendarColumn(L, M)
                        .padding(.top, 18).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: left)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Bills")
                ScrollView {
                    rightPane(L, M)
                        .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Details")
            }
        }
    }

    /// Bill8Fold (16 left, the rail on the right) and Bill8Up / ordinary iPhones (18 each side,
    /// the bottom bar under it): one column, the calendar first, then the list.
    private func narrowBody(_ L: Ledger, _ M: BillsMonth) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                calendarColumn(L, M)
                    .padding(.bottom, 12)
                list(L, M)
            }
            .padding(.top, 18)
            .padding(.leading, tight ? 16 : 18)
            .padding(.trailing, tight ? 8 : 18)
            .padding(.bottom, (tight ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    /// Folded and upright: one charge on its own page, Back (50pt) beside "Bill · Internet"
    /// (24pt), 14 below.
    private func narrowDetail(_ c: BillCharge, _ L: Ledger, _ M: BillsMonth) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    backButton("Back to Bills", hint: "Shows every bill again") { close() }
                    VStack(alignment: .leading, spacing: 2) {
                        Cap(c.bill.sub ? "Subscription" : "Bill")
                        Text(c.bill.name).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 14)
                details(c, L, M)
            }
            .padding(.top, 18)
            .padding(.leading, tight ? 16 : 18)
            .padding(.trailing, tight ? 8 : 18)
            .padding(.bottom, (tight ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Calendar side

    /// The page head, the summary and the calendar, 12 apart.
    private func calendarColumn(_ L: Ledger, _ M: BillsMonth) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            head(L)
            // Bills | Spending (Heat25*): Spending opens the spending calendar over Bills.
            SpendSwitch(picked: 0) { i in
                if i == 1 { withAnimation(Motion.pick(reduce, Motion.spring)) { router.open(.spending) } }
            }
            if L.bills.isEmpty {
                BillsEmptyCard { router.form = .bill(nil) }.rise(0)
            } else {
                summaryCard(L, M).rise(0)
            }
            BillCalendar(days: calendarDays(L, M), todayIso: L.todayIso, picked: pickedDay(L), sizes: sizes,
                         money: L.money) { d in
                pickDay(d)
            }
            .rise(1)
        }
    }

    /// "More · December" (12pt caption) over "Bills" (26pt semibold, −0.02em), 4pt in; the
    /// 44pt "🔁 Subs" pill (14pt semibold, 14 sides, 6 between) on the right. Upright: Back first.
    private func head(_ L: Ledger) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if showsBack {
                backButton("Back", hint: "Back to \(router.backTitle)") { router.back() }
            }
            VStack(alignment: .leading, spacing: 2) {
                Cap("More · \(L.monthName)")
                Text("Bills").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { router.open(.subs) } label: {
                HStack(spacing: 6) {
                    Text("🔁").font(.system(size: 14))
                    Text("Subs")
                }
            }
            .buttonStyle(GlowStyle(compact: true, height: 44, fontSize: 14, hPad: 14))
            .accessibilityLabel("Subscriptions")
            .accessibilityHint("Opens Subscriptions")
        }
        .padding(.horizontal, 4).padding(.top, 4)
    }

    /// ".card" 14 × 16: the 64pt ring (5pt, mint; "71%" 14pt over "PAID" 9pt) 14 from
    /// "AED 5,374" (30pt semibold) over "to go · AED 13,049 paid" (12pt); the 10pt colour bar
    /// 12 below; the late pill 10 below that.
    private func summaryCard(_ L: Ledger, _ M: BillsMonth) -> some View {
        let paid: Double = M.paidTotal
        let due: Double = M.dueTotal
        let late: Double = M.lateTotal
        let total: Double = paid + due
        let pct: Double = total > 0 ? paid / total : 0
        let pctText: String = "\(Int((pct * 100).rounded()))%"
        var aria: String = "\(L.money.f(due)) still to pay in \(L.monthName), \(L.money.f(paid)) paid, \(pctText) of the month"
        if M.lateCount > 0 { aria += ", \(M.lateCount) late, \(L.money.f(late))" }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                BillsRing(pct: pct, label: pctText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L.money.f(due)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                        .lineBox(1.1, size: 30)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text("to go · \(L.money.f(paid)) paid").font(.geist(12)).foregroundStyle(Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            BillsSegBar(paid: paid, late: late, due: due - late, total: total)
                .padding(.top, 12)
            if M.lateCount > 0 {
                BillsLatePill(text: "\(M.lateCount) late · \(L.money.f(late))")
                    .padding(.top, 10)
            }
        }
        .glassCard(vertical: 14, horizontal: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .animation(Motion.pick(reduce), value: due)
    }

    private func calendarDays(_ L: Ledger, _ M: BillsMonth) -> [BillCalendar.Day] {
        var out: [BillCalendar.Day] = []
        for (k, iso) in L.period.dates.enumerated() {
            out.append(dayInfo(iso, first: k == 0, L, M))
        }
        return out
    }

    private func dayInfo(_ iso: String, first: Bool, _ L: Ledger, _ M: BillsMonth) -> BillCalendar.Day {
        let list: [BillCharge] = M.byDay[iso] ?? []
        let d: Int = Int(iso.suffix(2)) ?? 1
        let mark: String? = (!first && d == 1) ? DateKit.monthName(String(iso.prefix(7)), short: true) : nil
        var paidAmt = 0.0
        var dueAmt = 0.0
        for c in list {
            if c.paid { paidAmt += c.amt } else { dueAmt += c.amt }
        }
        let late: Bool = list.contains { $0.late }
        let due: Bool = list.contains { !$0.paid }
        var look: BillCalendar.Look? = nil
        if !list.isEmpty {
            if late { look = .late } else if due { look = .due } else { look = .paid }
        }
        let square: Bool = !list.isEmpty && list.allSatisfy { $0.bill.sub }
        let top: BillCharge? = list.max { $0.amt < $1.amt }
        let payday: Bool = BillCalendar.isPayday(iso, L)
        let today: Bool = iso == L.todayIso
        var aria: String = DateKit.monthName(String(iso.prefix(7))) + " \(d)"
        if today { aria += ", today" }
        if !list.isEmpty {
            aria += ", " + MSKit.count(list.count, "charge") + ", " + L.money.f(paidAmt + dueAmt)
            aria += late ? ", late" : (due ? ", due" : ", paid")
        }
        if payday { aria += ", payday" }
        return BillCalendar.Day(iso: iso, day: d, monthMark: mark, count: list.count, paidAmt: paidAmt, dueAmt: dueAmt,
                                look: look, square: square, emoji: top?.icon ?? "", today: today,
                                past: iso < L.todayIso, payday: payday, aria: aria)
    }

    // MARK: List side

    /// Open Duo: the right pane's title (12pt caption over 22pt), then the list or one charge.
    @ViewBuilder
    private func rightPane(_ L: Ledger, _ M: BillsMonth) -> some View {
        let item: BillCharge? = M.charge(selected)
        VStack(alignment: .leading, spacing: 0) {
            if let item {
                paneTitle(cap: item.bill.sub ? "Subscription" : "Bill", title: item.bill.name)
                Button { close() } label: { Text("‹ All bills") }
                    .buttonStyle(GlowStyle(compact: true, height: 40, fontSize: 13, hPad: 14))
                    .accessibilityLabel("All bills")
                    .accessibilityHint("Shows the list again")
                    .padding(.bottom, 12)
                details(item, L, M)
            } else if let day = pickedIso(L) {
                paneTitle(cap: "Day", title: DateKit.dayLabel(day))
                list(L, M)
            } else {
                paneTitle(cap: "Coming up", title: "Still to pay")
                list(L, M)
            }
        }
    }

    private func paneTitle(cap: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(cap)
            Text(title).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The month's charges grouped, or the picked day's; then "+ Add a bill".
    @ViewBuilder
    private func list(_ L: Ledger, _ M: BillsMonth) -> some View {
        if let day = pickedIso(L) {
            dayList(day, L, M)
        } else {
            monthList(L, M)
        }
        Button { router.form = .bill(nil) } label: { Text("＋ Add a bill") }
            .buttonStyle(GlowStyle(compact: true, full: true, height: 48, fontSize: 15))
            .accessibilityLabel("Add a bill")
    }

    @ViewBuilder
    private func monthList(_ L: Ledger, _ M: BillsMonth) -> some View {
        let unpaid: [BillCharge] = M.charges.filter { !$0.paid }
        let late: [BillCharge] = unpaid.filter { $0.late }
        let soon: [BillCharge] = unpaid.filter { !$0.late && L.daysUntil($0.iso) <= 7 }
        let later: [BillCharge] = unpaid.filter { !$0.late && L.daysUntil($0.iso) > 7 }
        let paid: [BillCharge] = M.charges.filter { $0.paid }
        group("⚠️", "Late", late, L)
        group("⏳", "Next 7 days", soon, L)
        group("🗓️", "Later in \(L.monthName)", later, L)
        if unpaid.isEmpty && !L.bills.isEmpty {
            softCard(paid.isEmpty ? "Nothing to pay in \(L.monthName)." : "Everything for \(L.monthName) is paid.")
                .padding(.top, 4)
        }
        if !paid.isEmpty {
            paidRow(paid, L)
            if showPaid {
                rowsCard(paid, L)
                    .transition(.opacity)
            }
        }
    }

    /// ".lay" (11pt medium caps, 16 above, 10 below) and its card of rows.
    @ViewBuilder
    private func group(_ icon: String, _ title: String, _ rows: [BillCharge], _ L: Ledger) -> some View {
        if !rows.isEmpty {
            BillsLay(icon: icon, title: title, sum: L.money.f(rows.reduce(0.0) { $0 + $1.amt }))
            rowsCard(rows, L)
        }
    }

    /// A picked day: its total ("Fri 18 Dec · In 6d"), the salaries on a payday, its charges.
    @ViewBuilder
    private func dayList(_ iso: String, _ L: Ledger, _ M: BillsMonth) -> some View {
        let list: [BillCharge] = M.byDay[iso] ?? []
        let pay: [Income] = incomes(on: iso, L)
        dayHead(iso, list, pay, L)
            .padding(.bottom, 12)
        if !pay.isEmpty {
            salaries(pay, L)
                .padding(.bottom, 12)
        }
        if !list.isEmpty {
            rowsCard(list, L)
        } else if pay.isEmpty {
            softCard("Nothing goes out on \(DateKit.dayLabel(iso)).")
        }
    }

    /// ".card" 14 × 16: the caption "Fri 18 Dec · In 6d" over the day's total (30pt), and the
    /// 44pt "All days ✕" pill.
    private func dayHead(_ iso: String, _ list: [BillCharge], _ pay: [Income], _ L: Ledger) -> some View {
        let out: Double = list.reduce(0.0) { $0 + $1.amt }
        let inc: Double = pay.reduce(0.0) { $0 + $1.amt }
        let big: String = (list.isEmpty && inc > 0) ? "+" + L.money.f(inc) : L.money.f(out)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Cap(DateKit.dayLabel(iso) + " · " + when(iso, L))
                Text(big).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                    .lineBox(1.1, size: 30)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button { clearDay() } label: { Text("All days ✕") }
                .buttonStyle(GlowStyle(compact: true, height: 44, fontSize: 14, hPad: 14))
                .accessibilityLabel("All days")
                .accessibilityHint("Shows every day again")
        }
        .glassCard(vertical: 14, horizontal: 16)
    }

    /// "Today", "3d ago", "In 6d".
    private func when(_ iso: String, _ L: Ledger) -> String {
        let n = L.daysUntil(iso)
        if n == 0 { return "Today" }
        return n < 0 ? "\(-n)d ago" : "In \(n)d"
    }

    /// The pay landing on a day (each income on its day, the last day of a short month).
    private func incomes(on iso: String, _ L: Ledger) -> [Income] {
        let d = Int(iso.suffix(2)) ?? 0
        let dim = DateKit.daysIn(String(iso.prefix(7)))
        return L.household.incomes.filter { $0.amt > 0 && min($0.day, dim) == d }
    }

    /// A payday: the 40pt mint coin, "Salaries in" (15pt) over the names (13pt).
    private func salaries(_ pay: [Income], _ L: Ledger) -> some View {
        var names: [String] = []
        for p in pay where !names.contains(L.name(p.who)) { names.append(L.name(p.who)) }
        return HStack(spacing: 12) {
            BillCalendar.Coin(look: .payday, size: 40, emoji: "💰", emojiSize: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(pay.count > 1 ? "Salaries in" : "Salary in").font(.geist(15, .medium))
                Text(names.joined(separator: " and ")).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .glassCard(vertical: 14, horizontal: 16)
        .accessibilityElement(children: .combine)
    }

    private func softCard(_ text: String) -> some View {
        Text(text).font(.geist(14)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .glassCard(vertical: 14, horizontal: 16)
            .padding(.bottom, 12)
    }

    /// ".card" 2 × 14 (12 on the right): the rows, a hairline between them.
    private func rowsCard(_ rows: [BillCharge], _ L: Ledger) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, c in
                row(c, first: k == 0, L)
            }
        }
        .padding(.vertical, 2).padding(.leading, 14).padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground() }
        .padding(.bottom, 12)
    }

    /// ".brow8" (8pt above and below): the 34pt coin (36 folded and upright), the day (15pt
    /// semibold) over its weekday (10pt caps), the name (15pt medium) over the amount (13pt),
    /// 10 apart; then Pay (hold, 44 × 76) or, when paid, the 44pt tick that undoes it.
    private func row(_ c: BillCharge, first: Bool, _ L: Ledger) -> some View {
        let amount: String = L.money.f(c.amt)
        var aria: String = "\(c.bill.name), \(c.weekday) \(c.day), \(amount)"
        if c.late { aria += ", late" } else if c.paid { aria += ", paid" }
        if c.bill.sub { aria += ", subscription" }
        let on: Bool = wide && selected == c.id
        return HStack(spacing: 10) {
            Button { open(c) } label: {
                HStack(spacing: 10) {
                    BillCalendar.Coin(look: c.look, square: c.bill.sub, size: wide ? 34 : 36, emoji: c.icon)
                    VStack(spacing: 0) {
                        Text("\(c.day)").font(.geist(15, .semibold))
                            .lineBox(1.1, size: 15)
                        Text(c.weekday.uppercased()).font(.geist(10)).tracking(em: 0.06, size: 10)
                            .foregroundStyle(Tok.sub)
                            .lineBox(1.1, size: 10)
                    }
                    .lineLimit(1)
                    .frame(width: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.bill.name).font(.geist(15, .medium)).lineLimit(1)
                        Text(amount).font(.geist(13, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Tok.text)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.98))
            .accessibilityLabel(aria)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityHint(on ? "Shows the list again. Touch and hold for more" : "Opens its details. Touch and hold for more")
            .contextMenu { menu(c, L) }
            if c.paid {
                undoButton(c, L)
            } else {
                HoldButton("Pay", doneTitle: "Paid", done: false, holdingTitle: "Keep holding", compact: true,
                           voiceLabel: "\(c.bill.name), \(amount)", height: 44, fontSize: 14, hPad: 25,
                           onConfirm: { pay(c, L) })
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            if !first {
                Rectangle().fill(BillsView.rowLine).frame(height: 1)
            }
        }
    }

    @ViewBuilder
    private func menu(_ c: BillCharge, _ L: Ledger) -> some View {
        Button { router.form = .bill(c.bill) } label: { Label("Edit", systemImage: "pencil") }
        Button { pay(c, L) } label: {
            Label(c.paid ? "Mark unpaid" : "Mark paid", systemImage: c.paid ? "arrow.uturn.backward" : "checkmark")
        }
        Button(role: .destructive) { deleting = c.bill } label: { Label("Delete", systemImage: "trash") }
    }

    /// ".chk": a 44pt lime-to-cyan disc with a dark tick; tap to mark it not paid.
    private func undoButton(_ c: BillCharge, _ L: Ledger) -> some View {
        Button { pay(c, L) } label: {
            Circle()
                .fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    BillsTick()
                        .stroke(Color(hex: 0x08110D), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 16, height: 16)
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel("\(c.bill.name) paid")
        .accessibilityHint("Marks it as not paid")
    }

    /// ".prow" (12 × 14): the paid ones' 26pt coins overlapping by 8, "✓ 6 paid" (14pt) over
    /// the total (13pt), a chevron. Opens and closes the list of them.
    private func paidRow(_ paid: [BillCharge], _ L: Ledger) -> some View {
        let total: Double = paid.reduce(0.0) { $0 + $1.amt }
        let coins: [BillCharge] = Array(paid.prefix(8))
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { showPaid.toggle() }
        } label: {
            HStack(spacing: 10) {
                HStack(spacing: -8) {
                    ForEach(coins) { c in
                        BillCalendar.Coin(look: .paid, size: 26, emoji: c.icon, emojiSize: 13, ringed: true)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("✓ \(paid.count) paid").font(.geist(14, .medium))
                    Text(L.money.f(total)).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 18, weight: 2.2)
                    .opacity(0.6)
            }
            .foregroundStyle(Tok.text)
            .padding(.vertical, 12).padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground() }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityLabel("\(paid.count) paid, \(L.money.f(total))")
        .accessibilityValue(showPaid ? "Shown" : "Hidden")
        .accessibilityHint(showPaid ? "Hides them" : "Shows them")
        .padding(.bottom, 12)
    }

    // MARK: One charge

    @ViewBuilder
    private func details(_ c: BillCharge, _ L: Ledger, _ M: BillsMonth) -> some View {
        detailCard(c, L)
            .rise(0)
            .id(c.id)
            .padding(.bottom, 12)
        payHold(c, L)
            .padding(.bottom, 12)
        historyCard(c, L, M)
            .rise(1)
            .padding(.bottom, 12)
        actions(c)
        Text("Payments already logged stay in Activity.")
            .font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10).padding(.horizontal, 4)
    }

    /// ".card" (20 top, 16 sides and bottom, centred): the 76pt coin (tick 24pt when paid),
    /// the name (17pt medium, 12 below), the amount (30pt semibold), the late pill, the chips
    /// (12pt, 5 × 10, 6 apart, 12 below).
    private func detailCard(_ c: BillCharge, _ L: Ledger) -> some View {
        let chips: [String] = chipTexts(c, L)
        return VStack(spacing: 0) {
            BillCalendar.Coin(look: c.look, square: c.bill.sub, size: 76, emoji: c.icon, emojiSize: 40,
                              tick: c.paid, tickSize: 24)
            Text(c.bill.name).font(.geist(17, .medium))
                .multilineTextAlignment(.center)
                .padding(.top, 12)
            Text(L.money.f(c.amt)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                .lineBox(1.1, size: 30)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 2)
            if c.late {
                BillsLatePill(text: "Late")
                    .padding(.top, 10)
            }
            BillCalendar.Flow(spacing: 6, lineSpacing: 6, center: true) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, t in
                    BillsChip(text: t)
                }
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20).padding(.horizontal, 16).padding(.bottom, 16)
        .background { GlassCardBackground() }
        .accessibilityElement(children: .combine)
    }

    /// 📅 the date, 🔁 how often, 🏦 the account it's paid from, the category; a subscription
    /// also what it takes a year and its last charge.
    private func chipTexts(_ c: BillCharge, _ L: Ledger) -> [String] {
        let b = c.bill
        var out: [String] = ["📅 " + DateKit.dayLabel(c.iso), "🔁 " + repeats(b), "🏦 " + account(b, L)]
        out.append(Catalog.emoji(b.cat) + " " + L.categoryName(b.cat))
        if b.sub {
            let price: Double = b.nextAmt ?? b.amt
            let times: Double = BillsChargeDays.cycle(b) == "week" ? 52 : (BillsChargeDays.cycle(b) == "year" ? 1 : 12)
            out.append("📆 " + L.money.f(price * times) + " a year")
            if c.paid, let n = b.nextAmt { out.append("🏷️ " + L.money.f(n) + " from the next charge") }
            if let stop = b.stopAfter, stop.count == 10 { out.append("⏹️ Last charge " + DateKit.dayLabel(stop)) }
        }
        return out
    }

    private func repeats(_ b: Bill) -> String {
        switch BillsChargeDays.cycle(b) {
        case "week": return "Weekly"
        case "year": return "Yearly"
        default: return "Monthly"
        }
    }

    /// Where the payment is logged: a loan's own account, else the everyday account
    /// ("Joint ··4821").
    private func account(_ b: Bill, _ L: Ledger) -> String {
        var acctId: String? = L.mainAccountId
        if let did = b.debtId, let d = L.debts.first(where: { $0.id == did }), let a = d.acct,
           L.accounts.contains(where: { $0.id == a }) {
            acctId = a
        }
        guard let found = acctId, let a = L.accounts.first(where: { $0.id == found }) else { return "No account yet" }
        if let l4 = a.last4, !l4.isEmpty { return a.name + " ··" + l4 }
        return a.name
    }

    /// Hold to pay (52pt, 15pt, full width); paid: "✓ Paid · tap to undo" (48pt, 14pt).
    private func payHold(_ c: BillCharge, _ L: Ledger) -> some View {
        let amount: String = L.money.f(c.amt)
        return HoldButton("Hold to pay \(amount)", doneTitle: "✓ Paid · tap to undo", done: c.paid,
                          holdingTitle: "Keep holding", full: true, voiceLabel: "\(c.bill.name), \(amount)",
                          height: c.paid ? 48 : 52, fontSize: c.paid ? 14 : 15,
                          onConfirm: { pay(c, L) }, onUndo: { pay(c, L) })
    }

    /// ".card": "Last 3 months", then each month's 34pt coin over "389 · Nov" (12pt), spread
    /// across. Only months with a record show.
    private func historyCard(_ c: BillCharge, _ L: Ledger, _ M: BillsMonth) -> some View {
        let past: [BillsPast] = M.history(c.bill, L)
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Last 3 months")
            if past.isEmpty {
                Text("Nothing recorded for the months before yet.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(past) { h in
                        pastItem(h, c, L)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 12)
            }
        }
        .glassCard()
    }

    private func pastItem(_ h: BillsPast, _ c: BillCharge, _ L: Ledger) -> some View {
        let figure: Text = Text(BillCalendar.short(h.amt, L.money)).font(.geist(12, .semibold)).foregroundStyle(Tok.text)
        let month: Text = Text(" · " + h.month).font(.geist(12)).foregroundStyle(Tok.sub)
        return VStack(spacing: 6) {
            BillCalendar.Coin(look: h.paid ? .paid : .late, size: 34, emoji: c.icon, emojiSize: 17,
                              tick: h.paid, still: true)
            figure + month
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(h.monthLong), \(L.money.f(h.amt)), " + (h.paid ? "paid" : "not paid"))
    }

    /// ".acts8": Edit, Manage (a subscription), Delete, 8 apart.
    private func actions(_ c: BillCharge) -> some View {
        let b: Bill = c.bill
        return BillCalendar.Flow(spacing: 8, lineSpacing: 8) {
            Button { router.form = .bill(b) } label: { Text("✏️ Edit") }
                .buttonStyle(BillsView.pill)
                .accessibilityLabel("Edit")
            if b.sub {
                Button { router.open(.subs) } label: { Text("🔁 Manage") }
                    .buttonStyle(BillsView.pill)
                    .accessibilityLabel("Manage in Subscriptions")
            }
            Button { deleting = b } label: { Text("🗑️ Delete") }
                .buttonStyle(BillsView.pill)
                .accessibilityLabel("Delete")
        }
    }

    // MARK: Actions

    /// The picked day, if it's in this budget month.
    private func pickedDay(_ L: Ledger) -> Int? {
        guard let d = router.billDay, L.period.date(forDay: d) != nil else { return nil }
        return d
    }

    private func pickedIso(_ L: Ledger) -> String? {
        router.billDay.flatMap { L.period.date(forDay: $0) }
    }

    /// A day: show only its charges; the picked day again: every day.
    private func pickDay(_ d: Int) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            router.billDay = router.billDay == d ? nil : d
            selected = nil
            narrowOpen = false
        }
    }

    private func clearDay() {
        withAnimation(Motion.pick(reduce, Motion.quick)) { router.billDay = nil }
    }

    /// Open Duo: the charge on the right (again: the list). Folded: its own page.
    private func open(_ c: BillCharge) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            if wide {
                selected = selected == c.id ? nil : c.id
            } else {
                selected = c.id
                narrowOpen = true
            }
        }
    }

    private func close() {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            selected = nil
            narrowOpen = false
        }
    }

    /// Pays a charge (or, when it's paid, undoes it). A subscription's price for the next
    /// charge becomes its price. Weekly: an entry of its own for that date; monthly and yearly:
    /// `togglePaid` (marks the month paid and logs the payment).
    private func pay(_ c: BillCharge, _ L: Ledger) {
        if c.paid {
            unpay(c, L)
            return
        }
        var b: Bill = c.bill
        if b.sub, let n = b.nextAmt {
            b.amt = n
            b.nextAmt = nil
            store.save(b)
        }
        if c.weekly {
            let t = Tx(id: "bill-\(b.id)-\(c.iso)", date: c.iso, name: b.name, cat: b.cat, amt: b.amt, who: .joint,
                       type: .expense, note: nil, billId: b.id, acct: L.mainAccountId ?? "", to: nil, pot: nil,
                       potDir: nil, createdAt: Date(), debtId: nil, debtPart: nil)
            store.save(t)
        } else {
            store.togglePaid(BillRow(bill: b, due: c.iso, isPaid: false), account: L.mainAccountId)
        }
    }

    private func unpay(_ c: BillCharge, _ L: Ledger) {
        if c.weekly {
            if let t = c.payment { store.deleteEntry(t) }
        } else {
            store.togglePaid(BillRow(bill: c.bill, due: c.iso, isPaid: true), account: L.mainAccountId)
        }
    }

    private func backButton(_ label: String, hint: String, _ run: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.pick(reduce, Motion.spring)) { run() } } label: {
            LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 50, height: 50)
                .navGlass(radius: 25)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }
}

// MARK: - Charges

/// When a bill charges. Bills charge monthly on `day`. Subscriptions follow `cycle`: weekly
/// every 7 days from `anchor`, yearly on `anchor`'s month and day (both only from `anchor`
/// on; a subscription saved without an anchor counts from its day in this budget month),
/// monthly on `day`; none after `stopAfter`. (The Subscriptions page keeps its own copy.)
fileprivate enum BillsChargeDays {
    /// "week", "month" or "year" (bills are always "month").
    static func cycle(_ b: Bill) -> String {
        guard b.sub, let c = b.cycle, c == "week" || c == "year" else { return "month" }
        return c
    }

    static func isWeekly(_ b: Bill) -> Bool { cycle(b) == "week" }

    /// Every charge from `from` to `to` ("yyyy-MM-dd", both inclusive).
    static func dates(_ b: Bill, from: String, to: String, _ L: Ledger) -> [String] {
        guard from <= to else { return [] }
        let all: [String]
        switch cycle(b) {
        case "week": all = everyWeek(anchor: anchor(b, L), from: from, to: to)
        case "year": all = everyYear(anchor: anchor(b, L), from: from, to: to)
        default: all = everyMonth(day: b.day, from: from, to: to)
        }
        guard b.sub, let stop = b.stopAfter, stop.count == 10 else { return all }
        return all.filter { $0 <= stop }
    }

    static func anchor(_ b: Bill, _ L: Ledger) -> String {
        if let a = b.anchor, a.count == 10 { return a }
        return L.period.billDue(day: b.day)
    }

    /// On `day` (the last day of a shorter month) of each month in the range.
    static func everyMonth(day: Int, from: String, to: String) -> [String] {
        var out: [String] = []
        var m: String = String(from.prefix(7))
        let last: String = String(to.prefix(7))
        while m <= last && out.count < 60 {
            let iso: String = m + "-" + DateKit.pad(min(max(1, day), DateKit.daysIn(m)))
            if iso >= from && iso <= to { out.append(iso) }
            m = DateKit.addMonths(m, 1)
        }
        return out
    }

    static func everyWeek(anchor: String, from: String, to: String) -> [String] {
        let start: String = max(from, anchor)
        let gap: Int = Period.daysBetween(anchor, start)
        let k: Int = max(0, (gap + 6) / 7)
        var d: String = Period.addDays(anchor, 7 * k)
        var out: [String] = []
        while d <= to && out.count < 120 {
            out.append(d)
            d = Period.addDays(d, 7)
        }
        return out
    }

    static func everyYear(anchor: String, from: String, to: String) -> [String] {
        let p: [Int] = anchor.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]) else { return [] }
        var y: Int = max(Int(from.prefix(4)) ?? p[0], p[0])
        let last: Int = Int(to.prefix(4)) ?? y
        var out: [String] = []
        while y <= last {
            let ym: String = "\(y)-" + DateKit.pad(p[1])
            let iso: String = ym + "-" + DateKit.pad(min(p[2], DateKit.daysIn(ym)))
            if iso >= from && iso <= to && iso >= anchor { out.append(iso) }
            y += 1
        }
        return out
    }
}

/// One charge in this budget month.
fileprivate struct BillCharge: Identifiable {
    let bill: Bill
    /// "yyyy-MM-dd"
    let iso: String
    let paid: Bool
    let late: Bool
    /// Paid: what was logged; due: the price (a subscription's next price when it's set).
    let amt: Double
    /// Paid with an entry of its own (weekly subscriptions).
    let weekly: Bool
    /// Its payment entry, when there is one.
    let payment: Tx?

    var id: String { bill.id + "|" + iso }
    var day: Int { Int(iso.suffix(2)) ?? bill.day }
    var look: BillCalendar.Look { paid ? .paid : (late ? .late : .due) }

    var icon: String {
        if let i = bill.icon, !i.trimmingCharacters(in: .whitespaces).isEmpty { return i }
        return Catalog.emoji(bill.cat)
    }

    /// "Fri"
    var weekday: String {
        let wd: Int = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        return DateKit.weekdays[max(0, min(6, wd))]
    }
}

/// A month before this one, for "Last 3 months".
fileprivate struct BillsPast: Identifiable {
    /// "yyyy-MM" (the budget month's key)
    let id: String
    /// "Nov"
    let month: String
    /// "November"
    let monthLong: String
    let amt: Double
    let paid: Bool
}

/// Every charge of the budget month, worked out once per render.
fileprivate struct BillsMonth {
    let charges: [BillCharge]
    let byDay: [String: [BillCharge]]
    /// Bill payment entries by id, and by "billId|date".
    private let byId: [String: Tx]
    private let byDate: [String: Tx]

    init(_ L: Ledger) {
        var ids: [String: Tx] = [:]
        var dates: [String: Tx] = [:]
        for t in L.tx {
            guard let bid = t.billId else { continue }
            ids[t.id] = t
            dates[bid + "|" + t.date] = t
        }
        var out: [BillCharge] = []
        for b in L.bills {
            out.append(contentsOf: BillsMonth.chargesOf(b, L, ids, dates))
        }
        out.sort(by: BillsMonth.before)
        byId = ids
        byDate = dates
        charges = out
        byDay = Dictionary(grouping: out, by: { $0.iso })
    }

    /// By date, then the bigger first, then by name.
    private static func before(_ a: BillCharge, _ b: BillCharge) -> Bool {
        if a.iso != b.iso { return a.iso < b.iso }
        if a.amt != b.amt { return a.amt > b.amt }
        return a.bill.name < b.bill.name
    }

    /// A weekly charge's own entry, or a monthly / yearly one's ("bill-{id}-{yyyy-MM}").
    private static func findPayment(_ b: Bill, _ iso: String, weekly: Bool,
                                _ ids: [String: Tx], _ dates: [String: Tx]) -> Tx? {
        if weekly { return ids["bill-\(b.id)-\(iso)"] ?? dates[b.id + "|" + iso] }
        return ids["bill-\(b.id)-\(iso.prefix(7))"]
    }

    /// A bill's charges this budget month. Paused subscriptions and paid-off loans keep only
    /// the charges already paid.
    private static func chargesOf(_ b: Bill, _ L: Ledger, _ ids: [String: Tx], _ dates: [String: Tx]) -> [BillCharge] {
        let weekly: Bool = BillsChargeDays.isWeekly(b)
        let stopped: Bool = L.billEnded(b) || (b.sub && (b.paused ?? false))
        let price: Double = b.sub ? (b.nextAmt ?? b.amt) : b.amt
        var out: [BillCharge] = []
        for iso in BillsChargeDays.dates(b, from: L.period.from, to: L.period.to, L) {
            let t: Tx? = findPayment(b, iso, weekly: weekly, ids, dates)
            let paid: Bool = weekly ? (t != nil) : (b.paid[String(iso.prefix(7))] ?? false)
            if stopped && !paid { continue }
            let amt: Double = paid ? (t?.amt ?? b.amt) : price
            out.append(BillCharge(bill: b, iso: iso, paid: paid, late: !paid && iso < L.todayIso,
                                  amt: amt, weekly: weekly, payment: t))
        }
        return out
    }

    func charge(_ id: String?) -> BillCharge? {
        guard let id else { return nil }
        return charges.first { $0.id == id }
    }

    var paidTotal: Double { charges.filter { $0.paid }.reduce(0.0) { $0 + $1.amt } }
    var dueTotal: Double { charges.filter { !$0.paid }.reduce(0.0) { $0 + $1.amt } }
    var lateTotal: Double { charges.filter { $0.late }.reduce(0.0) { $0 + $1.amt } }
    var lateCount: Int { charges.filter { $0.late }.count }

    /// The three budget months before this one, where something was recorded.
    func history(_ b: Bill, _ L: Ledger) -> [BillsPast] {
        let weekly: Bool = BillsChargeDays.isWeekly(b)
        var out: [BillsPast] = []
        for k in 1...3 {
            let p: Period = L.period.shifted(-k)
            let dates: [String] = BillsChargeDays.dates(b, from: p.from, to: p.to, L)
            guard let first = dates.first else { continue }
            let short: String = DateKit.monthName(p.key, short: true)
            let long: String = DateKit.monthName(p.key)
            if weekly {
                let paid: [Tx] = dates.compactMap { BillsMonth.findPayment(b, $0, weekly: true, byId, byDate) }
                if paid.isEmpty { continue }
                let sum: Double = paid.reduce(0.0) { $0 + $1.amt }
                out.append(BillsPast(id: p.key, month: short, monthLong: long, amt: sum, paid: true))
            } else {
                guard let isPaid = b.paid[String(first.prefix(7))] else { continue }
                let t: Tx? = BillsMonth.findPayment(b, first, weekly: false, byId, byDate)
                out.append(BillsPast(id: p.key, month: short, monthLong: long, amt: t?.amt ?? b.amt, paid: isPaid))
            }
        }
        return out
    }
}

// MARK: - Pieces

/// The summary's ring (".ring", 64pt): r 26, 5pt; track white .12 (Paper ink .12), the paid
/// arc mint (Paper #1F7A5C) from the top, round ends; "71%" (14pt semibold) over "PAID"
/// (9pt medium, .06em, grey), 3 apart.
private struct BillsRing: View {
    var pct: Double
    var label: String

    var body: some View {
        ZStack {
            Circle().stroke(Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.12), lineWidth: 5)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(1, pct))))
                .stroke(Color.dyn(0x9FE8CF, 0x1F7A5C), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 3) {
                Text(label).font(BillCalendar.fixed(14, .semibold))
                    .lineBox(1, size: 14)
                Text("PAID").font(BillCalendar.fixed(9, .medium)).tracking(em: 0.06, size: 9)
                    .foregroundStyle(Tok.sub)
                    .lineBox(1, size: 9)
            }
            .lineLimit(1)
        }
        .frame(width: 52, height: 52)
        .frame(width: 64, height: 64)
        .accessibilityHidden(true)
    }
}

/// ".seg": 10pt, round ends: paid (lime to cyan), late (pink), still due (lavender to violet)
/// on the faint track.
private struct BillsSegBar: View {
    var paid: Double
    var late: Double
    var due: Double
    var total: Double

    var body: some View {
        GeometryReader { g in
            let t: Double = max(total, 1)
            let w: CGFloat = g.size.width
            HStack(spacing: 0) {
                Rectangle()
                    .fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: w * CGFloat(max(0, paid) / t))
                Rectangle()
                    .fill(Color(hex: 0xF5A0A4))
                    .frame(width: w * CGFloat(max(0, late) / t))
                Rectangle()
                    .fill(LinearGradient(colors: [Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: w * CGFloat(max(0, due) / t))
                Spacer(minLength: 0)
            }
        }
        .frame(height: 10)
        .background(BillCalendar.track)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// ".latep": ⚠️ and the words, 12pt semibold pink (Paper #B0353F) in a 1pt pill, 4 × 10.
private struct BillsLatePill: View {
    var text: String
    var body: some View {
        HStack(spacing: 6) {
            Text("⚠️").font(.system(size: 12))
            Text(text).font(.geist(12, .semibold))
        }
        .foregroundStyle(Tok.hot)
        .lineLimit(1)
        .padding(.vertical, 4).padding(.horizontal, 10)
        .overlay(Capsule().strokeBorder(Tok.hot, lineWidth: 1))
    }
}

/// ".lay": "⚠️ LATE" and the group's total, 11pt medium, .08em, grey; 16 above, 10 below,
/// 6 in. The box is 11pt tall, as on the board.
private struct BillsLay: View {
    var icon: String
    var title: String
    var sum: String
    @ScaledMetric(relativeTo: .body) private var trim: CGFloat = 1.65

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(icon + " " + title.uppercased()).lineLimit(1)
            Spacer(minLength: 8)
            Text(sum).lineLimit(1)
        }
        .font(.geist(11, .medium))
        .tracking(em: 0.08, size: 11)
        .foregroundStyle(Tok.sub)
        .padding(.vertical, -trim)
        .padding(.top, 16).padding(.horizontal, 6).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// ".chips8 span": 12pt on a faint pill (5 × 10) with a 1pt edge.
private struct BillsChip: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.text)
            .lineLimit(1)
            .padding(.vertical, 5).padding(.horizontal, 10)
            .background(Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)))
            .overlay(Capsule().strokeBorder(BillCalendar.track, lineWidth: 1))
    }
}

/// The ".chk" tick: M5 12.5 l4.5 4.5 L19 7.5 in a 24-unit box.
private struct BillsTick: Shape {
    func path(in r: CGRect) -> Path {
        let s: CGFloat = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 5 * s, y: r.minY + 12.5 * s))
        p.addLine(to: CGPoint(x: r.minX + 9.5 * s, y: r.minY + 17 * s))
        p.addLine(to: CGPoint(x: r.minX + 19 * s, y: r.minY + 7.5 * s))
        return p
    }
}

/// No bills yet (Duo5StatesEmpty): the 26pt emoji, 17pt semibold title (8pt below), the 14pt
/// note (line height 1.45, 6pt below) and a 44pt glass button 12pt below, in an 18pt card.
private struct BillsEmptyCard: View {
    var add: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("📅").font(.system(size: 26)).accessibilityHidden(true)
            Text("No bills yet").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text("Add rent, phone and subscriptions once, and Twofold reminds you before each one is due.")
                .font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Button("Add a bill", action: add)
                .buttonStyle(GlowStyle(compact: true, height: 44, fontSize: 14, hPad: 16))
                .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }
}
