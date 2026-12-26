import SwiftUI
import UserNotifications

// Wait26's pieces that Want to buy (Round 28, WantScreens.swift) still uses: its colours, the big
// jar that shows what's left in the jar something comes from ("Still want it › Buy now"), the
// let-go pile, and the "Still want it?" reminders. The Wait list page itself is now Want to buy's
// ❄️ Waiting part (Fix28Wait); the rules are `WaitList` and `WantList` (Model).

// MARK: Look

/// Wait26's own colours (Night, Paper).
enum WaitInk {
    /// "❄️ 3 waiting": #E4F8FF → #9FDDF2 (both looks).
    static let pillA = Color.dyn(0xE4F8FF, 0xE4F8FF)
    static let pillB = Color.dyn(0x9FDDF2, 0x9FDDF2)
    /// The puddle: white .75, rgba(150,226,245,.55), rgba(90,170,215,.28); Paper #fff, #B5E6F3, #8CCBE6.
    static let pudA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.75, paper: 1)
    static let pudB = Color.dyn(0x96E2F5, 0xB5E6F3, night: 0.55, paper: 1)
    static let pudC = Color.dyn(0x5AAAD7, 0x8CCBE6, night: 0.28, paper: 1)
    static let pudGlow = Color.dyn(0x8CE1F5, 0x8CE1F5, night: 0.4, paper: 0.4)
    /// The ice: a white edge (.75 at night) over white → pale blue → blue → white.
    static let iceEdge = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.75, paper: 1)
    static let iceA = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.62, paper: 1)
    static let iceB = Color.dyn(0x96DCF5, 0xCBEAF6, night: 0.3, paper: 1)
    static let iceC = Color.dyn(0x78BEEB, 0xA9D9EF, night: 0.36, paper: 1)
    static let iceD = Color.dyn(0xFFFFFF, 0xF2FBFF, night: 0.5, paper: 1)
    static let iceShine = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.85, paper: 0.85)
    static let iceLine = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.7, paper: 0.9)
    /// The light behind the stage: rgba(45,85,120,.42); Paper rgba(165,215,240,.5).
    static let stageGlow = Color.dyn(0x2D5578, 0xA5D7F0, night: 0.42, paper: 0.5)
    /// Yes: #F0FFC9 → #C9F3A8 → #8FE3F0; Let it go: #FFE9E6 → #F8B7AE → #EE8C93 (both looks).
    static let yesA = Color.dyn(0xF0FFC9, 0xF0FFC9)
    static let yesB = Color.dyn(0xC9F3A8, 0xC9F3A8)
    static let yesC = Color.dyn(0x8FE3F0, 0x8FE3F0)
    static let noA = Color.dyn(0xFFE9E6, 0xFFE9E6)
    static let noB = Color.dyn(0xF8B7AE, 0xF8B7AE)
    static let noC = Color.dyn(0xEE8C93, 0xEE8C93)
    static let yesGlow = Color.dyn(0xA0F0C8, 0xA0F0C8, night: 0.35, paper: 0.35)
    static let noGlow = Color.dyn(0xF58C93, 0xF58C93, night: 0.25, paper: 0.25)
    /// What's left now, striped: rgba(243,190,100,.95) and rgba(243,217,139,.4), 8 each.
    static let stripe = Color.dyn(0xF3BE64, 0xF3BE64, night: 0.95, paper: 0.95)
    static let stripeSoft = Color.dyn(0xF3D98B, 0xF3D98B, night: 0.4, paper: 0.4)
    /// What's left after: #DDF7A6 → #A9EDC4 → #7FD9EA.
    static let liquidA = Color.dyn(0xDDF7A6, 0xDDF7A6)
    static let liquidB = Color.dyn(0xA9EDC4, 0xA9EDC4)
    static let liquidC = Color.dyn(0x7FD9EA, 0x7FD9EA)
    /// The let-go pile: 3 cream, 6 mint, 2 teal, over and over.
    static let pileA = Color.dyn(0xF6FFDD, 0xF6FFDD)
    static let pileB = Color.dyn(0xB8EDB6, 0xB8EDB6)
    static let pileC = Color.dyn(0x6CCBC4, 0x6CCBC4)
    /// A picked picture: #F6FFFA → #C8F3E1, glowing rgba(150,240,200,.4).
    static let pickA = Color.dyn(0xF6FFFA, 0xF6FFFA)
    static let pickB = Color.dyn(0xC8F3E1, 0xC8F3E1)
    static let pickGlow = Color.dyn(0x96F0C8, 0x96F0C8, night: 0.4, paper: 0.4)
    /// The --zr minus figure: #F5A0A4; Paper #A92F39.
    static let red = Color.dyn(0xF5A0A4, 0xA92F39)
}

