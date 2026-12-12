import SwiftUI
import UIKit

// iPhone-only building blocks that know about the router and the store. The look itself
// (glass, buttons, rows) is in Glass.swift and is shared with the Mac.

/// Space the bottom bar (folded) or nothing (open, rail on the side) takes at the bottom
/// of a page, set by MainView so the last card scrolls clear of the bar.
private struct BarInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

/// True for a tab's first page on the open Duo: it sits in the right half, beside the still
/// scene, so it lays out as one column (like a phone) and scrolls on its own.
private struct HalfPaneKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var halfPane: Bool {
        get { self[HalfPaneKey.self] }
        set { self[HalfPaneKey.self] = newValue }
    }

    var barInset: CGFloat {
        get { self[BarInsetKey.self] }
        set { self[BarInsetKey.self] = newValue }
    }
}

/// Every page and tab: the glow background, a header (caption, title, optional trailing
/// control), the chips for sibling pages, then the content in a scroll view.
/// Folded: Back sits at the top left of pages. Open Duo: Back is at the top of the rail.
@MainActor
struct Page<Trailing: View, Content: View>: View {
    var title: String
    var cap: String? = nil
    /// The page this is (nil for a tab's first page): shows its group's chips, and Back when folded.
    var route: Route? = nil
    var spacing: CGFloat = 14
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    @Environment(Router.self) private var router
    @Environment(\.barInset) private var barInset
    @Environment(\.halfPane) private var halfPane

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                header
                if let g = route?.group { chips(g) }
                content
            }
            .padding(.horizontal, router.isWide && !halfPane ? 20 : 16)
            .padding(.top, 12)
            .padding(.bottom, 24 + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            if route != nil && !router.isWide && router.canGoBack {
                RoundButton(icon: "chevron.left", label: "Back", size: 44) { withAnimation(Motion.spring) { router.back() } }
                    .accessibilityHint("Back to \(router.backTitle)")
            }
            PageTitle(cap: cap, title: title)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 4)
    }

    private func chips(_ g: RouteGroup) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(g.routes, id: \.self) { r in
                    Chip(r.chip, on: sameKind(r), compact: true) {
                        if !sameKind(r) { withAnimation(Motion.spring) { router.swap(r) } }
                    }
                    .accessibilityAddTraits(sameKind(r) ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4).padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(g.title) pages")
    }

    /// Activity for one account still lights the Activity chip.
    private func sameKind(_ r: Route) -> Bool {
        if case .activity = r, case .activity = route { return true }
        return r == route
    }
}

extension Page where Trailing == EmptyView {
    init(title: String, cap: String? = nil, route: Route? = nil, spacing: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.init(title: title, cap: cap, route: route, spacing: spacing, trailing: { EmptyView() }, content: content)
    }
}

/// Two columns on the open Duo (or iPad), one above the other folded. The halves are equal,
/// so on the Duo the split falls on the hinge.
@MainActor
struct TwoUp<Left: View, Right: View>: View {
    var spacing: CGFloat = 16
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane

    var body: some View {
        if router.isWide && !halfPane {
            HStack(alignment: .top, spacing: spacing * 2) {
                VStack(alignment: .leading, spacing: spacing) { left }.frame(maxWidth: .infinity, alignment: .topLeading)
                VStack(alignment: .leading, spacing: spacing) { right }.frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            VStack(alignment: .leading, spacing: spacing) { left; right }
        }
    }
}

/// One entry as a row: category tile, name, category · who (· waiting to sync), amount.
struct TxRow: View {
    var tx: Tx
    var ledger: Ledger
    var first = false
    var pending = false

    var body: some View {
        ListRow(title: tx.name, sub: sub, first: first) {
            IconTile(icon: tx.type == .transfer ? Catalog.emoji("transfer") : tx.type == .income ? Catalog.emoji("income") : Catalog.emoji(tx.cat),
                     tint: Tok.pastel(tx.cat))
        } trailing: {
            AmountText(text: amount, color: tx.type == .income ? Tok.cap : Tok.text)
        }
    }

    private var sub: String {
        let base = tx.type == .transfer
            ? ledger.accountName(tx.acct) + " → " + ledger.accountName(tx.to)
            : ledger.categoryName(tx.cat) + " · " + ledger.name(tx.who)
        return pending ? base + " · waiting to sync" : base
    }
    private var amount: String {
        (tx.type == .income ? "+" : tx.type == .transfer ? "" : "−") + ledger.money.f(tx.amt)
    }
}

/// An entry row you can act on: tap to edit; touch and hold for Edit and Delete (with Undo).
@MainActor
struct EntryButton: View {
    var tx: Tx
    var ledger: Ledger
    var first = false
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        Button { router.edit(tx) } label: {
            TxRow(tx: tx, ledger: ledger, first: first, pending: store.pendingTx.contains(tx.id))
        }
        .buttonStyle(.press)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button { router.edit(tx) } label: { Label("Edit", systemImage: "pencil") }
            Button(role: .destructive) { router.delete(tx, store) } label: { Label("Delete", systemImage: "trash") }
        }
    }
}

extension View {
    /// A "Done" button above the system keyboard, so number and decimal pads (which have
    /// no return key) can be put away and whatever they covered tapped.
    @MainActor
    func keyboardDoneBar() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    _ = UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }
}

/// Lets the swipe-back gesture work although the navigation bar is hidden.
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { viewControllers.count > 1 }
}
