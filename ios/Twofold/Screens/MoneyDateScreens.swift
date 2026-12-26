import SwiftUI
import UIKit

// Today › Money date (Date25Duo, Date25DuoBills, Date25DuoDebts, Date25DuoDone, Date25Fold,
// Date25Up and their Paper twins). Four steps, with a bar of four segments under the title:
// 1. This week: each spending jar on a shelf, how full it is now over a striped band showing
//    where it was a week ago ("▼ 764", or "⚠️ 60 over"); Out this week (a bar a day, warmer
//    for more) and Left in the jars.
// 2. Bills: the next 7 days as a winding road from the two of you (today), a bubble on the day
//    each bill or debt payment is due, as big as its amount; the list beside it, and anything
//    late in its own card.
// 3. Debts: what's owed at the end of each of the last months as steps going down, the drop
//    on each; Since last month with every debt in one bar; the next step down.
// 4. Done: each of you taps your own coin on your own phone (stored on the household under
//    the date and who, `Household.moneyDateSeen`); both lit is "All seen", with confetti. The
//    last five dates, this week in three lines, and the reminder (day and time for both of you,
//    `moneyDateDay` / `moneyDateMinute`; each phone schedules its own, LocalReminders .moneyDate).
//
// Open Duo: the title, the steps and the picture on the left up to the hinge; the cards and
// Next on the right. Folded and upright: one column, Next stays at the bottom. Back: the rail's
// (open, folded) or beside the title (upright); the caption is where it returns ("Today", or
// "Us two" when opened from Us two › Money date).
// Reduce Motion: no falling water, growing bars, pulsing bubbles, swaying coins or confetti.

// MARK: Look

/// Colours from the Date25 boards (`--zl`, `--zw`, the jars, the road, the coins).
enum DateTok {
    /// Lines between rows, the unlit step segments (`--zl`).
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    /// Faint fills (`--zw`).
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let lime = Color(hex: 0xD8F59A)
    static let cyan = Color(hex: 0x8FE3F0)
    static var limeCyan: LinearGradient { LinearGradient(colors: [lime, cyan], startPoint: .leading, endPoint: .trailing) }
    /// A jar's water (".jv .now").
    static let water = LinearGradient(colors: [Color(hex: 0xDDF7A6), Color(hex: 0xA9EDC4), Color(hex: 0x7FD9EA)],
                                      startPoint: .top, endPoint: .bottom)
    /// The jar's glass.
    static let glassA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.12, paper: 0.7)
    static let glassB = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    /// The stripes where the water was a week ago.
    static let stripe = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.16, paper: 0.14)
    /// The shelf.
    static let shelfTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.3, paper: 1)
    static let shelfBottom = Color.dyn(0xFFFFFF, 0xDDE6DB, night: 0.07, paper: 1)
    static let shelfGlow = Color.dyn(0x78E6BE, 0x163C32, night: 0.35, paper: 0.4)
    static let over = Color(hex: 0xF5A0A4)
    /// Out this week, from a little to a lot.
    static let heat: [Color] = [Color(hex: 0xFBE6C8), Color(hex: 0xF9C48E), Color(hex: 0xF2946A), Color(hex: 0xC93F57), Color(hex: 0xA3246A)]
    /// The bills' round tiles: lilac, or pink when late.
    static let orb = RadialGradient(colors: [Color(hex: 0xF6EEFF), Color(hex: 0xCDB0FF), Color(hex: 0x8C6BD8)],
                                    center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30)
    static let orbLate = RadialGradient(colors: [Color(hex: 0xFFE4E5), Color(hex: 0xF5A0A4), Color(hex: 0xD35E67)],
                                        center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 30)
    /// The road.
    static let roadOuter = Color(hex: 0x8C6BD8, opacity: 0.34)
    static let roadInner = Color(hex: 0x8FE3F0, opacity: 0.16)
    static let roadDash = Color.dyn(0xF2F5F3, 0x16201B, night: 0.5, paper: 0.45)
    static let marker = Color(hex: 0xE9EFE9)
    static let markerInk = Color(hex: 0x14231C)
    /// The two of you: mint and lilac.
    static let dotA = Color(hex: 0x9FE8CF)
    static let dotB = Color(hex: 0xDDB0F5)
    /// The page's light: lilac at the top (".zapp").
    static let pageGlow = Color.dyn(0x463C78, 0xCDBEF0, night: 0.42, paper: 0.5)
}

// MARK: The reminder

/// The weekly money date reminder on this phone (LocalReminders .moneyDate).
@MainActor
enum MoneyDateReminder {
    static let id = "\(LocalReminders.Kind.moneyDate.rawValue).weekly"

    static func schedule(weekday: Int, minute: Int) {
        var when = DateComponents()
        when.weekday = max(1, min(7, weekday))
        when.hour = minute / 60
        when.minute = minute % 60
        // Note26All's words; its buttons are In an Hour and Tomorrow (`ReminderActions`).
        LocalReminders.schedule(.moneyDate, id: id, title: "Money Date", body: "Two minutes, the two of you.",
                                when: when, repeats: true, link: "twofold://money-date")
    }

    /// Re-schedules with the household's day and time when this phone already allows
    /// notifications and its switch is on. Never asks.
    static func refresh(_ h: Household) async {
        guard LocalReminders.isOn(.moneyDate) else { return }
        guard await LocalReminders.allowed() else { return }
        schedule(weekday: MoneyDate.weekday(h), minute: MoneyDate.minute(h))
    }
}

// MARK: The page

