import SwiftUI

/// Home › Money date (board MacDate): jars, week, next 7 days, debts on one page. Model: MoneyDate.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.moneyDate)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacMoneyDatePage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .moneyDate)
        }
    }
}
