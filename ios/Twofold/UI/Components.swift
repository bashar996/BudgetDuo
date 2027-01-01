import SwiftUI
import UIKit

// iPhone-only building blocks that know about the router and the store. The look itself
// (glass, buttons, rows) is in Glass.swift and is shared with the Mac.

/// Space the bottom bar (folded) or nothing (open, rail on the side) takes at the bottom
/// of a page, set by MainView so the last card scrolls clear of the bar.
private struct BarInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

/// Folded Duo: the slim rail is on the right, with Back at its top on inner
/// pages, so a page shows no Back of its own and pads 16 left, 8 before the rail (Fold5*).
private struct RailShownKey: EnvironmentKey {
    static let defaultValue = false
}

/// True for a tab's first page on the open Duo: it sits in the right half, beside the still
/// scene, so it lays out as one column (like a phone) and scrolls on its own.
private struct HalfPaneKey: EnvironmentKey {
    static let defaultValue = false
}

/// Offline for 2 seconds or more (a moment's blip doesn't count), set by MainView.
private struct SyncOfflineKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var syncOffline: Bool {
        get { self[SyncOfflineKey.self] }
        set { self[SyncOfflineKey.self] = newValue }
    }

    var halfPane: Bool {
        get { self[HalfPaneKey.self] }
        set { self[HalfPaneKey.self] = newValue }
    }

    var barInset: CGFloat {
        get { self[BarInsetKey.self] }
        set { self[BarInsetKey.self] = newValue }
    }

    /// The folded rail is showing (set by MainView): Back lives on the rail, not on the page.
    var railShown: Bool {
        get { self[RailShownKey.self] }
        set { self[RailShownKey.self] = newValue }
    }
}

/// Every page and tab: the glow background, a header (caption, 24pt title, optional trailing
/// control), the chips for sibling pages, then the content in a scroll view. As on the boards
/// (Duo5MoreSettings / Duo5MoreActivity): open Duo, the pane is padded 16 top, 12 right,
/// 24 bottom, 20 left; the header row has 4pt sides and 12pt below; the chips (".navchip",
/// 38pt glass, 8pt apart) 4pt sides and 16pt below. Folded (Up5 / Fold5 boards): 18pt all
/// round and 20 below, Back is the 50pt nav-glass circle beside the title (12pt gap),
/// and the chips have 2pt sides and 14pt below. Folded with the rail (Fold5MoreReports): 18 top,
/// 16 left, 8 before the rail, 24 below, and no Back (it's at the top of the rail). Cards
/// follow 14pt apart (`spacing`).
@MainActor
struct Page<Trailing: View, Content: View>: View {
    var title: String
    var cap: String? = nil
    /// The page this is (nil for a tab's first page): shows its group's chips, and Back when folded.
    var route: Route? = nil
    var spacing: CGFloat = 14
    /// The focused full-width pages (Duo5WideReports, Duo5WideSettle): on the open Duo the title
    /// is one 18pt line with no caption and no sibling chips.
    var focused = false
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    @Environment(Router.self) private var router
    @Environment(\.barInset) private var barInset
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown

