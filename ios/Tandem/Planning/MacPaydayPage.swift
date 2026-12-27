import SwiftUI

/// Budget › Payday (board MacPayday): the month's pay as a coin to pour into the jars Budget
/// plans (`PaydayPlan` from Budget's own numbers, `MacBKPayday.input`, so the left over is
/// Budget's bill buffer), as on the iPhone's PaydayScreens.
/// - Left: the coin with what's still to split inside the ring of jars (a slice each, faded
///   once poured, then the left over), the payday and who was paid, what's in the jars.
/// - Middle: the jars, 2 across. Click one to fill it (or take it back out); drag the coin onto
///   one; click the coin (or Return on it) to fill the next one.
/// - Right: the left over (Extra to debt, Studio cheque or Keep it), what to do at the bank
///   (ticked off here; nothing moves money), and Hold to split it all (or pour the rest; Return
///   works too).
/// - Short (the jars take more than came in): the frowning coin with what came in and what the
///   jars take, "Tap a jar to trim it" (− takes up to 100 off, for this month only; bills, rents
///   and debts are locked), "Take 320 from Other", and Put it back while nothing is poured.
/// Nothing here moves money: pouring records the month's plan (Model/Payday.swift). The rent
/// jar's pour is its set-aside for the month (`rentIn`), and the left over going to the studio
/// puts it away for the next studio cheque.
@MainActor
struct MacPaydayPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The coin's drag: how far it has moved (nil: not dragging).
    @State private var drag: CGSize?
    /// The jar under the dragged coin.
    @State private var over: PaydayJarKind?
    @State private var jarFrames: [PaydayJarKind: CGRect] = [:]
    @State private var coinFrame: CGRect = .zero
    /// Hold to split: the jars filling one after another.
    @State private var pourTask: Task<Void, Never>?

    private static let space = NamedCoordinateSpace.named("macpayday")

    var body: some View {
        if let L = store.ledger() {
            let n = MacBKPayday.now(L)
            let hasPay = Payday.hasPay(L.household)
            MacScreen(glow: hasPay && n.short ? PageGlow.payShort : PageGlow.payOnTrack, minHeight: 600) {
                if hasPay { pill(L, n) }
            } content: {
                MacBKNarrow { narrow in
                    if hasPay {
                        page(L, n, narrow: narrow)
                    } else {
                        setupCard
                            .frame(maxWidth: 560)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .onDisappear { pourTask?.cancel() }
        }
    }

    private func page(_ L: Ledger, _ n: MacBKPayday.Now, narrow: Bool) -> some View {
        let cols: [MacCol] = narrow ? [.fixed(236), .flex(1, min: 260), .fixed(226)]
                                    : [.flex(1, min: 320), .flex(1.16), .fixed(264)]
        return MacColumns(cols, spacing: narrow ? 12 : MacScreenMetrics.gap) {
            VStack(spacing: 12) {
                if n.short {
                    shortCard(L, n, narrow: narrow)
                } else {
                    coinBlock(L, n)
                    under(L, n)
                }
            }
            .frame(maxHeight: .infinity)
            .rise(0)
            jarSection(L, n, narrow: narrow).rise(1)
            MacBKFitScroll {
                VStack(spacing: 14) {
                    if n.plan.jars.isEmpty {
                        emptyCard
                    } else if n.short {
                        takeBlock(L, n)
                    } else {
                        leftCard(L, n)
                        bankCard(L, n)
                        if !n.done {
                            holdBlock(L, n)
                        } else if n.allSet {
                            MacBKPill(text: "✓ Every jar is filled", kind: .ok).frame(maxWidth: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .rise(2)
        }
        .coordinateSpace(MacPaydayPage.space)
        .onPreferenceChange(MacBKJarFrames.self) { v in jarFrames = v }
        .onPreferenceChange(MacBKCoinFrame.self) { v in coinFrame = v }
        .overlay(alignment: .topLeading) {
            if let d = drag { ghost(L, n, d) }
        }
    }

    // MARK: Toolbar

    /// "💰 It’s in" ("It all fits" once a trim made it fit), "4 of 8", "✓ All set"; "Short by 320".
    private func pill(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        let total = n.plan.jars.count
        let count = n.plan.count(n.poured)
        let trimmed: Bool = n.plan.cutTotal >= 0.5
        if n.short {
            return MacBKPill(text: "Short by \(L.money.num(n.plan.short))", kind: .warn,
                             say: "Short by \(L.money.f(n.plan.short)): the jars take more than came in")
        }
        if n.allSet { return MacBKPill(text: "✓ All set", kind: .ok, say: "All set") }
        if count > 0 { return MacBKPill(text: "\(count) of \(total)", kind: .ok, say: "\(count) of \(total) jars filled") }
        return MacBKPill(text: trimmed ? "It all fits" : "💰 It’s in", kind: .ok,
                         say: trimmed ? "It all fits: the pay covers every jar" : "Your pay is in")
    }

    // MARK: The coin

    /// The coin inside the ring, as big as the column allows (at most 410).
    private func coinBlock(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        GeometryReader { g in
            let box: CGFloat = max(120, min(410, g.size.width, g.size.height))
            ZStack {
                MacBKRing(arcs: n.plan.arcs(), poured: n.poured, size: box, label: ringLabel(L, n))
                coin(L, n, box: box)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 410)
    }

    private func coin(_ L: Ledger, _ n: MacBKPayday.Now, box: CGFloat) -> some View {
        let r = Payday.coinScale(toSplit: n.toSplit, income: n.plan.income)
        let d: CGFloat = box * 0.73 * CGFloat(r)
        let canPour: Bool = !n.done
        return MacBKCoin(size: d, amount: L.money.num(n.toSplit), happy: n.done)
            .opacity(drag == nil ? 1 : 0.02)
            .background {
                GeometryReader { g in
                    Color.clear.preference(key: MacBKCoinFrame.self, value: g.frame(in: MacPaydayPage.space))
                }
            }
            .modifier(MacBKFloat(on: !reduce && canPour && drag == nil))
            .contentShape(Circle())
            .onTapGesture { pourNext(n) }
            .highPriorityGesture(dragGesture(n), including: canPour ? .all : .subviews)
            .focusable(canPour, interactions: .activate)
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                guard canPour else { return .ignored }
                pourNext(n)
                return .handled
            }
            .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5), value: d)
            .help(canPour ? "Click to fill the next jar, or drag the coin onto a jar" : "")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(coinLabel(L, n))
            .accessibilityHint(coinHint(n))
            .accessibilityAddTraits(canPour ? .isButton : [])
            .accessibilityAction { pourNext(n) }
    }

    private func dragGesture(_ n: MacBKPayday.Now) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: MacPaydayPage.space)
            .onChanged { (v: DragGesture.Value) in
                drag = v.translation
                let hit: PaydayJarKind? = jarAt(v.location)
                if hit != over { MacMotion.run(reduce, Motion.bounce) { over = hit } }
            }
            .onEnded { (v: DragGesture.Value) in
                let hit: PaydayJarKind? = jarAt(v.location)
                drag = nil
                over = nil
                if let k = hit, !n.poured.contains(k), n.plan.has(k) { pour(k, n) }
            }
    }

    private func jarAt(_ p: CGPoint) -> PaydayJarKind? {
        for (k, r) in jarFrames where r.contains(p) { return k }
        return nil
    }

    /// The coin following the pointer, over the columns.
    private func ghost(_ L: Ledger, _ n: MacBKPayday.Now, _ d: CGSize) -> some View {
        MacBKCoin(size: coinFrame.width, amount: L.money.num(n.toSplit), happy: n.done, lifted: true)
            .position(x: coinFrame.midX + d.width, y: coinFrame.midY + d.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The payday ("Fri, Dec 25") and who was paid; what's in the jars.
    private func under(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        let m = L.money
        let inJars: Double = n.plan.inJars(n.poured)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Payday.dayTitle(n.payday)).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21).monospacedDigit()
                Text(Payday.paidLine(L.household) + ", " + m.num(n.plan.income)).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(m.num(inJars)).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21).monospacedDigit()
                    .contentTransition(.numericText())
                Text("in the jars").font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(m.f(inJars)) in the jars")
        }
        .foregroundStyle(Tok.text)
        .frame(maxWidth: 410)
        .macAnimation(Motion.tint, value: inJars)
    }

    /// While the pay is short: the coin frowning, what came in and what the jars take, and the
    /// bar (lime to cyan up to what came in, striped past it).
    private func shortCard(_ L: Ledger, _ n: MacBKPayday.Now, narrow: Bool) -> some View {
        let m = L.money
        let income: Double = n.plan.income
        let need: Double = n.plan.planned
        let frac: Double = need > 0 ? max(0, min(0.94, income / need)) : 1
        let d: CGFloat = narrow ? 150 : 230
        return VStack(spacing: 0) {
            MacBKCoin(size: d, amount: "", happy: false, short: true)
                .modifier(MacBKFloat(on: !reduce))
                .frame(height: d + 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Short by \(m.f(n.plan.short))")
                .accessibilityAddTraits(.isImage)
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Text("In").font(.geist(14)).foregroundStyle(Tok.sub)
                        Text(m.num(income)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        Text("Jars").font(.geist(14)).foregroundStyle(Tok.sub)
                        Text(m.num(need)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                            .contentTransition(.numericText())
                    }
                }
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.8)
                MacBKShortBar(fraction: frac)
                    .macAnimation(Motion.tint, value: frac)
            }
            .padding(.top, 14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(m.f(income)) came in, the jars need \(m.f(need))")
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background { GlassCardBackground(radius: 24) }
        .frame(maxHeight: .infinity)
    }

    private var setupCard: some View {
        EmptyState(icon: "💰", title: "Set your pay",
                   text: "Add your monthly pay and the day it comes in. On that day your pay pours into the jars Budget plans.",
                   action: (label: "Set your pay", run: { router.open(.item(.income, who: store.me, id: nil)) }))
            .glassCard(padding: 24, radius: 24)
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Cap("Nothing to pour yet")
            Text("Give your bills and budget limits a place on Budget, and they show here as jars.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    // MARK: Jars

    /// The jars, 2 across in a card; while short, under "Tap a jar to trim it", with Put it back.
    private func jarSection(_ L: Ledger, _ n: MacBKPayday.Now, narrow: Bool) -> some View {
        let rows: Int = (n.plan.jars.count + 1) / 2
        return VStack(alignment: .leading, spacing: 0) {
            if n.short {
                Cap("Tap a jar to trim it").padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 4)
            }
            VStack(spacing: 4) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 6) {
                        ForEach(0..<2, id: \.self) { c in
                            let i = r * 2 + c
                            if i < n.plan.jars.count {
                                jarCell(L, n, n.plan.jars[i], narrow: narrow)
                            } else {
                                Color.clear.frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Jars")
            trimLine(L, n)
        }
        .padding(.vertical, 10).padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// "320 taken off this month · Put it back", only while nothing is poured.
    @ViewBuilder
    private func trimLine(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        let m = L.money
        let total: Double = n.plan.cutTotal
        if total >= 0.5 && n.plan.count(n.poured) == 0 {
            Button {
                store.removeHouseholdFields(["paydayLog.\(n.key).trim"])
            } label: {
                HStack(spacing: 6) {
                    Text("\(m.num(total)) taken off this month").font(.geist(13)).foregroundStyle(Tok.sub)
                    Text("Put it back").font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(m.f(total)) taken off the jars this month")
            .accessibilityHint("Puts it back. Budget's limits never changed.")
            .accessibilityAddTraits(.isButton)
        }
    }

    private func jarCell(_ L: Ledger, _ n: MacBKPayday.Now, _ j: PaydayJar, narrow: Bool) -> some View {
        let m = L.money
        let filled: Bool = n.poured.contains(j.kind)
        let isOver: Bool = over == j.kind
        let step: Double = n.plan.trimStep(j.kind)
        let whole: Double = j.amount + n.plan.cut(j.kind)
        let level: Double = n.short ? (whole >= 0.5 ? 0.88 * j.amount / whole : 0) : (filled ? 0.86 : 0)
        let jw: CGFloat = narrow ? 70 : 92
        return Button {
            if n.short {
                if step > 0 { trim(j.kind, step, n) }
            } else if filled {
                takeOut(j.kind, L, n)
            } else {
                pour(j.kind, n)
            }
        } label: {
            HStack(spacing: narrow ? 9 : 12) {
                MacBKGlassJar(level: level, hue: MacBKPayInk.hue(j.kind), emoji: j.kind.emoji, picked: isOver, minLiquid: false)
                    .frame(width: jw, height: jw * 112 / 92)
                    .overlay(alignment: .topTrailing) { badge(n, j, filled: filled, step: step) }
                    .scaleEffect(isOver && !reduce ? 1.08 : 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.num(j.amount)).font(.geist(narrow ? 18 : 21, .semibold)).tracking(em: -0.02, size: 21)
                        .monospacedDigit()
                        .foregroundStyle(Tok.text)
                        .contentTransition(.numericText())
                    Text(jarName(j.kind)).font(.geist(13)).foregroundStyle(Tok.text)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.press)
        .macHover(radius: 20, inset: 0)
        .background {
            GeometryReader { g in
                Color.clear.preference(key: MacBKJarFrames.self, value: [j.kind: g.frame(in: MacPaydayPage.space)])
            }
        }
        .help(jarHint(L, n, j, filled: filled))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(jarLabel(L, n, j, filled: filled))
        .accessibilityHint(jarHint(L, n, j, filled: filled))
        .accessibilityAddTraits(filled ? [.isButton, .isSelected] : .isButton)
    }

    /// The board's names under each jar.
    private func jarName(_ k: PaydayJarKind) -> String {
        switch k {
        case .parents: return "Parents’ rent"
        case .pocket: return "Pockets"
        default: return k.name
        }
    }

    /// ✓ once poured; while short − (it can be trimmed) or 🔒 (bills, rents and debts).
    @ViewBuilder
    private func badge(_ n: MacBKPayday.Now, _ j: PaydayJar, filled: Bool, step: Double) -> some View {
        if n.short {
            if j.kind.locked {
                Text("🔒").font(.system(size: 11))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(MacBKInk.page))
                    .overlay(Circle().strokeBorder(MacBKInk.line, lineWidth: 1.5))
                    .offset(x: 6, y: -2)
            } else if step > 0 {
                Text("−").font(.geist(18, .semibold)).foregroundStyle(MacBKInk.warnText)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(LinearGradient(colors: [MacBKInk.warnA, MacBKInk.warnB], startPoint: .top, endPoint: .bottom)))
                    .offset(x: 7, y: -4)
            }
        } else if filled {
            MacBKTick(size: 22).offset(x: 6, y: 2).macTransition(.opacity)
        }
    }

    private func jarLabel(_ L: Ledger, _ n: MacBKPayday.Now, _ j: PaydayJar, filled: Bool) -> String {
        let m = L.money
        let cut: Double = n.plan.cut(j.kind)
        var out: String = "\(jarName(j.kind)), \(m.f(j.amount))"
        if cut >= 0.5 { out += ", \(m.f(cut)) taken off this month" }
        out += filled ? ", filled" : ", empty"
        if n.short && j.kind.locked { out += ", stays whole" }
        return out
    }

    private func jarHint(_ L: Ledger, _ n: MacBKPayday.Now, _ j: PaydayJar, filled: Bool) -> String {
        if n.short {
            let step: Double = n.plan.trimStep(j.kind)
            if j.kind.locked { return "Bills, rents and debts stay whole" }
            return step > 0 ? "Takes \(L.money.f(step)) off, for this month only" : ""
        }
        return filled ? "Takes it back out" : "Fills it"
    }

    // MARK: Right

    /// Hold to split it all (or pour the rest), and "or drag the coin onto a jar".
    private func holdBlock(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        let started: Bool = n.plan.count(n.poured) > 0
        let title: String = started ? "Hold to pour the rest" : "Hold to split it all"
        return VStack(spacing: 10) {
            HoldButton(title, doneTitle: title, done: false, kind: .primary, full: true,
                       voiceLabel: "Fill every jar as usual", height: 50, fontSize: 15, weight: .semibold) {
                pourAll(n)
            }
            .help("Hold, or press Return, to fill every jar still empty")
            Text("or drag the coin onto a jar").font(.geist(13)).foregroundStyle(Tok.sub)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        }
    }

    /// While short: "Take 320 from Other" (or "Take 200 from Other and 120 from Weekly") and
    /// "Bills, rents and debts stay whole". When the locked jars alone take more than came in,
    /// trimming can't fix it: a line says so instead.
    @ViewBuilder
    private func takeBlock(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        let m = L.money
        let takes: [PaydayTake] = n.plan.cover()
        if takes.isEmpty {
            Text("Bills, rents and debts stay whole, and they alone take more than came in. Lower one on Budget to make it fit.")
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(18)
                .background { GlassCardBackground(radius: 24) }
        } else {
            let line: String = Payday.takeLine(takes) { (v: Double) -> String in m.num(v) }
            VStack(spacing: 8) {
                GlowButton(line, kind: .primary, full: true, height: 50, fontSize: 15) { take(takes, n) }
                    .help("For this month only. Budget's limits stay as they are.")
                    .accessibilityHint("For this month only. Budget's limits stay as they are.")
                Text("Bills, rents and debts stay whole").font(.geist(13)).foregroundStyle(Tok.sub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// "LEFT OVER · 5,513" and where it can go.
    private func leftCard(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        let m = L.money
        let left: Double = max(0, n.plan.leftOver)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Cap("Left over")
                Spacer(minLength: 8)
                Text(m.num(left)).font(.geist(19, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Left over, \(m.f(left))")
            VStack(spacing: 8) {
                ForEach(leftOptions(L, n), id: \.self) { (c: PaydayLeft) in
                    leftButton(c, on: n.record.leftChoice == c) { pickLeft(c, L, n) }
                }
            }
            .padding(.top, 10)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Where the left over money goes")
            Text(leftNote(L, n)).font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// ".lo button": 52 tall, 18 corners, the emoji and the name; lit when picked.
    private func leftButton(_ c: PaydayLeft, on: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button(action: action) {
            HStack(spacing: 12) {
                Text(leftEmoji(c)).font(.system(size: 23)).accessibilityHidden(true)
                Text(leftName(c)).font(.geist(14, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? MacBKInk.ink : Tok.text)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if on {
                    shape.fill(LinearGradient(colors: [MacBKInk.litA, MacBKInk.litB], startPoint: .top, endPoint: .bottom))
                } else {
                    shape.fill(MacBKInk.faint).overlay { shape.strokeBorder(MacBKInk.line, lineWidth: 1.5) }
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressStyle(scale: 0.97, animation: Motion.bounce))
        .accessibilityLabel(leftName(c))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func leftEmoji(_ c: PaydayLeft) -> String {
        switch c {
        case .debt: return "💳"
        case .studio: return "🏗️"
        case .keep: return "🫙"
        }
    }

    private func leftName(_ c: PaydayLeft) -> String {
        switch c {
        case .debt: return "Extra to debt"
        case .studio: return "Studio cheque"
        case .keep: return "Keep it"
        }
    }

    /// Debts when there are any, Studio when a cheque still needs money, and always Keep it (a
    /// choice already made stays offered).
    private func leftOptions(_ L: Ledger, _ n: MacBKPayday.Now) -> [PaydayLeft] {
        var out: [PaydayLeft] = []
        let choice = n.record.leftChoice
        if !L.allDebts.isEmpty || choice == .debt { out.append(.debt) }
        if studioTarget(L) != nil || choice == .studio { out.append(.studio) }
        out.append(.keep)
        return out
    }

    private func leftNote(_ L: Ledger, _ n: MacBKPayday.Now) -> String {
        switch n.record.leftChoice {
        case .debt:
            return "Planned for your debts. Pay it from Debts when you're ready; nothing moves on its own."
        case .studio:
            let add: Double = n.record.studioAdd ?? 0
            return "\(L.money.f(add)) put away for \(studioName(L, id: n.record.studioId)). It counts as this month's put-away."
        case .keep:
            return "It stays in the bill buffer, for a bill that comes in higher."
        }
    }

    /// "DO AT THE BANK": the transfers to make in your bank yourself, ticked off here.
    @ViewBuilder
    private func bankCard(_ L: Ledger, _ n: MacBKPayday.Now) -> some View {
        let lines = bankLines(n)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Cap("Do at the bank").padding(.bottom, 6)
                ForEach(lines.indices, id: \.self) { (i: Int) in
                    bankRow(L, n, id: lines[i].id, title: lines[i].title, amount: lines[i].amount, first: i == 0)
                }
            }
            .padding(.top, 14).padding(.horizontal, 18).padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 24) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("To do at your bank")
        }
    }

    /// The board's order and words: the rent account first, then savings, then the studio.
    private func bankLines(_ n: MacBKPayday.Now) -> [(id: String, title: String, amount: Double)] {
        let all = Payday.bankLines(n.plan, record: n.record)
        let order: [String] = ["rent", "savings", "studio"]
        let words: [String: String] = ["rent": "To the rent account", "savings": "To savings", "studio": "To the studio"]
        return order.compactMap { (id: String) -> (id: String, title: String, amount: Double)? in
            guard let l = all.first(where: { $0.id == id }) else { return nil }
            return (id: l.id, title: words[id] ?? l.title, amount: l.amount)
        }
    }

    private func bankRow(_ L: Ledger, _ n: MacBKPayday.Now, id: String, title: String, amount: Double, first: Bool) -> some View {
        let on: Bool = n.record.ticked(id)
        return Button {
            store.updateHousehold(["paydayLog.\(n.key).bank.\(id)": !on])
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    if on {
                        MacBKTick(size: 26)
                    } else {
                        Circle().strokeBorder(MacBKInk.edge, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                    }
                }
                .frame(width: 26, height: 26)
                Text(title).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                    .lineLimit(2).minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                Text(L.money.num(amount)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                    .monospacedDigit().lineLimit(1)
            }
            .frame(minHeight: 46)
            .overlay(alignment: .top) {
                if !first { Rectangle().fill(MacBKInk.line).frame(height: 1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .help(on ? "Mark it not done" : "Tick it once you've moved it in your bank")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(L.money.f(amount))\(on ? ", done" : "")")
        .accessibilityHint(on ? "Marks it not done" : "Tick it once you've moved it in your bank. Tandem doesn't move money.")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Words

    private func ringLabel(_ L: Ledger, _ n: MacBKPayday.Now) -> String {
        let m = L.money
        let parts: [String] = n.plan.jars.map { (j: PaydayJar) -> String in "\(jarName(j.kind)) \(m.num(j.amount))" }
        return "How the pay splits: \(parts.joined(separator: ", ")), left over \(m.num(n.plan.leftOver))"
    }

    private func coinLabel(_ L: Ledger, _ n: MacBKPayday.Now) -> String {
        n.done ? "\(L.money.f(n.toSplit)) left over" : "Salary coin, \(L.money.f(n.toSplit)) still to split"
    }

    private func coinHint(_ n: MacBKPayday.Now) -> String {
        guard let next = n.plan.next(n.poured) else { return "" }
        return "Pours into \(jarName(next.kind)). You can also drag it onto a jar."
    }

    // MARK: Studio

    private func studioTarget(_ L: Ledger) -> StudioRow? {
        let rows = StudioPlan.rows(L.household, today: L.todayIso)
        guard let r = StudioPlan.next(rows), r.left >= 0.5 else { return nil }
        return r
    }

    private func studioName(_ L: Ledger, id: String?) -> String {
        let rows = StudioPlan.rows(L.household, today: L.todayIso)
        guard let r = rows.first(where: { $0.id == id }) else { return "the studio" }
        return "cheque \(r.number) of \(r.count)"
    }

    // MARK: Writing (the plan only; no money moves)

    /// The rent jar puts the month's share into the rent jar; the others are ticked in the
    /// payday's record.
    private func pourFields(_ k: PaydayJarKind, _ n: MacBKPayday.Now) -> [AnyHashable: Any] {
        if k == .rent { return ["rentIn.\(n.key)": n.plan.amount(.rent)] }
        return ["paydayLog.\(n.key).jars.\(k.rawValue)": true]
    }

    private func pour(_ k: PaydayJarKind, _ n: MacBKPayday.Now) {
        guard !n.short, n.plan.has(k), !n.poured.contains(k) else { return }
        store.updateHousehold(pourFields(k, n))
    }

    private func pourNext(_ n: MacBKPayday.Now) {
        guard let next = n.plan.next(n.poured) else { return }
        pour(next.kind, n)
    }

    private func trim(_ k: PaydayJarKind, _ amount: Double, _ n: MacBKPayday.Now) {
        take([PaydayTake(kind: k, amount: amount)], n)
    }

    /// Short: "Take …" writes each jar's trim into the payday's record; Budget's limits stay.
    private func take(_ takes: [PaydayTake], _ n: MacBKPayday.Now) {
        guard n.short else { return }
        let after: [PaydayJarKind: Double] = Payday.trimAfter(n.plan, takes: takes)
        var f: [AnyHashable: Any] = [:]
        for (k, v) in after { f["paydayLog.\(n.key).trim.\(k.rawValue)"] = v }
        store.updateHousehold(f)
    }

    /// Takes a jar back out. When the left over had gone to the studio, that goes back too.
    private func takeOut(_ k: PaydayJarKind, _ L: Ledger, _ n: MacBKPayday.Now) {
        var f: [AnyHashable: Any] = [:]
        if k == .rent {
            f["rentIn.\(n.key)"] = 0.0
        } else {
            f["paydayLog.\(n.key).jars.\(k.rawValue)"] = false
        }
        if n.record.leftChoice == .studio {
            f.merge(studioTakeBackFields(L, n)) { (_: Any, new: Any) -> Any in new }
            f["paydayLog.\(n.key).left"] = PaydayLeft.keep.rawValue
        }
        store.updateHousehold(f)
    }

    /// Fills every jar still empty: one after another (.42s apart), or all at once with Reduce
    /// Motion.
    private func pourAll(_ n: MacBKPayday.Now) {
        pourTask?.cancel()
        let rest: [PaydayJar] = n.plan.remaining(n.poured)
        guard !n.short, !rest.isEmpty else { return }
        if reduce {
            var f: [AnyHashable: Any] = [:]
            for j in rest { f.merge(pourFields(j.kind, n)) { (_: Any, new: Any) -> Any in new } }
            store.updateHousehold(f)
            return
        }
        let fields: [[AnyHashable: Any]] = rest.map { (j: PaydayJar) -> [AnyHashable: Any] in pourFields(j.kind, n) }
        let s = store
        pourTask = Task { @MainActor in
            for (i, f) in fields.enumerated() {
                if Task.isCancelled { return }
                if i > 0 { try? await Task.sleep(for: .milliseconds(420)) }
                if Task.isCancelled { return }
                s.updateHousehold(f)
            }
        }
    }

    private func studioTakeBackFields(_ L: Ledger, _ n: MacBKPayday.Now) -> [AnyHashable: Any] {
        let r = n.record
        guard let id = r.studioId, let ym = r.studioYm, let added = r.studioAdd, added >= 0.5 else { return [:] }
        let existing: Double = L.household.studio?[id]?.put?[ym] ?? 0
        return ["studio.\(id).put.\(ym)": Payday.studioTakeBack(existing: existing, added: added),
                "paydayLog.\(n.key).studioAdd": 0.0]
    }

    private func pickLeft(_ c: PaydayLeft, _ L: Ledger, _ n: MacBKPayday.Now) {
        let r = n.record
        guard c != r.leftChoice else { return }
        var f: [AnyHashable: Any] = [:]
        // What the studio had from this payday goes back first.
        var back: (path: String, value: Double)? = nil
        if r.leftChoice == .studio, let id = r.studioId, let ym = r.studioYm, let added = r.studioAdd, added >= 0.5 {
            let existing: Double = L.household.studio?[id]?.put?[ym] ?? 0
            let value: Double = Payday.studioTakeBack(existing: existing, added: added)
            back = (path: "studio.\(id).put.\(ym)", value: value)
            f["studio.\(id).put.\(ym)"] = value
            f["paydayLog.\(n.key).studioAdd"] = 0.0
        }
        let left: Double = max(0, n.plan.leftOver)
        f["paydayLog.\(n.key).left"] = c.rawValue
        f["paydayLog.\(n.key).leftAmt"] = left
        if c == .studio, let row = studioTarget(L) {
            let ym = String(n.payday.prefix(7))
            let path = "studio.\(row.id).put.\(ym)"
            let add: Double = Payday.studioAdd(leftOver: left, chequeLeft: row.left)
            let existing: Double = back?.path == path ? (back?.value ?? 0) : (row.cheque.put?[ym] ?? 0)
            f[path] = Payday.studioPut(existing: existing, add: add)
            f["paydayLog.\(n.key).studioId"] = row.id
            f["paydayLog.\(n.key).studioYm"] = ym
            f["paydayLog.\(n.key).studioAdd"] = add
        }
        store.updateHousehold(f)
    }
}

/// Where Payday's jars are (in the page's named space), for dropping the coin.
struct MacBKJarFrames: PreferenceKey {
    static let defaultValue: [PaydayJarKind: CGRect] = [:]
    static func reduce(value: inout [PaydayJarKind: CGRect], nextValue: () -> [PaydayJarKind: CGRect]) {
        value.merge(nextValue()) { (_: CGRect, new: CGRect) -> CGRect in new }
    }
}

/// Where the coin sits.
struct MacBKCoinFrame: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let n = nextValue()
        if n != .zero { value = n }
    }
}
