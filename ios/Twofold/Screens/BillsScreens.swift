import SwiftUI

/// More › Bills (Bill8Duo, Bill8Fold, Bill8Up and their Paper twins).
/// - Left (open Duo) / top (folded, upright, ordinary iPhones): "More · December" over
///   "Bills" with a 🔁 Subs button (opens Subscriptions); the Bills | Spending switch
///   (Spending opens the spending calendar, `Route.spending`); then, day strip and calendar
///   first (pick 35): the tapped day (Fix28Bill, `CalendarDayStrip`: today until a day is
///   tapped, `router.billDay`) with its charges as buttons and, on a payday, the salaries coming
///   in; the calendar (`BillCalendar`): one coin a day with its picture, bigger when more goes
///   out, on the open Duo a week column with the heaviest week ahead in amber (folded and
///   upright: the picked week's total under the tapped day); then the summary card (the % paid
///   ring, "AED X to go · AED Y paid", the colour bar of paid, late and still due, and the
///   "1 late · AED 389" pill).
/// - Under it, the list: Late, Next 7 days and Later in the month, each row with its coin, day
///   and weekday, name, amount and a Pay hold button; the paid ones fold into one row of coins
///   that opens them (each with a tick to undo); "+ Add a bill".
/// - A charge (fix 7, Fix28Bill / Fix28Undo right pane; tap its row, or it above the calendar):
///   its coin (72 open, 76 folded, 104 upright), the amount 58pt without AED (✎ while still to
///   pay), one line "Due Fri, Dec 18 · Card ··0937" ("Paid today · …", "Late by 2 days · …");
///   the last three months and this one as four bars; Hold to pay (primary, 56pt) while still
///   to pay; Edit bill (the bill form; a weekly or yearly subscription: the subscription form);
///   lower down how often, the category and a subscription's year as chips, Manage (a
///   subscription: its page in Subscriptions), Not paid (once paid) and Delete (confirmed).
///   Budget's bill page is this same page (`embedded`). Touch and hold a row for Edit, Mark
///   paid / unpaid and Delete.
/// - Fix28Real: a charge still to pay has its amount as a button; it opens the keypad
///   (`BillAmountPad`) in place of the details: Just December (this payment) or Every month (the
///   bill from this month on), and Hold to pay the typed amount, dated today.
/// - Fix28Undo: paying and un-paying (anywhere on the page) show the one Undo bar (`BillPayKit`).
/// - Fix 16 (Skip a month): "⏸ Skip December" beside Edit bill, on a plain bill's page while that
///   month is still to pay (`BillSkip`). A skipped payment is neither due, late nor paid: it
///   leaves Still to pay, the groups and the summary, sits under "⏸ Skipped" at the end of the
///   list and as a faded coin on the calendar, and comes back next month by itself. Its page says
///   "Skipped in December" with Undo at the top (the shared Undo bar shows too, after skipping).
/// - Fix 17: at the foot, this phone's "Bill due" reminder switch (2 days before), then Add a bill.
/// Open Duo (Fix28Bill): the calendar and the list on the left up to the hinge, the picked
/// charge on the right (the next one to pay until one is picked; tapping a day picks its first
/// charge). Folded and upright: one column; a charge opens on its own page (`Route.billItem`,
/// this view with `item` set, "Bills" over its name), so there's one Back: the rail's when
/// folded, beside the title upright. Unfolded there, the two panes show with that charge picked;
/// deleted (here or on the other phone), the page goes back to Bills.
/// Subscriptions are bills with `sub`: weekly ones charge every 7 days from `anchor`, yearly
/// ones once a year on it, monthly ones on `day`; paused ones (and loans paid off) show only
/// charges already paid; nothing after `stopAfter`. A weekly charge's payment is its own entry
/// ("bill-{id}-{yyyy-MM-dd}"), since the month-keyed `paid` map holds one flag a month; monthly
/// and yearly charges use `paid["yyyy-MM"]` and `store.togglePaid` as before.
@MainActor
struct BillsView: View {
    /// `Route.billItem`: this charge on its own page (folded and upright): a charge's id
    /// ("<bill id>|<yyyy-MM-dd>") or a bill's id (its next charge to pay). nil: the list.
    var item: String?
    /// Fix 7: only the charge's page content (no title, no list), for Budget's bill page, so
    /// Budget opens this same page.
    var embedded = false
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Open Duo: the charge whose details show (`BillCharge.id`, or a bill's id); nil: the next
    /// one to pay.
    @State private var selected: String?
    @State private var deleting: Bill?
    /// A weekly or yearly subscription's form (the bill form only knows every month).
    @State private var subEditing: SubEdit?
    /// The paid ones are unfolded under their row of coins.
    @State private var showPaid = false
    /// Fix28Real: the charge whose amount is being typed (`BillCharge.id`), the keypad in place
    /// of its details.
    @State private var typing: String?
    /// Fix 17: this phone's "Bill due" switch, as shown.
    @State private var remindOn: Bool = LocalReminders.isOn(.billDue)

    init(item: String? = nil, embedded: Bool = false) {
        self.item = item
        self.embedded = embedded
        _selected = State(initialValue: item)
    }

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
        if let L = store.ledger() {
            let M = BillsMonth(L)
            // This charge's page while its bill is gone (folded or upright): back to Bills.
            let gone: Bool = !embedded && !wide && item != nil && itemCharge(M) == nil
            // A ZStack (not a Group) so the dialog and the sheet sit on one view that stays put
            // when the page switches between the charge's page and the panes (folding, unfolding).
            ZStack {
                if embedded {
                    // Budget's bill page (its own title and Back over it).
                    if let c = itemCharge(M) {
                        VStack(alignment: .leading, spacing: 0) { details(c, L, M) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if item != nil && !wide, let c = itemCharge(M) {
                    ItemPage(cap: router.titleUnder(.billItem(item ?? ""), or: "Bills"), title: c.bill.name) {
                        details(c, L, M)
                    }
                } else {
                    page(L, M)
                        .pageBackground()
                        .foregroundStyle(Tok.text)
                        .toolbar(.hidden, for: .navigationBar)
                }
            }
            // Fix 27: the usual green, at 42% (Fix28Bill), on the panes and a charge's page.
            .environment(\.pageGlow, .green)
            .confirmationDialog("Delete \(deleting?.name ?? "this bill")?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { b in
                Button("Delete", role: .destructive) {
                    if selected == b.id || selected?.hasPrefix(b.id + "|") == true { selected = nil }
                    store.deleteBill(b.id)
                }
            } message: { _ in
                Text("Payments already logged stay in Activity.")
            }
            .sheet(item: $subEditing) { e in SubEditSheet(editing: e.bill) }
            .onAppear { if gone { leaveItem() } }
            .onChange(of: gone) { _, now in
                if now { leaveItem() }
            }
        } else if embedded {
            EmptyView()
        } else {
            Color.clear
                .pageBackground()
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func page(_ L: Ledger, _ M: BillsMonth) -> some View {
        if wide {
            wideBody(L, M)
        } else {
            narrowBody(L, M)
        }
    }

    // MARK: Layouts

    /// Fix28Bill open Duo: the calendar and the list up to the hinge (18 top, 20 left, 14 right,
    /// 24 bottom), the picked charge to the rail (18 top, 14 left, 12 right), each scrolling on
    /// its own.
    private func wideBody(_ L: Ledger, _ M: BillsMonth) -> some View {
        GeometryReader { g in
            // The left pane ends on the hinge: half the whole screen, minus the leading inset.
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        calendarColumn(L, M)
                            .padding(.bottom, 12)
                        list(L, M)
                    }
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

    // MARK: Calendar side

    /// The page head, the Bills | Spending switch, then (pick 35) the tapped day and the
    /// calendar first, the summary under the calendar; 12 apart. No bills yet: the empty card
    /// in place of the tapped day.
    private func calendarColumn(_ L: Ledger, _ M: BillsMonth) -> some View {
        let days: [BillCalendar.Day] = calendarDays(L, M)
        return VStack(alignment: .leading, spacing: 12) {
            head(L)
            // Bills | Spending (Heat25*): Spending opens the spending calendar over Bills.
            SpendSwitch(picked: 0) { i in
                if i == 1 { withAnimation(Motion.pick(reduce, Motion.spring)) { router.open(.spending) } }
            }
            if L.bills.isEmpty {
                BillsEmptyCard { router.form = .bill(nil) }.rise(0)
            } else {
                dayStrip(L, M, days).rise(0)
            }
            BillCalendar(days: days, todayIso: L.todayIso, picked: shownDay(L), sizes: sizes,
                         money: L.money) { d in
                pickDay(d, L, M)
            }
            .rise(1)
            if !L.bills.isEmpty {
                summaryCard(L, M).rise(2)
            }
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
        // Fix 16: a skipped payment counts for nothing; a day of only skipped ones is faded.
        let live: [BillCharge] = list.filter { !$0.skipped }
        var paidAmt = 0.0
        var dueAmt = 0.0
        for c in live {
            if c.paid { paidAmt += c.amt } else { dueAmt += c.amt }
        }
        let late: Bool = live.contains { $0.late }
        let due: Bool = live.contains { !$0.paid }
        var look: BillCalendar.Look? = nil
        if !live.isEmpty {
            if late { look = .late } else if due { look = .due } else { look = .paid }
        } else if !list.isEmpty {
            look = .skipped
        }
        let square: Bool = !list.isEmpty && list.allSatisfy { $0.bill.sub }
        let top: BillCharge? = (live.isEmpty ? list : live).max { $0.amt < $1.amt }
        let payday: Bool = BillCalendar.isPayday(iso, L)
        let today: Bool = iso == L.todayIso
        var aria: String = DateKit.monthName(String(iso.prefix(7))) + " \(d)"
        if today { aria += ", today" }
        if !live.isEmpty {
            aria += ", " + MSKit.count(live.count, "charge") + ", " + L.money.f(paidAmt + dueAmt)
            aria += late ? ", late" : (due ? ", due" : ", paid")
        }
        let skippedNames: [String] = list.filter { $0.skipped }.map { $0.bill.name }
        if !skippedNames.isEmpty { aria += ", skipped: " + skippedNames.joined(separator: ", ") }
        if payday { aria += ", payday" }
        // The badge counts what's paid or due; a day of only skipped ones shows one faded coin.
        let count: Int = live.isEmpty ? min(list.count, 1) : live.count
        return BillCalendar.Day(iso: iso, day: d, monthMark: mark, count: count, paidAmt: paidAmt, dueAmt: dueAmt,
                                look: look, square: square, emoji: top?.icon ?? "", today: today,
                                past: iso < L.todayIso, payday: payday, aria: aria)
    }

    // MARK: The tapped day

    /// Fix28Bill ".dstp": the day shown above the calendar (today until one is tapped), its
    /// charges as buttons (the open Duo rings the one on the right) and, on a payday, the
    /// salaries; "Nothing due" when nothing goes out. Folded and upright (no week column, fix 6)
    /// the picked week's total sits under it.
    private func dayStrip(_ L: Ledger, _ M: BillsMonth, _ days: [BillCalendar.Day]) -> some View {
        let iso: String = shownIso(L)
        let list: [BillCharge] = M.byDay[iso] ?? []
        let pay: [Income] = incomes(on: iso, L)
        let on: String? = wide ? current(M)?.id : nil
        var items: [CalendarDayStrip.Item] = list.map { stripItem($0, on: on, L) }
        if !pay.isEmpty { items.append(salaryItem(pay, L)) }
        let d: Int = Int(iso.suffix(2)) ?? 1
        let wd: Int = DateKit.cal.component(.weekday, from: DateKit.date(iso)) - 1
        let weekday: String = DateKit.weekdays[max(0, min(6, wd))]
        let note: String? = sizes.hasWeeks ? nil : weekNote(d, days, L)
        // Fix 33f: the day's total under the date.
        // Skipped charges (fix 16) add nothing to the day.
        let counted: [BillCharge] = list.filter { !$0.skipped }
        let sum: Double = counted.reduce(0.0) { $0 + $1.amt }
        let total: String? = counted.isEmpty ? nil : L.money.num(sum)
        var aria: String = dayAria(iso, L)
        if !counted.isEmpty { aria += ", " + L.money.f(sum) + " going out" }
        return CalendarDayStrip(weekday: weekday, day: d, aria: aria, items: items,
                                empty: "Nothing due", note: note, total: total, iso: iso) { id in
            openCharge(id)
        }
    }

    /// "Dec 13 – 19 · 3,641 going out, 3,291 still to pay" (and ", the heaviest week ahead"):
    /// the week column's figures for the picked week.
    private func weekNote(_ day: Int, _ days: [BillCalendar.Day], _ L: Ledger) -> String? {
        guard let w = BillCalendar.week(containing: day, in: days, todayIso: L.todayIso), !w.first.isEmpty else { return nil }
        let from: String = BillCalendar.monthDay(w.first)
        let sameMonth: Bool = w.first.prefix(7) == w.last.prefix(7)
        let lastDay: String = String(Int(w.last.suffix(2)) ?? 1)
        let to: String = sameMonth ? lastDay : BillCalendar.monthDay(w.last)
        let span: String = w.first == w.last ? from : from + " – " + to
        if w.total < 0.5 { return span + " · nothing going out" }
        var out: String = span + " · " + L.money.num(w.total) + " going out"
        if w.due < 0.5 {
            out += ", all paid"
        } else if w.paid >= 0.5 {
            out += ", " + L.money.num(w.due) + " still to pay"
        }
        if w.hot { out += ", the heaviest week ahead" }
        return out
    }

    /// "Friday, December 18, today"
    private func dayAria(_ iso: String, _ L: Ledger) -> String {
        let d: Int = Int(iso.suffix(2)) ?? 1
        var out: String = HeatLook.weekdayName(iso) + ", " + DateKit.monthName(String(iso.prefix(7))) + " \(d)"
        if iso == L.todayIso { out += ", today" }
        return out
    }

    private func stripItem(_ c: BillCharge, on: String?, _ L: Ledger) -> CalendarDayStrip.Item {
        var aria: String = "\(c.bill.name), \(L.money.f(c.amt))"
        if c.skipped {
            aria = "\(c.bill.name), skipped this month"
        } else {
            aria += c.late ? ", late" : (c.paid ? ", paid" : ", due")
        }
        if c.bill.sub { aria += ", subscription" }
        let hint: String = wide ? "Shows it on the right" : "Opens its page"
        let amount: String = c.skipped ? "Skipped" : L.money.num(c.amt)
        return CalendarDayStrip.Item(id: c.id, emoji: c.icon, look: c.look, square: c.bill.sub, name: c.bill.name,
                                     amount: amount, aria: aria, hint: hint, selected: c.id == on)
    }

    /// The pay landing that day: it reads out, there's no page for it.
    private func salaryItem(_ pay: [Income], _ L: Ledger) -> CalendarDayStrip.Item {
        var names: [String] = []
        for p in pay where !names.contains(L.name(p.who)) { names.append(L.name(p.who)) }
        let total: Double = pay.reduce(0.0) { $0 + $1.amt }
        let title: String = pay.count > 1 ? "Salaries in" : "Salary in"
        let aria: String = "\(title), \(L.money.f(total)), " + names.joined(separator: " and ")
        return CalendarDayStrip.Item(id: "pay", emoji: "💰", look: .payday, name: title,
                                     amount: "+" + L.money.num(total), aria: aria, hint: nil)
    }

    // MARK: List side

    /// Open Duo: the right pane's title (12pt caption over 26pt), then the picked charge (the
    /// next one to pay until one is picked).
    @ViewBuilder
    private func rightPane(_ L: Ledger, _ M: BillsMonth) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let c = current(M) {
                paneTitle(cap: c.bill.sub ? "Subscription" : "Bill", title: c.bill.name)
                details(c, L, M)
            } else {
                paneTitle(cap: "Bills", title: L.monthName)
                softCard(L.bills.isEmpty ? "Add a bill and its details show here." : "Nothing goes out in \(L.monthName).")
            }
        }
    }

    private func paneTitle(cap: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(cap)
            Text(title).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The month's charges grouped; then this phone's "Bill due" switch (fix 17) and "+ Add a bill".
    @ViewBuilder
    private func list(_ L: Ledger, _ M: BillsMonth) -> some View {
        monthList(L, M)
        reminderCard(L)
        Button { router.form = .bill(nil) } label: { Text("＋ Add a bill") }
            .buttonStyle(GlowStyle(compact: true, full: true, height: 48, fontSize: 15))
            .accessibilityLabel("Add a bill")
    }

    @ViewBuilder
    private func monthList(_ L: Ledger, _ M: BillsMonth) -> some View {
        let unpaid: [BillCharge] = M.charges.filter { !$0.paid && !$0.skipped }
        let skipped: [BillCharge] = M.charges.filter { $0.skipped }
        let late: [BillCharge] = unpaid.filter { $0.late }
        let soon: [BillCharge] = unpaid.filter { !$0.late && L.daysUntil($0.iso) <= 7 }
        let later: [BillCharge] = unpaid.filter { !$0.late && L.daysUntil($0.iso) > 7 }
        let paid: [BillCharge] = M.charges.filter { $0.paid }
        // Open Duo: the row whose details are on the right is ringed.
        let on: String? = wide ? current(M)?.id : nil
        group("⚠️", "Late", late, on, L)
        group("⏳", "Next 7 days", soon, on, L)
        group("🗓️", "Later in \(L.monthName)", later, on, L)
        // Fix 16: skipped this month (no total: nothing goes out).
        group("⏸", "Skipped", skipped, on, L, total: false)
        if unpaid.isEmpty && !L.bills.isEmpty {
            softCard(paid.isEmpty ? "Nothing to pay in \(L.monthName)." : "Everything for \(L.monthName) is paid.")
                .padding(.top, 4)
        }
        if !paid.isEmpty {
            paidRow(paid, L)
            if showPaid {
                rowsCard(paid, on, L)
                    .transition(.opacity)
            }
        }
    }

    /// ".lay" (11pt medium caps, 16 above, 10 below) and its card of rows.
    @ViewBuilder
    private func group(_ icon: String, _ title: String, _ rows: [BillCharge], _ on: String?, _ L: Ledger,
                       total: Bool = true) -> some View {
        if !rows.isEmpty {
            BillsLay(icon: icon, title: title, sum: total ? L.money.f(rows.reduce(0.0) { $0 + $1.amt }) : "")
            rowsCard(rows, on, L)
        }
    }

    /// The pay landing on a day (each income on its day, the last day of a short month).
    private func incomes(on iso: String, _ L: Ledger) -> [Income] {
        let d = Int(iso.suffix(2)) ?? 0
        let dim = DateKit.daysIn(String(iso.prefix(7)))
        return L.household.incomes.filter { $0.amt > 0 && min($0.day, dim) == d }
    }

    /// Fix 17 (Bill8* "🔔 2 days before", Duo5SplitBills "Remind us 2 days before"): this phone's
    /// Bill due switch, the same one as in Settings › Reminders. Turning it on asks for
    /// notifications here, in context, the first time.
    private func reminderCard(_ L: Ledger) -> some View {
        SwitchRow(title: "🔔 Remind us 2 days before", sub: "Every bill, on this phone",
                  isOn: Binding<Bool>(get: { remindOn }, set: { (v: Bool) in setRemind(v) }), first: true)
            .padding(.horizontal, 16).padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground() }
            .padding(.bottom, 12)
            .onAppear { remindOn = LocalReminders.isOn(.billDue) }
    }

    private func setRemind(_ on: Bool) {
        remindOn = on
        LocalReminders.set(.billDue, on: on)
        guard on else { return }
        Task { @MainActor in
            guard await LocalReminders.requestIfNeeded(), let L = store.ledger() else { return }
            ReminderSync.scheduleBillDue(L)
        }
    }

    private func softCard(_ text: String) -> some View {
        Text(text).font(.geist(14)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .glassCard(vertical: 14, horizontal: 16)
            .padding(.bottom, 12)
    }

    /// ".card" 2 × 14 (12 on the right): the rows, a hairline between them.
    private func rowsCard(_ rows: [BillCharge], _ on: String?, _ L: Ledger) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, c in
                row(c, first: k == 0, on: c.id == on, L)
            }
        }
        .padding(.vertical, 2).padding(.leading, 14).padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground() }
        .padding(.bottom, 12)
    }

    /// ".brow8" (8pt above and below): the 34pt coin (36 folded and upright), the day (15pt
    /// semibold) over its weekday (10pt caps), the name (15pt medium) over the amount (13pt;
    /// a late one adds "· Late by 1 day" in words, in the warning colour), 10 apart; then Pay
    /// (hold, 44 × 76) or, when paid, the 44pt tick that undoes it. Open Duo: the row shown on
    /// the right has Fix28Bill's ".lb.on" ring (10 out each side, 18 corners, the faint wash
    /// and a 1.5pt mint edge).
    private func row(_ c: BillCharge, first: Bool, on: Bool, _ L: Ledger) -> some View {
        let amount: String = L.money.f(c.amt)
        let skippedText: String = BillSkip.label(ym: String(c.iso.prefix(7)))
        let lateDays: Int = max(1, Period.daysBetween(c.lastDay, L.todayIso))
        let lateBy: String? = c.late ? "Late by " + MSKit.count(lateDays, "day") : nil
        // Your parents' rent inside its window (its day went by, not late yet): "by Dec 3".
        let inWindow: Bool = !c.paid && !c.late && !c.skipped && c.iso <= L.todayIso
        let byWhen: String? = inWindow ? c.payBy.map { "by " + RentJar.shortDay($0) } : nil
        var aria: String = "\(c.bill.name), \(c.weekday) \(c.day), \(amount)"
        if c.skipped { aria = "\(c.bill.name), \(c.weekday) \(c.day), \(skippedText)" }
        if let lateBy { aria += ", " + lateBy.lowercased() } else if c.paid { aria += ", paid" }
        if let byWhen { aria += ", due " + byWhen }
        if c.bill.sub { aria += ", subscription" }
        let hint: String = wide ? "Shows it on the right. Touch and hold for more" : "Opens its page. Touch and hold for more"
        return HStack(spacing: 10) {
            Button { openCharge(c.id) } label: {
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
                        if c.skipped {
                            Text(skippedText).font(.geist(13, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
                        } else {
                            amountLine(amount, lateBy: lateBy, byWhen: byWhen)
                        }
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
            .accessibilityHint(hint)
            .contextMenu { menu(c, L) }
            if c.paid {
                undoButton(c, L)
            } else if c.skipped {
                // Its page has Undo; the row only opens it.
                EmptyView()
            } else {
                HoldButton("Pay", doneTitle: "Paid", done: false, holdingTitle: "Keep holding", compact: true,
                           voiceLabel: "\(c.bill.name), \(amount)", height: 44, fontSize: 14, hPad: 25,
                           onConfirm: { pay(c, L) })
            }
        }
        .padding(.vertical, 8)
        .background {
            if on {
                let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                shape.fill(BillsView.pickedWash)
                    .overlay(shape.strokeBorder(Tok.cap, lineWidth: 1.5))
                    .padding(.horizontal, -10)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if !first && !on {
                Rectangle().fill(BillsView.rowLine).frame(height: 1)
            }
        }
    }

    /// The row's second line: the amount, and for a late one "· Late by 2 days" in words (your
    /// parents' rent inside its window: "· by Dec 3").
    private func amountLine(_ amount: String, lateBy: String?, byWhen: String? = nil) -> some View {
        let base: Text = Text(amount).foregroundStyle(Tok.sub)
        var line: Text = base
        if let lateBy {
            let words: Text = Text(" · " + lateBy).foregroundStyle(Tok.hot)
            line = base + words
        } else if let byWhen {
            let words: Text = Text(" · " + byWhen).foregroundStyle(Tok.sub)
            line = base + words
        }
        return line.font(.geist(13, .medium))
            .lineLimit(1).minimumScaleFactor(0.85)
    }

    /// Fix28Bill `--zw`: the picked row's wash.
    private static let pickedWash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)

    @ViewBuilder
    private func menu(_ c: BillCharge, _ L: Ledger) -> some View {
        Button { edit(c.bill) } label: { Label("Edit", systemImage: "pencil") }
        if c.skipped {
            Button { unskip(c) } label: {
                Label("Bring back \(DateKit.monthName(String(c.iso.prefix(7))))", systemImage: "arrow.uturn.backward")
            }
        } else {
            Button { pay(c, L) } label: {
                Label(c.paid ? "Mark unpaid" : "Mark paid", systemImage: c.paid ? "arrow.uturn.backward" : "checkmark")
            }
            if canSkip(c, L) {
                Button { skip(c) } label: {
                    Label("Skip \(DateKit.monthName(String(c.iso.prefix(7))))", systemImage: "pause")
                }
            }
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
        if typing == c.id && !c.paid && !c.skipped {
            amountPad(c, L)
        } else {
            chargeDetails(c, L, M)
        }
    }

    /// Fix28Real: the amount typed on the keypad. Hold to pay logs it, dated today: just this
    /// month's payment, or the bill's amount from this month on.
    private func amountPad(_ c: BillCharge, _ L: Ledger) -> some View {
        BillAmountPad(name: c.bill.name, planned: c.amt, monthName: DateKit.monthName(String(c.iso.prefix(7))),
                      weekly: c.weekly, money: L.money,
                      onCancel: { withAnimation(Motion.pick(reduce, Motion.quick)) { typing = nil } },
                      onPay: { v, every in
                          let change: Bill? = BillPayKit.change(c.bill, due: c.iso, weekly: c.weekly, amount: v, everyMonth: every)
                          BillPayKit.pay(c.bill, due: c.iso, weekly: c.weekly, amount: v, change: change, L, store, router)
                          withAnimation(Motion.pick(reduce, Motion.quick)) { typing = nil }
                      })
            .id("pad-" + c.id)
            .padding(.bottom, 12)
    }

    /// Fix 7 (Fix28Bill, Fix28Undo right pane): the hero card, the last three months and this
    /// one, Hold to pay while still to pay, Edit bill; lower down the facts, Manage, Not paid and
    /// Delete. Paying and un-paying show the one Undo bar (`BillPayKit`).
    @ViewBuilder
    private func chargeDetails(_ c: BillCharge, _ L: Ledger, _ M: BillsMonth) -> some View {
        if c.skipped {
            // Fix 16: "Skipped in December" with Undo, over the hero (Fix28Bill's ".und").
            BillsSkippedLine(text: BillSkip.label(ym: String(c.iso.prefix(7))), name: c.bill.name) { unskip(c) }
                .padding(.bottom, 12)
                .transition(.opacity)
        }
        detailCard(c, L)
            .rise(0)
            .id(c.id)
            .padding(.bottom, 12)
        historyCard(c, L, M)
        if !c.paid && !c.skipped {
            payHold(c, L)
                .padding(.bottom, 10)
                .transition(.opacity)
        }
        editRow(c, L)
        lowerDown(c, L)
        Text("Payments already logged stay in Activity.")
            .font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10).padding(.horizontal, 4)
    }

    /// The charge's coin: 72 open, 76 folded, 104 upright and on iPhones.
    private var heroCoin: CGFloat { wide ? 72 : (railShown ? 76 : 104) }

    /// ".bhero" (20 top, 18 sides and bottom, centred): the coin (14 below; a tick once paid),
    /// the amount, then one 14pt grey line: when (late in the warning colour, in words) and the
    /// account it's paid from. The name is the page's title, so it isn't repeated here.
    private func detailCard(_ c: BillCharge, _ L: Ledger) -> some View {
        let size: CGFloat = heroCoin
        let emoji: CGFloat = (size * 0.56).rounded()
        let tick: CGFloat = size >= 100 ? 28 : 22
        let when: String = whenLine(c, L)
        return VStack(spacing: 0) {
            BillCalendar.Coin(look: c.look, square: c.bill.sub, size: size, emoji: c.icon, emojiSize: emoji,
                              tick: c.paid, tickSize: tick)
                .padding(.bottom, 14)
            amountLine(c, L)
            Text(when).font(.geist(14)).foregroundStyle(c.late ? Tok.hot : Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20).padding(.horizontal, 18).padding(.bottom, 18)
        .background { GlassCardBackground() }
        // Still to pay, the amount is its own button (Fix28Real), so the card isn't one element.
        .accessibilityElement(children: (c.paid || c.skipped) ? .combine : .contain)
    }

    /// ".amb": the amount 58pt semibold (−0.05em, even digits) without AED. Still to pay
    /// (Fix28Real): a button with a 36pt ✎ disc (16pt), 10 apart, that opens the keypad to type
    /// the real amount.
    @ViewBuilder
    private func amountLine(_ c: BillCharge, _ L: Ledger) -> some View {
        let figure = Text(L.money.num(c.amt))
            .font(.geist(58, .semibold).monospacedDigit())
            .tracking(em: -0.05, size: 58)
            .lineBox(1, size: 58)
            .lineLimit(1).minimumScaleFactor(0.5)
        if c.paid || c.skipped {
            figure
                .foregroundStyle(c.skipped ? Tok.sub : Tok.text)
                .frame(minHeight: 64)
                .accessibilityLabel(c.skipped ? "\(L.money.f(c.amt)), skipped" : L.money.f(c.amt))
        } else {
            Button {
                withAnimation(Motion.pick(reduce, Motion.quick)) { typing = c.id }
            } label: {
                HStack(spacing: 10) {
                    figure.foregroundStyle(Tok.text)
                    Text("✎").font(.geist(16))
                        .foregroundStyle(Tok.text)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(BillAmountPad.wash))
                        .overlay(Circle().strokeBorder(BillAmountPad.line, lineWidth: 1))
                }
                .frame(minHeight: 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.97))
            .accessibilityLabel("\(L.money.f(c.amt)). Change the amount")
            .accessibilityHint("Type what this payment really is")
        }
    }

    /// "Due Fri, Dec 18 · Card ··0937", "Due today · …", "Late by 2 days · …", "Paid today · …",
    /// "Paid Dec 12 · …".
    private func whenLine(_ c: BillCharge, _ L: Ledger) -> String {
        var out: String
        if c.skipped {
            // Fix 16: neither due nor late; no account (nothing is paid from it).
            return "Skipped · was due " + RenewalCheck.dayLabel(c.iso)
        }
        if c.paid {
            if let t = c.payment {
                out = t.date == L.todayIso ? "Paid today" : "Paid " + BillCalendar.monthDay(t.date)
            } else {
                out = "Paid"
            }
        } else if c.late {
            let n: Int = max(1, Period.daysBetween(c.lastDay, L.todayIso))
            out = "Late by " + MSKit.count(n, "day")
        } else if let by = c.payBy, c.iso <= L.todayIso {
            // Your parents' rent, inside its window: due until its last day.
            out = by == L.todayIso ? "Due today, its last day" : "Due by " + RenewalCheck.dayLabel(by)
        } else if c.iso == L.todayIso {
            out = "Due today"
        } else if let by = c.payBy {
            out = "Due " + RenewalCheck.dayLabel(c.iso) + " to " + RenewalCheck.dayLabel(by)
        } else {
            out = "Due " + RenewalCheck.dayLabel(c.iso)
        }
        if let a = account(c.bill, L) { out += " · " + a }
        return out
    }

    /// ".h3" in a card (16 × 18): the three months before this one (where something was
    /// recorded) and this one as bars, 10 apart, up to 64 wide with 12pt corners, 14 + 50 × the
    /// share of the biggest high; the amount (14pt) over each, the month (12pt grey) under.
    /// Paid months cyan, a month not paid outlined in the warning colour, this month lime with
    /// a dashed edge. Nothing recorded before: no card.
    @ViewBuilder
    private func historyCard(_ c: BillCharge, _ L: Ledger, _ M: BillsMonth) -> some View {
        // Oldest first.
        let past: [BillsPast] = Array(M.history(c.bill, L).reversed())
        if !past.isEmpty {
            let mine: [BillCharge] = M.charges.filter { $0.bill.id == c.bill.id }
            let now: Double = mine.reduce(0.0) { $0 + $1.amt }
            let pastTop: Double = past.map(\.amt).max() ?? 0
            let top: Double = max(1, max(now, pastTop))
            let monthShort: String = DateKit.monthName(L.period.key, short: true)
            let skippedNow: Bool = !mine.isEmpty && mine.allSatisfy { $0.skipped }
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(past) { h in
                    historyBar(L.money.num(h.amt), h.month, share: h.amt / top, look: h.paid ? .paid : .late)
                }
                if skippedNow {
                    historyBar("Skipped", monthShort, share: 0, look: .skipped)
                } else {
                    historyBar(L.money.num(now), monthShort, share: now / top, look: .due)
                }
            }
            .frame(height: 112)
            .padding(.top, 4)
            .padding(.vertical, 16).padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background { GlassCardBackground() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(historyAria(past, now: now, skipped: skippedNow, L))
            .rise(1)
            .padding(.bottom, 12)
        }
    }

    /// "The last three months and this one: September, AED 342, paid; …; December, AED 350".
    private func historyAria(_ past: [BillsPast], now: Double, skipped: Bool, _ L: Ledger) -> String {
        var parts: [String] = []
        for h in past {
            parts.append("\(h.monthLong), \(L.money.f(h.amt)), " + (h.paid ? "paid" : "not paid"))
        }
        parts.append(skipped ? "\(L.monthName), skipped" : "\(L.monthName), \(L.money.f(now))")
        let head: String = past.count == 3 ? "The last three months and this one: " : "The months before and this one: "
        return head + parts.joined(separator: "; ")
    }

    /// One bar: `look` .paid (a month paid: cyan), .late (not paid: outlined), .due (this month:
    /// lime, dashed edge).
    private func historyBar(_ amount: String, _ month: String, share: Double, look: BillCalendar.Look) -> some View {
        let h: CGFloat = 14 + 50 * CGFloat(max(0, min(1, share)))
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let cyan = LinearGradient(colors: [Color(hex: 0x8FE3F0), Color(hex: 0x8FE3F0, opacity: 0.25)],
                                  startPoint: .top, endPoint: .bottom)
        let lime = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0xD8F59A, opacity: 0.3)],
                                  startPoint: .top, endPoint: .bottom)
        return VStack(spacing: 6) {
            Text(amount).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
            ZStack {
                switch look {
                case .due:
                    shape.fill(lime)
                    shape.strokeBorder(BillsView.limeEdge, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                case .late:
                    shape.fill(Tok.hot.opacity(0.12))
                    shape.strokeBorder(Tok.hot, lineWidth: 1.5)
                case .skipped:
                    shape.fill(BillCalendar.track)
                    shape.strokeBorder(Tok.sub, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                default:
                    shape.fill(cyan)
                }
            }
            .frame(maxWidth: 64)
            .frame(height: h)
            Text(month).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    /// This month's bar's dashed edge (#D8F59A; Paper a deeper lime so it shows on the light
    /// card).
    private static let limeEdge = Color.dyn(0xD8F59A, 0x7DA531)

    /// Hold to pay (".gb": primary, 56pt, 16pt semibold, full width), while still to pay. Once
    /// paid it gives way (the Undo bar shows; Not paid sits lower down).
    private func payHold(_ c: BillCharge, _ L: Ledger) -> some View {
        let amount: String = L.money.num(c.amt)
        return HoldButton("Hold to pay \(amount)", doneTitle: "Paid", done: false,
                          holdingTitle: "Keep holding", kind: .primary, full: true,
                          voiceLabel: "Pay \(c.bill.name), \(L.money.f(c.amt))",
                          height: 56, fontSize: 16, weight: .semibold,
                          onConfirm: { pay(c, L) })
    }

    /// ".fx": Edit bill (".gg" 48pt, 14pt) and, while the month is still to pay on a plain bill,
    /// "⏸ Skip December" (fix 16) beside it, half each.
    private func editRow(_ c: BillCharge, _ L: Ledger) -> some View {
        let month: String = DateKit.monthName(String(c.iso.prefix(7)))
        return HStack(spacing: 8) {
            Button { edit(c.bill) } label: { Text("✎ Edit bill") }
                .buttonStyle(GlowStyle(compact: true, full: true, height: 48, fontSize: 14, hPad: 10))
                .accessibilityLabel("Edit bill")
            if !c.paid && !c.skipped && canSkip(c, L) {
                Button { skip(c) } label: { Text("⏸ Skip \(month)").lineLimit(1).minimumScaleFactor(0.8) }
                    .buttonStyle(GlowStyle(compact: true, full: true, height: 48, fontSize: 14, hPad: 10))
                    .accessibilityLabel("Skip \(month)")
                    .accessibilityHint("Leaves \(c.bill.name) out of \(month). It comes back next month")
                    .transition(.opacity)
            }
        }
    }

    /// Lower down: how often, the category and a subscription's year as chips (12pt, 6 apart),
    /// then Manage (a subscription), Not paid (once paid) and Delete (44pt pills, 8 apart).
    private func lowerDown(_ c: BillCharge, _ L: Ledger) -> some View {
        let b: Bill = c.bill
        let chips: [String] = chipTexts(c, L)
        return VStack(alignment: .leading, spacing: 12) {
            BillCalendar.Flow(spacing: 6, lineSpacing: 6) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, t in
                    BillsChip(text: t)
                }
            }
            BillCalendar.Flow(spacing: 8, lineSpacing: 8) {
                if b.sub {
                    Button { withAnimation(Motion.pick(reduce)) { router.open(.subItem(b.id)) } } label: { Text("🔁 Manage") }
                        .buttonStyle(BillsView.pill)
                        .accessibilityLabel("Manage in Subscriptions")
                }
                if c.paid {
                    Button { pay(c, L) } label: { Text("↩︎ Not paid") }
                        .buttonStyle(BillsView.pill)
                        .accessibilityLabel("Mark as not paid")
                        .accessibilityHint("Takes this month's payment out, with Undo")
                }
                Button { deleting = b } label: { Text("🗑️ Delete") }
                    .buttonStyle(BillsView.pill)
                    .accessibilityLabel("Delete")
            }
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 🔁 how often and the category; a subscription also what it takes a year, its next price
    /// once paid and its last charge. (The date and the account are on the line under the amount.)
    private func chipTexts(_ c: BillCharge, _ L: Ledger) -> [String] {
        let b = c.bill
        var out: [String] = ["🔁 " + repeats(b), Catalog.emoji(b.cat) + " " + L.categoryName(b.cat)]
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
    /// ("Joint ··4821"); nil when there's no account yet.
    private func account(_ b: Bill, _ L: Ledger) -> String? {
        var acctId: String? = L.mainAccountId
        if let did = b.debtId, let d = L.debts.first(where: { $0.id == did }), let a = d.acct,
           L.accounts.contains(where: { $0.id == a }) {
            acctId = a
        }
        guard let found = acctId, let a = L.accounts.first(where: { $0.id == found }) else { return nil }
        if let l4 = a.last4, !l4.isEmpty { return a.name + " ··" + l4 }
        return a.name
    }

    // MARK: Actions

    /// The day shown above the calendar: the one tapped (in this budget month), else today.
    private func shownIso(_ L: Ledger) -> String {
        router.billDay.flatMap { L.period.date(forDay: $0) } ?? L.todayIso
    }

    private func shownDay(_ L: Ledger) -> Int? {
        Int(shownIso(L).suffix(2))
    }

    /// A day: shown above the calendar. Open Duo: its first charge on the right too.
    private func pickDay(_ d: Int, _ L: Ledger, _ M: BillsMonth) {
        let iso: String? = L.period.date(forDay: d)
        let list: [BillCharge] = iso.flatMap { M.byDay[$0] } ?? []
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            router.billDay = d
            if wide, let c = list.first { selected = c.id }
        }
        guard let iso else { return }
        let what: String = list.isEmpty ? "nothing due" : list.map { $0.bill.name }.joined(separator: ", ")
        AccessibilityNotification.Announcement("\(dayAria(iso, L)): \(what), above the calendar").post()
    }

    /// Open Duo: the charge on the right. Folded and upright: its own page.
    private func openCharge(_ id: String) {
        if wide {
            withAnimation(Motion.pick(reduce, Motion.quick)) { selected = id; typing = nil }
        } else {
            withAnimation(Motion.pick(reduce)) { router.open(.billItem(id)) }
        }
    }

    /// Open Duo: the picked charge; nothing picked (or it's since gone): the next one to pay, else
    /// the month's first.
    private func current(_ M: BillsMonth) -> BillCharge? {
        if let c = resolve(selected, M) { return c }
        return M.charges.first { !$0.paid && !$0.skipped } ?? M.charges.first
    }

    /// The charge this page was opened on (`Route.billItem`), while its bill has one this month.
    private func itemCharge(_ M: BillsMonth) -> BillCharge? {
        resolve(item, M)
    }

    /// A charge's id, or a bill's id: that bill's next charge to pay, else its first this month.
    private func resolve(_ id: String?, _ M: BillsMonth) -> BillCharge? {
        guard let id, !id.isEmpty else { return nil }
        if let c = M.charge(id) { return c }
        let bid: String = id.split(separator: "|").first.map(String.init) ?? id
        let mine: [BillCharge] = M.charges.filter { $0.bill.id == bid }
        return mine.first { !$0.paid && !$0.skipped } ?? mine.first
    }

    /// Off this charge's page, once (only when it's the page on top).
    private func leaveItem() {
        if let item, router.path.last == Route.billItem(item) { router.back() }
    }

    /// Quick fix 2: a weekly or yearly subscription edits in the subscription form (Week, Month,
    /// Year and its next charge); bills and monthly ones in the bill form.
    private func edit(_ b: Bill) {
        if b.sub && BillsChargeDays.cycle(b) != "month" {
            subEditing = SubEdit(bill: b)
        } else {
            router.form = .bill(b)
        }
    }

    /// Pays a charge (or, when it's paid, undoes it). A subscription's price for the next
    /// charge becomes its price. Weekly: an entry of its own for that date; monthly and yearly:
    /// `togglePaid` (marks the month paid and logs the payment).
    /// Fix28Undo: both offer the one Undo bar (`BillPayKit`).
    private func pay(_ c: BillCharge, _ L: Ledger) {
        if c.paid {
            unpay(c, L)
            return
        }
        if typing == c.id { typing = nil }
        BillPayKit.pay(c.bill, due: c.iso, weekly: c.weekly, L, store, router)
    }

    private func unpay(_ c: BillCharge, _ L: Ledger) {
        BillPayKit.unpay(c.bill, due: c.iso, weekly: c.weekly, payment: c.payment, L, store, router)
    }

    /// Fix 16: a plain bill (not a subscription, a loan's installment or your parents' cheque).
    private func canSkip(_ c: BillCharge, _ L: Ledger) -> Bool {
        !c.weekly && BillSkip.canSkip(c.bill, parentsBill: L.household.parentsBill)
    }

    private func skipUndoText(_ c: BillCharge) -> String {
        "\(c.bill.name) skipped in \(DateKit.monthName(String(c.iso.prefix(7))))"
    }

    /// Fix 16: leaves this month's payment out ("Phone bills skipped in December · Undo").
    private func skip(_ c: BillCharge) {
        let ym: String = String(c.iso.prefix(7))
        let id: String = c.bill.id
        let name: String = c.bill.name
        let month: String = DateKit.monthName(ym)
        if typing == c.id { typing = nil }
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            // Open Duo: stay on it (the next to pay would otherwise take the pane), so its
            // "Skipped in December · Undo" shows.
            if wide { selected = c.id }
            store.setBillSkipped(id, ym: ym, true)
        }
        router.offerUndo(text: skipUndoText(c), hint: "Brings \(name) back for \(month)") {
            store.setBillSkipped(id, ym: ym, false)
        }
    }

    /// The page's Undo: the month comes back (and the Undo bar for skipping it goes).
    private func unskip(_ c: BillCharge) {
        let ym: String = String(c.iso.prefix(7))
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            store.setBillSkipped(c.bill.id, ym: ym, false)
        }
        if router.undoOffer?.text == skipUndoText(c) { router.dropUndo() }
        AccessibilityNotification.Announcement("\(c.bill.name) is back for \(DateKit.monthName(ym))").post()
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

extension Router {
    /// The page Back returns to from the item page `r` (the caption over its title, "Back to …"):
    /// the page under it in this tab's stack, else the tab; `fallback` when `r` isn't in it.
    func titleUnder(_ r: Route, or fallback: String) -> String {
        guard let i = path.lastIndex(of: r) else { return fallback }
        return i > 0 ? path[i - 1].title : tab.rawValue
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
    /// Fix 16: this month's payment is skipped (`BillSkip`): neither paid, due nor late.
    var skipped = false
    /// Paid: what was logged; due: the price (a subscription's next price when it's set).
    let amt: Double
    /// Paid with an entry of its own (weekly subscriptions).
    let weekly: Bool
    /// Its payment entry, when there is one.
    let payment: Tx?
    /// The last day it can be paid before it's late, when that's later than its day (your
    /// parents' rent's window, `Ledger.payBy`).
    var payBy: String? = nil

    var id: String { bill.id + "|" + iso }
    /// The day lateness counts from.
    var lastDay: String { payBy ?? iso }
    var day: Int { Int(iso.suffix(2)) ?? bill.day }
    var look: BillCalendar.Look { paid ? .paid : (skipped ? .skipped : (late ? .late : .due)) }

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
        var out: [BillCharge] = []
        for iso in BillsChargeDays.dates(b, from: L.period.from, to: L.period.to, L) {
            let ym: String = String(iso.prefix(7))
            let t: Tx? = findPayment(b, iso, weekly: weekly, ids, dates)
            let paid: Bool = weekly ? (t != nil) : (b.paid[ym] ?? false)
            if stopped && !paid { continue }
            // Fix28Real: a month's own typed amount, else a subscription's next price, else the
            // bill's amount as it stood that month.
            let price: Double = BillAmount.due(b, ym: ym)
            let amt: Double = paid ? (t?.amt ?? BillAmount.planned(b, ym: ym)) : price
            // Fix 16: skipped this month (never a weekly charge; a paid month is paid).
            let skipped: Bool = !weekly && BillSkip.isSkipped(b, ym: ym)
            // Late only after its last day (`Ledger.payBy`: your parents' rent's window).
            let late: Bool = !paid && !skipped && L.isLate(b, due: iso)
            let by: String = L.payBy(b, due: iso)
            out.append(BillCharge(bill: b, iso: iso, paid: paid, late: late,
                                  skipped: skipped, amt: amt, weekly: weekly, payment: t,
                                  payBy: by == iso ? nil : by))
        }
        return out
    }

    func charge(_ id: String?) -> BillCharge? {
        guard let id else { return nil }
        return charges.first { $0.id == id }
    }

    var paidTotal: Double { charges.filter { $0.paid }.reduce(0.0) { $0 + $1.amt } }
    var dueTotal: Double { charges.filter { !$0.paid && !$0.skipped }.reduce(0.0) { $0 + $1.amt } }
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
                let planned: Double = BillAmount.planned(b, ym: String(first.prefix(7)))
                out.append(BillsPast(id: p.key, month: short, monthLong: long, amt: t?.amt ?? planned, paid: isPaid))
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

/// Fix 16: "⏸ Skipped in December" and Undo over a skipped charge's hero (Fix28Bill's ".und": the
/// Undo bar's dark glass pill, 15pt semibold #F4FFF9, the same in Night and Paper; Undo 44pt on
/// lime to cyan).
private struct BillsSkippedLine: View {
    var text: String
    var name: String
    var undo: () -> Void

    private static let ink = Color(hex: 0xF4FFF9)
    private static let top = Color(red: 70 / 255, green: 88 / 255, blue: 80 / 255).opacity(0.94)
    private static let bottom = Color(red: 26 / 255, green: 34 / 255, blue: 30 / 255).opacity(0.96)

    var body: some View {
        HStack(spacing: 12) {
            Text("⏸").font(.geist(15, .semibold)).accessibilityHidden(true)
            Text(text)
                .font(.geist(15, .semibold))
                .lineLimit(2).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: undo) {
                Text("Undo")
                    .font(.geist(15, .semibold))
                    .foregroundStyle(Color(hex: 0x08110D))
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .background {
                        Capsule().fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)],
                                                      startPoint: .leading, endPoint: .trailing))
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.press)
            .accessibilityLabel("Undo")
            .accessibilityHint("Brings \(name) back for this month")
        }
        .foregroundStyle(BillsSkippedLine.ink)
        .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background {
            Capsule().fill(LinearGradient(colors: [BillsSkippedLine.top, BillsSkippedLine.bottom],
                                          startPoint: .top, endPoint: .bottom))
        }
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text)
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
