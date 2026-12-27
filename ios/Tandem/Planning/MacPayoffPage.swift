import SwiftUI

/// Debts › Payoff timeline (board MacPayoff): faster and normal end, a bar per debt, extra a month. Model: PayoffTimeline.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.payoff)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacPayoffPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            VStack(spacing: MacScreenMetrics.gap) {
                MacScreenPlaceholder(sub: .payoff)
                MacSubCard(.buyout, note: "Tick debts, one new loan · a test only")
            }
        }
    }
}
