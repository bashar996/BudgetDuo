import SwiftUI
import UniformTypeIdentifiers

// Reports: the last 7 days, who spent, where it went (with the change on last month), top
// places, six months in and out, the month's numbers, and the report to download (a
// print-ready page or CSV). Half and half, with a Full view.
// Electron: desktop/src/tabs/reports.tsx. Boards: Duo5HomeReports, Duo5WideReports.

/// Everything Reports shows and the downloads hold (the Mac's `rep`).
private struct M2Report {
    struct Month { let ym: String; let income: Double; let spent: Double; let kids: Double }
    struct Cat { let id: String; let name: String; let spent: Double; let share: Int; let prev: Double; let delta: Int? }
    struct Place { let name: String; let amt: Double; let count: Int }

    let six: [Month]
    let stats: [(String, String)]
    let cats: [Cat]
    let places: [Place]
    let income: Double
    let spent: Double

    init(_ L: Ledger) {
        var months: [Month] = []
        for k in -5...0 {
            let ym = Period.shift(L.ym, k)
            let p = Period(key: ym, start: L.cycleStart)
            let t = L.tx.filter { p.contains($0.date) }
            let inc: Double = t.filter { $0.type == .income }.reduce(0) { $0 + $1.amt }
            let exp: Double = t.filter { $0.type == .expense }.reduce(0) { $0 + $1.amt }
            let kids: Double = t.filter { $0.cat == "kids" }.reduce(0) { $0 + $1.amt }
            months.append(Month(ym: ym, income: inc, spent: exp, kids: kids))
        }
        six = months

        let everyday: [Tx] = L.monthExpenses.filter(Ledger.isEveryday)
        let big: Double? = everyday.map(\.amt).max()
        let spendDays: Int = Set(everyday.map(\.date)).count
        let monthIncome: Double = L.monthTx.filter { $0.type == .income }.reduce(0) { $0 + $1.amt }
        let incM: Double = monthIncome > 0 ? monthIncome : L.income
        income = incM
        let total: Double = L.totalSpent
        spent = total

        var byPlace: [String: (amt: Double, count: Int)] = [:]
        for t in everyday {
            let cur = byPlace[t.name] ?? (amt: 0, count: 0)
            byPlace[t.name] = (amt: cur.amt + t.amt, count: cur.count + 1)
        }
        places = byPlace.map { Place(name: $0.key, amt: $0.value.amt, count: $0.value.count) }.sorted { $0.amt > $1.amt }

        var prev: [String: Double] = [:]
        for t in L.prevExpenses { prev[t.cat, default: 0] += t.amt }
        let rows = L.rows.filter { $0.spent > 0 }.sorted { $0.spent > $1.spent }
        cats = rows.map { (r: BudgetRow) -> Cat in
            let p: Double = prev[r.id] ?? 0
            let d: Int? = p > 0 ? Int(((r.spent - p) / p * 100).rounded()) : nil
            let share = Int((r.spent / max(total, 1) * 100).rounded())
            return Cat(id: r.id, name: r.name, spent: r.spent, share: share, prev: p, delta: d)
        }

        let rate: String = incM > 0 ? "\(Int(((incM - total) / incM * 100).rounded()))%" : "—"
        let kidsAvg: Double = months.reduce(0) { $0 + $1.kids } / 6
        stats = [
            ("Savings rate", rate),
            ("Daily average", L.money.f((total / Double(max(1, L.dayIndex))).rounded())),
            ("Largest purchase", big.map { L.money.f($0) } ?? "—"),
            ("No-spend days", "\(max(0, L.dayIndex - spendDays))"),
            ("Kids & family", L.money.f(kidsAvg.rounded())),
        ]
    }