    private var wide: Bool { router.isWide && !halfPane }
    private var focusedWide: Bool { focused && wide }
    /// Back beside the title: upright only (open and folded have it on the rail).
    private var showsBack: Bool { route != nil && !router.isWide && !railShown && router.canGoBack }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, wide && !focusedWide ? 4 : 0)
                    .padding(.bottom, focusedWide ? 14 : 12)
                // Pick 36: the row of sibling pages only on the open Duo (folded and upright go
                // through the tab's own list).
                if let g = route?.group, wide, !focusedWide {
                    chips(g)
                        .padding(.bottom, 16)
                }
                VStack(alignment: .leading, spacing: spacing) { content }
            }
            .padding(.top, focusedWide ? 18 : (wide ? 16 : 18))
            .padding(.leading, focusedWide ? 16 : (wide ? 20 : (railShown ? 16 : 18)))
            .padding(.trailing, focusedWide ? 8 : (wide ? 12 : (railShown ? 8 : 18)))
            .padding(.bottom, (wide || railShown ? 24 : 20) + barInset)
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
            if showsBack {
                Button { withAnimation(Motion.spring) { router.back() } } label: {
                    LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                        .foregroundStyle(Tok.text)
                        .frame(width: 50, height: 50)
                        .navGlass(radius: 25)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityHint("Back to \(router.backTitle)")
            }
            if focusedWide {
                Text(title).font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    PageTitle(cap: cap, title: title)
                    SyncIssueLine()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            trailing
        }
    }

    private func chips(_ g: RouteGroup) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(g.routes, id: \.self) { r in
                    NavChip(label: r.chip, current: sameKind(r)) {
                        if !sameKind(r) { withAnimation(Motion.spring) { router.swap(r) } }
                    }
                }
            }
            .padding(.horizontal, wide ? 4 : 2)
        }
        .padding(.top, wide ? 0 : 2)
        .scrollIndicators(.hidden)
        // The chips' Paper drop shadow reaches below the row: don't cut it off.
        .scrollClipDisabled()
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
    init(title: String, cap: String? = nil, route: Route? = nil, spacing: CGFloat = 14, focused: Bool = false,
         @ViewBuilder content: () -> Content) {
        self.init(title: title, cap: cap, route: route, spacing: spacing, focused: focused, trailing: { EmptyView() }, content: content)
    }
}

/// Two columns on the open Duo (or iPad), one above the other folded. The halves are equal,
/// so on the Duo the split falls on the hinge. As on the boards (".cols"): the columns are
/// 16pt apart and the cards in each 14pt apart.
@MainActor
struct TwoUp<Left: View, Right: View>: View {
    var spacing: CGFloat = 14
    /// The gap between the two columns.
    var columnGap: CGFloat = 16
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane

