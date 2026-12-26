import SwiftUI

// Subscriptions › Renewal check (Renew25Duo, Renew25DuoCancel, Renew25DuoDone, Renew25Fold,
// Renew25Up and their Paper twins). The rules are in `RenewalCheck` (Model) and `RenewalPlan`.
//
// Left (open Duo) or first: the subscription's icon in a glowing tile inside a ring of seven
// arcs (amber while it's a question, lime once kept, grey once cancelled), the days to the
// renewal on a badge (a tick once answered), your other subscriptions faded around it (not
// folded); its name, "Renews Sat, Jan 9" (or "Ends Jan 9") and its price "a year".
// Right (or below), by where the check stands:
// - "Still using this?": Keep (what it puts in the jar a month) and Cancel (2 steps), then
//   "Ask me tomorrow" (this phone asks again tomorrow morning).
// - Keeping it: what goes in the jar a month and its twelve shares; Undo.
// - Cancelling ("Still renews Jan 9"): 1. Cancel with them (Twofold can't), 2. Free 20 a month
//   (once you've cancelled); "Hold when it's cancelled" ends it here (the existing `stopAfter`,
//   the day before the renewal); "Keep it after all" goes back. Until the hold it keeps counting.
// - All done: both steps ticked; Undo.
// Then "Next check" (the next yearly renewal, and the day its check comes; tap to open it) and
// this phone's renewal reminders switch.
// Reduce Motion: the tile doesn't bob.

/// Where a check stands on the page.
enum RenewPhase: Equatable {
    case ask, kept, cancelling, done
}

/// Renew25's colours.
enum RenewLook {
    static let amber = Color(hex: 0xF3C86B)
    static let lime = Color(hex: 0xD8F59A)
    static let grey = Color(hex: 0x8A938F)
    static let ink = Color(hex: 0x08110D)

    static func gradient(_ c: [UInt32], _ at: [Double]) -> LinearGradient {
        let stops: [Gradient.Stop] = zip(c, at).map { (p: (UInt32, Double)) -> Gradient.Stop in
            Gradient.Stop(color: Color(hex: p.0), location: p.1)
        }
        // CSS 150°–160°: from the top left towards the bottom right.
        return LinearGradient(stops: stops, startPoint: UnitPoint(x: 0.3, y: 0.03), endPoint: UnitPoint(x: 0.7, y: 0.97))
    }

    static let mint = gradient([0xE9FFF6, 0x9FE8CF, 0x4FB595], [0, 0.5, 1])
    static let warm = gradient([0xFFF1D2, 0xF7C073, 0xE58A4E], [0, 0.52, 1])
    static let off = gradient([0xDDE3E0, 0x98A29D, 0x69736E], [0, 0.55, 1])
    static let keep = gradient([0xF0FFC9, 0xC9F3A8, 0x8FE3F0], [0, 0.45, 1])
    static let cancel = gradient([0xFFE9E6, 0xF8B7AE, 0xEE8C93], [0, 0.5, 1])
    static let green = gradient([0xF0FFC9, 0xB8EFB4, 0x8FE3F0], [0, 0.45, 1])
    static let bars = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)
}

@MainActor
struct RenewalCheckView: View {
    let billId: String
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// The two cancel steps show (nothing is saved until the hold: it keeps counting).
    @State private var cancelling = false
    /// "Ask me tomorrow" on this phone: the day it asks again.
    @State private var snoozed: String?
    @State private var remind = LocalReminders.isOn(.renewal)
    /// What `stopAfter` was before the hold, for Undo.
    @State private var priorStop: String?

    init(billId: String) {
        self.billId = billId
        _snoozed = State(initialValue: RenewalPlan.snooze(billId))
    }

    private var posture: MatchPosture {
        if router.isWide && !halfPane { return .wide }
        return railShown ? .folded : .upright
    }

    var body: some View {
        if let L = store.ledger() {
            // Fix 27: the renewal check's own warm light (Renew25Duo).
            if let b = L.bills.first(where: { $0.id == billId }), let r = RenewalPlan.renewal(b, L) {
                page(L, b, r).environment(\.pageGlow, .renewal)
            } else {
                gone(L).environment(\.pageGlow, .renewal)
            }
        }
    }

    // MARK: Numbers

    private func phase(_ b: Bill, _ r: String, _ L: Ledger) -> RenewPhase {
        switch RenewalPlan.state(b, renewal: r, L) {
        case .cancelled: return .done
        case .kept: return .kept
        case .ask: return cancelling ? .cancelling : .ask
        }
    }

