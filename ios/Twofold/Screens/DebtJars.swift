import SwiftUI

// Plan ahead › Debt & cards › Debt jars (Debt5Blend; folded Fold5Debt, upright Up5Debt).
// One steady debt payment; each debt is a jar, in the order they empty; when one empties its
// payment pours into the next jar, so the total stays the same. Play steps one month a second
// (2.3s when a jar empties and pours); with Reduce Motion, Play jumps to the debt-free month.
// Hold to pay steps one month. The numbers are the household's own (Ledger.allDebts, the
// strategy and the extra each month), worked out month by month as Ledger.debtPlan does.

// MARK: Model

/// One debt as a jar.
struct DebtJarItem: Identifiable {
    let id: String
    /// "Card ··0937", "Phone installments", "Car loan"
    let name: String
    /// Under the jar: "Card", "Phone", "Car"
    let short: String
    let icon: String
    /// What the jar held when full: what was borrowed (loans and plans), what's on a card today.
    let start: Double
    let apr: Double
    let min: Double
}

/// The plan month by month: Ledger.debtPlan's maths, keeping every month.
struct DebtJarPath {
    var months: Int
    var interest: Double
    /// debt id → the month it empties (1 = next month)
    var done: [String: Int]
    /// ids in payoff order
    var order: [String]
    /// hist[m]: what's left in each jar after m payments (hist[0] = today)
    var hist: [[String: Double]]
    /// pays[m]: what payment m + 1 puts into each debt
    var pays: [[String: Double]]

    static let limit = 720
    var stuck: Bool { months >= DebtJarPath.limit }
}

enum DebtJarSim {
    /// Month by month: interest = balance × APR / 12, the minimums, then the extra (and with
    /// `roll`, every freed-up minimum) to the first debt in order — the same as
    /// `Ledger.debtPlan()`. Without `roll` a freed payment simply stops. `keep` keeps the months.
    static func run(_ debts: [DebtLine], extra: Double, snowball: Bool, roll: Bool, keep: Bool) -> DebtJarPath {
        var ds = debts.map { (id: $0.id, b: $0.balance, apr: $0.apr, min: $0.min) }
        let order = ds.sorted { snowball ? $0.b < $1.b : $0.apr > $1.apr }.map { $0.id }
        var months = 0
        var interest = 0.0
        var done: [String: Int] = [:]
        var hist: [[String: Double]] = []
        var pays: [[String: Double]] = []
        func snapshot() -> [String: Double] {
            Dictionary(ds.map { ($0.id, Swift.max(0, $0.b)) }, uniquingKeysWith: { a, _ in a })
        }
        if keep { hist.append(snapshot()) }
        while ds.contains(where: { $0.b > 0.01 }) && months < DebtJarPath.limit {
            months += 1
            var pool = extra
            var paid: [String: Double] = [:]
            for i in ds.indices {
                if ds[i].b > 0.01 {
                    let int = ds[i].b * ds[i].apr / 1200
                    interest += int
                    ds[i].b += int
                    let p = Swift.min(ds[i].b, ds[i].min)
                    ds[i].b -= p
                    paid[ds[i].id, default: 0] += p
                    if roll { pool += ds[i].min - p }
                } else if roll {
                    pool += ds[i].min
                }
            }
            for id in order {
                guard pool > 0 else { break }
                if let i = ds.firstIndex(where: { $0.id == id }), ds[i].b > 0.01 {
                    let p = Swift.min(ds[i].b, pool)
                    ds[i].b -= p
                    pool -= p
                    paid[id, default: 0] += p
                }
            }
            for d in ds where d.b <= 0.01 && done[d.id] == nil { done[d.id] = months }
            if keep {
                hist.append(snapshot())
                pays.append(paid)
            }
        }
        return DebtJarPath(months: months, interest: interest, done: done, order: order, hist: hist, pays: pays)
    }

