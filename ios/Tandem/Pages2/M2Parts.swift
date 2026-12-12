import SwiftUI
import UniformTypeIdentifiers
#if canImport(AppKit)
import AppKit
#endif

// Pieces shared by the Pages2 pages and panels (Accounts, Savings, Goals, Net worth, Reports,
// Plan ahead, Us two and their panels). Everything is prefixed M2 so it can't clash with the
// other Mac files. The look itself comes from Twofold/UI/Glass.swift.

// MARK: Numbers and words

/// A typed amount ("1,250.50", "−300"), or nil when empty or not a number.
func m2Parse(_ s: String) -> Double? {
    let t: String = s.replacingOccurrences(of: ",", with: "")
        .replacingOccurrences(of: "−", with: "-")
        .trimmingCharacters(in: .whitespaces)
    guard !t.isEmpty, let v = Double(t), v.isFinite else { return nil }
    return v
}

/// The whole number typed (digits only), 0 when none.
func m2Digits(_ s: String) -> Int {
    let only: String = s.filter { $0.isASCII && $0.isNumber }
    return Int(only.prefix(9)) ?? 0
}

/// 1250 → "1250", 12.5 → "12.50": an amount put back into a field.
func m2Plain(_ x: Double) -> String {
    guard x.isFinite, abs(x) < 1e12 else { return "0" }
    return x == x.rounded() ? String(Int(x)) : String(format: "%.2f", x)
}

/// A rate with up to two decimals: "3.5", "12", "6.25".
func m2Pct(_ x: Double) -> String {
    var s = String(format: "%.2f", x)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s
}

/// JS `Math.round(n * 100) / 100`.
func m2Cents(_ n: Double) -> Double { (n * 100 + 0.5).rounded(.down) / 100 }

/// "48 months", "4 years", "4 years 6 months".
func m2Term(_ m: Int) -> String {
    let y = m / 12, r = m % 12
    if y == 0 { return "\(m) month" + (m == 1 ? "" : "s") }
    let years: String = "\(y) year" + (y == 1 ? "" : "s")
    return r == 0 ? years : years + " \(r) month" + (r == 1 ? "" : "s")
}

/// "1st", "2nd", "3rd", "11th", "22nd".
func m2Ordinal(_ n: Int) -> String {
    let t = n % 100
    if t >= 11 && t <= 13 { return "\(n)th" }
    switch n % 10 {
    case 1: return "\(n)st"
    case 2: return "\(n)nd"
    case 3: return "\(n)rd"
    default: return "\(n)th"
    }
}

/// "3.5% flat ≈ 6.6% reducing" · "7.9% reducing" · "5% reducing, now 5.5%".
func m2RateText(_ d: Debt, _ st: LoanState, _ todayIso: String) -> String {
    if st.rateType == "flat" {
        return "\(m2Pct(st.rate))% flat ≈ \(String(format: "%.1f", st.effectiveRate))% reducing"
    }
    let now: Double = Loans.rateAt(d, String(todayIso.prefix(7)))
    return "\(m2Pct(st.rate))% reducing" + (now != st.rate ? ", now \(m2Pct(now))%" : "")
}

/// A card plan's rate: "0% · interest-free" or the loan wording.
func m2PlanRate(_ d: Debt, _ st: LoanState, _ todayIso: String) -> String {
    st.rate > 0 ? m2RateText(d, st, todayIso) : "0% · interest-free"
}

/// "Lender · Car loan".
func m2LoanMeta(_ d: Debt) -> String {
    [d.lender ?? "", d.kindLabel].filter { !$0.isEmpty }.joined(separator: " · ")
}

/// "4 of 12 · AED 400/month · ends Jul 2027", "Closed early" or "All 12 billed".
func m2PlanMeta(_ ps: PlanState, _ money: Money) -> String {
    if ps.closed { return "Closed early" }
    if ps.done { return "All \(ps.term) billed" }
    let ends: String = ps.endsYm.map { DateKit.monthLabel($0, short: true) } ?? "—"
    return "\(ps.billed) of \(ps.term) · \(money.f(ps.st.installment))/month · ends \(ends)"
}