@MainActor
struct MoneyDateView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.railShown) private var railShown
    @Environment(\.barInset) private var barInset
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var step: Int = 0
    @State private var timeSheet = false
    /// This phone allows notifications (nil until checked).
    @State private var allowed: Bool?

    var body: some View {
        Group {
            if let L = store.ledger() {
                page(L)
                    .task(id: reminderKey(L.household)) {
                        await MoneyDateReminder.refresh(L.household)
                        allowed = await LocalReminders.allowed()
                    }
            }
        }
        .background(DatePageBackground())
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $timeSheet, onDismiss: { Task { allowed = await LocalReminders.allowed() } }) {
            MoneyDateTimeSheet()
                .environment(store)
                .environment(router)
        }
    }

    private func reminderKey(_ h: Household) -> String { "\(MoneyDate.weekday(h))-\(MoneyDate.minute(h))" }

    @ViewBuilder private func page(_ L: Ledger) -> some View {
        if router.isWide { wide(L) } else { narrow(L) }
    }

    /// Open Duo: the left pane ends on the hinge (half the whole screen).
    private func wide(_ L: Ledger) -> some View {
        GeometryReader { g in
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(300, min(g.size.width - 300, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    leftColumn(L, wide: true)
                        .padding(.top, 14).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(width: left)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        details(L)
                        if step < 3 { nextRow }
                    }
                    .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// Folded and upright: one column; Next stays at the bottom (upright, clear of Log
    /// spending's round plus on the right).
    private func narrow(_ L: Ledger) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                leftColumn(L, wide: false)
                details(L)
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if step < 3 {
                nextRow
                    .padding(.leading, railShown ? 16 : 18)
                    .padding(.trailing, railShown ? 8 : 76)
                    .padding(.top, 8)
                    .padding(.bottom, 12 + barInset)
            }
        }
    }

    // MARK: Left: title, steps, picture

    private func leftColumn(_ L: Ledger, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 4)
                .padding(.bottom, 12)
            DateStepBar(step: step)
                .padding(.horizontal, 4)
                .padding(.bottom, 14)
            picture(L, wide: wide)
        }
    }

    private var showsBack: Bool { !router.isWide && !railShown && router.canGoBack }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if showsBack {
                Button { withAnimation(Motion.pick(reduce)) { router.back() } } label: {
                    LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                        .foregroundStyle(Tok.text)
                        .frame(width: 50, height: 50)
                        .navGlass(radius: 25)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityHint("Back to \(router.titleUnder(.moneyDate, or: "Today"))")
            }
            VStack(alignment: .leading, spacing: 4) {
                PageTitle(cap: router.titleUnder(.moneyDate, or: "Today"), title: "Money date")
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DatePairDots(size: 30)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func picture(_ L: Ledger, wide: Bool) -> some View {
        switch step {
        case 0:
            DateShelf(jars: MoneyDate.jars(L), money: L.money, jarHeight: railShown ? 136 : 148)
                .transition(.opacity)
        case 1:
            DateRoad(items: MoneyDate.upcoming(L), late: MoneyDate.late(L), today: L.todayIso, money: L.money,
                     nameA: L.household.nameA, nameB: L.household.nameB)
                .transition(.opacity)
        case 2:
            DebtStairs(months: MoneyDate.debtMonths(L), money: L.money)
                .transition(.opacity)
        default:
            DateDoneLeft(L: L, me: store.me, partnerJoined: store.partnerJoined, coin: wide ? 178 : 158,
                         toggle: { toggleSeen(L) })
                .transition(.opacity)
        }
    }

    // MARK: Right: the cards

    @ViewBuilder private func details(_ L: Ledger) -> some View {
        switch step {
        case 0:
            DateOutCard(days: MoneyDate.outThisWeek(L), money: L.money).rise(0)
            DateJarsLeftCard(left: SpendingJars.left(L), total: SpendingJars.total(L), money: L.money).rise(1)
        case 1:
            DateNextDaysCard(items: MoneyDate.upcoming(L), today: L.todayIso, money: L.money).rise(0)
            let late: [DateBillItem] = MoneyDate.late(L)
            if !late.isEmpty { DateLateCard(items: late, money: L.money).rise(1) }
        case 2:
            DateDebtCard(L: L, months: MoneyDate.debtMonths(L)).rise(0)
            DateNextStepCard(L: L).rise(1)
        default:
            DatePersonButtons(L: L, me: store.me, partnerJoined: store.partnerJoined, toggle: { toggleSeen(L) }).rise(0)
            DateWeekSummaryCard(L: L).rise(1)
            DateReminderCard(L: L, partnerJoined: store.partnerJoined, allowed: allowed, change: { timeSheet = true },
                             turnOn: { turnOnReminder(L.household) }).rise(2)
        }
    }

    private var nextTitle: String {
        switch step {
        case 0: return "Next: bills 📅"
        case 1: return "Next: debts 💳"
        default: return "Finish 💞"
        }
    }

    private var nextRow: some View {
        HStack(spacing: 10) {
            if step > 0 {
                RoundButton(icon: "chevron.left", label: "Back one step", size: 56) { go(step - 1) }
            }
            GlowButton(nextTitle, kind: .primary, full: true, pulse: true, height: 56) { go(step + 1) }
                .accessibilityLabel(step == 0 ? "Next: bills" : (step == 1 ? "Next: debts" : "Finish"))
                .accessibilityHint("Step \(min(4, step + 2)) of 4")
        }
    }

    private func go(_ s: Int) {
        let to = max(0, min(3, s))
        withAnimation(Motion.pick(reduce)) { step = to }
    }

    /// Turns this phone's reminder on: asks for notifications here (in context); if they were
    /// turned off before, opens Twofold's notification settings instead.
    private func turnOnReminder(_ h: Household) {
        Task { @MainActor in
            let ok: Bool = await LocalReminders.requestIfNeeded()
            if ok {
                LocalReminders.set(.moneyDate, on: true)
                MoneyDateReminder.schedule(weekday: MoneyDate.weekday(h), minute: MoneyDate.minute(h))
            } else if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                _ = await UIApplication.shared.open(url, options: [:])
            }
            allowed = await LocalReminders.allowed()
        }
    }

    /// This phone's person marks today's date seen (or not).
    private func toggleSeen(_ L: Ledger) {
        let date: String = MoneyDate.latest(onOrBefore: L.todayIso, weekday: MoneyDate.weekday(L.household))
        let key: String = MoneyDate.seenKey(date, store.me)
        let on: Bool = MoneyDate.seen(L.household, date: date, who: store.me)
        store.updateHousehold(["moneyDateSeen.\(key)": !on])
    }
}

/// The page's background: the ink (or cream) with a lilac light at the top (".zapp").
private struct DatePageBackground: View {
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Tok.bg
                EllipticalGradient(stops: [.init(color: DateTok.pageGlow, location: 0), .init(color: DateTok.pageGlow.opacity(0), location: 0.72)],
                                   center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    .frame(width: g.size.width * 1.8, height: g.size.height * 1.1)
                    .position(x: g.size.width * 0.38, y: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .ignoresSafeArea()
    }
}

// MARK: Small shared parts

/// The two of you as two overlapping dots (mint and lilac).
struct DatePairDots: View {
    var size: CGFloat = 30
    var body: some View {
        HStack(spacing: -size * 0.3) {
            Circle().fill(DateTok.dotA).frame(width: size, height: size)
            Circle().fill(DateTok.dotB).frame(width: size, height: size)
        }
    }
}

/// Four segments, lit up to this step (".pgs").
private struct DateStepBar: View {
    var step: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { (i: Int) in
                segment(on: i <= step)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step + 1) of 4")
    }

    @ViewBuilder private func segment(on: Bool) -> some View {
        if on {
            Capsule().fill(DateTok.limeCyan)
                .frame(height: 5)
                .shadow(color: Color(hex: 0xA0F0C8, opacity: 0.5), radius: 6)
        } else {
            Capsule().fill(DateTok.line).frame(height: 5)
        }
    }
}

/// A card with its own padding (".card" with the board's inline padding).
private struct DateCard<Content: View>: View {
    var insets: EdgeInsets = EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18)
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(insets)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { GlassCardBackground(radius: 34) }
    }
}

/// The big figure (".zbig": 40 semibold, −0.03em).
private struct DateBig: View {
    var text: String
    var size: CGFloat = 40
    var body: some View {
        Text(text).font(.geist(size, .semibold)).tracking(em: -0.03, size: size).monospacedDigit()
            .foregroundStyle(Tok.text)
            .lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// "Today", "Tomorrow", "Tuesday" (this week) or "Sat Dec 19".
private func dateWhen(_ iso: String, _ L: Ledger) -> String {
    let n = L.daysUntil(iso)
    if n == 0 { return "Today" }
    if n == 1 { return "Tomorrow" }
    if n > 1 && n < 7 { return MoneyDate.dayName(MoneyDate.weekday(of: iso)) }
    return MoneyDate.shortDate(iso)
}

// MARK: Step 1: this week

/// The jars on shelves, three to a shelf.
private struct DateShelf: View {
    var jars: [DateJar]
    var money: Money
    var jarHeight: CGFloat

    var body: some View {
        if jars.isEmpty {
            Text("No spending jars yet. Set limits on Budget and they show here.")
                .font(.geist(15)).foregroundStyle(Tok.sub)
                .padding(.horizontal, 4).padding(.vertical, 20)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    shelfRow(row)
                }
            }
        }
    }

    private var rows: [[DateJar]] {
        stride(from: 0, to: jars.count, by: 3).map { (i: Int) -> [DateJar] in Array(jars[i..<min(i + 3, jars.count)]) }
    }

    private func shelfRow(_ row: [DateJar]) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(row) { (j: DateJar) in
                    DateJarView(jar: j, money: money, height: jarHeight)
                        .frame(maxWidth: .infinity)
                }
                ForEach(0..<(3 - row.count), id: \.self) { (_: Int) in
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 6)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [DateTok.shelfTop, DateTok.shelfBottom], startPoint: .top, endPoint: .bottom))
                .frame(height: 10)
                .shadow(color: DateTok.shelfGlow, radius: 13, y: 12)
                .padding(.bottom, 10)
                .accessibilityHidden(true)
        }
    }
}

