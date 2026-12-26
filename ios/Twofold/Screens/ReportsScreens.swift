import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Reports

/// Last 7 days, who spent, where it went, top places and the six-month trend, with the
/// report download and the month's entries as CSV.
///
/// Open Duo (a page, full width): Full view is Duo5WideReports — the week and who spent side
/// by side (1.55 : 1), where it went across the width in two columns, Download report and CSV
/// in the header. Half view lays the cards out as the right half of Duo5HomeReports, in the
/// two halves. Folded: Duo5HomeReports' column (the downloads at the foot of Where it went).
/// Top places and the six-month trend are summed up under Where it went as on the boards;
/// their own cards follow below.
@MainActor
struct ReportsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var full = true
    /// Folded and upright: the weeks, months and who spent what, opened from the footnote.
    @State private var more = false

    var body: some View {
        if let L = store.ledger() {
            if router.isWide {
                Page(title: "Reports · \(L.monthName)", cap: router.titleUnder(.reports, or: "More"), route: .reports, focused: true) {
                    headerButtons(L)
                } content: {
                    // Month in a jar (Month27RepDuo): first, the shelf beside the card.
                    ReportsJarBlock(L: L, side: true).rise(0)
                    if L.tx.isEmpty {
                        emptyCard(L).rise(0)
                    } else if full {
                        fullLayout(L)
                    } else {
                        TwoUp {
                            weekCard(L, wide: false).rise(0)
                            whoCard(L).rise(1)
                        } right: {
                            whereCard(L, twoCol: false, downloads: true).rise(2)
                            placesCard(L).rise(3)
                            trendCard(L).rise(4)
                        }
                    }
                }
            } else {
                // Fold5MoreReports / Up5MoreReports: the month's total, where it went, and the
                // footnote that opens the rest.
                Page(title: "Reports", cap: router.titleUnder(.reports, or: "More"), route: .reports, spacing: 0) {
                    // Month in a jar (Month27RepUp / RepFold): first, the shelf under the card.
                    ReportsJarBlock(L: L, bottom: 12).rise(0)
                    if L.tx.isEmpty {
                        emptyCard(L).rise(0)
                    } else {
                        foldedLayout(L)
                    }
                }
            }
        }
    }

    // MARK: Folded and upright

    private func foldedLayout(_ L: Ledger) -> some View {
        let spent: Double = L.monthExpenses.reduce(0) { $0 + $1.amt }
        return VStack(alignment: .leading, spacing: 0) {
            foldTopCard(L, spent: spent).rise(0)
            foldListCard(L, spent: spent)
                .padding(.top, 12)
                .rise(1)
            Button {
                withAnimation(Motion.pick(reduce)) { more.toggle() }
            } label: {
                Text(more ? "Hide the weeks, months and who spent what." : "Open the full view for weeks, months and who spent what.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .padding(.top, 12).padding(.horizontal, 6)
            .accessibilityHint(more ? "Hides the other report cards" : "Shows the last 7 days, who spent, top places, the six-month trend and the downloads")
            if more {
                VStack(alignment: .leading, spacing: 12) {
                    weekCard(L, wide: false)
                    whoCard(L)
                    placesCard(L)
                    trendCard(L)
                    HStack(spacing: 8) {
                        downloadButton(L)
                        csvButton(L)
                    }
                }
                .padding(.top, 12)
                .transition(.opacity.combined(with: .offset(y: 10)))
            }
        }
    }

    /// "Spent in December" (caption), the total (22pt 600, 6 below) and how it compares
    /// (14pt soft, line height 1.45, 4 below); 18pt padding.
    private func foldTopCard(_ L: Ledger, spent: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("Spent in \(L.monthName)")
            Text(L.money.f(spent)).font(.geist(22, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 6)
            if let note = repCompare(L, spent: spent) {
                Text(note).font(.geist(14)).foregroundStyle(Tok.sub2).lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
        .glassCard(padding: 18)
    }

    /// The four biggest categories (".card" 6 × 18 of ".lrow"s, each with a hairline above):
    /// name, share of spending, amount.
    private func foldListCard(_ L: Ledger, spent: Double) -> some View {
        let top: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(4))
        let total: Double = max(spent, L.totalSpent, 1)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(top) { r in
                ListRow(title: r.name, sub: "\(Int((r.spent / total * 100).rounded()))%", first: false, trailing: {
                    AmountText(text: L.money.f(r.spent))
                })
                .accessibilityLabel("\(r.name): \(L.money.f(r.spent)), \(Int((r.spent / total * 100).rounded()))% of spending")
            }
            if top.isEmpty {
                Text("No spending recorded this month yet.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.vertical, 12)
            }
        }
        .glassCard(vertical: 6, horizontal: 18)
    }

    // MARK: Header

    /// Full view: Download report and CSV (as on Duo5WideReports), then Half view. Half view:
    /// Full view (as on Duo5HomeReports). Folded: nothing (the downloads sit in Where it went).
    @ViewBuilder private func headerButtons(_ L: Ledger) -> some View {
        if router.isWide && !L.tx.isEmpty {
            HStack(spacing: 8) {
                if full {
                    downloadButton(L)
                    csvButton(L)
                }
                viewToggle
            }
        }
    }

    private var viewToggle: some View {
        Button {
            withAnimation(Motion.pick(reduce)) { full.toggle() }
        } label: {
            HStack(spacing: 8) {
                RepExpandIcon(collapse: full)
                    .stroke(style: StrokeStyle(lineWidth: 2.2 * 16 / 24, lineCap: .round, lineJoin: .round))
                    .frame(width: 16, height: 16)
                Text(full ? "Half view" : "Full view")
            }
        }
        .buttonStyle(ReportsPillStyle())
        .accessibilityHint(full ? "Shows the report in two halves" : "Spreads the report across the whole screen")
    }

    /// This month's report as a spreadsheet file.
    private func downloadButton(_ L: Ledger) -> some View {
        ShareLink(item: ReportFile(name: L.reportFileName, text: L.reportCSV),
                  preview: SharePreview("Twofold report · \(L.periodLabel)")) {
            Text("Download report")
        }
        .buttonStyle(ReportsPillStyle())
        .accessibilityHint("Shares this month’s report as a spreadsheet file")
    }

    /// This month's entries as CSV.
    private func csvButton(_ L: Ledger) -> some View {
        ShareLink(item: ReportFile(name: "twofold-\(L.ym).csv", text: L.activityCSV(L.monthTx)),
                  preview: SharePreview("Twofold entries · \(L.periodLabel)")) {
            Text("CSV")
        }
        .buttonStyle(ReportsPillStyle())
        .accessibilityLabel("Entries as CSV")
        .accessibilityHint("Shares this month’s entries as a spreadsheet file")
    }

    // MARK: Layouts

    /// Duo5StatesEmpty: the plain state card (emoji, title, text, Log spending).
    private func emptyCard(_ L: Ledger) -> some View {
        ReportsStateCard(icon: "📊", title: "Reports start after your first week",
                         text: "There isn’t enough spending yet to compare. Check back once a few entries are in.",
                         action: (label: "Log spending", run: { router.add(store, L) }))
            .frame(maxWidth: router.isWide ? 420 : .infinity, alignment: .leading)
    }

    /// Duo5WideReports: the week and who spent side by side (1.55fr 1fr, 14 apart, the same
    /// height), where it went across the width; then top places and the trend side by side.
    private func fullLayout(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ReportsRatioRow(ratio: 1.55, spacing: 14) {
                weekCard(L, wide: true)
                whoCard(L)
            }
            .rise(0)
            whereCard(L, twoCol: true, downloads: false).rise(1)
            ReportsRatioRow(ratio: 1, spacing: 14) {
                placesCard(L)
                trendCard(L)
            }
            .rise(2)
        }
    }

    // MARK: Cards

    /// "Last 7 days", the total (34pt 600) and a bar a day; the biggest day is lit.
    /// Full view: bars 150pt tall, 12 apart; half and folded: 110pt, 8 apart.
    private func weekCard(_ L: Ledger, wide: Bool) -> some View {
        let wk = L.lastSevenDays
        let total: Double = wk.reduce(0) { $0 + $1.value }
        let top: Double = wk.map(\.value).max() ?? 0
        let maxV: Double = max(1, top)
        let hi: Int? = top > 0 ? wk.first(where: { $0.value == top })?.id : nil
        return VStack(alignment: .leading, spacing: 0) {
            Text("Last 7 days").font(.geist(16)).foregroundStyle(Tok.sub2)
            Text(L.money.f(total))
                .font(.geist(34, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 2)
                .accessibilityLabel("\(L.money.f(total)) of everyday spending; bills and loan payments left out")
            HStack(alignment: .bottom, spacing: wide ? 12 : 8) {
                ForEach(wk) { b in
                    RepBar(label: b.label, value: b.value, ratio: b.value / maxV, hi: b.id == hi, money: L.money)
                }
            }
            .frame(height: wide ? 150 : 110)
            .padding(.top, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard()
    }

    /// "Who spent": each of you and Joint, most first, a bar (the most is 72% of the row)
    /// and the amount after it.
    private func whoCard(_ L: Ledger) -> some View {
        let rows: [RepWho] = [Who.a, Who.b, Who.joint]
            .map { RepWho(who: $0, value: L.spent(by: $0)) }
            .sorted { $0.value > $1.value }
        let top: Double = max(1, rows.first?.value ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Who spent").font(.geist(16)).foregroundStyle(Tok.sub2)
            ForEach(rows) { r in
                VStack(alignment: .leading, spacing: 6) {
                    Text(L.name(r.who)).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                    RepBarRow(ratio: r.value / top) {
                        GlowBar(ratio: 1)
                        Text(L.money.f(r.value)).font(.geist(14)).foregroundStyle(RepTok.amount)
                            .lineLimit(1).fixedSize()
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(L.name(r.who)): \(L.money.f(r.value))")
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard()
    }

    /// "Where it went": the biggest categories (two columns 28 apart in Full view), the top
    /// places and trend in one line, and (half / folded) Download report and CSV.
    private func whereCard(_ L: Ledger, twoCol: Bool, downloads: Bool) -> some View {
        let top: [BudgetRow] = Array(L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }.prefix(6))
        let total: Double = max(L.totalSpent, 1)
        let cols: [GridItem] = [GridItem(.flexible(), spacing: 28, alignment: .top), GridItem(.flexible(), alignment: .top)]
        let summary: String? = repSummary(L)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Where it went").font(.geist(16)).foregroundStyle(Tok.sub2)
            if top.isEmpty {
                Text("No spending recorded this month yet.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 10)
            } else if twoCol {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 0) {
                    ForEach(top) { r in whereRow(r, total: total, L) }
                }
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(top) { r in whereRow(r, total: total, L) }
                }
            }
            if let summary {
                Text(summary).font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            if downloads {
                HStack(spacing: 8) {
                    downloadButton(L)
                    csvButton(L)
                }
                .padding(.top, 14)
            }
        }
        .glassCard()
    }

    /// Name and amount, 15pt, 10 above and below, a hairline under it.
    private func whereRow(_ r: BudgetRow, total: Double, _ L: Ledger) -> some View {
        let pct = Int((r.spent / total * 100).rounded())
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(r.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
            Spacer(minLength: 8)
            Text(L.money.f(r.spent)).font(.geist(15)).foregroundStyle(RepTok.amount).lineLimit(1).fixedSize()
        }
        .padding(.top, 10)
        .padding(.bottom, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(RepTok.line).frame(height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(r.name): \(L.money.f(r.spent)), \(pct)% of spending")
    }

    /// The three places with the most everyday spending, as rows like Where it went's.
    private func placesCard(_ L: Ledger) -> some View {
        let places = repTopPlaces(L)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Top places").font(.geist(16)).foregroundStyle(Tok.sub2)
            ForEach(Array(places.enumerated()), id: \.offset) { _, p in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(p.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(L.money.f(p.total)) · \(p.count) time\(p.count == 1 ? "" : "s")")
                        .font(.geist(15)).foregroundStyle(RepTok.amount).lineLimit(1).fixedSize()
                }
                .padding(.top, 10)
                .padding(.bottom, 11)
                .overlay(alignment: .bottom) { Rectangle().fill(RepTok.line).frame(height: 1) }
                .accessibilityElement(children: .combine)
            }
            if places.isEmpty {
                Text("Places show here once you log some everyday spending.").font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard()
    }

    /// Spending in each of the last six budget months, drawn like the week (this month lit).
    private func trendCard(_ L: Ledger) -> some View {
        let months: [RepMonth] = repSixMonths(L)
        let top: Double = max(1, months.map(\.value).max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Six-month trend").font(.geist(16)).foregroundStyle(Tok.sub2)
            Text(repTrendText(months)).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(months) { m in
                    RepBar(label: m.label, value: m.value, ratio: m.value / top, hi: m.current, money: L.money)
                }
            }
            .frame(height: 110)
            .padding(.top, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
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

// MARK: - Shared with Settle up

/// The boards' small glass pill (".gg", 44pt tall, 14pt 600, 16pt sides): Download report,
/// CSV, Full view, and the state cards' buttons.
struct ReportsPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        RepPillBody(configuration: configuration)
    }

    private struct RepPillBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(14, .semibold))
                .foregroundStyle(Tok.ggText)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background { GlowFill(kind: .glass) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.42)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}

/// The state boards' plain card (Duo5StatesEmpty / Duo5StatesOffline: 18pt padding, a 26pt
/// emoji, a 17pt 600 title 8 below it, 14pt text at 1.45 line height, a small glass pill).
struct ReportsStateCard: View {
    var icon: String? = nil
    var title: String
    var text: String
    var titleSize: CGFloat = 17
    var action: (label: String, run: () -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let icon {
                Text(icon).font(.system(size: 26)).accessibilityHidden(true)
            }
            Text(title).font(.geist(titleSize, .semibold)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, icon == nil ? 0 : 8)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.geist(14)).foregroundStyle(RepTok.soft).lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if let action {
                Button(action.label, action: action.run)
                    .buttonStyle(ReportsPillStyle())
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 18)
    }
}

/// Two views side by side, the first `ratio` times as wide as the second, both as tall as
/// the taller (CSS grid rows stretch). Reports' Full view (1.55fr 1fr) and Settle up's
/// halves (1fr 1fr). Views that should fill the height use `.frame(maxHeight: .infinity)`.
struct ReportsRatioRow: Layout {
    var ratio: CGFloat = 1.55
    var spacing: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w: CGFloat = proposal.width ?? 600
        return CGSize(width: w, height: rowHeight(w, subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let ws = widths(bounds.width, subviews.count)
        let h = rowHeight(bounds.width, subviews)
        var x = bounds.minX
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: ws[i], height: h))
            x += ws[i] + spacing
        }
    }

    private func rowHeight(_ w: CGFloat, _ subviews: Subviews) -> CGFloat {
        let ws = widths(w, subviews.count)
        var h: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            h = max(h, s.sizeThatFits(ProposedViewSize(width: ws[i], height: nil)).height)
        }
        return h
    }

    private func widths(_ total: CGFloat, _ n: Int) -> [CGFloat] {
        guard n >= 2 else { return Array(repeating: total, count: max(n, 0)) }
        let avail = max(0, total - spacing)
        let a = avail * ratio / (ratio + 1)
        return [a, avail - a] + Array(repeating: CGFloat(0), count: n - 2)
    }
}

// MARK: - Month in a jar

/// Reports' first card (Month27RepUp / RepFold / RepDuo and their Paper twins): the budget
/// month's jar (lid off while it's live), "<Month> in a jar", what's gone in, "Day 12 of 31"
/// (its dates once it's over) and a chevron; under it the earlier months on a shelf (up to 5, on
/// the shelf's one scale, the latest finished one fresh and bold). Each opens its month
/// (`Route.monthJar`). With no entries yet this month it shows the latest month that has a
/// jar; with no jar at all, nothing. `side` (the open Duo's full page): the shelf beside the
/// card instead of under it. `bottom`: space under it, only when it shows.
struct ReportsJarBlock: View {
    var L: Ledger
    var side: Bool = false
    var bottom: CGFloat = 0
    @Environment(Router.self) private var router
    @Environment(\.railShown) private var railShown
    @Environment(\.halfPane) private var halfPane

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        let shelf: [MonthJar] = MonthJarBuilder.shelf(household: L.household, tx: L.tx, today: L.todayIso)
        if let lead = shelf.last {
            let earlier: [MonthJar] = Array(shelf.dropLast().suffix(5))
            let scale: Double = MonthJarBuilder.scale(shelf)
            Group {
                if side && wide {
                    HStack(alignment: .bottom, spacing: 14) {
                        card(lead, scale: scale)
                            .frame(maxWidth: .infinity)
                        if earlier.isEmpty {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        } else {
                            shelfRow(earlier, scale: scale)
                                .frame(maxWidth: .infinity)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        card(lead, scale: scale)
                        if !earlier.isEmpty {
                            shelfRow(earlier, scale: scale)
                                .padding(.top, 10).padding(.bottom, 2)
                        }
                    }
                }
            }
            .padding(.bottom, bottom)
        }
    }

    /// ".bigc": the jar (232 / 150 / 216 tall), 20 apart from the month (20/600), the total
    /// (46/600) and the pill; the chevron at the right. 20 / 20 / 18 inside.
    private func card(_ j: MonthJar, scale: Double) -> some View {
        let m = L.money
        let xl: CGFloat = wide ? 232 : (railShown ? 150 : 216)
        let big: CGFloat = railShown ? 36 : 46
        let when: String = j.live ? "day \(j.day) of \(j.days)" : j.period.rangeLabel
        let total: String = m.f(j.total) + (j.live ? " so far" : "")
        let aria: String = j.title + ", " + when + ", " + total
        return Button { router.open(.monthJar(j.key)) } label: {
            HStack(spacing: railShown ? 14 : 20) {
                MonthJarMini(jar: j, scale: scale, height: xl)
                VStack(alignment: .leading, spacing: 0) {
                    Text(j.title).font(.geist(20, .semibold)).tracking(em: -0.02, size: 20)
                        .foregroundStyle(Tok.text)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Text(m.num(j.total)).font(.geist(big, .semibold)).tracking(em: -0.03, size: big)
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.vertical, railShown ? 10 : 14)
                    if j.live {
                        RepSoFarPill(text: "Day \(j.day) of \(j.days)")
                    } else {
                        Text(j.period.rangeLabel).font(.geist(13)).foregroundStyle(Tok.sub)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 20, weight: 2.2)
                    .foregroundStyle(Tok.sub)
            }
            .padding(.top, 20).padding(.horizontal, railShown ? 16 : 20).padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground() }
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
        .accessibilityHint("Opens the month in a jar")
        .accessibilityAddTraits(.isButton)
    }

    /// ".stp": five across (8 apart), the shelf (10pt) under them, the months' short names
    /// (13/500, soft; the latest finished month 600 in the text colour).
    private func shelfRow(_ jars: [MonthJar], scale: Double) -> some View {
        let h: CGFloat = (!wide && !railShown) ? 104 : 82
        let latest: String = MonthJarBuilder.lastFinished(household: L.household, today: L.todayIso)
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .bottom), count: 5)
        return VStack(spacing: 0) {
            LazyVGrid(columns: cols, spacing: 0) {
                ForEach(jars) { j in
                    Button { router.open(.monthJar(j.key)) } label: {
                        MonthJarMini(jar: j, scale: scale, height: h, fresh: j.key == latest)
                            .frame(maxWidth: .infinity, minHeight: max(44, h), alignment: .bottom)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(j.name + ", " + L.money.f(j.total))
                    .accessibilityHint("Opens " + j.title)
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, 4)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.3, paper: 1),
                                              Color.dyn(0xFFFFFF, 0xDDE6DB, night: 0.07, paper: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 10)
                .shadow(color: Color.dyn(0x78E6BE, 0x163C32, night: 0.35, paper: 0.4), radius: 11, y: 12)
                .accessibilityHidden(true)
            LazyVGrid(columns: cols, spacing: 0) {
                ForEach(jars) { j in
                    let isLatest: Bool = j.key == latest
                    Text(j.short).font(.geist(13, isLatest ? .semibold : .medium))
                        .foregroundStyle(isLatest ? Tok.text : MonthJarCardInk.soft)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
            .accessibilityHidden(true)
        }
    }
}

/// ".sofar": "Day 12 of 31" (30pt pill, 13/600, ink on #FFE9A8 → #F6B071 in both looks).
private struct RepSoFarPill: View {
    var text: String
    var body: some View {
        Text(text).font(.geist(13, .semibold)).foregroundStyle(Color(hex: 0x08110D))
            .lineLimit(1)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE9A8), Color(hex: 0xF6B071)],
                                                      startPoint: .leading, endPoint: .trailing)))
    }
}

// MARK: - Private parts

/// The Reports boards' colours that have no token (Night value, Paper value).
private enum RepTok {
    /// Amounts in rows (--k8).
    static let amount = Color.dyn(0xCFEFE2, 0x2C3A33)
    /// The rows' bottom border (--k9).
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.084)
    /// The state cards' text (--k15).
    static let soft = Color.dyn(0xBAC3BE, 0x46504A)
    // A day's bar (--k15 on the wide board): linear-gradient(180deg, …).
    static let barTop = Color.dyn(0x8FE3F0, 0x5FB9C8, night: 0.7, paper: 1)
    static let barBottom = Color.dyn(0xD8F59A, 0xA9D86A, night: 0.35, paper: 1)
    // The biggest day (--k14).
    static let litTop = Color.dyn(0xF6FFFA, 0x1F7A5C)
    static let litBottom = Color.dyn(0xC8F3E1, 0x16201B)

    static var bar: LinearGradient { LinearGradient(colors: [barTop, barBottom], startPoint: .top, endPoint: .bottom) }
    static var lit: LinearGradient { LinearGradient(colors: [litTop, litBottom], startPoint: .top, endPoint: .bottom) }
}

