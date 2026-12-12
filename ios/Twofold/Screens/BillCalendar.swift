import SwiftUI

/// The month calendar, the last card of Bills' month details (Duo5SplitBills picks a day with
/// chips; the calendar stays as the way to see the whole month): "December 2026" (16pt
/// semibold) and what's due this month (12pt) above a Monday-first grid of days (".day": 34pt high, 13pt medium, 2pt apart).
/// The budget month's days are full strength; the days before and after it that fill the first
/// and last week are dim and can't be picked. A dot under a day with bills (mint: still due,
/// red: overdue, soft: all paid), today ringed, paydays dashed, the picked day lit. Any day of
/// the budget month can be picked; what picking the picked day again does is up to `onPick`.
/// A budget month that doesn't start on the 1st runs across two months: its range shows under
/// the title and the 1st of the next month carries its month's name.
@MainActor
struct BillCalendar: View {
    var L: Ledger
    /// The lit day (day of the month), nil when every bill shows.
    var picked: Int?
    /// "AED 15,298 due this month"
    var note: String
    /// Bills overdue this month (shown after the note, in red).
    var overdue: Int = 0
    var onPick: (Int) -> Void

    private struct Cell: Identifiable {
        /// "yyyy-MM-dd"
        let id: String
        let day: Int
        /// In the budget month (pickable); the days around it are dim.
        let inPeriod: Bool
        /// "Jan" on the 1st of a month after the period's first day, else nil.
        let monthMark: String?
        let bills: Int
        let due: Bool
        let late: Bool
        let today: Bool
        let payday: Bool
    }

    /// "Dec 14", as the boards write dates.
    static func monthDay(_ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        return "\(DateKit.monthName(String(iso.prefix(7)), short: true)) \(d)"
    }

    /// Someone in the household is paid on this date.
    static func isPayday(_ iso: String, _ L: Ledger) -> Bool {
        let month = String(iso.prefix(7))
        let d = Int(iso.suffix(2)) ?? 0
        let dim = DateKit.daysIn(month)
        return L.household.incomes.contains { $0.amt > 0 && min($0.day, dim) == d }
    }

    private var cells: [Cell] {
        let p = L.period
        let rows = L.billRows
        // Monday first: Calendar weekday 1 = Sunday … 7 = Saturday.
        let weekday = DateKit.cal.component(.weekday, from: DateKit.date(p.from))
        let lead = (weekday + 5) % 7
        var out: [Cell] = []
        for k in stride(from: lead, to: 0, by: -1) {
            out.append(outside(Period.addDays(p.from, -k)))
        }
        for (k, iso) in p.dates.enumerated() {
            let d = Int(iso.suffix(2)) ?? 1
            let bs: [BillRow] = rows.filter { $0.due == iso }
            let due = bs.contains { !$0.isPaid }
            let mark: String? = (k > 0 && d == 1) ? DateKit.monthName(String(iso.prefix(7)), short: true) : nil
            out.append(Cell(id: iso, day: d, inPeriod: true, monthMark: mark, bills: bs.count, due: due,
                            late: due && iso < L.todayIso, today: iso == L.todayIso, payday: BillCalendar.isPayday(iso, L)))
        }
        var j = 1
        while out.count % 7 != 0 {
            out.append(outside(Period.addDays(p.to, j)))
            j += 1
        }
        return out
    }

    private func outside(_ iso: String) -> Cell {
        Cell(id: iso, day: Int(iso.suffix(2)) ?? 1, inPeriod: false, monthMark: nil, bills: 0, due: false,
             late: false, today: false, payday: false)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 4).padding(.bottom, 8)
            HStack(spacing: 2) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, w in
                    Text(w).font(.geist(11)).foregroundStyle(Tok.sub).frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 4)
            .accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(cells) { c in cell(c) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Pick a day")
        }
        .glassCard(vertical: 16, horizontal: 14)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DateKit.monthLabel(L.ym)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                if L.cycleStart > 1 {
                    Text(L.period.rangeLabel).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            Spacer(minLength: 0)
            noteText.font(.geist(12)).multilineTextAlignment(.trailing)
        }
    }

    private var noteText: Text {
        let base: Text = Text(note).foregroundStyle(Tok.sub)
        guard overdue > 0 else { return base }
        let late: Text = Text(" · \(overdue) overdue").foregroundStyle(Tok.hot)
        return base + late
    }

    @ViewBuilder
    private func cell(_ c: Cell) -> some View {
        if !c.inPeriod {
            face(c, selected: false).accessibilityHidden(true)
        } else {
            let selected = picked == c.day
            Button { onPick(c.day) } label: {
                face(c, selected: selected)
            }
            .buttonStyle(.press)
            .accessibilityLabel(label(c))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityHint(selected ? "Shows every bill" : c.bills > 0 ? "Shows this day’s bills" : "Picks this day")
        }
    }

    /// ".day": the number centred in a 34pt ellipse the width of the column; the 4pt dot 3pt
    /// above the bottom. Picked: the lit gradient (Paper ink). Today: inset 1.5pt ring (drawn
    /// over the lit fill too, as CSS draws inset shadows over the background).
    private func face(_ c: Cell, selected: Bool) -> some View {
        let text: Color = selected ? Tok.onLit : c.inPeriod ? Tok.chipText : Tok.dim
        return VStack(spacing: 0) {
            if let mark = c.monthMark {
                Text(mark).font(.geist(8, .semibold)).lineLimit(1)
            }
            Text("\(c.day)").font(.geist(13, .medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(text)
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background {
            if selected {
                Ellipse().fill(Tok.litGradient)
            } else if c.payday && !c.today {
                Ellipse().strokeBorder(Tok.sub, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .overlay {
            if c.today {
                Ellipse().strokeBorder(BillCalendar.todayRing, lineWidth: 1.5)
            }
        }
        .overlay(alignment: .bottom) {
            if c.bills > 0 {
                Circle().fill(dotColor(c, selected: selected))
                    .frame(width: 4, height: 4).padding(.bottom, 3)
            }
        }
        .contentShape(Ellipse())
        .animation(.easeOut(duration: 0.2), value: selected)
    }

    private static let todayRing = Color.dyn(0x9FE8CF, 0x1F7A5C)

    private func dotColor(_ c: Cell, selected: Bool) -> Color {
        if selected { return .dyn(0x08110D, 0xBDEFD9) }
        if c.late { return Tok.hot }
        if c.due { return .dyn(0xD8F59A, 0x3C8A1E) }
        return Tok.dim
    }

    private func label(_ c: Cell) -> String {
        var parts: [String] = [DateKit.monthName(String(c.id.prefix(7))) + " \(c.day)"]
        if c.today { parts.append("today") }
        if c.bills > 0 {
            parts.append("\(c.bills) bill" + (c.bills == 1 ? "" : "s"))
            parts.append(c.late ? "overdue" : c.due ? "due" : "paid")
        }
        if c.payday { parts.append("payday") }
        return parts.joined(separator: ", ")
    }
}