    var body: some View {
        if router.isWide && !halfPane {
            HStack(alignment: .top, spacing: columnGap) {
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

/// Lets the swipe-back gesture work although the navigation bar is hidden. The module names tell
/// Xcode that conforming UIKit's own type is meant.
extension UIKit.UINavigationController: UIKit.UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { viewControllers.count > 1 }
}

/// The boards' full-width pages (`.cols { column-count: 2; column-gap: 16px }`): cards flow down
/// the first column and on into the second, in order, with the split chosen so the two columns
/// end as level as they can. One column when there's no room (folded) or on a half pane.
/// Use it as the content of a wide page: `ColumnFlow { card1; card2; … }`.
@MainActor
struct ColumnFlow<Content: View>: View {
    var gap: CGFloat = 16
    var spacing: CGFloat = 14
    @ViewBuilder var content: Content
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane

    var body: some View {
        if router.isWide && !halfPane {
            BalancedColumns(gap: gap, spacing: spacing) { content }
        } else {
            VStack(alignment: .leading, spacing: spacing) { content }
        }
    }
}

/// Two columns, order kept (first column top to bottom, then the second), split where the
/// taller column is as short as possible — CSS multi-column balancing for whole cards.
struct BalancedColumns: Layout {
    var gap: CGFloat = 16
    var spacing: CGFloat = 14

    private func split(_ heights: [CGFloat]) -> Int {
        guard heights.count > 1 else { return heights.count }
        var best = heights.count, bestH = CGFloat.greatestFiniteMagnitude
        for k in 1...heights.count {
            let a = column(Array(heights[0..<k])), b = column(Array(heights[k...]))
            let h = max(a, b)
            if h < bestH - 0.5 { bestH = h; best = k }
        }
        return best
    }

    private func column(_ hs: [CGFloat]) -> CGFloat {
        hs.isEmpty ? 0 : hs.reduce(0, +) + spacing * CGFloat(hs.count - 1)
    }

    private func colWidth(_ total: CGFloat) -> CGFloat { max(0, (total - gap) / 2) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 700
        let cw = colWidth(w)
        let hs = subviews.map { $0.sizeThatFits(ProposedViewSize(width: cw, height: nil)).height }
        let k = split(hs)
        let h = max(column(Array(hs[0..<k])), column(Array(hs[k...])))
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let cw = colWidth(bounds.width)
        let hs = subviews.map { $0.sizeThatFits(ProposedViewSize(width: cw, height: nil)).height }
        let k = split(hs)
        var y = bounds.minY
        for i in 0..<subviews.count {
            if i == k { y = bounds.minY }
            let x = i < k ? bounds.minX : bounds.minX + cw + gap
            subviews[i].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: cw, height: hs[i]))
            y += hs[i] + spacing
        }
    }
}

/// Folded and upright: one item of a list-and-details page on its own page (Settings, Activity,
/// Us two, Goals, Import a statement; Debts has its own). Upright, Back (the 50pt nav-glass
/// circle, 12 before the title) sits beside the caption, which names where Back goes, over the
/// item's name (26pt semibold); folded, Back is the rail's (one Back per screen). The same
/// padding as the list (18 top; 16 left and 8 before the folded rail, else 18; 24 below with
/// the rail, else 20). The open Duo never shows it (the item is in the right pane there).
@MainActor
struct ItemPage<Content: View>: View {
    /// Where Back goes ("Settings").
    var cap: String
    /// What's open.
    var title: String
    var spacing: CGFloat = 0
    @ViewBuilder var content: Content
    @Environment(Router.self) private var router
    @Environment(\.barInset) private var barInset
    @Environment(\.railShown) private var railShown
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    if !railShown && router.canGoBack {
                        Button { withAnimation(Motion.pick(reduce)) { router.back() } } label: {
                            LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                                .foregroundStyle(Tok.text)
                                .frame(width: 50, height: 50)
                                .navGlass(radius: 25)
                                .contentShape(Circle())
                        }
                        .buttonStyle(PressStyle(scale: 0.94))
                        .accessibilityLabel("Back")
                        .accessibilityHint("Back to \(cap)")
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Cap(cap)
                        Text(title).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                            .foregroundStyle(Tok.text)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 14)
                VStack(alignment: .leading, spacing: spacing) { content }
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// The list-and-details pages (Duo5Split*: Accounts, Debts and every More page).
/// Open Duo (fix 20: Goal25Duo, Renew25Duo, Match25Duo, Auto26Duo, Rem26Duo, Set26Duo,
/// Fix28Find): two free halves, each scrolling on its own. The left one, up to the hinge, holds
/// the header (caption, title, a short note or control at its right end, the sibling chips) and
/// the list; the right one starts 18 from the top with the details, under their own caption and
/// title when the page gives one for the picked item (`pane`), as Way25Panes, Bills and
/// Subscriptions do. Folded and upright (Fold5Split*, Up5Split*): one scroll — header, list,
/// then details, and no chips (pick 36). Each item in the list is its own glass card (the page
/// draws them).
@MainActor
struct SplitPage<Trailing: View, ListPart: View, DetailPart: View>: View {
    var title: String
    var cap: String? = nil
    var route: Route? = nil
    /// The grey note at the right of the title ("4 accounts").
    var note: String? = nil
    var spacing: CGFloat = 14
    /// Open Duo: the right half's own caption and title ("Entry" over "Ikea", 26pt) for the
    /// picked item; nil when the details carry their own heading.
    var pane: (cap: String, title: String)? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var list: ListPart
    @ViewBuilder var detail: DetailPart
    @Environment(Router.self) private var router
    @Environment(\.barInset) private var barInset
    @Environment(\.halfPane) private var halfPane
    @Environment(\.railShown) private var railShown

    private var wide: Bool { router.isWide && !halfPane }
    /// Back beside the title: upright only (open and folded have it on the rail).
    private var showsBack: Bool { route != nil && !router.isWide && !railShown && router.canGoBack }