    /// The jars: each loan, each card installment plan and each card in the red.
    static func items(_ L: Ledger, _ lines: [DebtLine]) -> [DebtJarItem] {
        let cards = L.cards
        return lines.map { (line: DebtLine) -> DebtJarItem in
            if let d = L.debts.first(where: { $0.id == line.id }) {
                if Loans.isPlan(d) {
                    let ps = L.planState(d)
                    return DebtJarItem(id: line.id, name: DebtText.planTitle(d), short: d.name, icon: DebtText.planEmoji(d, L),
                                       start: Swift.max(line.balance, ps.st.principal), apr: line.apr, min: line.min)
                }
                let st = L.loanState(d)
                return DebtJarItem(id: line.id, name: d.name, short: DebtText.shortLoanName(d.name), icon: DebtText.loanEmoji(d),
                                   start: Swift.max(line.balance, st.principal), apr: line.apr, min: line.min)
            }
            if let a = cards.first(where: { $0.id == line.id }) {
                // Two cards with the same name: say whose ("Eman’s card").
                let twin = cards.contains { $0.id != a.id && $0.name.lowercased() == a.name.lowercased() }
                let owner: String = a.who == .joint ? "Joint " : L.name(a.who) + "’s "
                let short: String = twin ? owner + DebtText.lowerFirst(a.name) : a.name
                return DebtJarItem(id: line.id, name: DebtText.cardTitle(a, L, owner: twin), short: short, icon: "💳",
                                   start: line.balance, apr: line.apr, min: line.min)
            }
            return DebtJarItem(id: line.id, name: line.name, short: line.name, icon: "💰",
                               start: line.balance, apr: line.apr, min: line.min)
        }
    }
}

/// Everything the jars page shows, worked out once per render.
struct DebtJarModel {
    let L: Ledger
    let items: [DebtJarItem]
    /// The plan, freed payments pouring on.
    let P: DebtJarPath
    /// The same, but freed payments stop (for "If freed payments stopped …").
    let N: DebtJarPath
    /// Minimums plus the extra: the one steady payment.
    let total: Double
    let extra: Double
    /// The jars in the order they empty.
    let byEnd: [DebtJarItem]

    init(_ L: Ledger) {
        let lines = L.allDebts
        let snow = L.strategy == "snowball"
        let x = L.extraPayment
        let all = DebtJarSim.items(L, lines)
        let p = DebtJarSim.run(lines, extra: x, snowball: snow, roll: true, keep: true)
        let pos: [String: Int] = Dictionary(p.order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { a, _ in a })
        let sorted = all.sorted { (a: DebtJarItem, b: DebtJarItem) -> Bool in
            let ea = p.done[a.id] ?? Int.max, eb = p.done[b.id] ?? Int.max
            if ea != eb { return ea < eb }
            return (pos[a.id] ?? 0) < (pos[b.id] ?? 0)
        }
        self.L = L
        self.items = all
        self.P = p
        self.N = DebtJarSim.run(lines, extra: x, snowball: snow, roll: false, keep: false)
        self.total = lines.reduce(0.0) { $0 + $1.min } + x
        self.extra = x
        self.byEnd = sorted
    }

    func item(_ id: String) -> DebtJarItem? { items.first { $0.id == id } }

    /// "Nov 2028": the month after `k` payments.
    func when(_ k: Int) -> String { DateKit.monthLabel(DateKit.addMonths(L.calendarYm, k), short: true) }

    /// "January"
    func longMonth(_ k: Int) -> String { DateKit.monthName(DateKit.addMonths(L.calendarYm, k)) }

    func bal(_ id: String, _ k: Int) -> Double {
        guard !P.hist.isEmpty else { return 0 }
        return P.hist[Swift.min(Swift.max(0, k), P.hist.count - 1)][id] ?? 0
    }

    func left(_ k: Int) -> Double { items.reduce(0.0) { $0 + bal($1.id, k) } }

    func isEmpty(_ id: String, _ k: Int) -> Bool { (P.done[id] ?? Int.max) <= k }

    func level(_ j: DebtJarItem, _ k: Int) -> Double { j.start > 0.005 ? Money.pct(bal(j.id, k) / j.start) : 0 }

    func pays(_ k: Int) -> [String: Double] { k >= 0 && k < P.pays.count ? P.pays[k] : [:] }

    /// The jar a debt's payment pours into when it empties: the next in order still filling.
    func nextOf(_ id: String) -> DebtJarItem? {
        let e = P.done[id] ?? Int.max
        guard e != Int.max else { return nil }
        return P.order.first { (P.done[$0] ?? Int.max) > e }.flatMap { item($0) }
    }

    /// What pours on when a debt empties: its own minimum, and if the extra was going to it,
    /// the extra and every payment freed before it.
    func stream(_ id: String) -> Double {
        guard let j = item(id) else { return 0 }
        let e = P.done[id] ?? Int.max
        let target = P.order.first { (P.done[$0] ?? Int.max) >= e } == id
        guard target else { return j.min }
        let freed: Double = items.filter { (P.done[$0.id] ?? Int.max) < e }.reduce(0.0) { $0 + $1.min }
        return j.min + extra + freed
    }