    /// What it puts in the jar a month ("20").
    private func perMonth(_ b: Bill) -> Double { SubPlan.price(b) * SubPlan.cycle(b).perMonth }

    private func isSnoozed(_ L: Ledger) -> Bool {
        guard let s = snoozed else { return false }
        return s > L.todayIso
    }

    // MARK: Layout

    private func page(_ L: Ledger, _ b: Bill, _ r: String) -> some View {
        let ph = phase(b, r, L)
        let rows: [SubRow] = SubPlan.rows(L)
        return SplitPage(title: "Renewal check", cap: "Subscriptions", route: .renewal(billId), spacing: 12) {
            RenewOrb(icon: SubPlan.icon(b), others: others(rows), phase: ph,
                     days: RenewalCheck.daysLeft(today: L.todayIso, renewal: r), posture: posture)
                .rise(0)
            nameRow(L, b, r, ph)
        } detail: {
            decision(L, b, r, ph)
            nextCheck(L, rows)
            SwitchRow(title: "Remind me 7 days before renewals", sub: "A notification on this phone for each yearly subscription",
                      isOn: Binding<Bool>(get: { remind }, set: { (v: Bool) in setRemind(v, L) }), first: true)
                .padding(.horizontal, 6)
        }
    }

    /// The other subscriptions' icons and colours, faded round the ring (at most six).
    private func others(_ rows: [SubRow]) -> [RenewStray] {
        let list: [SubRow] = rows.filter { $0.id != billId }
        return Array(list.prefix(6)).map { (x: SubRow) -> RenewStray in
            RenewStray(id: x.id, icon: x.icon, tint: SubTok.tint(x.slot))
        }
    }