    static func quote(_ rows: [[String]]) -> String {
        rows.map { $0.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",") }
            .joined(separator: "\n")
    }

    func csv(_ L: Ledger) -> String {
        let c = L.money.currency
        let i: (Double) -> String = { String(Int($0.rounded())) }
        var rows: [[String]] = [
            ["Twofold report", L.periodLabel], ["Household", L.household.nameA + " & " + L.household.nameB], [],
            ["Spent (\(c))", i(spent)], ["Income (\(c))", i(income)],
        ]
        rows += stats.map { [$0.0, $0.1] }
        rows += [[], ["Category", "Spent (\(c))", "Share", "Last month (\(c))"]]
        rows += cats.map { [$0.name, i($0.spent), "\($0.share)%", i($0.prev)] }
        rows += [[], ["Who", "Spent (\(c))"]]
        rows += [Who.a, .b, .joint].map { [L.name($0), i(L.spent(by: $0))] }
        rows += [[], ["Place", "Visits", "Spent (\(c))"]]
        rows += places.prefix(10).map { [$0.name, String($0.count), i($0.amt)] }
        rows += [[], ["Month", "Income", "Spending", "Net"]]
        rows += six.map { [DateKit.monthLabel($0.ym), i($0.income), i($0.spent), i($0.income - $0.spent)] }
        return M2Report.quote(rows)
    }

    /// A styled, print-ready page (open it in a browser and print or save as PDF).
    func html(_ L: Ledger) -> String {
        func e(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        }
        let c = e(L.money.currency)
        func n(_ v: Double) -> String { c + " " + e(L.money.num(v)) }
        func table(_ head: [String], _ rows: [[String]]) -> String {
            var s = "<table><tr>"
            for (k, h) in head.enumerated() {
                let cls: String = k > 0 ? " class=\"n\"" : ""
                s += "<th" + cls + ">" + h + "</th>"
            }
            s += "</tr>"
            for r in rows {
                s += "<tr>"
                for (k, cell) in r.enumerated() {
                    let cls: String = k > 0 ? " class=\"n\"" : ""
                    s += "<td" + cls + ">" + cell + "</td>"
                }
                s += "</tr>"
            }
            return s + "</table>"
        }
        let names = e(L.household.nameA + " & " + L.household.nameB)
        let month = e(L.periodLabel)
        let maxCat: Double = cats.first?.spent ?? 1
        let css = "body{margin:0;background:#f4f1e8;color:#16201b;font:15px/1.4 system-ui,sans-serif}.w{max-width:760px;margin:0 auto;padding:48px 32px}.k{font-size:13px;color:#56605b}h1{font-weight:500;font-size:64px;letter-spacing:-.04em;margin:8px 0 6px}h1 small{font-size:22px;color:#56605b}h2{font-weight:500;font-size:22px;margin:36px 0 6px}.s{display:flex;flex-wrap:wrap;gap:14px 34px;margin-top:24px}.s b{display:block;font-weight:500;font-size:18px}table{width:100%;border-collapse:collapse}td,th{padding:10px 0;border-bottom:1px solid rgba(22,32,27,.12);text-align:left;font-weight:400}th{font-size:13px;color:#56605b}.n{text-align:right;white-space:nowrap;padding-left:18px}.t{height:5px;border-radius:3px;background:rgba(22,32,27,.1);margin-top:7px}.f{height:100%;border-radius:3px;background:#1f8fa3}@media print{.w{padding:0}}"
        var body = "<div class=\"k\">Twofold · \(names) · \(month)</div>"
        body += "<h1><small>\(c)</small> \(e(L.money.num(spent)))</h1><div class=\"k\">spent this month, with \(n(income)) coming in</div>"
        body += "<div class=\"s\">" + stats.map { "<div><span class=\"k\">\(e($0.0))</span><b>\(e($0.1))</b></div>" }.joined() + "</div>"
        body += "<h2>Where it went</h2>" + table(["Category", "Share", "Spent", "Last month"], cats.map { (x: Cat) -> [String] in
            let w = String(format: "%.1f", x.spent / max(maxCat, 1) * 100)
            return [e(x.name) + "<div class=\"t\"><div class=\"f\" style=\"width:\(w)%\"></div></div>", "\(x.share)%", n(x.spent), n(x.prev)]
        })
        body += "<h2>Who spent</h2>" + table(["Who", "Spent"], [Who.a, .b, .joint].map { [e(L.name($0)), n(L.spent(by: $0))] })
        body += "<h2>Most-visited places</h2>" + table(["Place", "Visits", "Spent"], places.prefix(10).map { [e($0.name), String($0.count), n($0.amt)] })
        body += "<h2>Last six months</h2>" + table(["Month", "Income", "Spending", "Net"], six.map {
            [e(DateKit.monthLabel($0.ym)), n($0.income), n($0.spent), n($0.income - $0.spent)]
        })
        body += "<p class=\"k\" style=\"margin-top:36px\">Generated \(e(DateKit.dateLabel(L.todayIso))).</p>"
        return "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>Twofold report · \(month)</title><style>\(css)</style></head><body><div class=\"w\">\(body)</div></body></html>"
    }
}