    /// The jars that empty with payment `k`.
    func poursAt(_ k: Int) -> [DebtJarItem] { k > 0 ? byEnd.filter { P.done[$0.id] == k } : [] }
}

// MARK: Page

/// The Debt jars page. Open Duo: the header ("Plan ahead · Debt & cards", "Debt jars", All
/// debts) stays put; left, the one payment and the jars; right, the debt-free month, the next
/// payment with Hold to pay, and how it sits in the budget blend — or a picked jar. Folded and
/// upright: one column; a picked jar opens on its own with Back.
@MainActor
struct DebtJarsView: View {
    /// "All debts": back to the loans and cards.
    var onAllDebts: () -> Void
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    /// Payments shown as made (0 = today).
    @State private var month = 0
    @State private var playing = false
    @State private var sel: String?
    /// Goes up each time a month empties a jar: starts the tip, the glow and the pour.
    @State private var pourKey = 0
    @State private var player: Task<Void, Never>?
    @State private var rowWidth: CGFloat = 390

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        Group {
            if let L = store.ledger() {
                let m = DebtJarModel(L)
                if !wide, let id = sel, let j = m.item(id) {
                    jarPage(m, j)
                        .transition(.opacity)
                } else {
                    page(m)
                }
            } else {
                SplitPage(title: "Debt jars", cap: "Plan ahead · Debt & cards", route: .debtJars) {
                    EmptyView()
                } detail: {
                    EmptyView()
                }
            }
        }
        .onChange(of: planKey) { _, _ in
            // As on the board: a new extra (or order) starts the path again from today.
            stop()
            month = 0
        }
        .onDisappear { stop() }
    }

    private var planKey: String {
        guard let L = store.ledger() else { return "" }
        return "\(L.extraPayment)|\(L.strategy)"
    }

    private func page(_ m: DebtJarModel) -> some View {
        SplitPage(title: "Debt jars", cap: "Plan ahead · Debt & cards", route: .debtJars, spacing: 12) {
            GlowButton("All debts", height: 38, fontSize: 13, hPad: 14, action: onAllDebts)
                .accessibilityHint("Your loans and cards, one by one")
        } list: {
            if m.items.isEmpty {
                DebtNoteCard(emoji: "🫙", title: "No debts to empty",
                             text: "Nothing owed right now. Loans, cards and installment plans you add show here as jars.")
            } else {
                heroCard(m).rise(0)
                jarsCard(m).rise(1)
                Text("Your own debts, as the plan pays them. Tap a jar to open it. Play and Hold to pay move the jars only; log real payments in All debts. With Reduce Motion on, the jars change without moving.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6).padding(.top, 2)
            }
        } detail: {
            if !m.items.isEmpty {
                if wide, let id = sel, let j = m.item(id) {
                    jarDetail(m, j)
                    GlowButton("Back to all jars", height: 42, fontSize: 14, hPad: 18) {
                        withAnimation(Motion.pick(reduce, Motion.quick)) { sel = nil }
                    }
                } else {
                    overview(m)
                }
            }
        }
    }

    // MARK: One payment

    /// "One debt payment · with the bills" (".card" 16 × 18): the amount (32pt semibold) and
    /// "a month" (14pt soft), until when (13pt), "Extra on top" (14pt) with − and + (38pt glass).
    private func heroCard(_ m: DebtJarModel) -> some View {
        let L = m.L
        let stuck = m.P.stuck
        let note: String = stuck ? "The payments don’t cover the interest. Add a bit more each month."
            : "Comes off the top with the bills, the same every month until \(m.when(m.P.months))."
        return VStack(alignment: .leading, spacing: 0) {
            Cap("One debt payment · with the bills")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L.money.f(m.total)).font(.geist(32, .semibold)).tracking(em: -0.02, size: 32)
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .animation(Motion.pick(reduce), value: m.total)
                Text("a month").font(.geist(14)).foregroundStyle(Tok.sub)
            }
            .padding(.top, 8)
            Text(note).font(.geist(13)).foregroundStyle(stuck ? Tok.hot : Tok.sub2).lineSpacing(2.6)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            HStack(spacing: 8) {
                Text("Extra on top: \(L.money.f(m.extra))").font(.geist(14)).foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                GlowButton("−", height: 38, fontSize: 16, hPad: 16) { store.setExtra(Swift.max(0, m.extra - 250)) }
                    .accessibilityLabel("Less extra")
                GlowButton("+", height: 38, fontSize: 16, hPad: 16) { store.setExtra(m.extra + 250) }
                    .accessibilityLabel("More extra")
            }
            .padding(.top, 14)
        }
        .glassCard(vertical: 16, horizontal: 18)
    }

    // MARK: Jars

    /// "Debt jars · in the order they empty" (".card" 14 × 12) with what's left (12pt), the jars
    /// 34 below, the progress (6pt), the month's line (13pt) and Play / Back to today (40pt).
    private func jarsCard(_ m: DebtJarModel) -> some View {
        let L = m.L
        let k = Swift.min(month, m.P.months)
        let left = m.left(k)
        let start = m.left(0)
        let paid: Double = start > 0.005 ? 1 - left / start : 1
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Cap("Debt jars · in the order they empty")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text("\(L.money.f(left)) left").font(.geist(12)).foregroundStyle(Tok.sub)
                    .multilineTextAlignment(.trailing)
                    .contentTransition(.numericText())
                    .animation(reduce ? nil : Motion.settle, value: left)
            }
            .padding(.horizontal, 6)
            jarRow(m, k)
                .padding(.top, 34)
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.1))
                    GeometryReader { g in
                        Capsule()
                            .fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * Money.pct(paid))
                            .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: paid)
                    }
                }
                .frame(height: 6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Int((Money.pct(paid) * 100).rounded())) percent of the debt paid")
                caption(m, k)
                    .padding(.top, 10)
                controls(m, k)
                    .padding(.top, 12)
            }
            .padding(.horizontal, 6)
            .padding(.top, 8)
        }
        .glassCard(vertical: 14, horizontal: 12)
    }

    /// The jars side by side (".jrow"): each slot an equal share of the row (60pt at least,
    /// scrolling sideways when they don't fit); 42 × 58 jars, 60 × 80 when there's room
    /// (upright). Over them, the pours from each jar that empties to the next.
    private func jarRow(_ m: DebtJarModel, _ k: Int) -> some View {
        let jars = m.byEnd
        let n = CGFloat(Swift.max(jars.count, 1))
        let fit = rowWidth / n
        let big = fit >= 88
        let slotW: CGFloat = Swift.max(big ? 88 : 60, fit)
        let pours = m.poursAt(k)
        let targets = Set(pours.compactMap { m.nextOf($0.id)?.id })
        let tipping = Set(pours.map(\.id))
        let curves: [JarCurve] = pours.compactMap { (d: DebtJarItem) -> JarCurve? in
            guard let t = m.nextOf(d.id),
                  let a = jars.firstIndex(where: { $0.id == d.id }),
                  let b = jars.firstIndex(where: { $0.id == t.id }) else { return nil }
            return JarCurve(from: a, to: b)
        }
        let row = HStack(alignment: .top, spacing: 0) {
            ForEach(jars) { j in
                jarSlot(m, j, k, width: slotW, big: big, tip: tipping.contains(j.id), gain: targets.contains(j.id))
            }
        }
        .overlay(alignment: .topLeading) {
            JarPours(curves: curves, slotW: slotW, key: pourKey, still: reduce)
                .frame(width: slotW * CGFloat(jars.count), height: 40)
                .offset(y: -32)
                .allowsHitTesting(false)
        }
        return ScrollView(.horizontal) { row }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .scrollDisabled(slotW * CGFloat(jars.count) <= rowWidth + 0.5)
            .background {
                GeometryReader { g in
                    Color.clear
                        .onAppear { rowWidth = g.size.width }
                        .onChange(of: g.size.width) { _, w in rowWidth = w }
                }
            }
    }

    /// One jar (".jslot"): the jar, 3 below it the short name (12pt) and when it empties (11pt
    /// soft; "Empty" in mint). The picked jar has the 1.5pt ring (14pt corners).
    private func jarSlot(_ m: DebtJarModel, _ j: DebtJarItem, _ k: Int, width: CGFloat, big: Bool, tip: Bool, gain: Bool) -> some View {
        let L = m.L
        let b = m.bal(j.id, k)
        let empty = m.isEmpty(j.id, k)
        let date: String = empty ? "Empty" : m.P.done[j.id].map { m.when($0) } ?? "Not yet"
        let on = sel == j.id
        return Button { pickJar(j.id) } label: {
            VStack(spacing: 5) {
                DebtJarShape(level: m.level(j, k), width: big ? 60 : 42, height: big ? 80 : 58, top: 12, bottom: 16)
                    .modifier(JarMove(key: pourKey, tip: tip, gain: gain, still: reduce))
                    .padding(.bottom, 3)
                Text(j.short).font(.geist(12)).foregroundStyle(Tok.text)
                    .multilineTextAlignment(.center).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(date).font(.geist(11, empty ? .semibold : .regular)).foregroundStyle(empty ? Tok.cap : Tok.sub)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.top, 4).padding(.bottom, 6)
            .frame(width: width, alignment: .top)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 14, style: .circular).strokeBorder(Tok.text, lineWidth: 1.5)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .circular))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(j.name + ", " + (empty ? "empty" : "\(L.money.f(b)) left, empties \(date)"))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
    }

    /// "Today, Dec 2026 · Press Play …" (13pt, the month semibold), at least two lines high.
    private func caption(_ m: DebtJarModel, _ k: Int) -> some View {
        let L = m.L
        let when: String
        let text: String
        if k == 0 {
            when = "Today, \(m.when(0))"
            if m.P.stuck {
                text = "The payments don’t cover the interest, so the jars never empty. Add a bit more each month."
            } else {
                let n = m.P.months
                text = "Press Play to watch the next \(n) payment" + (n == 1 ? "" : "s") + " empty the jars."
            }
        } else if k >= m.P.months {
            when = m.when(k)
            text = "Every jar is empty. Your \(L.money.f(m.total)) a month is yours again."
        } else {
            when = m.when(k)
            let pours = m.poursAt(k)
            if pours.isEmpty {
                text = "\(L.money.f(m.left(k))) left in the jars."
            } else {
                text = pours.map { (d: DebtJarItem) -> String in
                    if let t = m.nextOf(d.id) {
                        return "\(d.name) is empty. Its \(L.money.f(m.stream(d.id))) now pours into \(t.name)."
                    }
                    return "\(d.name) is empty."
                }.joined(separator: " ")
            }
        }
        return (Text(when).font(.geist(13, .semibold)) + Text(" · " + text).font(.geist(13)))
            .foregroundStyle(Tok.text)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 38, alignment: .topLeading)
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func controls(_ m: DebtJarModel, _ k: Int) -> some View {
        if !m.P.stuck {
            let label: String = playing ? "Pause" : k >= m.P.months ? "Play again" : k > 0 ? "Keep playing" : "Play the path"
            HStack(spacing: 8) {
                GlowButton(label, height: 40, fontSize: 14, hPad: 16) { play() }
                    .accessibilityAddTraits(playing ? .isSelected : [])
                if k > 0 {
                    GlowButton("Back to today", height: 40, fontSize: 14, hPad: 16) { reset() }
                }
            }
        }
    }

    // MARK: Overview (right)

    @ViewBuilder
    private func overview(_ m: DebtJarModel) -> some View {
        let L = m.L
        let k = Swift.min(month, m.P.months)
        let np = m.pays(k)
        let sum: Double = np.values.reduce(0.0, +)
        freeCard(m)
        if k < m.P.months && !m.P.stuck {
            nextCard(m, k, np: np, sum: sum)
            // ".gg.hold" 48pt, 14 below.
            HoldButton("Hold to pay \(m.longMonth(k + 1)) · \(L.money.f(sum))", doneTitle: "Paid", done: false,
                       kind: .glass, full: true, voiceLabel: "Pay \(m.longMonth(k + 1)) on the jars",
                       height: 48, fontSize: 16,
                       onConfirm: { stepOne() })
                .padding(.bottom, 2)
        }
        blendCard(m)
    }

    /// "Debt-free" (".card" 16 × 18): the month (30pt semibold), "23 payments · AED 4,349
    /// interest in all" (13pt), and what it would be if freed payments stopped (13pt soft).
    private func freeCard(_ m: DebtJarModel) -> some View {
        let L = m.L
        let P = m.P, N = m.N
        let n = P.months
        let sub: String = P.stuck ? "The payments don’t cover the interest."
            : "\(n) payment" + (n == 1 ? "" : "s") + " · \(L.money.f(P.interest)) interest in all"
        var alt: String? = nil
        if !P.stuck {
            if N.stuck {
                alt = "If freed payments stopped instead of pouring on, it would never be paid off."
            } else if N.months > P.months {
                alt = "If freed payments stopped instead of pouring on, it would be \(m.when(N.months)) and \(L.money.f(Swift.max(0, N.interest - P.interest))) more interest."
            }
        }
        let note = alt
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Debt-free")
            Text(P.stuck ? "Not at this rate" : m.when(n)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30)
                .foregroundStyle(P.stuck ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(Motion.pick(reduce), value: n)
                .padding(.top, 6)
            Text(sub).font(.geist(13)).foregroundStyle(Tok.sub2).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            if let note {
                Text(note).font(.geist(13)).foregroundStyle(Tok.sub).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
        }
        .glassCard(vertical: 16, horizontal: 18)
    }

    /// "Next payment · January · AED 4,360" (".card" 14 18 6): a row per debt it pays, in order:
    /// the tile, the name, "AED 160 + AED 500 on top" (the amount in mint) or its rate.
    private func nextCard(_ m: DebtJarModel, _ k: Int, np: [String: Double], sum: Double) -> some View {
        let L = m.L
        let ids: [String] = m.P.order.filter { (np[$0] ?? 0) > 0.5 }
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Next payment · \(m.longMonth(k + 1)) · \(L.money.f(sum))")
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(ids.enumerated()), id: \.element) { i, id in
                    if let j = m.item(id) {
                        let a = np[id] ?? 0
                        let base = Swift.min(j.min, a)
                        let top = a - base
                        ListRow(title: j.name,
                                sub: top > 1 ? "\(L.money.f(base)) + \(L.money.f(top)) on top" : DebtText.aprLine(j.apr),
                                first: i == 0) {
                            IconTile(icon: j.icon)
                        } trailing: {
                            Text(L.money.num(a)).font(.geist(15)).foregroundStyle(top > 1 ? Tok.cap : Tok.text)
                                .lineLimit(1).fixedSize()
                        }
                    }
                }
            }
            .padding(.top, 8)
        }
        .padding(.top, 14).padding(.horizontal, 18).padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground() }
    }

    /// "With the budget blend" (".card" 14 × 18, 14pt text).
    private func blendCard(_ m: DebtJarModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Cap("With the budget blend")
            Text("The \(m.L.money.f(m.total)) comes off the top on payday with the bills, before the spending jars. It stays the same when a debt ends, so the budget never changes.")
                .font(.geist(14)).foregroundStyle(Tok.text).lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .glassCard(vertical: 14, horizontal: 18)
    }

    // MARK: A jar

    /// A picked jar: its big jar (84 × 108) beside the name (17pt), "Still in the jar" and what's
    /// in it (30pt), what it held at the start; four facts; then what happens when it's empty.
    @ViewBuilder
    private func jarDetail(_ m: DebtJarModel, _ j: DebtJarItem) -> some View {
        let L = m.L
        let k = Swift.min(month, m.P.months)
        let b = m.bal(j.id, k)
        let e = m.P.done[j.id]
        let pn = m.pays(k)[j.id] ?? 0
        let empties: String = e.map { m.when($0) } ?? "Not at this rate"
        let facts: [(String, String)] = [
            ("Pours in next", b > 0.01 ? L.money.f(pn) : "Nothing, it’s empty"),
            ("Empties", empties),
            ("Rate", DebtText.aprLine(j.apr)),
            ("Paid off", L.money.f(Swift.max(0, j.start - b))),
        ]
        let nextText: String = {
            guard let e else { return "At this rate it doesn’t empty. Add a bit more each month." }
            if let nx = m.nextOf(j.id) {
                return "When it empties in \(m.when(e)), its \(L.money.f(m.stream(j.id))) pours into \(nx.name), so that jar empties faster. The total stays \(L.money.f(m.total)) a month."
            }
            return "The last jar. When it empties in \(m.when(e)), \(L.money.f(m.total)) a month is yours again."
        }()
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 18) {
                DebtJarShape(level: m.level(j, k), width: 84, height: 108, top: 18, bottom: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(j.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                    Text(k > 0 ? "In the jar in \(m.when(k))" : "Still in the jar").font(.geist(13)).foregroundStyle(Tok.sub2)
                        .padding(.top, 10)
                    Text(L.money.f(b)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text("of \(L.money.f(j.start)) at the start").font(.geist(12)).foregroundStyle(Tok.sub)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(0..<2, id: \.self) { r in
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(0..<2, id: \.self) { c in
                            let f = facts[r * 2 + c]
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.0).font(.geist(12)).foregroundStyle(Tok.sub)
                                Text(f.1).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .padding(.top, 16)
        }
        .glassCard()
        VStack(alignment: .leading, spacing: 0) {
            Cap("When it’s empty")
            Text(nextText).font(.geist(14)).foregroundStyle(Tok.text).lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .glassCard()
    }

    /// Folded / upright: a picked jar on its own (Fold5Debt / Up5Debt): Back, "Debt jars" over
    /// the jar's name (24pt), then its two cards 12 apart.
    private func jarPage(_ m: DebtJarModel, _ j: DebtJarItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    Button {
                        withAnimation(Motion.pick(reduce)) { sel = nil }
                    } label: {
                        LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                            .foregroundStyle(Tok.text)
                            .frame(width: 50, height: 50)
                            .navGlass(radius: 25)
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle(scale: 0.94))
                    .accessibilityLabel("Back to Debt jars")
                    PageTitle(cap: "Debt jars", title: j.name)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.bottom, 14)
                VStack(alignment: .leading, spacing: 12) { jarDetail(m, j) }
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Play, hold, pick

    private func pickJar(_ id: String) {
        stop()
        withAnimation(Motion.pick(reduce, Motion.quick)) { sel = sel == id ? nil : id }
    }

    private func stop() {
        player?.cancel()
        player = nil
        playing = false
    }

    private func reset() {
        stop()
        setMonth(0)
    }

    /// Hold to pay: one month on.
    private func stepOne() {
        stop()
        guard let L = store.ledger() else { return }
        let m = DebtJarModel(L)
        setMonth(Swift.min(m.P.months, month + 1), m)
    }

    /// Shows `v` payments made; when that empties a jar, starts its tip and pour.
    private func setMonth(_ v: Int, _ m: DebtJarModel? = nil) {
        if reduce {
            month = v
        } else {
            withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7)) { month = v }
        }
        if let m, !m.poursAt(v).isEmpty { pourKey += 1 }
    }

    /// Play: one month a second, 2.3s when a jar empties and pours, until the debt-free month.
    /// Again pauses. With Reduce Motion it goes straight to the debt-free month.
    private func play() {
        guard let L = store.ledger() else { return }
        let m = DebtJarModel(L)
        if playing { stop(); return }
        player?.cancel()
        sel = nil
        if reduce {
            setMonth(m.P.months, m)
            return
        }
        if month >= m.P.months { setMonth(0) }
        playing = true
        player = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            while !Task.isCancelled && playing {
                guard let L2 = store.ledger() else { break }
                let m2 = DebtJarModel(L2)
                let next = month + 1
                if next >= m2.P.months {
                    setMonth(m2.P.months, m2)
                    playing = false
                    break
                }
                setMonth(next, m2)
                let pour = !m2.poursAt(next).isEmpty
                try? await Task.sleep(for: .milliseconds(pour ? 2300 : 1000))
            }
        }
    }
}

