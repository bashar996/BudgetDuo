import SwiftUI

/// Home › Money date (board MacDate, Night, Paper and Small): everything the iPhone's money date
/// shows in four steps, on one page (`MoneyDate`, Model).
/// - Left: the two coins in a lilac room, "Seen it all?" / "One to go" / "All seen", and a button
///   for each of you. You light only your own coin (the button or the coin itself); your
///   partner's lights when theirs syncs. It's stored as the iPhone stores it, one field per date
///   and person (`moneyDateSeen.2026-12-12:A`), so neither device overwrites the other. Under it
///   your last five dates.
/// - Right: the jars since a week ago (how full each is now over stripes where it was, what went
///   out of it, "3,732 left" in all), out this week (a bar a day), the next 7 days (a bubble on
///   each day something is due, as big as its amount, anything late in pink behind today, and the
///   next money date), and the debts since last month (each debt's bar with the part paid off
///   since striped, and the drop on each; the next step down under them).
/// - The toolbar: the day and time of the money date for both of you (`moneyDateDay`,
///   `moneyDateMinute`). Reminders stay on the phone (one reminder per person, not two).
/// Reduce Motion: the coins don't sway and the confetti doesn't float.
@MainActor
struct MacMoneyDatePage: View {
    @Environment(HouseholdStore.self) private var store

    /// The page's lilac light (Date25's ".zapp").
    static let glow = PageGlow.own(night: 0x463C78, paper: 0xCDBEF0)

    var body: some View {
        if let L = store.ledger() {
            MacScreen(glow: MacMoneyDatePage.glow, minHeight: 600) {
                MacDateWhen(L: L)
            } content: {
                MacDateContent(L: L)
            }
        }
    }
}

// MARK: The day and time (toolbar)

/// "📅 Saturdays · 8:00 PM": the money date's day and time for both of you.
@MainActor
private struct MacDateWhen: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store

    private static let times: [Int] = [9 * 60, 12 * 60, 17 * 60, 18 * 60, 19 * 60, 20 * 60, 20 * 60 + 30, 21 * 60, 22 * 60]

    var body: some View {
        let h = L.household
        let wd: Int = MoneyDate.weekday(h)
        let minute: Int = MoneyDate.minute(h)
        let label: String = "📅 " + MoneyDate.dayName(wd) + "s · " + MoneyDate.timeLabel(minute)
        Menu {
            Picker("Day", selection: Binding<Int>(get: { wd }, set: { (v: Int) in store.updateHousehold(["moneyDateDay": v]) })) {
                ForEach(1...7, id: \.self) { d in Text(MoneyDate.dayName(d) + "s").tag(d) }
            }
            Picker("Time", selection: Binding<Int>(get: { minute }, set: { (v: Int) in store.updateHousehold(["moneyDateMinute": v]) })) {
                ForEach(MacDateWhen.options(minute), id: \.self) { m in Text(MoneyDate.timeLabel(m)).tag(m) }
            }
        } label: {
            Text(label).font(.geist(14, .medium)).foregroundStyle(Tok.text)
                .padding(.horizontal, 14).frame(height: 38)
                .navGlass(radius: 19)
                .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("The money date’s day and time, for both of you")
        .accessibilityLabel("Money date, \(MoneyDate.dayName(wd))s at \(MoneyDate.timeLabel(minute)). Change the day or time")
    }

    /// The usual times, with the one set now among them.
    static func options(_ now: Int) -> [Int] {
        (times.contains(now) ? times : (times + [now])).sorted()
    }
}

// MARK: The page

