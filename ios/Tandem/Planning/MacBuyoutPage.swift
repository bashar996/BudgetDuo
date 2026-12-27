import SwiftUI

/// Debts › Payoff timeline › Buyout test (board MacBuyout): tick debts, one new loan, before and after. A test only, saves nothing.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.buyout)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacBuyoutPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .buyout)
        }
    }
}
