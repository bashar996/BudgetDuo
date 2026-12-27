import SwiftUI

/// Budget › Rent jar (board MacRent): his own rent only, the jar, the next cheque, Save and Pay. Model: RentJar.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.rentJar)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacRentJarPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            VStack(spacing: MacScreenMetrics.gap) {
                MacScreenPlaceholder(sub: .rentJar)
                MacSubCard(.parentsRent, note: "Jan 1 to 3 · its own page")
            }
        }
    }
}
