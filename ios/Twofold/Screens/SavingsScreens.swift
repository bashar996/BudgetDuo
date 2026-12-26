import SwiftUI

// The pot pieces the Savings tab and Savings › Goals share. The Goals page itself (Goal25*,
// which replaced the old Savings pots list) is in GoalScreens.swift.

/// Pot sums and actions shared by the Savings tab and the Goals page.
enum PotKit {
    /// UserDefaults key of the goal the Goals page shows first (Savings → tap a goal opens it there).
    static let selectionKey = "pots.selected"

    /// "There by Mar 2027", "Reached" or "Paused" (no monthly amount).
    static func status(_ g: Goal, _ L: Ledger) -> String {
        let rem = max(0, g.target - L.saved(g))
        if rem <= 0 { return "Reached" }
        let n = g.monthly > 0 ? Int((rem / g.monthly).rounded(.up)) : 0
        if n > 0 { return "There by \(DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true))" }
        return "Paused"
    }

    /// "Savings account · 3.25% a year": where the pot's money is kept.
    static func keptIn(_ g: Goal, _ L: Ledger) -> String {
        let a = L.accounts.first { $0.id == g.acct }
        let apy: String = a?.apy.map { (x: Double) -> String in " · \(fmt(x))% a year" } ?? ""
        return (a?.name ?? "Savings") + apy
    }

    /// The pots' accounts' APY, weighted by what each pot holds; nil when none has one.
    static func apy(_ L: Ledger) -> Double? {
        var weighted = 0.0, total = 0.0
        for g in L.goals {
            let s = L.saved(g)
            if let a = L.accounts.first(where: { $0.id == g.acct })?.apy, a > 0, s > 0 {
                weighted += s * a
                total += s
            }
        }
        return total > 0 ? weighted / total : nil
    }

    /// About how much the pots earn in a year at their accounts' APY.
    static func yearly(_ L: Ledger) -> Double {
        L.goals.reduce(0.0) { (sum: Double, g: Goal) -> Double in
            let a = L.accounts.first(where: { $0.id == g.acct })?.apy ?? 0
            return sum + L.saved(g) * a / 100
        }
    }

    /// The boards give each pot an emoji; pots only have a name, so pick one from it (the same
    /// table as the Savings tab).
    static func emoji(_ name: String) -> String {
        let n = name.lowercased()
        let table: [([String], String)] = [
            (["emergency", "rainy", "buffer", "safety"], "🛟"),
            (["house", "home", "deposit", "flat", "apartment"], "🏡"),
            (["school", "fees", "tuition", "education", "uni"], "🎒"),
            (["trip", "travel", "holiday", "summer", "vacation", "getaway"], "🏖️"),
            (["car", "vehicle"], "🚗"),
            (["wedding", "ring"], "💍"),
            (["baby", "kid"], "🍼"),
            (["eid", "gift", "christmas", "birthday"], "🎁"),
            (["laptop", "phone", "tech", "computer"], "💻"),
            (["health", "medical", "dental"], "🩺"),
        ]
        for (words, e) in table where words.contains(where: { n.contains($0) }) { return e }
        return "🫙"
    }

    /// Deposits and withdrawals across every pot, newest first.
    static func moves(_ L: Ledger, limit: Int = 7) -> [Tx] {
        Array(L.tx.filter { $0.type == .transfer && $0.pot != nil }.prefix(limit))
    }

    /// Deposit any amount: opens Add entry as a move into the pot's account (with `amount`
    /// typed in already, when given).
    @MainActor
    static func deposit(_ g: Goal, _ L: Ledger, _ store: HouseholdStore, _ router: Router, amount: Double? = nil) {
        router.add(store, L) {
            $0.type = .transfer; $0.to = g.acct; $0.pot = g.id; $0.potDir = .into; $0.name = "Deposit · \(g.name)"
            if let amount { $0.amt = EntryDraft.keypadAmount(amount) }
        }
    }