// MARK: Drawing

/// A jar (".jar"): rounded more at the bottom, faint glass inside a 1.5pt line, the coral
/// liquid (#F5B7A0 → #EE8F86) to its level, and a light streak down the left.
struct DebtJarShape: View {
    var level: Double
    var width: CGFloat
    var height: CGFloat
    var top: CGFloat
    var bottom: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                           bottomTrailingRadius: bottom, topTrailingRadius: top, style: .circular)
        ZStack(alignment: .bottom) {
            shape.fill(Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.04, paper: 0.5))
            Rectangle()
                .fill(LinearGradient(colors: [Color(hex: 0xF5B7A0), Color(hex: 0xEE8F86)], startPoint: .top, endPoint: .bottom))
                .frame(height: height * Money.pct(level))
                .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.7), value: level)
            // ::after: left 18%, top 8%, 12% wide, 60% high, white .22.
            RoundedRectangle(cornerRadius: 8, style: .circular)
                .fill(Color.white.opacity(0.22))
                .frame(width: width * 0.12, height: height * 0.6)
                .position(x: width * 0.24, y: height * 0.38)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.stroke(Color.dyn(0xFFFFFF, 0x16201B, night: 0.3, paper: 0.28), lineWidth: 1.5).padding(0.75))
        .accessibilityHidden(true)
    }
}