@MainActor
private struct MacDateContent: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(\.macScreenSize) private var size
    @Environment(\.macNarrow) private var narrow

    private var gap: CGFloat { narrow ? 12 : 16 }
    private var short: Bool { size.height > 0 && size.height < 700 }

    var body: some View {
        let seen = MacDateSeen(L, me: store.me, partnerJoined: store.partnerJoined)
        MacColumns([.flex(0.9, min: 360), .flex(1.12, min: 420)], spacing: gap) {
            VStack(spacing: gap) {
                MacDateCoinsCard(L: L, seen: seen, toggle: toggleSeen)
                    .frame(maxHeight: .infinity)
                    .rise(0)
                MacDateHistory(L: L).rise(1)
            }
            VStack(spacing: gap) {
                MacDateJarsCard(L: L).rise(1)
                HStack(spacing: gap) {
                    MacDateOutCard(L: L)
                    MacDateNextCard(L: L)
                }
                .frame(maxHeight: .infinity)
                .rise(2)
                MacDateDebtsCard(L: L, rows: short ? 4 : 5).rise(3)
            }
        }
    }

    /// This device's person marks this week's date seen (or not): one field, as the iPhone writes it.
    private func toggleSeen() {
        let date: String = MoneyDate.latest(onOrBefore: L.todayIso, weekday: MoneyDate.weekday(L.household))
        let key: String = MoneyDate.seenKey(date, store.me)
        let on: Bool = MoneyDate.seen(L.household, date: date, who: store.me)
        store.updateHousehold(["moneyDateSeen.\(key)": !on])
        let name: String = L.name(store.me)
        AccessibilityNotification.Announcement(on ? "\(name), not seen yet" : "\(name), seen").post()
    }
}