/// One bar (a day or a month): from the bottom, 9pt corners, the label 11pt 6 below.
private struct RepBar: View {
    var label: String
    var value: Double
    var ratio: Double
    var hi: Bool
    var money: Money

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 9, style: .circular)
                        .fill(hi ? RepTok.lit : RepTok.bar)
                        .frame(height: g.size.height * CGFloat(min(1, max(0, ratio))))
                }
            }
            Text(label).font(.geist(11)).foregroundStyle(Tok.sub).lineLimit(1).fixedSize()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(money.f(value))")
    }
}

/// The 6pt bar and its amount: the bar is `ratio` × 72% of the row, shortened if the amount
/// wouldn't fit after it; the amount follows 10pt on.
private struct RepBarRow: Layout {
    var ratio: Double
    var gap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w: CGFloat = proposal.width ?? 300
        let t: CGSize = subviews.count > 1 ? subviews[1].sizeThatFits(.unspecified) : .zero
        return CGSize(width: w, height: max(t.height, 6))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else { return }
        let t: CGSize = subviews[1].sizeThatFits(.unspecified)
        let want: CGFloat = bounds.width * 0.72 * CGFloat(min(1, max(0, ratio)))
        let barW: CGFloat = max(0, min(want, bounds.width - t.width - gap))
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: barW, height: 6))
        subviews[1].place(at: CGPoint(x: bounds.minX + barW + gap, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(t))
    }
}

