import SwiftUI

// Payoff timeline › Buyout test (Buyout10Duo / Buyout10Fold / Buyout10Up, Buyout10ReducingDuo).
//
// Pick debts; one new loan covers clearing them, early-closing fees included (rounded up to the
// next 100, with − and + for 1,000 more or less in cash, or the whole amount typed). Flat or
// reducing rate, always showing both (a flat rate as the reducing rate it really is, and the
// other way round); 1 to 5 years.
// Before and after: each month, the normal end and the interest and fees, green when better,
// amber when worse, and the faster end. It's a test: nothing here changes the real debts.
//
// Open Duo: the picks and the new loan on the left, what changes on the right. Folded and
// upright: the verdict first as three pills, then the picks, the new loan, Before and after
// and When each one ends; the verdict stays pinned at the top on a solid card while the rest
// scrolls under it (Buyout10Fold / Buyout10Up ".vst"). Reduce Motion: no falling dots, no glow.

@MainActor
struct BuyoutView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.barInset) private var barInset
    /// The debts to clear (nil: the default, every debt but the biggest).
    @State private var picks: Set<String>?
    /// Borrowed on top of what clearing them needs, in cash.
    @State private var more: Double = 0
    @State private var flat = true
    @State private var rate: Double = 4.5
    @State private var term = 48
    @State private var typedLoan = AmountEntry()
    @State private var typedRate = AmountEntry()

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        if let L = store.ledger() {
            page(L)
        } else {
            Color.clear
        }
    }

    // MARK: Numbers

    /// Every debt but the one with the most left (with one debt, that one).
    private static func defaultPicks(_ L: Ledger) -> Set<String> {
        let debts = L.allDebts
        guard debts.count > 1, let big = debts.max(by: { $0.balance < $1.balance }) else { return Set(debts.map(\.id)) }
        return Set(debts.map(\.id).filter { $0 != big.id })
    }

    private func chosen(_ L: Ledger) -> Set<String> {
        let ids = Set(L.allDebts.map(\.id))
        return (picks ?? Self.defaultPicks(L)).intersection(ids)
    }

    private func test(_ L: Ledger) -> BuyoutTest {
        BuyoutTest(debts: L.allDebts, picked: chosen(L), fees: L.closingFees, more: more, flat: flat, rate: rate,
                   term: term, extra: L.extraPayment, strategy: L.strategy, nowYm: L.calendarYm)
    }

    private func toggle(_ id: String, _ L: Ledger) {
        typedLoan.cancel()
        var p = chosen(L)
        if p.contains(id) { p.remove(id) } else { p.insert(id) }
        withAnimation(Motion.pick(reduce, Motion.quick)) {
            picks = p
            more = 0
        }
    }

    // MARK: Layout

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        let b = test(L)
        let none = L.allDebts.isEmpty
        if !wide && !none {
            narrowPage(b, L)
        } else {
            splitPage(b, L, none: none)
        }
    }

    /// Open Duo (and the empty note in every posture): the two panes.
    private func splitPage(_ b: BuyoutTest, _ L: Ledger, none: Bool) -> some View {
        SplitPage(title: "Buyout test", cap: "Payoff timeline", route: .buyout, spacing: 12) {
            if none {
                BuyoutNote()
            } else if wide {
                picksCard(b, L).padding(.top, 12).rise(0)
                flows(b, L)
                loanCard(b, L).rise(1)
            }
        } detail: {
            if wide && !none {
                compareCard(b, L, title: b.verdict).padding(.top, 12).rise(0)
                BuyoutEnds(test: b, ledger: L).rise(1)
            }
        }
    }

    /// Folded and upright (Buyout10Fold / Buyout10Up): SplitPage's one-column page, with the
    /// verdict as a pinned section header: under the title at first, then held at the top on its
    /// solid card while the picks, the new loan, Before and after and When each one ends scroll
    /// under it. The title scrolls away as on the boards (".vst { position: sticky; top: 0 }").
    private func narrowPage(_ b: BuyoutTest, _ L: Ledger) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                narrowHeader.padding(.bottom, 12)
                Section {
                    // One child, so the cards are made together (and rise once).
                    VStack(alignment: .leading, spacing: 12) {
                        picksCard(b, L).rise(1)
                        flows(b, L)
                        loanCard(b, L).rise(2)
                        compareCard(b, L, title: "Before and after").rise(3)
                        BuyoutEnds(test: b, ledger: L).rise(4)
                    }
                } header: {
                    verdictPills(b, L)
                        .padding(.bottom, 12)
                        .rise(0)
                }
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    /// SplitPage's folded and upright header: upright, Back (the 50pt nav-glass circle) beside
    /// the caption and title; folded, Back is the rail's.
    private var narrowHeader: some View {
        HStack(alignment: .top, spacing: 12) {
            if !router.isWide && !railShown && router.canGoBack {
                Button { withAnimation(Motion.pick(reduce)) { router.back() } } label: {
                    LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                        .foregroundStyle(Tok.text)
                        .frame(width: 50, height: 50)
                        .navGlass(radius: 25)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityHint("Back to \(router.backTitle)")
            }
            VStack(alignment: .leading, spacing: 4) {
                PageTitle(cap: "Payoff timeline", title: "Buyout test")
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: !router.isWide && !railShown && router.canGoBack ? 50 : 0)
        }
    }

    // MARK: Picks

    /// "Clear these debts" / "Tap to pick", then a tile per debt (5 to a row, 6 apart).
    private func picksCard(_ b: BuyoutTest, _ L: Ledger) -> some View {
        let p = chosen(L)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Clear these debts").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Spacer(minLength: 8)
                Text("Tap to pick").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .padding(.horizontal, 2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 40), spacing: 6), count: 5), spacing: 8) {
                ForEach(L.allDebts) { d in
                    BuyoutTile(debt: d, ledger: L, on: p.contains(d.id)) { toggle(d.id, L) }
                }
            }
            .padding(.top, 10)
        }
        .padding(.top, 14).padding(.horizontal, 14).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    /// The dotted lines from each picked tile down into the new loan, with a dot falling down
    /// each (first row only).
    @ViewBuilder
    private func flows(_ b: BuyoutTest, _ L: Ledger) -> some View {
        let debts = Array(L.allDebts.prefix(5))
        let p = chosen(L)
        HStack(spacing: 6) {
            ForEach(Array(debts.enumerated()), id: \.offset) { _, d in
                Group {
                    if p.contains(d.id) {
                        PayoffDrop(height: 26, color: PayoffLook.color(d.id, L))
                    } else {
                        Color.clear.frame(width: 2, height: 26)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            ForEach(0..<Swift.max(0, 5 - debts.count), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 26)
            }
        }
        .frame(height: 26)
        .padding(.horizontal, 15)
        .padding(.vertical, -6)
        .accessibilityHidden(true)
    }

    // MARK: The new loan

    /// "🆕 One new loan" over the amount (26pt semibold) with − and + (1,000 a step); what it
    /// covers; Flat / Reducing and the rate (− 4.5% +, a quarter a step); both rates as bars;
    /// 1 to 5 years. Tap the amount or the rate to type it: the amount from what the picked debts
    /// need to 50,000 more, as with − and +. Ringed in the new loan's pink.
    private func loanCard(_ b: BuyoutTest, _ L: Ledger) -> some View {
        let note: String
        if !b.any {
            note = "Nothing picked yet"
        } else if more > 0 {
            note = L.money.f(b.amount - b.need) + " left over in cash"
        } else if b.fees > 0.5 {
            note = "Covers them, with " + L.money.f(b.fees) + " to close early"
        } else {
            note = "Covers them"
        }
        // What clearing the picked debts needs, before any cash on top.
        let base: Double = b.amount - more
        let canLess: Bool = typedLoan.now(b.amount) > base
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("🆕 One new loan").font(.geist(13)).foregroundStyle(Tok.sub2)
                    TypeAmount(value: b.amount, shown: L.money.f(b.amount), label: "One new loan", entry: typedLoan,
                               rule: TypedAmount(least: base, most: base + 50_000), size: 26, em: -0.02, minWidth: 120,
                               by: "1,000", less: { setMore(more - 1000) },
                               more: { if b.any { setMore(more + 1000) } },
                               set: { setMore($0 - base) })
                        .disabled(!b.any)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    RoundButton(icon: "minus", label: "Borrow 1,000 less", size: 44) {
                        setMore(typedLoan.take(b.amount) - base - 1000)
                    }
                    .disabled(!canLess)
                    .opacity(canLess ? 1 : 0.42)
                    RoundButton(icon: "plus", label: "Borrow 1,000 more", size: 44) {
                        guard b.any else { return }
                        setMore(typedLoan.take(b.amount) - base + 1000)
                    }
                    .disabled(!b.any)
                    .opacity(b.any ? 1 : 0.42)
                }
            }
            Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                .padding(.top, 2).padding(.bottom, 12)
            HStack(spacing: 8) {
                BuyoutSegments(options: ["Flat", "Reducing"], picked: flat ? 0 : 1, label: "Kind of rate") { i in
                    withAnimation(Motion.pick(reduce, Motion.quick)) { flat = i == 0 }
                }
                .frame(maxWidth: 220)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    RoundButton(icon: "minus", label: "Rate down a quarter", size: 44) {
                        setRate(typedRate.take(rate) - 0.25)
                    }
                    TypeAmount(value: rate, shown: pctText(rate) + "%", label: "Rate",
                               spoken: pctText(rate) + " percent", entry: typedRate,
                               rule: TypedAmount(most: 30, decimals: 2), size: 17, minWidth: 68,
                               by: "a quarter", less: { setRate(rate - 0.25) }, more: { setRate(rate + 0.25) },
                               set: { setRate($0) })
                    RoundButton(icon: "plus", label: "Rate up a quarter", size: 44) {
                        setRate(typedRate.take(rate) + 0.25)
                    }
                }
            }
            rates(b)
            BuyoutSegments(options: [12, 24, 36, 48, 60].map { $0 == 12 ? "1 yr" : "\($0 / 12) yrs" },
                           picked: [12, 24, 36, 48, 60].firstIndex(of: term) ?? 3, label: "How long") { i in
                withAnimation(Motion.pick(reduce, Motion.quick)) { term = [12, 24, 36, 48, 60][i] }
            }
        }
        .padding(.top, 14).padding(.horizontal, 16).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GlassCardBackground(radius: 34)
                .overlay(RoundedRectangle(cornerRadius: 34, style: .circular).strokeBorder(PayoffLook.newLoan, lineWidth: 1))
        }
    }

    /// Cash on top of what the picked debts need: 0 to 50,000.
    private func setMore(_ v: Double) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { more = Swift.min(50_000, Swift.max(0, v)) }
    }

    /// The rate: 0 to 30%.
    private func setRate(_ v: Double) {
        withAnimation(Motion.pick(reduce, Motion.quick)) { rate = Swift.min(30, Swift.max(0, v)) }
    }

    /// Both rates, always (".eq"): flat: "Flat 4.5%" and "Really 8.4% reducing"; reducing:
    /// "Same as flat 4.4%" and "Reducing 8%"; bars as long as each rate.
    private func rates(_ b: BuyoutTest) -> some View {
        let a: String = flat ? "Flat " + pctText(rate) + "%" : "Same as flat " + String(format: "%.1f", b.flatRate) + "%"
        let r: String = flat ? "Really " + String(format: "%.1f", b.reducingRate) + "% reducing" : "Reducing " + pctText(rate) + "%"
        let top: Double = Swift.max(rate, b.reducingRate, b.flatRate, 0.01)
        let aw: Double = Swift.max(0.03, (flat ? rate : b.flatRate) / top)
        let rw: Double = Swift.max(0.03, b.reducingRate / top)
        return Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
            GridRow {
                Text(a).font(.geist(12)).foregroundStyle(Tok.sub2).lineLimit(1)
                bar(aw, lit: false)
            }
            GridRow {
                Text(r).font(.geist(12, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                bar(rw, lit: true)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A flat rate of " + String(format: "%.1f", b.flatRate) + "% costs the same as a reducing rate of "
                            + String(format: "%.1f", b.reducingRate) + "%")
    }

    private func bar(_ w: Double, lit: Bool) -> some View {
        GeometryReader { g in
            Capsule()
                .fill(lit ? AnyShapeStyle(LinearGradient(colors: [PayoffLook.newLoan, PayoffLook.bad], startPoint: .leading, endPoint: .trailing))
                          : AnyShapeStyle(PayoffLook.b8))
                .frame(width: g.size.width * CGFloat(Swift.min(1, w)), height: 12)
        }
        .frame(height: 12)
    }

    // MARK: What changes

    private struct Change {
        let icon: String
        let label: String
        let before: Double
        let after: Double
        let beforeText: String
        let afterText: String
        let delta: String
        /// > 0 better, < 0 worse, 0 the same.
        let good: Int
    }

    private func changes(_ b: BuyoutTest, _ L: Ledger) -> [Change] {
        let dP = b.monthlyChange, dM = -b.endChange, dI = b.costChange
        let never = PayoffTimeline.never
        let pay = Change(icon: "💵", label: "Each month", before: b.payBefore, after: b.payAfter,
                         beforeText: L.money.num(b.payBefore), afterText: L.money.num(b.payAfter),
                         delta: dP == 0 ? "Same" : L.money.num(Double(abs(dP))) + (dP > 0 ? " less" : " more"), good: dP.signum())
        let bm: Double = Double(Swift.min(b.before.months, never))
        let am: Double = Double(Swift.min(b.after.months, never))
        let end = Change(icon: "🏁", label: "Normal end", before: bm, after: am,
                         beforeText: PayoffLook.when(b.before.months, L), afterText: PayoffLook.when(b.after.months, L),
                         delta: dM == 0 ? "Same month" : PayoffLook.months(abs(dM)) + (dM < 0 ? " sooner" : " later"),
                         good: -dM.signum())
        let cost = Change(icon: "📈", label: "Interest and fees", before: b.costBefore, after: b.costAfter,
                          beforeText: L.money.num(b.costBefore), afterText: L.money.num(b.costAfter),
                          delta: dI == 0 ? "Same" : L.money.num(Double(abs(dI))) + (dI > 0 ? " less" : " more"), good: dI.signum())
        return [pay, end, cost]
    }

    /// Folded and upright, pinned at the top (".card.vst"): the verdict (16pt semibold) and the
    /// three changes as pills, 8 under it; 12 × 16 inside, on a solid card (#101614 Night,
    /// #FBFAF5 Paper) so what scrolls under it doesn't show through.
    private func verdictPills(_ b: BuyoutTest, _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(b.verdict).font(.geist(16, .semibold)).tracking(em: -0.01, size: 16).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            if b.any {
                FlowRow(spacing: 8) {
                    ForEach(Array(changes(b, L).enumerated()), id: \.offset) { _, c in
                        BuyoutDelta(text: c.icon + " " + c.delta, good: c.good)
                            .accessibilityLabel(c.label + ", " + c.delta)
                    }
                }
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(BuyoutVerdictInk.solid)
                .overlay {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .strokeBorder(Tok.cardBorder, lineWidth: 1)
                }
        }
        .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    /// The changes, before and after (grey bar now, pink with the new loan), each with its
    /// pill; then "⚡ Faster  Jul 2029 → Feb 2030".
    private func compareCard(_ b: BuyoutTest, _ L: Ledger, title: String) -> some View {
        let list = changes(b, L)
        return VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.geist(18, .semibold)).tracking(em: -0.01, size: 18).foregroundStyle(Tok.text)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(list.enumerated()), id: \.offset) { k, c in
                BuyoutCompareRow(icon: c.icon, label: c.label, before: c.before, after: c.after, beforeText: c.beforeText,
                                 afterText: c.afterText, delta: c.delta, good: c.good, first: k == 0)
            }
            HStack(spacing: 8) {
                Text("⚡ Faster")
                Spacer(minLength: 8)
                Text(PayoffLook.when(b.beforeFaster.months, L))
                Text("→").accessibilityHidden(true)
                Text(PayoffLook.when(b.afterFaster.months, L)).font(.geist(13, .semibold)).foregroundStyle(PayoffLook.fast)
            }
            .font(.geist(13)).foregroundStyle(Tok.sub2)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.top, 10)
            .overlay(alignment: .top) { Rectangle().fill(PayoffLook.b9).frame(height: 1) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Faster: now " + PayoffLook.when(b.beforeFaster.months, L) + ", with the new loan "
                                + PayoffLook.when(b.afterFaster.months, L))
        }
        .padding(.top, 14).padding(.horizontal, 18).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }
}