/// Who's seen this week's date, from the household.
private struct MacDateSeen {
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

// MARK: Left: the coins

@MainActor
private struct MacDateCoinsCard: View {
    var L: Ledger
    var seen: MacDateSeen
    var toggle: () -> Void
    @Environment(\.macNarrow) private var narrow

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        GeometryReader { g in
            let w: CGFloat = g.size.width, h: CGFloat = g.size.height
            let bottom: CGFloat = narrow ? 190 : 210
            let scene: CGFloat = max(140, h - bottom)
            let coin: CGFloat = max(90, min(158, scene * 0.5, w * 0.31))
            let pedY: CGFloat = scene * 0.8
            ZStack(alignment: .topLeading) {
                MacCoinRoom(tint: .lilac, pedestal: pedY / max(1, h), pedestalWidth: coin * 2.6, sparkle: false)
                if seen.all {
                    MacDateConfetti()
                        .frame(width: coin * 2.6, height: coin * 1.4)
                        .position(x: w / 2, y: pedY - coin * 0.6)
                }
                coins(coin)
                    .position(x: w / 2, y: pedY - coin * 0.46)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    words
                }
                .frame(width: w, height: h)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Tok.cardBorder, lineWidth: 1))
        .frame(minHeight: 400)
    }

    private func coins(_ size: CGFloat) -> some View {
        MacClock(paused: !seen.all) { t in
            let sway: CGFloat = CGFloat(sin(t * 2 * .pi / 6))
            HStack(spacing: size * 0.06) {
                coin(.a, size: size, sway: sway)
                coin(.b, size: size, sway: -sway)
            }
        }
    }

    /// A coin: yours is a button (it lights or goes out); your partner's lights from their device.
    @ViewBuilder
    private func coin(_ w: Who, size: CGFloat, sway: CGFloat) -> some View {
        let lit: Bool = seen.seen(w)
        let face = MacFaceCoin(who: w, size: size, lit: lit)
            .shadow(color: lit ? (w == .a ? Color(hex: 0x8CF0C8, opacity: 0.5) : Color(hex: 0xD6A0F5, opacity: 0.5)) : .clear, radius: 26)
            .rotationEffect(.degrees(Double(sway) * 5))
            .offset(x: sway * 6)
            .macAnimation(.easeOut(duration: 0.5), value: lit)
        if w == seen.me {
            Button(action: toggle) { face.contentShape(Circle()) }
                .buttonStyle(PressStyle(scale: 0.96))
                .help(lit ? "Mark as not seen" : "Light up your coin")
                .accessibilityLabel("Your coin, \(L.name(w)), \(lit ? "seen" : "not seen yet")")
                .accessibilityHint(lit ? "Marks it not seen" : "Marks that you’ve seen it all")
        } else {
            face
                .help(theirsNote(w))
                .accessibilityHidden(true)
        }
    }

    private func theirsNote(_ w: Who) -> String {
        let name: String = L.name(w)
        if !seen.partnerJoined { return "\(name) hasn’t joined yet" }
        return seen.seen(w) ? "\(name) has seen it" : "Lights when \(name) taps theirs"
    }

    private var big: String {
        if seen.all { return "All seen" }
        if seen.mine || seen.seen(seen.partner) { return "One to go" }
        return "Seen it all?"
    }

    private var small: String {
        if seen.all { return "See you next \(MoneyDate.dayName(MoneyDate.weekday(L.household)))" }
        if seen.mine { return "Waiting for \(L.name(seen.partner))’s coin" }
        if seen.seen(seen.partner) { return "\(L.name(seen.partner)) has seen it. Light up your coin" }
        return "Light up your coin"
    }

    private var words: some View {
        VStack(spacing: 0) {
            Text(big).font(.geist(narrow ? 36 : 40, .semibold)).tracking(em: -0.03, size: 40)
                .foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            Text(small).font(.geist(14)).foregroundStyle(MacEveryTok.mute)
                .padding(.top, 6)
            HStack(spacing: 12) {
                person(.a)
                person(.b)
            }
            .padding(.top, narrow ? 18 : 24)
            .padding(.horizontal, narrow ? 18 : 26)
        }
        .multilineTextAlignment(.center)
        .padding(.bottom, narrow ? 20 : 24)
    }

    /// "🙂 I’ve seen it" for you, the partner's name for them; lit, "✓ Seen" on their colour.
    @ViewBuilder
    private func person(_ w: Who) -> some View {
        let lit: Bool = seen.seen(w)
        let mine: Bool = w == seen.me
        let name: String = L.name(w)
        let text: String = lit ? "✓ Seen" : (mine ? "I’ve seen it" : (seen.partnerJoined ? name : name + " · not joined"))
        let fill: LinearGradient = w == .a
            ? LinearGradient(colors: [Color(hex: 0xF6FFFA), Color(hex: 0xC8F3E1)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(hex: 0xFDF4FF), Color(hex: 0xE6CDF8)], startPoint: .top, endPoint: .bottom)
        let label = HStack(spacing: 10) {
            MacFaceCoin(who: w, size: 26, lit: true)
            Text(text).font(.geist(15, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(lit ? MacEveryTok.ink : Tok.text)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: 200, minHeight: 50)
        .frame(maxWidth: .infinity)
        .background {
            if lit {
                Capsule().fill(fill)
            } else {
                Capsule().fill(MacEveryTok.wash).overlay(Capsule().strokeBorder(MacEveryTok.edge, lineWidth: 1))
            }
        }
        .macAnimation(.easeOut(duration: 0.3), value: lit)
        if mine {
            Button(action: toggle) { label.contentShape(Capsule()) }
                .buttonStyle(PressStyle(scale: 0.96))
                .help(lit ? "Mark as not seen" : "Light up your coin")
                .accessibilityLabel("\(name), \(lit ? "seen" : "not seen yet")")
                .accessibilityHint(lit ? "Marks it not seen" : "Marks that you’ve seen it all")
                .accessibilityAddTraits(lit ? .isSelected : [])
        } else {
            label
                .help(theirsNote(w))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name), \(lit ? "seen" : "not seen yet"). \(seen.partnerJoined ? "\(name) taps this on their own phone or Mac" : "\(name) hasn’t joined yet")")
        }
    }
}

/// A few bits of confetti round the coins once you've both seen it; they drift a little
/// (Reduce Motion: still).
private struct MacDateConfetti: View {
    private static let bits: [(x: CGFloat, y: CGFloat, w: CGFloat, c: UInt32)] = [
        (0.06, 0.18, 6, 0x8FE3F0), (0.14, 0.46, 5, 0xD8F59A), (0.22, 0.10, 7, 0xF5A0A4), (0.30, 0.62, 5, 0xDDB0F5),
        (0.40, 0.04, 6, 0x9FE8CF), (0.52, 0.22, 5, 0xF3E56B), (0.62, 0.06, 7, 0x8FE3F0), (0.72, 0.40, 5, 0xF5A0A4),
        (0.82, 0.12, 6, 0xD8F59A), (0.92, 0.30, 5, 0xDDB0F5), (0.18, 0.82, 5, 0xF3E56B), (0.86, 0.70, 6, 0x9FE8CF),
    ]