// MARK: Pieces

/// The let-go pile: one striped block per thing let go this month.
struct WaitPile: View {
    var heights: [CGFloat]

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(heights.enumerated()), id: \.offset) { _, h in
                WaitPileBlock().frame(width: 30, height: h)
            }
        }
        .frame(height: 58, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

struct WaitPileBlock: View {
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 3)), with: .color(WaitInk.pileA))
                ctx.fill(Path(CGRect(x: 0, y: y + 3, width: size.width, height: 6)), with: .color(WaitInk.pileB))
                ctx.fill(Path(CGRect(x: 0, y: y + 9, width: size.width, height: 2)), with: .color(WaitInk.pileC))
                y += 11
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// The big jar (".bj.wj", 210 wide): the neck over the glass body (34 / 54 corners), what's left
/// now striped amber, what would be left after in the jar's green, the shine, and the two
/// figures beside it ("341 now", "42 after"; the after figure in red when it would go over).
struct WaitJar: View {
    var now: Double
    var after: Double
    var nowText: String
    var afterText: String
    var afterHot: Bool
    var still: Bool

    var body: some View {
        GeometryReader { g in
            let jarW: CGFloat = min(210, max(110, g.size.width - 92))
            let x0: CGFloat = max(0, (g.size.width - 84 - jarW) / 2)
            let bodyH: CGFloat = max(40, g.size.height - 14)
            let yNow: CGFloat = tagY(level: now, bodyH: bodyH, height: g.size.height)
            let yAfterRaw: CGFloat = tagY(level: after, bodyH: bodyH, height: g.size.height)
            let yAfter: CGFloat = abs(yAfterRaw - yNow) < 44 ? min(g.size.height - 20, yNow + 44) : yAfterRaw
            ZStack(alignment: .topLeading) {
                jar(width: jarW, bodyH: bodyH)
                    .offset(x: x0)
                tag(nowText, "now", color: Tok.text)
                    .position(x: x0 + jarW + 50, y: yNow)
                tag(afterText, "after", color: afterHot ? WaitInk.red : Tok.text)
                    .position(x: x0 + jarW + 50, y: yAfter)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .animation(still ? nil : Motion.grow, value: now)
        .animation(still ? nil : Motion.grow, value: after)
    }

    private func tagY(level: Double, bodyH: CGFloat, height: CGFloat) -> CGFloat {
        let y: CGFloat = height - bodyH * CGFloat(level)
        return max(20, min(height - 20, y))
    }

    private func tag(_ big: String, _ small: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(big).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(small).font(.geist(12)).foregroundStyle(Tok.sub)
        }
        .frame(width: 84, alignment: .leading)
    }

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 54, bottomTrailingRadius: 54,
                               topTrailingRadius: 34, style: .continuous)
    }

    private func jar(width w: CGFloat, bodyH h: CGFloat) -> some View {
        let nowH: CGFloat = h * CGFloat(max(0, min(1, now)))
        let afterH: CGFloat = h * CGFloat(max(0, min(1, after)))
        let liquid = LinearGradient(stops: [Gradient.Stop(color: WaitInk.liquidA, location: 0),
                                            Gradient.Stop(color: WaitInk.liquidB, location: 0.45),
                                            Gradient.Stop(color: WaitInk.liquidC, location: 1)],
                                    startPoint: .top, endPoint: .bottom)
        return ZStack(alignment: .top) {
            ZStack(alignment: .bottom) {
                LinearGradient(stops: [Gradient.Stop(color: Way25Ink.glassA, location: 0),
                                       Gradient.Stop(color: Way25Ink.glassB, location: 0.4),
                                       Gradient.Stop(color: Way25Ink.glassC, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                WaitStripes().frame(height: nowH)
                Rectangle().fill(liquid).frame(height: afterH)
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.55, paper: 0.55),
                                                  Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.06, paper: 0.06)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: w * 0.09, height: h * 0.62)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.leading, w * 0.09)
                    .padding(.top, h * 0.09)
            }
            .frame(width: w, height: h)
            .clipShape(shape)
            .overlay(shape.stroke(Way25Ink.edge, lineWidth: 2.5))
            .shadow(color: Way25Ink.jarShadow, radius: 18, x: 0, y: 18)
            .padding(.top, 14)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.2, paper: 0.9),
                                              Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.05, paper: 0.6)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Way25Ink.edge, lineWidth: 2))
                .frame(width: w * 0.74, height: 18)
        }
        .frame(width: w, height: h + 14, alignment: .top)
    }
}

