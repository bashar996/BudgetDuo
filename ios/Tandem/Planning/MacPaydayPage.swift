import SwiftUI

/// Budget › Payday (board MacPayday): the salary coin, the jars it splits into, what to do at the bank. Model: Payday.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.payday)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacPaydayPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .payday)
        }
    }
}
