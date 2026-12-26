import SwiftUI
import UIKit

// Settings › Reminders (Rem26Duo, Rem26Fold, Rem26Up and their Paper twins): this phone's
// switches, quiet time and what each notification looks like (Note26All). Everything here is
// per phone (UserDefaults, through `LocalReminders`); nothing is shared with the other phone.
//
// Open Duo: left, the reminders on by default ("Evening nudge", "Payday", "Still want it?",
// "Renewal check", "Bill due" (fix 17)), then "Switch on if you like" ("Money date", "Match
// your bank", "Missing amount"); right, the picked reminder's notification with its buttons, quiet time (a 24-hour
// dial, − / + for when it starts and ends, "Waits until 8 AM") and "One a day at most".
// Folded and upright: the lists, quiet time, one a day, then the notification.
// Tap a row to see its notification; the switch turns it on or off (turning one on asks for
// notifications here, in context, the first time). Nothing moves with Reduce Motion (the cards
// don't rise, the switch doesn't slide; nothing else animates).

/// Rem26's colours (Night, Paper).
enum RemLook {
    /// `--zl`, `--zw`, `--zg`, `--zm`.
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let ghost = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    static let mute = Color.dyn(0xA3ACA8, 0x56605B)
    /// The picked row's ring.
    static let ring = Color.dyn(0xD8F59A, 0x1B6B52)
    static let lime = Color(hex: 0xD8F59A)
    static let cyan = Color(hex: 0x8FE3F0)
    static let ink = Color(hex: 0x08110D)
    static let switchGlow = Color(hex: 0x96F0C8, opacity: 0.35)
    /// The quiet dial (the same in both looks).
    static let track = Color(hex: 0x8A938F, opacity: 0.28)
    static let arc = Color(hex: 0x8C7BE8)
    static let tick = Color(hex: 0x8A938F)
    static let moon = Color(hex: 0x1B2260)
    static let sun = Color(hex: 0xFFF3C4)
    /// The notification preview's glass (on its own purple and teal, the same in both looks).
    static let noteGlass = Color(hex: 0xF5F8FC, opacity: 0.24)
    static let noteEdge = Color.white.opacity(0.34)
    static let noteRule = Color.white.opacity(0.2)
    /// The page's lilac light at the top (".zapp": rgba(70,60,120,.42) at night, rgba(205,195,240,.5)
    /// on Paper).
    static let pageGlow = Color.dyn(0x463C78, 0xCDC3F0, night: 0.42, paper: 0.5)

    static var onGradient: LinearGradient {
        LinearGradient(colors: [lime, cyan], startPoint: .leading, endPoint: .trailing)
    }
}

/// What each reminder shows on the page and in its preview (Rem26, Note26All). The previews'
/// words and amounts are examples, except the nudge's usual spends (this phone's own) and the
/// money date's time (the household's).
private struct RemInfo {
    let emoji: String
    let title: String
    let sub: String
    let tint: Color
    let noteTitle: String
    let noteBody: String
    let noteTime: String
    let actions: [(icon: String, title: String)]