// MARK: Pieces

/// The pinned verdict card's solid fill (the boards' --pbg): #101614 Night, #FBFAF5 Paper.
private enum BuyoutVerdictInk {
    static let solid = Color.dyn(0x101614, 0xFBFAF5)
}

/// A debt to pick (".dt2"): its emoji (23pt), short name (12pt) and what's left (12pt
/// semibold); dashed while not picked, ringed in its colour on its colour when picked, with a
/// lime check badge.
private struct BuyoutTile: View {
    let debt: DebtLine
    let ledger: Ledger
    let on: Bool
    var tap: () -> Void

    var body: some View {
        let c = PayoffLook.color(debt.id, ledger)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: tap) {
            VStack(spacing: 4) {
                Text(PayoffLook.icon(debt.id, ledger)).font(.system(size: 23))
                    .opacity(on ? 1 : 0.55).saturation(on ? 1 : 0.4)
                Text(PayoffLook.short(debt.id, ledger)).font(.geist(12, .medium)).lineLimit(1).minimumScaleFactor(0.7)
                Text(ledger.money.num(debt.balance)).font(.geist(12, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(on ? Tok.text : Tok.sub2)
            .padding(.vertical, 9).padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .background {
                if on {
                    shape.fill(c.opacity(0.2)).overlay(shape.strokeBorder(c, lineWidth: 1.5))
                } else {
                    shape.stroke(PayoffLook.norm, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
            }
            .overlay(alignment: .topTrailing) {
                if on {
                    PayoffCheck().stroke(PayoffLook.ink, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                        .frame(width: 12, height: 12)
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(LinearGradient(colors: [PayoffLook.fast, PayoffLook.fast2], startPoint: .top, endPoint: .bottom)))
                        .offset(x: 3, y: -6)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityLabel(PayoffLook.name(debt.id, ledger) + ", " + ledger.money.f(debt.balance) + " left")
        .accessibilityAddTraits(on ? [.isSelected] : [])
        .accessibilityHint(on ? "Takes it out of the new loan" : "Clears it with the new loan")
    }
}

/// ".seg2": a glass capsule (3pt inside) of 44pt buttons; the picked one lime with ink text.
private struct BuyoutSegments: View {
    var options: [String]
    var picked: Int
    var label: String
    var pick: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                Button { pick(i) } label: {
                    Text(o).font(.geist(13, i == picked ? .semibold : .medium))
                        .foregroundStyle(i == picked ? PayoffLook.ink : Tok.sub2)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background { if i == picked { Capsule().fill(PayoffLook.fastGradient) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityAddTraits(i == picked ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(PayoffLook.tile).overlay(Capsule().strokeBorder(PayoffLook.b8, lineWidth: 1)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// A change's pill (".dl"): better is the lime gradient, worse amber, the same plain glass.
private struct BuyoutDelta: View {
    var text: String
    var good: Int
    var body: some View {
        Text(text).font(.geist(12, .semibold)).lineLimit(1)
            .foregroundStyle(good > 0 ? PayoffLook.ink : good < 0 ? PayoffLook.bad : Tok.sub2)
            .padding(.horizontal, 10).frame(minHeight: 26)
            .background {
                if good > 0 {
                    Capsule().fill(PayoffLook.fastGradient)
                } else if good < 0 {
                    Capsule().strokeBorder(PayoffLook.bad, lineWidth: 1)
                } else {
                    Capsule().fill(PayoffLook.tile).overlay(Capsule().strokeBorder(PayoffLook.b8, lineWidth: 1))
                }
            }
    }
}

/// One change (".cmp"): its label and pill, then the grey bar now and the pink one with the
/// new loan, each with its figure (78pt, right).
private struct BuyoutCompareRow: View {
    var icon: String
    var label: String
    var before: Double
    var after: Double
    var beforeText: String
    var afterText: String
    var delta: String
    var good: Int
    var first: Bool

    var body: some View {
        let top: Double = Swift.max(before, after, 1)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(icon + " " + label).font(.geist(13, .medium)).foregroundStyle(Tok.sub2).lineLimit(1)
                Spacer(minLength: 8)
                BuyoutDelta(text: delta, good: good)
            }
            .frame(minHeight: 26)
            line(before / top, beforeText, lit: false)
            line(after / top, afterText, lit: true)
        }
        .padding(.top, first ? 4 : 11).padding(.bottom, 11)
        .overlay(alignment: .top) { if !first { Rectangle().fill(PayoffLook.b9).frame(height: 1) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label + ", now " + beforeText + ", with the new loan " + afterText + ", " + delta)
    }

    private func line(_ w: Double, _ text: String, lit: Bool) -> some View {
        HStack(spacing: 10) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(PayoffLook.tile)
                    Capsule()
                        .fill(lit ? AnyShapeStyle(PayoffLook.newGradient) : AnyShapeStyle(PayoffLook.norm.opacity(0.6)))
                        .frame(width: g.size.width * CGFloat(Swift.min(1, Swift.max(0, w))))
                }
            }
            .frame(height: 12)
            Text(text).font(.geist(13, lit ? .semibold : .regular)).foregroundStyle(lit ? Tok.text : Tok.sub)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 78, alignment: .trailing)
        }
    }
}

/// "When each one ends": a lane now and one with the new loan, a bar per debt as long as it
/// lasts (in its colour, its emoji at the end; the new loan pink and glowing), and the years.
private struct BuyoutEnds: View {
    let test: BuyoutTest
    let ledger: Ledger
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var span: Int {
        let never = PayoffTimeline.never
        let a = test.before.months < never ? test.before.months : 0
        let b = test.after.months < never ? test.after.months : 0
        return Swift.max(a, b, 6) + 6
    }

    var body: some View {
        let L = ledger
        VStack(alignment: .leading, spacing: 0) {
            Text("When each one ends").font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            lane("Now", test.picked + test.kept, test.before, L).padding(.top, 8)
            Rectangle().fill(PayoffLook.b9).frame(height: 1).padding(.top, 12)
            lane("With the new loan", test.afterDebts, test.after, L).padding(.top, 10)
            axis.padding(.top, 10)
        }
        .padding(.top, 14).padding(.horizontal, 18).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 34) }
    }

    private func x(_ m: Int) -> CGFloat { CGFloat(Swift.min(m, span)) / CGFloat(Swift.max(1, span)) }

    private func lane(_ name: String, _ list: [DebtLine], _ plan: DebtPlan, _ L: Ledger) -> some View {
        let never = PayoffTimeline.never
        let order: [DebtLine] = list.sorted { (plan.done[$0.id] ?? never) < (plan.done[$1.id] ?? never) }
        let ends: [String] = order.map { (d: DebtLine) -> String in
            "\(PayoffLook.name(d.id, L)) ends \(PayoffLook.when(plan.done[d.id] ?? never, L))"
        }
        let aria: String = "\(name): \(ends.joined(separator: ", "))"
        return VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.geist(12, .semibold)).foregroundStyle(Tok.sub2).padding(.bottom, 4)
            ForEach(order) { d in
                let isNew = d.id == BuyoutTest.newId
                let w: CGFloat = x((plan.done[d.id] ?? never) + 1)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        if isNew {
                            BuyoutNewBar(width: g.size.width * w)
                        } else {
                            UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 10,
                                                   topTrailingRadius: 10, style: .continuous)
                                .fill(PayoffLook.color(d.id, L))
                                .frame(width: g.size.width * w, height: 10)
                        }
                        Text(PayoffLook.icon(d.id, L)).font(.system(size: 13))
                            .offset(x: g.size.width * w + 5)
                    }
                    .frame(height: 18)
                }
                .frame(height: 18)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(aria)
    }

    private var axis: some View {
        let now = ledger.calendarYm
        let y0: Int = Int(now.prefix(4)) ?? 2026
        let marks: [(Int, Int)] = (1...12).compactMap { k -> (Int, Int)? in
            let at = Ledger.monthsBetween(now, String(format: "%04d-01", y0 + k))
            return at < span - 3 ? (y0 + k, at) : nil
        }
        return GeometryReader { g in
            ForEach(Array(marks.enumerated()), id: \.offset) { _, m in
                Text(String(m.0)).font(.geist(11)).foregroundStyle(Tok.sub)
                    .fixedSize()
                    .offset(x: g.size.width * x(m.1))
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// The new loan's bar: 14pt, purple to pink, glowing slowly (none with Reduce Motion).
private struct BuyoutNewBar: View {
    var width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 10,
                                           topTrailingRadius: 10, style: .continuous)
        if reduce {
            shape.fill(PayoffLook.newGradient).frame(width: width, height: 14)
        } else {
            TimelineView(.animation) { ctx in
                let p: Double = ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3
                let glow: Double = 0.5 - 0.5 * cos(2 * Double.pi * p)
                shape.fill(PayoffLook.newGradient).frame(width: width, height: 14)
                    .shadow(color: PayoffLook.newLoan.opacity(glow), radius: 7 * glow + 0.01)
            }
        }
    }
}

/// No debts: nothing to buy out.
private struct BuyoutNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("🎉").font(.system(size: 26)).accessibilityHidden(true)
            Text("Nothing owed").font(.geist(17, .semibold)).foregroundStyle(Tok.text).padding(.top, 8)
            Text("There's nothing to clear with a new loan.")
                .font(.geist(14)).foregroundStyle(Tok.sub).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .glassCard(padding: 18)
    }
}
