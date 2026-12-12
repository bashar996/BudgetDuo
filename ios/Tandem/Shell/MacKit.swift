import SwiftUI
import AppKit
import UniformTypeIdentifiers

// Small Mac pieces used by the shell, pages and panels: the entry row, hover, amounts,
// the menu-command hooks, and what a dropped statement and Activity's filters hand over.

// MARK: Amounts

enum MacMoney {
    /// A typed amount ("1,250.50", "AED 80") → number; nil when there's no number in it.
    static func parse(_ s: String) -> Double? {
        let cleaned = s.filter { $0.isNumber || $0 == "." || $0 == "-" }
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }

    /// An amount as it's typed back into a field: "1250" or "1250.5".
    static func field(_ x: Double) -> String {
        let r = (x * 100).rounded() / 100
        if r == r.rounded() { return String(Int(r)) }
        return String(format: "%.2f", r)
    }

    /// "−AED 64", "+AED 1,200" or "AED 300" (a move) for an entry.
    static func signed(_ t: Tx, _ L: Ledger) -> String {
        switch t.type {
        case .income: return "+" + L.money.f(t.amt)
        case .expense: return "−" + L.money.f(t.amt)
        case .transfer: return L.money.f(t.amt)
        }
    }

    /// The tile icon for an entry.
    static func icon(_ t: Tx) -> String {
        switch t.type {
        case .transfer: return Catalog.emoji("transfer")
        case .income: return Catalog.emoji("income")
        case .expense: return Catalog.emoji(t.cat)
        }
    }
}

// MARK: Hover

private struct MacHoverModifier: ViewModifier {
    var radius: CGFloat
    var inset: CGFloat
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Tok.line.opacity(hovering ? 1 : 0))
                    .padding(.horizontal, -inset)
                    .allowsHitTesting(false)
            }
            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}

extension View {
    /// A soft highlight under the pointer (rows, list buttons).
    func macHover(radius: CGFloat = 14, inset: CGFloat = 8) -> some View {
        modifier(MacHoverModifier(radius: radius, inset: inset))
    }
}

// MARK: Entry row

/// One entry, as in every list on the Mac: click to edit, the bin on hover (or right-click →
/// Edit / Delete) deletes it with Undo. Entries still waiting to sync say so.
@MainActor
struct TandemEntryRow: View {
    var tx: Tx
    var ledger: Ledger
    var first = false
    /// The small who badge (Activity); Today leaves it out.
    var showWho = true
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var hover = false

    var body: some View {
        HStack(spacing: 4) {
            Button { router.edit(tx) } label: { row }
                .buttonStyle(.press)
            Button { router.delete(tx, store) } label: {
                Image(systemName: "trash").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Tok.sub)
                    .frame(width: 30, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(hover ? 1 : 0)
            .help("Delete")
            .accessibilityLabel("Delete \(tx.name)")
        }
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tok.line.opacity(hover ? 0.8 : 0))
                .padding(.horizontal, -8)
                .allowsHitTesting(false)
        }
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover = h } }
        .contextMenu {
            Button("Edit") { router.edit(tx) }
            Button("Delete", role: .destructive) { router.delete(tx, store) }
        }
    }

    private var row: some View {
        ListRow(title: tx.name, sub: sub, first: first) {
            IconTile(icon: MacMoney.icon(tx), tint: Tok.pastel(tx.cat))
        } trailing: {
            HStack(spacing: 10) {
                if showWho && tx.type != .transfer { whoBadge }
                AmountText(text: MacMoney.signed(tx, ledger), color: tx.type == .income ? Tok.cap : (tx.type == .transfer ? Tok.sub : Tok.text))
            }
        }
    }

    private var whoBadge: some View {
        let name: String = ledger.name(tx.who)
        let initial: String = String(name.first ?? "?").uppercased()
        return Text(initial).font(.geist(11, .semibold)).foregroundStyle(Tok.text)
            .frame(width: 24, height: 24)
            .overlay(Circle().strokeBorder(Tok.person(tx.who), lineWidth: 1.5))
            .help(name)
            .accessibilityHidden(true)
    }

    private var sub: String {
        var base: String
        if tx.type == .transfer {
            base = ledger.accountName(tx.acct) + " → " + ledger.accountName(tx.to)
        } else {
            base = ledger.categoryName(tx.cat) + " · " + ledger.name(tx.who) + " · " + ledger.accountName(tx.acct)
        }
        if let n = tx.note, !n.isEmpty, tx.source != "import" { base += " · " + n }
        if store.pendingTx.contains(tx.id) { base += " · waiting to sync" }
        return base
    }
}

// MARK: Day stepper