/// The boards' expand / collapse icon (24-unit paths, stroke 2.2 at 16pt):
/// Full view "M14 4h6v6M10 20H4v-6M20 4l-7 7M4 20l7-7", Half view "M4 14h6v6M20 10h-6V4M14 10l7-7M3 21l7-7".
private struct RepExpandIcon: Shape {
    var collapse: Bool

    func path(in r: CGRect) -> Path {
        let s: CGFloat = min(r.width, r.height) / 24
        let segs: [[CGPoint]]
        if collapse {
            segs = [[CGPoint(x: 4, y: 14), CGPoint(x: 10, y: 14), CGPoint(x: 10, y: 20)],
                    [CGPoint(x: 20, y: 10), CGPoint(x: 14, y: 10), CGPoint(x: 14, y: 4)],
                    [CGPoint(x: 14, y: 10), CGPoint(x: 21, y: 3)],
                    [CGPoint(x: 3, y: 21), CGPoint(x: 10, y: 14)]]
        } else {
            segs = [[CGPoint(x: 14, y: 4), CGPoint(x: 20, y: 4), CGPoint(x: 20, y: 10)],
                    [CGPoint(x: 10, y: 20), CGPoint(x: 4, y: 20), CGPoint(x: 4, y: 14)],
                    [CGPoint(x: 20, y: 4), CGPoint(x: 13, y: 11)],
                    [CGPoint(x: 4, y: 20), CGPoint(x: 11, y: 13)]]
        }
        var path = Path()
        for seg in segs {
            guard let first = seg.first else { continue }
            path.move(to: CGPoint(x: r.minX + first.x * s, y: r.minY + first.y * s))
            for pt in seg.dropFirst() {
                path.addLine(to: CGPoint(x: r.minX + pt.x * s, y: r.minY + pt.y * s))
            }
        }
        return path
    }
}

