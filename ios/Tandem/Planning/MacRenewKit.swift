import SwiftUI

// Subscriptions on the Mac (board MacRenew): the pieces the page (Pages2/SubsPage.swift) lays out.
// - `MacRenewPlan`: which renewal "Still using this?" is about, where it stands
//   (`RenewalCheck.state`), and "Ask me tomorrow" on this Mac.
// - `MacRenewLine`: the next 30 days on one line, a coin per charge sized by its price.
// - `MacRenewTile`: a subscription's tile (big emoji, price, name, "3 days" when it's close).
// - `MacRenewPicked`: the picked one's coin, name, price and when it renews.
// - `MacRenewCheck`: "Still using this?" (Keep / Cancel / Ask me tomorrow), the two cancel steps
//   with the hold that ends it here, and the answered state with Undo.
// - `MacRenewYear`: what it comes to in a year, a dot a month.
// On the iPhone only yearly ones get a reminder (`RenewalCheck`); on the Mac the board asks
// about whichever one is picked, so the question works for every cycle: Keep is kept for that
// renewal (`Household.renewKept`), Cancel ends it the day before (`RenewalCheck.stopBefore`,
// written alone with `setBillStop`). It's never asked about an overdue charge or one already set
// to stop after next, and only monthly and yearly ones are put forward by themselves.

enum MacRenewPlan {
    /// The renewal the question is about: the next charge still to pay, as if it hadn't been
    /// ended (so a cancelled one still knows which renewal it was).
    static func renewal(_ b: Bill, _ L: Ledger) -> String? {
        var c = b
        c.stopAfter = nil
        return MacSubPlan.next(c, L)
    }

    static func state(_ b: Bill, renewal: String, _ L: Ledger) -> RenewalCheck.State {
        RenewalCheck.state(renewal: renewal, kept: L.household.renewKept?[b.id], stopAfter: b.stopAfter)
    }

    // "Ask me tomorrow", on this Mac only (the same key the iPhone uses on its own phone).

    private static func snoozeKey(_ id: String) -> String { "renewal.snooze.\(id)" }

    static func snooze(_ id: String) -> String? { UserDefaults.standard.string(forKey: snoozeKey(id)) }

    static func setSnooze(_ id: String, _ day: String?) {
        if let day { UserDefaults.standard.set(day, forKey: snoozeKey(id)) } else { UserDefaults.standard.removeObject(forKey: snoozeKey(id)) }
    }

    static func snoozed(_ id: String, today: String) -> Bool {
        guard let s = snooze(id) else { return false }
        return s > today
    }

    /// The renewal "Still using this?" can be about, or nil: not paused, not ended, not overdue
    /// (Cancel must never end it before a charge that's already due), and not already set to
    /// stop after next (`stopAfter` on the renewal itself: that answer is already given).
    static func askable(_ r: MacSubRow, _ L: Ledger) -> String? {
        guard !r.paused, let rn = renewal(r.bill, L), rn >= L.todayIso else { return nil }
        if let s = r.bill.stopAfter, s == rn { return nil }
        return rn
    }

    /// Renewing within the check's 7 days, still to answer, not put off till tomorrow, soonest
    /// first (the toolbar's "1 renews soon" and the one asked about first). Monthly and yearly
    /// only: a weekly one would always be renewing.
    static func soon(_ rows: [MacSubRow], _ L: Ledger) -> [MacSubRow] {
        rows.filter { (r: MacSubRow) -> Bool in
            guard r.on, r.cycle != .week, let rn = askable(r, L), RenewalCheck.isDue(today: L.todayIso, renewal: rn) else { return false }
            guard state(r.bill, renewal: rn, L) == .ask else { return false }
            return !snoozed(r.id, today: L.todayIso)
        }
    }

    /// "a month", "a week", "a year".
    static func per(_ c: MacSubCycle) -> String { "a " + c.word }

    /// Charges in a year.
    static func times(_ c: MacSubCycle) -> Double {
        switch c {
        case .week: return 52
        case .month: return 12
        case .year: return 1
        }
    }

