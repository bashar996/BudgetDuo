import SwiftUI

/// Reports › Month in a jar (board MacMonth): the jar, best jar, one thing to try, the shelf. Model: MonthJar.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.monthJar)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacMonthJarPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .monthJar)
        }
    }
}
