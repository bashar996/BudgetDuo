import SwiftUI

/// Debts › Payoff timeline (board MacPayoff). Model: `PayoffTimeline` (the iPhone's numbers).
/// - Top: ⚡ Faster (lime ring), 🏁 Normal end (soft), 💸 Less interest.
/// - The chart: one row per debt, faster end first. Each bar is solid to its faster end, growing
///   thicker each time a finished debt's payment moves in ("+461" pills), with a ✓ at its end
///   and a dashed outline on to its normal end; the faster end (⚡, solid lime) and the normal
///   end (🏁, dashed) as lines; years along the bottom. Click a row (or Tab to it and press
///   Space) to show that debt on the right.
/// - Extra a month: − / slider / + (0 to 2,000 in steps of 250, as on the iPhone; a saved extra
///   above 2,000 widens the range and steps down by 250 from it); "Use this"
///   saves it (`setExtra`), until then it's only tried (`router.payoffDraft`).
/// - Right: the picked debt (what's left, its rate, faster and normal end), where the money
///   moves, and Pay first (Highest % / Smallest, saved at once with `setStrategy`).
/// - Toolbar: 🔄 Buyout test. Small window: the names leave the chart (the emoji stay) and the
///   right column narrows. Reduce Motion: the bars change at once.
@MainActor
struct MacPayoffPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        if let L = store.ledger() {
            let count: Int = L.allDebts.count
            if count == 0 {
                MacScreen(minHeight: 420) {
                    MacPayoffEmpty()
                }
            } else {
                MacScreen(minHeight: max(520, 270 + CGFloat(count) * 50)) {
                    MacSubChip(.buyout)
                } content: {
                    MacPayoffBoard(L: L)
                }
            }
        }
    }
}

