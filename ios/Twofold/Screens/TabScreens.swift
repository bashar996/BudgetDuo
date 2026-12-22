import SwiftUI

// The Budget, Savings and More tabs' first pages (Duo5HomeBudget, Duo5HomeSavings,
// Duo5HomeMore). On the open Duo they sit in the right half beside the still scene
// (`halfPane`) and scroll on their own; folded they fill the phone with the same column.

// MARK: - Shared pieces (private to these three tabs)

/// The column a tab's first page scrolls in: 14pt between blocks, 18pt from the top.
/// Open Duo (right half): 16pt on the left, 8pt beside the rail strip, as on the boards.
@MainActor
private struct TabPane<Content: View>: View {
    /// Side margin when folded.
    var side: CGFloat = 16
    @ViewBuilder var content: Content
    @Environment(\.halfPane) private var halfPane
    @Environment(\.barInset) private var barInset
    /// Folded with the slim rail (Fold5Split's More list): 16 left, 6 before the rail.
    @Environment(\.railShown) private var railShown

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(.leading, !halfPane && railShown ? 16 : side)
                .padding(.trailing, halfPane ? 8 : (railShown ? 6 : side))
                .padding(.top, 18)
                .padding(.bottom, (halfPane || railShown ? 24 : 20) + barInset)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .pageBackground()
        .foregroundStyle(Tok.text)
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// A folded page's big title (28pt, as the folded boards' tab titles).
private struct TabBigTitle: View {
    var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).font(.geist(28, .semibold)).tracking(em: -0.02, size: 28).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            SyncIssueLine()
        }
        .padding(.horizontal, 4).padding(.top, 4)
    }
}

/// The boards' glass pills in their exact sizes (".gg", ".go", ".gb" with inline sizes):
/// height, font size and side padding vary per use, the fill is the shared GlowFill.
private struct TabPillStyle: ButtonStyle {
    var kind: GlowKind = .glass
    var height: CGFloat = 44
    var size: CGFloat = 14
    var pad: CGFloat = 16
    var full = false

    func makeBody(configuration: Configuration) -> some View {
        TabPillBody(configuration: configuration, kind: kind, height: height, size: size, pad: pad, full: full)
    }

    private struct TabPillBody: View {
        let configuration: ButtonStyleConfiguration
        let kind: GlowKind
        let height: CGFloat
        let size: CGFloat
        let pad: CGFloat
        let full: Bool
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(size, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(textColor)
                .padding(.horizontal, pad)
                .frame(minHeight: height)
                .frame(maxWidth: full ? .infinity : nil)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.95 : 1)
                .animation(Motion.quick, value: configuration.isPressed)
        }

        private var textColor: Color {
            switch kind {
            case .primary: return Tok.primaryText
            case .glass: return Color.dyn(0xF4FFF9, 0x16201B)
            case .outline: return Color.dyn(0xE6FFF3, 0x14523F)
            case .danger: return Tok.hot
            }
        }
    }
}

/// The boards' small chip (".chip" at 34pt, 13pt type, 12pt sides). Lit when picked.
private struct TabChip: View {
    var label: String
    var on: Bool
    var action: () -> Void