/// When a jar empties it tips (12° about its bottom right, 1.5s) and the jar it pours into
/// glows coral (2.1s). Reduce Motion: neither.
private struct JarMove: ViewModifier {
    var key: Int
    var tip: Bool
    var gain: Bool
    var still: Bool

    func body(content: Content) -> some View {
        let tipOn = tip && !still
        let glowOn = gain && !still
        content
            .keyframeAnimator(initialValue: 1.0, trigger: key) { view, t in
                view
                    .background {
                        if glowOn {
                            RoundedRectangle(cornerRadius: 16, style: .circular)
                                .fill(Color(hex: 0xEE8F86).opacity(0.55 * JarMotion.glow(t)))
                                .padding(-3)
                                .blur(radius: 11)
                        }
                    }
                    .rotationEffect(.degrees(tipOn ? JarMotion.tip(t) : 0), anchor: UnitPoint(x: 0.85, y: 1))
            } keyframes: { _ in
                KeyframeTrack(\.self) {
                    MoveKeyframe(0.0)
                    LinearKeyframe(1.0, duration: 2.1)
                }
            }
    }
}

struct JarCurve {
    let from: Int
    let to: Int
}

/// The pours (".pp"): a dashed coral arc (3pt, 5 on 7) from the jar that emptied to the next,
/// fading in, running along and fading out over 2.1s. Reduce Motion: drawn still at 85%.
private struct JarPours: View {
    var curves: [JarCurve]
    var slotW: CGFloat
    var key: Int
    var still: Bool