/// The next installment: "Overdue · Wed 26 Nov", "Due today", "Due in 4 days · Wed 26 Nov".
func m2DueText(_ next: String?, _ L: Ledger) -> (text: String, bad: Bool) {
    guard let next else { return ("Paid off", false) }
    let n = L.daysUntil(next)
    let d = DateKit.dayLabel(next)
    if n < 0 { return ("Overdue · " + d, true) }
    if n == 0 { return ("Due today", true) }
    if n == 1 { return ("Due tomorrow · " + d, false) }
    return ("Due in \(n) days · " + d, false)
}

/// The category a plan's installments go in: its own, else Shopping (or the first one left).
func m2PlanCategory(_ p: Debt, _ L: Ledger) -> String {
    let c: String = (p.cat ?? "").isEmpty ? "shopping" : (p.cat ?? "shopping")
    return L.catOr(c)
}

/// The first installment's date, given the date of installment n + 1 (n already paid).
func m2BackDate(_ due: String, _ n: Int) -> String {
    let ym = DateKit.addMonths(String(due.prefix(7)), -n)
    let day = min(Int(due.suffix(2)) ?? 1, DateKit.daysIn(ym))
    return ym + "-" + DateKit.pad(day)
}

/// What an account gains (+) or loses (−) from one entry: the ledger's balance rules.
func m2Flow(_ t: Tx, _ id: String) -> Double {
    switch t.type {
    case .expense: return t.acct == id ? -t.amt : 0
    case .income: return t.acct == id ? t.amt : 0
    case .transfer:
        var v = 0.0
        if t.acct == id { v -= t.amt }
        if t.to == id { v += t.amt }
        return v
    }
}

/// The debt payoff with a different extra each month (Ledger.debtPlan's maths).
func m2SimDebt(_ debts: [DebtLine], extra: Double, strategy: String) -> (months: Int, interest: Double) {
    var ds: [(id: String, b: Double, apr: Double, min: Double)] = debts.map { (id: $0.id, b: $0.balance, apr: $0.apr, min: $0.min) }
    let order: [String] = ds.sorted { strategy == "snowball" ? $0.b < $1.b : $0.apr > $1.apr }.map { $0.id }
    var months = 0
    var interest = 0.0
    while ds.contains(where: { $0.b > 0.01 }) && months < 720 {
        months += 1
        var pool = extra
        for i in ds.indices {
            if ds[i].b > 0.01 {
                let int: Double = ds[i].b * ds[i].apr / 1200
                interest += int
                ds[i].b += int
                let p: Double = min(ds[i].b, ds[i].min)
                ds[i].b -= p
                pool += ds[i].min - p
            } else {
                pool += ds[i].min
            }
        }
        for id in order {
            guard pool > 0 else { break }
            if let i = ds.firstIndex(where: { $0.id == id }), ds[i].b > 0.01 {
                let p: Double = min(ds[i].b, pool)
                ds[i].b -= p
                pool -= p
            }
        }
    }
    return (months, interest)
}

// MARK: Files and clipboard (Mac)

/// Asks where to save, then writes the text there.
@MainActor
func m2SaveFile(name: String, text: String, type: UTType) {
    #if canImport(AppKit)
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name
    panel.allowedContentTypes = [type]
    panel.canCreateDirectories = true
    guard panel.runModal() == .OK, let url = panel.url else { return }
    try? text.write(to: url, atomically: true, encoding: .utf8)
    #endif
}

@MainActor
func m2Copy(_ text: String) {
    #if canImport(AppKit)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
    #endif
}

// MARK: Layouts