    /// Withdraw any amount: opens Add entry as a move out of the pot back to the main account.
    @MainActor
    static func withdraw(_ g: Goal, _ L: Ledger, _ store: HouseholdStore, _ router: Router, amount: Double? = nil) {
        router.add(store, L) {
            $0.type = .transfer; $0.acct = g.acct; $0.to = L.mainAccountId ?? ""; $0.pot = g.id; $0.potDir = .out
            $0.name = "Withdrawal · \(g.name)"
            if let amount { $0.amt = EntryDraft.keypadAmount(amount) }
        }
    }
}

/// Total saved, moved in this month, and the growth at the accounts' APY.
struct PotsSummaryCard: View {
    var L: Ledger

    var body: some View {
        let moved = L.movedIntoPotsThisMonth
        let roundOn = L.household.roundUps ?? false
        let movedText: String = "\(moved >= 0 ? "+" : "")\(L.money.f(moved)) moved in this month · round-ups \(roundOn ? "on" : "off")"
        VStack(alignment: .leading, spacing: 0) {
            Cap("Saved in your pots")
            BigAmount(currency: L.money.currency, value: L.money.num(L.inPots), size: 36).padding(.top, 6)
            Text(movedText).font(.geist(14)).foregroundStyle(Tok.sub).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
            if let apy = PotKit.apy(L) {
                HStack(spacing: 8) {
                    Tag("\(fmt((apy * 100).rounded() / 100))% APY", .ok)
                    Text("About \(L.money.f(PotKit.yearly(L))) a year in growth").font(.geist(13)).foregroundStyle(Tok.sub2)
                        .lineLimit(2)
                }
                .padding(.top, 10)
            }
        }
        .glassCard()
    }
}

/// Spare change from this month's purchases, ready to move into the round-up pot.
@MainActor
struct PotsRoundUpCard: View {
    var L: Ledger
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if L.household.roundUps ?? false, L.roundUps > 0, let pot = L.roundUpPot, let from = L.mainAccountId {
            VStack(alignment: .leading, spacing: 12) {
                Cap("Round-ups")
                Text("\(L.money.f(L.roundUps)) of spare change from this month’s purchases is ready to save.")
                    .font(.geist(15)).foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                GlowButton("Move to \(pot.name)", kind: .primary, compact: true) {
                    PotUndo.moveRoundUps(L, to: pot, from: from, store, router)
                }
            }
            .glassCard()
            .rise(1)
        }
    }
}

// MARK: - Pieces

/// The pills: ".gg" 46pt, 14pt semibold, 16pt sides; ".go" Move 36pt, 13pt, 14pt sides.
/// Pressed: .96 (.go .95).
private struct PotPillStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var height: CGFloat = 46
    var size: CGFloat = 14
    var pad: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, kind: kind, height: height, size: size, pad: pad)
    }

    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let height: CGFloat
        let size: CGFloat
        let pad: CGFloat
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(size, .semibold))
                .lineLimit(1)
                .foregroundStyle(GlowKind.text(kind))
                .padding(.horizontal, pad)
                .frame(minHeight: height)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? (kind == .outline ? 0.95 : 0.96) : 1)
                .opacity(enabled ? 1 : 0.42)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}

/// No goals yet (Duo5StatesEmpty): the 26pt emoji, 17pt semibold title (8pt below), the 14pt
/// note (line height 1.45, 6pt below) and a 44pt glass button 12pt below, in an 18pt card.
struct PotsEmptyCard: View {
    var make: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("🏖️").font(.system(size: 26)).accessibilityHidden(true)
            Text("No goals yet").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text("Make a goal for each thing you save for, like an emergency fund or a trip. Each one gets a picture that fills up as you save.")
                .font(.geist(14)).foregroundStyle(Color.dyn(0xBAC3BE, 0x46504A))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Button("Make a goal", action: make)
                .buttonStyle(PotPillStyle(height: 44))
                .padding(.top, 12)
        }
        .glassCard(padding: 18)
    }
}