private struct RepWho: Identifiable {
    let who: Who
    let value: Double
    var id: String { who.rawValue }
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

/// Last month against the four before it, in percent (nil until there are a few months in).
private func repTrendPct(_ months: [RepMonth]) -> Int? {
    guard months.count == 6 else { return nil }
    let last = months[4].value
    let before: [Double] = months[0..<4].map(\.value).filter { $0 > 0 }
    guard last > 0, !before.isEmpty else { return nil }
    let avg: Double = before.reduce(0, +) / Double(before.count)
    return Int(((last - avg) / avg * 100).rounded())
}

private func repTrendText(_ months: [RepMonth]) -> String {
    guard let pct = repTrendPct(months) else { return "A trend shows once there are a few months of spending in." }
    if pct == 0 { return "Last month was about the same as the months before it." }
    return pct < 0 ? "Down \(-pct)%: last month was lower than the months before it."
                   : "Up \(pct)%: last month was higher than the months before it."
}

/// "Top places: Carrefour, Talabat, ENOC. Six-month trend is down 4%." (either half alone
/// when the other has nothing yet; nil when neither has).
private func repSummary(_ L: Ledger) -> String? {
    var parts: [String] = []
    let places: [String] = repTopPlaces(L).map(\.name)
    if !places.isEmpty { parts.append("Top places: " + places.joined(separator: ", ") + ".") }
    if let pct = repTrendPct(repSixMonths(L)) {
        if pct == 0 {
            parts.append("Six-month trend is flat.")
        } else {
            parts.append("Six-month trend is \(pct < 0 ? "down" : "up") \(abs(pct))%.")
        }
    }
    return parts.isEmpty ? nil : parts.joined(separator: " ")
}

/// "AED 1,180 less than November so far." (this budget month against the same point of the
/// last one; nil before there's a month to compare with).
private func repCompare(_ L: Ledger, spent: Double) -> String? {
    guard !L.prevExpenses.isEmpty else { return nil }
    let prev = L.period.previous
    let idx = L.dayIndex
    let soFar: Double = L.prevExpenses.filter { prev.dayIndex($0.date) <= idx }.reduce(0) { $0 + $1.amt }
    let diff = soFar - spent
    let name = DateKit.monthName(prev.key)
    if abs(diff) < 1 { return "About the same as \(name) so far." }
    return "\(L.money.f(abs(diff))) \(diff > 0 ? "less" : "more") than \(name) so far."
}