/// Cards in 1–3 columns, each card going into the shortest column (the desktop grid).
struct M2Masonry: Layout {
    var minColumn: CGFloat = 300
    var maxColumns: Int = 3
    var spacing: CGFloat = 20

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width: CGFloat = proposal.width ?? minColumn
        let r = arrange(width: width, subviews: subviews)
        return CGSize(width: width, height: r.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(width: bounds.width, subviews: subviews)
        for (s, f) in zip(subviews, r.frames) {
            s.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let w: CGFloat = width.isFinite ? max(width, 1) : minColumn
        let fit = Int((w + spacing) / (minColumn + spacing))
        let n: Int = max(1, min(maxColumns, fit))
        let colW: CGFloat = max(1, (w - spacing * CGFloat(n - 1)) / CGFloat(n))
        var tops: [CGFloat] = Array(repeating: 0, count: n)
        var frames: [CGRect] = []
        for s in subviews {
            let h: CGFloat = s.sizeThatFits(ProposedViewSize(width: colW, height: nil)).height
            var col = 0
            for i in 0..<n where tops[i] < tops[col] - 0.5 { col = i }
            frames.append(CGRect(x: CGFloat(col) * (colW + spacing), y: tops[col], width: colW, height: h))
            tops[col] += h + spacing
        }
        let tallest: CGFloat = tops.max() ?? 0
        return (frames, max(0, tallest - spacing))
    }
}

/// List and detail: the first view in a fixed-width column on the left, the others stacked
/// on the right; everything stacked when the window is narrow.
struct M2Split: Layout {
    var lead: CGFloat = 340
    var minTrail: CGFloat = 380
    var spacing: CGFloat = 20

    private func wide(_ w: CGFloat) -> Bool { w >= lead + spacing + minTrail }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width: CGFloat = proposal.width ?? (lead + spacing + minTrail)
        let r = arrange(width: width, subviews: subviews)
        return CGSize(width: width, height: r.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(width: bounds.width, subviews: subviews)
        for (s, f) in zip(subviews, r.frames) {
            s.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        let w: CGFloat = width.isFinite ? max(width, 1) : lead + spacing + minTrail
        var frames: [CGRect] = []
        if wide(w) {
            let trailW: CGFloat = w - lead - spacing
            var leadH: CGFloat = 0
            var y: CGFloat = 0
            for (i, s) in subviews.enumerated() {
                if i == 0 {
                    leadH = s.sizeThatFits(ProposedViewSize(width: lead, height: nil)).height
                    frames.append(CGRect(x: 0, y: 0, width: lead, height: leadH))
                } else {
                    let h: CGFloat = s.sizeThatFits(ProposedViewSize(width: trailW, height: nil)).height
                    frames.append(CGRect(x: lead + spacing, y: y, width: trailW, height: h))
                    y += h + spacing
                }
            }
            return (frames, max(leadH, y - spacing))
        }
        var y: CGFloat = 0
        for s in subviews {
            let h: CGFloat = s.sizeThatFits(ProposedViewSize(width: w, height: nil)).height
            frames.append(CGRect(x: 0, y: y, width: w, height: h))
            y += h + spacing
        }
        return (frames, max(0, y - spacing))
    }
}

// MARK: Small views

/// A label and its value, as in the loan summary ("Outstanding … AED 12,000").
struct M2KV: View {
    var k: String
    var v: String
    var sub: String? = nil
    var first = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(k).font(.geist(14)).foregroundStyle(Tok.sub)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(v).font(.geist(15, .medium)).foregroundStyle(Tok.text)
                if let sub, !sub.isEmpty {
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
                }
            }
            .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 9)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .accessibilityElement(children: .combine)
    }
}

/// A small stat tile: label over a figure.
struct M2Stat: View {
    var label: String
    var value: String
    var color: Color = Tok.text

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.geist(18, .semibold)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Tok.field))
        .accessibilityElement(children: .combine)
    }
}

/// A labelled glass text field.
struct M2Field: View {
    var label: String
    var placeholder: String = ""
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(label)
            GlassField(placeholder: placeholder, text: $text)
        }
    }
}

/// A note under a field or a card (soft, wraps).
struct M2Note: View {
    var text: String
    var color: Color = Tok.sub
    init(_ text: String, color: Color = Tok.sub) { self.text = text; self.color = color }
    var body: some View {
        Text(text).font(.geist(13)).foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// − value + with round glass buttons.
struct M2Stepper: View {
    var value: String
    var less: String
    var more: String
    var onMinus: () -> Void
    var onPlus: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RoundButton(icon: "minus", label: less, size: 44, action: onMinus)
            Text(value).font(.geist(19, .semibold)).monospacedDigit().lineLimit(1)
                .frame(minWidth: 70)
                .contentTransition(.numericText())
            RoundButton(icon: "plus", label: more, size: 44, action: onPlus)
        }
    }
}