    static func of(_ k: ReminderKind, household h: Household?, quiet: ReminderQuiet, usual: [UsualSpend]) -> RemInfo {
        switch k {
        case .nudge:
            let nine: Bool = !quiet.contains(at: LocalReminders.nudgeHour)
            var acts: [(icon: String, title: String)] = usual.prefix(2).map { (s: UsualSpend) -> (icon: String, title: String) in
                (icon: Catalog.emoji(s.cat), title: s.label)
            }
            acts.append((icon: "⌨️", title: "Type It"))
            acts.append((icon: "🌙", title: "Nothing Today"))
            return RemInfo(emoji: "🌙", title: "Evening nudge",
                           sub: nine ? "9 PM, if nothing is logged" : "9 PM is in quiet time, so none",
                           tint: Color(hex: 0xCDB0FF), noteTitle: "Anything Spent Today?", noteBody: "Nothing is logged yet.",
                           noteTime: "9:00 PM", actions: acts)
        case .payday:
            return RemInfo(emoji: "💰", title: "Payday", sub: "Split the salary", tint: Color(hex: 0xD8F59A),
                           noteTitle: "It’s Payday", noteBody: "Your jars are ready to fill.", noteTime: "9:00 AM",
                           actions: [(icon: "🫙", title: "Split as Usual"), (icon: "🕐", title: "Tonight")])
        case .stillWant:
            return RemInfo(emoji: "❄️", title: "Still want it?", sub: "When a wait is over", tint: Color(hex: 0x9FDDF2),
                           noteTitle: "Still Want the Headphones?", noteBody: "Two days are up.", noteTime: "6:00 PM",
                           actions: [(icon: "❄️", title: "Wait 2 More Days"), (icon: "👋", title: "Let It Go")])
        case .renewal:
            return RemInfo(emoji: "✂️", title: "Renewal check", sub: "7 days before", tint: Color(hex: 0xF3C86B),
                           noteTitle: "Phone Insurance Renews January 9", noteBody: "Still using it?", noteTime: "10:00 AM",
                           actions: [(icon: "👍", title: "Keep It"), (icon: "🕐", title: "Ask Me Tomorrow")])
        case .billDue:
            // Fix 17: two days before, one for all of that day's bills, no amounts and no buttons
            // (a tap opens Bills).
            return RemInfo(emoji: "🔔", title: "Bill due", sub: "2 days before", tint: Color(hex: 0xB9C8FF),
                           noteTitle: "Rent and Internet Due Friday", noteBody: "Not paid yet.",
                           noteTime: "10:00 AM", actions: [])
        case .moneyDate:
            let day: Int = h.map { MoneyDate.weekday($0) } ?? 7
            let minute: Int = h.map { MoneyDate.minute($0) } ?? 1200
            return RemInfo(emoji: "🥂", title: "Money date", sub: "\(MoneyDate.dayName(day)), \(RemInfo.shortTime(minute))",
                           tint: Color(hex: 0xDDB0F5), noteTitle: "Money Date", noteBody: "Two minutes, the two of you.",
                           noteTime: MoneyDate.timeLabel(minute),
                           actions: [(icon: "🕘", title: "In an Hour"), (icon: "📅", title: "Tomorrow")])
        case .matchBank:
            return RemInfo(emoji: "🏦", title: "Match your bank", sub: "On the 1st", tint: Color(hex: 0xF5A0A4),
                           noteTitle: "A New Month", noteBody: "Does your bank balance match Twofold?", noteTime: "10:00 AM",
                           actions: [(icon: "⌨️", title: "Type Balance"), (icon: "📅", title: "Next Weekend")])
        case .missingAmount:
            return RemInfo(emoji: "💳", title: "Missing amount", sub: "Card tap with no amount", tint: Color(hex: 0x9FE8CF),
                           noteTitle: "How Much Was It at Lulu?", noteBody: "Your card was tapped, but no amount came through.",
                           noteTime: "6:44 PM", actions: [(icon: "⌨️", title: "Type Amount"), (icon: "🙅", title: "Not a Spend")])
        }
    }

    /// "8 PM", "8:30 PM".
    static func shortTime(_ minute: Int) -> String {
        let m: Int = max(0, min(24 * 60 - 1, minute))
        let hour: String = ReminderQuiet.hourLabel(m / 60)
        guard m % 60 != 0 else { return hour }
        let parts: [Substring] = hour.split(separator: " ")
        let h: String = parts.first.map(String.init) ?? hour
        let ap: String = parts.count > 1 ? String(parts[1]) : ""
        return "\(h):\(DateKit.pad(m % 60)) \(ap)"
    }
}

private extension ReminderQuiet {
    /// Whether a whole hour of the day falls in quiet time.
    func contains(at hour: Int) -> Bool {
        guard hours > 0 else { return false }
        let h: Int = ReminderQuiet.wrap(hour)
        return start < end ? (h >= start && h < end) : (h >= start || h < end)
    }
}

