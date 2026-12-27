import SwiftUI

// Pieces shared by the Mac's everyday screens (Round 29: MacHome, MacLog, MacDate, MacMatch):
// - `MacSafe`: Safe today as the iPhone works it out (`SafeToday`, Model), with the weekly jar's
//   carry choice this Mac's Budget page keeps. Every daily amount on the Mac comes from here.
// - `MacFaceCoin`: the big mint and lilac coins with faces (grey with a straight mouth until lit).
// - `MacCoinRoom`: the glowing room the coins stand in (Home's green, the money date's lilac).
// - `MacWeekJars`: Monday to Sunday as little jars under Safe today.
// - `MacSaved` / `MacSavedBar`: "58 in Dining out · 162 left, by Bashar" after Log spending
//   saves, with "A subscription?" when the spend repeats last month's (`BillAsk`). No Undo.
// - `MacSegment`: the boards' segmented pill (Who, recent places).
// - `MacDebtLook`: a debt's emoji and colour, as the iPhone's payoff pages draw them.
// Reduce Motion: nothing here moves (the clock stops and shows the still picture).

// MARK: Safe today

/// Safe today on the Mac: the same sum as the iPhone's Today (`SafeToday.compute`), with the
/// weekly jar's carry choice this Mac's Budget page keeps (Budget › the weekly jar › spread or
/// next week, `MacBlendMode`, under `carryKey`). Read the key with `@AppStorage(MacSafe.carryKey)`
/// so the figure follows a change made on Budget.
enum MacSafe {
    /// Where MacBudgetPage keeps the weekly jar's carry choice ("spread" or "next", the same
    /// raw values as `WeekCarry`).
    static let carryKey = "tandem.budget.weekMode"

    static func carry(_ raw: String) -> WeekCarry { WeekCarry(rawValue: raw) ?? .spread }

    static func compute(_ L: Ledger, carryRaw: String) -> SafeToday? {
        SafeToday.compute(L, carry: carry(carryRaw))
    }

    /// "Safe today" / "Done for today" / "Over this week" (the month's jars: "Over this month").
    static func caption(_ s: SafeToday) -> String {
        switch s.state {
        case .left: return "Safe today"
        case .used: return "Done for today"
        case .over: return s.weekly ? "Over this week" : "Over this month"
        }
    }

    /// The big figure: what's safe today, a grey 0 once today's share is spent, the minus figure
    /// once the jar is over.
    static func figure(_ s: SafeToday, _ m: Money) -> String {
        switch s.state {
        case .left: return m.num(s.today)
        case .used: return "0"
        case .over: return m.num(s.left)
        }
    }

    /// The iPhone's sentence for VoiceOver (SafeTodayBlock's).
    static func voice(_ s: SafeToday, _ m: Money) -> String {
        let month: String = "This month, \(m.f(s.monthLeft)) left in the spending jars, \(m.f(s.monthSpent)) spent."
        if !s.weekly {
            switch s.state {
            case .left: return "Safe to spend today, \(m.f(s.today)), from this month’s jars. \(month)"
            case .used: return "Done for today: today’s share of this month’s jars is spent. \(month)"
            case .over: return "This month’s jars are over by \(m.f(-s.left)). \(month)"
            }
        }
        let names: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let last: Int = s.days.lastIndex { $0.kind != .outside } ?? 6
        let endDay: String = names[max(0, min(6, last))]
        switch s.state {
        case .left:
            return "Safe to spend today, \(m.f(s.today)), from the weekly jar, \(m.f(s.left)) left until \(endDay). \(month)"
        case .used:
            return "Done for today: today’s share of the weekly jar is spent, \(m.f(s.left)) left until \(endDay). \(month)"
        case .over:
            return "The weekly jar is over by \(m.f(-s.left)). It refills on Monday. \(month)"
        }
    }
}

// MARK: Colours