    var body: some View {
        MacClock { t in
            GeometryReader { g in
                ZStack {
                    ForEach(Array(MacDateConfetti.bits.enumerated()), id: \.offset) { pair in
                        let b = pair.element
                        let drift: CGFloat = CGFloat(sin(t * 0.8 + Double(pair.offset))) * 4
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color(hex: b.c, opacity: 0.85))
                            .frame(width: b.w, height: b.w * 1.3)
                            .rotationEffect(.degrees(Double(pair.offset) * 23))
                            .position(x: g.size.width * b.x, y: g.size.height * b.y + drift)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Your last five money dates: a pair of coins for each one you both saw, faded for the others;
/// the last is "Today" when today is the date.
@MainActor
private struct MacDateHistory: View {
    var L: Ledger

    var body: some View {
        let wd: Int = MoneyDate.weekday(L.household)
        let dates: [String] = MoneyDate.recent(5, upTo: L.todayIso, weekday: wd)
        HStack(alignment: .top, spacing: 6) {
            ForEach(dates, id: \.self) { d in
                let both: Bool = MoneyDate.seen(L.household, date: d, who: .a) && MoneyDate.seen(L.household, date: d, who: .b)
                let label: String = d == L.todayIso ? "Today" : MoneyDate.monthDay(d)
                VStack(spacing: 8) {
                    MacCoinPairMini(size: 28, litA: both, litB: both)
                        .opacity(both ? 1 : 0.45)
                    Text(label).font(.geist(12)).foregroundStyle(MacEveryTok.mute).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(label), \(both ? "both of you saw it" : "not both seen")")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your last dates")
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }
}

// MARK: Right: jars

@MainActor
private struct MacDateJarsCard: View {
    var L: Ledger
    @Environment(\.macNarrow) private var narrow

    var body: some View {
        let jars: [DateJar] = MoneyDate.jars(L)
        let left: Double = SpendingJars.left(L)
        let since: String = "Jars since last " + MoneyDate.dayName(MoneyDate.weekday(of: L.todayIso))
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Cap(since)
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(L.money.num(left)).font(.geist(21, .semibold)).tracking(em: -0.02, size: 21).monospacedDigit()
                        .foregroundStyle(left < 0 ? Tok.hot : Tok.text)
                    Text(left < 0 ? "over" : "left").font(.geist(12)).foregroundStyle(MacEveryTok.mute)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(left < 0 ? "\(L.money.f(-left)) over in all the jars" : "\(L.money.f(left)) left in all the jars")
            }
            if jars.isEmpty {
                Text("No spending jars yet. Set limits on Budget and they line up here.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
            } else {
                GeometryReader { g in
                    let fit: Int = max(1, Int((g.size.width + 8) / 52))
                    let shown: [DateJar] = Array(jars.prefix(jars.count > fit ? fit - 1 : fit))
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(shown) { j in MacDateJar(jar: j, money: L.money).frame(maxWidth: .infinity) }
                        if jars.count > shown.count {
                            Text("+\(jars.count - shown.count)").font(.geist(14, .semibold)).foregroundStyle(MacEveryTok.mute)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .help(jars.suffix(jars.count - shown.count).map(\.name).joined(separator: ", "))
                                .accessibilityLabel("\(jars.count - shown.count) more jars on Budget")
                        }
                    }
                }
                .frame(height: narrow ? 82 : 90)
            }
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }
}

/// One jar on the money date: a lid, the glass with the water now over stripes where it was a
/// week ago, its emoji, and "▼ 764" (what went out this week), "Full", or "⚠️ 60" (over).
private struct MacDateJar: View {
    var jar: DateJar
    var money: Money

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 13, bottomTrailingRadius: 13,
                                           topTrailingRadius: 10, style: .continuous)
        let tone: Color = Tok.pastel(jar.id)
        VStack(spacing: 7) {
            VStack(spacing: 2) {
                Capsule().fill(LinearGradient(colors: [Color(hex: 0x8D9692), Color(hex: 0x59605D)], startPoint: .top, endPoint: .bottom))
                    .frame(height: 7)
                    .padding(.horizontal, 10)
                GeometryReader { g in
                    let h: CGFloat = g.size.height
                    let nowH: CGFloat = h * CGFloat(jar.nowLevel)
                    let wasH: CGFloat = h * CGFloat(jar.wasLevel)
                    ZStack(alignment: .bottom) {
                        shape.fill(MacEveryTok.wash)
                        if wasH > nowH + 0.5 {
                            MacStripes(gap: 5)
                                .stroke(MacEveryTok.edge, lineWidth: 1.2)
                                .frame(height: wasH - nowH)
                                .clipped()
                                .offset(y: -nowH)
                        }
                        Rectangle()
                            .fill(LinearGradient(colors: [tone, tone.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                            .frame(height: nowH)
                        Text(jar.icon).font(.system(size: 17)).padding(.bottom, 5)
                    }
                    .frame(width: g.size.width, height: h)
                }
                .clipShape(shape)
                .overlay(shape.stroke(jar.over ? Color(hex: 0xF5A0A4) : MacEveryTok.edge, lineWidth: 1.5))
            }
            .frame(maxWidth: 56)
            Text(caption).font(.geist(13, .semibold)).monospacedDigit()
                .foregroundStyle(jar.over ? Tok.hot : Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
    }

    private var caption: String {
        if jar.over { return "⚠️ \(money.num(-jar.leftNow))" }
        if jar.spentWeek < 0.5 { return jar.nowLevel >= 0.999 ? "Full" : "▼ 0" }
        return "▼ \(money.num(jar.spentWeek))"
    }

    private var voice: String {
        let left: String = jar.over ? "\(money.f(-jar.leftNow)) over" : "\(money.f(jar.leftNow)) left"
        return "\(jar.name), \(money.f(jar.spentWeek)) out this week, \(left)"
    }
}

// MARK: Right: out this week

@MainActor
private struct MacDateOutCard: View {
    var L: Ledger

    private static let heat: [Color] = [Color(hex: 0xFBE6C8), Color(hex: 0xF9C48E), Color(hex: 0xF2946A), Color(hex: 0xC93F57), Color(hex: 0xA3246A)]

    var body: some View {
        let days: [DayBar] = MoneyDate.outThisWeek(L)
        let total: Double = days.reduce(0) { $0 + $1.value }
        let top: Double = max(days.map(\.value).max() ?? 0, 0.01)
        VStack(alignment: .leading, spacing: 6) {
            Cap("Out this week")
            Text(L.money.num(total)).font(.geist(32, .semibold)).tracking(em: -0.03, size: 32).monospacedDigit()
                .foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.6)
            GeometryReader { g in
                let room: CGFloat = max(20, g.size.height - 40)
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(days) { d in
                        let ratio: Double = d.value / top
                        let last: Bool = d.id == days.count - 1
                        VStack(spacing: 5) {
                            Spacer(minLength: 0)
                            if d.value > 0 {
                                Text(L.money.num(d.value)).font(.geist(11, last ? .semibold : .regular)).monospacedDigit()
                                    .foregroundStyle(last ? Tok.text : MacEveryTok.mute)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                            }
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(MacDateOutCard.heat[MacDateOutCard.level(ratio)])
                                .frame(height: d.value > 0 ? max(8, CGFloat(ratio) * room) : 3)
                            Text(String(d.label.prefix(1))).font(.geist(12, last ? .semibold : .medium))
                                .foregroundStyle(last ? Tok.text : MacEveryTok.mute)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Out this week, \(L.money.f(total)): " + days.map { "\($0.label) \(L.money.f($0.value))" }.joined(separator: ", "))
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }

    /// The board's five warmths, by share of the biggest day.
    static func level(_ r: Double) -> Int {
        if r < 0.1 { return 0 }
        if r < 0.26 { return 1 }
        if r < 0.55 { return 2 }
        if r < 0.82 { return 3 }
        return 4
    }
}

// MARK: Right: the next 7 days

/// One day's bubble on the next 7 days: what's due that day (its biggest item's emoji), the late
/// ones together behind today, or the next money date.
private struct MacDateBubble: Identifiable {
    enum Kind { case bill, debt, late, date }
    let id: String
    /// 0…7 from today (as `MoneyDate.upcoming`: today and the 7 days after it); -1 late.
    let day: Int
    let icon: String
    let amount: Double
    let names: [String]
    let kind: Kind
}

@MainActor
private struct MacDateNextCard: View {
    var L: Ledger

    var body: some View {
        let items: [DateBillItem] = MoneyDate.upcoming(L)
        let late: [DateBillItem] = MoneyDate.late(L)
        let total: Double = items.reduce(0) { $0 + $1.amount }
        let bubbles: [MacDateBubble] = MacDateNextCard.bubbles(items, late: late, L)
        VStack(alignment: .leading, spacing: 6) {
            Cap("Next 7 days")
            Text(L.money.num(total)).font(.geist(32, .semibold)).tracking(em: -0.03, size: 32).monospacedDigit()
                .foregroundStyle(Tok.text).lineLimit(1).minimumScaleFactor(0.6)
            if !late.isEmpty {
                Text("⚠️ \(late.count) late · \(L.money.num(late.reduce(0) { $0 + $1.amount }))")
                    .font(.geist(12, .medium)).foregroundStyle(Tok.hot).lineLimit(1)
            }
            GeometryReader { g in
                road(bubbles, size: g.size)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(voice(items, late: late, total: total))
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }

    private func road(_ bubbles: [MacDateBubble], size: CGSize) -> some View {
        let w: CGFloat = size.width, h: CGFloat = size.height
        let lineY: CGFloat = h - 26
        let lane: CGFloat = w / 8
        let biggest: Double = max(bubbles.filter { $0.kind != .date }.map(\.amount).max() ?? 0, 1)
        let maxD: CGFloat = min(lane * 2.1, max(40, lineY - 30), 92)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(MacEveryTok.line).frame(width: w, height: 2).position(x: w / 2, y: lineY)
            ForEach(0..<8, id: \.self) { i in
                let iso: String = Period.addDays(L.todayIso, i)
                let has: Bool = bubbles.contains { $0.day == i }
                if !has {
                    Circle().fill(MacEveryTok.mute.opacity(0.6)).frame(width: 7, height: 7)
                        .position(x: lane * (CGFloat(i) + 0.5), y: lineY)
                }
                Text(MacDateNextCard.letter(iso)).font(.geist(12, i == 0 ? .semibold : .medium))
                    .foregroundStyle(i == 0 ? Tok.text : MacEveryTok.mute)
                    .position(x: lane * (CGFloat(i) + 0.5), y: lineY + 16)
            }
            ForEach(bubbles) { b in
                let d: CGFloat = b.kind == .date ? 30 : max(30, maxD * CGFloat((b.amount / biggest).squareRoot()))
                let x: CGFloat = b.day < 0 ? max(d / 2, lane * 0.5) : lane * (CGFloat(b.day) + 0.5)
                let cy: CGFloat = lineY - d / 2 - 2
                VStack(spacing: 4) {
                    if b.kind != .date {
                        Text(L.money.num(b.amount)).font(.geist(13, .semibold)).monospacedDigit()
                            .foregroundStyle(b.kind == .late ? Tok.hot : Tok.text)
                            .lineLimit(1).fixedSize()
                    }
                    Text(b.icon).font(.system(size: d * 0.42))
                        .frame(width: d, height: d)
                        .background(Circle().fill(MacDateNextCard.orb(b.kind)))
                        .overlay(Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.5))
                        .shadow(color: Color.black.opacity(0.18), radius: 6, y: 3)
                }
                .help(b.names.joined(separator: ", "))
                .position(x: x, y: cy - (b.kind == .date ? 0 : 10))
            }
        }
        .frame(width: w, height: h)
    }

    /// The day's letter ("S", "M" …).
    static func letter(_ iso: String) -> String {
        let wd: Int = MoneyDate.weekday(of: iso) - 1
        return String(DateKit.weekdays[max(0, min(6, wd))].prefix(1))
    }

    static func orb(_ k: MacDateBubble.Kind) -> RadialGradient {
        let c: [Color]
        switch k {
        case .debt: c = [Color(hex: 0xFFF4F4), Color(hex: 0xFFD3D6), Color(hex: 0xF2A3AC)]
        case .bill: c = [Color(hex: 0xF4FCFF), Color(hex: 0xBFE9F7), Color(hex: 0x6FC4E4)]
        case .late: c = [Color(hex: 0xFFE4E5), Color(hex: 0xF5A0A4), Color(hex: 0xD35E67)]
        case .date: c = [Color(hex: 0xFBF6FF), Color(hex: 0xE3D2FA), Color(hex: 0xB59BEA)]
        }
        return RadialGradient(colors: c, center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 46)
    }

    /// One bubble a day (its biggest item's emoji, the day's total), the late ones together
    /// behind today, and the next money date when it falls in the week.
    private static func bubbles(_ items: [DateBillItem], late: [DateBillItem], _ L: Ledger) -> [MacDateBubble] {
        var out: [MacDateBubble] = []
        var byDay: [Int: [DateBillItem]] = [:]
        for it in items { byDay[max(0, min(7, L.daysUntil(it.date))), default: []].append(it) }
        for (day, list) in byDay {
            guard let top = list.max(by: { $0.amount < $1.amount }) else { continue }
            out.append(MacDateBubble(id: "d\(day)", day: day, icon: top.icon, amount: list.reduce(0) { $0 + $1.amount },
                                     names: list.map(\.name), kind: list.contains { $0.debt } ? .debt : .bill))
        }
        if let top = late.max(by: { $0.amount < $1.amount }) {
            out.append(MacDateBubble(id: "late", day: -1, icon: top.icon, amount: late.reduce(0) { $0 + $1.amount },
                                     names: late.map { "\($0.name), late since \(MoneyDate.monthDay($0.date))" }, kind: .late))
        }
        let next: String = MoneyDate.next(after: L.todayIso, weekday: MoneyDate.weekday(L.household))
        let nd: Int = L.daysUntil(next)
        if nd >= 0 && nd <= 7 && byDay[nd] == nil {
            out.append(MacDateBubble(id: "date", day: nd, icon: "🥂", amount: 0, names: ["Next money date"], kind: .date))
        }
        return out.sorted { $0.day < $1.day }
    }

    private func voice(_ items: [DateBillItem], late: [DateBillItem], total: Double) -> String {
        var s: String = "Next 7 days, \(L.money.f(total))"
        if items.isEmpty { s += ", nothing due" }
        for it in items {
            let n: Int = L.daysUntil(it.date)
            let when: String = n == 0 ? "today" : (n == 1 ? "tomorrow" : "on " + MoneyDate.dayName(MoneyDate.weekday(of: it.date)))
            s += ". \(it.name), \(L.money.f(it.amount)) \(when)"
        }
        for it in late { s += ". \(it.name), \(L.money.f(it.amount)), late since \(MoneyDate.monthDay(it.date))" }
        return s + "."
    }
}

// MARK: Right: debts

@MainActor
private struct MacDateDebtsCard: View {
    var L: Ledger
    var rows: Int

    var body: some View {
        let lines: [DebtDrop] = DebtDrops.lines(L)
        let down: Double? = DebtDrops.total(lines)
        let shown: [DebtDrop] = Array(lines.suffix(rows))
        let scale: Double = max(lines.map(\.top).max() ?? 0, 0.01)
        let next: (date: String, amount: Double)? = MoneyDate.nextDebtPayment(L)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Cap(down == nil ? "What’s owed" : "Debts since last month")
                Spacer(minLength: 8)
                headline(lines, down: down)
            }
            if lines.isEmpty {
                Text("No debts. Nothing to step down.").font(.geist(14)).foregroundStyle(Tok.sub)
            }
            VStack(spacing: 8) {
                ForEach(shown) { d in row(d, scale: scale) }
            }
            if lines.count > shown.count || next != nil {
                HStack(spacing: 6) {
                    if let next {
                        Text("Next step down: \(MacDateDebtsCard.when(next.date, L)), \(L.money.num(next.amount))")
                    }
                    Spacer(minLength: 0)
                    if lines.count > shown.count { Text("and \(lines.count - shown.count) smaller") }
                }
                .font(.geist(12)).foregroundStyle(MacEveryTok.mute).lineLimit(1)
            }
        }
        .glassCard(vertical: 16, horizontal: 18, radius: 24)
    }

    @ViewBuilder
    private func headline(_ lines: [DebtDrop], down: Double?) -> some View {
        if let down {
            let up: Bool = down < -0.5
            Text((up ? "▲ " : "▼ ") + L.money.num(abs(down)))
                .font(.geist(21, .semibold)).tracking(em: -0.02, size: 21).monospacedDigit()
                .foregroundStyle(up ? Tok.hot : Tok.text)
                .accessibilityLabel(up ? "\(L.money.f(-down)) more owed than at the end of last month"
                                       : "\(L.money.f(down)) less owed than at the end of last month")
        } else {
            let owed: Double = lines.reduce(0) { $0 + $1.now }
            Text(L.money.num(owed)).font(.geist(21, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                .accessibilityLabel("\(L.money.f(owed)) owed")
        }
    }

    private func row(_ d: DebtDrop, scale: Double) -> some View {
        let color: Color = MacDebtLook.color(d.id, L)
        let drop: Double = d.drop ?? 0
        return HStack(spacing: 12) {
            Text(MacDebtLook.icon(d.id, L)).font(.system(size: 17))
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(MacEveryTok.wash)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(MacEveryTok.line, lineWidth: 1)))
                .accessibilityHidden(true)
            GeometryReader { g in
                let w: CGFloat = g.size.width
                let nowW: CGFloat = w * CGFloat(d.now / scale)
                let paidW: CGFloat = drop > 0 ? w * CGFloat(drop / scale) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(MacEveryTok.wash)
                    if paidW > 0.5 {
                        MacStripes(gap: 5)
                            .stroke(MacEveryTok.edge, lineWidth: 1.4)
                            .frame(width: nowW + paidW)
                            .clipShape(Capsule())
                    }
                    Capsule().fill(color).frame(width: max(d.now > 0 ? 8 : 0, nowW))
                }
            }
            .frame(height: 14)
            .accessibilityHidden(true)
            Text(caption(d)).font(.geist(14, .semibold)).monospacedDigit()
                .foregroundStyle(drop < -0.5 ? Tok.hot : Tok.text)
                .frame(minWidth: 70, alignment: .trailing)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(minHeight: 30)
        .help("\(d.name): \(L.money.f(d.now)) left")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice(d))
    }

    private func caption(_ d: DebtDrop) -> String {
        guard let drop = d.drop else { return "New" }
        if d.now < 0.005 { return "Paid off" }
        if drop < -0.5 { return "▲ " + L.money.num(-drop) }
        return "▼ " + L.money.num(max(0, drop))
    }

    private func voice(_ d: DebtDrop) -> String {
        let left: String = d.now < 0.005 ? "paid off" : "\(L.money.f(d.now)) left"
        guard let drop = d.drop else { return "\(d.name), \(left), new this month" }
        if drop < -0.5 { return "\(d.name), \(left), \(L.money.f(-drop)) more than last month" }
        return "\(d.name), \(left), down \(L.money.f(max(0, drop))) since last month"
    }

    /// "today", "tomorrow", "Tuesday" (this week) or "Sat Dec 19".
    static func when(_ iso: String, _ L: Ledger) -> String {
        let n = L.daysUntil(iso)
        if n == 0 { return "today" }
        if n == 1 { return "tomorrow" }
        if n > 1 && n < 7 { return MoneyDate.dayName(MoneyDate.weekday(of: iso)) }
        return MoneyDate.shortDate(iso)
    }
}