/// Nothing owed: no timeline to draw.
private struct MacPayoffEmpty: View {
    var body: some View {
        VStack(spacing: 10) {
            Text("🎉").font(.system(size: 56)).accessibilityHidden(true)
            Text("Nothing owed").font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
            Text("Add a loan or card plan on Debts to see when each one ends.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .mkCard(vertical: 28, horizontal: 28)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private struct MacPayoffBoard: View {
    let L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.macNarrow) private var narrow
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The extra, while it's typed.
    @State private var typed = AmountEntry()

    /// The extra being tried, else the saved one.
    private var draft: Double { router.payoffDraft ?? L.extraPayment }

    private var timeline: PayoffTimeline {
        let extra = draft
        return PayoffTimeline(debts: L.allDebts, normal: L.payoffNormal, faster: L.debtPlan(rollover: true, extra: extra),
                              extra: extra, mergeGap: narrow ? 10 : 8)
    }

    var body: some View {
        let tl: PayoffTimeline = timeline
        let picked: String = pickedId(tl)
        MacColumns([.flex(1, min: 420), .fixed(narrow ? 264 : 316)], spacing: narrow ? 12 : MacScreenMetrics.gap) {
            VStack(spacing: 14) {
                tiles(tl)
                MacPayoffChart(tl: tl, L: L, picked: picked, narrow: narrow) { id in
                    MacMotion.run(reduce, Motion.quick) { router.payoffPick = id }
                }
                .frame(maxHeight: .infinity)
                .macAnimation(Motion.settle, value: draft)
                extraCard(tl)
            }
            VStack(spacing: 14) {
                if let row = tl.rows.first(where: { $0.id == picked }) {
                    debtCard(row)
                    movesCard(row, tl)
                }
                orderCard
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("The debt you picked")
        }
    }

    /// The picked debt, else the first one the faster plan clears.
    private func pickedId(_ tl: PayoffTimeline) -> String {
        if let p = router.payoffPick, tl.rows.contains(where: { $0.id == p }) { return p }
        return tl.rows.first?.id ?? ""
    }

    // MARK: Top

    private func tiles(_ tl: PayoffTimeline) -> some View {
        HStack(spacing: 14) {
            tile("⚡ Faster", MKDebtLook.when(tl.faster.months, L), color: tl.fasterEnds ? Tok.text : Tok.hot, lit: true)
                .accessibilityLabel("Faster: debt-free by " + MKDebtLook.when(tl.faster.months, L)
                                    + ", paying " + L.money.f(tl.monthly) + " a month")
            tile("🏁 Normal end", MKDebtLook.when(tl.normal.months, L), color: tl.normalEnds ? MKLook.mut : Tok.hot, lit: false)
                .accessibilityLabel("Normal end: " + MKDebtLook.when(tl.normal.months, L))
            tile("💸 Less interest", L.money.num(tl.interestSaved), color: Tok.text, lit: false)
                .accessibilityLabel(L.money.f(tl.interestSaved) + " less interest the faster way")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ label: String, _ value: String, color: Color, lit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
            Text(value).font(.geist(32, .semibold)).tracking(em: -0.03, size: 32)
                .foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .mkCard()
        .mkRing(lit ? MKLook.pick : Color.clear)
        .accessibilityElement(children: .ignore)
    }

    // MARK: Extra a month

    private func extraCard(_ tl: PayoffTimeline) -> some View {
        let v: Double = draft
        // The amount being typed counts too, so − + and Use this go by it.
        let at: Double = typed.now(v)
        let changed: Bool = router.payoffDraft != nil || abs(at - v) >= 0.5
        let top: Double = max(2000, L.extraPayment)
        let shown: String = v > 0.5 ? "+" + L.money.num(v) : "0"
        let spoken: String = L.money.f(v) + " extra a month, debt-free by " + MKDebtLook.when(tl.faster.months, L)
        return HStack(spacing: narrow ? 12 : 20) {
            VStack(alignment: .leading, spacing: 9) {
                Cap("Extra a month")
                // Click to type it: 0 to the slider's end.
                TypeAmount(value: v, shown: shown, label: "Extra a month", spoken: spoken, entry: typed,
                           rule: TypedAmount(most: top), size: 32, em: -0.03, minWidth: narrow ? 96 : 118, height: 48,
                           less: { setDraft(v - 250) }, more: { setDraft(v + 250) }, set: { setDraft($0) })
            }
            RoundButton(icon: "minus", label: "250 less", size: 38) { setDraft(typed.take(v) - 250) }
                .disabled(at <= 0).opacity(at <= 0 ? 0.4 : 1)
                .help("250 less a month")
            MKSlider(value: v, top: top, step: 250, label: "Extra each month", spoken: spoken) { x in
                typed.cancel()
                setDraft(x)
            }
            RoundButton(icon: "plus", label: "250 more", size: 38) { setDraft(typed.take(v) + 250) }
                .disabled(at >= top).opacity(at >= top ? 0.4 : 1)
                .help("250 more a month")
            GlowButton(changed ? "Use this" : "✓ Our plan", kind: .primary, compact: true, height: 38, fontSize: 14, hPad: 18) {
                let use: Double = typed.take(v)
                store.setExtra(use)
                MacMotion.run(reduce, Motion.quick) { router.payoffDraft = nil }
                AccessibilityNotification.Announcement("Saved: " + L.money.f(use) + " extra a month").post()
            }
            .disabled(!changed)
            .opacity(changed ? 1 : 0.4)
            .help(changed ? "Save this extra as our plan (Budget’s debt payments change too)" : "This is our plan now")
            .accessibilityHint("Saves this extra as our plan. Debt payments in Budget change too")
        }
        .mkCard()
    }

    /// 0 to 2,000 (or up to the saved extra when it's more), in the steps given.
    private func setDraft(_ v: Double) {
        let x: Double = max(0, min(max(2000, L.extraPayment), v))
        MacMotion.run(reduce, Motion.settle) {
            router.payoffDraft = abs(x - L.extraPayment) < 0.5 ? nil : x
        }
    }

    // MARK: Right

    private func debtCard(_ row: PayoffTimeline.Row) -> some View {
        let fText: String = MKDebtLook.when(row.fasterEnd, L)
        let nText: String = MKDebtLook.when(row.normalEnd, L)
        let rate: String = MacDebtText.aprLine(row.apr)
        let name: String = MKDebtLook.name(row.id, L)
        return VStack(spacing: 0) {
            Text(MKDebtLook.icon(row.id, L)).font(.system(size: narrow ? 50 : 62)).accessibilityHidden(true)
            Text(name).font(.geist(17, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 4)
            Text(L.money.num(row.balance)).font(.geist(narrow ? 40 : 46, .semibold)).tracking(em: -0.04, size: 46)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.top, 9)
            Text("left · " + rate).font(.geist(13)).foregroundStyle(Tok.sub)
                .lineLimit(1)
                .padding(.top, 6)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("⚡ Faster").font(.geist(12)).foregroundStyle(Tok.sub)
                    Text(fText).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("🏁 Normal").font(.geist(12)).foregroundStyle(Tok.sub)
                    Text(nText).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                        .foregroundStyle(MKLook.mut)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity)
        .mkCard(vertical: 20, horizontal: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(L.money.f(row.balance)) left, \(rate). Faster \(fText), normal end \(nText)")
    }

    private struct MoveLine: Identifiable {
        let id: Int
        let icon: String
        let text: String
        let when: String
    }

    /// The extra (when this is the first debt), each payment that moves in, then where its own
    /// payment goes when it ends (or Debt-free).
    private func moves(_ row: PayoffTimeline.Row, _ tl: PayoffTimeline) -> [MoveLine] {
        var out: [MoveLine] = []
        if tl.extra > 0.5 && tl.firstTarget == row.id {
            out.append(MoveLine(id: out.count, icon: "⚡", text: "+" + L.money.num(tl.extra) + " extra", when: "from now"))
        }
        for m in tl.moves where m.to == row.id {
            let icons: String = m.from.prefix(2).map { MKDebtLook.icon($0, L) }.joined()
            out.append(MoveLine(id: out.count, icon: icons.isEmpty ? "➕" : icons, text: "+" + L.money.num(m.amount) + " moves in",
                                when: MKDebtLook.when(max(0, m.at - 1), L)))
        }
        if let to = row.movesTo {
            out.append(MoveLine(id: out.count, icon: MKDebtLook.icon(to, L), text: "Then to " + MKDebtLook.name(to, L),
                                when: MKDebtLook.when(row.fasterEnd, L)))
        } else {
            out.append(MoveLine(id: out.count, icon: "🎉", text: "Debt-free", when: MKDebtLook.when(tl.faster.months, L)))
        }
        return out
    }

    private func movesCard(_ row: PayoffTimeline.Row, _ tl: PayoffTimeline) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap("Where the money moves")
            ScrollView(.vertical) {
                VStack(spacing: 8) {
                    ForEach(moves(row, tl)) { m in
                        HStack(spacing: 11) {
                            Text(m.icon).font(.system(size: 22)).lineLimit(1).fixedSize().accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(m.text).font(.geist(15, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                Text(m.when).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 9).padding(.horizontal, 11)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(MKLook.fill))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(m.text + ", " + m.when)
                    }
                }
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .mkCard()
    }

    private var orderCard: some View {
        let avalanche: Bool = L.strategy != "snowball"
        return HStack(spacing: 10) {
            Text("Pay first").font(.geist(14, .medium))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            MKSeg(options: ["Highest %", "Smallest"], picked: avalanche ? 0 : 1, label: "Pay first",
                  hints: ["Pays the least interest overall", "Clears small debts first, so you see progress sooner"]) { i in
                store.setStrategy(i == 0 ? "avalanche" : "snowball")
            }
        }
        .mkCard(vertical: 12, horizontal: 18)
    }
}

// MARK: Chart

/// One row per debt over a shared axis (`PayoffTimeline.x`), the two end lines and the years.
@MainActor
private struct MacPayoffChart: View {
    let tl: PayoffTimeline
    let L: Ledger
    let picked: String
    let narrow: Bool
    var pick: (String) -> Void

    var body: some View {
        let nameW: CGFloat = narrow ? 62 : 168
        GeometryReader { g in
            let tw: CGFloat = max(40, g.size.width - nameW)
            let rowsH: CGFloat = max(1, g.size.height - 24)
            let rh: CGFloat = rowsH / CGFloat(max(1, tl.rows.count))
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(tl.rows) { r in
                        MacPayoffRow(row: r, tl: tl, L: L, on: r.id == picked, nameW: nameW, tw: tw, rh: rh, narrow: narrow) {
                            pick(r.id)
                        }
                    }
                }
                lines(tw: tw, h: rowsH)
                    .offset(x: nameW)
                years(tw: tw)
                    .offset(x: nameW, y: rowsH + 4)
            }
        }
        .padding(.top, 28).padding(.leading, 14).padding(.trailing, 26).padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { GlassCardBackground(radius: 24) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("When each debt ends")
    }

    /// ⚡ the faster end (solid lime) and 🏁 the normal end (dashed).
    private func lines(tw: CGFloat, h: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if tl.normalEnds {
                endLine(x: CGFloat(tl.x(tl.normal.months + 1)) * tw, h: h, mark: "🏁", dashed: true)
            }
            if tl.fasterEnds {
                endLine(x: CGFloat(tl.x(tl.faster.months + 1)) * tw, h: h, mark: "⚡", dashed: false)
            }
        }
        .frame(width: tw, height: h, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func endLine(x: CGFloat, h: CGFloat, mark: String, dashed: Bool) -> some View {
        ZStack(alignment: .top) {
            Path { p in
                p.move(to: CGPoint(x: 1, y: 0))
                p.addLine(to: CGPoint(x: 1, y: h))
            }
            .stroke(dashed ? MKLook.ghost : MKLook.pick, style: StrokeStyle(lineWidth: 2, dash: dashed ? [5, 4] : []))
            .frame(width: 2, height: h)
            Text(mark).font(.system(size: 19)).fixedSize().offset(y: -22)
        }
        .frame(width: 2, height: h)
        .offset(x: x - 1)
    }

    private func years(tw: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(tl.years(nowYm: L.calendarYm)) { y in
                Text(String(y.year)).font(.geist(12, .medium)).foregroundStyle(MKLook.mut)
                    .fixedSize()
                    .offset(x: CGFloat(tl.x(y.at)) * tw)
            }
        }
        .frame(width: tw, height: 20, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// A debt's row: its emoji (and name, in the default window), then its bar.
@MainActor
private struct MacPayoffRow: View {
    let row: PayoffTimeline.Row
    let tl: PayoffTimeline
    let L: Ledger
    let on: Bool
    let nameW: CGFloat
    let tw: CGFloat
    let rh: CGFloat
    let narrow: Bool
    var pick: () -> Void
    @State private var hover = false

    var body: some View {
        let name: String = MKDebtLook.name(row.id, L)
        Button(action: pick) {
            HStack(spacing: 0) {
                HStack(spacing: 11) {
                    Text(MKDebtLook.icon(row.id, L)).font(.system(size: 20))
                        .frame(width: 38, height: 38)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(MKLook.fill))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(MKLook.line, lineWidth: 1))
                    if !narrow {
                        Text(name).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                .padding(.leading, 10)
                .frame(width: nameW, alignment: .leading)
                track
                    .frame(width: tw, height: rh)
            }
            .frame(height: rh)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(MKLook.fill.opacity(on || hover ? 1 : 0))
            }
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MKLook.pick, lineWidth: 1.5)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .onHover { hover = $0 }
        .help(name + ": show where its money moves")
        .accessibilityLabel("\(name), \(L.money.f(row.balance)) left, faster \(MKDebtLook.when(row.fasterEnd, L)), normal end \(MKDebtLook.when(row.normalEnd, L))")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var track: some View {
        let c: Color = MKDebtLook.color(row.id, L)
        let mid: CGFloat = rh / 2
        let ends: Bool = row.fasterEnd < PayoffTimeline.never
        let fx: CGFloat = CGFloat(tl.x(row.fasterEnd + 1)) * tw
        let nx: CGFloat = CGFloat(tl.x(row.normalEnd + 1)) * tw
        let top: Double = max(1, tl.monthly)
        return ZStack(alignment: .topLeading) {
            if nx > fx + 1 {
                MacPayoffGhost()
                    .stroke(MKLook.ghost, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .frame(width: nx - fx, height: 12)
                    .offset(x: fx, y: mid - 6)
            }
            ForEach(Array(row.segments.enumerated()), id: \.offset) { q, s in
                let x0: CGFloat = CGFloat(tl.x(s.from)) * tw
                let x1: CGFloat = CGFloat(tl.x(s.to)) * tw + (q < row.segments.count - 1 ? 6 : 0)
                let h: CGFloat = max(8, min(rh - 8, 12 + 26 * CGFloat(s.pay / top)))
                MKDebtLook.bar(c, radius: 10)
                    .frame(width: max(4, x1 - x0), height: h)
                    .offset(x: x0, y: mid - h / 2)
            }
            if ends {
                Text("✓").font(.geist(12, .semibold)).foregroundStyle(Tok.text)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Tok.bg))
                    .overlay(Circle().strokeBorder(c, lineWidth: 2.5))
                    .offset(x: fx - 12, y: mid - 12)
            }
            ForEach(Array(row.pills.enumerated()), id: \.offset) { _, p in
                Text("+" + L.money.num(p.amount))
                    .font(.geist(11.5, .semibold)).foregroundStyle(Tok.bg)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 8).frame(height: 20)
                    .background(Capsule().fill(Tok.text))
                    .offset(x: min(CGFloat(tl.x(p.at)) * tw + 5, max(0, tw - 64)), y: max(2, mid - 40))
            }
        }
        .frame(width: tw, height: rh, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

/// The dashed outline on to the normal end: open on the left, rounded on the right.
private struct MacPayoffGhost: Shape {
    func path(in r: CGRect) -> Path {
        let k: CGFloat = min(6, r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - k, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + k), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - k))
        p.addQuadCurve(to: CGPoint(x: r.maxX - k, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        return p
    }
}