/// repeating-linear-gradient(135deg, amber 8px, soft amber 8px): diagonal bands.
struct WaitStripes: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(WaitInk.stripeSoft))
            // 8pt across the band is 8·√2 along the bottom edge.
            let band: CGFloat = 8 * 1.4142
            let period: CGFloat = band * 2
            let h: CGFloat = size.height
            var x: CGFloat = -h
            while x < size.width {
                var p = Path()
                p.move(to: CGPoint(x: x, y: h))
                p.addLine(to: CGPoint(x: x + band, y: h))
                p.addLine(to: CGPoint(x: x + band + h, y: 0))
                p.addLine(to: CGPoint(x: x + h, y: 0))
                p.closeSubpath()
                ctx.fill(p, with: .color(WaitInk.stripe))
                x += period
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Reminders

/// "Still want it?" on each item's day at 6 PM (fix 26: as Note26All draws it), on every phone that allows notifications
/// ("reminder.stillWant.<id>", opening twofold://wait/<id>). Items already asking get none (the
/// page asks); let-go and bought ones lose theirs.
@MainActor
enum WaitReminders {
    static let linkPrefix = "twofold://wait/"
    static let hour = 18

    static func reminderId(_ itemId: String) -> String { "\(LocalReminders.Kind.stillWant.rawValue).\(itemId)" }

    /// Schedules this phone's reminders, if notifications are already allowed (it never asks).
    static func refresh(_ L: Ledger, now: Date = Date()) async {
        guard await LocalReminders.allowed() else { return }
        let on: Bool = LocalReminders.isOn(.stillWant)
        let items: [WaitItem] = on ? WaitList.waiting(L.household) : []
        var plans: [(id: String, item: WaitItem, when: DateComponents)] = []
        for it in items {
            let when = components(it.due)
            guard let fire = DateKit.cal.date(from: when), fire > now else { continue }
            plans.append((id: reminderId(it.id), item: it, when: when))
        }
        let keep: Set<String> = Set(plans.map { $0.id })
        let prefix: String = LocalReminders.Kind.stillWant.rawValue + "."
        let center = UNUserNotificationCenter.current()
        let pending: [UNNotificationRequest] = await center.pendingNotificationRequests()
        let stale: [String] = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !keep.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        for p in plans {
            LocalReminders.schedule(.stillWant, id: p.id, title: title(p.item), body: body(p.item),
                                    when: p.when, repeats: false, link: linkPrefix + p.item.id,
                                    info: ["item": p.item.id, "due": p.item.due])
        }
    }

    /// Its day at 6 PM.
    static func components(_ iso: String) -> DateComponents {
        let (y, m) = DateKit.parts(String(iso.prefix(7)))
        var when = DateComponents()
        when.year = y
        when.month = m
        when.day = Int(iso.suffix(2)) ?? 1
        when.hour = hour
        when.minute = 0
        return when
    }

    /// Note26All: "Still Want the Headphones?" (no "the" before a name that has its own: "a",
    /// "an", "the", "my", "our").
    static func title(_ it: WaitItem) -> String {
        let name: String = it.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let first: String = name.split(separator: " ").first.map { $0.lowercased() } ?? ""
        let own: Bool = ["a", "an", "the", "my", "our"].contains(first)
        return own ? "Still Want \(name)?" : "Still Want the \(name)?"
    }

    /// Note26All: "Two days are up.", "A week is up.", "It’s payday."; after Wait 2 More Days
    /// the days so far ("4 days are up.").
    static func body(_ it: WaitItem) -> String {
        if it.length == .payday { return "It’s payday." }
        let n: Int = max(1, Period.daysBetween(it.from, it.due))
        switch n {
        case 1: return "A day is up."
        case 2: return "Two days are up."
        case 7: return "A week is up."
        default: return "\(n) days are up."
        }
    }
}

/// Invisible: keeps this phone's "Still want it?" reminders in step with the wait list (when the
/// app opens or comes back and whenever an item is parked, moved, let go or bought).
@MainActor
struct WaitReminderHost: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: signature) { await refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await refresh() } }
            }
    }

    private func refresh() async {
        guard let L = store.ledger() else { return }
        await WaitReminders.refresh(L)
    }

    private var signature: String {
        guard let h = store.household else { return store.today }
        let parts: [String] = WaitList.waiting(h).map { (i: WaitItem) -> String in "\(i.id),\(i.due),\(i.amt),\(i.name)" }
        return ([store.today] + parts).joined(separator: ";")
    }
}