/// Colours from the boards with no token.
enum MacEveryTok {
    /// The soft grey of day letters and small notes (`--mut`).
    static let mute = Color.dyn(0xA3ACA8, 0x56605B)
    /// Jar and coin edges (`--gl`).
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// Faint fills (`--fl`) and lines (`--ln`).
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.055, paper: 0.05)
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.12)
    /// The lit ring: lime in Night, deep mint in Paper (`--pk`), and its glow (`--pg`).
    static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    static let ringGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.42, paper: 0.28)
    static let lime = Color(hex: 0xD8F59A)
    static let cyan = Color(hex: 0x8FE3F0)
    /// Water in a jar, lime to cyan (both looks).
    static var water: LinearGradient {
        LinearGradient(colors: [lime, cyan], startPoint: .top, endPoint: .bottom)
    }
    static var limeCyan: LinearGradient {
        LinearGradient(colors: [lime, cyan], startPoint: .leading, endPoint: .trailing)
    }
    /// Ink on lit (pale) surfaces, both looks.
    static let ink = Color(hex: 0x08110D)
    static let inkSub = Color(hex: 0x33463D)
    /// The picked segment (`.seg [aria-pressed]`): pale mint in Night, ink in Paper.
    static let segOnTop = Color.dyn(0xF6FFFA, 0x18211D)
    static let segOnBottom = Color.dyn(0xC8F3E1, 0x18211D)
    static let segOnText = Color.dyn(0x08110D, 0xFFFFFF)
    /// The two of you.
    static let mint = Color(hex: 0x9FE8CF)
    static let lilac = Color(hex: 0xDDB0F5)
}

// MARK: Face coins

