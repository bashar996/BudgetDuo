import SwiftUI

// Bills (Round 29, board MacDays): one calendar with a Bills / Spending switch, the picked day on
// the right, and each week's total beside its row. Ported from the iPhone's
// Screens/BillsScreens.swift, BillCalendar.swift and SpendingCalendar.swift (`SpendHeat`).
// - The calendar card: ‹ › through the budget months (`Period`), the month's name, the switch,
//   and the month's total ("8,801 in bills" or "3,268 spent"). The grid is `MacDaysCalendar`
//   (Planning/MacBillsKit.swift): Bills draws each day's coins (lavender due, pink late, faded
//   with a tick paid, grey and faint skipped, mint payday); Spending colours each day gone by
//   with what was spent from the jars, its amount on the tile, and shows the days to come with
//   their bills, faded. Under it both show the average a day by weekday.
// - Bills, on the right: a picked day (click it on the calendar; again, "All days ✕" or Esc for
//   every day) shows its total and charges, with Pay (hold, or Return), the tick that undoes
//   it, and "＋ Add a bill on the 15th"; with no day picked, Still to pay: Late, Next 7 days,
//   Later, "⏸ Skipped" (no total, no Pay) and the paid ones folded into a row of coins. Click a
//   charge for its details (hold to pay with undo, the last 3 months, Edit, Manage for a
//   subscription, Open the loan, Delete, "Bring back December" for a skipped one). Under it,
//   the month's summary: % paid, to go and paid, the bar, the late pill, the total.
// - Spending, on the right: the picked day (today until one is picked) as one big tile and its
//   entries (click one to edit it), or a day to come's bills; then Weekends (the default window).
// Subscriptions follow their cycle (`MacSubPlan`): weekly every 7 days from `anchor` (paid when
// the entry "bill-{id}-{yyyy-MM-dd}" exists), yearly on the anchor's month and day, monthly on
// `day`; paused ones (and paid-off loans) show only charges already paid; none after `stopAfter`.
// Fix 16 (Skip a month, skipped on the iPhone; `BillSkip`): a skipped month is neither due, late
// nor paid. It leaves the ring, what's to go, the bar, the late pill, the week totals and the
// day's total, sits under "⏸ Skipped" in the list ("Skipped in December", no Pay) and as a faded
// coin on the calendar, and comes back next month by itself. No Skip here; "Bring back
// December" (its details, right-click) undoes one, and a paid month is paid whatever skip says.
// Your parents' rent is late only after its last day (`Ledger.isLate`, PR #43).
@MainActor
struct MacBillsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The charge whose details show (`MacBillCharge.id`).
    @State private var selected: String?
    @State private var deleting: Bill?
    /// The paid ones are unfolded under their row of coins.
    @State private var showPaid = false
    /// What the calendar shows.
    @State private var mode: MacDaysMode = .bills
    /// Budget months from this one (‹ ›).
    @State private var offset = 0
    /// Spending: the day on the right (nil: today, or the month's last day gone by).
    @State private var spendDay: String?

    var body: some View {
        if let L = store.ledger() {
            let P: Period = L.period.shifted(offset)
            let M = MacBillsMonth(L, period: P)
            MacScreen(title: "Bills", cap: "More", glow: .spending, minHeight: 600) {
                toolbarItems(L, P)
            } content: {
                MKScreenReader { _, narrow in
                    MacColumns([.flex(1, min: 500), .fixed(narrow ? 256 : 312)], spacing: narrow ? 12 : MacScreenMetrics.gap) {
                        calendarCard(L, M, P, narrow: narrow)
                        side(L, M, P, narrow: narrow)
                    }
                }
            }
            .background { escapeKey }
            .confirmationDialog("Delete \(deleting?.name ?? "this bill")?",
                                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { b in
                Button("Delete", role: .destructive) { remove(b) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Payments already logged stay in Activity.")
            }
        }
    }

    /// Esc closes a charge, then clears the picked day (only while no side panel is open, so the
    /// panel keeps its own Esc).
    @ViewBuilder
    private var escapeKey: some View {
        if router.panel == nil && (selected != nil || router.billDay != nil) {
            Button("Back") { escape() }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }

    /// 🔁 Subscriptions and New bill, in the window's toolbar.
    private func toolbarItems(_ L: Ledger, _ P: Period) -> some View {
        HStack(spacing: 10) {
            MacSubPill(text: "🔁 Subscriptions", label: "Subscriptions", help: "Open Subscriptions") { router.go(.subs) }
            GlowButton("New bill", icon: "plus", kind: .primary, compact: true, height: 38, fontSize: 14) { addBill() }
                .help(pickedIso(P).map { "Add a bill on " + DateKit.dayLabel($0) } ?? "Add a bill")
        }
    }

    // MARK: The calendar

    private func calendarCard(_ L: Ledger, _ M: MacBillsMonth, _ P: Period, narrow: Bool) -> some View {
        let totals: [String: Double] = SpendHeat.dailyTotals(L.tx)
        let summary: SpendHeat.Summary = SpendHeat.summary(days: P.dates, totals: totals, today: L.todayIso)
        let cells: [MacDaysCell] = P.dates.enumerated().map { pair -> MacDaysCell in
            cell(pair.element, first: pair.offset == 0, L, M, totals: totals)
        }
        let picked: String? = mode == .bills ? pickedIso(P) : shownSpendDay(P, L)
        return VStack(spacing: 0) {
            calendarHead(L, M, P, summary: summary, narrow: narrow)
                .padding(.bottom, 14)
            MacDaysCalendar(mode: mode, cells: cells, weeks: weeks(cells, L, M), byWeekday: summary.byWeekday,
                            picked: picked, money: L.money, narrow: narrow) { iso in pick(iso, P, L) }
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { GlassCardBackground(radius: 24) }
    }

    /// ‹ › and the month, the Bills / Spending switch, the month's total.
    private func calendarHead(_ L: Ledger, _ M: MacBillsMonth, _ P: Period, summary: SpendHeat.Summary, narrow: Bool) -> some View {
        let m = L.money
        let month: String = DateKit.monthName(P.key)
        let billsTotal: Double = M.paidTotal + M.dueTotal
        let figure: String = mode == .bills ? m.num(billsTotal) : m.num(summary.total)
        let word: String = mode == .bills ? "in bills" : "spent"
        return HStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 0) {
                    monthArrow("chevron.left", "Month before", enabled: offset > -12) { shift(-1) }
                    monthArrow("chevron.right", "Month after", enabled: offset < 12) { shift(1) }
                }
                .background { GlowFill(kind: .glass) }
                Text(month).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityLabel(month + (offset == 0 ? ", this budget month" : ""))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 6)
            MKSeg(options: ["📅 Bills", "🔥 Spending"], picked: mode == .bills ? 0 : 1, label: "What the calendar shows",
                  height: 34, fontSize: 14, hints: ["Shows the bills on the calendar", "Shows what was spent each day"]) { i in
                MacMotion.run(reduce, Motion.quick) {
                    mode = i == 0 ? .bills : .spending
                    selected = nil
                }
            }
            .fixedSize()
            Spacer(minLength: 6)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(figure).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                if !narrow { Text(word).font(.geist(13)).foregroundStyle(Tok.sub) }
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(mode == .bills ? "\(m.f(billsTotal)) in bills in \(month)"
                                               : "\(m.f(summary.total)) spent from the jars in \(month). Bills left out")
        }
    }

    private func monthArrow(_ icon: String, _ label: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            LineGlyph(name: icon, size: 16, weight: 2.2)
                .foregroundStyle(Tok.text)
                .frame(width: 38, height: 38)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .help(label)
        .accessibilityLabel(label)
    }

    private func shift(_ n: Int) {
        MacMotion.run(reduce, Motion.quick) {
            offset = max(-12, min(12, offset + n))
            router.billDay = nil
            selected = nil
            spendDay = nil
        }
    }

    /// A day's coins (Bills, and the days to come on Spending), what was spent, and what it says.
    private func cell(_ iso: String, first: Bool, _ L: Ledger, _ M: MacBillsMonth, totals: [String: Double]) -> MacDaysCell {
        let list: [MacBillCharge] = M.byDay[iso] ?? []
        let d: Int = Int(iso.suffix(2)) ?? 1
        let mark: String? = (!first && d == 1) ? DateKit.monthName(String(iso.prefix(7)), short: true) : nil
        // Fix 16: a skipped payment counts for nothing; a day of only skipped ones is faded.
        let live: [MacBillCharge] = list.filter { !$0.skipped }
        let ordered: [MacBillCharge] = live.sorted { $0.amt > $1.amt } + list.filter { $0.skipped }
        let coins: [MacDaysCoin] = ordered.map {
            MacDaysCoin(id: $0.id, look: $0.look, emoji: $0.icon, amount: $0.amt, square: $0.bill.sub)
        }
        let amount: Double = live.reduce(0.0) { $0 + $1.amt }
        let late: Bool = live.contains { $0.late }
        let due: Bool = live.contains { !$0.paid }
        let payday: Bool = MacBillCalendar.isPayday(iso, L)
        let today: Bool = iso == L.todayIso
        let future: Bool = iso > L.todayIso
        let spent: Double? = future ? nil : (totals[iso] ?? 0)
        var aria: String = MacSpendHeat.weekdayNames[SpendHeat.weekday(iso)] + ", " + DateKit.monthName(String(iso.prefix(7))) + " \(d)"
        if today { aria += ", today" }
        if mode == .spending, let s = spent {
            aria += s < 0.005 ? ", nothing spent" : ", \(L.money.f(s)) spent, \(SpendHeat.levelName(MacSpendHeat.level(s)))"
        } else {
            if mode == .spending { aria += ", still to come" }
            if !live.isEmpty {
                let names: String = live.map { $0.bill.name }.joined(separator: ", ")
                aria += ", " + names + ", " + L.money.f(amount)
                aria += late ? ", late" : (due ? ", to pay" : ", paid")
            } else if mode == .bills && list.isEmpty {
                aria += ", no bills"
            }
            let skippedNames: [String] = list.filter { $0.skipped }.map { $0.bill.name }
            if !skippedNames.isEmpty { aria += ", skipped: " + skippedNames.joined(separator: ", ") }
            if payday { aria += ", payday" }
        }
        let count: Int = live.isEmpty ? min(list.count, 1) : live.count
        return MacDaysCell(iso: iso, day: d, mark: mark, coins: coins, count: count,
                           paidAll: !live.isEmpty && !due, payday: payday, spent: spent, today: today,
                           past: iso < L.todayIso, aria: aria)
    }

    /// Each row's total: the bills still counted (paid and to pay), or what was spent. The
    /// heaviest bill week still ahead is amber.
    private func weeks(_ cells: [MacDaysCell], _ L: Ledger, _ M: MacBillsMonth) -> [MacDaysWeek] {
        guard let first = cells.first else { return [] }
        let lead: Int = SpendHeat.weekday(first.iso)
        var groups: [[MacDaysCell]] = []
        var row: [MacDaysCell] = []
        var slot: Int = lead
        for c in cells {
            row.append(c)
            slot += 1
            if slot % 7 == 0 { groups.append(row); row = [] }
        }
        if !row.isEmpty { groups.append(row) }
        let m = L.money
        if mode == .spending {
            return groups.enumerated().map { pair -> MacDaysWeek in
                let t: Double = pair.element.reduce(0.0) { $0 + ($1.spent ?? 0) }
                return MacDaysWeek(total: t, hot: false, aria: "Week \(pair.offset + 1): \(m.f(t)) spent")
            }
        }
        let sums: [(total: Double, due: Double, last: String)] = groups.map { (g: [MacDaysCell]) -> (total: Double, due: Double, last: String) in
            var total = 0.0
            var due = 0.0
            for c in g {
                for x in (M.byDay[c.iso] ?? []) where !x.skipped {
                    total += x.amt
                    if !x.paid { due += x.amt }
                }
            }
            return (total: total, due: due, last: g.last?.iso ?? "")
        }
        var hot: Int?
        var most = 0.0
        for (i, s) in sums.enumerated() where s.last >= L.todayIso && s.due > most {
            most = s.due
            hot = i
        }
        return sums.enumerated().map { pair -> MacDaysWeek in
            let i: Int = pair.offset
            var aria: String = "Week \(i + 1): \(m.f(pair.element.total)) in bills, \(m.f(pair.element.due)) still to pay"
            if i == hot { aria += ", the heaviest week ahead" }
            return MacDaysWeek(total: pair.element.total, hot: i == hot, aria: aria)
        }
    }

    /// The day the spending side shows: the one picked, else today in this month, else its last
    /// day gone by, else its first.
    private func shownSpendDay(_ P: Period, _ L: Ledger) -> String {
        if let d = spendDay, P.contains(d) { return d }
        if P.contains(L.todayIso) { return L.todayIso }
        return P.to < L.todayIso ? P.to : P.from
    }

    private func pick(_ iso: String, _ P: Period, _ L: Ledger) {
        if mode == .bills {
            pickDay(Int(iso.suffix(2)) ?? 1)
        } else {
            MacMotion.run(reduce, Motion.quick) { spendDay = iso }
            let n: Int = SpendHeat.entries(on: iso, L.tx).count
            let amt: Double = SpendHeat.dailyTotals(L.tx)[iso] ?? 0
            let what: String = iso > L.todayIso ? "still to come" : (n == 0 ? "nothing spent" : "\(L.money.f(amt)), \(n) \(n == 1 ? "entry" : "entries")")
            AccessibilityNotification.Announcement("\(DateKit.dayLabel(iso)), \(what)").post()
        }
    }

    // MARK: Beside the calendar

    @ViewBuilder
    private func side(_ L: Ledger, _ M: MacBillsMonth, _ P: Period, narrow: Bool) -> some View {
        if mode == .bills {
            VStack(spacing: 14) {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 12) { billsSide(L, M, P) }
                        .padding(.bottom, 4)
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: .infinity)
                if !L.bills.isEmpty { summaryCard(L, M) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("The day you picked")
        } else {
            VStack(spacing: 14) {
                spendCard(L, M, P, narrow: narrow)
                    .frame(maxHeight: .infinity)
                if !narrow { weekendsCard(L, P) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("The day you picked")
        }
    }

    /// A charge's details, else the picked day, else Still to pay.
    @ViewBuilder
    private func billsSide(_ L: Ledger, _ M: MacBillsMonth, _ P: Period) -> some View {
        if let c = M.charge(selected) {
            HStack(spacing: 10) {
                Button { close() } label: {
                    HStack(spacing: 6) {
                        LineGlyph(name: "chevron.left", size: 14, weight: 2.4)
                        Text(pickedIso(P).map { DateKit.dayLabel($0) } ?? "All bills")
                    }
                }
                .buttonStyle(GlowStyle(compact: true, height: 38, fontSize: 13, hPad: 14))
                .macRingHover()
                .help("Back (Esc)")
                .accessibilityLabel("Back to " + (pickedIso(P).map { DateKit.dayLabel($0) } ?? "all bills"))
                Spacer(minLength: 0)
            }
            paneTitle(cap: c.bill.sub ? "Subscription" : "Bill", title: c.bill.name)
            details(c, L, M)
        } else if let day = pickedIso(P) {
            dayCard(day, L, M)
            addButton(P)
        } else {
            paneTitle(cap: "Coming up", title: "Still to pay")
            if L.bills.isEmpty {
                EmptyState(icon: "📅", title: "No bills yet",
                           text: "Add rent, phone and subscriptions once, and they come up here every month, ready to pay.",
                           action: (label: "Add a bill", run: { addBill() }))
                    .glassCard(padding: 18)
            } else {
                monthList(L, M)
            }
            addButton(P)
        }
    }

    private func paneTitle(cap: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(cap)
            Text(title).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addButton(_ P: Period) -> some View {
        let day: Int? = pickedDay(P)
        let title: String = day.map { "＋ Add a bill on the \($0)\(ordinal($0))" } ?? "＋ Add a bill"
        return Button { addBill() } label: { Text(title) }
            .buttonStyle(GlowStyle(compact: true, full: true, height: 44, fontSize: 14))
            .macRingHover()
            .help("Add a bill")
            .accessibilityLabel(title.replacingOccurrences(of: "＋ ", with: ""))
    }

    /// Spending: the picked day as one big tile and its entries; a day to come, its bills.
    private func spendCard(_ L: Ledger, _ M: MacBillsMonth, _ P: Period, narrow: Bool) -> some View {
        let iso: String = shownSpendDay(P, L)
        let future: Bool = iso > L.todayIso
        let list: [Tx] = SpendHeat.entries(on: iso, L.tx)
        let spent: Double = list.reduce(0.0) { $0 + $1.amt }
        let bills: [MacBillCharge] = M.byDay[iso] ?? []
        let billsTotal: Double = bills.filter { !$0.skipped }.reduce(0.0) { $0 + $1.amt }
        let d: Int = Int(iso.suffix(2)) ?? 1
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(DateKit.monthName(String(iso.prefix(7)), short: true) + " \(d)").font(.geist(21, .semibold))
                    .tracking(em: -0.02, size: 21)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(DateKit.weekdays[SpendHeat.weekday(iso)]).font(.geist(13)).foregroundStyle(Tok.sub)
            }
            .accessibilityElement(children: .combine)
            if future {
                Text(L.money.num(billsTotal)).font(.geist(46, .semibold)).tracking(em: -0.04, size: 46)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 22).padding(.bottom, 14)
                    .accessibilityLabel(L.money.f(billsTotal) + " in bills that day")
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        if bills.isEmpty {
                            Text("No bills that day.").font(.geist(14)).foregroundStyle(Tok.sub)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(Array(bills.enumerated()), id: \.element.id) { k, c in
                            row(c, first: k == 0, L, wide: false)
                        }
                    }
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
            } else {
                MacDaysBigTile(amount: spent, money: L.money, size: narrow ? 120 : 148)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12).padding(.bottom, 8)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spent < 0.005 ? "Nothing spent from the jars" : "\(L.money.f(spent)) spent from the jars")
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        if list.isEmpty {
                            Text("Nothing spent from the jars.").font(.geist(14)).foregroundStyle(Tok.sub)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 8)
                        }
                        ForEach(Array(list.enumerated()), id: \.element.id) { k, t in
                            spendRow(t, first: k == 0, L)
                        }
                    }
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .mkCard()
    }

    /// An entry that day: its icon, name, who, amount; click to edit, right-click for more.
    private func spendRow(_ t: Tx, first: Bool, _ L: Ledger) -> some View {
        Button { router.edit(t) } label: {
            HStack(spacing: 12) {
                Text(Catalog.emoji(t.cat)).font(.system(size: 19))
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MKLook.fill))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(MKLook.line, lineWidth: 1))
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.name).font(.geist(14, .medium)).lineLimit(1)
                    Text(L.name(t.who)).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(L.money.num(t.amt)).font(.geist(15, .semibold)).monospacedDigit()
            }
            .foregroundStyle(Tok.text)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .macHover(radius: 12, inset: 6)
        .overlay(alignment: .top) {
            if !first { Rectangle().fill(MacBillCalendar.rowLine).frame(height: 1) }
        }
        .help("Edit " + t.name)
        .accessibilityLabel("\(t.name), \(L.categoryName(t.cat)), \(L.name(t.who)), \(L.money.f(t.amt))")
        .accessibilityHint("Opens it to edit")
        .contextMenu {
            Button("Edit") { router.edit(t) }
            Button("Delete", role: .destructive) { router.delete(t, store) }
        }
    }

    /// Weekends: "2.6×" and the two circles (the month so far).
    private func weekendsCard(_ L: Ledger, _ P: Period) -> some View {
        let s: SpendHeat.Summary = SpendHeat.summary(days: P.dates, totals: SpendHeat.dailyTotals(L.tx), today: L.todayIso)
        let ratio: String = s.ratio.map { String(format: "%.1f×", $0) } ?? "—"
        return VStack(spacing: 8) {
            HStack {
                Cap("Weekends")
                Spacer(minLength: 8)
                Text(ratio).font(.geist(32, .semibold)).tracking(em: -0.03, size: 32).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            MacDaysBlobs(weekend: s.weekendAvg, weekday: s.weekdayAvg, money: L.money)
                .frame(height: 150)
        }
        .mkCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekends average \(L.money.f(s.weekendAvg)) a day, weekdays \(L.money.f(s.weekdayAvg))"
                            + (s.ratio.map { String(format: ", %.1f times as much", $0) } ?? ""))
    }

    /// The 64pt ring, "AED 5,374" over "to go · AED 13,049 paid", the colour bar, the late pill,
    /// and this month's total and subscriptions a year.
    private func summaryCard(_ L: Ledger, _ M: MacBillsMonth) -> some View {
        let m = L.money
        let paid: Double = M.paidTotal
        let due: Double = M.dueTotal
        let late: Double = M.lateTotal
        let total: Double = paid + due
        let pct: Double = total > 0 ? paid / total : 0
        let pctText: String = "\(Int((pct * 100).rounded()))%"
        let subsYear: Double = MacSubPlan.monthlyTotal(MacSubPlan.rows(L)) * 12
        let month: String = DateKit.monthName(M.period.key)
        var aria: String = "\(m.f(due)) still to pay in \(month), \(m.f(paid)) paid, \(pctText) of the month"
        if M.lateCount > 0 { aria += ", \(M.lateCount) late, \(m.f(late))" }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                MacBillsRing(pct: pct, label: pctText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.num(due)).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text("to go · \(m.num(paid)) paid").font(.geist(12)).foregroundStyle(Tok.sub)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(aria)
            MacBillsSegBar(paid: paid, late: late, due: due - late, total: total)
                .padding(.top, 10)
            if M.lateCount > 0 {
                MacBillsLatePill(text: "\(M.lateCount) late · \(m.num(late))")
                    .padding(.top, 10)
            }
            Text(m.num(total) + " this month · " + m.num(subsYear) + " subscriptions a year")
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .mkCard(vertical: 14, horizontal: 16)
        .macAnimation(Motion.quick, value: due)
    }

    @ViewBuilder
    private func monthList(_ L: Ledger, _ M: MacBillsMonth) -> some View {
        let month: String = DateKit.monthName(M.period.key)
        let unpaid: [MacBillCharge] = M.charges.filter { !$0.paid && !$0.skipped }
        let skipped: [MacBillCharge] = M.charges.filter { $0.skipped }
        let late: [MacBillCharge] = unpaid.filter { $0.late }
        let soon: [MacBillCharge] = unpaid.filter { !$0.late && L.daysUntil($0.iso) <= 7 }
        let later: [MacBillCharge] = unpaid.filter { !$0.late && L.daysUntil($0.iso) > 7 }
        let paid: [MacBillCharge] = M.charges.filter { $0.paid }
        group("⚠️", "Late", late, L)
        group("⏳", "Next 7 days", soon, L)
        group("🗓️", "Later in \(month)", later, L)
        // Fix 16: skipped this month (no total: nothing goes out).
        group("⏸", "Skipped", skipped, L, total: false)
        if unpaid.isEmpty {
            softCard(paid.isEmpty ? "Nothing to pay in \(month)." : "Everything for \(month) is paid.")
        }
        if !paid.isEmpty {
            paidRow(paid, L)
            if showPaid {
                rowsCard(paid, L)
                    .macTransition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func group(_ icon: String, _ title: String, _ rows: [MacBillCharge], _ L: Ledger, total: Bool = true) -> some View {
        if !rows.isEmpty {
            MacBillsLay(icon: icon, title: title, sum: total ? L.money.num(rows.reduce(0.0) { $0 + $1.amt }) : "")
            rowsCard(rows, L)
        }
    }

    /// A picked day (".card" on the right): "Dec 15" and its weekday, "All days ✕", the day's
    /// total (skipped ones add nothing), who's paid that day, its charges.
    private func dayCard(_ iso: String, _ L: Ledger, _ M: MacBillsMonth) -> some View {
        let list: [MacBillCharge] = M.byDay[iso] ?? []
        let pay: [Income] = incomes(on: iso, L)
        let counted: [MacBillCharge] = list.filter { !$0.skipped }
        let out: Double = counted.reduce(0.0) { $0 + $1.amt }
        let inc: Double = pay.reduce(0.0) { $0 + $1.amt }
        let big: String = (counted.isEmpty && inc > 0) ? "+" + L.money.num(inc) : L.money.num(out)
        let d: Int = Int(iso.suffix(2)) ?? 1
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(DateKit.monthName(String(iso.prefix(7)), short: true) + " \(d)").font(.geist(21, .semibold))
                        .tracking(em: -0.02, size: 21)
                        .accessibilityAddTraits(.isHeader)
                    Text(DateKit.weekdays[SpendHeat.weekday(iso)] + " · " + when(iso, L)).font(.geist(13)).foregroundStyle(Tok.sub)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 6)
                Button { clearDay() } label: { Text("All days ✕") }
                    .buttonStyle(GlowStyle(compact: true, height: 34, fontSize: 13, hPad: 12))
                    .macRingHover()
                    .help("Show every day (Esc)")
                    .accessibilityLabel("All days")
            }
            Text(big).font(.geist(46, .semibold)).tracking(em: -0.04, size: 46)
                .lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .padding(.top, 18).padding(.bottom, 12)
                .accessibilityLabel((counted.isEmpty && inc > 0 ? L.money.f(inc) + " coming in" : L.money.f(out) + " going out") + " that day")
            if !pay.isEmpty { salaries(pay, L) }
            ForEach(Array(list.enumerated()), id: \.element.id) { k, c in
                row(c, first: k == 0 && pay.isEmpty, L, wide: false)
            }
            if list.isEmpty && pay.isEmpty {
                Text("Nothing goes out on \(DateKit.dayLabel(iso)).").font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .mkCard()
    }

    /// "Today", "3d ago", "In 6d".
    private func when(_ iso: String, _ L: Ledger) -> String {
        let n: Int = L.daysUntil(iso)
        if n == 0 { return "Today" }
        return n < 0 ? "\(-n)d ago" : "In \(n)d"
    }

    /// The pay landing on a day (each income on its day, the last day of a short month).
    private func incomes(on iso: String, _ L: Ledger) -> [Income] {
        let d: Int = Int(iso.suffix(2)) ?? 0
        let dim: Int = DateKit.daysIn(String(iso.prefix(7)))
        return L.household.incomes.filter { $0.amt > 0 && min($0.day, dim) == d }
    }

    /// A payday: the mint coin, "Salaries in" over the names, the expected amount.
    private func salaries(_ pay: [Income], _ L: Ledger) -> some View {
        var names: [String] = []
        for p in pay where !names.contains(L.name(p.who)) { names.append(L.name(p.who)) }
        let total: Double = pay.reduce(0.0) { $0 + $1.amt }
        return HStack(spacing: 12) {
            MacBillCoin(look: .payday, size: 40, emoji: "💰", emojiSize: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(pay.count > 1 ? "Salaries in" : "Salary in").font(.geist(15, .medium))
                Text(names.joined(separator: " and ")).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("+" + L.money.num(total)).font(.geist(15, .semibold)).foregroundStyle(Tok.cap)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func softCard(_ text: String) -> some View {
        Text(text).font(.geist(14)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .glassCard(vertical: 14, horizontal: 16)
    }

    /// The rows, a hairline between them.
    private func rowsCard(_ rows: [MacBillCharge], _ L: Ledger) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { k, c in
                row(c, first: k == 0, L, wide: false)
            }
        }
        .padding(.vertical, 2).padding(.leading, 12).padding(.trailing, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground() }
    }

    /// The coin, the name over "Fri 18 · AED 389" ("Fri 18 · Skipped in December" for a skipped
    /// one); then Pay (hold, or Return with focus) or, when paid, the tick that undoes it
    /// (nothing when skipped). Click for its details; right-click for more.
    private func row(_ c: MacBillCharge, first: Bool, _ L: Ledger, wide: Bool) -> some View {
        let amount: String = L.money.f(c.amt)
        let loan: String = c.bill.debtId == nil ? "" : " · loan"
        let skippedText: String = BillSkip.label(ym: c.ym)
        var aria: String = "\(c.bill.name), \(c.weekday) \(c.day), \(amount)"
        if c.skipped { aria = "\(c.bill.name), \(c.weekday) \(c.day), \(skippedText)" }
        if c.late { aria += ", late" } else if c.paid { aria += ", paid" }
        if c.bill.sub { aria += ", subscription" }
        let on: Bool = selected == c.id
        let when: String = "\(c.weekday) \(c.day) · "
        return HStack(spacing: 8) {
            Button { open(c) } label: {
                HStack(spacing: 10) {
                    MacBillCoin(look: c.look, square: c.bill.sub, size: 34, emoji: c.icon)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.bill.name).font(.geist(14, .medium)).lineLimit(1)
                        Text(when + (c.skipped ? skippedText : L.money.num(c.amt) + loan)).font(.geist(12, .medium))
                            .foregroundStyle(c.late ? Tok.hot : Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(Tok.text)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.98))
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Tok.cap.opacity(on && wide ? 0.14 : 0))
                    .padding(.horizontal, -8).padding(.vertical, -4)
            }
            .macHover(radius: 14, inset: 8)
            .help(on ? "Close its details" : "Open its details")
            .accessibilityLabel(aria)
            .accessibilityAddTraits(on ? .isSelected : [])
            if c.paid {
                undoButton(c, L)
            } else if !c.skipped {
                HoldButton("Pay", doneTitle: "Paid", done: false, holdingTitle: "Hold", compact: true,
                           voiceLabel: "\(c.bill.name), \(amount)", height: 38, fontSize: 13, hPad: 14,
                           onConfirm: { pay(c, L) })
                    .fixedSize()
                    .help("Press and hold to pay " + amount)
            }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .top) {
            if !first {
                Rectangle().fill(MacBillCalendar.rowLine).frame(height: 1)
            }
        }
        .contextMenu { menu(c, L) }
    }

    @ViewBuilder
    private func menu(_ c: MacBillCharge, _ L: Ledger) -> some View {
        Button("Edit…") { edit(c.bill) }
        if c.skipped {
            Button("Bring back \(DateKit.monthName(c.ym))") { unskip(c) }
        } else {
            Button(c.paid ? "Mark unpaid" : "Mark paid") { pay(c, L) }
        }
        if c.bill.sub {
            Button("Manage in Subscriptions") { manage(c.bill) }
        }
        if let id = c.bill.debtId {
            Button("Open the loan") { router.open(.loan(id)) }
        }
        Divider()
        Button("Delete…", role: .destructive) { deleting = c.bill }
    }

    /// A 44pt lime-to-cyan disc with a dark tick; click to mark it not paid.
    private func undoButton(_ c: MacBillCharge, _ L: Ledger) -> some View {
        Button { pay(c, L) } label: {
            Circle()
                .fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    MacBillsTick()
                        .stroke(Color(hex: 0x08110D), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .frame(width: 16, height: 16)
                }
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .macRingHover()
        .help("Paid. Click to undo")
        .accessibilityLabel("\(c.bill.name) paid")
        .accessibilityHint("Marks it as not paid")
    }

    /// The paid ones' coins overlapping, "✓ 6 paid" over the total, a chevron; opens and closes
    /// the list of them.
    private func paidRow(_ paid: [MacBillCharge], _ L: Ledger) -> some View {
        let total: Double = paid.reduce(0.0) { $0 + $1.amt }
        let coins: [MacBillCharge] = Array(paid.prefix(10))
        return Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { showPaid.toggle() }
        } label: {
            HStack(spacing: 10) {
                HStack(spacing: -8) {
                    ForEach(coins) { c in
                        MacBillCoin(look: .paid, size: 26, emoji: c.icon, emojiSize: 13, ringed: true)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("✓ \(paid.count) paid").font(.geist(14, .medium))
                    Text(L.money.f(total)).font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 18, weight: 2.2)
                    .rotationEffect(.degrees(showPaid ? 90 : 0))
                    .opacity(0.6)
            }
            .foregroundStyle(Tok.text)
            .padding(.vertical, 12).padding(.horizontal, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground() }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .macRingHover(radius: 34)
        .help(showPaid ? "Hide the paid ones" : "Show the paid ones")
        .accessibilityLabel("\(paid.count) paid, \(L.money.f(total))")
        .accessibilityValue(showPaid ? "Shown" : "Hidden")
    }

    // MARK: One charge

    @ViewBuilder
    private func details(_ c: MacBillCharge, _ L: Ledger, _ M: MacBillsMonth) -> some View {
        detailCard(c, L)
            .rise(0)
            .id(c.id)
        if c.skipped {
            bringBack(c)
        } else {
            payHold(c, L)
        }
        historyCard(c, L, M)
            .rise(1)
        actions(c)
        Text("Payments already logged stay in Activity.")
            .font(.geist(12)).foregroundStyle(Tok.sub)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    /// The 76pt coin (ticked when paid), the name, the amount (grey when skipped), the late pill
    /// or "⏸ Skipped in December", the chips.
    private func detailCard(_ c: MacBillCharge, _ L: Ledger) -> some View {
        let chips: [String] = chipTexts(c, L)
        return VStack(spacing: 0) {
            MacBillCoin(look: c.look, square: c.bill.sub, size: 76, emoji: c.icon, emojiSize: 40,
                        tick: c.paid, tickSize: 24)
            Text(c.bill.name).font(.geist(17, .medium))
                .multilineTextAlignment(.center)
                .padding(.top, 12)
            Text(L.money.f(c.amt)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                .foregroundStyle(c.skipped ? Tok.sub : Tok.text)
                .lineBox(1.1, size: 30)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 2)
            if c.late {
                MacBillsLatePill(text: "Late")
                    .padding(.top, 10)
            }
            if c.skipped {
                Text("⏸ " + BillSkip.label(ym: c.ym)).font(.geist(14, .medium)).foregroundStyle(Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .padding(.top, 10)
            }
            MacBillFlow(spacing: 6, lineSpacing: 6, center: true) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, t in
                    MacBillsChip(text: t)
                }
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 20).padding(.horizontal, 16).padding(.bottom, 16)
        .background { GlassCardBackground() }
        .accessibilityElement(children: .combine)
    }

    /// 📅 the date, 🔁 how often, 🏦 the account, the category; a subscription also its year.
    private func chipTexts(_ c: MacBillCharge, _ L: Ledger) -> [String] {
        let b: Bill = c.bill
        var out: [String] = ["📅 " + DateKit.dayLabel(c.iso), "🔁 " + MacBillsMonth.repeats(b), "🏦 " + account(b, L)]
        out.append(Catalog.emoji(b.cat) + " " + L.categoryName(b.cat))
        if b.sub {
            let cyc: MacSubCycle = MacSubPlan.cycle(b)
            let times: Double = cyc == .week ? 52 : (cyc == .year ? 1 : 12)
            out.append("📆 " + L.money.f(MacSubPlan.price(b) * times) + " a year")
            if c.paid, let n = b.nextAmt { out.append("🏷️ " + L.money.f(n) + " from the next charge") }
            if let stop = b.stopAfter, stop.count == 10 { out.append("⏹️ Last charge " + DateKit.dayLabel(stop)) }
        }
        return out
    }

    /// Where the payment is logged: a loan's own account, else the everyday account.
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

    /// Hold to pay (52pt); paid: "✓ Paid · click to undo" (48pt), with the Undo toast.
    private func payHold(_ c: MacBillCharge, _ L: Ledger) -> some View {
        let amount: String = L.money.f(c.amt)
        return HoldButton("Hold to pay \(amount)", doneTitle: "✓ Paid · click to undo", done: c.paid,
                          holdingTitle: "Keep holding", full: true, voiceLabel: "\(c.bill.name), \(amount)",
                          height: c.paid ? 48 : 52, fontSize: c.paid ? 14 : 15,
                          onConfirm: { pay(c, L) }, onUndo: { pay(c, L) })
            .help(c.paid ? "Click to undo the payment" : "Press and hold to log the payment")
    }

    /// Fix 16: a skipped month's details have this in Hold to pay's place (no Skip on the Mac;
    /// the iPhone skips). It writes only that month's key (`setBillSkipped`).
    private func bringBack(_ c: MacBillCharge) -> some View {
        let month: String = DateKit.monthName(c.ym)
        return Button { unskip(c) } label: { Text("Bring back \(month)") }
            .buttonStyle(GlowStyle(compact: true, full: true, height: 48, fontSize: 14))
            .macRingHover()
            .help("Make \(month)'s payment due again")
            .accessibilityHint("Makes \(c.bill.name) due again for \(month)")
    }

    /// "Last 3 months": each month's coin over "389 · Nov". Only months with a record show.
    private func historyCard(_ c: MacBillCharge, _ L: Ledger, _ M: MacBillsMonth) -> some View {
        let past: [MacBillPast] = M.history(c.bill, L)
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

    private func pastItem(_ h: MacBillPast, _ c: MacBillCharge, _ L: Ledger) -> some View {
        let figure: Text = Text(MacBillCalendar.short(h.amt, L.money)).font(.geist(12, .semibold)).foregroundStyle(Tok.text)
        let month: Text = Text(" · " + h.month).font(.geist(12)).foregroundStyle(Tok.sub)
        let aria: String = "\(h.monthLong), \(L.money.f(h.amt)), " + (h.paid ? "paid" : "not paid")
        return VStack(spacing: 6) {
            MacBillCoin(look: h.paid ? .paid : .late, size: 34, emoji: c.icon, emojiSize: 17, tick: h.paid, still: true)
            figure + month
        }
        .help(aria)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    /// Edit, Manage (a subscription), Open the loan, Delete.
    private func actions(_ c: MacBillCharge) -> some View {
        let b: Bill = c.bill
        return MacBillFlow(spacing: 8, lineSpacing: 8) {
            Button { edit(b) } label: { Text("✏️ Edit") }
                .buttonStyle(MacBillCalendar.pill)
                .macRingHover()
                .help("Name, amount, day, category")
                .accessibilityLabel("Edit")
            if b.sub {
                Button { manage(b) } label: { Text("🔁 Manage") }
                    .buttonStyle(MacBillCalendar.pill)
                    .macRingHover()
                    .help("How often, next price, pause or stop, in Subscriptions")
                    .accessibilityLabel("Manage in Subscriptions")
            }
            if let id = b.debtId {
                Button { router.open(.loan(id)) } label: { Text("🏦 Open the loan") }
                    .buttonStyle(MacBillCalendar.pill)
                    .macRingHover()
                    .help("The loan's schedule and payments")
            }
            Button { deleting = b } label: { Text("🗑️ Delete") }
                .buttonStyle(MacBillCalendar.pill)
                .keyboardShortcut(.delete, modifiers: .command)
                .macRingHover()
                .help("Delete this bill (⌘⌫)")
                .accessibilityLabel("Delete")
        }
    }

    // MARK: Actions

    /// The picked day, if it's in the budget month shown.
    private func pickedDay(_ P: Period) -> Int? {
        guard let d = router.billDay, P.date(forDay: d) != nil else { return nil }
        return d
    }

    private func pickedIso(_ P: Period) -> String? {
        router.billDay.flatMap { P.date(forDay: $0) }
    }

    /// A day: only its charges; the picked day again: every day.
    private func pickDay(_ d: Int) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            router.billDay = router.billDay == d ? nil : d
            selected = nil
        }
    }

    private func clearDay() {
        withAnimation(Motion.pick(reduce, Motion.quick)) { router.billDay = nil }
    }

    private func open(_ c: MacBillCharge) {
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            selected = selected == c.id ? nil : c.id
        }
    }

    private func close() {
        withAnimation(Motion.pick(reduce, Motion.quick)) { selected = nil }
    }

    private func escape() {
        if selected != nil { close() } else { clearDay() }
    }

    /// The bill form (ItemPanel); it starts on the picked day when one is picked.
    private func addBill() {
        router.open(.item(.bill, who: nil, id: nil))
    }

    private func edit(_ b: Bill) {
        router.open(.item(.bill, who: nil, id: b.id))
    }

    private func manage(_ b: Bill) {
        MacSubsLink.shared.sub = b.id
        router.go(.subs)
    }

    private func remove(_ b: Bill) {
        if selected?.hasPrefix(b.id + "|") == true { selected = nil }
        store.deleteBill(b.id)
    }

    private func ordinal(_ n: Int) -> String {
        if (11...13).contains(n % 100) { return "th" }
        switch n % 10 {
        case 1: return "st"
        case 2: return "nd"
        case 3: return "rd"
        default: return "th"
        }
    }

    /// Pays a charge (or, when it's paid, undoes it with the Undo toast). A subscription's price
    /// for the next charge becomes its price. Weekly: an entry of its own for that date; monthly
    /// and yearly: `togglePaid` (marks the month paid and logs the payment).
    private func pay(_ c: MacBillCharge, _ L: Ledger) {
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

    /// Fix 16: brings a skipped month back (due, or late once its day has gone by).
    private func unskip(_ c: MacBillCharge) {
        let month: String = DateKit.monthName(c.ym)
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            store.setBillSkipped(c.bill.id, ym: c.ym, false)
        }
        AccessibilityNotification.Announcement("\(c.bill.name) is back for \(month)").post()
    }

    private func unpay(_ c: MacBillCharge, _ L: Ledger) {
        if let t = c.payment {
            router.delete(t, store)
        } else if !c.weekly {
            store.togglePaid(BillRow(bill: c.bill, due: c.iso, isPaid: true), account: L.mainAccountId)
        }
    }
}

// MARK: - Charges

/// One charge in this budget month.
struct MacBillCharge: Identifiable {
    let bill: Bill
    /// "yyyy-MM-dd"
    let iso: String
    let paid: Bool
    let late: Bool
    /// Fix 16: this month's payment is skipped (`BillSkip`): neither paid, due nor late.
    let skipped: Bool
    /// Paid: what was logged; due: the price (a subscription's next price when it's set).
    let amt: Double
    /// Paid with an entry of its own (weekly subscriptions).
    let weekly: Bool
    /// Its payment entry, when there is one.
    let payment: Tx?

    var id: String { bill.id + "|" + iso }
    var day: Int { Int(iso.suffix(2)) ?? bill.day }
    var look: MacBillCoin.Look { paid ? .paid : (skipped ? .skipped : (late ? .late : .due)) }
    /// "yyyy-MM": the calendar month its `paid` and `skip` keys use.
    var ym: String { String(iso.prefix(7)) }
    var icon: String { MacSubPlan.icon(bill) }
    /// "Fri"
    var weekday: String { MacSubPlan.weekday(iso) }
}

/// A month before this one, for "Last 3 months".
struct MacBillPast: Identifiable {
    /// "yyyy-MM" (the budget month's key)
    let id: String
    /// "Nov"
    let month: String
    /// "November"
    let monthLong: String
    let amt: Double
    let paid: Bool
}

/// Every charge of a budget month (this one unless another is given), worked out once per render.
struct MacBillsMonth {
    /// The budget month.
    let period: Period
    let charges: [MacBillCharge]
    let byDay: [String: [MacBillCharge]]
    /// Bill payment entries by id, and by "billId|date".
    private let byId: [String: Tx]
    private let byDate: [String: Tx]

    init(_ L: Ledger, period: Period? = nil) {
        let p: Period = period ?? L.period
        var ids: [String: Tx] = [:]
        var dated: [String: Tx] = [:]
        for t in L.tx {
            guard let bid = t.billId else { continue }
            ids[t.id] = t
            dated[bid + "|" + t.date] = t
        }
        var out: [MacBillCharge] = []
        for b in L.bills {
            out.append(contentsOf: MacBillsMonth.chargesOf(b, p, L, ids, dated))
        }
        out.sort(by: MacBillsMonth.before)
        self.period = p
        byId = ids
        byDate = dated
        charges = out
        byDay = Dictionary(grouping: out, by: { $0.iso })
    }

    /// Bills charge monthly on `day`; subscriptions follow their cycle (`MacSubPlan`).
    static func chargeDays(_ b: Bill, from: String, to: String, _ L: Ledger) -> [String] {
        if b.sub { return MacSubPlan.charges(b, from: from, to: to, L) }
        return MacSubPlan.everyMonth(day: b.day, from: from, to: to)
    }

    static func isWeekly(_ b: Bill) -> Bool { b.sub && MacSubPlan.cycle(b) == .week }

    static func repeats(_ b: Bill) -> String {
        b.sub ? MacSubPlan.cycle(b).title : "Monthly"
    }

    /// By date, then the bigger first, then by name.
    private static func before(_ a: MacBillCharge, _ b: MacBillCharge) -> Bool {
        if a.iso != b.iso { return a.iso < b.iso }
        if a.amt != b.amt { return a.amt > b.amt }
        return a.bill.name < b.bill.name
    }

    /// A weekly charge's own entry, or a monthly / yearly one's ("bill-{id}-{yyyy-MM}").
    private static func findPayment(_ b: Bill, _ iso: String, weekly: Bool,
                                    _ ids: [String: Tx], _ dated: [String: Tx]) -> Tx? {
        if weekly { return ids["bill-\(b.id)-\(iso)"] ?? dated[b.id + "|" + iso] }
        return ids["bill-\(b.id)-\(iso.prefix(7))"]
    }

    /// A bill's charges in budget month `p`. Paused subscriptions and paid-off loans keep only the
    /// charges already paid. A skipped one stays, marked `skipped` (`BillSkip.state`).
    private static func chargesOf(_ b: Bill, _ p: Period, _ L: Ledger, _ ids: [String: Tx], _ dated: [String: Tx]) -> [MacBillCharge] {
        let weekly: Bool = isWeekly(b)
        let stopped: Bool = L.billEnded(b) || (b.sub && (b.paused ?? false))
        let price: Double = b.sub ? (b.nextAmt ?? b.amt) : b.amt
        var out: [MacBillCharge] = []
        for iso in chargeDays(b, from: p.from, to: p.to, L) {
            let t: Tx? = findPayment(b, iso, weekly: weekly, ids, dated)
            let paid: Bool = weekly ? (t != nil) : (b.paid[String(iso.prefix(7))] ?? false)
            if stopped && !paid { continue }
            let amt: Double = paid ? (t?.amt ?? b.amt) : price
            // Fix 16: a skipped month (never a weekly charge; a paid month is paid). Otherwise late
            // only after its last day (`Ledger.payBy`: your parents' rent's window).
            let state: BillSkip.ChargeState = BillSkip.state(b, iso: iso, paid: paid, weekly: weekly, today: L.todayIso)
            let skipped: Bool = state == .skipped
            let late: Bool = !paid && !skipped && L.isLate(b, due: iso)
            out.append(MacBillCharge(bill: b, iso: iso, paid: paid, late: late, skipped: skipped,
                                     amt: amt, weekly: weekly, payment: t))
        }
        return out
    }

    func charge(_ id: String?) -> MacBillCharge? {
        guard let id else { return nil }
        return charges.first { $0.id == id }
    }

    var paidTotal: Double { charges.filter { $0.paid }.reduce(0.0) { $0 + $1.amt } }
    /// Skipped charges (fix 16) count nowhere: not paid, not to go, not late.
    var dueTotal: Double { charges.filter { !$0.paid && !$0.skipped }.reduce(0.0) { $0 + $1.amt } }
    var lateTotal: Double { charges.filter { $0.late }.reduce(0.0) { $0 + $1.amt } }
    var lateCount: Int { charges.filter { $0.late }.count }

    /// The three budget months before the one shown, where something was recorded.
    func history(_ b: Bill, _ L: Ledger) -> [MacBillPast] {
        let weekly: Bool = MacBillsMonth.isWeekly(b)
        var out: [MacBillPast] = []
        for k in 1...3 {
            let p: Period = period.shifted(-k)
            let days: [String] = MacBillsMonth.chargeDays(b, from: p.from, to: p.to, L)
            guard let first = days.first else { continue }
            let short: String = DateKit.monthName(p.key, short: true)
            let long: String = DateKit.monthName(p.key)
            if weekly {
                let paid: [Tx] = days.compactMap { MacBillsMonth.findPayment(b, $0, weekly: true, byId, byDate) }
                if paid.isEmpty { continue }
                let sum: Double = paid.reduce(0.0) { $0 + $1.amt }
                out.append(MacBillPast(id: p.key, month: short, monthLong: long, amt: sum, paid: true))
            } else {
                guard let isPaid = b.paid[String(first.prefix(7))] else { continue }
                let t: Tx? = MacBillsMonth.findPayment(b, first, weekly: false, byId, byDate)
                out.append(MacBillPast(id: p.key, month: short, monthLong: long, amt: t?.amt ?? b.amt, paid: isPaid))
            }
        }
        return out
    }
}

// MARK: - Calendar

/// The budget month's calendar: a Sunday-first grid with a column for each week's weight, then
/// the legend. Each day is a square with its number and one coin, bigger when more goes out
/// (√ of the day's total against the heaviest day). Today has a 2pt ring, days gone by are
/// dimmer, a payday is dashed mint with a "+". Every day can be clicked (only its charges show,
/// and a new bill lands on it); the picked day has a lime ring. The week column: the week's total
/// over a bar (paid soft lime, to pay lavender); the heaviest week ahead turns amber.
@MainActor
struct MacBillCalendar: View {
    struct Day: Identifiable {
        let iso: String
        let day: Int
        /// "Jan" on the 1st of a month after the period's first day.
        let monthMark: String?
        let count: Int
        let paidAmt: Double
        let dueAmt: Double
        /// nil when nothing goes out.
        let look: MacBillCoin.Look?
        /// Every charge that day is a subscription.
        let square: Bool
        let emoji: String
        let today: Bool
        let past: Bool
        let payday: Bool
        let aria: String
        var id: String { iso }
        var total: Double { paidAmt + dueAmt }
    }

    var days: [Day]
    var todayIso: String
    /// The lit day (day of the month), nil when every day shows.
    var picked: Int?
    var money: Money
    var onPick: (Int) -> Void

    nonisolated static let coinMin: CGFloat = 16
    nonisolated static let coinMax: CGFloat = 34
    static let weekWidth: CGFloat = 54

    /// The hairline between rows.
    static let rowLine = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)
    /// Bar and badge tracks.
    static let track = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1)
    /// The action pills: 44pt, 14pt, 16 sides.
    static let pill = GlowStyle(compact: true, height: 44, fontSize: 14, hPad: 16)

    /// Someone in the household is paid on this date.
    static func isPayday(_ iso: String, _ L: Ledger) -> Bool {
        let month = String(iso.prefix(7))
        let d: Int = Int(iso.suffix(2)) ?? 0
        let dim: Int = DateKit.daysIn(month)
        return L.household.incomes.contains { $0.amt > 0 && min($0.day, dim) == d }
    }

    /// "12k", "1.3k", "515".
    static func short(_ n: Double, _ money: Money) -> String {
        guard n >= 1000 else { return money.num(n) }
        let v: Double = n / 1000
        var s: String = n >= 10000 ? String(format: "%.0f", v) : String(format: "%.1f", v)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return s + "k"
    }

    /// Geist at a fixed size, for the small type inside the grid.
    nonisolated static func fixed(_ size: CGFloat, _ weight: GeistWeight = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }

    private struct WeekSum {
        var paid: Double = 0
        var due: Double = 0
        var last: String = ""
        var total: Double { paid + due }
    }

    /// The grid's rows: blanks before the first day (Sunday first) and after the last.
    private var rows: [[Day?]] {
        guard let first = days.first else { return [] }
        let weekday: Int = DateKit.cal.component(.weekday, from: DateKit.date(first.iso))
        var cells: [Day?] = Array(repeating: nil, count: max(0, weekday - 1))
        for d in days { cells.append(d) }
        while cells.count % 7 != 0 { cells.append(nil) }
        var out: [[Day?]] = []
        var k = 0
        while k < cells.count {
            out.append(Array(cells[k..<(k + 7)]))
            k += 7
        }
        return out
    }

    private func weekSum(_ row: [Day?]) -> WeekSum {
        var w = WeekSum()
        for case let d? in row {
            w.paid += d.paidAmt
            w.due += d.dueAmt
            w.last = d.iso
        }
        return w
    }

    /// The week ahead (not over yet) with the most still to pay.
    private func hotWeek(_ weeks: [WeekSum]) -> Int? {
        var best: Int?
        var most: Double = 0
        for (i, w) in weeks.enumerated() where w.last >= todayIso && w.due > most {
            most = w.due
            best = i
        }
        return best
    }

    var body: some View {
        let rows = self.rows
        let weeks: [WeekSum] = rows.map { weekSum($0) }
        let maxWk: Double = max(1, weeks.map(\.total).max() ?? 1)
        let maxDay: Double = max(1, days.map(\.total).max() ?? 1)
        let hot: Int? = hotWeek(weeks)
        let wk: CGFloat = MacBillCalendar.weekWidth
        return VStack(alignment: .leading, spacing: 0) {
            weekdays(wk)
            VStack(spacing: 5) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 5) {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, d in
                            cell(d, maxDay: maxDay)
                        }
                        weekCell(weeks[i], index: i, maxWk: maxWk, hot: i == hot)
                            .frame(width: wk)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Bill calendar")
            legend
        }
        .glassCard(padding: 12)
    }

    private func weekdays(_ wk: CGFloat) -> some View {
        HStack(spacing: 5) {
            ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, w in
                Text(w).font(.geist(11)).foregroundStyle(Tok.sub)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            Color.clear.frame(width: wk, height: 1)
        }
        .frame(height: 14)
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cell(_ d: Day?, maxDay: Double) -> some View {
        if let d {
            let on: Bool = picked == d.day
            let ratio: CGFloat = CGFloat((d.total / maxDay).squareRoot())
            Button { onPick(d.day) } label: {
                MacBillDayFace(day: d, selected: on, ratio: ratio)
            }
            .buttonStyle(PressStyle(scale: 0.96))
            .macRingHover(radius: 13)
            .help(d.aria + (on ? " · click again for every day" : ""))
            .accessibilityLabel(d.aria)
            .accessibilityAddTraits(on ? .isSelected : [])
            .accessibilityHint(on ? "Shows every day again" : "Shows only this day")
        } else {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .accessibilityHidden(true)
        }
    }

    private func weekCell(_ w: WeekSum, index: Int, maxWk: Double, hot: Bool) -> some View {
        let pf: CGFloat = CGFloat(w.paid / maxWk)
        let uf: CGFloat = CGFloat(w.due / maxWk)
        var aria: String = "Week \(index + 1): \(money.f(w.total)), \(money.f(w.due)) still to pay"
        if hot { aria += ", the heaviest week ahead" }
        let hotText: Color = .dyn(0xF3E56B, 0x7A5F00)
        let warm = LinearGradient(colors: [Color(hex: 0xF6EE9A), Color(hex: 0xF3C86B)], startPoint: .leading, endPoint: .trailing)
        let cool = LinearGradient(colors: [Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)], startPoint: .leading, endPoint: .trailing)
        return VStack(alignment: .leading, spacing: 5) {
            Text(MacBillCalendar.short(w.total, money))
                .font(.geist(12, .semibold))
                .foregroundStyle(hot ? hotText : Tok.sub)
                .lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { g in
                HStack(spacing: 0) {
                    Rectangle().fill(Color(hex: 0xD8F59A, opacity: 0.45))
                        .frame(width: g.size.width * min(1, pf))
                    Rectangle().fill(hot ? warm : cool)
                        .frame(width: g.size.width * min(1, uf))
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 6)
            .background(MacBillCalendar.track)
            .clipShape(Capsule())
        }
        .padding(.leading, 4)
        .frame(maxHeight: .infinity)
        .help(aria)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    private var legend: some View {
        MacBillFlow(spacing: 14, lineSpacing: 6) {
            legendItem(MacBillCoin(look: .paid, size: 14), "Paid")
            legendItem(MacBillCoin(look: .due, size: 14), "Due")
            legendItem(MacBillCoin(look: .late, size: 14, still: true), "Late")
            if days.contains(where: { $0.look == .skipped }) {
                legendItem(MacBillCoin(look: .skipped, size: 14), "Skipped")
            }
            legendItem(MacBillCoin(look: .due, square: true, size: 14), "Subscription")
            legendItem(MacBillCoin(look: .payday, size: 14), "Payday")
        }
        .padding(.top, 10)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    private func legendItem(_ coin: MacBillCoin, _ name: String) -> some View {
        HStack(spacing: 6) {
            coin
            Text(name).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
        }
    }
}

/// One square day: faint glass (dimmer gone by), today's 2pt ring, a payday's dashed mint, the
/// number top left, the coin, and the picked day's lime ring outside a 2pt gap.
private struct MacBillDayFace: View {
    let day: MacBillCalendar.Day
    let selected: Bool
    let ratio: CGFloat

    private static let radius: CGFloat = 13

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .background { box }
            .overlay {
                GeometryReader { g in
                    coin(g.size.width)
                        .offset(y: 2.5)
                        .frame(width: g.size.width, height: g.size.height)
                }
            }
            .overlay(alignment: .topLeading) { number }
            .overlay(alignment: .topTrailing) {
                if day.payday {
                    Text("+").font(MacBillCalendar.fixed(11, .semibold)).foregroundStyle(Tok.cap)
                        .padding(.top, 1).padding(.trailing, 5)
                }
            }
            .overlay {
                if selected { ring }
            }
            .contentShape(RoundedRectangle(cornerRadius: MacBillDayFace.radius, style: .continuous))
    }

    private var box: some View {
        let shape = RoundedRectangle(cornerRadius: MacBillDayFace.radius, style: .continuous)
        let fill: Color
        if day.payday {
            fill = .dyn(0x9FE8CF, 0x9FE8CF, night: 0.08, paper: 0.18)
        } else if day.past {
            fill = .dyn(0xFFFFFF, 0xFFFFFF, night: 0.015, paper: 0.3)
        } else {
            fill = .dyn(0xFFFFFF, 0xFFFFFF, night: 0.035, paper: 0.55)
        }
        return ZStack {
            shape.fill(fill)
            if day.payday {
                shape.strokeBorder(Color.dyn(0x9FE8CF, 0x2B8C6B, night: 0.75, paper: 0.7),
                                   style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            } else if day.today {
                shape.strokeBorder(Tok.text, lineWidth: 2)
            } else {
                shape.strokeBorder(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08), lineWidth: 1)
            }
        }
    }

    private var number: some View {
        let label: String = day.monthMark.map { "\(day.day) \($0)" } ?? "\(day.day)"
        return Text(label)
            .font(MacBillCalendar.fixed(10, day.today ? .semibold : .medium))
            .foregroundStyle(day.today ? Tok.text : Tok.sub)
            .opacity(day.past ? 0.55 : 1)
            .lineLimit(1)
            .padding(.leading, 6).padding(.top, 2)
    }

    @ViewBuilder
    private func coin(_ w: CGFloat) -> some View {
        if let look = day.look {
            let hi: CGFloat = min(MacBillCalendar.coinMax, (w * 0.73).rounded())
            let lo: CGFloat = min(MacBillCalendar.coinMin, (w * 0.36).rounded(), hi)
            let px: CGFloat = (lo + (hi - lo) * ratio).rounded()
            MacBillCoin(look: look, square: day.square, size: px, emoji: px >= 20 ? day.emoji : "",
                        count: day.count, tick: look == .paid)
        } else if day.payday {
            MacBillCoin(look: .payday, size: 24, emoji: "💰", emojiSize: 13)
        }
    }

    private var ring: some View {
        ZStack {
            RoundedRectangle(cornerRadius: MacBillDayFace.radius + 2, style: .continuous)
                .strokeBorder(Tok.bg, lineWidth: 2)
                .padding(-2)
            RoundedRectangle(cornerRadius: MacBillDayFace.radius + 4, style: .continuous)
                .strokeBorder(Color.dyn(0xD8F59A, 0x2B8C6B), lineWidth: 2)
                .padding(-4)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Coin

/// A glass coin lit from the top left. Due: lavender glow; paid: lime, faded, with a tick; late:
/// pink with a slow pulse (still with Reduce Motion); payday: mint; skipped (fix 16, as the
/// iPhone's `BillCalendar.Coin`): the due colours without their colour or glow, faint (40%,
/// Paper 50%). A subscription is a rounded square. A count badge when there's more than one
/// charge.
struct MacBillCoin: View {
    enum Look { case due, paid, late, payday, skipped }

    var look: Look
    var square = false
    var size: CGFloat
    var emoji = ""
    /// nil: 52% of the coin.
    var emojiSize: CGFloat? = nil
    var count = 1
    var tick = false
    var tickSize: CGFloat = 14
    /// A 2pt ring in the page colour (the paid row's overlapping coins).
    var ringed = false
    /// No pulse (the legend, history).
    var still = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var lit = false

    var body: some View {
        let paper: Bool = scheme == .light
        let shape: BoxShape = square ? .rounded(size * 0.3) : .circle
        let pulses: Bool = look == .late && !still && !reduce
        ZStack {
            if look == .late {
                OuterShadows(shape: shape, shadows: [BoxShadow(Color(hex: 0xF5A0A4, opacity: 0.8), blur: 22, spread: 3)])
                    .opacity(pulses && lit ? 1 : 0)
            }
            BoxSurface(shape: shape, shadows: MacBillCoin.shadows(look, paper)) {
                MacBillCoin.gradient(look, size)
            }
            if ringed {
                BoxOutline(kind: shape, grow: -1).stroke(Tok.bg, lineWidth: 2)
            }
            if !emoji.isEmpty {
                Text(emoji).font(.system(size: emojiSize ?? (size * 0.52).rounded()))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            if count > 1 { badge(paper).offset(x: 6, y: -6) }
        }
        .overlay(alignment: .bottomTrailing) {
            if tick { tickMark.offset(x: 5, y: 5) }
        }
        .saturation(look == .paid ? 0.7 : (look == .skipped ? 0 : 1))
        .opacity(look == .paid ? (paper ? 0.7 : 0.55) : (look == .skipped ? (paper ? 0.5 : 0.4) : 1))
        .onAppear {
            guard pulses else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { lit = true }
        }
        .accessibilityHidden(true)
    }

    private func badge(_ paper: Bool) -> some View {
        Text("\(count)")
            .font(MacBillCalendar.fixed(9, .semibold))
            .foregroundStyle(paper ? Color.white : Color(hex: 0x08110D))
            .lineLimit(1)
            .padding(.horizontal, 3)
            .frame(minWidth: 15, minHeight: 15)
            .background(Capsule().fill(paper ? Color(hex: 0x16201B) : Color(hex: 0xF2F5F3)))
            .fixedSize()
    }

    private var tickMark: some View {
        Circle().fill(Color(hex: 0x08110D))
            .frame(width: tickSize, height: tickSize)
            .overlay {
                Image(systemName: "checkmark")
                    .font(.system(size: tickSize * 0.45, weight: .heavy))
                    .foregroundStyle(Color(hex: 0xD8F59A))
            }
    }

    static func gradient(_ look: Look, _ size: CGFloat) -> RadialGradient {
        let c: (UInt32, UInt32, UInt32, CGFloat)
        switch look {
        case .due, .skipped: c = (0xF6EEFF, 0xCDB0FF, 0x8C6BD8, 0.48)
        case .paid: c = (0xF1FFD6, 0xD8F59A, 0x8FE3F0, 0.5)
        case .late: c = (0xFFE4E5, 0xF5A0A4, 0xD35E67, 0.5)
        case .payday: c = (0xE9FFF6, 0x9FE8CF, 0x3FA889, 0.5)
        }
        let stops: [Gradient.Stop] = [
            .init(color: Color(hex: c.0), location: 0),
            .init(color: Color(hex: c.1), location: c.3),
            .init(color: Color(hex: c.2), location: 1),
        ]
        return RadialGradient(stops: stops, center: UnitPoint(x: 0.35, y: 0.3),
                              startRadius: 0, endRadius: max(1, size * 0.955))
    }

    static func shadows(_ look: Look, _ paper: Bool) -> [BoxShadow] {
        switch look {
        case .due:
            if paper {
                return [BoxShadow(Color(hex: 0x8C6BD8, opacity: 0.35), blur: 10),
                        .inner(Color.black.opacity(0.15), y: -2),
                        .inner(Color.white.opacity(0.45), spread: 2)]
            }
            return [BoxShadow(Color(hex: 0xCDB0FF, opacity: 0.55), blur: 12),
                    .inner(Color.black.opacity(0.18), y: -2),
                    .inner(Color.white.opacity(0.35), spread: 2)]
        case .paid, .skipped:
            return []
        case .late:
            return [BoxShadow(Color(hex: 0xF5A0A4, opacity: 0.65), blur: 14)]
        case .payday:
            return [BoxShadow(Color(hex: 0x9FE8CF, opacity: 0.5), blur: 12)]
        }
    }
}

// MARK: - Pieces

/// Wrapping row: items `spacing` apart, lines `lineSpacing` apart, optionally centred.
struct MacBillFlow: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6
    var center = false

    private struct Line {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW: CGFloat = proposal.width ?? .infinity
        let lines: [Line] = MacBillFlow.lines(subviews, maxW, spacing)
        var h: CGFloat = 0
        var w: CGFloat = 0
        for (i, l) in lines.enumerated() {
            h += l.height + (i > 0 ? lineSpacing : 0)
            w = max(w, l.width)
        }
        let width: CGFloat = (center && maxW.isFinite) ? maxW : w
        return CGSize(width: width, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lines: [Line] = MacBillFlow.lines(subviews, bounds.width, spacing)
        var y: CGFloat = bounds.minY
        for l in lines {
            var x: CGFloat = center ? bounds.minX + (bounds.width - l.width) / 2 : bounds.minX
            for i in l.items {
                let sz: CGSize = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (l.height - sz.height) / 2), proposal: ProposedViewSize(sz))
                x += sz.width + spacing
            }
            y += l.height + lineSpacing
        }
    }

    private static func lines(_ subviews: Subviews, _ maxW: CGFloat, _ spacing: CGFloat) -> [Line] {
        var out: [Line] = []
        var cur = Line()
        for i in subviews.indices {
            let sz: CGSize = subviews[i].sizeThatFits(.unspecified)
            let grown: CGFloat = cur.items.isEmpty ? sz.width : cur.width + spacing + sz.width
            if !cur.items.isEmpty && grown > maxW {
                out.append(cur)
                cur = Line(items: [i], width: sz.width, height: sz.height)
            } else {
                cur.items.append(i)
                cur.width = grown
                cur.height = max(cur.height, sz.height)
            }
        }
        if !cur.items.isEmpty { out.append(cur) }
        return out
    }
}

/// The summary's ring (64pt, 5pt): the paid arc mint from the top; "71%" over "PAID".
private struct MacBillsRing: View {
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
                Text(label).font(MacBillCalendar.fixed(14, .semibold))
                    .lineBox(1, size: 14)
                Text("PAID").font(MacBillCalendar.fixed(9, .medium)).tracking(em: 0.06, size: 9)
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

/// The 10pt bar: paid (lime to cyan), late (pink), still due (lavender to violet).
private struct MacBillsSegBar: View {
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
        .background(MacBillCalendar.track)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// ⚠️ and the words, 12pt semibold pink in a 1pt pill.
private struct MacBillsLatePill: View {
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

/// A group's caption: "⚠️ LATE" and its total, 11pt medium, tracked.
private struct MacBillsLay: View {
    var icon: String
    var title: String
    var sum: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(icon + " " + title.uppercased()).lineLimit(1)
            Spacer(minLength: 8)
            if !sum.isEmpty { Text(sum).lineLimit(1) }
        }
        .font(.geist(11, .medium))
        .tracking(em: 0.08, size: 11)
        .foregroundStyle(Tok.sub)
        .padding(.top, 4).padding(.horizontal, 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A detail chip: 12pt on a faint pill with a 1pt edge.
private struct MacBillsChip: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(12)).foregroundStyle(Tok.text)
            .lineLimit(1)
            .padding(.vertical, 5).padding(.horizontal, 10)
            .background(Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.08)))
            .overlay(Capsule().strokeBorder(MacBillCalendar.track, lineWidth: 1))
    }
}

/// The tick: M5 12.5 l4.5 4.5 L19 7.5 in a 24-unit box.
private struct MacBillsTick: Shape {
    func path(in r: CGRect) -> Path {
        let s: CGFloat = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 5 * s, y: r.minY + 12.5 * s))
        p.addLine(to: CGPoint(x: r.minX + 9.5 * s, y: r.minY + 17 * s))
        p.addLine(to: CGPoint(x: r.minX + 19 * s, y: r.minY + 7.5 * s))
        return p
    }
}
