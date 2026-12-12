import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Reports

/// Last 7 days, who spent, where it went, top places and the six-month trend, with the
/// report download and the month's entries as CSV. Half and half on the open Duo, with
/// Full view to spread the report across the width.
@MainActor
struct ReportsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var full = false

    var body: some View {
        if let L = store.ledger() {
            Page(title: "Reports", cap: "More", route: .reports) {
                if router.isWide && !L.tx.isEmpty { fullToggle }
            } content: {
                if L.tx.isEmpty {
                    emptyCard(L).rise(0)
                } else if router.isWide && full {
                    fullLayout(L)
                } else {
                    TwoUp {
                        weekCard(L).rise(0)
                        whoCard(L).rise(1)
                    } right: {
                        whereCard(L, twoCol: false).rise(2)
                        placesCard(L).rise(3)
                        trendCard(L).rise(4)
                    }
                }
            }
        }
    }

    private var fullToggle: some View {
        GlowButton(full ? "Half view" : "Full view",
                   icon: full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", compact: true) {
            withAnimation(Motion.pick(reduce)) { full.toggle() }
        }
        .accessibilityHint(full ? "Shows the report in two halves" : "Spreads the report across the whole screen")
    }

    private func emptyCard(_ L: Ledger) -> some View {
        EmptyState(icon: "📊", title: "Reports start after your first week",
                   text: "There isn’t enough spending yet to compare. Check back once a few entries are in.",
                   action: (label: "Log spending", run: { router.add(store, L) }))
            .glassCard()
    }

    /// Full view: the week and who spent side by side, where it went across the width.
    private func fullLayout(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            RepRatioRow(ratio: 1.55, spacing: 14) {
                weekCard(L)
                whoCard(L)
            }
            .rise(0)
            whereCard(L, twoCol: true).rise(1)
            HStack(alignment: .top, spacing: 14) {
                trendCard(L)
                placesCard(L)
            }
            .rise(2)
        }
    }

    private func weekCard(_ L: Ledger) -> some View {
        let wk = L.lastSevenDays
        let total: Double = wk.reduce(0) { $0 + $1.value }
        let maxV: Double = max(1, wk.map(\.value).max() ?? 1)
        let hi: Int? = wk.first(where: { $0.value == maxV && $0.value > 0 })?.id
        return VStack(alignment: .leading, spacing: 0) {
            Text("Last 7 days").font(.geist(16)).foregroundStyle(Tok.sub)
            BigAmount(currency: L.money.currency, value: L.money.num(total), size: 34).padding(.top, 2)
            Text("Everyday spending; bills and loan payments left out").font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(wk) { b in
                    RepBar(label: b.label, value: b.value, ratio: b.value / maxV, hi: b.id == hi, money: L.money)
                }
            }
            .frame(height: 150)
            .padding(.top, 14)
        }
        .glassCard()
    }

    private func whoCard(_ L: Ledger) -> some View {
        let order: [Who] = [.a, .b, .joint]
        let vals: [Double] = order.map { L.spent(by: $0) }
        let top: Double = max(1, vals.max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Who spent").font(.geist(16)).foregroundStyle(Tok.sub)
            Text(L.periodLabel).font(.geist(12)).foregroundStyle(Tok.sub).padding(.bottom, 4)
            ForEach(Array(order.enumerated()), id: \.offset) { k, w in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle().fill(Tok.person(w)).frame(width: 10, height: 10)
                        Text(L.name(w)).font(.geist(15)).foregroundStyle(Tok.text)
                    }
                    HStack(spacing: 10) {
                        GlowBar(ratio: vals[k] / top, height: 8)
                        Text(L.money.f(vals[k])).font(.geist(14)).foregroundStyle(Tok.sub2).lineLimit(1).fixedSize()
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(L.name(w)): \(L.money.f(vals[k]))")
            }
        }
        .glassCard()
    }

    private func whereCard(_ L: Ledger, twoCol: Bool) -> some View {
        let top: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(twoCol ? 8 : 5))
        let first: Double = max(1, top.first?.spent ?? 1)
        let total: Double = max(L.totalSpent, 1)
        let cols: [GridItem] = [GridItem(.flexible(), spacing: 28, alignment: .top), GridItem(.flexible(), alignment: .top)]
        return VStack(alignment: .leading, spacing: 0) {
            Text("Where it went").font(.geist(16)).foregroundStyle(Tok.sub)
            Text(L.periodLabel).font(.geist(12)).foregroundStyle(Tok.sub)
            if top.isEmpty {
                Text("No spending recorded this month yet.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 10)
            } else if twoCol {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 0) {
                    ForEach(top) { r in whereRow(r, first: first, total: total, L) }
                }
            } else {
                ForEach(top) { r in whereRow(r, first: first, total: total, L) }
            }
            downloads(L).padding(.top, 14)
        }
        .glassCard()
    }

    private func whereRow(_ r: BudgetRow, first: Double, total: Double, _ L: Ledger) -> some View {
        let pct = Int((r.spent / total * 100).rounded())
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(r.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                Spacer(minLength: 8)
                Text("\(pct)%").font(.geist(13)).foregroundStyle(Tok.sub)
                Text(L.money.f(r.spent)).font(.geist(15, .medium)).foregroundStyle(Tok.sub2).lineLimit(1).fixedSize()
            }
            GlowBar(ratio: r.spent / first, height: 5)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(r.name): \(L.money.f(r.spent)), \(pct)% of spending")
    }

    /// Download this month's report, and the month's entries as CSV.
    private func downloads(_ L: Ledger) -> some View {
        HStack(spacing: 8) {
            ShareLink(item: ReportFile(name: L.reportFileName, text: L.reportCSV),
                      preview: SharePreview("Twofold report · \(L.periodLabel)")) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle").font(.system(size: 14, weight: .semibold))
                    Text("Download report")
                }
            }
            .buttonStyle(GlowStyle(kind: .glass, compact: true))
            .accessibilityHint("Shares this month’s report as a spreadsheet file")
            ShareLink(item: ReportFile(name: "twofold-\(L.ym).csv", text: L.activityCSV(L.monthTx)),
                      preview: SharePreview("Twofold entries · \(L.periodLabel)")) {
                Text("CSV")
            }
            .buttonStyle(GlowStyle(kind: .glass, compact: true))
            .accessibilityLabel("Entries as CSV")
            .accessibilityHint("Shares this month’s entries as a spreadsheet file")
        }
    }

    private func placesCard(_ L: Ledger) -> some View {
        let places = repTopPlaces(L)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Top places").font(.geist(16)).foregroundStyle(Tok.sub).padding(.bottom, 4)
            ForEach(Array(places.enumerated()), id: \.offset) { k, p in
                ListRow(title: p.name, sub: "\(p.count) time\(p.count == 1 ? "" : "s") this month", first: k == 0) {
                    InitialTile(name: p.name)
                } trailing: {
                    AmountText(text: L.money.f(p.total))
                }
            }
            if places.isEmpty {
                Text("Places show here once you log some everyday spending.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 6)
            }
        }
        .glassCard()
    }

    private func trendCard(_ L: Ledger) -> some View {
        let months: [RepMonth] = repSixMonths(L)
        let top: Double = max(1, months.map(\.value).max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Six-month trend").font(.geist(16)).foregroundStyle(Tok.sub)
            Text(repTrendText(months)).font(.geist(13)).foregroundStyle(Tok.sub2).padding(.top, 2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(months) { m in
                    RepBar(label: m.label, value: m.value, ratio: m.value / top, hi: m.current, money: L.money, showValue: false)
                }
            }
            .frame(height: 110)
            .padding(.top, 14)
        }
        .glassCard()
    }
}