/// A small coloured square for legends.
struct M2Swatch: View {
    var color: Color
    var body: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(color).frame(width: 12, height: 12)
            .accessibilityHidden(true)
    }
}

/// Shares as one bar (who paid, what you own).
struct M2SplitBar: View {
    var segments: [(value: Double, color: Color)]
    var height: CGFloat = 14

    var body: some View {
        let total: Double = segments.reduce(0) { $0 + max(0, $1.value) }
        GeometryReader { g in
            HStack(spacing: 2) {
                if total <= 0 {
                    Capsule().fill(Tok.line)
                } else {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, s in
                        if s.value > 0 {
                            Capsule().fill(s.color)
                                .frame(width: max(4, (g.size.width - CGFloat(segments.count) * 2) * CGFloat(s.value / total)))
                        }
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: Charts

/// One bar in `M2Bars`; `second` draws a softer bar beside it (money in vs out).
struct M2BarItem: Identifiable {
    let id: Int
    let label: String
    let value: Double
    var second: Double? = nil
    var lit = false
    var hot = false
    var tip: String = ""
}

/// Rounded bars from the bottom, labels underneath.
struct M2Bars: View {
    var items: [M2BarItem]
    var height: CGFloat = 150

    var body: some View {
        let mx: Double = max(1, items.map { max($0.value, $0.second ?? 0) }.max() ?? 1)
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(items) { it in column(it, mx) }
        }
        .frame(height: height)
    }

    private func column(_ it: M2BarItem, _ mx: Double) -> some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                HStack(alignment: .bottom, spacing: 3) {
                    bar(it.value / mx, g.size.height, style: it.hot ? AnyShapeStyle(Tok.hotGradient)
                        : it.lit ? AnyShapeStyle(Tok.accentGradient) : AnyShapeStyle(Tok.accentA.opacity(0.35)))
                    if let s = it.second {
                        bar(s / mx, g.size.height, style: AnyShapeStyle(Tok.sub2.opacity(0.45)))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            Text(it.label).font(.geist(11, .medium)).foregroundStyle(Tok.sub).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .help(it.tip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(it.tip.isEmpty ? it.label : it.tip)
    }

    private func bar(_ ratio: Double, _ h: CGFloat, style: AnyShapeStyle) -> some View {
        let r: CGFloat = CGFloat(max(0, min(1, ratio.isFinite ? ratio : 0)))
        return RoundedRectangle(cornerRadius: 7, style: .continuous).fill(style)
            .frame(height: max(4, (h - 2) * r))
            .frame(maxWidth: .infinity)
    }
}

/// A line through the values, scaled between lo and hi.
private struct M2LineShape: Shape {
    var values: [Double]
    var lo: Double
    var hi: Double
    var closed = false

    func path(in r: CGRect) -> Path {
        var p = Path()
        guard !values.isEmpty else { return p }
        let span: Double = max(hi - lo, 1)
        let step: CGFloat = values.count > 1 ? r.width / CGFloat(values.count - 1) : 0
        for (i, v) in values.enumerated() {
            let y: CGFloat = r.maxY - r.height * CGFloat((v - lo) / span)
            let pt = CGPoint(x: r.minX + CGFloat(i) * step, y: y)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        if closed {
            p.addLine(to: CGPoint(x: r.minX + CGFloat(values.count - 1) * step, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
        return p
    }
}

/// A balance line with a soft fill, an optional dashed cushion and the low point marked.
struct M2LineChart: View {
    var values: [Double]
    var cushion: Double? = nil
    var height: CGFloat = 160
    var label: String = ""

    var body: some View {
        let vMin: Double = values.min() ?? 0
        let vMax: Double = values.max() ?? 0
        let rawLo: Double = min(vMin, cushion ?? vMin)
        let rawHi: Double = max(vMax, cushion ?? vMax)
        let pad: Double = max((rawHi - rawLo) * 0.08, 1)
        let lo: Double = rawLo - pad
        let hi: Double = rawHi + pad
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                M2LineShape(values: values, lo: lo, hi: hi, closed: true)
                    .fill(LinearGradient(colors: [Tok.accentA.opacity(0.26), Tok.accentA.opacity(0)], startPoint: .top, endPoint: .bottom))
                if let c = cushion {
                    cushionLine(c, lo: lo, hi: hi, size: g.size)
                }
                M2LineShape(values: values, lo: lo, hi: hi)
                    .stroke(Tok.accentGradient, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                lowDot(lo: lo, hi: hi, size: g.size)
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func y(_ v: Double, lo: Double, hi: Double, h: CGFloat) -> CGFloat {
        h - h * CGFloat((v - lo) / max(hi - lo, 1))
    }

    private func cushionLine(_ c: Double, lo: Double, hi: Double, size: CGSize) -> some View {
        let yy: CGFloat = y(c, lo: lo, hi: hi, h: size.height)
        return Path { p in
            p.move(to: CGPoint(x: 0, y: yy))
            p.addLine(to: CGPoint(x: size.width, y: yy))
        }
        .stroke(Tok.hot.opacity(0.8), style: StrokeStyle(lineWidth: 1.2, dash: [5, 5]))
    }

    @ViewBuilder
    private func lowDot(lo: Double, hi: Double, size: CGSize) -> some View {
        if let minV = values.min(), let i = values.firstIndex(of: minV), values.count > 1 {
            let x: CGFloat = size.width * CGFloat(i) / CGFloat(values.count - 1)
            let below: Bool = cushion.map { minV < $0 } ?? false
            Circle().fill(below ? Tok.hot : Tok.accentB)
                .frame(width: 9, height: 9)
                .shadow(color: (below ? Tok.hot : Tok.glow).opacity(0.6), radius: 6)
                .position(x: x, y: y(minV, lo: lo, hi: hi, h: size.height))
        }
    }
}

// MARK: Entries

/// An entry row: click to edit it in the side panel, right-click to edit or delete.
@MainActor
struct M2EntryRow: View {
    var tx: Tx
    var L: Ledger
    var first = false
    /// The panel to come back to after editing (a loan's detail).
    var back: MacPanel? = nil
    /// For an account's ledger: the signed amount for that account and its balance after.
    var flow: Double? = nil
    var after: Double? = nil
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        Button { router.open(.tx(tx, preset: nil), back: back) } label: {
            ListRow(title: tx.name.isEmpty ? L.categoryName(tx.cat) : tx.name, sub: subText, first: first, leading: {
                IconTile(icon: Catalog.emoji(tx.cat), size: 36, tint: Tok.pastel(tx.cat))
            }, trailing: {
                VStack(alignment: .trailing, spacing: 2) {
                    AmountText(text: amountText, color: amountColor)
                    if let after {
                        Text(L.money.f(after)).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1).fixedSize()
                    }
                }
            })
        }
        .buttonStyle(.press)
        .contextMenu {
            Button("Edit") { router.open(.tx(tx, preset: nil), back: back) }
            Button("Delete", role: .destructive) { router.delete(tx, store) }
        }
        .accessibilityHint("Opens the entry to edit it")
    }

    private var subText: String {
        let what: String = tx.type == .transfer
            ? L.accountName(tx.acct) + " → " + L.accountName(tx.to)
            : L.categoryName(tx.cat)
        var parts: [String] = [what, DateKit.dayLabel(tx.date), L.name(tx.who)]
        if store.pendingTx.contains(tx.id) { parts.append("waiting to sync") }
        return parts.joined(separator: " · ")
    }

    private var amountText: String {
        if let flow { return (flow > 0 ? "+" : "") + L.money.f(flow) }
        return (tx.type == .income ? "+" : "") + L.money.f(tx.amt)
    }

    private var amountColor: Color {
        if let flow { return flow > 0 ? Tok.cap : Tok.text }
        return tx.type == .income ? Tok.cap : Tok.text
    }
}