@MainActor
struct RemindersView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.scenePhase) private var scenePhase
    /// This phone's switches as shown (read from `LocalReminders` when the page opens).
    @State private var on: [ReminderKind: Bool] = [:]
    @State private var sel: ReminderKind = .nudge
    @State private var quiet: ReminderQuiet = LocalReminders.quiet
    /// Notifications allowed on this phone (nil until checked), and turned off in Settings.
    @State private var allowed: Bool?
    @State private var denied = false
    @State private var flips = 0

    private static let first: [ReminderKind] = [.nudge, .payday, .stillWant, .renewal, .billDue]
    private static let more: [ReminderKind] = [.moneyDate, .matchBank, .missingAmount]

    private var wide: Bool { router.isWide && !halfPane }

    var body: some View {
        SplitPage(title: "Reminders", cap: "Settings", route: .reminders, spacing: 12) {
            countBadge
        } list: {
            listPart
        } detail: {
            detailPart
        }
        // The boards' lilac light at the top, drawn by SplitPage's own background.
        .environment(\.pageGlow, PageGlow(color: RemLook.pageGlow, fade: 0.72, height: 1.1, x: 0.38))
        .sensoryFeedback(.selection, trigger: flips)
        .onAppear { load() }
        .task { await checkAllowed() }
        .onChange(of: scenePhase) { (_: ScenePhase, phase: ScenePhase) in
            if phase == .active { Task { await checkAllowed() } }
        }
    }

    // MARK: State

    private func load() {
        var m: [ReminderKind: Bool] = [:]
        for k in ReminderKind.allCases { m[k] = LocalReminders.isOn(k) }
        on = m
        quiet = LocalReminders.quiet
    }

    private func isOn(_ k: ReminderKind) -> Bool { on[k] ?? LocalReminders.isOn(k) }

    private var onCount: Int { ReminderKind.allCases.filter { (k: ReminderKind) -> Bool in isOn(k) }.count }

    private func checkAllowed() async {
        allowed = await LocalReminders.allowed()
        denied = await LocalReminders.denied()
    }

    private func info(_ k: ReminderKind) -> RemInfo {
        RemInfo.of(k, household: store.household, quiet: quiet, usual: LocalReminders.usualSpends())
    }

    /// Picks a row: its notification shows.
    private func pick(_ k: ReminderKind) {
        sel = k
    }

    /// The switch: on or off on this phone. Turning one on asks for notifications (the first
    /// time) and schedules what that reminder already has to say.
    private func flip(_ k: ReminderKind) {
        let now: Bool = !isOn(k)
        on[k] = now
        sel = k
        flips += 1
        LocalReminders.set(k, on: now)
        guard now else { return }
        Task { @MainActor in
            let ok: Bool = await LocalReminders.requestIfNeeded()
            await checkAllowed()
            if ok { await scheduleTurnedOn(k) }
        }
    }

    private func scheduleTurnedOn(_ k: ReminderKind) async {
        switch k {
        case .matchBank:
            ReminderSync.scheduleMatch()
        case .moneyDate:
            if let h = store.household {
                MoneyDateReminder.schedule(weekday: MoneyDate.weekday(h), minute: MoneyDate.minute(h))
            }
        case .renewal:
            if let L = store.ledger() { await ReminderSync.scheduleRenewals(L) }
        case .billDue:
            if let L = store.ledger() { ReminderSync.scheduleBillDue(L) }
        case .nudge, .payday, .stillWant, .missingAmount:
            // The nudge is kept by `LocalReminders.set`; payday, the wait list and automatic
            // logging schedule theirs when they have something to say (`LocalReminders.switched`).
            break
        }
    }

    private func moveQuiet(_ q: ReminderQuiet) {
        guard q != quiet else { return }
        quiet = q
        flips += 1
        LocalReminders.setQuiet(q)
    }

    /// Allow (asks, in context) or, once turned off, Twofold's page in the iPhone's Settings.
    private func allow() {
        Task { @MainActor in
            if denied {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    _ = await UIApplication.shared.open(url, options: [:])
                }
            } else {
                _ = await LocalReminders.requestIfNeeded()
            }
            await checkAllowed()
        }
    }

    // MARK: Layout

    private var countBadge: some View {
        Text("🔔 \(onCount) on")
            .font(.geist(13, .semibold))
            .foregroundStyle(RemLook.ink)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(RemLook.onGradient))
            .fixedSize()
            .padding(.top, wide ? 0 : 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(onCount) reminders on")
    }

    @ViewBuilder
    private var listPart: some View {
        if allowed == false {
            permissionCard.rise(0)
        }
        kindCard(RemindersView.first).rise(0)
        Cap("Switch on if you like")
            .padding(.horizontal, 8)
            .padding(.top, 2)
        kindCard(RemindersView.more).rise(1)
        if !wide {
            quietCard.rise(2)
            oneADayCard.rise(3)
            preview.rise(4)
        }
    }

    @ViewBuilder
    private var detailPart: some View {
        if wide {
            preview.rise(0)
            quietCard.rise(1)
            oneADayCard.rise(2)
        }
    }

    private func kindCard(_ kinds: [ReminderKind]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(kinds.enumerated()), id: \.element) { i, k in
                let x: RemInfo = info(k)
                RemRow(emoji: x.emoji, title: x.title, sub: x.sub, tint: x.tint, on: isOn(k), selected: sel == k,
                       first: i == 0, pick: { pick(k) }, flip: { flip(k) })
            }
        }
        .glassCard(vertical: 4, horizontal: 16)
    }

    private var permissionCard: some View {
        HStack(spacing: 12) {
            Text("🔕").font(.system(size: 24)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(denied ? "Notifications are off" : "Notifications aren’t on yet")
                    .font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                Text(denied ? "Turn them on for Twofold in iPhone Settings" : "No reminder can come until you allow them")
                    .font(.geist(12)).foregroundStyle(RemLook.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            GlowButton(denied ? "Settings" : "Allow", compact: true) { allow() }
                .accessibilityHint(denied ? "Opens Twofold in iPhone Settings" : "Asks this phone to allow notifications")
        }
        .glassCard(vertical: 14, horizontal: 16)
    }

    private var quietCard: some View {
        let start: String = ReminderQuiet.hourLabel(quiet.start)
        let end: String = ReminderQuiet.hourLabel(quiet.end)
        let dial: CGFloat = railShown ? 150 : 176
        return HStack(spacing: 14) {
            QuietDial(quiet: quiet, size: dial)
            VStack(spacing: 0) {
                QuietStepper(label: "Quiet starts", value: start, less: "Quiet starts earlier", more: "Quiet starts later",
                             onLess: { moveQuiet(quiet.movingStart(-1)) }, onMore: { moveQuiet(quiet.movingStart(1)) })
                QuietStepper(label: "Quiet ends", value: end, less: "Quiet ends earlier", more: "Quiet ends later",
                             onLess: { moveQuiet(quiet.movingEnd(-1)) }, onMore: { moveQuiet(quiet.movingEnd(1)) })
                    .padding(.top, 12)
                Text("Waits until \(end)")
                    .font(.geist(13)).foregroundStyle(RemLook.mute)
                    .multilineTextAlignment(.center)
                    .padding(.top, 14)
                    .accessibilityLabel("Nothing comes from \(start) to \(end). A reminder due then waits until \(end); the evening nudge is skipped.")
            }
            .frame(maxWidth: .infinity)
        }
        .glassCard(padding: 16)
    }

    private var oneADayCard: some View {
        HStack(spacing: 12) {
            Text("1️⃣").font(.system(size: 26)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("One a day at most").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                Text("Each phone has its own switches").font(.geist(12)).foregroundStyle(RemLook.mute)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .glassCard(vertical: 14, horizontal: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("One a day at most. If two reminders want the same day, one waits for the next. Missing amounts always come. Each phone has its own switches.")
    }

    private var preview: some View {
        let x: RemInfo = info(sel)
        return RemPreview(title: x.noteTitle, text: x.noteBody, time: x.noteTime, actions: x.actions, name: x.title)
    }
}

// MARK: - Pieces

/// One reminder (".rr", at least 60pt): the emoji on its colour (a ring when picked), the name
/// and when it comes, and the switch. The row picks it; the switch turns it on or off.
private struct RemRow: View {
    let emoji: String
    let title: String
    let sub: String
    let tint: Color
    let on: Bool
    let selected: Bool
    let first: Bool
    let pick: () -> Void
    let flip: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: pick) {
                HStack(spacing: 12) {
                    Text(emoji)
                        .font(.system(size: 21))
                        .frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint))
                        .overlay {
                            if selected {
                                RoundedRectangle(cornerRadius: 15.25, style: .continuous)
                                    .stroke(RemLook.ring, lineWidth: 2.5)
                                    .padding(-1.25)
                            }
                        }
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.geist(16, selected ? .semibold : .medium)).foregroundStyle(Tok.text)
                        Text(sub).font(.geist(12.5)).foregroundStyle(RemLook.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.98))
            .accessibilityLabel("\(title), \(sub)")
            .accessibilityHint("Shows its notification")
            .accessibilityAddTraits(selected ? .isSelected : [])
            RemSwitch(on: on, label: title, action: flip)
        }
        .frame(minHeight: 60)
        .overlay(alignment: .top) {
            if !first { Rectangle().fill(RemLook.line).frame(height: 1) }
        }
    }
}