    var body: some View {
        if still {
            JarPourCurves(curves: curves, slotW: slotW, t: 0, still: true)
        } else {
            Color.clear
                .keyframeAnimator(initialValue: 1.0, trigger: key) { view, t in
                    view.overlay { JarPourCurves(curves: curves, slotW: slotW, t: t, still: false) }
                } keyframes: { _ in
                    KeyframeTrack(\.self) {
                        MoveKeyframe(0.0)
                        LinearKeyframe(1.0, duration: 2.1, timingCurve: .easeInOut)
                    }
                }
        }
    }
}

private struct JarPourCurves: View {
    var curves: [JarCurve]
    var slotW: CGFloat
    var t: Double
    var still: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let color: Color = scheme == .light ? Color(hex: 0xD9695F) : Color(hex: 0xEE8F86)
        let alpha: Double = still ? 0.85 : JarMotion.pourOpacity(t)
        let phase: CGFloat = still ? 0 : CGFloat(-72 * t)
        Canvas { ctx, _ in
            // The row's top is 32pt down; the board's arc rises 8 + (span / 12) units, 22 at most.
            let base: CGFloat = 32
            for c in curves {
                let a = (CGFloat(c.from) + 0.5) * slotW + 0.12 * slotW
                let b = (CGFloat(c.to) + 0.5) * slotW - 0.12 * slotW
                let units = (b - a) / slotW * 100
                let rise = Swift.min(22, 8 + units / 12)
                var p = Path()
                p.move(to: CGPoint(x: a, y: base))
                p.addQuadCurve(to: CGPoint(x: b, y: base), control: CGPoint(x: (a + b) / 2, y: base - rise - 6))
                ctx.stroke(p, with: .color(color.opacity(alpha)),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [5, 7], dashPhase: phase))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The jars' motion curves, as Debt5Blend's keyframes (t runs 0 → 1 over 2.1s).
enum JarMotion {
    private static func ease(_ x: Double) -> Double {
        let c = Swift.min(1, Swift.max(0, x))
        return c * c * (3 - 2 * c)
    }

    /// djTip: 0° → 12° by 40%, held to 60%, back by 100%, over the first 1.5s.
    static func tip(_ t: Double) -> Double {
        let s = Swift.min(1, t * 2.1 / 1.5)
        if s < 0.4 { return 12 * ease(s / 0.4) }
        if s < 0.6 { return 12 }
        return 12 * (1 - ease((s - 0.6) / 0.4))
    }

    /// djGain: up to full at 50%, back to nothing.
    static func glow(_ t: Double) -> Double {
        t < 0.5 ? ease(t / 0.5) : 1 - ease((t - 0.5) / 0.5)
    }

    /// djPour: in by 15%, held to 75%, out by 100%.
    static func pourOpacity(_ t: Double) -> Double {
        if t < 0.15 { return t / 0.15 }
        if t < 0.75 { return 1 }
        return Swift.max(0, (1 - t) / 0.25)
    }
}