@MainActor
struct MacReportsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var full = false

    var body: some View {
        MacPageFrame(title: "Reports", cap: "Trends and breakdowns", trailing: {
            if let L = store.ledger() {
                HStack(spacing: 8) {
                    MacSubChip(.monthJar)
                    GlowButton("Download report", icon: "arrow.down.doc", kind: .glass, compact: true) {
                        m2SaveFile(name: "twofold-report-\(L.ym).html", text: M2Report(L).html(L), type: .html)
                    }
                    .accessibilityHint("Saves a page you can print or save as PDF")
                    GlowButton("CSV", icon: "tablecells", kind: .glass, compact: true) {
                        m2SaveFile(name: L.reportFileName, text: M2Report(L).csv(L), type: .commaSeparatedText)
                    }
                    .accessibilityLabel("Export CSV")
                }
            }
        }, content: {
            if let L = store.ledger() {
                page(L)
            }
        })
    }

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        let R = M2Report(L)
        HStack(spacing: 8) {
            Chip("Half and half", on: !full, compact: true) { withAnimation(Motion.quick) { full = false } }
            Chip("Full view", on: full, compact: true) { withAnimation(Motion.quick) { full = true } }
            Spacer(minLength: 8)
            Text(L.periodLabel).font(.geist(13)).foregroundStyle(Tok.sub)
        }
        if L.tx.isEmpty {
            EmptyState(icon: "chart.bar", title: "No entries yet",
                       text: "Reports fill in as you log spending and income. Start with what you spent today.",
                       action: (label: "Log spending", run: { router.add(nil) }))
                .glassCard()
                .rise(0)
        }
        statsRow(R).rise(0)
        if full {
            M2Masonry(minColumn: 420, maxColumns: 2) {
                weekCard(L).rise(1)
                whoCard(L).rise(2)
            }
            whereCard(R, L, columns: 2).rise(3)
            M2Masonry(minColumn: 420, maxColumns: 2) {
                sixCard(R, L).rise(4)
                placesCard(R, L).rise(5)
            }
        } else {
            M2Masonry(minColumn: 340, maxColumns: 2) {
                weekCard(L).rise(1)
                whoCard(L).rise(2)
                whereCard(R, L, columns: 1).rise(3)
                placesCard(R, L).rise(4)
                sixCard(R, L).rise(5)
            }
        }
    }

    private func statsRow(_ R: M2Report) -> some View {
        M2Masonry(minColumn: 150, maxColumns: 5, spacing: 10) {
            ForEach(Array(R.stats.enumerated()), id: \.offset) { _, s in
                M2Stat(label: s.0, value: s.1)
            }
        }
    }

    private func weekCard(_ L: Ledger) -> some View {
        let wk = L.lastSevenDays
        let mx: Double = wk.map(\.value).max() ?? 0
        let items: [M2BarItem] = wk.map { (b: DayBar) -> M2BarItem in
            M2BarItem(id: b.id, label: b.label, value: b.value, lit: mx > 0 && b.value == mx, tip: "\(b.label): \(L.money.f(b.value))")
        }
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Everyday spending, last 7 days")
            BigAmount(currency: L.money.currency, value: L.money.num(wk.reduce(0) { $0 + $1.value }), size: 34)
            M2Bars(items: items, height: 150)
            if mx <= 0 { M2Note("No everyday spending in the last 7 days.") }
        }
        .glassCard()
    }

    private func whoCard(_ L: Ledger) -> some View {
        let order: [Who] = [.a, .b, .joint]
        let total: Double = max(L.totalSpent, 1)
        let segments: [(value: Double, color: Color)] = order.map { (value: L.spent(by: $0), color: Tok.person($0)) }
        return VStack(alignment: .leading, spacing: 6) {
            Cap("Who spent")
            Text(L.money.f(L.totalSpent)).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28)
            M2SplitBar(segments: segments).padding(.vertical, 6)
            ForEach(Array(order.enumerated()), id: \.element) { k, w in
                let v = L.spent(by: w)
                VStack(alignment: .leading, spacing: 6) {
                    ListRow(title: L.name(w), sub: "\(Int((v / total * 100).rounded()))% of spending", first: k == 0, leading: {
                        InitialTile(name: L.name(w), size: 32)
                    }, trailing: {
                        AmountText(text: L.money.f(v))
                    })
                }
            }
        }
        .glassCard()
    }

    private func catRow(_ c: M2Report.Cat, _ L: Ledger, maxSpent: Double) -> some View {
        let delta: String = c.delta.map { (d: Int) -> String in
            if d == 0 { return "same" }
            let arrow: String = d > 0 ? "▲ " : "▼ "
            return arrow + "\(abs(d))%"
        } ?? "new"
        let deltaColor: Color = (c.delta ?? 0) > 0 ? Tok.hot : (c.delta ?? 0) < 0 ? Tok.cap : Tok.sub
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Catalog.emoji(c.id)).font(.system(size: 14)).accessibilityHidden(true)
                Text(c.name).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1)
                Text(delta).font(.geist(12, .medium)).foregroundStyle(deltaColor)
                Spacer(minLength: 8)
                Text("\(c.share)%").font(.geist(20)).tracking(em: -0.02, size: 20)
            }
            GlowBar(ratio: c.spent / max(maxSpent, 1), height: 5)
            Text("\(L.money.f(c.spent)) this month").font(.geist(12)).foregroundStyle(Tok.sub)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func whereCard(_ R: M2Report, _ L: Ledger, columns: Int) -> some View {
        let maxSpent: Double = R.cats.first?.spent ?? 1
        return VStack(alignment: .leading, spacing: 6) {
            Cap("Where it went")
            M2Masonry(minColumn: 260, maxColumns: columns, spacing: 24) {
                ForEach(R.cats, id: \.id) { c in catRow(c, L, maxSpent: maxSpent) }
            }
            if R.cats.isEmpty {
                EmptyState(icon: "cart", title: "No spending yet", text: "No spending recorded this month.")
            } else {
                M2Note("▲▼ compares with the full previous month.")
            }
        }
        .glassCard()
    }

    private func placesCard(_ R: M2Report, _ L: Ledger) -> some View {
        let top = Array(R.places.prefix(6))
        return VStack(alignment: .leading, spacing: 4) {
            Cap("Top places")
            ForEach(Array(top.enumerated()), id: \.offset) { k, p in
                ListRow(title: p.name, sub: "\(p.count)×", first: k == 0, leading: {
                    InitialTile(name: p.name, size: 32)
                }, trailing: {
                    AmountText(text: L.money.f(p.amt))
                })
            }
            if top.isEmpty {
                EmptyState(icon: "storefront", title: "No purchases yet", text: "No purchases recorded this month.")
            }
        }
        .glassCard()
    }

    private func sixCard(_ R: M2Report, _ L: Ledger) -> some View {
        let items: [M2BarItem] = R.six.indices.map { (i: Int) -> M2BarItem in
            let m = R.six[i]
            return M2BarItem(id: i, label: DateKit.monthName(m.ym, short: true), value: m.income, second: m.spent, lit: true,
                             tip: "\(DateKit.monthLabel(m.ym, short: true)) · in \(L.money.f(m.income)) · out \(L.money.f(m.spent))")
        }
        let first: Double = R.six.first?.spent ?? 0
        let last: Double = R.six.last?.spent ?? 0
        let trend: String = first > 0 ? "Spending is \(last <= first ? "down" : "up") \(abs(Int(((last - first) / first * 100).rounded())))% on six months ago."
            : "Six months of money in and out."
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Six months")
            M2Bars(items: items, height: 150)
            HStack(spacing: 14) {
                HStack(spacing: 6) { M2Swatch(color: Tok.accentA); Text("Money in") }
                HStack(spacing: 6) { M2Swatch(color: Tok.sub2.opacity(0.45)); Text("Money out") }
            }
            .font(.geist(12)).foregroundStyle(Tok.sub)
            M2Note(trend)
        }
        .glassCard()
    }
}