    /// Its name and when it renews (or ends), its price on the right.
    private func nameRow(_ L: Ledger, _ b: Bill, _ r: String, _ ph: RenewPhase) -> some View {
        let line: String = ph == .done ? "Ends \(RenewalCheck.short(r))" : "Renews \(RenewalCheck.dayLabel(r))"
        let spoken: String = ph == .done ? "Ends \(RenewalCheck.spoken(r))" : "Renews \(RenewalCheck.spoken(r))"
        let price: Double = SubPlan.price(b)
        let per: String = "a \(SubPlan.cycle(b).word)"
        return HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(b.name).font(.geist(23, .semibold)).tracking(em: -0.02, size: 23).lineLimit(1).minimumScaleFactor(0.7)
                Text(line).font(.geist(14)).foregroundStyle(Tok.sub).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 5) {
                Text(L.money.num(price)).font(.geist(40, .semibold)).tracking(em: -0.03, size: 40)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(per).font(.geist(14)).foregroundStyle(Tok.sub)
            }
        }
        .foregroundStyle(Tok.text)
        .padding(.horizontal, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(b.name), \(L.money.f(price)) \(per). \(spoken)")
    }

    @ViewBuilder
    private func decision(_ L: Ledger, _ b: Bill, _ r: String, _ ph: RenewPhase) -> some View {
        switch ph {
        case .ask: askPart(L, b, r)
        case .kept: keptPart(L, b, r)
        case .cancelling, .done: cancelPart(L, b, r, done: ph == .done)
        }
    }

    private func heading(_ text: String, size: CGFloat) -> some View {
        Text(text).font(.geist(size, .semibold)).tracking(em: -0.035, size: size)
            .foregroundStyle(Tok.text)
            .lineLimit(2).minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6).padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }

    // "Still using this?"

    @ViewBuilder
    private func askPart(_ L: Ledger, _ b: Bill, _ r: String) -> some View {
        let m = L.money
        let tall: CGFloat = posture == .folded ? 168 : 190
        heading("Still using this?", size: posture == .wide ? 38 : 36)
        HStack(spacing: 12) {
            RenewChoice(emoji: "👍", title: "Keep", sub: "\(m.num(perMonth(b))) a month", fill: RenewLook.keep,
                        glow: Color(hex: 0xA0F0C8, opacity: 0.35), height: tall) { keep(b, r) }
                .accessibilityLabel("Keep \(b.name)")
                .accessibilityHint("\(m.f(perMonth(b))) a month stays in the Subscriptions jar. Not asked again until the next renewal")
            RenewChoice(emoji: "✂️", title: "Cancel", sub: "2 steps", fill: RenewLook.cancel,
                        glow: Color(hex: 0xF58C93, opacity: 0.25), height: tall) {
                withAnimation(Motion.pick(reduce, Motion.quick)) { cancelling = true }
            }
            .accessibilityLabel("Cancel \(b.name)")
            .accessibilityHint("Two steps: cancel with the company, then end it here")
        }
        .padding(.top, 6)
        let later: String = isSnoozed(L) ? "✓ Asking on \(RenewalCheck.weekday(snoozed ?? L.todayIso))" : "Ask me tomorrow"
        GlowButton("🕐 \(later)", full: true, height: 50, fontSize: 15) { toggleLater(L, r) }
            .disabled(!isSnoozed(L) && Period.addDays(L.todayIso, 1) > r)
            .accessibilityLabel(later)
            .accessibilityAddTraits(isSnoozed(L) ? .isSelected : [])
            .accessibilityHint(isSnoozed(L) ? "Stops the reminder tomorrow" : "This phone reminds you again tomorrow morning")
    }

    // "Keeping it"

    @ViewBuilder
    private func keptPart(_ L: Ledger, _ b: Bill, _ r: String) -> some View {
        let m = L.money
        let yearly = SubPlan.cycle(b) == .year
        let shares: Int = RenewalCheck.shares(monthsLeft: SubPlan.months(L.ym, Period.key(r, start: L.cycleStart)))
        VStack(alignment: .leading, spacing: 0) {
            Text("Keeping it").font(.geist(36, .semibold)).tracking(em: -0.03, size: 36)
                .foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            Text("🫙 \(m.num(perMonth(b))) a month in the jar").font(.geist(15)).foregroundStyle(Tok.sub)
                .padding(.top, 8)
                .accessibilityLabel("\(m.f(perMonth(b))) a month in the Subscriptions jar")
            if yearly {
                RenewShares(filled: shares)
                    .padding(.top, 12)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(shares >= 12 ? "Twelve months set aside" : "\(shares) of twelve months set aside")
            }
        }
        .glassCard(vertical: 22, horizontal: 18)
        GlowButton("Undo", full: true) { undoKeep(b) }
            .accessibilityHint("Asks again whether you're still using it")
    }

    // Cancelling, and all done

    @ViewBuilder
    private func cancelPart(_ L: Ledger, _ b: Bill, _ r: String, done: Bool) -> some View {
        let m = L.money
        let per: String = m.num(perMonth(b))
        heading(done ? "All done" : "Still renews \(RenewalCheck.short(r))", size: 34)
            .padding(.bottom, 2)
        RenewStep(emoji: "🏢", look: done ? .green : .warm,
                  title: done ? "✓ You cancelled it" : "1. Cancel with them",
                  text: done ? "With the company" : "Twofold can’t do this part")
        RenewStep(emoji: "🫙", look: done ? .green : .waiting,
                  title: done ? "✓ \(per) a month is free" : "2. Free \(per) a month",
                  text: done ? "Back in the Subscriptions jar" : "Once you’ve cancelled")
        if !done {
            HoldButton("Hold when it’s cancelled", doneTitle: "Cancelled", done: false, holdingTitle: "Keep holding",
                       kind: .primary, full: true, voiceLabel: "Mark \(b.name) as cancelled with the company",
                       height: 56, fontSize: 16, weight: .semibold,
                       onConfirm: { end(b, r) })
                .accessibilityHint("Ends it here before \(RenewalCheck.spoken(r)). Double-tap, or touch and hold")
        }
        GlowButton(done ? "Undo" : "Keep it after all", full: true, height: 48, fontSize: 15) {
            if done { undoEnd(b) } else {
                withAnimation(Motion.pick(reduce, Motion.quick)) { cancelling = false }
            }
        }
        .accessibilityHint(done ? "It renews again as before" : "Goes back to the question")
    }

    // "Next check"

    private func nextCheck(_ L: Ledger, _ rows: [SubRow]) -> some View {
        let next: (bill: Bill, renewal: String)? = RenewalPlan.upcoming(L, except: billId)
        let slot: Int = next.flatMap { n in rows.first { $0.id == n.bill.id }?.slot } ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Next check")
            if let n = next {
                let check: String = max(L.todayIso, RenewalCheck.checkDay(n.renewal))
                Button {
                    withAnimation(Motion.pick(reduce)) { router.swap(.renewal(n.bill.id)) }
                } label: {
                    HStack(spacing: 12) {
                        Text(SubPlan.icon(n.bill)).font(.system(size: 25))
                            .frame(width: 48, height: 48)
                            .background { RoundedRectangle(cornerRadius: 16, style: .continuous).fill(SubTok.tint(slot)) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(n.bill.name).font(.geist(16, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                            Text("Renews \(RenewalCheck.short(n.renewal))").font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(RenewalCheck.short(check)).font(.geist(20, .semibold)).foregroundStyle(Tok.text).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.top, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Next check \(RenewalCheck.spoken(check)): \(n.bill.name), renews \(RenewalCheck.spoken(n.renewal))")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens its renewal check")
            } else {
                Text("No other yearly subscription renews in the next year.")
                    .font(.geist(13)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
        .glassCard(vertical: 14, horizontal: 16)
    }

    /// The subscription was deleted, or it's paused and nothing renews.
    private func gone(_ L: Ledger) -> some View {
        let b: Bill? = L.bills.first { $0.id == billId }
        let paused = b.map { SubPlan.paused($0) } ?? false
        return Page(title: "Renewal check", cap: "Subscriptions", route: .renewal(billId)) {
            EmptyState(icon: paused ? "⏸" : "🔁",
                       title: paused ? "\(b?.name ?? "It")’s paused" : "Nothing renews",
                       text: paused ? "A paused subscription doesn't renew. Resume it in Subscriptions to check it again."
                                    : "This subscription isn't there any more, or it has no renewal coming.",
                       action: (label: "Subscriptions", run: { withAnimation(Motion.spring) { router.back() } }))
                .glassCard(padding: 23)
        }
    }

    // MARK: Changes

    private func keep(_ b: Bill, _ r: String) {
        store.updateHousehold(["renewKept.\(b.id)": r])
        clearSnooze()
        AccessibilityNotification.Announcement("Keeping \(b.name)").post()
    }

    private func undoKeep(_ b: Bill) {
        store.updateHousehold(["renewKept.\(b.id)": ""])
    }

    /// Ends it here: its last day is the day before the renewal, so the renewal never charges
    /// and its share of the jar is free.
    private func end(_ b: Bill, _ r: String) {
        priorStop = b.stopAfter
        var nb = b
        nb.stopAfter = RenewalCheck.stopBefore(r)
        store.save(nb)
        clearSnooze()
        cancelling = false
        AccessibilityNotification.Announcement("\(b.name) ends \(RenewalCheck.spoken(r))").post()
    }

    private func undoEnd(_ b: Bill) {
        var nb = b
        nb.stopAfter = priorStop
        store.save(nb)
        priorStop = nil
    }

    private func clearSnooze() {
        snoozed = nil
        RenewalPlan.setSnooze(billId, nil)
    }

    /// "Ask me tomorrow" (again: never mind). Asking needs notifications: the permission is asked
    /// here, the first time.
    private func toggleLater(_ L: Ledger, _ r: String) {
        if isSnoozed(L) {
            clearSnooze()
        } else {
            let day = Period.addDays(L.todayIso, 1)
            snoozed = day
            RenewalPlan.setSnooze(billId, day)
            if !remind {
                remind = true
                LocalReminders.set(.renewal, on: true)
            }
        }
        Task { @MainActor in
            if await LocalReminders.requestIfNeeded(), let fresh = store.ledger() {
                await ReminderSync.scheduleRenewals(fresh)
            }
        }
    }

    private func setRemind(_ on: Bool, _ L: Ledger) {
        remind = on
        LocalReminders.set(.renewal, on: on)
        Task { @MainActor in
            if on {
                guard await LocalReminders.requestIfNeeded() else { return }
            }
            if let fresh = store.ledger() { await ReminderSync.scheduleRenewals(fresh) }
        }
    }
}

// MARK: - Pieces

/// Another subscription's icon, faded round the ring.
struct RenewStray: Identifiable {
    let id: String
    let icon: String
    let tint: Color
}

/// The ring (".orb"): seven arcs round the subscription's tile, the days badge, the other
/// subscriptions faded round it (not folded).
private struct RenewOrb: View {
    let icon: String
    let others: [RenewStray]
    let phase: RenewPhase
    let days: Int
    let posture: MatchPosture
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var bob = false

    init(icon: String, others: [RenewStray], phase: RenewPhase, days: Int, posture: MatchPosture) {
        self.icon = icon; self.others = others; self.phase = phase; self.days = days; self.posture = posture
    }

    private var height: CGFloat { posture == .wide ? 392 : posture == .folded ? 226 : 296 }
    private var ring: CGFloat { posture == .wide ? 310 : posture == .folded ? 218 : 286 }
    private var tile: CGFloat { posture == .folded ? 118 : 168 }
    private var badge: CGFloat { posture == .folded ? 56 : 66 }

    private var ringColor: Color {
        switch phase {
        case .kept: return RenewLook.lime
        case .done: return RenewLook.grey
        case .ask, .cancelling: return RenewLook.amber
        }
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                if posture != .folded { strays(g.size) }
                RenewRing()
                    .stroke(ringColor, style: StrokeStyle(lineWidth: ring * 13 / 310, lineCap: .round))
                    .frame(width: ring, height: ring)
                    .position(x: g.size.width / 2, y: g.size.height / 2)
                    .animation(Motion.pick(reduce, Motion.tint), value: phase)
                appTile
                    .offset(y: bob ? -7 : 0)
                    .position(x: g.size.width / 2, y: g.size.height / 2)
                badgeView
                    .position(x: g.size.width / 2 + (posture == .folded ? 62 : 83),
                              y: g.size.height / 2 - (posture == .folded ? 60 : 83))
            }
        }
        .frame(height: height)
        .onAppear { startBob() }
        .onChange(of: reduce) { _, _ in startBob() }
        .onChange(of: phase) { _, _ in startBob() }
    }

    private func startBob() {
        let still = reduce || phase == .done
        if still {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { bob = false }
        } else if !bob {
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { bob = true }
        }
    }

    private var appTile: some View {
        let fill: LinearGradient = phase == .done ? RenewLook.off : phase == .cancelling ? RenewLook.warm : RenewLook.mint
        let glow: Color = phase == .done ? .clear : phase == .cancelling ? Color(hex: 0xF5A76B, opacity: 0.5) : Color(hex: 0x8CF0C8, opacity: 0.45)
        let r: CGFloat = posture == .folded ? 36 : 50
        return Text(icon)
            .font(.system(size: posture == .folded ? 62 : 88))
            .frame(width: tile, height: tile)
            .background {
                RoundedRectangle(cornerRadius: r, style: .continuous).fill(fill)
                    .overlay(alignment: .top) {
                        RoundedRectangle(cornerRadius: r, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.8), lineWidth: 1)
                            .mask { LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .center) }
                    }
            }
            .shadow(color: glow, radius: 35)
            .shadow(color: phase == .done ? .clear : Color.black.opacity(scheme == .light ? 0.25 : 0.6), radius: 20, y: 26)
            .animation(Motion.pick(reduce, Motion.tint), value: phase)
            .accessibilityHidden(true)
    }

    private var badgeView: some View {
        let answered = phase == .kept || phase == .done
        let n = max(0, days)
        let voice: String = phase == .kept ? "Kept" : phase == .done ? "Cancelled"
            : days < 0 ? "It has renewed" : n == 0 ? "Renews today" : "\(n) \(n == 1 ? "day" : "days") until it renews"
        return ZStack {
            Circle().fill(RenewLook.ink)
            Circle().strokeBorder(answered ? RenewLook.lime : RenewLook.amber, lineWidth: 3)
            if answered {
                Text("✓").font(.geist(posture == .folded ? 26 : 32, .semibold)).foregroundStyle(RenewLook.lime)
            } else {
                VStack(spacing: 0) {
                    Text("\(n)").font(.geist(posture == .folded ? 21 : 25, .semibold)).foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(n == 1 ? "day" : "days").font(.geist(11, .medium)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: badge, height: badge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
    }

    /// The faded icons (58pt, 19pt corners) at the board's six places.
    private func strays(_ size: CGSize) -> some View {
        let w = size.width, h = size.height, half: CGFloat = 29
        let spots: [CGPoint] = [
            CGPoint(x: half, y: 14 + half),
            CGPoint(x: w - 4 - half, y: half),
            CGPoint(x: half, y: h - 60 - half),
            CGPoint(x: w - half, y: h - 74 - half),
            CGPoint(x: w - 40 - half, y: h - half),
            CGPoint(x: 42 + half, y: h - half),
        ]
        let shown: [RenewStray] = Array(others.prefix(spots.count))
        return ZStack {
            ForEach(Array(shown.enumerated()), id: \.element.id) { (item: (offset: Int, element: RenewStray)) in
                Text(item.element.icon).font(.system(size: 28))
                    .frame(width: 58, height: 58)
                    .background { RoundedRectangle(cornerRadius: 19, style: .continuous).fill(item.element.tint) }
                    .saturation(0.6)
                    .opacity(scheme == .light ? 0.5 : 0.34)
                    .position(spots[item.offset])
            }
        }
        .accessibilityHidden(true)
    }
}

/// Seven arcs round a circle (the board's ring: 43° each, 8.6° apart, the first just right of
/// the top), drawn at the middle of the stroke.
private struct RenewRing: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r: CGFloat = min(rect.width, rect.height) * 145 / 310
        let step: Double = 360.0 / 7.0
        let gap: Double = 8.6
        for i in 0..<7 {
            let start: Double = -90 + gap / 2 + Double(i) * step
            p.move(to: CGPoint(x: c.x + r * CGFloat(cos(start * .pi / 180)), y: c.y + r * CGFloat(sin(start * .pi / 180))))
            p.addArc(center: c, radius: r, startAngle: .degrees(start), endAngle: .degrees(start + step - gap), clockwise: false)
        }
        return p
    }
}

/// Keep or Cancel (".qb", 34pt corners): a big emoji, the word (22pt) and a note (13pt).
private struct RenewChoice: View {
    let emoji: String
    let title: String
    let sub: String
    let fill: LinearGradient
    let glow: Color
    let height: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Text(emoji).font(.system(size: 58)).accessibilityHidden(true)
                Text(title).font(.geist(22, .semibold))
                Text(sub).font(.geist(13, .medium)).opacity(0.85)
            }
            .foregroundStyle(RenewLook.ink)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: 34, style: .continuous).fill(fill)
                    .overlay {
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5)
                    }
            }
            .shadow(color: glow, radius: 20)
            .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
    }
}

