import SwiftUI

/// "Is this a subscription?" (Ask25Duo / Ask25Fold / Ask25Up and their Paper twins), floating
/// with the toasts after a spend is saved that repeats last month's (`BillAsk.match`).
/// The light card (".askw", the same in Night and Paper): the payee's tile, the question and
/// "Story app · AED 18, same as last month"; the two charges as dots on a dotted line with the
/// next one dashed ("Nov 12 · Dec 12 · Jan 12"); "Yes, every month" and "No".
/// - Yes makes a monthly subscription (rent, utilities and insurance: a monthly bill) on that
///   day, this month already paid by the spend; the card then says "Added to Subscriptions"
///   with "See Subscriptions" and Undo (which deletes it and asks again).
/// - No puts the payee on the household's list (`Household.billAskNo`): never asked again, on
///   either phone.
/// Left alone, the question goes after 15 seconds (8 once added); swipe it down to put it away.
@MainActor
struct BillAskCard: View {
    let prompt: BillAskPrompt
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    private static let ink = Color.dyn(0x08110D, 0x08110D)
    private static let sub = Color.dyn(0x33463D, 0x33463D)
    private static let lineInk = Color.dyn(0x24443A, 0x24443A)
    private static let dots = Color.dyn(0x5B7A6C, 0x5B7A6C)
    private static let yesFill = Color.dyn(0x08110D, 0x08110D)
    private static let yesInk = Color.dyn(0xE9FFC2, 0xE9FFC2)
    private static let noFill = Color.dyn(0x08110D, 0x08110D, night: 0.1, paper: 0.1)
    private static let tile = Color.dyn(0xFFFFFF, 0xFFFFFF)
    private static let shadow = Color.dyn(0x000000, 0x163C32, night: 0.75, paper: 0.45)
    private static let glow = Color.dyn(0xAAF0CD, 0xAAF0CD, night: 0.32, paper: 0)
    private static let edge = Color.dyn(0xFFFFFF, 0x163C32, night: 0, paper: 0.12)
    private static let face: [Color] = [Color.dyn(0xF7FFE6, 0xF7FFE6), Color.dyn(0xCFF3E2, 0xCFF3E2), Color.dyn(0xBFE6F6, 0xBFE6F6)]
    private static let dotColors: [Color] = [Color.dyn(0xF6EEFF, 0xF6EEFF), Color.dyn(0xCDB0FF, 0xCDB0FF), Color.dyn(0x8C6BD8, 0x8C6BD8)]

    private var m: BillAskMatch { prompt.match }
    private var added: Bool { prompt.addedBillId != nil }
    private var money: Money { Money(currency: store.household?.currency ?? "AED") }
    private var isSub: Bool { m.kind == .sub }
    private var pageName: String { isSub ? "Subscriptions" : "Bills" }

    /// "Dec 12"
    static func monthDay(_ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        return "\(DateKit.monthName(String(iso.prefix(7)), short: true)) \(d)"
    }

    /// "December 12"
    static func spokenDay(_ iso: String) -> String {
        let d = Int(iso.suffix(2)) ?? 1
        return "\(DateKit.monthName(String(iso.prefix(7)))) \(d)"
    }

    /// What VoiceOver reads for the card, and announces when it appears.
    static func question(_ m: BillAskMatch, _ money: Money) -> String {
        let q: String = m.kind == .sub ? "Is this a subscription?" : "Is this a monthly bill?"
        return "\(m.name) was \(money.f(m.previousAmount)) on \(spokenDay(m.previousDate)) and \(money.f(m.amount)) on \(spokenDay(m.date)). \(q)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            timeline
                .padding(.horizontal, 6)
                .padding(.vertical, 12)
            buttons
        }
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(LinearGradient(colors: BillAskCard.face, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(BillAskCard.edge, lineWidth: 1))
                .shadow(color: BillAskCard.glow, radius: 22)
                .shadow(color: BillAskCard.shadow, radius: 24, y: 22)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(aria)
    }

    private var aria: String {
        if added { return "\(m.name) added to \(pageName), next on \(BillAskCard.spokenDay(m.nextDate))" }
        return BillAskCard.question(m, money)
    }

