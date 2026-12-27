import SwiftUI

/// Plan ahead › Want to buy (board MacWant): Waiting, Saving up, Bought. Model: WantList.swift, WaitList.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.want)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacWantPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .want)
        }
    }
}