/// One jar (".jv"): the neck, the glass, the striped band where it was a week ago, the water
/// now (falling from a week ago when it shows), the category's emoji; under it "▼ 764" or
/// "⚠️ 60 over".
private struct DateJarView: View {
    var jar: DateJar
    var money: Money
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var settled = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                glass.padding(.top, 9)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(SafeTok.edge, lineWidth: 1.5))
                    .frame(height: 11)
                    .padding(.horizontal, 14)
            }
            .frame(maxWidth: 118)
            .frame(height: height)
            label
                .padding(.top, 9)
                .padding(.bottom, 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
        .onAppear {
            guard !settled else { return }
            if reduce { settled = true } else {
                withAnimation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 1.4)) { settled = true }
            }
        }
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 32, bottomTrailingRadius: 32,
                               topTrailingRadius: 22, style: .continuous)
    }

    private var glass: some View {
        GeometryReader { g in
            let h: CGFloat = g.size.height
            let nowH: CGFloat = h * CGFloat(jar.nowLevel)
            let wasH: CGFloat = h * CGFloat(jar.wasLevel)
            let shown: CGFloat = settled || reduce ? nowH : max(nowH, wasH)
            ZStack(alignment: .bottom) {
                shape.fill(LinearGradient(colors: [DateTok.glassA, DateTok.glassB, DateTok.glassA],
                                          startPoint: .leading, endPoint: .trailing))
                if wasH > nowH + 0.5 {
                    DateStripes()
                        .fill(DateTok.stripe)
                        .frame(height: wasH - nowH)
                        .overlay(alignment: .top) {
                            DateHLine().stroke(SafeTok.edge, style: StrokeStyle(lineWidth: 2, dash: [4, 3])).frame(height: 2)
                        }
                        .offset(y: -nowH)
                }
                Rectangle().fill(DateTok.water).frame(height: shown)
                Text(jar.icon).font(.system(size: 30)).padding(.bottom, 14)
            }
            .frame(width: g.size.width, height: h)
        }
        .clipShape(shape)
        .overlay { shape.stroke(jar.over ? DateTok.over : SafeTok.edge, lineWidth: 2) }
        .shadow(color: jar.over ? DateTok.over.opacity(0.4) : .clear, radius: 12)
    }

    private var label: some View {
        Text(jar.over ? "⚠️ \(money.num(-jar.leftNow)) over" : "▼ \(money.num(jar.spentWeek))")
            .font(.geist(17, .semibold))
            .monospacedDigit()
            .foregroundStyle(jar.over ? Tok.hot : Tok.text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var voice: String {
        let out: String = "\(money.f(jar.spentWeek)) out this week"
        let left: String = jar.over ? "\(money.f(-jar.leftNow)) over" : "\(money.f(jar.leftNow)) left"
        return "\(jar.name) jar, \(out), \(left)"
    }
}

/// Diagonal stripes ("/" bands 5 wide, every 10).
private struct DateStripes: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let band: CGFloat = 5
        let gap: CGFloat = 10
        var x: CGFloat = rect.minX - rect.height
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + band, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + band + rect.height, y: rect.minY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            p.closeSubpath()
            x += gap
        }
        return p
    }
}

/// A line across the middle of its frame.
private struct DateHLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

/// "Out this week": the total, then a bar a day (130 tall, 104 at most), warmer for more.
private struct DateOutCard: View {
    var days: [DayBar]
    var money: Money

    var body: some View {
        let total: Double = days.reduce(0) { $0 + $1.value }
        DateCard {
            Cap("Out this week")
            DateBig(text: money.num(total)).padding(.top, 10)
            DateWeekBars(days: days)
                .frame(height: 130)
                .padding(.top, 14)
        }
    }
}

private struct DateWeekBars: View {
    var days: [DayBar]
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var grown = false

    var body: some View {
        let top: Double = max(days.map(\.value).max() ?? 0, 0.01)
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(days) { (d: DayBar) in
                bar(d, top: top)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
        .onAppear {
            guard !grown else { return }
            if reduce { grown = true } else { withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.9)) { grown = true } }
        }
    }

    private func bar(_ d: DayBar, top: Double) -> some View {
        let ratio: Double = d.value / top
        let h: CGFloat = d.value > 0 ? max(6, CGFloat(ratio) * 104) : 3
        return VStack(spacing: 7) {
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(DateTok.heat[DateWeekBars.level(ratio)])
                .frame(height: h)
                .scaleEffect(x: 1, y: grown || reduce ? 1 : 0.1, anchor: .bottom)
            Text(String(d.label.prefix(1))).font(.geist(12, .medium)).foregroundStyle(SafeTok.zero)
        }
        .frame(maxWidth: .infinity)
    }

    /// The board's five warmths, by share of the biggest day.
    static func level(_ r: Double) -> Int {
        if r < 0.1 { return 0 }
        if r < 0.26 { return 1 }
        if r < 0.55 { return 2 }
        if r < 0.82 { return 3 }
        return 4
    }

    private var voice: String {
        let parts: [String] = days.map { "\($0.label) \(Int($0.value.rounded()))" }
        return "Spent each day: " + parts.joined(separator: ", ")
    }
}

/// "Left in the jars": what's left, "of 7,000", and a 22pt bar.
private struct DateJarsLeftCard: View {
    var left: Double
    var total: Double
    var money: Money

    var body: some View {
        let ratio: Double = total > 0 ? max(0, min(1, left / total)) : 0
        DateCard {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Cap("Left in the jars")
                    Text(money.num(left)).font(.geist(30, .semibold)).tracking(em: -0.02, size: 30).monospacedDigit()
                        .foregroundStyle(left < 0 ? Tok.hot : Tok.text)
                }
                Spacer(minLength: 8)
                Text("of \(money.num(total))").font(.geist(13)).foregroundStyle(SafeTok.zero)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(DateTok.wash)
                GrowFill(ratio: ratio, style: DateTok.limeCyan)
            }
            .frame(height: 22)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(SafeTok.edge, lineWidth: 1.5))
            .padding(.top, 14)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Left in the jars: \(money.f(left)) of \(money.f(total))")
    }
}

// MARK: Step 2: bills

/// A bill line (".cl"): a round tile, the name and when, the amount.
private struct DateBillRow: View {
    var item: DateBillItem
    var sub: String
    var money: Money
    var late: Bool
    var first: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(item.icon).font(.system(size: 20))
                .frame(width: 40, height: 40)
                .background(Circle().fill(late ? DateTok.orbLate : DateTok.orb))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.geist(15, .medium)).foregroundStyle(Tok.text).lineLimit(1)
                Text(sub).font(.geist(12)).foregroundStyle(SafeTok.zero).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(money.num(item.amount)).font(.geist(17, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
        }
        .frame(minHeight: 54)
        .overlay(alignment: .top) { if !first { Rectangle().fill(DateTok.line).frame(height: 1) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.name), \(sub), \(money.f(item.amount))")
    }
}

/// "Next 7 days": the total, then each bill and the day's debt payments.
private struct DateNextDaysCard: View {
    var items: [DateBillItem]
    var today: String
    var money: Money

    var body: some View {
        let total: Double = items.reduce(0) { $0 + $1.amount }
        DateCard(insets: EdgeInsets(top: 18, leading: 18, bottom: 6, trailing: 18)) {
            Cap("Next 7 days")
            DateBig(text: money.num(total)).padding(.top, 10).padding(.bottom, 12)
            if items.isEmpty {
                Text("Nothing due in the next 7 days.").font(.geist(15)).foregroundStyle(Tok.sub)
                    .padding(.bottom, 12)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                DateBillRow(item: it, sub: sub(it), money: money, late: false, first: i == 0)
            }
        }
    }

    private func sub(_ it: DateBillItem) -> String {
        it.date == today ? "Today" : MoneyDate.dayShort(it.date)
    }
}

/// Anything late, in its own card ("⚠️ Late since Dec 11").
private struct DateLateCard: View {
    var items: [DateBillItem]
    var money: Money

    var body: some View {
        DateCard(insets: EdgeInsets(top: 6, leading: 18, bottom: 6, trailing: 18)) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, it in
                DateBillRow(item: it, sub: "⚠️ Late since \(MoneyDate.monthDay(it.date))", money: money, late: true, first: i == 0)
            }
        }
    }
}

/// The next 7 days as a winding road (Date25DuoBills, a 416 × 530 picture): the two of you at
/// the bottom (today), a letter for each day, and on a day with something due a lilac bubble as
/// big as its amount, with the amount and the day beside it. Late ones sit behind you in pink.
private struct DateRoad: View {
    var items: [DateBillItem]
    var late: [DateBillItem]
    var today: String
    var money: Money
    var nameA: String
    var nameB: String
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var beat = false

    static let box = CGSize(width: 416, height: 530)

    /// One place on the road: a day (1…7 after today) or today itself (0).
    private struct Stop: Identifiable {
        let day: Int
        let iso: String
        let letter: String
        let amount: Double
        let icon: String
        var id: Int { day }
    }

    private var stops: [Stop] {
        let letters: [String] = ["S", "M", "T", "W", "T", "F", "S"]
        return (0...7).map { (k: Int) -> Stop in
            let iso: String = Period.addDays(today, k)
            let mine: [DateBillItem] = items.filter { $0.date == iso }
            let amt: Double = mine.reduce(0) { $0 + $1.amount }
            let icon: String = mine.max(by: { $0.amount < $1.amount })?.icon ?? ""
            let wd: Int = MoneyDate.weekday(of: iso) - 1
            return Stop(day: k, iso: iso, letter: letters[max(0, min(6, wd))], amount: amt, icon: icon)
        }
    }