    var body: some View {
        Group {
            if wide { wideBody } else { narrowBody }
        }
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }

    // Open Duo: two halves split on the hinge, each scrolling on its own. Left: 16 top, 20 in,
    // 14 before the hinge; the header and chips scroll with the list. Right: 18 top, 14 after
    // the hinge, 12 before the rail.
    private var wideBody: some View {
        GeometryReader { g in
            // The left pane ends on the hinge: half the whole screen, minus the leading inset.
            let total: CGFloat = g.size.width + router.railReserve + g.safeAreaInsets.leading
            let left: CGFloat = max(280, min(g.size.width - 280, total / 2 - g.safeAreaInsets.leading))
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header.padding(.horizontal, 4).padding(.bottom, 12)
                        if let grp = route?.group { chips(grp).padding(.bottom, 16) }
                        VStack(alignment: .leading, spacing: spacing) { list }
                    }
                    .padding(.top, 16).padding(.leading, 20).padding(.trailing, 14).padding(.bottom, 24 + barInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .frame(width: left)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let pane { paneTitle(pane.cap, pane.title) }
                        VStack(alignment: .leading, spacing: spacing) { detail }
                    }
                    .padding(.top, 18).padding(.leading, 14).padding(.trailing, 12).padding(.bottom, 24 + barInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Details")
            }
        }
    }

