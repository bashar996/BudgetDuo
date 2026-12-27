import SwiftUI

/// Plan ahead › Studio cheques (board MacStudio): the building, one floor per cheque. Model: StudioCheques.swift.
/// A placeholder until the screen is built: it opens through `MacRouter.open(.studio)` and shows
/// in `MacSubPageHost`; the toolbar gives it Back, the caption and its title.
@MainActor
struct MacStudioPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    var body: some View {
        MacScreen(minHeight: 420) {
            MacScreenPlaceholder(sub: .studio)
        }
    }
}