    /// "Today", "Tomorrow", "3 days", "Due".
    static func inDays(_ iso: String, _ L: Ledger) -> String {
        let n: Int = L.daysUntil(iso)
        if n < 0 { return "Due" }
        if n == 0 { return "Today" }
        if n == 1 { return "Tomorrow" }
        return "\(n) days"
    }
}

/// A subscription's glass coin (".sc"): its colour lit from the top left, its emoji.
struct MacRenewCoin: View {
    var icon: String
    var color: Color
    var size: CGFloat
    var body: some View {
        Circle()
            .fill(color)
            .overlay {
                Circle().fill(RadialGradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0)],
                                             center: UnitPoint(x: 0.34, y: 0.26), startRadius: 0, endRadius: size * 0.3))
            }
            .overlay {
                Circle().fill(RadialGradient(colors: [Color.white.opacity(0), Color.black.opacity(0.18)],
                                             center: UnitPoint(x: 0.4, y: 0.32), startRadius: size * 0.2, endRadius: size * 0.6))
            }
            .overlay { Text(icon).font(.system(size: size * 0.48)) }
            .frame(width: size, height: size)
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 10)
            .accessibilityHidden(true)
    }
}

// MARK: Next 30 days

struct MacRenewStop: Identifiable {
    let id: String
    let subId: String
    let icon: String
    let color: Color
    let price: Double
    let date: String
    /// 0 today … 30.
    let days: Int
    /// Weekly charges sit small on the line.
    let small: Bool
    let aria: String
}

/// ".tln": the axis 30 from the bottom; each charge a coin (bigger when it costs more) over its
/// day, the date under it; a coin that would cover another sits higher. Click one to pick it.
@MainActor
struct MacRenewLine: View {
    var stops: [MacRenewStop]
    var picked: String?
    var pick: (String) -> Void

    private struct Placed: Identifiable {
        let stop: MacRenewStop
        let x: CGFloat
        let size: CGFloat
        let level: Int
        let label: Bool
        var id: String { stop.id }
    }

    private func place(_ w: CGFloat) -> [Placed] {
        var out: [Placed] = []
        var lastLabel: CGFloat = -999
        let sorted: [MacRenewStop] = stops.sorted { $0.days == $1.days ? $0.price > $1.price : $0.days < $1.days }
        for s in sorted {
            let size: CGFloat = s.small ? 26 : (42 + min(34, CGFloat(s.price.squareRoot()) * 1.9))
            let x: CGFloat = w * (0.03 + 0.94 * CGFloat(min(30, max(0, s.days))) / 30)
            var level = 0
            if !s.small {
                let clash: Bool = out.contains { p in !p.stop.small && p.level == 0 && abs(p.x - x) < (p.size + size) * 0.42 }
                if clash { level = 1 }
            }
            let label: Bool = !s.small && level == 0 && x - lastLabel > 46
            if label { lastLabel = x }
            out.append(Placed(stop: s, x: x, size: size, level: level, label: label))
        }
        return out
    }