/// This budget month's report as a CSV file for the share sheet (Save to Files, Mail, …).
struct ReportFile: Transferable {
    var name: String
    var text: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { (file: ReportFile) in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(file.name)
            try file.text.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}

/// One bar (a day or a month): grows from the bottom; the highlighted one is lit with the accent.
private struct RepBar: View {
    var label: String
    var value: Double
    var ratio: Double
    var hi: Bool
    var money: Money
    var showValue = true

    var body: some View {
        VStack(spacing: 6) {
            if showValue {
                Text(hi ? money.num(value) : " ").font(.geist(11, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(1).fixedSize().opacity(hi ? 1 : 0)
            }
            GeometryReader { g in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(hi ? AnyShapeStyle(Tok.accentGradient) : AnyShapeStyle(Tok.stroke))
                        .frame(height: max(6, g.size.height * CGFloat(min(1, max(0, ratio)))))
                }
            }
            Text(label).font(.geist(11)).foregroundStyle(hi ? Tok.text : Tok.sub)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(money.f(value))")
    }
}

private struct RepPlace {
    let name: String
    let total: Double
    let count: Int
}

/// The three places with the most everyday spending this budget month.
private func repTopPlaces(_ L: Ledger) -> [RepPlace] {
    var totals: [String: RepPlace] = [:]
    for t in L.monthExpenses where Ledger.isEveryday(t) {
        let name = t.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { continue }
        let key = name.lowercased()
        let cur = totals[key] ?? RepPlace(name: name, total: 0, count: 0)
        totals[key] = RepPlace(name: cur.name, total: cur.total + t.amt, count: cur.count + 1)
    }
    return Array(totals.values.sorted { $0.total > $1.total }.prefix(3))
}

private struct RepMonth: Identifiable {
    let id: String
    let label: String
    let value: Double
    let current: Bool
}

/// Spending in each of the last six budget months, this one last.
private func repSixMonths(_ L: Ledger) -> [RepMonth] {
    (0..<6).reversed().map { (k: Int) -> RepMonth in
        let p = L.period.shifted(-k)
        let v: Double = L.tx.filter { $0.type == .expense && p.contains($0.date) }.reduce(0) { $0 + $1.amt }
        return RepMonth(id: p.key, label: DateKit.monthName(p.key, short: true), value: v, current: k == 0)
    }
}

/// Last month against the four before it.
private func repTrendText(_ months: [RepMonth]) -> String {
    guard months.count == 6 else { return "" }
    let last = months[4].value
    let before: [Double] = months[0..<4].map(\.value).filter { $0 > 0 }
    guard last > 0, !before.isEmpty else { return "A trend shows once there are a few months of spending in." }
    let avg: Double = before.reduce(0, +) / Double(before.count)
    let pct = Int(((last - avg) / avg * 100).rounded())
    if abs(pct) < 1 { return "Last month was about the same as the months before it." }
    return pct < 0 ? "Down \(-pct)%: last month was lower than the months before it."
                   : "Up \(pct)%: last month was higher than the months before it."
}

/// Two views side by side, the first `ratio` times as wide as the second (Reports, Full view).
private struct RepRatioRow: Layout {
    var ratio: CGFloat = 1.55
    var spacing: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w: CGFloat = proposal.width ?? 600
        let ws = widths(w, subviews.count)
        var h: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            h = max(h, s.sizeThatFits(ProposedViewSize(width: ws[i], height: nil)).height)
        }
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ws = widths(bounds.width, subviews.count)
        var x = bounds.minX
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: ws[i], height: nil))
            x += ws[i] + spacing
        }
    }

    private func widths(_ total: CGFloat, _ n: Int) -> [CGFloat] {
        guard n >= 2 else { return Array(repeating: total, count: max(n, 0)) }
        let avail = max(0, total - spacing)
        let a = avail * ratio / (ratio + 1)
        return [a, avail - a] + Array(repeating: CGFloat(0), count: n - 2)
    }
}