    var body: some View {
        let all: [Stop] = stops
        let biggest: Double = max(all.map(\.amount).max() ?? 0, 0.01)
        let lateSum: Double = late.reduce(0) { $0 + $1.amount }
        GeometryReader { g in
            let s: CGFloat = g.size.width / DateRoad.box.width
            ZStack(alignment: .topLeading) {
                road(s)
                ForEach(all) { (st: Stop) in
                    stopView(st, s: s, biggest: biggest)
                }
                if lateSum > 0 { lateBubble(s) }
                pair(s)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .aspectRatio(DateRoad.box.width / DateRoad.box.height, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice(all))
        .onAppear { startBeat() }
        .onChange(of: reduce) { _, _ in startBeat() }
    }

    private func startBeat() {
        if reduce {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { beat = false }
        } else if !beat {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { beat = true }
        }
    }

    private var pulse: Bool { beat && !reduce }

    private func road(_ s: CGFloat) -> some View {
        ZStack {
            DateRoadShape().stroke(DateTok.roadOuter, style: StrokeStyle(lineWidth: 60 * s, lineCap: .round))
            DateRoadShape().stroke(DateTok.roadInner, style: StrokeStyle(lineWidth: 44 * s, lineCap: .round))
            DateRoadShape().stroke(DateTok.roadDash, style: StrokeStyle(lineWidth: 2.5 * s, lineCap: .round, dash: [2 * s, 14 * s]))
        }
    }

    /// Where a day sits along the road, in pieces of the path (the board's places: tomorrow
    /// most of the way up the first bend, then half a piece a day; today just past you).
    private static func along(_ day: Int) -> Double {
        if day == 0 { return 0.42 }
        if day == 1 { return 0.62 }
        return Double(day) / 2
    }

    @ViewBuilder private func stopView(_ st: Stop, s: CGFloat, biggest: Double) -> some View {
        let p: CGPoint = DateRoadShape.point(DateRoad.along(st.day))
        if st.amount > 0 {
            let r: CGFloat = 19 + 41 * CGFloat((st.amount / biggest).squareRoot())
            let isTop: Bool = st.amount >= biggest - 0.005
            Text(st.icon).font(.system(size: r * s))
                .frame(width: 2 * r * s, height: 2 * r * s)
                .background(Circle().fill(DateTok.orb))
                .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 2.5))
                .scaleEffect(isTop && pulse ? 1.08 : 1)
                .position(x: p.x * s, y: p.y * s)
            stopLabel(st, at: p, r: r, s: s)
        } else if st.day > 0 {
            Text(st.letter).font(.geist(14, .semibold)).foregroundStyle(DateTok.markerInk)
                .frame(width: 30 * s, height: 30 * s)
                .background(Circle().fill(DateTok.marker))
                .position(x: p.x * s, y: p.y * s)
        }
    }

    /// The amount (21 semibold) over the day (14), right of the bubble, or left of it on the
    /// road's right-hand bends.
    private func stopLabel(_ st: Stop, at p: CGPoint, r: CGFloat, s: CGFloat) -> some View {
        let leftSide: Bool = p.x > 250
        let w: CGFloat = 120
        let x: CGFloat = leftSide ? (p.x - r - 10) * s - w / 2 : (p.x + r + 10) * s + w / 2
        let when: String = st.day == 0 ? "Today" : MoneyDate.dayShort(st.iso)
        return VStack(alignment: leftSide ? .trailing : .leading, spacing: 2) {
            Text(money.num(st.amount)).font(.geist(21, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
            Text(when).font(.geist(14)).foregroundStyle(SafeTok.zero)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: w, alignment: leftSide ? .trailing : .leading)
        .position(x: x, y: p.y * s)
    }

    private func lateBubble(_ s: CGFloat) -> some View {
        let p: CGPoint = DateRoadShape.point(0.3)
        let icon: String = late.max(by: { $0.amount < $1.amount })?.icon ?? "⚠️"
        return ZStack(alignment: .topTrailing) {
            Text(icon).font(.system(size: 24 * s))
                .frame(width: 48 * s, height: 48 * s)
                .background(Circle().fill(DateTok.orbLate))
                .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 2))
            Text("!").font(.system(size: 14 * s, weight: .bold)).foregroundStyle(DateTok.over)
                .frame(width: 20 * s, height: 20 * s)
                .background(Circle().fill(Color(hex: 0x08110D)))
                .offset(x: 6 * s, y: -6 * s)
        }
        .scaleEffect(pulse ? 1.08 : 1)
        .position(x: (p.x + 10) * s, y: (p.y + 12) * s)
    }

    /// The two of you at the start of the road, swaying a little.
    private func pair(_ s: CGFloat) -> some View {
        HStack(spacing: -14 * s) {
            DateFaceDot(color: DateTok.dotA, size: 42 * s)
            DateFaceDot(color: DateTok.dotB, size: 42 * s)
        }
        .rotationEffect(.degrees(pulse ? 4 : (reduce ? 0 : -4)), anchor: .bottom)
        .position(x: 61 * s, y: 498 * s)
    }

    private func voice(_ all: [Stop]) -> String {
        var parts: [String] = ["The next 7 days"]
        for st in all where st.amount > 0 {
            let names: String = items.filter { $0.date == st.iso }.map(\.name).joined(separator: " and ")
            let when: String = st.day == 0 ? "Today" : MoneyDate.dayShort(st.iso)
            parts.append("\(when), \(names), \(money.f(st.amount))")
        }
        if all.allSatisfy({ $0.amount <= 0 }) { parts.append("nothing due") }
        for it in late { parts.append("\(it.name), \(money.f(it.amount)), is late") }
        return parts.joined(separator: ". ")
    }
}

/// The road's path in the 416 × 530 picture: `M60 520C60 440 350 470 350 390S60 330 60 252
/// 350 210 350 130 210 50 210 20`, as four cubic pieces.
private struct DateRoadShape: Shape {
    typealias Piece = (a: CGPoint, b: CGPoint, c: CGPoint, d: CGPoint)

    static let pieces: [Piece] = [
        (CGPoint(x: 60, y: 520), CGPoint(x: 60, y: 440), CGPoint(x: 350, y: 470), CGPoint(x: 350, y: 390)),
        (CGPoint(x: 350, y: 390), CGPoint(x: 350, y: 310), CGPoint(x: 60, y: 330), CGPoint(x: 60, y: 252)),
        (CGPoint(x: 60, y: 252), CGPoint(x: 60, y: 174), CGPoint(x: 350, y: 210), CGPoint(x: 350, y: 130)),
        (CGPoint(x: 350, y: 130), CGPoint(x: 350, y: 50), CGPoint(x: 210, y: 50), CGPoint(x: 210, y: 20)),
    ]

    func path(in rect: CGRect) -> Path {
        let sx: CGFloat = rect.width / DateRoad.box.width
        let sy: CGFloat = rect.height / DateRoad.box.height
        func pt(_ q: CGPoint) -> CGPoint { CGPoint(x: rect.minX + q.x * sx, y: rect.minY + q.y * sy) }
        var p = Path()
        p.move(to: pt(DateRoadShape.pieces[0].a))
        for piece in DateRoadShape.pieces {
            p.addCurve(to: pt(piece.d), control1: pt(piece.b), control2: pt(piece.c))
        }
        return p
    }

    /// A point along the road, `u` in pieces (0 at the start, 4 at the end).
    static func point(_ u: Double) -> CGPoint {
        let k: Int = max(0, min(3, Int(u.rounded(.down))))
        let t: CGFloat = CGFloat(max(0, min(1, u - Double(k))))
        let q: Piece = pieces[k]
        let m: CGFloat = 1 - t
        let w0: CGFloat = m * m * m
        let w1: CGFloat = 3 * m * m * t
        let w2: CGFloat = 3 * m * t * t
        let w3: CGFloat = t * t * t
        let x: CGFloat = w0 * q.a.x + w1 * q.b.x + w2 * q.c.x + w3 * q.d.x
        let y: CGFloat = w0 * q.a.y + w1 * q.b.y + w2 * q.c.y + w3 * q.d.y
        return CGPoint(x: x, y: y)
    }
}