    var body: some View {
        GeometryReader { g in
            let w: CGFloat = g.size.width
            let h: CGFloat = g.size.height
            let placed: [Placed] = place(w)
            ZStack(alignment: .topLeading) {
                Capsule().fill(MKLook.fill).overlay(Capsule().strokeBorder(MKLook.line, lineWidth: 1))
                    .frame(width: w, height: 4)
                    .offset(y: h - 34)
                ForEach(placed.filter { $0.label }) { p in
                    Text(MacSubPlan.short(p.stop.date)).font(.geist(12)).foregroundStyle(Tok.sub)
                        .fixedSize()
                        .position(x: p.x, y: h - 8)
                        .accessibilityHidden(true)
                }
                ForEach(placed) { p in
                    let cy: CGFloat = p.stop.small ? h - 32 : h - 58 - CGFloat(p.level) * 46
                    let on: Bool = picked == p.stop.subId
                    Button { pick(p.stop.subId) } label: {
                        MacRenewCoin(icon: p.stop.icon, color: p.stop.color, size: p.size)
                            .overlay {
                                if on {
                                    Circle().strokeBorder(Tok.bg, lineWidth: 3).padding(-3)
                                    Circle().strokeBorder(MKLook.pick, lineWidth: 2.5).padding(-5.5)
                                }
                            }
                            .shadow(color: on ? MKLook.pick.opacity(0.45) : .clear, radius: 13)
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle(scale: 0.94))
                    .help(p.stop.aria)
                    .accessibilityLabel(p.stop.aria)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .position(x: p.x, y: cy)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(stops.isEmpty ? "Nothing renews in the next 30 days" : "Renewals in the next 30 days")
    }
}

// MARK: Tiles

/// ".su": the emoji (64pt), the price, the name; "3 days" in amber when it renews within the
/// week, the next charge's day softly otherwise; paused or ended faded. Picked: the lime ring.
@MainActor
struct MacRenewTile: View {
    var row: MacSubRow
    var L: Ledger
    var on: Bool
    var height: CGFloat
    var narrow: Bool
    var pick: () -> Void

    var body: some View {
        let late: Bool = row.next.map { $0 < L.todayIso } ?? false
        // Red: it ends after the next charge, or a charge is overdue. Amber countdown: a monthly
        // or yearly one renewing within the week (a weekly one always would be).
        let red: Bool = row.on && (row.ending || late)
        let soon: Bool = row.on && !red && row.cycle != .week
            && (row.next.map { L.daysUntil($0) <= RenewalCheck.lead } ?? false)
        let corner: String = soon ? MacRenewPlan.inDays(row.next ?? L.todayIso, L) : word
        Button(action: pick) {
            VStack(spacing: 5) {
                Text(row.icon).font(.system(size: narrow ? 46 : 64))
                    .lineLimit(1).fixedSize()
                HStack(spacing: 5) {
                    Text(L.money.num(row.bill.amt)).font(.geist(22, .semibold)).tracking(em: -0.02, size: 22)
                        .strikethrough(row.ended)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(row.cycle.badge).font(.geist(10, .semibold)).foregroundStyle(MacSubTok.badgeInk(row.cycle))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(MacSubTok.badge(row.cycle)))
                        .help(row.cycle.title)
                }
                Text(row.bill.name).font(.geist(13)).foregroundStyle(Tok.sub)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            .foregroundStyle(Tok.text)
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: max(118, height), maxHeight: max(118, height))
            .overlay(alignment: .topTrailing) {
                if soon {
                    Text(corner).font(.geist(12, .semibold)).foregroundStyle(Color(hex: 0x2A1206))
                        .padding(.horizontal, 9).frame(height: 24)
                        .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE2A6), Color(hex: 0xF5A76B)],
                                                                  startPoint: .leading, endPoint: .trailing)))
                        .padding(10)
                } else if !corner.isEmpty {
                    Text(corner).font(.geist(12, red ? .semibold : .regular)).foregroundStyle(red ? Tok.hot : Tok.sub)
                        .lineLimit(1)
                        .padding(.top, 12).padding(.trailing, 13)
                }
            }
            .background { GlassCardBackground(radius: 24) }
            .overlay {
                if on {
                    RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(MKLook.pick, lineWidth: 2)
                }
            }
            .shadow(color: on ? MKLook.pick.opacity(0.4) : .clear, radius: 13)
            .opacity(row.on ? 1 : 0.42)
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .macRingHover(radius: 24)
        .help(row.bill.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MacSubPlan.aria(row, L.money))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// The next charge's day (or ⏸, Ended, Ends, Due, a weekday this week) when no countdown shows.
    private var word: String {
        if row.paused { return "⏸" }
        guard let n = row.next else { return "Ended" }
        if row.ending { return "Ends" }
        if n < L.todayIso { return "Due" }
        if n == L.todayIso { return "Today" }
        if row.cycle == .week && L.daysUntil(n) < 7 { return MacSubPlan.weekday(n) }
        return MacSubPlan.short(n)
    }
}