    /// The right half's heading: the 12pt caption over the 26pt title (level with the page title
    /// on the left), 4 in and 12 below, as Bills and Subscriptions draw theirs.
    private func paneTitle(_ cap: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Cap(cap)
            Text(text).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                .foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 4).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Folded and upright (Fold5SplitDebt, Up5SplitDebt): list, then details, in one column.
    // The header has 12 below it; no chips (pick 36). Folded: 16 left, 8 before the rail.
    private var narrowBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.bottom, 12)
                VStack(alignment: .leading, spacing: spacing) {
                    list
                    detail
                }
            }
            .padding(.top, 18)
            .padding(.leading, railShown ? 16 : 18)
            .padding(.trailing, railShown ? 8 : 18)
            .padding(.bottom, (railShown ? 24 : 20) + barInset)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    /// Open Duo: the note (13pt) sits on the title's baseline side, 4 up from the bottom.
    /// Folded and upright: the note is 12pt, level with the top of the title.
    private var header: some View {
        HStack(alignment: wide ? .bottom : .top, spacing: 12) {
            if showsBack {
                Button { withAnimation(Motion.spring) { router.back() } } label: {
                    LineGlyph(name: "chevron.left", size: 22, weight: 2.4)
                        .foregroundStyle(Tok.text)
                        .frame(width: 50, height: 50)
                        .navGlass(radius: 25)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityHint("Back to \(router.backTitle)")
            }
            VStack(alignment: .leading, spacing: 4) {
                PageTitle(cap: cap, title: title)
                SyncIssueLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Upright, the title sits beside the 50pt Back, centred on it.
            .frame(minHeight: showsBack ? 50 : 0)
            if let note {
                if wide {
                    // At the end of the left half now (fix 20), so it may wrap.
                    Text(note).font(.geist(13)).foregroundStyle(Tok.sub)
                        .multilineTextAlignment(.trailing)
                        .padding(.bottom, 4)
                } else {
                    Text(note).font(.geist(12)).foregroundStyle(Tok.sub)
                        .multilineTextAlignment(.trailing)
                        .padding(.top, (cap == nil ? 0 : 14) + (showsBack ? 2.5 : 0))
                }
            }
            trailing
        }
    }

    private func chips(_ g: RouteGroup) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(g.routes, id: \.self) { r in
                    NavChip(label: r.chip, current: sameKind(r)) {
                        if !sameKind(r) { withAnimation(Motion.spring) { router.swap(r) } }
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(g.title) pages")
    }

    private func sameKind(_ r: Route) -> Bool {
        if case .activity = r, case .activity = route { return true }
        return r == route
    }
}

extension SplitPage where Trailing == EmptyView {
    init(title: String, cap: String? = nil, route: Route? = nil, note: String? = nil, spacing: CGFloat = 14,
         pane: (cap: String, title: String)? = nil,
         @ViewBuilder list: () -> ListPart, @ViewBuilder detail: () -> DetailPart) {
        self.init(title: title, cap: cap, route: route, note: note, spacing: spacing, pane: pane,
                  trailing: { EmptyView() }, list: list, detail: detail)
    }
}

extension SplitPage {
    /// With something at the right end of the title (Rem26's "🔔 4 on", Goals' total, Activity's
    /// Filter), at the end of the left half on the open Duo.
    init(title: String, cap: String? = nil, route: Route? = nil, spacing: CGFloat = 14,
         pane: (cap: String, title: String)? = nil,
         @ViewBuilder trailing: () -> Trailing, @ViewBuilder list: () -> ListPart, @ViewBuilder detail: () -> DetailPart) {
        self.init(title: title, cap: cap, route: route, note: nil, spacing: spacing, pane: pane,
                  trailing: trailing, list: list, detail: detail)
    }
}


// MARK: Sync issues

/// Sync state, only when something is wrong: a small line under the page title (never in the
/// status bar area). Offline: "Offline · changes sync when you're back"; a failed sync:
/// "Couldn't sync"; two edits to one limit: "Two changes to one limit · pick one". Tapping it
/// opens what it's about (the offline or failed note, or Budget's pick-one). Nothing shows
/// while sync is fine.
@MainActor
struct SyncIssueLine: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.syncOffline) private var offline
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var note: SyncNote?

    private enum SyncNote: Identifiable {
        case offline, failed
        var id: Int { self == .offline ? 0 : 1 }
    }

    /// Budget's first page (and a jar's or bill's own page over it) shows the pick-one itself.
    private var conflict: Bool {
        let onBudget: Bool = router.tab == .budget && router.path.allSatisfy { r in
            if case .budgetItem = r { return true }
            // Extra to debt on the open Duo is Budget's two panes, with the pick-one card.
            return r == .extraDebt
        }
        return !store.limitConflicts.isEmpty && !onBudget
    }

    var body: some View {
        Group {
            if offline {
                line(icon: "icloud.slash", text: "Offline · changes sync when you’re back", hot: false) { note = .offline }
            } else if store.syncFailed {
                line(icon: "exclamationmark.icloud", text: "Couldn’t sync · tap for details", hot: true) { note = .failed }
            } else if conflict {
                line(icon: "exclamationmark.triangle", text: "Two changes to one limit · pick one", hot: true) { openBudget() }
            }
        }
        .animation(Motion.pick(reduce, Motion.quick), value: offline)
        .animation(Motion.pick(reduce, Motion.quick), value: store.syncFailed)
        .animation(Motion.pick(reduce, Motion.quick), value: conflict)
        .alert(item: $note) { n in
            switch n {
            case .offline:
                return Alert(title: Text("You’re offline"),
                             message: Text("Everything still works. Entries waiting to sync are marked, and they sync when you’re back."),
                             dismissButton: .default(Text("OK")))
            case .failed:
                return Alert(title: Text("Couldn’t sync"),
                             message: Text(store.error ?? "The last change didn’t reach the server. It tries again by itself."),
                             dismissButton: .default(Text("OK")))
            }
        }
    }

    private func line(icon: String, text: String, hot: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(text).font(.geist(12, .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(hot ? Tok.hot : Tok.sub)
            .frame(minHeight: 24, alignment: .leading)
            .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(.press)
        .frame(maxWidth: .infinity, alignment: .leading)
        .transition(.opacity)
        .accessibilityLabel(text)
    }

    private func openBudget() {
        withAnimation(Motion.pick(reduce)) {
            router.paths[.budget] = []
            router.select(.budget)
        }
    }
}
