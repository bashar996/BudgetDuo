import SwiftUI

/// Accounts › Match your bank (board MacMatch): two typed balances, one coin for the gap, likely missing entries. Model: MatchBank.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.match)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacMatchPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .match)
        }
    }
}