// MARK: The picked one

@MainActor
struct MacRenewPicked: View {
    var row: MacSubRow
    var L: Ledger
    var narrow: Bool

    var body: some View {
        let sub: String = line
        let amt: Double = row.bill.amt
        let next: Double = row.price
        let changed: Bool = abs(next - amt) >= 0.005
        let note: String = (next > amt ? "▲ " : "▼ ") + L.money.num(next) + " from the next charge"
        VStack(spacing: 0) {
            MacRenewCoin(icon: row.icon, color: MacSubTok.tint(row.slot), size: narrow ? 104 : 132)
                .shadow(color: MacSubTok.tint(row.slot).opacity(0.55), radius: 20, y: 14)
                .padding(.bottom, 16)
            Text(row.bill.name).font(.geist(18, .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(L.money.num(amt)).font(.geist(narrow ? 40 : 46, .semibold)).tracking(em: -0.04, size: 46)
                    .contentTransition(.numericText())
                Text("/" + row.cycle.word).font(.geist(15, .medium)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.top, 10)
            Text(sub).font(.geist(13)).foregroundStyle(row.ending ? Tok.hot : Tok.sub)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.top, 8)
            if changed {
                Text(note).font(.geist(12, .semibold)).foregroundStyle(MacSubTok.amber)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .mkCard(vertical: 22, horizontal: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.bill.name), \(L.money.f(amt)) \(MacRenewPlan.per(row.cycle)), \(sub)"
                            + (changed ? ", \(L.money.f(next)) from the next charge" : ""))
    }

    /// "renews Dec 15", "Ends after Dec 15", "paused", "ended".
    private var line: String {
        if row.paused { return "paused" }
        guard let n = row.next else { return "ended" }
        if row.ending { return "Ends after " + MacSubPlan.short(n) }
        if n < L.todayIso { return "due since " + MacSubPlan.short(n) }
        return "renews " + MacSubPlan.short(n)
    }
}

// MARK: Still using this?

@MainActor
struct MacRenewCheck: View {
    var row: MacSubRow
    var L: Ledger
    var short: Bool
    /// Keeps this subscription picked once it's answered, so the answer and its Undo stay.
    var pin: () -> Void = {}
    @Environment(HouseholdStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The hold on this page ended it (only then is there an Undo that puts `priorStop` back).
    @State private var endedHere = false
    /// The two cancel steps show (nothing is saved until the hold).
    @State private var cancelling = false
    /// "I cancelled it" ticked (step 1).
    @State private var did = false
    /// What `stopAfter` was before the hold, for Undo.
    @State private var priorStop: String?
    /// "Ask me tomorrow" on this Mac: the day it asks again.
    @State private var snoozed: String?

    var body: some View {
        let b: Bill = row.bill
        Group {
            if row.paused {
                answered("⏸", "Paused", "No charges until you resume it", undo: nil)
            } else if let r = MacRenewPlan.renewal(b, L) {
                switch MacRenewPlan.state(b, renewal: r, L) {
                case .cancelled:
                    let title: String = L.money.num(row.price) + " back in the jar"
                    let when: String = "Ends " + MacSubPlan.short(b.stopAfter ?? r)
                    if endedHere && b.stopAfter == RenewalCheck.stopBefore(r) {
                        answered("🫙", title, when, undo: { undoEnd(b) })
                    } else {
                        answered("🫙", title, when, undo: nil)
                    }
                case .kept:
                    answered("👍", "Keeping it", "Renews " + MacSubPlan.short(r), undo: { undoKeep(b) })
                case .ask:
                    if b.stopAfter == r {
                        answered("✋", "Last charge " + MacSubPlan.short(r), "Stop after next is on", undo: nil)
                    } else if r < L.todayIso {
                        answered("⏳", "Charge due", "Due since " + MacSubPlan.short(r) + " · mark it paid below", undo: nil)
                    } else if isSnoozed {
                        answered("🌙", "Asking tomorrow", "Renews " + MacSubPlan.short(r), undo: { clearSnooze() })
                    } else if cancelling {
                        steps(b, r)
                    } else {
                        ask(b, r)
                    }
                }
            } else {
                answered("🏁", "Ended", "No charges left", undo: nil)
            }
        }
        .onAppear { snoozed = MacRenewPlan.snooze(row.id) }
    }

    private var isSnoozed: Bool { (snoozed ?? "") > L.todayIso }

    private func ask(_ b: Bill, _ r: String) -> some View {
        let per: String = L.money.f(row.monthly)
        let tomorrow: String = Period.addDays(L.todayIso, 1)
        return VStack(spacing: 0) {
            Text("Still using this?").font(.geist(20, .semibold)).tracking(em: -0.02, size: 20)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 14)
            HStack(spacing: 10) {
                choice("👍", "Keep", colors: [0xEAFBC0, 0xBDEFC4, 0x8FE3F0]) { keep(b, r) }
                    .accessibilityLabel("Keep \(b.name)")
                    .accessibilityHint("\(per) a month stays in the Subscriptions jar. Not asked again until the next renewal")
                choice("✂️", "Cancel", colors: [0xFFE3DE, 0xF9B9BC, 0xEE9298]) {
                    pin()
                    MacMotion.run(reduce, Motion.quick) { cancelling = true; did = false }
                }
                .accessibilityLabel("Cancel \(b.name)")
                .accessibilityHint("Two steps: cancel with the company, then end it here")
            }
            GlowButton("🌙 Ask me tomorrow", full: true, height: 42, fontSize: 15) {
                pin()
                snoozed = tomorrow
                MacRenewPlan.setSnooze(b.id, tomorrow)
            }
            .disabled(tomorrow > r)
            .padding(.top, 10)
            .help("Ask again tomorrow, on this Mac")
            .accessibilityHint("Asks again tomorrow on this Mac")
        }
        .mkCard()
    }

    private func choice(_ emoji: String, _ title: String, colors: [UInt32], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(emoji).font(.system(size: 34)).accessibilityHidden(true)
                Text(title).font(.geist(17, .semibold))
            }
            .foregroundStyle(Color(hex: 0x14231C))
            .frame(maxWidth: .infinity)
            .frame(height: short ? 92 : 112)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(stops: [Gradient.Stop(color: Color(hex: colors[0]), location: 0),
                                             Gradient.Stop(color: Color(hex: colors[1]), location: 0.55),
                                             Gradient.Stop(color: Color(hex: colors[2]), location: 1)],
                                     startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1))))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.97))
        .macRingHover(radius: 24)
    }

    /// 1. Cancel with them (Tandem can't), 2. End it here (the hold); "Keep it after all".
    private func steps(_ b: Bill, _ r: String) -> some View {
        VStack(spacing: 10) {
            step(did ? "✓" : "1", "Cancel with them", on: !did, done: did)
            GlowButton(did ? "Undo" : "I cancelled it", full: true, height: 42, fontSize: 14) {
                MacMotion.run(reduce, Motion.quick) { did.toggle() }
            }
            .accessibilityHint(did ? "Unticks step 1" : "Ticks step 1: you cancelled it with the company")
            step("2", "End it here", on: did, done: false)
            HoldButton("Hold when it’s cancelled", doneTitle: "Cancelled", done: false, holdingTitle: "Keep holding",
                       kind: .primary, full: true, voiceLabel: "End \(b.name) here, before \(RenewalCheck.spoken(r))",
                       height: 46, fontSize: 15, weight: .semibold,
                       onConfirm: { end(b, r) })
                .help("Press and hold (or press Return): it ends the day before " + MacSubPlan.short(r))
            Button { MacMotion.run(reduce, Motion.quick) { cancelling = false } } label: {
                Text("Keep it after all").font(.geist(13, .medium)).foregroundStyle(Tok.sub)
                    .frame(minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Goes back to the question")
        }
        .mkCard()
    }

    private func step(_ mark: String, _ text: String, on: Bool, done: Bool) -> some View {
        HStack(spacing: 12) {
            Text(mark).font(.geist(14, .semibold))
                .foregroundStyle(done ? Color(hex: 0x08110D) : Tok.text)
                .frame(width: 32, height: 32)
                .background {
                    if done {
                        Circle().fill(LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom))
                    } else {
                        Circle().strokeBorder(MKLook.ghost, lineWidth: 2)
                    }
                }
            Text(text).font(.geist(14, .medium))
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(MKLook.fill))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(on ? MKLook.pick : MKLook.line, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((done ? "Done: " : "Step \(mark): ") + text)
    }

    private func answered(_ emoji: String, _ title: String, _ sub: String, undo: (() -> Void)?) -> some View {
        VStack(spacing: 0) {
            Text(emoji).font(.system(size: 44)).accessibilityHidden(true)
            Text(title).font(.geist(20, .semibold)).tracking(em: -0.02, size: 20)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.top, 8)
            Text(sub).font(.geist(13)).foregroundStyle(Tok.sub).padding(.top, 6)
            if let undo {
                GlowButton("Undo", compact: true, height: 38, fontSize: 14, hPad: 18, action: undo)
                    .padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .mkCard(vertical: short ? 16 : 24, horizontal: 18)
        .accessibilityElement(children: .combine)
    }

    // MARK: Changes (field-level: `renewKept.<id>`, and the bill's own `stopAfter`)

    private func keep(_ b: Bill, _ r: String) {
        pin()
        store.updateHousehold(["renewKept.\(b.id)": r])
        clearSnooze()
        AccessibilityNotification.Announcement("Keeping \(b.name)").post()
    }

    private func undoKeep(_ b: Bill) {
        store.updateHousehold(["renewKept.\(b.id)": ""])
    }

    /// Ends it here: its last day is the day before the renewal, so the renewal never charges.
    /// Only `stopAfter` is written.
    private func end(_ b: Bill, _ r: String) {
        guard r >= L.todayIso else { return }
        pin()
        priorStop = b.stopAfter
        endedHere = true
        store.setBillStop(b.id, RenewalCheck.stopBefore(r))
        clearSnooze()
        cancelling = false
        AccessibilityNotification.Announcement("\(b.name) ends \(RenewalCheck.spoken(r))").post()
    }

    /// Puts back what `stopAfter` was before this page's hold (never an older stop).
    private func undoEnd(_ b: Bill) {
        guard endedHere else { return }
        store.setBillStop(b.id, priorStop)
        priorStop = nil
        endedHere = false
    }

    private func clearSnooze() {
        snoozed = nil
        MacRenewPlan.setSnooze(row.id, nil)
    }
}

// MARK: In a year

/// "IN A YEAR 588" and twelve dots: a month each (a yearly one: its one charge, the rest dashed).
struct MacRenewYear: View {
    var row: MacSubRow
    var L: Ledger

    var body: some View {
        let total: Double = MacSubPlan.price(row.bill) * MacRenewPlan.times(row.cycle)
        let c: Color = MacSubTok.tint(row.slot)
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 9) {
                Cap("In a year")
                Text(L.money.num(total)).font(.geist(32, .semibold)).tracking(em: -0.03, size: 32)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 8)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(16), spacing: 6), count: 6), spacing: 6) {
                ForEach(0..<12, id: \.self) { k in
                    if row.cycle == .year && k > 0 {
                        Circle().strokeBorder(MKLook.ghost, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                            .frame(width: 16, height: 16)
                    } else {
                        Circle().fill(c).frame(width: 16, height: 16)
                    }
                }
            }
            .frame(width: 6 * 16 + 5 * 6)
            .accessibilityHidden(true)
        }
        .frame(maxHeight: .infinity)
        .mkCard()
        .opacity(row.on ? 1 : 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("In a year, \(L.money.f(total))")
    }
}