/// A small round face: a coloured dot with two eyes (the road's start); on the steps' top it
/// smiles too (Date25DuoDebts: eyes 2pt up, `q5 5 10 0` 7pt under the middle, in a 54pt dot).
private struct DateFaceDot: View {
    var color: Color
    var size: CGFloat
    var smile: Bool = false

    var body: some View {
        Circle().fill(color)
            .overlay(Circle().stroke(Color.white, lineWidth: max(1, size / 21)))
            .overlay {
                // Smiling, the eyes sit closer, as drawn (15pt apart in the 54pt dot).
                HStack(spacing: size * (smile ? 0.18 : 0.26)) {
                    Circle().fill(DateTok.markerInk).frame(width: size * 0.1, height: size * 0.1)
                    Circle().fill(DateTok.markerInk).frame(width: size * 0.1, height: size * 0.1)
                }
                .offset(y: smile ? -size * 0.037 : 0)
            }
            .overlay {
                if smile {
                    // The same Q curve as the big coins' smile (DateCoinFace), in 54ths.
                    Canvas { ctx, sz in
                        let k: CGFloat = sz.width / 54
                        let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                        var mouth = Path()
                        mouth.move(to: CGPoint(x: c.x - 5 * k, y: c.y + 7 * k))
                        mouth.addQuadCurve(to: CGPoint(x: c.x + 5 * k, y: c.y + 7 * k), control: CGPoint(x: c.x, y: c.y + 12 * k))
                        ctx.stroke(mouth, with: .color(DateTok.markerInk), style: StrokeStyle(lineWidth: 2.4 * k, lineCap: .round))
                    }
                }
            }
            .frame(width: size, height: size)
    }
}

// MARK: Step 3: debts

/// What's owed at the end of each month as steps going down (Date25DuoDebts, 416 × 500): the
/// first total on its step, the drop on each later one, this month's step lit with its total and
/// the two of you on top.
private struct DebtStairs: View {
    var months: [DebtMonth]
    var money: Money
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var beat = false

    static let box = CGSize(width: 416, height: 500)
    private static let floor: CGFloat = 470

