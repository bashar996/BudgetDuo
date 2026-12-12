import SwiftUI

// Goals: what you're saving toward as picture cards (gradient covers) with progress and
// Add 500 / Add money, and trips and events as picture cards with their budget and Log spend.
// Boards: Duo5HomePlan (goals and trips), TandemDesktop. Electron: tabs/plan.tsx (trips).

@MainActor
struct MacGoalsPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacPageFrame(title: "Goals", cap: "Saving toward, trips and events", trailing: {
            HStack(spacing: 8) {
                GlowButton("Trip or event", icon: "airplane", kind: .glass, compact: true) {
                    router.open(.item(.event, who: nil, id: nil))
                }
                GlowButton("New goal", icon: "plus", kind: .primary, compact: true) { router.open(.pot(nil)) }
            }
        }, content: {
            if let L = store.ledger() {
                page(L)
            }
        })
    }

    @ViewBuilder
    private func page(_ L: Ledger) -> some View {
        summary(L).rise(0)
        CardHeader(title: "Goals")
        if L.goals.isEmpty {
            EmptyState(icon: "flag", title: "No goals yet",
                       text: "A holiday, a car, a rainy-day fund: add what you’re saving toward and watch it fill.",
                       action: (label: "New goal", run: { router.open(.pot(nil)) }))
                .glassCard()
                .rise(1)
        } else {
            M2Masonry(minColumn: 260, maxColumns: 3) {
                ForEach(Array(L.goals.enumerated()), id: \.element.id) { k, g in
                    goalCard(g, L).rise(min(k + 1, 5))
                }
            }
        }
        CardHeader(title: "Trips & events", action: (label: "New", run: { router.open(.item(.event, who: nil, id: nil)) }))
            .padding(.top, 6)
        if L.trips.isEmpty {
            EmptyState(icon: "airplane", title: "No trips or events planned",
                       text: "Give a trip, a wedding or a birthday its own budget, then log spending on it as you go.",
                       action: (label: "Plan a trip or event", run: { router.open(.item(.event, who: nil, id: nil)) }))
                .glassCard()
                .rise(2)
        } else {
            M2Masonry(minColumn: 260, maxColumns: 3) {
                ForEach(Array(L.trips.enumerated()), id: \.element.id) { k, t in
                    tripCard(t, L).rise(min(k + 2, 5))
                }
            }
        }
    }

    private func summary(_ L: Ledger) -> some View {
        let target: Double = L.goals.reduce(0) { $0 + $1.target }
        let saved: Double = L.inPots
        let monthly: Double = L.goals.reduce(0) { $0 + $1.monthly }
        let reached: Int = L.goals.filter { L.saved($0) >= $0.target && $0.target > 0 }.count
        let tripBudget: Double = L.trips.reduce(0) { $0 + $1.budget }
        let tripSpent: Double = L.trips.reduce(0) { $0 + $1.spent }
        return VStack(alignment: .leading, spacing: 14) {
            Cap("Saved toward your goals")
            BigAmount(currency: L.money.currency, value: L.money.num(saved), size: 40)
            GlowBar(ratio: target > 0 ? saved / target : 0, height: 8)
            HStack(spacing: 10) {
                M2Stat(label: "Of", value: L.money.f(target))
                M2Stat(label: "Each month", value: L.money.f(monthly))
                M2Stat(label: "Reached", value: "\(reached) of \(L.goals.count)", color: reached > 0 ? Tok.cap : Tok.text)
                M2Stat(label: "Trips spent", value: "\(L.money.f(tripSpent)) of \(L.money.f(tripBudget))")
            }
        }
        .glassCard()
    }

    /// The gradient cover of a picture card.
    private func cover(_ key: String, symbol: String, badge: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return ZStack(alignment: .bottomLeading) {
            shape.fill(LinearGradient(colors: [Tok.pastel(key), Tok.pastel(key + "·"), Tok.accentB.opacity(0.7)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: symbol).font(.system(size: 54, weight: .semibold))
                .foregroundStyle(Tok.onLit.opacity(0.35))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(16)
                .accessibilityHidden(true)
            Text(badge).font(.geist(13, .semibold)).foregroundStyle(Tok.text)
                .padding(.horizontal, 12).frame(height: 30)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(12)
        }
        .frame(height: 120)
        .clipShape(shape)
    }

    // MARK: Goals

    private func goalCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let r: Double = g.target > 0 ? saved / g.target : 0
        let rem: Double = max(0, g.target - saved)
        let n: Int = g.monthly > 0 ? Int((rem / g.monthly).rounded(.up)) : 0
        let eta: String = rem <= 0 ? "Reached" : n > 0 ? "There by " + DateKit.monthLabel(DateKit.addMonths(L.calendarYm, n), short: true)
            : "No monthly amount yet"
        let due: String = g.due.map { " · needed by " + DateKit.monthLabel($0, short: true) } ?? ""
        return VStack(alignment: .leading, spacing: 12) {
            Button { router.open(.pot(g)) } label: {
                cover(g.id + g.name, symbol: "flag.fill", badge: "\(Int((r * 100).rounded()))%")
            }
            .buttonStyle(.press)
            .accessibilityLabel("\(g.name), \(Int((r * 100).rounded())) percent")
            .accessibilityHint("Edits the goal")
            VStack(alignment: .leading, spacing: 4) {
                Text(g.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                Text("\(L.money.f(saved)) of \(L.money.f(g.target))").font(.geist(13)).foregroundStyle(Tok.sub2)
            }
            GlowBar(ratio: r)
            Text(eta + due).font(.geist(12)).foregroundStyle(rem <= 0 ? Tok.cap : Tok.sub)
            HStack(spacing: 8) {
                GlowButton("Add \(L.money.num(500))", kind: .outline, compact: true) {
                    router.add(TxPreset(type: .transfer, name: "Deposit · \(g.name)", amt: 500, to: g.acct, pot: g.id, potDir: .into))
                }
                GlowButton("Add money", kind: .glass, compact: true) {
                    router.add(TxPreset(type: .transfer, name: "Deposit · \(g.name)", to: g.acct, pot: g.id, potDir: .into))
                }
            }
        }
        .glassCard(padding: 14)
        .contextMenu {
            Button("Edit goal") { router.open(.pot(g)) }
        }
    }

    // MARK: Trips

    private func tripCard(_ t: Trip, _ L: Ledger) -> some View {
        let left: Double = t.budget - t.spent
        let over = left < 0
        let leftText: String = over ? "\(L.money.f(-left)) over" : "\(L.money.f(left)) to go"
        return VStack(alignment: .leading, spacing: 12) {
            Button { router.open(.item(.event, who: nil, id: t.id)) } label: {
                cover(t.id + t.name, symbol: "airplane", badge: t.when.isEmpty ? "Trip" : t.when)
            }
            .buttonStyle(.press)
            .accessibilityLabel("\(t.name), \(t.when)")
            .accessibilityHint("Edits the trip or event")
            VStack(alignment: .leading, spacing: 4) {
                Text(t.name).font(.geist(17, .semibold)).foregroundStyle(Tok.text).lineLimit(2)
                Text("\(L.money.f(t.spent)) of \(L.money.f(t.budget))").font(.geist(13)).foregroundStyle(Tok.sub2)
            }
            GlowBar(ratio: t.budget > 0 ? t.spent / t.budget : (t.spent > 0 ? 1 : 0), hot: over)
            HStack(spacing: 8) {
                Text(leftText).font(.geist(12, .medium)).foregroundStyle(over ? Tok.hot : Tok.sub)
                Spacer(minLength: 8)
                GlowButton("Log spend", kind: .primary, compact: true) { router.open(.contrib(t)) }
                    .accessibilityLabel("Log spending on \(t.name)")
            }
        }
        .glassCard(padding: 14)
        .contextMenu {
            Button("Log spend") { router.open(.contrib(t)) }
            Button("Edit") { router.open(.item(.event, who: nil, id: t.id)) }
        }
    }
}
