import SwiftUI

/// Debts › Payoff timeline › Buyout test (board MacBuyout). Model: `BuyoutTest`, as on the
/// iPhone. A test only: nothing here is saved, and the real debts never change.
/// - Clear these: one tile per debt, smallest first, ticked ones lit in their colour (every debt
///   but the biggest at first, as on the iPhone).
/// - One new loan: what clearing them needs (early-closing fees included, rounded up to the next
///   100), − / + for 1,000 more or less in cash; the picked debts stacked by size (the cash too);
///   Flat / Reducing and the rate (a quarter a step), with both rates as bars; 1 to 5 years.
/// - What changes: the verdict, then each month, the normal end, and interest and fees, before
///   (grey) and after (violet to pink), each with "585 less" (lime) or "12 months later"
///   (amber); then when each one ends, now and with the new loan.
/// - Toolbar: "Only a test". Small window: the tiles narrow. Reduce Motion: no motion.
@MainActor
struct MacBuyoutPage: View {
    @Environment(HouseholdStore.self) private var store

    var body: some View {
        if let L = store.ledger() {
            let count: Int = L.allDebts.count
            MacScreen(minHeight: max(600, 40 + CGFloat(count) * 86)) {
                Text("Only a test")
                    .font(.geist(13, .semibold)).foregroundStyle(Tok.onLit)
                    .padding(.horizontal, 12).frame(height: 30)
                    .background(Capsule().fill(Tok.litGradient))
                    .help("Nothing here changes your debts")
                    .accessibilityLabel("Only a test. Nothing here changes your debts")
            } content: {
                if count == 0 {
                    VStack(spacing: 10) {
                        Text("🔄").font(.system(size: 52)).accessibilityHidden(true)
                        Text("Nothing to clear").font(.geist(24, .semibold))
                        Text("Add a loan, card plan or card on Debts to try one new loan in their place.")
                            .font(.geist(14)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mkCard(vertical: 28, horizontal: 28)
                    .accessibilityElement(children: .combine)
                } else {
                    MacBuyoutBoard(L: L)
                }
            }
        }
    }
}

@MainActor
private struct MacBuyoutBoard: View {
    let L: Ledger
    @Environment(\.macNarrow) private var narrow
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The debts to clear (nil: every debt but the biggest).
    @State private var picks: Set<String>?
    /// Borrowed on top of what clearing them needs, in cash.
    @State private var more: Double = 0
    @State private var flat = true
    @State private var rate: Double = 4.5
    @State private var term = 48
    @State private var typedLoan = AmountEntry()
    @State private var typedRate = AmountEntry()

    private var chosen: Set<String> {
        let debts = L.allDebts
        let ids = Set(debts.map(\.id))
        if let picks { return picks.intersection(ids) }
        guard debts.count > 1, let big = debts.max(by: { $0.balance < $1.balance }) else { return ids }
        return ids.subtracting([big.id])
    }

    private var test: BuyoutTest {
        BuyoutTest(debts: L.allDebts, picked: chosen, fees: L.closingFees, more: more, flat: flat, rate: rate,
                   term: term, extra: L.extraPayment, strategy: L.strategy, nowYm: L.calendarYm)
    }

    var body: some View {
        let b: BuyoutTest = test
        let cols: [MacCol] = narrow ? [.fixed(218), .flex(1), .flex(1)] : [.fixed(300), .flex(1), .flex(1.12)]
        MacColumns(cols, spacing: narrow ? 12 : 16) {
            picksColumn
            loanCard(b)
            VStack(spacing: 14) {
                compareCard(b)
                endsCard(b)
            }
        }
        .macAnimation(Motion.quick, value: chosen)
        .macAnimation(Motion.quick, value: more)
    }

    private func change(_ body: () -> Void) {
        MacMotion.run(reduce, Motion.quick, body)
    }

    // MARK: Clear these

    private var picksColumn: some View {
        let list: [DebtLine] = L.allDebts.sorted { $0.balance < $1.balance }
        let on: Set<String> = chosen
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Clear these").padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 2)
            ForEach(list) { d in
                tile(d, on: on.contains(d.id))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Debts to clear with the new loan")
    }

    private func tile(_ d: DebtLine, on: Bool) -> some View {
        let c: Color = MKDebtLook.color(d.id, L)
        let name: String = MKDebtLook.name(d.id, L)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            typedLoan.cancel()
            change {
                var p = chosen
                if p.contains(d.id) { p.remove(d.id) } else { p.insert(d.id) }
                picks = p
                more = 0
            }
        } label: {
            HStack(spacing: narrow ? 9 : 13) {
                Text(MKDebtLook.icon(d.id, L)).font(.system(size: narrow ? 26 : 34))
                    .opacity(on ? 1 : 0.6)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(.geist(14, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                    Text(L.money.num(d.balance)).font(.geist(18, .semibold)).tracking(em: -0.02, size: 18)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Tok.text)
            .padding(.vertical, narrow ? 8 : 10).padding(.horizontal, narrow ? 10 : 14)
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity, alignment: .leading)
            .background {
                if on {
                    shape.fill(c.opacity(0.2)).overlay(shape.strokeBorder(c, lineWidth: 1.5))
                } else {
                    shape.strokeBorder(MKLook.ghost, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
            }
            .overlay(alignment: .topTrailing) {
                if on { MKCheck(size: 20).padding(12) }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .macRingHover(radius: 22)
        .help(on ? "Take it out of the new loan" : "Clear it with the new loan")
        .accessibilityLabel(name + ", " + L.money.f(d.balance) + " left")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "Takes it out of the new loan" : "Clears it with the new loan")
    }

    // MARK: One new loan

    private func loanCard(_ b: BuyoutTest) -> some View {
        let sub: String
        if !b.any { sub = "Tick a debt to clear" }
        else if more > 0.5 { sub = L.money.num(more) + " left over in cash" }
        else if b.fees > 0.5 { sub = "with " + L.money.num(b.fees) + " to close early" }
        else { sub = "covers what you picked" }
        // What clearing the picked debts needs, before any cash on top.
        let base: Double = b.amount - more
        let cash: Double = typedLoan.now(b.amount) - base
        let rateNow: Double = typedRate.now(rate)
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                Text("🆕 One new loan").font(.geist(17, .semibold))
                    .accessibilityAddTraits(.isHeader)
                HStack(alignment: .center, spacing: 10) {
                    // Click to type it: from what the picked debts need to 50,000 more.
                    TypeAmount(value: b.amount, shown: L.money.num(b.amount), label: "New loan",
                               spoken: L.money.f(b.amount) + ", " + sub, entry: typedLoan,
                               rule: TypedAmount(least: base, most: base + 50_000), size: narrow ? 40 : 46, em: -0.04,
                               minWidth: 120, height: 60, less: { setMore(more - 1000) },
                               more: { if b.any { setMore(more + 1000) } }, set: { setMore($0 - base) })
                        .disabled(!b.any)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MKStepper(less: "1,000 less", more: "1,000 more", canLess: cash > 0.5, canMore: b.any && cash < 50_000,
                              onLess: { setMore(typedLoan.take(b.amount) - base - 1000) },
                              onMore: { setMore(typedLoan.take(b.amount) - base + 1000) })
                }
                .padding(.top, 14)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
            }
            stack(b)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    MKSeg(options: ["Flat", "Reducing"], picked: flat ? 0 : 1, label: "Kind of rate") { i in
                        change { flat = i == 0 }
                    }
                    Spacer(minLength: 4)
                    MKStepper(less: "Lower rate", more: "Higher rate", canLess: rateNow > 0.001, canMore: rateNow < 30,
                              onLess: { setRate(typedRate.take(rate) - 0.25) },
                              onMore: { setRate(typedRate.take(rate) + 0.25) }) {
                        TypeAmount(value: rate, shown: m2Pct(rate) + "%", label: "Rate", spoken: m2Pct(rate) + " percent",
                                   entry: typedRate, rule: TypedAmount(most: 30, decimals: 2), size: 17, minWidth: 66,
                                   height: 34, less: { setRate(rate - 0.25) }, more: { setRate(rate + 0.25) },
                                   set: { setRate($0) })
                    }
                }
                rates(b)
            }
            VStack(alignment: .leading, spacing: 10) {
                Cap("Years")
                MKSeg(options: ["1", "2", "3", "4", "5"], picked: max(0, term / 12 - 1), label: "Years", height: 38,
                      fontSize: 15, fill: true) { i in
                    change { term = (i + 1) * 12 }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .mkCard(vertical: 20, horizontal: 20)
        .mkRing(Color(hex: 0xE58CC4), width: 1)
    }

    /// Cash on top of what the picked debts need: 0 to 50,000.
    private func setMore(_ v: Double) { change { more = min(50_000, max(0, v)) } }

    /// The rate: 0 to 30%.
    private func setRate(_ v: Double) { change { rate = min(30, max(0, v)) } }

    /// The picked debts stacked by size (smallest on top), the cash under them.
    private func stack(_ b: BuyoutTest) -> some View {
        var list: [MacBuyoutBlock] = b.picked.sorted { $0.balance < $1.balance }.map {
            MacBuyoutBlock(id: $0.id, weight: max(1400, $0.balance), color: MKDebtLook.color($0.id, L), icon: MKDebtLook.icon($0.id, L))
        }
        if more > 0.5 { list.append(MacBuyoutBlock(id: "cash", weight: max(1400, more), color: Color(hex: 0xA9EDC4), icon: "💵")) }
        let blocks: [MacBuyoutBlock] = list
        let total: Double = max(1, blocks.reduce(0) { $0 + $1.weight })
        return GeometryReader { g in
            let gaps: CGFloat = 4 * CGFloat(max(0, blocks.count - 1))
            let free: CGFloat = max(0, g.size.height - gaps - 24 * CGFloat(blocks.count))
            VStack(spacing: 4) {
                ForEach(Array(blocks.enumerated()), id: \.element.id) { k, x in
                    let top: CGFloat = k == 0 ? 26 : 12
                    let bottom: CGFloat = k == blocks.count - 1 ? 26 : 12
                    UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom,
                                           topTrailingRadius: top, style: .continuous)
                        .fill(x.color)
                        .overlay {
                            UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom,
                                                   topTrailingRadius: top, style: .continuous)
                                .fill(LinearGradient(colors: [Color.white.opacity(0.3), Color.white.opacity(0)],
                                                     startPoint: .top, endPoint: .bottom))
                        }
                        .overlay { Text(x.icon).font(.system(size: 22)) }
                        .frame(height: 24 + free * CGFloat(x.weight / total))
                }
            }
        }
        .frame(minHeight: 90, maxHeight: 270)
        .overlay {
            if blocks.isEmpty {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(MKLook.ghost, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(b.any ? "Clears " + b.picked.map { MKDebtLook.name($0.id, L) }.joined(separator: ", ") : "Nothing picked yet")
    }

    /// Both rates, always: as typed, and what it really is.
    private func rates(_ b: BuyoutTest) -> some View {
        let first: String = flat ? "Flat " + m2Pct(rate) + "%" : "Same as flat " + String(format: "%.1f", b.flatRate) + "%"
        let second: String = flat ? "Really " + String(format: "%.1f", b.reducingRate) + "%" : "Reducing " + m2Pct(rate) + "%"
        let aw: CGFloat = CGFloat(min(0.55, max(0.04, (flat ? rate : b.flatRate) * 0.05)))
        let rw: CGFloat = CGFloat(min(0.55, max(0.04, b.reducingRate * 0.05)))
        return GeometryReader { g in
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 12) {
                    Capsule().fill(MKLook.ghost).frame(width: g.size.width * aw, height: 16)
                    Text(first).font(.geist(14, .medium)).foregroundStyle(MKLook.mut).lineLimit(1).minimumScaleFactor(0.8)
                }
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0xFF8FC0), Color(hex: 0xFFB46B)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * rw, height: 26)
                    Text(second).font(.geist(15, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .frame(height: 51)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A flat rate of " + String(format: "%.1f", b.flatRate) + "% costs the same as a reducing rate of "
                            + String(format: "%.1f", b.reducingRate) + "%")
    }

    // MARK: What changes

    private struct Change: Identifiable {
        let id: Int
        let icon: String
        let label: String
        let before: Double
        let after: Double
        let beforeText: String
        let afterText: String
        let delta: String
        let good: Bool
    }

    private func changes(_ b: BuyoutTest) -> [Change] {
        let dP = b.monthlyChange, dM = -b.endChange, dI = b.costChange
        let never = PayoffTimeline.never
        let pay = Change(id: 0, icon: "💵", label: "Each month", before: b.payBefore, after: b.payAfter,
                         beforeText: L.money.num(b.payBefore), afterText: L.money.num(b.payAfter),
                         delta: dP == 0 ? "Same" : L.money.num(Double(abs(dP))) + (dP > 0 ? " less" : " more"), good: dP >= 0)
        let end = Change(id: 1, icon: "🏁", label: "Normal end",
                         before: Double(min(b.before.months, never)), after: Double(min(b.after.months, never)),
                         beforeText: MKDebtLook.when(b.before.months, L), afterText: MKDebtLook.when(b.after.months, L),
                         delta: dM == 0 ? "Same month" : MKDebtLook.months(abs(dM)) + (dM < 0 ? " sooner" : " later"), good: dM <= 0)
        let cost = Change(id: 2, icon: "💸", label: "Interest and fees", before: b.costBefore, after: b.costAfter,
                          beforeText: L.money.num(b.costBefore), afterText: L.money.num(b.costAfter),
                          delta: dI == 0 ? "Same" : L.money.num(Double(abs(dI))) + (dI > 0 ? " less" : " more"), good: dI >= 0)
        return [pay, end, cost]
    }

    private func compareCard(_ b: BuyoutTest) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(b.verdict).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if b.any {
                ForEach(changes(b)) { c in
                    Spacer(minLength: 0)
                    compareRow(c)
                }
            } else {
                Text("Tick the debts one new loan would clear, and see what changes.")
                    .font(.geist(14)).foregroundStyle(Tok.sub)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .mkCard(vertical: 20, horizontal: 20)
    }

    private func compareRow(_ c: Change) -> some View {
        let top: Double = max(c.before, c.after, 0.0001)
        let w1: CGFloat = CGFloat(max(0.06, c.before * 0.64 / top))
        let w2: CGFloat = CGFloat(max(0.06, c.after * 0.64 / top))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(c.icon + " " + c.label).font(.geist(14, .medium)).lineLimit(1)
                Spacer(minLength: 6)
                MKDelta(text: c.delta, good: c.good)
            }
            GeometryReader { g in
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 12) {
                        Capsule().fill(MKLook.ghost).frame(width: g.size.width * w1, height: 16)
                        Text(c.beforeText).font(.geist(14, .medium)).foregroundStyle(MKLook.mut).lineLimit(1)
                    }
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(MKDebtLook.newGradient)
                            .frame(width: g.size.width * w2, height: 26)
                        Text(c.afterText).font(.geist(16, .semibold)).lineLimit(1)
                    }
                }
            }
            .frame(height: 51)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(c.label): now \(c.beforeText), with the new loan \(c.afterText), \(c.delta)")
    }

    /// When each one ends: now, and with the new loan (a bar per debt to its normal end).
    private func endsCard(_ b: BuyoutTest) -> some View {
        let all: [DebtLine] = b.picked + b.kept
        let mx: Double = Double(max(1, min(PayoffTimeline.never, max(b.before.months, b.after.months)) + 1))
        return VStack(alignment: .leading, spacing: 12) {
            Cap("When each one ends")
            HStack(alignment: .top, spacing: 18) {
                endsColumn("Now", all, b.before, mx)
                endsColumn("With the new loan", b.afterDebts, b.after, mx)
            }
        }
        .mkCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Normal end now " + MKDebtLook.when(b.before.months, L) + ", with the new loan "
                            + MKDebtLook.when(b.after.months, L))
    }

    private func endsColumn(_ title: String, _ debts: [DebtLine], _ plan: DebtPlan, _ mx: Double) -> some View {
        let never = PayoffTimeline.never
        let list: [DebtLine] = debts.sorted { (plan.done[$0.id] ?? never) < (plan.done[$1.id] ?? never) }
        return VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
            GeometryReader { g in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(list) { d in
                        let m: Double = Double(min(plan.done[d.id] ?? never, never - 1) + 1)
                        HStack(spacing: 6) {
                            Capsule().fill(MKDebtLook.color(d.id, L))
                                .frame(width: max(6, (g.size.width - 24) * CGFloat(min(1, m / mx)) * 0.92), height: 9)
                            Text(MKDebtLook.icon(d.id, L)).font(.system(size: 13))
                        }
                        .frame(height: 17)
                    }
                }
            }
            .frame(height: CGFloat(list.count) * 23)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One block of the new loan's stack: a debt it clears, or the cash on top.
private struct MacBuyoutBlock: Identifiable {
    let id: String
    let weight: Double
    let color: Color
    let icon: String
}