/// The switch (".sw2"): a 54 × 30 track in a 44pt tap target. Off: faint, a white knob on the
/// left. On: lime to cyan with a soft glow, an ink knob on the right. It doesn't slide (the
/// board turns the knob's transition off).
private struct RemSwitch: View {
    let on: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .leading) {
                track
                Circle()
                    .fill(on ? RemLook.ink : Color.white)
                    .frame(width: 22, height: 22)
                    .shadow(color: Color.black.opacity(on ? 0 : 0.4), radius: 3, y: 2)
                    .offset(x: on ? 28 : 4)
            }
            .frame(width: 54, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(label)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }

    @ViewBuilder
    private var track: some View {
        if on {
            Capsule()
                .fill(RemLook.onGradient)
                .frame(width: 54, height: 30)
                .shadow(color: RemLook.switchGlow, radius: 7)
        } else {
            Capsule()
                .fill(RemLook.line)
                .overlay(Capsule().strokeBorder(RemLook.ghost, lineWidth: 1))
                .frame(width: 54, height: 30)
        }
    }
}

/// Quiet time as a 24-hour dial (176pt on the boards): midnight at the top, a lilac arc from
/// the moon (it starts) to the sun (it ends), a tick each hour (longer every 6), and "10 h
/// quiet" in the middle.
private struct QuietDial: View {
    let quiet: ReminderQuiet
    let size: CGFloat