    private static let offText = Color.dyn(0xD6DEDA, 0x2C3A33)
    private static let offTop = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.09, paper: 1)
    private static let offBottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.7)
    private static let offBorder = Color.dyn(0xFFFFFF, 0x16201B, night: 0.13, paper: 0.14)

    var body: some View {
        Button(action: action) {
            Text(label).font(.geist(13, .medium)).lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .foregroundStyle(on ? Tok.onLit : TabChip.offText)
                .background { fill }
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var fill: some View {
        if on {
            Capsule().fill(Tok.litGradient)
                .overlay {
                    // Paper: the ink chip is lit from below with mint (Night: a soft outer glow).
                    Capsule().fill(LinearGradient(colors: [.clear, Color.dyn(0xA0F5D2, 0xA0F5D2, night: 0, paper: 0.45)],
                                                  startPoint: .center, endPoint: .bottom))
                }
                .shadow(color: Tok.glow.opacity(0.3), radius: 10)
        } else {
            Capsule().fill(LinearGradient(colors: [TabChip.offTop, TabChip.offBottom], startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(TabChip.offBorder, lineWidth: 1))
        }
    }
}


// MARK: - Savings

/// Savings (Duo5HomeSavings): what's saved in the pots with what moved in this month, a card
/// per pot (tap: Savings pots, where you deposit and withdraw), round-ups ready to move, and
/// Net worth. New pot sits under the cards.
@MainActor
struct SavingsView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane
    /// The pot Savings pots opens on (shared with PotsView).
    @AppStorage(PotKit.selectionKey) private var selId = ""

    private static let amountColor = Color.dyn(0xBAC3BE, 0x46504A)
    private static let track = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.08, paper: 0.57)
    private static let barStart = Color.dyn(0x9FE8CF, 0x2B8C6B)

    var body: some View {
        if let L = store.ledger() {
            TabPane {
                if !halfPane { TabBigTitle(text: "Savings") }
                summary(L).rise(0)
                PotsRoundUpCard(L: L)
                if L.goals.isEmpty {
                    EmptyState(icon: "🛟", title: "No pots yet",
                               text: "Make a pot for each thing you save for, like an emergency fund or a trip.",
                               action: (label: "Make a pot", run: { router.form = .pot(nil) }))
                        .glassCard(padding: 18, radius: 34)
                        .rise(1)
                } else {
                    ForEach(Array(L.goals.enumerated()), id: \.element.id) { i, g in
                        potCard(g, L).rise(i + 1)
                    }
                }
                worthCard(L).rise(L.goals.count + 1)
                if !L.goals.isEmpty {
                    Button("New pot") { router.form = .pot(nil) }
                        .buttonStyle(TabPillStyle(height: 44, size: 14, pad: 16))
                }
            }
        }
    }

    /// "Saved in your pots", the total (36pt), what moved in this month and round-ups.
    private func summary(_ L: Ledger) -> some View {
        let moved = L.movedIntoPotsThisMonth
        let roundOn = L.household.roundUps ?? false
        let movedText: String = moved >= 0 ? "\(L.money.f(moved)) moved in this month" : "\(L.money.f(-moved)) taken out this month"
        return VStack(alignment: .leading, spacing: 0) {
            Cap("Saved in your pots")
            Text(L.money.f(L.inPots)).font(.geist(36, .semibold)).tracking(em: -0.02, size: 36).foregroundStyle(Tok.text)
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .padding(.top, 6)
            Text(movedText + " · round-ups \(roundOn ? "on" : "off")").font(.geist(14)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
        .glassCard(padding: 20, radius: 34)
    }

    /// One pot: emoji and name (16pt), saved of target (13pt), the 8pt bar.
    private func potCard(_ g: Goal, _ L: Ledger) -> some View {
        let saved = L.saved(g)
        let r: Double = g.target > 0 ? min(1, saved / g.target) : 0
        return Button {
            selId = g.id
            router.open(.pots)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    Text("\(SavingsView.emoji(g.name)) \(g.name)").font(.geist(16)).foregroundStyle(Tok.text).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(L.money.f(saved)) of \(L.money.num(g.target))").font(.geist(13)).foregroundStyle(SavingsView.amountColor)
                        .lineLimit(1).fixedSize()
                        .padding(.top, 1)
                }
                ZStack(alignment: .leading) {
                    Capsule().fill(SavingsView.track)
                    GrowFill(ratio: r, style: LinearGradient(colors: [SavingsView.barStart, Color(hex: 0xD8F59A)], startPoint: .leading, endPoint: .trailing))
                }
                .frame(height: 8)
                .padding(.top, 12)
            }
            .padding(.vertical, 16).padding(.horizontal, 18)
            .glassCard(padding: 0, radius: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(g.name), \(L.money.f(saved)) of \(L.money.f(g.target)), \(PotKit.status(g, L))")
        .accessibilityHint("Opens Savings pots to deposit or withdraw")
        .accessibilityAddTraits(.isButton)
    }

    /// Net worth · AED 312,400 (16pt semibold), "Assets, investments, gains", and ›.
    private func worthCard(_ L: Ledger) -> some View {
        Button { router.open(.worth) } label: {
            HStack(spacing: 14) {
                Text("📈").font(.system(size: 20)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Net worth · \(L.money.f(L.netWorth))").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text("Assets, investments, gains").font(.geist(13)).foregroundStyle(Tok.sub).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("›").font(.geist(16)).foregroundStyle(Tok.sub).accessibilityHidden(true)
            }
            .padding(.vertical, 16).padding(.horizontal, 18)
            .glassCard(padding: 0, radius: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
    }

    /// The boards give each pot an emoji; pots only have a name, so pick one from it.
    private static func emoji(_ name: String) -> String {
        let n = name.lowercased()
        let table: [([String], String)] = [
            (["emergency", "rainy", "buffer", "safety"], "🛟"),
            (["house", "home", "deposit", "flat", "apartment"], "🏡"),
            (["school", "fees", "tuition", "education", "uni"], "🎒"),
            (["trip", "travel", "holiday", "summer", "vacation", "getaway"], "🏖️"),
            (["car", "vehicle"], "🚗"),
            (["wedding", "ring"], "💍"),
            (["baby", "kid"], "🍼"),
            (["eid", "gift", "christmas", "birthday"], "🎁"),
            (["laptop", "phone", "tech", "computer"], "💻"),
            (["health", "medical", "dental"], "🩺"),
        ]
        for (words, e) in table where words.contains(where: { n.contains($0) }) { return e }
        return "🫙"
    }
}

// MARK: - More

/// More: Bills, Subscriptions, Debts, Activity, Accounts, Reports, Us two, Export for planning and Settings. Open Duo (Duo5HomeMore):
/// "Everything else" and a glass card per page. Folded and upright (the More list of
/// Fold5Split / Up5Split): "Twofold" over "More", one card of rows with icon tiles.
@MainActor
struct MoreView: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.halfPane) private var halfPane

    var body: some View {
        if let L = store.ledger() {
            if halfPane {
                TabPane {
                    // The still scene beside it shows any sync issue (OverviewScene's header).
                    Text("Everything else").font(.geist(18, .semibold)).foregroundStyle(Tok.text)
                        .padding(.horizontal, 4).padding(.top, 4)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(rows(L).enumerated()), id: \.offset) { i, r in
                        MoreCardRow(icon: r.icon, title: r.title, sub: r.sub, action: r.run).rise(i)
                    }
                }
            } else {
                // Fold5Split / Up5Split (the More list): "Twofold" over "More" (28pt), then one
                // card (4 × 16) of page rows.
                TabPane(side: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Cap("Twofold")
                        Text("More").font(.geist(28, .semibold)).tracking(em: -0.02, size: 28).foregroundStyle(Tok.text)
                            .accessibilityAddTraits(.isHeader)
                        SyncIssueLine()
                    }
                    .padding(.horizontal, 4).padding(.top, 4)
                    VStack(spacing: 0) {
                        ForEach(Array(rows(L).enumerated()), id: \.offset) { i, r in
                            MoreTileRow(icon: r.icon, title: r.title, sub: r.sub, first: i == 0, action: r.run)
                        }
                    }
                    .padding(.vertical, 4).padding(.horizontal, 16)
                    .glassCard(padding: 0, radius: 34)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("More pages")
                    .rise(0)
                }
            }
        }
    }

    private typealias MoreRow = (icon: String, title: String, sub: String, run: () -> Void)

    /// The nine pages. Open (Duo5HomeMore): the fuller notes; folded and upright (Fold5Split,
    /// Up5Split): the shorter ones.
    private func rows(_ L: Ledger) -> [MoreRow] {
        let accts = "Balances, cards, balance history"
        let us: String = halfPane ? "Pay, pocket money, settle up, money date" : "Split rule, settle up, money date"
        let settings: String = halfPane ? "Names, currency, budget style, Night or Paper" : "Names, currency, Night or Paper"
        return [
            // Bills and Subscriptions first, then Debts (Fold5Split's More list).
            (icon: "📅", title: "Bills", sub: "Calendar of what goes out", run: { router.open(.bills) }),
            (icon: "🔁", title: "Subscriptions", sub: "Weekly, monthly, yearly", run: { router.open(.subs) }),
            (icon: "💳", title: "Debts", sub: "Cards, loans, payoff plan", run: { router.open(.debt) }),
            (icon: "🧾", title: "Activity", sub: "Search, filters, import a statement", run: { router.open(.activity(account: nil)) }),
            (icon: "🏦", title: "Accounts", sub: accts, run: { router.open(.accounts) }),
            (icon: "📊", title: "Reports", sub: "Where the money went", run: { router.open(.reports) }),
            (icon: "🤝", title: "Us two", sub: us, run: { router.open(.us) }),
            // Round 24: last before Settings (Duo5HomeMore, Fold5Split, Up5Split).
            (icon: "📤", title: "Export for planning", sub: "Debts, budget, bills, subscriptions in one file", run: { router.open(.export) }),
            (icon: "⚙️", title: "Settings", sub: settings, run: { router.open(.settings) }),
        ]
    }
}

/// Open Duo: a page link as its own glass card (26pt corners): emoji, title, note, chevron.
private struct MoreCardRow: View {
    var icon: String
    var title: String
    var sub: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(icon).font(.system(size: 20)).frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(15)).foregroundStyle(Tok.text).lineLimit(2)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LineGlyph(name: "chevron.right", size: 14, weight: 2.4)
                    .foregroundStyle(Color(hex: 0x9AA39F))
                    .frame(width: 14, height: 14)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 14).padding(.horizontal, 18)
            .glassCard(padding: 0, radius: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .combine)
    }
}

/// Folded and upright (Fold5Split / Up5Split ".mrow"): 14 × 4 padding, the 36pt icon tile,
/// the title (16pt; Paper #2C3A33) with its note (12pt, 3 below) and ›; a hairline above every
/// row but the first (Night rgba(255,255,255,.08), Paper rgba(22,32,27,.1)).
private struct MoreTileRow: View {
    var icon: String
    var title: String
    var sub: String
    var first = false
    var action: () -> Void

    private static let titleColor = Color.dyn(0xF2F5F3, 0x2C3A33)
    private static let rule = Color.dyn(0xFFFFFF, 0x16201B, night: 0.08, paper: 0.1)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(icon: icon)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.geist(16)).foregroundStyle(MoreTileRow.titleColor).lineLimit(1)
                    Text(sub).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("›").font(.geist(16)).foregroundStyle(Tok.sub).accessibilityHidden(true)
            }
            .padding(.vertical, 14).padding(.horizontal, 4)
            .overlay(alignment: .top) {
                if !first { Rectangle().fill(MoreTileRow.rule).frame(height: 1) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityElement(children: .combine)
    }
}