/// A cancel step (".stp2"): the icon tile (62pt, 21pt corners) and the step's title and note.
private struct RenewStep: View {
    enum Look { case warm, green, waiting }
    let emoji: String
    let look: Look
    let title: String
    let text: String

    var body: some View {
        HStack(spacing: 14) {
            icon
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(text).font(.geist(14)).foregroundStyle(Tok.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .glassCard(vertical: 18, horizontal: 16)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var icon: some View {
        let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        switch look {
        case .warm:
            Text(emoji).font(.system(size: 31)).frame(width: 62, height: 62)
                .background { shape.fill(RenewLook.warm) }
                .accessibilityHidden(true)
        case .green:
            Text(emoji).font(.system(size: 31)).frame(width: 62, height: 62)
                .background { shape.fill(RenewLook.green) }
                .accessibilityHidden(true)
        case .waiting:
            Text(emoji).font(.system(size: 31)).frame(width: 62, height: 62)
                .grayscale(1)
                .opacity(0.75)
                .background {
                    shape.fill(MatchLook.wash)
                        .overlay { shape.strokeBorder(MatchLook.ghost, style: StrokeStyle(lineWidth: 2, dash: [5, 4])) }
                }
                .accessibilityHidden(true)
        }
    }
}

/// Twelve monthly shares (".twl"): filled up to what's set aside, dashed after.
private struct RenewShares: View {
    let filled: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<12, id: \.self) { (i: Int) in
                if i < filled {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(RenewLook.bars)
                        .frame(maxWidth: .infinity).frame(height: 30)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(MatchLook.ghost, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(maxWidth: .infinity).frame(height: 30)
                }
            }
        }
    }
}

/// Subscriptions' card while a renewal check is waiting: "✂️ Renewal check · Phone insurance
/// renews in 7 days" (and how many more are waiting). Opens the check.
struct RenewalDueCard: View {
    let name: String
    let days: Int
    let more: Int
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Text("✂️").font(.system(size: 24))
                    .frame(width: 44, height: 44)
                    .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(RenewLook.amber) }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Renewal check").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    Text(line).font(.geist(13)).foregroundStyle(Tok.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 18, weight: 2.2)
                    .foregroundStyle(Tok.text).opacity(0.6)
            }
            .padding(.vertical, 13).padding(.horizontal, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                GlassCardBackground(radius: 26)
                    .overlay {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .strokeBorder(Color.dyn(0xF3C86B, 0x9A6A00, night: 0.55, paper: 0.55), lineWidth: 1.5)
                    }
            }
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Renewal check. \(line)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Asks whether you're still using it")
    }

    private var line: String {
        let when: String = days <= 0 ? "renews today" : days == 1 ? "renews tomorrow" : "renews in \(days) days"
        let rest: String = more > 0 ? " · \(more) more" : ""
        return "\(name) \(when)\(rest)"
    }
}