    var body: some View {
        let s: CGFloat = size / 176
        let r: CGFloat = 76 * s
        let w: CGFloat = 17 * s
        return ZStack {
            Circle()
                .stroke(RemLook.track, lineWidth: w)
                .frame(width: r * 2, height: r * 2)
            Circle()
                .trim(from: 0, to: CGFloat(quiet.hours) / 24)
                .stroke(RemLook.arc, style: StrokeStyle(lineWidth: w, lineCap: .round))
                .frame(width: r * 2, height: r * 2)
                .rotationEffect(.degrees(Double(quiet.start) * 15 - 90))
            QuietTicks()
                .frame(width: size, height: size)
            dot("🌙", fill: RemLook.moon, hour: quiet.start, r: r, s: s)
            dot("☀️", fill: RemLook.sun, hour: quiet.end, r: r, s: s)
            VStack(spacing: 2 * s) {
                Text("\(quiet.hours) h")
                    .font(.geist(24 * s, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                Text("quiet").font(.geist(13 * s, .medium)).foregroundStyle(RemLook.mute)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quiet from \(ReminderQuiet.hourLabel(quiet.start)) to \(ReminderQuiet.hourLabel(quiet.end)), \(quiet.hours) hours")
    }

    private func dot(_ emoji: String, fill: Color, hour: Int, r: CGFloat, s: CGFloat) -> some View {
        let a: Double = (Double(hour) * 15 - 90) * Double.pi / 180
        return ZStack {
            Circle().fill(fill)
            Text(emoji).font(.system(size: 14 * s))
        }
        .frame(width: 26 * s, height: 26 * s)
        .offset(x: r * CGFloat(cos(a)), y: r * CGFloat(sin(a)))
    }
}

/// The dial's 24 hour ticks.
private struct QuietTicks: View {
    var body: some View {
        Canvas { (ctx: inout GraphicsContext, sz: CGSize) in
            let s: CGFloat = sz.width / 176
            let cx: CGFloat = sz.width / 2
            let cy: CGFloat = sz.height / 2
            for i in 0..<24 {
                let major: Bool = i % 6 == 0
                let a: Double = (Double(i) * 15 - 90) * Double.pi / 180
                let r0: CGFloat = 58 * s
                let r1: CGFloat = (major ? 65 : 62) * s
                let dx: CGFloat = CGFloat(cos(a))
                let dy: CGFloat = CGFloat(sin(a))
                var p = Path()
                p.move(to: CGPoint(x: cx + r0 * dx, y: cy + r0 * dy))
                p.addLine(to: CGPoint(x: cx + r1 * dx, y: cy + r1 * dy))
                let style = StrokeStyle(lineWidth: (major ? 2.5 : 1.5) * s, lineCap: .round)
                ctx.stroke(p, with: .color(RemLook.tick), style: style)
            }
        }
        .accessibilityHidden(true)
    }
}

/// − value + (".qtb"): 44pt round buttons and the hour between. VoiceOver: one adjustable
/// element (swipe up or down).
private struct QuietStepper: View {
    let label: String
    let value: String
    let less: String
    let more: String
    let onLess: () -> Void
    let onMore: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            step("−", onLess)
            Text(value)
                .font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                .lineLimit(1).fixedSize()
                .frame(maxWidth: .infinity)
            step("+", onMore)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityHint("Swipe up for later, down for earlier")
        .accessibilityAdjustableAction { dir in
            if dir == .increment { onMore() } else if dir == .decrement { onLess() }
        }
    }

    private func step(_ glyph: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(glyph)
                .font(.geist(22, .medium)).foregroundStyle(Tok.text)
                .frame(width: 44, height: 44)
                .background(Circle().fill(RemLook.wash))
                .overlay(Circle().strokeBorder(RemLook.line, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.92))
    }
}

/// The picked reminder's notification as the lock screen shows it when held (".pvw"): on purple
/// and teal, the banner (app icon, title, time, body), then its buttons with their emoji.
private struct RemPreview: View {
    let title: String
    let text: String
    let time: String
    let actions: [(icon: String, title: String)]
    let name: String

    var body: some View {
        VStack(spacing: 8) {
            banner
            if !actions.isEmpty { buttons }
        }
        .padding(14)
        .background { RemPreviewBackground() }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var spoken: String {
        let acts: String = actions.map { (a: (icon: String, title: String)) -> String in a.title }.joined(separator: ", ")
        return "\(name) notification: \(title). \(text). At \(time). Touch and hold it for: \(acts)."
    }

    private var banner: some View {
        HStack(spacing: 12) {
            RemAppIcon()
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.geist(16, .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(time).font(.geist(12)).opacity(0.85).lineLimit(1).fixedSize()
                }
                Text(text).font(.geist(14.5)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color.white)
        .padding(.vertical, 13)
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(RemLook.noteGlass))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(RemLook.noteEdge, lineWidth: 1))
    }

    private var buttons: some View {
        VStack(spacing: 0) {
            ForEach(Array(actions.enumerated()), id: \.offset) { i, a in
                HStack {
                    Text(a.title).font(.geist(16, .medium))
                    Spacer(minLength: 8)
                    Text(a.icon).font(.system(size: 19))
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .overlay(alignment: .top) {
                    if i > 0 { Rectangle().fill(RemLook.noteRule).frame(height: 1) }
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(RemLook.noteGlass))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(RemLook.noteEdge, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// The preview's own light: purple at the top left, teal at the right, over deep indigo
/// (the same in Night and Paper).
private struct RemPreviewBackground: View {
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(hex: 0x20264C)
                EllipticalGradient(colors: [Color(hex: 0x5E57B8), Color(hex: 0x5E57B8, opacity: 0)],
                                   center: UnitPoint(x: 0.2, y: 0), startRadiusFraction: 0, endRadiusFraction: 0.9)
                EllipticalGradient(colors: [Color(hex: 0x2C7F94), Color(hex: 0x2C7F94, opacity: 0)],
                                   center: UnitPoint(x: 1, y: 0.6), startRadiusFraction: 0, endRadiusFraction: 0.9)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
    }
}

/// Twofold's icon at notification size (40pt): the mint and lilac coins on near-black, their
/// overlap lime.
private struct RemAppIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x07100C))
            Circle().fill(Color(hex: 0x9FE8CF)).frame(width: 20, height: 20).offset(x: -4)
            Circle().fill(Color(hex: 0xDDB0F5)).frame(width: 20, height: 20).offset(x: 4)
            Circle().fill(Color(hex: 0xE4FBA6)).frame(width: 20, height: 20).offset(x: 4)
                .mask(Circle().frame(width: 20, height: 20).offset(x: -4))
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}
