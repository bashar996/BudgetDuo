import SwiftUI

/// Reports › Month in a jar (board MacMonth). Model: `MonthJar` / `MonthJarBuilder`, from the
/// entries already logged, in budget months (`Period`), with the parents' rent's category as a
/// bill (`billCat: L.parentsBillCat`), as on the iPhone.
/// - Where it went: the big jar (height is what was spent, on one scale across the shelf;
///   stones are the bills and debts, sand one layer per jar, the dashed line last month), a chip
///   per layer. Click a layer's chip for its detail in the Spent card (click again, or Esc, for
///   the whole month).
/// - Spent: the total, "▼ 412 from Oct", and the bills | jars split; or the picked layer: how
///   many times and about how much each, its bar against its usual.
/// - Best jar: the podium (crown on the winner, "stayed" against the usual, else "left"); a live
///   month before day 8 waits ("Who will it be?").
/// - One thing to try: the jar most over its limit, as tokens ("5 → 4", "One less, and it fits");
///   on the latest finished month, "Try it in December" saves it for both of you
///   (`Household.jarTry`, a dotted-path write) and clicking again takes it back. A live month
///   shows its idea (used of the aim).
/// - The shelf: the last six months with a jar; pick one and the whole page shows that month.
/// - Toolbar: "November in a jar". Short window: smaller tokens, podium and shelf jars.
@MainActor
struct MacMonthJarPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The month shown ("yyyy-MM"); nil: the latest finished month with a jar.
    @State private var monthKey: String?
    /// The picked layer (a layer's id, or the bills).
    @State private var sel: String?

    var body: some View {
        if let L = store.ledger() {
            let shelf: [MonthJar] = MonthJarBuilder.shelf(household: L.household, tx: L.tx, today: L.todayIso,
                                                          billCat: L.parentsBillCat)
            if let jar = current(L, shelf) {
                let all: [MonthJar] = shelf.contains(where: { $0.key == jar.key }) ? shelf : shelf + [jar]
                MacScreen(title: jar.title, minHeight: 600) {
                    MacMonthBoard(L: L, jar: jar, shelf: shelf, scale: MonthJarBuilder.scale(all), sel: sel,
                                  pickLayer: { id in MacMotion.run(reduce, Motion.quick) { sel = sel == id ? nil : id } },
                                  pickMonth: { key in MacMotion.run(reduce, Motion.quick) { monthKey = key; sel = nil } })
                }
                .background { escapeKey }
            } else {
                MacScreen(minHeight: 420) {
                    VStack(spacing: 10) {
                        Text("🫙").font(.system(size: 56)).accessibilityHidden(true)
                        Text("No jars yet").font(.geist(24, .semibold))
                        Text("Each month fills its jar from what you log. Log some spending to see this month’s.")
                            .font(.geist(14)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mkCard(vertical: 28, horizontal: 28)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// The month picked on the shelf, else the latest finished one, else the newest jar.
    private func current(_ L: Ledger, _ shelf: [MonthJar]) -> MonthJar? {
        if let k = monthKey {
            if let j = shelf.first(where: { $0.key == k }) { return j }
            if let j = MonthJarBuilder.build(key: k, household: L.household, tx: L.tx, today: L.todayIso,
                                             billCat: L.parentsBillCat) { return j }
        }
        let fresh: String = MonthJarBuilder.lastFinished(household: L.household, today: L.todayIso)
        return shelf.first(where: { $0.key == fresh }) ?? shelf.last
    }

    /// Esc shows the whole month again (only while no side panel is open).
    @ViewBuilder
    private var escapeKey: some View {
        if sel != nil && router.panel == nil {
            Button("Whole month") { MacMotion.run(reduce, Motion.quick) { sel = nil } }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }
}

@MainActor
private struct MacMonthBoard: View {
    let L: Ledger
    let jar: MonthJar
    let shelf: [MonthJar]
    let scale: Double
    let sel: String?
    var pickLayer: (String) -> Void
    var pickMonth: (String) -> Void
    @Environment(HouseholdStore.self) private var store
    @Environment(\.macNarrow) private var narrow
    @Environment(\.macScreenSize) private var size
    @Environment(\.colorScheme) private var scheme

    /// The boards' short window (720 tall): everything a little smaller.
    private var short: Bool { size.height > 0 && size.height < 700 }
    private var gap: CGFloat { short ? 10 : (narrow ? 12 : MacScreenMetrics.gap) }

    var body: some View {
        VStack(spacing: gap) {
            MacColumns([.flex(1), .flex(1.06)], spacing: gap) {
                jarSection
                VStack(spacing: gap) {
                    spentCard
                    HStack(alignment: .top, spacing: gap) {
                        bestCard
                        tryCard
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            shelfCard
        }
    }

    // MARK: Where it went

    private var jarSection: some View {
        let paper: Bool = scheme == .light
        return VStack(spacing: 0) {
            HStack {
                Text("Where it went").font(.geist(17, .semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(range).font(.geist(13)).foregroundStyle(MKLook.mut).lineLimit(1)
                    .accessibilityLabel(jar.live ? "Day \(jar.day) of \(jar.days)" : "From " + rangeSay)
            }
            .padding(.top, 16).padding(.horizontal, 20)
            GeometryReader { g in
                let k: CGFloat = max(0.2, min(g.size.width / MacMonthJarGeo.width, g.size.height / MacMonthJarGeo.height))
                MacMonthJarFigure(jar: jar, scale: scale, k: k, money: L.money, sel: sel, small: narrow || short) { id in pickLayer(id) }
                    .frame(width: g.size.width, height: g.size.height)
            }
            .padding(.top, short ? 2 : 6).padding(.leading, short ? 18 : 22).padding(.trailing, short ? 10 : 12)
            .padding(.bottom, short ? 8 : 14)
        }
        .frame(maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(stops: [
                    Gradient.Stop(color: Color(hex: paper ? 0xFCFAFF : 0x17112A), location: 0),
                    Gradient.Stop(color: Color(hex: paper ? 0xF5F2FA : 0x0B0A12), location: 0.66),
                    Gradient.Stop(color: Color(hex: paper ? 0xF1EEF6 : 0x12111A), location: 1),
                ], startPoint: .top, endPoint: .bottom))
                .overlay {
                    GeometryReader { g in
                        EllipticalGradient(colors: [Color(hex: paper ? 0xCDB0FF : 0x966EF0, opacity: paper ? 0.7 : 0.32),
                                                    Color(hex: paper ? 0xCDB0FF : 0x966EF0, opacity: 0)],
                                           center: UnitPoint(x: 0.34, y: 0.56), startRadiusFraction: 0, endRadiusFraction: 0.72)
                            .frame(width: g.size.width, height: g.size.height)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                }
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Tok.cardBorder, lineWidth: 1))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Where it went")
    }

    /// "Nov 1 to 30", "Nov 25 to Dec 24", or a live month's "Day 12 of 31".
    private var range: String {
        if jar.live { return "Day \(jar.day) of \(jar.days)" }
        let from = jar.period.from, to = jar.period.to
        if from.prefix(7) == to.prefix(7) { return monthDay(from) + " to " + String(Int(to.suffix(2)) ?? 1) }
        return monthDay(from) + " to " + monthDay(to)
    }

    private var rangeSay: String { monthDay(jar.period.from) + " to " + monthDay(jar.period.to) }

    private func monthDay(_ iso: String) -> String {
        DateKit.monthName(String(iso.prefix(7)), short: true) + " " + String(Int(iso.suffix(2)) ?? 1)
    }

    // MARK: Spent

    private var spentCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let p = picked {
                layerDetail(p)
            } else {
                spent
            }
        }
        .frame(minHeight: short ? 104 : 110, alignment: .topLeading)
        .mkCard(vertical: short ? 12 : 16, horizontal: short ? 16 : 18)
    }

    private var spent: some View {
        let m = L.money
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Cap(jar.live ? "Spent so far" : "Spent")
                Spacer(minLength: 8)
                comparePill
            }
            Text(m.num(jar.total)).font(.geist(narrow ? 40 : 46, .semibold)).tracking(em: -0.04, size: 46)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 7)
                .accessibilityLabel(m.f(jar.total) + (jar.live ? " spent so far" : " spent"))
            split
                .padding(.top, short ? 9 : 13)
        }
    }

    private var comparePill: some View {
        let m = L.money
        let text: String
        let say: String
        var ok = true
        if let d = jar.diff {
            let by: String = jar.live ? " by this day" : ""
            if d >= -0.005 {
                text = "▼ \(m.num(d)) from \(jar.prevShort)"
                say = "\(m.f(d)) less than \(jar.prevName)\(by)"
            } else {
                text = "▲ \(m.num(-d)) from \(jar.prevShort)"
                say = "\(m.f(-d)) more than \(jar.prevName)\(by)"
                ok = false
            }
        } else {
            text = "🫙 First jar"
            say = "First jar: nothing logged the month before"
        }
        return Text(text).font(.geist(13, .semibold))
            .foregroundStyle(ok ? Color(hex: 0x08110D) : Color(hex: 0x2A1206))
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 12).frame(height: 28)
            .background(Capsule().fill(LinearGradient(colors: ok ? [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)]
                                                              : [Color(hex: 0xFFE2A6), Color(hex: 0xF5A76B)],
                                                      startPoint: .leading, endPoint: .trailing)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say)
    }

    /// 🧾 bills | 🫙 jars, each as wide as its share.
    private var split: some View {
        let m = L.money
        let bills: Double = jar.billsTotal
        let jars: Double = jar.jarsTotal
        let total: Double = max(0.01, bills + jars)
        let h: CGFloat = short ? 28 : 34
        return GeometryReader { g in
            let free: CGFloat = max(0, g.size.width - 4 - 124)
            HStack(spacing: 4) {
                if bills > 0.005 {
                    part("🧾 " + m.num(bills), width: 62 + free * CGFloat(bills / total), h: h,
                         colors: [Color(hex: 0xCFCAE8), Color(hex: 0xA6A0C8)], leading: true)
                }
                if jars > 0.005 {
                    part("🫙 " + m.num(jars), width: 62 + free * CGFloat(jars / total), h: h,
                         colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], leading: bills <= 0.005)
                }
            }
        }
        .frame(height: h)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bills and debts \(m.f(bills)), jars \(m.f(jars))")
    }

    private func part(_ text: String, width: CGFloat, h: CGFloat, colors: [Color], leading: Bool) -> some View {
        let big: CGFloat = h / 2
        return Text(text).font(.geist(short ? 13 : 14, .semibold)).foregroundStyle(Color(hex: 0x08110D))
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: width, height: h)
            .background(UnevenRoundedRectangle(topLeadingRadius: leading ? big : 8, bottomLeadingRadius: leading ? big : 8,
                                               bottomTrailingRadius: leading ? 8 : big, topTrailingRadius: leading ? 8 : big,
                                               style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)))
    }

    private struct Picked {
        let id: String
        let name: String
        let emoji: String
        let amount: Double
        let count: Int
        let color: Color
        let usual: Double?
    }

    /// The picked chip: a layer (its usual when it has a limit and a history), or the bills.
    private var picked: Picked? {
        guard let id = sel else { return nil }
        if id == MacMonthJarGeo.billsId {
            guard jar.billsTotal > 0.005 else { return nil }
            return Picked(id: id, name: "Bills and debts", emoji: "🧾", amount: jar.billsTotal, count: jar.stones.count,
                          color: MacMonthJarInk.bills, usual: nil)
        }
        guard let l = jar.layers.first(where: { $0.id == id }) else { return nil }
        let usual: Double? = jar.jars.first { $0.cat == l.id }?.usual
        return Picked(id: l.id, name: l.name, emoji: l.emoji, amount: l.amount, count: l.count,
                      color: MacMonthJarInk.sand(l.tone), usual: usual)
    }

    private func layerDetail(_ p: Picked) -> some View {
        let m = L.money
        let each: Double = p.count > 0 ? p.amount / Double(p.count) : p.amount
        let times: String = p.id == MacMonthJarGeo.billsId ? "\(p.count) bills" : "\(p.count)×, about \(m.num(each))"
        let usual: Double = p.usual ?? 0
        let most: Double = max(0.01, p.amount, usual)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text(p.emoji).font(.system(size: 30)).accessibilityHidden(true)
                Text(p.name).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(times).font(.geist(13)).foregroundStyle(MKLook.mut).lineLimit(1)
            }
            GeometryReader { g in
                let barW: CGFloat = max(40, g.size.width - 140)
                VStack(alignment: .leading, spacing: short ? 5 : 8) {
                    HStack(spacing: 14) {
                        Capsule().fill(p.color).frame(width: max(8, barW * CGFloat(p.amount / most)), height: short ? 14 : 20)
                        Spacer(minLength: 0)
                        (Text(m.num(p.amount)).font(.geist(13, .semibold)) + Text(" " + jar.short).font(.geist(13)))
                            .lineLimit(1).fixedSize()
                    }
                    if p.usual != nil {
                        HStack(spacing: 14) {
                            Capsule().fill(MKLook.ghost).frame(width: max(8, barW * CGFloat(usual / most)), height: short ? 14 : 20)
                            Spacer(minLength: 0)
                            (Text(m.num(usual)).font(.geist(13, .semibold)) + Text(" usual").font(.geist(13)))
                                .foregroundStyle(MKLook.mut)
                                .lineLimit(1).fixedSize()
                        }
                    }
                }
            }
            .frame(height: p.usual != nil ? (short ? 33 : 48) : (short ? 14 : 20))
            .padding(.top, short ? 8 : 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(p.name), \(m.f(p.amount)) in \(jar.name), \(times)"
                            + (p.usual.map { ", usually \(m.f($0))" } ?? ""))
    }

    // MARK: Best jar

    private var bestCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(jar.live ? "Best jar so far" : "Best jar").font(.geist(17, .semibold)).accessibilityAddTraits(.isHeader)
            if jar.bestWaits {
                emptyNote("🏁", "Who will it be?", "The race starts on day \(MonthJarBuilder.raceDay)")
            } else if let best = jar.best {
                podium(best)
            } else {
                emptyNote("🫙", "No jar stayed under", "Every jar went over its limit or its usual")
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.top, short ? 12 : 16).padding(.horizontal, short ? 16 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    private func emptyNote(_ emoji: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 6) {
            Text(emoji).font(.system(size: short ? 44 : 60)).accessibilityHidden(true)
            Text(title).font(.geist(19, .semibold)).multilineTextAlignment(.center)
            Text(text).font(.geist(12)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 16)
        .accessibilityElement(children: .combine)
    }

    /// Second, first, third; the winner in the middle with the crown.
    private func podium(_ best: MonthJarBest) -> some View {
        let byPlace: [Int: MonthJarPick] = Dictionary(best.podium.map { ($0.place, $0) }, uniquingKeysWith: { a, _ in a })
        let order: [Int] = [2, 1, 3].filter { byPlace[$0] != nil }
        return GeometryReader { g in
            let h: CGFloat = g.size.height
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(order, id: \.self) { place in
                    if let pick = byPlace[place] {
                        step(pick, best: best, h: h)
                            .frame(maxWidth: .infinity)
                            .layoutPriority(place == 1 ? 1.12 : 1)
                    }
                }
            }
            .frame(width: g.size.width, height: h, alignment: .bottom)
        }
        .frame(minHeight: short ? 110 : 150)
        .padding(.top, 4)
    }

    private func step(_ p: MonthJarPick, best: MonthJarBest, h: CGFloat) -> some View {
        let win: Bool = p.place == 1
        let share: CGFloat = p.place == 1 ? 0.46 : (p.place == 2 ? 0.34 : 0.27)
        let colors: [Color] = p.place == 1 ? [Color(hex: 0xFFEFA8), Color(hex: 0xEDC04F)]
            : (p.place == 2 ? [Color(hex: 0xF6FAF8), Color(hex: 0xBFCBC6)] : [Color(hex: 0xFBD9C2), Color(hex: 0xDFA17D)])
        let word: String = best.byUsual ? "stayed" : "left"
        let emoji: CGFloat = short ? (win ? 42 : 30) : (win ? 58 : 40)
        let number: CGFloat = short ? (win ? 18 : 15) : (win ? 23 : 18)
        let say: String = best.byUsual ? "\(L.money.f(p.gap)) less than usual" : "\(L.money.f(p.gap)) left"
        return VStack(spacing: 0) {
            if win {
                Text("👑").font(.system(size: short ? 20 : 26)).padding(.bottom, -6).accessibilityHidden(true)
            }
            Text(p.stat.emoji).font(.system(size: emoji)).accessibilityHidden(true)
            VStack(spacing: 1) {
                Text(L.money.num(p.gap)).font(.geist(number, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                Text(word).font(.geist(short ? 11 : 11.5, .medium))
            }
            .foregroundStyle(Color(hex: 0x241A04))
            .frame(maxWidth: .infinity)
            .frame(height: max(44, h * share))
            .background(UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                                               topTrailingRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)))
            .shadow(color: win ? Color(hex: 0xFFD76E, opacity: 0.5) : .clear, radius: 14, y: -6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Number \(p.place), \(p.stat.name), \(say)")
    }

    // MARK: One thing to try

    /// What the try card shows: the jar, the times used, the aim, and whether it can be saved.
    private struct TryShow {
        let cat: String
        let name: String
        let emoji: String
        let used: Int
        let aim: Int
        let line: String
        let canTake: Bool
    }

    private var tryShow: TryShow? {
        if jar.live {
            guard let i = jar.idea else { return nil }
            let days: String = i.daysLeft == 1 ? "1 day" : "\(i.daysLeft) days"
            return TryShow(cat: i.cat, name: i.name, emoji: i.emoji, used: i.used, aim: i.aim,
                           line: "\(i.left) left, \(days) to go", canTake: false)
        }
        let t: MonthJarTry? = jar.tryPick ?? MonthJarBuilder.tryJar(jar.jars)
        guard let t else { return nil }
        let line: String = t.fewer == 1 ? "One less, and it fits" : "\(t.fewer) less, and it fits"
        return TryShow(cat: t.stat.cat, name: t.stat.name, emoji: t.stat.emoji, used: t.count, aim: t.aim,
                       line: line, canTake: jar.tryPick != nil)
    }

    private var tryCard: some View {
        let show: TryShow? = tryShow
        return VStack(alignment: .center, spacing: short ? 6 : 8) {
            Text(jar.live ? "\(jar.name)’s idea" : "One thing to try").font(.geist(17, .semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if let s = show {
                tokens(s)
                Spacer(minLength: 0)
                VStack(spacing: 5) {
                    HStack(spacing: 14) {
                        Text("\(s.used)").foregroundStyle(MKLook.mut)
                        Text("→").font(.geist(short ? 22 : 30, .semibold)).foregroundStyle(MKLook.amber)
                        Text("\(s.aim)")
                    }
                    .font(.geist(short ? 32 : 44, .semibold))
                    .monospacedDigit()
                    Text(s.line).font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(jar.live ? "\(s.name): \(s.used) of \(s.aim) times so far, \(s.line)"
                                             : "\(s.name): \(s.used) times, aim for \(s.aim). \(s.line)")
                if s.canTake { takeButton }
            } else if jar.live {
                emptyNote("🎯", "No idea this month", "Pick one from last month’s jar")
            } else {
                emptyNote("🎉", "All inside", "No jar went over its limit")
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .mkCard(vertical: short ? 12 : 16, horizontal: short ? 16 : 18)
    }

    private func tokens(_ s: TryShow) -> some View {
        let n: Int = min(8, max(s.used, s.aim))
        let d: CGFloat = short ? 42 : (narrow ? 52 : 66)
        let filled: Int = jar.live ? s.used : s.aim
        return MacBillFlow(spacing: short ? 5 : 8, lineSpacing: short ? 5 : 8, center: true) {
            ForEach(0..<n, id: \.self) { i in
                let on: Bool = i < filled
                Text(s.emoji).font(.system(size: d * 0.44))
                    .frame(width: d, height: d)
                    .background {
                        if on {
                            Circle().fill(RadialGradient(stops: [Gradient.Stop(color: Color(hex: 0xFFF6DC), location: 0),
                                                                 Gradient.Stop(color: Color(hex: 0xFBD38A), location: 0.45),
                                                                 Gradient.Stop(color: Color(hex: 0xE3A046), location: 1)],
                                                         center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: d * 0.7))
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 2))
                                .shadow(color: Color(hex: 0xF0B450, opacity: 0.5), radius: 8, y: 6)
                        } else {
                            Circle().strokeBorder(MKLook.amber, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        }
                    }
                    .saturation(on ? 1 : 0.5)
                    .opacity(on ? 1 : 0.75)
            }
        }
        .frame(maxWidth: d * 3 + 24)
        .accessibilityHidden(true)
    }

    private var takeButton: some View {
        let h: Household = L.household
        let next: String = jar.period.next.key
        let nextName: String = DateKit.monthName(next)
        let taken: Bool = jar.tryPick.map { h.jarTry?[next]?.cat == $0.stat.cat } ?? false
        return GlowButton(taken ? "✓ In \(nextName)" : "Try it in \(nextName)", kind: taken ? .glass : .primary,
                          full: true, height: short ? 38 : 44, fontSize: 15) {
            if taken {
                store.removeHouseholdFields(["jarTry.\(next)"])
                AccessibilityNotification.Announcement("Taken back").post()
            } else if let p = jar.tryPick {
                let value: [String: Any] = ["cat": p.stat.cat, "aim": p.aim, "from": jar.key, "was": p.count]
                store.updateHousehold(["jarTry.\(next)": value])
                AccessibilityNotification.Announcement("Saved for \(nextName). Budget shows it on the jar").post()
            }
        }
        .help(taken ? "Take it back" : "Save it for \(nextName), for both of you: Budget shows it on that jar")
        .accessibilityValue(taken ? "Saved for \(nextName)" : "")
        .accessibilityHint(taken ? "Takes the idea back" : "Saves it for \(nextName) for both of you")
    }

    // MARK: Shelf

    private var shelfCard: some View {
        let paper: Bool = scheme == .light
        let jarW: CGFloat = short ? 56 : 78
        let jarH: CGFloat = short ? 62 : 98
        let plankY: CGFloat = short ? 36 : 42
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(shelf) { j in
                shelfJar(j, w: jarW, h: jarH)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, short ? 9 : 12).padding(.horizontal, short ? 14 : 18).padding(.bottom, short ? 10 : 14)
        .background(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(LinearGradient(colors: paper ? [Color(hex: 0xD9DDD8), Color(hex: 0xAAB2AD)] : [Color(hex: 0x6B7470), Color(hex: 0x2C322F)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: short ? 5 : 7)
                .padding(.horizontal, 18)
                .padding(.bottom, plankY)
        }
        .frame(maxWidth: .infinity)
        .background { GlassCardBackground(radius: 24) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your shelf")
    }

    private func shelfJar(_ j: MonthJar, w: CGFloat, h: CGFloat) -> some View {
        let on: Bool = j.key == jar.key
        let figure: String = j.live ? "so far" : L.money.num(j.total)
        return Button { pickMonth(j.key) } label: {
            VStack(spacing: 0) {
                MacMonthJarMini(jar: j, scale: scale, width: w, height: h, picked: on)
                HStack(spacing: 4) {
                    Text(j.short).font(.geist(short ? 12.5 : 13, on ? .semibold : .medium))
                    Text(figure).font(.geist(short ? 12.5 : 13, .medium)).foregroundStyle(MKLook.mut)
                }
                .lineLimit(1).fixedSize()
                .padding(.top, short ? 11 : 14)
            }
            .foregroundStyle(Tok.text)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .help(on ? j.title : "Show " + j.title)
        .accessibilityLabel("\(j.name)\(j.live ? " so far" : ""), \(L.money.f(j.total))")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "" : "Shows this month")
    }
}