    var body: some View {
        if months.allSatisfy({ $0.total <= 0.5 }) {
            VStack(alignment: .leading, spacing: 6) {
                Text("No debts 🎉").font(.geist(20, .semibold)).foregroundStyle(Tok.text)
                Text("Nothing to step down. Add a loan or a card on Debts and its steps show here.")
                    .font(.geist(15)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4).padding(.vertical, 20)
        } else {
            stairs
        }
    }

    private var stairs: some View {
        let shown: [DebtMonth] = Array(months.suffix(4))
        let tops: [CGFloat] = DebtStairs.tops(shown)
        return GeometryReader { g in
            let s: CGFloat = g.size.width / DebtStairs.box.width
            ZStack(alignment: .topLeading) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, m in
                    step(i, m, shown: shown, top: tops[i], s: s)
                }
                if let last = tops.last {
                    pair(s, x: DebtStairs.x(shown.count - 1, of: shown.count) + 54, top: last)
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .aspectRatio(DebtStairs.box.width / DebtStairs.box.height, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice(shown))
        .onAppear { startBeat() }
        .onChange(of: reduce) { _, _ in startBeat() }
    }

    private func startBeat() {
        if reduce {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { beat = false }
        } else if !beat {
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { beat = true }
        }
    }

    /// Where each step's top is: the most owed at 96, the least at 342 (the board's staircase).
    static func tops(_ ms: [DebtMonth]) -> [CGFloat] {
        let hi: Double = ms.map(\.total).max() ?? 0
        let lo: Double = ms.map(\.total).min() ?? 0
        return ms.map { (m: DebtMonth) -> CGFloat in
            guard hi - lo > 0.5 else { return 220 }
            return 342 - CGFloat((m.total - lo) / (hi - lo)) * 246
        }
    }

    /// A step's left edge: 108 wide, 100 apart, centred when there are fewer than four.
    static func x(_ i: Int, of n: Int) -> CGFloat { 4 + CGFloat(i) * 100 + CGFloat(4 - n) * 50 }

    private func step(_ i: Int, _ m: DebtMonth, shown: [DebtMonth], top: CGFloat, s: CGFloat) -> some View {
        let last: Bool = i == shown.count - 1
        let x0: CGFloat = DebtStairs.x(i, of: shown.count)
        let h: CGFloat = DebtStairs.floor - top
        let shape = UnevenRoundedRectangle(topLeadingRadius: 14 * s, bottomLeadingRadius: 0, bottomTrailingRadius: 0,
                                           topTrailingRadius: 14 * s, style: .continuous)
        let fill: LinearGradient = last
            ? LinearGradient(stops: [.init(color: DateTok.lime, location: 0), .init(color: DateTok.cyan.opacity(0.75), location: 0.6),
                                     .init(color: DateTok.cyan.opacity(0.2), location: 1)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [DateTok.cyan.opacity(0.55), DateTok.cyan.opacity(0.05)], startPoint: .top, endPoint: .bottom)
        let drop: Double? = i > 0 ? shown[i - 1].total - m.total : nil
        return ZStack(alignment: .topLeading) {
            shape.fill(fill)
                .overlay(shape.stroke(Color.white.opacity(0.35), lineWidth: 1.5))
                .frame(width: 108 * s, height: h * s)
                .position(x: (x0 + 54) * s, y: (top + h / 2) * s)
            RoundedRectangle(cornerRadius: 3.5 * s)
                .fill(Color(hex: last ? 0xF6FFD8 : 0xCFF3F8))
                .frame(width: 108 * s, height: 7 * s)
                .position(x: (x0 + 54) * s, y: (top + 3.5) * s)
            Text(m.label).font(.geist(14)).foregroundStyle(SafeTok.zero)
                .position(x: (x0 + 54) * s, y: 488 * s)
            if let drop {
                badge(drop, lit: last)
                    .position(x: (x0 + 54) * s, y: (top + 44) * s)
                if last {
                    Text(money.num(m.total)).font(.geist(21, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: 104 * s)
                        .position(x: (x0 + 54) * s, y: (top + 88) * s)
                }
            } else {
                Text(money.num(m.total)).font(.geist(18, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: 100 * s)
                    .position(x: (x0 + 54) * s, y: (top + 42) * s)
            }
        }
    }

    /// "▼ 3,020" in a dark pill (this month's in lime on ink); "▲" in pink when more is owed.
    private func badge(_ drop: Double, lit: Bool) -> some View {
        let up: Bool = drop < -0.5
        let text: String = "\(up ? "▲" : "▼") \(money.num(abs(drop)))"
        let ink: Color = up ? DateTok.over : (lit ? DateTok.lime : Color.white)
        return Text(text).font(.geist(14, .semibold)).monospacedDigit().foregroundStyle(ink)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(Color(hex: 0x08110D, opacity: lit ? 1 : 0.45)))
    }

    private func pair(_ s: CGFloat, x: CGFloat, top: CGFloat) -> some View {
        HStack(spacing: -14 * s) {
            DateFaceDot(color: DateTok.dotA, size: 54 * s, smile: true)
            DateFaceDot(color: DateTok.dotB, size: 54 * s, smile: true)
        }
        .rotationEffect(.degrees(beat && !reduce ? 4 : (reduce ? 0 : -4)), anchor: .bottom)
        .position(x: x * s, y: (top - 27) * s)
    }

    private func voice(_ ms: [DebtMonth]) -> String {
        let parts: [String] = ms.map { "\($0.label) \(money.f($0.total))" }
        return "What’s owed at the end of each month: " + parts.joined(separator: ", ")
    }
}

/// "Since November ▼ 3,060": every debt in one bar, as wide as what's left on it, and the
/// list under it.
private struct DateDebtCard: View {
    var L: Ledger
    var months: [DebtMonth]

    private struct Slice: Identifiable {
        let id: String
        let name: String
        let icon: String
        let color: Color
        let balance: Double
    }

    var body: some View {
        let slices: [Slice] = L.allDebts.sorted { $0.balance > $1.balance }.map { (d: DebtLine) -> Slice in
            Slice(id: d.id, name: PayoffLook.short(d.id, L), icon: PayoffLook.icon(d.id, L), color: PayoffLook.color(d.id, L), balance: d.balance)
        }
        let down: Double? = MoneyDate.downSinceLastMonth(months)
        let prevName: String = DateKit.monthName(DateKit.addMonths(L.calendarYm, -1))
        DateCard {
            Cap(down == nil ? "What’s owed" : "Since \(prevName)")
            headline(down: down)
                .padding(.top, 10)
            if !slices.isEmpty {
                stack(slices)
                    .frame(height: 46)
                    .padding(.top, 14)
                    .accessibilityHidden(true)
                legend(slices)
                    .padding(.top, 16)
            } else {
                Text("No debts. Nothing to step down.").font(.geist(15)).foregroundStyle(Tok.sub).padding(.top, 8)
            }
        }
    }

    @ViewBuilder private func headline(down: Double?) -> some View {
        if let down {
            let up: Bool = down < -0.5
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(up ? "▲" : "▼").font(.geist(30, .semibold)).foregroundStyle(up ? Tok.hot : Tok.cap)
                    .accessibilityHidden(true)
                DateBig(text: L.money.num(abs(down)))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(up ? "\(L.money.f(-down)) more owed than at the end of last month"
                                   : "\(L.money.f(down)) less owed than at the end of last month")
        } else {
            DateBig(text: L.money.num(L.allDebts.reduce(0) { $0 + $1.balance }))
        }
    }

    private func stack(_ slices: [Slice]) -> some View {
        GeometryReader { g in
            let total: Double = max(slices.reduce(0) { $0 + $1.balance }, 0.01)
            let gaps: CGFloat = 3 * CGFloat(max(0, slices.count - 1))
            let room: CGFloat = max(0, g.size.width - gaps)
            let raw: [CGFloat] = slices.map { max(9, room * CGFloat($0.balance / total)) }
            let sum: CGFloat = max(raw.reduce(0, +), 1)
            let k: CGFloat = min(1, room / sum)
            HStack(spacing: 3) {
                ForEach(Array(slices.enumerated()), id: \.element.id) { i, sl in
                    piece(sl, i: i, n: slices.count, width: raw[i] * k, share: sl.balance / total)
                }
            }
        }
    }

    private func piece(_ sl: Slice, i: Int, n: Int, width: CGFloat, share: Double) -> some View {
        let first: Bool = i == 0
        let last: Bool = i == n - 1
        let shape = UnevenRoundedRectangle(topLeadingRadius: first ? 20 : 8, bottomLeadingRadius: first ? 20 : 8,
                                           bottomTrailingRadius: last ? 14 : 8, topTrailingRadius: last ? 14 : 8,
                                           style: .continuous)
        return ZStack {
            shape.fill(sl.color)
            if share > 0.12 { Text(sl.icon).font(.system(size: 17)) }
        }
        .frame(width: width)
    }

    private func legend(_ slices: [Slice]) -> some View {
        let cols: [GridItem] = [GridItem(.flexible(), spacing: 14, alignment: .leading), GridItem(.flexible(), alignment: .leading)]
        return LazyVGrid(columns: cols, alignment: .leading, spacing: 10) {
            ForEach(slices) { (sl: Slice) in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(sl.color).frame(width: 12, height: 12)
                    Text(sl.name).font(.geist(14)).foregroundStyle(Tok.text).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(L.money.num(sl.balance)).font(.geist(14, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(sl.name), \(L.money.f(sl.balance)) left")
            }
        }
    }
}

/// "Next step down": the next debt payment, when and how much.
private struct DateNextStepCard: View {
    var L: Ledger

    var body: some View {
        let next = MoneyDate.nextDebtPayment(L)
        DateCard(insets: EdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18)) {
            HStack(spacing: 12) {
                Text("💳").font(.system(size: 28)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next step down").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    Text(next.map { dateWhen($0.date, L) } ?? "No payment coming up")
                        .font(.geist(13)).foregroundStyle(SafeTok.zero)
                }
                Spacer(minLength: 8)
                if let next {
                    Text(L.money.num(next.amount)).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).monospacedDigit()
                        .foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: Step 4: done

/// Who's seen today's date, from the household.
private struct DateSeen {
    let date: String
    let a: Bool
    let b: Bool
    let me: Who
    let partnerJoined: Bool

    init(_ L: Ledger, me: Who, partnerJoined: Bool) {
        let d: String = MoneyDate.latest(onOrBefore: L.todayIso, weekday: MoneyDate.weekday(L.household))
        date = d
        a = MoneyDate.seen(L.household, date: d, who: .a)
        b = MoneyDate.seen(L.household, date: d, who: .b)
        self.me = me
        self.partnerJoined = partnerJoined
    }

    func seen(_ w: Who) -> Bool { w == .b ? b : a }
    var partner: Who { me == .a ? .b : .a }
    var mine: Bool { seen(me) }
    /// Both have seen it (or you, while your partner hasn't joined).
    var all: Bool { mine && (seen(partner) || !partnerJoined) }
}

/// The two coins (tap yours), "All seen" / "One to go" / "Seen it all?", and your last dates.
private struct DateDoneLeft: View {
    var L: Ledger
    var me: Who
    var partnerJoined: Bool
    var coin: CGFloat
    var toggle: () -> Void

    var body: some View {
        let seen = DateSeen(L, me: me, partnerJoined: partnerJoined)
        VStack(spacing: 0) {
            DateCoins(L: L, seen: seen, size: coin, toggle: toggle)
                .padding(.top, 22)
                .padding(.bottom, 18)
            VStack(spacing: 10) {
                Text(big(seen)).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                Text(small(seen)).font(.geist(16)).foregroundStyle(SafeTok.zero)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            DateHistoryCard(L: L)
                .padding(.top, 26)
        }
    }

    private func big(_ s: DateSeen) -> String {
        if s.all { return "All seen" }
        if s.mine || s.seen(s.partner) { return "One to go" }
        return "Seen it all?"
    }

    private func small(_ s: DateSeen) -> String {
        if s.all { return "See you next \(MoneyDate.dayName(MoneyDate.weekday(L.household)))" }
        if s.mine { return "Waiting for \(L.name(s.partner))" }
        return "Tap your coin"
    }
}

/// The two big coins (".cc"): yours lights when you tap it; your partner's lights from their
/// phone. Both lit: they waltz a little and confetti floats round them.
private struct DateCoins: View {
    var L: Ledger
    var seen: DateSeen
    var size: CGFloat
    var toggle: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var waltz = false

    var body: some View {
        ZStack {
            if seen.all { DateConfetti(float: waltz && !reduce).allowsHitTesting(false) }
            HStack(spacing: -18) {
                coin(.a)
                coin(.b)
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { startWaltz() }
        .onChange(of: seen.all) { _, _ in startWaltz() }
        .onChange(of: reduce) { _, _ in startWaltz() }
    }

    private func startWaltz() {
        if reduce || !seen.all {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { waltz = false }
        } else if !waltz {
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { waltz = true }
        }
    }

    private func coin(_ w: Who) -> some View {
        let lit: Bool = seen.seen(w)
        let mine: Bool = w == seen.me
        let name: String = L.name(w)
        let dir: CGFloat = w == .a ? 1 : -1
        let moving: Bool = waltz && seen.all && !reduce
        return Button { if mine { toggle() } } label: {
            ZStack(alignment: .bottomTrailing) {
                DateCoinFace(who: w, size: size)
                    .grayscale(lit ? 0 : 0.75)
                    .brightness(lit ? 0 : (scheme == .light ? 0.05 : -0.4))
                    .opacity(!lit && scheme == .light ? 0.55 : 1)
                    .shadow(color: lit ? glow(w) : .clear, radius: 30)
                if lit {
                    Text("✓").font(.system(size: 24, weight: .bold)).foregroundStyle(DateTok.lime)
                        .frame(width: 46, height: 46)
                        .background(Circle().fill(Color(hex: 0x08110D)))
                        .overlay(Circle().stroke(DateTok.lime, lineWidth: 3))
                        .offset(x: -10, y: -6)
                }
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .disabled(!mine)
        .offset(x: moving ? 9 * dir : 0)
        .rotationEffect(.degrees(moving ? 6 * Double(dir) : 0))
        .animation(reduce ? nil : .easeOut(duration: 0.5), value: lit)
        .accessibilityLabel("\(name), \(lit ? "seen" : "not seen yet")")
        .accessibilityHint(mine ? (lit ? "Double-tap to mark not seen" : "Double-tap when you’ve seen it all")
                                : "\(name) taps this on their own phone")
        .accessibilityAddTraits(lit ? .isSelected : [])
    }

    private func glow(_ w: Who) -> Color {
        w == .a ? Color(hex: 0x8CF0C8, opacity: 0.5) : Color(hex: 0xD6A0F5, opacity: 0.5)
    }
}

/// A big coin's face: mint or lilac glass, an inner ring, two eyes, a smile and rosy cheeks.
private struct DateCoinFace: View {
    var who: Who
    var size: CGFloat

    var body: some View {
        let stops: [Color] = who == .a
            ? [Color(hex: 0xE6FFF4), Color(hex: 0x9FE8CF), Color(hex: 0x2E8E72)]
            : [Color(hex: 0xFCEBFF), Color(hex: 0xDDB0F5), Color(hex: 0x8A5BD0)]
        ZStack {
            Circle().fill(RadialGradient(colors: stops, center: UnitPoint(x: 0.42, y: 0.34), startRadius: 0, endRadius: size * 0.62))
            Circle().fill(RadialGradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0)],
                                         center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: size * 0.26))
            Circle().inset(by: size * 0.09).stroke(Color.white.opacity(0.45), lineWidth: 1.5)
            Canvas { ctx, sz in
                let k: CGFloat = sz.width / 178
                let ink = Color(hex: 0x14231C)
                ctx.fill(Path(ellipseIn: CGRect(x: (68 - 5.5) * k, y: (92 - 7.5) * k, width: 11 * k, height: 15 * k)), with: .color(ink))
                ctx.fill(Path(ellipseIn: CGRect(x: (110 - 5.5) * k, y: (92 - 7.5) * k, width: 11 * k, height: 15 * k)), with: .color(ink))
                var smile = Path()
                smile.move(to: CGPoint(x: 77 * k, y: 110 * k))
                smile.addQuadCurve(to: CGPoint(x: 101 * k, y: 110 * k), control: CGPoint(x: 89 * k, y: 123 * k))
                ctx.stroke(smile, with: .color(ink), style: StrokeStyle(lineWidth: 5 * k, lineCap: .round))
                let cheek = Color(hex: 0xFF9FB2, opacity: 0.45)
                ctx.fill(Path(ellipseIn: CGRect(x: 46 * k, y: 100 * k, width: 16 * k, height: 16 * k)), with: .color(cheek))
                ctx.fill(Path(ellipseIn: CGRect(x: 116 * k, y: 100 * k, width: 16 * k, height: 16 * k)), with: .color(cheek))
            }
        }
        .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 2))
        .frame(width: size, height: size)
    }
}

/// Bits of confetti round the coins (".cft"), floating a little unless Reduce Motion is on.
private struct DateConfetti: View {
    var float: Bool

    private struct Bit {
        let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, angle: Double, color: UInt32, group: Int
    }

    private static let bits: [Bit] = [
        Bit(x: 0.42, y: 0.94, w: 11, h: 4, angle: 137, color: 0xD8F59A, group: 0),
        Bit(x: 0.13, y: 0.42, w: 10, h: 4, angle: 54, color: 0xF5A0A4, group: 0),
        Bit(x: 0.06, y: 0.11, w: 9, h: 7, angle: 61, color: 0xD8F59A, group: 0),
        Bit(x: 0.13, y: 0.63, w: 9, h: 4, angle: 31, color: 0xF5A0A4, group: 0),
        Bit(x: 0.29, y: 0.04, w: 10, h: 7, angle: 56, color: 0xD8F59A, group: 0),
        Bit(x: 0.07, y: 0.63, w: 7, h: 6, angle: 36, color: 0xF3C86B, group: 0),
        Bit(x: 0.68, y: 0.15, w: 10, h: 6, angle: 46, color: 0xF5A0A4, group: 0),
        Bit(x: 0.14, y: 0.66, w: 10, h: 5, angle: 24, color: 0xDDB0F5, group: 0),
        Bit(x: 0.63, y: 0.94, w: 8, h: 7, angle: 116, color: 0xF5A0A4, group: 1),
        Bit(x: 0.46, y: 0.09, w: 7, h: 5, angle: 147, color: 0xD8F59A, group: 1),
        Bit(x: 0.39, y: 0.94, w: 8, h: 7, angle: 155, color: 0xDDB0F5, group: 1),
        Bit(x: 0.11, y: 0.15, w: 10, h: 7, angle: 87, color: 0x8FE3F0, group: 1),
        Bit(x: 0.20, y: 0.94, w: 6, h: 4, angle: 146, color: 0xF5A0A4, group: 1),
        Bit(x: 0.10, y: 0.95, w: 6, h: 6, angle: 170, color: 0xF3C86B, group: 1),
        Bit(x: 0.10, y: 0.08, w: 11, h: 6, angle: 114, color: 0xF5A0A4, group: 1),
        Bit(x: 0.45, y: 0.04, w: 9, h: 4, angle: 73, color: 0x8FE3F0, group: 1),
        Bit(x: 0.12, y: 0.20, w: 9, h: 7, angle: 71, color: 0xF5A0A4, group: 2),
        Bit(x: 0.86, y: 0.44, w: 7, h: 5, angle: 45, color: 0xD8F59A, group: 2),
        Bit(x: 0.20, y: 0.09, w: 6, h: 7, angle: 46, color: 0xF5A0A4, group: 2),
        Bit(x: 0.34, y: 0.04, w: 7, h: 7, angle: 94, color: 0xF5A0A4, group: 2),
        Bit(x: 0.77, y: 0.89, w: 7, h: 4, angle: 143, color: 0xF3C86B, group: 2),
        Bit(x: 0.50, y: 0.94, w: 9, h: 4, angle: 162, color: 0xF3C86B, group: 2),
        Bit(x: 0.72, y: 0.04, w: 8, h: 4, angle: 53, color: 0xD8F59A, group: 2),
    ]

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                ForEach(0..<DateConfetti.bits.count, id: \.self) { (i: Int) in
                    piece(DateConfetti.bits[i], in: g.size)
                }
            }
        }
        .padding(.top, -16)
        .padding(.bottom, -10)
        .accessibilityHidden(true)
    }

    private func piece(_ b: Bit, in size: CGSize) -> some View {
        let lift: CGFloat = b.group == 1 ? 7 : (b.group == 2 ? -6 : 5)
        return RoundedRectangle(cornerRadius: 2)
            .fill(Color(hex: b.color))
            .frame(width: b.w, height: b.h)
            .rotationEffect(.degrees(b.angle))
            .position(x: b.x * size.width, y: b.y * size.height + (float ? lift : -lift * 0.7))
    }
}

/// "Your last dates": the last five, a pair of coins for each one you both saw, dashed rings
/// for the others; the last is "Today" when today is the date.
private struct DateHistoryCard: View {
    var L: Ledger

    var body: some View {
        DateCard(insets: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)) {
            Cap("Your last dates")
            MoneyDateLastFive(L: L)
                .padding(.top, 14)
        }
    }
}

/// The last five money dates in a row (also on Us two › Money date): a pair of coins for each
/// one you both saw, dashed rings for the others; the last is "Today" when today is the date.
struct MoneyDateLastFive: View {
    var L: Ledger

    var body: some View {
        let wd: Int = MoneyDate.weekday(L.household)
        let dates: [String] = MoneyDate.recent(5, upTo: L.todayIso, weekday: wd)
        HStack(alignment: .top, spacing: 6) {
            ForEach(dates, id: \.self) { (d: String) in
                entry(d)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func entry(_ d: String) -> some View {
        let both: Bool = MoneyDate.seen(L.household, date: d, who: .a) && MoneyDate.seen(L.household, date: d, who: .b)
        let label: String = d == L.todayIso ? "Today" : MoneyDate.monthDay(d)
        return VStack(spacing: 8) {
            HStack(spacing: -9) {
                mini(both, DateTok.dotA)
                mini(both, DateTok.dotB)
            }
            Text(label).font(.geist(12)).foregroundStyle(SafeTok.zero).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(both ? "both of you saw it" : "not both seen")")
    }

    @ViewBuilder private func mini(_ lit: Bool, _ color: Color) -> some View {
        if lit {
            Circle()
                .fill(RadialGradient(colors: [Color.white, color], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 16))
                .frame(width: 26, height: 26)
        } else {
            Circle().stroke(SafeTok.edge, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .frame(width: 26, height: 26)
        }
    }
}

/// Your name and your partner's (".tap2"): yours you tap; theirs says it's on their phone.
private struct DatePersonButtons: View {
    var L: Ledger
    var me: Who
    var partnerJoined: Bool
    var toggle: () -> Void

    var body: some View {
        let seen = DateSeen(L, me: me, partnerJoined: partnerJoined)
        HStack(spacing: 10) {
            person(.a, seen)
            person(.b, seen)
        }
    }

    private func person(_ w: Who, _ seen: DateSeen) -> some View {
        let lit: Bool = seen.seen(w)
        let mine: Bool = w == me
        let name: String = L.name(w)
        let sub: String = lit ? "✓ Seen" : (mine ? "Tap when seen" : (partnerJoined ? "On \(name)’s phone" : "Not joined yet"))
        let litFill: LinearGradient = w == .a
            ? LinearGradient(colors: [Color(hex: 0xF6FFFA), Color(hex: 0xC8F3E1)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(hex: 0xFDF4FF), Color(hex: 0xE6CDF8)], startPoint: .top, endPoint: .bottom)
        return Button { if mine { toggle() } } label: {
            VStack(spacing: 4) {
                Text(name).font(.geist(17, .semibold)).foregroundStyle(lit ? Color(hex: 0x08110D) : Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(sub).font(.geist(12)).foregroundStyle(lit ? Color(hex: 0x33463D) : SafeTok.zero)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 84)
            .background {
                if lit {
                    RoundedRectangle(cornerRadius: 26, style: .continuous).fill(litFill)
                } else {
                    RoundedRectangle(cornerRadius: 26, style: .continuous).fill(DateTok.wash)
                        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(DateTok.line, lineWidth: 1.5))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .disabled(!mine)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(lit ? "seen" : "not seen yet")")
        .accessibilityHint(mine ? (lit ? "Double-tap to mark not seen" : "Double-tap when you’ve seen it all")
                                : "\(name) taps this on their own phone")
        .accessibilityAddTraits(.isButton)
    }
}

/// "This week": left in the jars, bills in the next 7 days, debts down since last month.
private struct DateWeekSummaryCard: View {
    var L: Ledger

    var body: some View {
        let left: Double = SpendingJars.left(L)
        let bills: Double = MoneyDate.upcoming(L).reduce(0) { $0 + $1.amount }
        let down: Double? = MoneyDate.downSinceLastMonth(MoneyDate.debtMonths(L, count: 2))
        DateCard {
            Cap("This week")
            VStack(spacing: 14) {
                line("🫙", "Left in jars", L.money.num(left))
                line("📅", "Bills next", L.money.num(bills))
                line("💳", down.map { $0 < -0.5 ? "Debts up" : "Debts down" } ?? "Debts down",
                     down.map { L.money.num(abs($0)) } ?? "—")
            }
            .padding(.top, 14)
        }
    }

    private func line(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(icon).font(.system(size: 26)).accessibilityHidden(true)
            Text(title).font(.geist(16, .medium)).foregroundStyle(Tok.text)
            Spacer(minLength: 8)
            Text(value).font(.geist(19, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 🔔 the next date and the time, with Change.
@MainActor
private struct DateReminderCard: View {
    var L: Ledger
    var partnerJoined: Bool
    var allowed: Bool?
    var change: () -> Void
    var turnOn: () -> Void

    var body: some View {
        let h = L.household
        let wd: Int = MoneyDate.weekday(h)
        let next: String = MoneyDate.next(after: L.todayIso, weekday: wd)
        let time: String = MoneyDate.timeLabel(MoneyDate.minute(h))
        DateCard(insets: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)) {
            HStack(spacing: 12) {
                Text("🔔").font(.system(size: 26)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(MoneyDate.shortDate(next)).font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    Text("\(time), \(note)").font(.geist(13)).foregroundStyle(SafeTok.zero)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                GlowButton("Change", compact: true, height: 44, fontSize: 14, hPad: 16, action: change)
                    .accessibilityHint("The day and time for both of you, and this phone’s reminder")
            }
            if off {
                Button(action: turnOn) {
                    Text("Remind me on this phone").font(.geist(14, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.leading, 38)
                .padding(.bottom, -10)
                .accessibilityHint("Turns on a notification at the money date’s time")
            }
        }
    }

    /// This phone won't remind: its switch is off or notifications aren't allowed (yet).
    private var off: Bool { !LocalReminders.isOn(.moneyDate) || allowed == false }

    private var note: String {
        if !LocalReminders.isOn(.moneyDate) { return "reminder off on this phone" }
        if allowed == false { return "notifications off on this phone" }
        return partnerJoined ? "both phones" : "this phone"
    }
}

// MARK: Change the day and time

/// The day (seven chips) and time for both of you, and this phone's reminder switch. Saving
/// asks for notification permission here, in context, when the reminder is on.
@MainActor
struct MoneyDateTimeSheet: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var day: Int = MoneyDate.defaultWeekday
    @State private var time: Date = Date()
    @State private var remind: Bool = true
    @State private var denied = false
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Money date").font(.geist(17, .semibold)).foregroundStyle(Tok.text).accessibilityAddTraits(.isHeader)
                    Spacer()
                    GlowButton("Save", kind: .primary, compact: true) { save() }
                }
                Cap("Day").padding(.top, 4)
                FlowRow(spacing: 8) {
                    ForEach(1...7, id: \.self) { (d: Int) in
                        Chip(String(MoneyDate.dayName(d).prefix(3)), on: day == d, compact: true) { day = d }
                            .accessibilityLabel(MoneyDate.dayName(d))
                    }
                }
                Cap("Time").padding(.top, 4)
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .tint(Tok.cap)
                SwitchRow(title: "Remind me on this phone", sub: "A notification at that time, every week", isOn: $remind, first: true)
                if denied {
                    Text("Notifications are off for Twofold. Turn them on in the iPhone’s Settings › Notifications › Twofold.")
                        .font(.geist(13)).foregroundStyle(Tok.hot)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("The day and time are the same for both of you. Each phone reminds its own person.")
                    .font(.geist(12)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(Tok.text)
        .onAppear { load() }
        .presentationDetents([.large])
        .glassSheetBackground()
        .presentationDragIndicator(.visible)
    }

    private func load() {
        guard !loaded, let h = store.household else { return }
        loaded = true
        day = MoneyDate.weekday(h)
        let m: Int = MoneyDate.minute(h)
        time = DateKit.cal.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        remind = LocalReminders.isOn(.moneyDate)
    }

    private func save() {
        let c = DateKit.cal.dateComponents([.hour, .minute], from: time)
        let minute: Int = (c.hour ?? 20) * 60 + (c.minute ?? 0)
        store.updateHousehold(["moneyDateDay": day, "moneyDateMinute": minute])
        LocalReminders.set(.moneyDate, on: remind)
        guard remind else { dismiss(); return }
        let d: Int = day
        Task { @MainActor in
            let ok: Bool = await LocalReminders.requestIfNeeded()
            if ok {
                MoneyDateReminder.schedule(weekday: d, minute: minute)
                dismiss()
            } else {
                denied = true
            }
        }
    }
}

// MARK: Today's card

/// On the money date, on Today: the two of you, "Money date tonight · 8:00 PM", and Start
/// (or "All seen" and Look again once you both have).
@MainActor
struct TodayMoneyDateCard: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let seen = DateSeen(L, me: store.me, partnerJoined: store.partnerJoined)
        let minute: Int = MoneyDate.minute(L.household)
        let time: String = MoneyDate.timeLabel(minute)
        let title: String = seen.all ? "Money date · all seen" : (minute >= 17 * 60 ? "Money date tonight" : "Money date today")
        let sub: String = subtitle(seen, time: time)
        HStack(spacing: 14) {
            DatePairDots(size: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(sub).font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            GlowButton(seen.all ? "Look again" : "Start", kind: seen.all ? .glass : .primary, compact: true,
                       pulse: !seen.mine) { router.open(.moneyDate) }
                .accessibilityHint("Opens the money date")
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 28)
    }

    private func subtitle(_ seen: DateSeen, time: String) -> String {
        if seen.all { return "See you next \(MoneyDate.dayName(MoneyDate.weekday(L.household)))" }
        if seen.mine { return "You’ve seen it · waiting for \(L.name(seen.partner))" }
        return "\(time) · jars, bills ahead, debts"
    }
}