/// "Day of the month" with round − and + (1…31, or a narrower range).
struct MacDayStepper: View {
    var label: String
    @Binding var day: Int
    var range: ClosedRange<Int> = 1...31
    var body: some View {
        HStack(spacing: 12) {
            Text(label).font(.geist(14)).foregroundStyle(Tok.text).frame(maxWidth: .infinity, alignment: .leading)
            RoundButton(icon: "minus", label: "Earlier day", size: 36) { day = max(range.lowerBound, day - 1) }
                .disabled(day <= range.lowerBound)
            Text("\(day)").font(.geist(18, .semibold)).foregroundStyle(Tok.text).frame(minWidth: 34)
                .accessibilityLabel("Day \(day)")
            RoundButton(icon: "plus", label: "Later day", size: 36) { day = min(range.upperBound, day + 1) }
                .disabled(day >= range.upperBound)
        }
        .frame(minHeight: 44)
    }
}

// MARK: Panel footer

/// The bottom of a side panel: the error line, then Delete (optional) and the main action.
struct MacPanelFooter: View {
    var error: String
    var saveTitle: String = "Save"
    var canSave = true
    var deleteTitle: String = "Delete"
    var onDelete: (() -> Void)? = nil
    /// ⌘↩ saves (off for the limit card on the Budget page, so it can't fire under a panel).
    var shortcut = true
    var onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !error.isEmpty {
                Text(error).font(.geist(13, .medium)).foregroundStyle(Tok.hot)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isStaticText)
            }
            HStack(spacing: 10) {
                if let onDelete {
                    GlowButton(deleteTitle, kind: .danger, compact: true, action: onDelete)
                }
                if shortcut {
                    GlowButton(saveTitle, kind: .primary, full: true, action: onSave)
                        .disabled(!canSave)
                        .keyboardShortcut(.return, modifiers: .command)
                } else {
                    GlowButton(saveTitle, kind: .primary, full: true, action: onSave)
                        .disabled(!canSave)
                }
            }
        }
    }
}

// MARK: Who chips

/// Joint / A / B chips.
struct MacWhoChips: View {
    var ledger: Ledger
    @Binding var who: Who
    var body: some View {
        HStack(spacing: 8) {
            ForEach([Who.joint, Who.a, Who.b]) { w in
                Chip(ledger.name(w), on: who == w, compact: true) { who = w }
            }
        }
    }
}

// MARK: Pasteboard

enum MacPasteboard {
    static func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }
}

// MARK: Menu commands → the window

struct MacRouterFocusKey: FocusedValueKey { typealias Value = MacRouter }

extension FocusedValues {
    /// The main window's router, for the menu commands (⌘N, ⌘1…⌘9, ⌘F, ⌘,).
    var macRouter: MacRouter? {
        get { self[MacRouterFocusKey.self] }
        set { self[MacRouterFocusKey.self] = newValue }
    }
}

extension Notification.Name {
    /// ⌘F: Activity puts the cursor in its search field.
    static let tandemFocusSearch = Notification.Name("tandem.focusSearch")
}

// MARK: Dropped statements

/// A statement file waiting for the import panel (dropped on the window, or picked elsewhere).
struct MacStatementFile: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var data: Data
}

@MainActor
@Observable
final class MacImportInbox {
    static let shared = MacImportInbox()
    /// Set by a drop; the import panel takes it.
    var pending: MacStatementFile?

    /// The file types the import accepts (CSV, TSV, text, Excel, PDF).
    static let types: [UTType] = {
        let list: [UTType?] = [.commaSeparatedText, .tabSeparatedText, .plainText, .pdf,
                               UTType(filenameExtension: "xlsx"), UTType(filenameExtension: "xlsm"), UTType(filenameExtension: "xls")]
        return list.compactMap { $0 }
    }()

    static func isStatement(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return ["csv", "tsv", "txt", "xlsx", "xlsm", "xls", "pdf"].contains(ext)
    }

    /// Reads a picked or dropped file (inside its security scope).
    static func read(_ url: URL) -> Result<MacStatementFile, StmtFileError> {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            if data.count > StmtFile.maxBytes { return .failure(.message("That file is too big for a statement (over 40 MB).")) }
            return .success(MacStatementFile(name: url.lastPathComponent, data: data))
        } catch {
            return .failure(.message("That file couldn’t be opened (\(error.localizedDescription))."))
        }
    }
}

// MARK: Activity's filters

/// Activity's search, filters and month, kept while you move between pages (and set by the
/// import, which shows the month it just added). The account filter is `router.activityAccount`.
@MainActor
@Observable
final class MacActivityState {
    static let shared = MacActivityState()
    var query = ""
    var who: Who?
    var cat: String?
    /// "out", "in", "move" or nil.
    var kind: String?
    /// "small" (under 100), "mid" (100–1,000), "big" (over 1,000) or nil.
    var size: String?
    /// The budget month shown ("yyyy-MM"); nil = the current one.
    var month: String?

    /// Clears the search and filters (the account filter is `MacRouter.activityAccount`).
    func reset() { query = ""; who = nil; cat = nil; kind = nil; size = nil }
}

// MARK: CSV export

/// A CSV file for the save panel (Activity's export).
struct MacCSVFile: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        text = String(decoding: data, as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