    private var top: some View {
        let title: String = added ? "Added to \(pageName)" : (isSub ? "Is this a subscription?" : "Is this a monthly bill?")
        let same: Bool = abs(m.amount - m.previousAmount) < 0.5
        let was: String = same ? "same as last month" : "\(money.f(m.previousAmount)) last month"
        let line: String = added ? "\(m.name) · \(money.f(m.amount)) a month" : "\(m.name) · \(money.f(m.amount)), \(was)"
        let emoji: String = added ? (isSub ? "🔁" : "🧾") : Catalog.emoji(m.cat)
        return HStack(spacing: 12) {
            Text(emoji).font(.system(size: 25))
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(BillAskCard.tile))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.geist(17, .semibold)).tracking(em: -0.015, size: 17)
                    .foregroundStyle(BillAskCard.ink)
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
                Text(line).font(.geist(13)).foregroundStyle(BillAskCard.sub)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
        }
    }

    /// The two charges and the next one: dot, date, dotted line …, the next as a dashed ring
    /// (a full dot once added).
    private var timeline: some View {
        HStack(spacing: 0) {
            dot(filled: true)
            Text(BillAskCard.monthDay(m.previousDate)).padding(.leading, 7)
            AskDots().stroke(BillAskCard.dots, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 4]))
                .frame(height: 2).frame(maxWidth: .infinity).padding(.horizontal, 8)
            dot(filled: true)
            Text(BillAskCard.monthDay(m.date)).padding(.leading, 7)
            AskDots().stroke(BillAskCard.dots, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 4]))
                .frame(height: 2).frame(maxWidth: .infinity).padding(.horizontal, 8)
            dot(filled: added)
            Text(BillAskCard.monthDay(m.nextDate)).padding(.leading, 7)
        }
        .font(.geist(12, .semibold))
        .foregroundStyle(BillAskCard.lineInk)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func dot(filled: Bool) -> some View {
        if filled {
            Circle()
                .fill(RadialGradient(colors: BillAskCard.dotColors, center: UnitPoint(x: 0.36, y: 0.28), startRadius: 0, endRadius: 18))
                .frame(width: 26, height: 26)
        } else {
            Circle()
                .strokeBorder(BillAskCard.dots, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                .frame(width: 26, height: 26)
        }
    }

    private var buttons: some View {
        GeometryReader { g in
            let w: CGFloat = max(0, g.size.width - 8)
            HStack(spacing: 8) {
                Button { if added { seePage() } else { yes() } } label: {
                    Text(added ? "See \(pageName)" : "Yes, every month")
                        .font(.geist(15, .semibold))
                        .foregroundStyle(BillAskCard.yesInk)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 10)
                        .frame(width: w * 1.6 / 2.6, height: 46)
                        .background(Capsule().fill(BillAskCard.yesFill))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityLabel(added ? "See \(pageName)" : "Yes, every month")
                .accessibilityHint(added ? "Opens \(pageName)" : "Adds \(m.name) to \(pageName), \(money.f(m.amount)) a month")
                Button { if added { undo() } else { no() } } label: {
                    Text(added ? "Undo" : "No")
                        .font(.geist(15, .semibold))
                        .foregroundStyle(BillAskCard.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: w / 2.6, height: 46)
                        .background(Capsule().fill(BillAskCard.noFill))
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle(scale: 0.96))
                .accessibilityLabel(added ? "Undo" : "No")
                .accessibilityHint(added ? "Removes it from \(pageName)" : "Never asks about \(m.name) again")
            }
        }
        .frame(height: 46)
    }

    // MARK: Actions

    private func yes() {
        let id: String = "ask" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        store.save(BillAsk.bill(for: m, id: id, icon: Catalog.emoji(m.cat)))
        router.billAsk?.addedBillId = id
        AccessibilityNotification.Announcement("Added \(m.name) to \(pageName), next on \(BillAskCard.spokenDay(m.nextDate))").post()
    }

    private func undo() {
        guard let id = prompt.addedBillId else { return }
        store.deleteBill(id)
        router.billAsk?.addedBillId = nil
        AccessibilityNotification.Announcement("Removed \(m.name) from \(pageName)").post()
    }

    private func no() {
        store.updateHousehold(["billAskNo": BillAsk.declining(m, in: store.household?.billAskNo)])
        router.billAsk = nil
        AccessibilityNotification.Announcement("Won’t ask about \(m.name) again").post()
    }

    private func seePage() {
        router.billAsk = nil
        if isSub { router.openSubs() } else { router.openBills() }
    }
}

/// A straight line across the middle, for the dotted timeline.
private struct AskDots: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}