/// One of the big coins with a face (MacHome, MacDate, MacMatch): mint for the first of you,
/// lilac for the second, a soft shine, an inner ring, eyes, a smile and rosy cheeks. Not lit
/// (`lit: false`): grey glass with a straight mouth, as on the money date before you tap it.
/// Small sizes make the avatars on cards and buttons.
struct MacFaceCoin: View {
    var who: Who
    var size: CGFloat
    var lit: Bool = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper: Bool = scheme == .light
        let stops: [Color]
        if lit {
            stops = who == .b
                ? [Color(hex: 0xFCEBFF), Color(hex: 0xDDB0F5), Color(hex: 0x8A5BD0)]
                : [Color(hex: 0xE6FFF4), Color(hex: 0x9FE8CF), Color(hex: 0x2E8E72)]
        } else {
            stops = paper
                ? [Color(hex: 0xFFFFFF), Color(hex: 0xDCDCE2), Color(hex: 0xA7A7B0)]
                : [Color(hex: 0x9A9A9E), Color(hex: 0x6E6E74), Color(hex: 0x3E3E44)]
        }
        return ZStack {
            Circle().fill(RadialGradient(colors: stops, center: UnitPoint(x: 0.42, y: 0.34), startRadius: 0, endRadius: size * 0.62))
            Circle().fill(RadialGradient(colors: [Color.white.opacity(lit ? 0.95 : 0.5), Color.white.opacity(0)],
                                         center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: size * 0.26))
            if size >= 40 {
                Circle().inset(by: size * 0.09).stroke(Color.white.opacity(lit ? 0.45 : 0.3), lineWidth: max(1, size / 110))
            }
            Canvas { ctx, sz in
                let k: CGFloat = sz.width / 178
                let ink = Color(hex: 0x14231C)
                ctx.fill(Path(ellipseIn: CGRect(x: (68 - 5.5) * k, y: (92 - 7.5) * k, width: 11 * k, height: 15 * k)), with: .color(ink))
                ctx.fill(Path(ellipseIn: CGRect(x: (110 - 5.5) * k, y: (92 - 7.5) * k, width: 11 * k, height: 15 * k)), with: .color(ink))
                var mouth = Path()
                if lit {
                    mouth.move(to: CGPoint(x: 77 * k, y: 110 * k))
                    mouth.addQuadCurve(to: CGPoint(x: 101 * k, y: 110 * k), control: CGPoint(x: 89 * k, y: 123 * k))
                } else {
                    mouth.move(to: CGPoint(x: 78 * k, y: 116 * k))
                    mouth.addLine(to: CGPoint(x: 100 * k, y: 116 * k))
                }
                ctx.stroke(mouth, with: .color(ink), style: StrokeStyle(lineWidth: 5 * k, lineCap: .round))
                let cheek: Color = lit ? Color(hex: 0xFF9FB2, opacity: 0.45) : Color.black.opacity(0.12)
                ctx.fill(Path(ellipseIn: CGRect(x: 46 * k, y: 100 * k, width: 16 * k, height: 16 * k)), with: .color(cheek))
                ctx.fill(Path(ellipseIn: CGRect(x: 116 * k, y: 100 * k, width: 16 * k, height: 16 * k)), with: .color(cheek))
            }
        }
        .overlay(Circle().stroke(Color.white.opacity(lit ? 0.7 : 0.4), lineWidth: max(1, size / 80)))
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Two small face coins overlapping (the two of you), e.g. beside "Bashar owes Eman".
struct MacCoinPairMini: View {
    var size: CGFloat = 40
    var litA = true
    var litB = true
    var body: some View {
        HStack(spacing: -size * 0.28) {
            MacFaceCoin(who: .a, size: size, lit: litA)
            MacFaceCoin(who: .b, size: size, lit: litB)
        }
        .accessibilityHidden(true)
    }
}

// MARK: The room the coins stand in

/// The glowing room behind the coins (MacHome's hero, MacDate's left card): a soft light round
/// the coins, a second one rising from the bottom, a few stars and a sparkle (Night), and the
/// pedestal the coins stand on (`pedestal`: its centre, as a fraction of the height).
struct MacCoinRoom: View {
    enum Tint { case green, lilac }
    var tint: Tint = .green
    /// Where the pedestal's centre sits, 0…1 from the top.
    var pedestal: CGFloat = 0.6
    /// The pedestal's width.
    var pedestalWidth: CGFloat = 420
    var sparkle = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paper: Bool = scheme == .light
        let green: Bool = tint == .green
        ZStack {
            LinearGradient(colors: base(paper, green), startPoint: .top, endPoint: .bottom)
            EllipticalGradient(colors: [glow(paper, green), glow(paper, green).opacity(0)],
                               center: UnitPoint(x: 0.5, y: green ? 0.38 : 0.34), startRadiusFraction: 0, endRadiusFraction: 0.55)
            EllipticalGradient(colors: [Color(hex: 0x64D8EC, opacity: paper ? 0.3 : 0.2), Color(hex: 0x64D8EC, opacity: 0)],
                               center: .bottom, startRadiusFraction: 0, endRadiusFraction: 0.45)
        }
        .overlay {
            GeometryReader { g in
                let w: CGFloat = g.size.width, h: CGFloat = g.size.height
                ZStack {
                    if !paper {
                        ForEach(Array(MacCoinRoom.stars.enumerated()), id: \.offset) { pair in
                            let s = pair.element
                            Circle().fill(Color(hex: green ? 0xC8F0A0 : 0xD8C8FF, opacity: s.a))
                                .frame(width: s.r * 2, height: s.r * 2)
                                .position(x: w * s.x, y: h * s.y)
                        }
                    }
                    if sparkle {
                        Sparkle()
                            .fill(Color.dyn(0xC8E8A0, 0xD8F0B8, night: 0.8, paper: 0.9))
                            .frame(width: 34, height: 34)
                            .position(x: w * 0.5, y: max(20, h * pedestal - h * 0.34))
                    }
                    pedestalView(paper, green)
                        .frame(width: min(pedestalWidth, w * 0.82), height: 34)
                        .position(x: w / 2, y: h * pedestal)
                }
                .frame(width: w, height: h)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func pedestalView(_ paper: Bool, _ green: Bool) -> some View {
        ZStack {
            Ellipse().fill(green ? Color.dyn(0x2C4A40, 0xB8E6DA, night: 0.8, paper: 0.6)
                                 : Color.dyn(0x5A4880, 0xE2D6F4, night: 0.7, paper: 0.7))
            Ellipse().fill(green ? Color.dyn(0x6E8F68, 0xD9F0C4, night: 0.6, paper: 0.7)
                                 : Color.dyn(0x8A8270, 0xEDE6D9, night: 0.55, paper: 0.8))
                .scaleEffect(x: 0.72, y: 0.45)
        }
    }

    private func base(_ paper: Bool, _ green: Bool) -> [Color] {
        if green {
            return paper ? [Color(hex: 0xFBFBF5), Color(hex: 0xF4F6EF), Color(hex: 0xEFF5F1)]
                         : [Color(hex: 0x0F1D17), Color(hex: 0x0A1210), Color(hex: 0x101B17)]
        }
        return paper ? [Color(hex: 0xFBF9FB), Color(hex: 0xF7F5F6), Color(hex: 0xEFF6F1)]
                     : [Color(hex: 0x16121F), Color(hex: 0x0E0C14), Color(hex: 0x111A17)]
    }

    private func glow(_ paper: Bool, _ green: Bool) -> Color {
        if green { return paper ? Color(hex: 0x96E1BE, opacity: 0.75) : Color(hex: 0x78E6B4, opacity: 0.3) }
        return paper ? Color(hex: 0xCDB4F5, opacity: 0.7) : Color(hex: 0x8C64DC, opacity: 0.34)
    }

    private static let stars: [(x: CGFloat, y: CGFloat, r: CGFloat, a: Double)] = [
        (0.26, 0.26, 2.2, 0.7), (0.73, 0.22, 2.8, 0.8), (0.17, 0.43, 1.8, 0.55), (0.81, 0.37, 1.8, 0.6),
        (0.62, 0.12, 1.4, 0.45), (0.36, 0.14, 1.4, 0.4),
    ]
}

// MARK: The week's little jars

/// Monday to Sunday under Safe today (the board's `.wkj`): days gone ticked, today's jar taller
/// with the lit ring and as full as what's left of its share, the days after as full as what
/// they'd each get. Outside the budget month: faded.
struct MacWeekJars: View {
    var days: [SafeDay]
    var over: Bool
    /// An ordinary jar's height (today's is 12 taller).
    var height: CGFloat = 44
    var gap: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(alignment: .bottom, spacing: gap) {
            ForEach(days) { d in
                VStack(spacing: 7) {
                    jar(d)
                    Text(d.letter)
                        .font(.geist(12, d.kind == .today ? .semibold : .medium))
                        .foregroundStyle(d.kind == .today ? Tok.text : MacEveryTok.mute)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func jar(_ d: SafeDay) -> some View {
        let now: Bool = d.kind == .today
        let h: CGFloat = now ? height + 12 : height
        let shape = UnevenRoundedRectangle(topLeadingRadius: 11, bottomLeadingRadius: 14,
                                           bottomTrailingRadius: 14, topTrailingRadius: 11, style: .continuous)
        let ring: Color = now ? (over ? Color(hex: 0xF5A0A4) : MacEveryTok.ring) : MacEveryTok.edge
        return ZStack(alignment: .bottom) {
            shape.fill(MacEveryTok.wash)
            if d.kind == .today || d.kind == .future {
                GeometryReader { g in
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Rectangle().fill(MacEveryTok.water)
                            .frame(height: g.size.height * CGFloat(max(0, min(1, d.level))))
                    }
                    .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.8), value: d.level)
                }
            }
            if d.kind == .past {
                Text("✓").font(.system(size: 11, weight: .semibold)).foregroundStyle(MacEveryTok.mute)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipShape(shape)
        .overlay { shape.stroke(ring, lineWidth: now ? 2.5 : 1.5) }
        .shadow(color: now ? (over ? Color(hex: 0xF5A0A4, opacity: 0.4) : MacEveryTok.ringGlow) : .clear, radius: now ? 10 : 0)
        .frame(maxWidth: 40)
        .frame(height: h)
        .opacity(d.kind == .past ? 0.65 : (d.kind == .outside ? 0.3 : 1))
    }
}

// MARK: Segmented pill

/// The boards' segmented pill (`.seg`): options share the width; the picked one is pale mint in
/// Night, ink in Paper. Each option is a button (Tab reaches it; VoiceOver says it's selected).
struct MacSegment<ID: Hashable>: View {
    var options: [(id: ID, label: String)]
    var selected: ID?
    var height: CGFloat = 38
    var fontSize: CGFloat = 13
    var pick: (ID) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { pair in
                let o = pair.element
                let on: Bool = selected == o.id
                Button { pick(o.id) } label: {
                    Text(o.label)
                        .font(.geist(fontSize, on ? .semibold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(on ? MacEveryTok.segOnText : Tok.text)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: height - 8)
                        .background {
                            if on {
                                Capsule().fill(LinearGradient(colors: [MacEveryTok.segOnTop, MacEveryTok.segOnBottom],
                                                              startPoint: .top, endPoint: .bottom))
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96, animation: Motion.bounce))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(MacEveryTok.wash).overlay(Capsule().strokeBorder(MacEveryTok.line, lineWidth: 1)))
    }
}

// MARK: Saved, and "A subscription?"

/// What the bar says after Log spending saves: "58 in Dining out" over "162 left, by Bashar"
/// (an income: "500 into Current"; a move: "500 to Savings"), and the sentence VoiceOver reads.
struct MacSavedNote: Equatable {
    let id = UUID()
    let title: String
    let detail: String
    let spoken: String
    /// The jar's emoji in the coin on the left (nil: a plain coin).
    let icon: String?
}

/// "A subscription?" after a spend that repeats last month's at the same payee (`BillAsk`).
struct MacAsk: Equatable {
    let match: BillAskMatch
    /// The bill or subscription Yes made (nil: still asking).
    var addedBillId: String?
    /// No was answered (the bar says it won't ask again).
    var declined = false
}

/// The saved bar's state, shared by Log spending (which fills it) and the window (which shows
/// it, `MacSavedBar`).
@MainActor
@Observable
final class MacSaved {
    static let shared = MacSaved()
    private(set) var note: MacSavedNote?
    var ask: MacAsk?

    /// Shows the bar (and the question, if any) and reads it out.
    func show(_ n: MacSavedNote, ask a: BillAskMatch?) {
        note = n
        ask = a.map { MacAsk(match: $0) }
        var said: String = "Saved. " + n.spoken
        if let a { said += ". " + (a.kind == .sub ? "Is \(a.name) a subscription?" : "Is \(a.name) a monthly bill?") }
        AccessibilityNotification.Announcement(said).post()
    }

    func clear() { note = nil; ask = nil }

    /// What's left in a jar this month once a spend is saved (nil: no limit and no spending, a
    /// parents' cheque's category, or not this budget month). Worked out only when saving, for
    /// the bar afterwards: the jar is never previewed before saving (the owner's rule).
    /// `old`: the entry being edited, as it was (it already counts in what's spent).
    static func leftAfterSaving(_ L: Ledger, cat: String, amount: Double, date: String, old: Tx?) -> Double? {
        if let p = L.parentsBillCat, p == cat { return nil }
        guard let row = L.jarRows.first(where: { $0.id == cat }) else { return nil }
        if row.avail <= 0 && row.spent <= 0 { return nil }
        guard L.period.contains(date) else { return nil }
        var left: Double = row.left
        if let old, old.type == .expense, old.cat == row.id, L.period.contains(old.date),
           !RentJar.isParentsCheque(old, L.household) {
            left += old.amt
        }
        return left - amount
    }

    /// The bar's words for an entry about to be saved (worked out before saving, so what's left
    /// counts this spend once, whether or not the sync has it yet).
    static func makeNote(for t: Tx, _ L: Ledger, old: Tx?, potName: String?, potOut: Bool) -> MacSavedNote {
        let m = L.money
        let by: String = t.who == .joint ? "Joint" : "by " + L.name(t.who)
        switch t.type {
        case .expense:
            let jar: String = L.categoryName(t.cat)
            let left: Double? = leftAfterSaving(L, cat: t.cat, amount: t.amt, date: t.date, old: old)
            var shown: [String] = []
            var spoken: [String] = [m.f(t.amt) + " in " + jar]
            if let left {
                let word: String = left < 0 ? " over" : " left"
                shown.append(m.num(abs(left)) + word)
                spoken.append(m.f(abs(left)) + word)
            }
            shown.append(by)
            spoken.append(by)
            return MacSavedNote(title: m.num(t.amt) + " in " + jar, detail: shown.joined(separator: ", "),
                                spoken: spoken.joined(separator: ", "), icon: Catalog.emoji(t.cat))
        case .income:
            let into: String = L.accountName(t.acct)
            return MacSavedNote(title: m.num(t.amt) + " into " + into, detail: by,
                                spoken: m.f(t.amt) + " into " + into + ", " + by, icon: Catalog.emoji("income"))
        case .transfer:
            let place: String = potName ?? L.accountName(t.to ?? "")
            let words: String = (potOut ? " out of " : " to ") + place
            return MacSavedNote(title: m.num(t.amt) + words, detail: by, spoken: m.f(t.amt) + words + ", " + by,
                                icon: Catalog.emoji("transfer"))
        }
    }
}

/// The bar at the bottom of the window after Log spending saves (board MacLog, saved): the jar's
/// coin, "120 in Health" over "280 left, by Eman", then "🔁 A subscription? Yes No" when it asks.
/// Yes makes a monthly subscription (rent, utilities and insurance: a monthly bill) on that day,
/// this month already paid by the spend, and says "🔁 In Subscriptions" (click to open it, Undo
/// takes it away again); No puts the payee on the household's list (`billAskNo`), never asked
/// again on any device. No Undo for the spend itself (the owner's rule). It goes after 5 seconds
/// (15 while asking, 8 once added); × puts it away.
@MainActor
struct MacSavedBar: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var saved: MacSaved { MacSaved.shared }

    var body: some View {
        // It makes way for an Undo toast or an open panel.
        let free: Bool = router.panel == nil && router.undo == nil && router.importUndo == nil && router.settleUndo == nil
        let n: MacSavedNote? = free ? saved.note : nil
        let key: String = (n?.id.uuidString ?? "") + "|" + askKey
        return ZStack {
            if let n {
                bar(n)
                    .transition(reduce ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .task(id: key) {
                        do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                        if saved.note?.id == n.id { saved.clear() }
                    }
            }
        }
        .animation(reduce ? nil : Motion.spring, value: key)
    }

    private var askKey: String {
        guard let a = saved.ask else { return "" }
        return a.addedBillId != nil ? "y" : (a.declined ? "n" : "q")
    }

    private var seconds: Double {
        guard let a = saved.ask else { return 5 }
        if a.addedBillId != nil { return 8 }
        if a.declined { return 3 }
        return 15
    }

    private var money: Money { Money(currency: store.household?.currency ?? "AED") }

    private func bar(_ n: MacSavedNote) -> some View {
        HStack(spacing: 14) {
            Text(n.icon ?? "🪙").font(.system(size: 24))
                .frame(width: 46, height: 46)
                .background(Circle().fill(RadialGradient(colors: [Color(hex: 0xFBFFE9), MacEveryTok.lime, Color(hex: 0x7FD9EA)],
                                                         center: UnitPoint(x: 0.34, y: 0.28), startRadius: 0, endRadius: 30)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(n.title).font(.geist(15, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                Text(n.detail).font(.geist(12)).foregroundStyle(MacEveryTok.mute).lineLimit(1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Saved. " + n.spoken)
            if let a = saved.ask { askPart(a) }
            Button { saved.clear() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Tok.sub)
                    .frame(width: 28, height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Dismiss")
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, 12).padding(.trailing, 14).padding(.vertical, 10)
        .navGlass(radius: 33)
        .fixedSize()
    }

    @ViewBuilder
    private func askPart(_ a: MacAsk) -> some View {
        let m = a.match
        let isSub: Bool = m.kind == .sub
        let page: String = isSub ? "Subscriptions" : "Bills"
        HStack(spacing: 10) {
            if a.addedBillId != nil {
                Button { openPage(isSub) } label: {
                    Text((isSub ? "🔁 In " : "🧾 In ") + page).font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                        .frame(minHeight: 34).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Open " + page)
                .accessibilityLabel("Added to \(page). Open \(page)")
                GlowButton("Undo", compact: true, height: 34, fontSize: 13, hPad: 12) { undoAdd(a) }
                    .accessibilityLabel("Undo, removes \(m.name) from \(page)")
            } else if a.declined {
                Text("Won’t ask again").font(.geist(12)).foregroundStyle(MacEveryTok.mute)
            } else {
                Text(isSub ? "🔁 A subscription?" : "🧾 A monthly bill?").font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityLabel(isSub ? "Is \(m.name) a subscription? \(money.f(m.amount)), same as last month"
                                              : "Is \(m.name) a monthly bill? \(money.f(m.amount)), same as last month")
                GlowButton("Yes", kind: .primary, compact: true, height: 34, fontSize: 14, hPad: 16) { yes(a) }
                    .accessibilityHint("Adds \(m.name) to \(page), \(money.f(m.amount)) a month")
                GlowButton("No", compact: true, height: 34, fontSize: 14, hPad: 16) { no(a) }
                    .accessibilityHint("Never asks about \(m.name) again")
            }
        }
        .padding(.leading, 16)
        .overlay(alignment: .leading) { Rectangle().fill(MacEveryTok.line).frame(width: 1, height: 34) }
    }

    private func yes(_ a: MacAsk) {
        let m = a.match
        let id: String = "ask" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        store.save(BillAsk.bill(for: m, id: id, icon: Catalog.emoji(m.cat)))
        saved.ask?.addedBillId = id
        let page: String = m.kind == .sub ? "Subscriptions" : "Bills"
        AccessibilityNotification.Announcement("Added \(m.name) to \(page)").post()
    }

    private func undoAdd(_ a: MacAsk) {
        guard let id = a.addedBillId else { return }
        store.deleteBill(id)
        saved.ask?.addedBillId = nil
        AccessibilityNotification.Announcement("Removed \(a.match.name)").post()
    }

    private func no(_ a: MacAsk) {
        store.updateHousehold(["billAskNo": BillAsk.declining(a.match, in: store.household?.billAskNo)])
        saved.ask?.declined = true
        AccessibilityNotification.Announcement("Won’t ask about \(a.match.name) again").post()
    }

    private func openPage(_ isSub: Bool) {
        saved.clear()
        router.go(isSub ? .subs : .bills)
    }
}

// MARK: Debts' look

/// A debt's emoji and colour (as the iPhone's payoff pages draw them): cards by what their name
/// says, loans by their kind, card plans as a bill; cards in green, blue, copper, purple, loans
/// and plans in yellow, lilac, sky, peach, mint.
enum MacDebtLook {
    private static let cardColors: [(UInt32, UInt32)] = [(0x74DDB8, 0x23997A), (0x8DB8FF, 0x4A83DB),
                                                         (0xE9A77E, 0xD07B45), (0xCBB0FF, 0x8A63DB)]
    private static let loanColors: [(UInt32, UInt32)] = [(0xF0E07A, 0xC9A21B), (0xCBB0FF, 0x8A63DB),
                                                         (0x8FE3F0, 0x17788A), (0xF7C9B8, 0xC0603A),
                                                         (0xBDEFD9, 0x2E8A66)]

    static func color(_ id: String, _ L: Ledger) -> Color {
        if let k = L.cards.firstIndex(where: { $0.id == id }) {
            let c = cardColors[k % cardColors.count]
            return Color.dyn(c.0, c.1)
        }
        let others: [String] = L.loans.map(\.id) + L.plans.map(\.id)
        let k: Int = others.firstIndex(of: id) ?? 0
        let c = loanColors[k % loanColors.count]
        return Color.dyn(c.0, c.1)
    }

    static func icon(_ id: String, _ L: Ledger) -> String {
        if let a = L.cards.first(where: { $0.id == id }) {
            let n = a.name.lowercased()
            if n.contains("travel") || n.contains("mile") || n.contains("air") { return "✈️" }
            if n.contains("shop") || n.contains("store") { return "🛍️" }
            if n.contains("reward") || n.contains("cashback") || n.contains("points") { return "⭐" }
            if n.contains("fuel") || n.contains("petrol") { return "⛽" }
            return "💳"
        }
        if let d = L.loans.first(where: { $0.id == id }) {
            switch d.kind ?? "" {
            case "car": return "🚗"
            case "mortgage": return "🏠"
            case "student": return "🎓"
            case "personal": return "🧾"
            default: return "🏦"
            }
        }
        return "🧾"
    }
}

// MARK: Small shapes

/// A straight dashed line across the middle (typed balances, ghost rings use `Circle` dashes).
struct MacHLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// Diagonal stripes (what a jar or a debt held before), clipped by the caller.
struct MacStripes: Shape {
    var gap: CGFloat = 6
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var x: CGFloat = rect.minX - rect.height
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += gap
        }
        return p
    }
}
