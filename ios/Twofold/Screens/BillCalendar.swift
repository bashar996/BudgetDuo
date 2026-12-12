import SwiftUI

/// The budget month's calendar on Bills: one day per circle from the period's first day to its
/// last (weekday-aligned; a budget month that doesn't start on the 1st runs across two months,
/// and the 1st of the next month carries its month's name). Dots under the days with bills
/// (accent: still due, red: overdue, soft: all paid), today ringed, paydays dashed, the picked
/// day lit. Any day can be picked (`router.billDay`): the list shows only that day's bills;
/// picking it again shows them all.
@MainActor
struct BillCalendar: View {
    var L: Ledger
    var hint: String
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    private struct Cell: Identifiable {
        let id: Int
        /// 0 for the blanks before the first day.
        let day: Int
        /// "yyyy-MM-dd" ("" for blanks).
        let iso: String
        /// "Dec" on the first day of a month after the period's first day, else nil.
        let monthMark: String?
        let bills: Int
        let due: Bool
        let late: Bool
        let today: Bool
        let payday: Bool
    }

    private var cells: [Cell] {
        let p = L.period
        let first = DateKit.cal.component(.weekday, from: DateKit.date(p.from)) - 1
        var out: [Cell] = (0..<max(0, first)).map {
            Cell(id: $0, day: 0, iso: "", monthMark: nil, bills: 0, due: false, late: false, today: false, payday: false)
        }
        let rows = L.billRows
        for (k, iso) in p.dates.enumerated() {
            let d = Int(iso.suffix(2)) ?? 1
            let month = String(iso.prefix(7))
            let dim = DateKit.daysIn(month)
            let bs = rows.filter { $0.due == iso }
            let due = bs.contains { !$0.isPaid }
            let payday = L.household.incomes.contains { $0.amt > 0 && min($0.day, dim) == d }
            let mark: String? = (k > 0 && d == 1) ? DateKit.monthName(month, short: true) : nil
            out.append(Cell(id: 100 + k, day: d, iso: iso, monthMark: mark, bills: bs.count, due: due,
                            late: due && iso < L.todayIso, today: iso == L.todayIso, payday: payday))
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 4).padding(.bottom, 10)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, w in
                    Text(w).font(.geist(11)).foregroundStyle(Tok.sub).frame(maxWidth: .infinity).padding(.bottom, 2)
                        .accessibilityHidden(true)
                }
                ForEach(cells) { c in cell(c) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Pick a day")
            legend.padding(.top, 12).padding(.horizontal, 4)
        }
        .glassCard(padding: 14)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DateKit.monthLabel(L.ym)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                if L.cycleStart > 1 {
                    Text(L.period.rangeLabel).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            Spacer(minLength: 0)
            Text(hint).font(.geist(12)).foregroundStyle(Tok.sub).multilineTextAlignment(.trailing)
        }
    }

    @ViewBuilder
    private func cell(_ c: Cell) -> some View {
        if c.day == 0 {
            Color.clear.frame(height: 42).accessibilityHidden(true)
        } else {
            let selected = router.billDay == c.day
            Button {
                withAnimation(Motion.pick(reduce, Motion.quick)) { router.billDay = selected ? nil : c.day }
            } label: {
                face(c, selected: selected)
            }
            .buttonStyle(PressStyle(scale: 0.92))
            .accessibilityLabel(label(c))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityHint(selected ? "Shows every bill again" : c.bills > 0 ? "Shows only this day’s bills" : "Picks this day")
        }
    }

    private func face(_ c: Cell, selected: Bool) -> some View {
        let text: Color = selected ? Tok.onLit : c.late ? Tok.hot : Tok.text
        return VStack(spacing: 1) {
            if let mark = c.monthMark {
                Text(mark).font(.geist(8, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            }
            Text("\(c.day)").font(.geist(13, .medium)).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 2) {
                ForEach(0..<min(c.bills, 3), id: \.self) { _ in
                    Circle().fill(dotColor(c, selected: selected)).frame(width: 4, height: 4)
                }
            }
            .frame(height: 4)
        }
        .foregroundStyle(text)
        .frame(maxWidth: .infinity)
        .frame(height: 42)
        .background { ring(c, selected: selected) }
        .contentShape(Rectangle())
    }

    private func dotColor(_ c: Cell, selected: Bool) -> Color {
        if selected { return Tok.onLit }
        if c.late { return Tok.hot }
        if c.due { return Tok.accentA }
        return Tok.dim
    }

    @ViewBuilder
    private func ring(_ c: Cell, selected: Bool) -> some View {
        if selected {
            Circle().fill(Tok.litGradient).frame(width: 40, height: 40)
                .shadow(color: Tok.glow.opacity(0.3), radius: 8)
        } else if c.today {
            Circle().strokeBorder(Tok.cap, lineWidth: 1.5).frame(width: 38, height: 38)
        } else if c.payday {
            Circle().strokeBorder(Tok.sub, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(width: 38, height: 38)
        }
    }

    private func label(_ c: Cell) -> String {
        let month: String = DateKit.monthName(String(c.iso.prefix(7)), short: true)
        var parts = ["\(c.day) \(month)"]
        if c.today { parts.append("today") }
        if c.bills > 0 {
            parts.append("\(c.bills) bill" + (c.bills == 1 ? "" : "s"))
            parts.append(c.late ? "overdue" : c.due ? "due" : "paid")
        }
        if c.payday { parts.append("payday") }
        return parts.joined(separator: ", ")
    }

    private var legend: some View {
        FlowRow(spacing: 12) {
            legendDot("Due", Tok.accentA)
            legendDot("Overdue", Tok.hot)
            legendDot("Paid", Tok.dim)
            legendRing("Today", dashed: false)
            legendRing("Payday", dashed: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func legendDot(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
        }
    }

    private func legendRing(_ text: String, dashed: Bool) -> some View {
        HStack(spacing: 5) {
            Group {
                if dashed {
                    Circle().strokeBorder(Tok.sub, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                } else {
                    Circle().strokeBorder(Tok.cap, lineWidth: 1.5)
                }
            }
            .frame(width: 12, height: 12)
            Text(text).font(.geist(12)).foregroundStyle(Tok.sub)
        }
    }
}
