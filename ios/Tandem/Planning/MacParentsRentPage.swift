import SwiftUI

/// Budget › Parents’ rent (board MacParents): twelve cheques, the days it is due, set-up. Counted with the bills, never a jar (as in PR #43).
/// A placeholder until the screen is built: it opens through `MacRouter.open(.parentsRent)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacParentsRentPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .parentsRent)
        }
    }
}
