import SwiftUI
import UniformTypeIdentifiers

/// More › Activity › Import a statement (Duo5MoreImport): pick the file (CSV, Excel or PDF),
/// the account it's for, and whether to auto-sort and skip duplicates; then the column check
/// and the review open full screen (`ImportFlowView`).
@MainActor
struct ImportPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    /// The account the statement is for ("" not picked yet).
    @State private var acct = ""
    @State private var seeded = false
    @State private var picking = false
    @State private var job: ImportJob?
    /// Kept on this phone between imports.
    @AppStorage("twofold.import.autoSort") private var autoSort = true
    @AppStorage("twofold.import.skipDuplicates") private var skipDuplicates = true

    /// CSV, Excel and PDF (types the system doesn't know are left out).
    static let statementTypes: [UTType] = {
        let types: [UTType?] = [.commaSeparatedText, .tabSeparatedText, .plainText, .pdf,
                                UTType(filenameExtension: "xlsx"), UTType(filenameExtension: "xls")]
        return types.compactMap { $0 }
    }()

    var body: some View {
        Page(title: "Import a statement", cap: "Activity", route: .importStatement) {
            if let L = store.ledger() {
                TwoUp {
                    pickCard.rise(0)
                    accountCard(L).rise(1)
                } right: {
                    optionsCard.rise(2)
                    lastImportCard(L)
                    helpCard.rise(3)
                }
            }
        }
        .onAppear(perform: seed)
        .fileImporter(isPresented: $picking, allowedContentTypes: ImportPage.statementTypes) { picked($0) }
        .fullScreenCover(item: $job) { j in
            ImportFlowView(job: j) { acctId, _ in
                // Show what was just imported: Activity for that account.
                router.swap(.activity(account: acctId))
            }
        }
    }

    // MARK: Cards

    private var pickCard: some View {
        VStack(spacing: 10) {
            IconTile(icon: "📥", size: 52)
            Text("Add a bank statement").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                .accessibilityAddTraits(.isHeader)
            Text("You check the columns and every line before anything is saved.")
                .font(.geist(13)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Tag("CSV")
                Tag("PDF")
                Tag("Excel")
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("CSV, PDF or Excel")
            GlowButton("Choose a statement", icon: "doc.badge.plus", kind: .primary) { picking = true }
                .accessibilityHint("Adds entries from a bank statement: CSV, Excel or PDF")
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .glassCard(padding: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Tok.stroke, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .padding(7)
                .allowsHitTesting(false)
        }
    }

    private func accountCard(_ L: Ledger) -> some View {
        let accounts = L.accounts.filter { $0.type != .invest }
        let isCard = L.accounts.first { $0.id == acct }?.type == .card
        return VStack(alignment: .leading, spacing: 6) {
            CardHeader(title: "Which account")
            if accounts.isEmpty {
                EmptyState(icon: "building.columns", title: "No accounts yet",
                           text: "Add the account the statement is for, then import it.",
                           action: (label: "Add an account", run: { router.form = .account(nil) }))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(accounts.enumerated()), id: \.element.id) { i, a in
                        accountRow(a, first: i == 0)
                    }
                }
                Text(isCard
                     ? "A card statement: charges become expenses on the card; a payment to the card can be recorded as a transfer from your current account."
                     : "Money out becomes expenses and money in becomes income on this account.")
                    .font(.geist(12.5)).foregroundStyle(Tok.sub).padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .glassCard(padding: 18)
    }

    private func accountRow(_ a: Account, first: Bool) -> some View {
        let on = acct == a.id
        let parts: [String?] = [a.type.label, a.bank, a.last4.map { "•• \($0)" }]
        let meta: [String] = parts.compactMap { $0 }.filter { !$0.isEmpty }
        return Button { acct = on ? "" : a.id } label: {
            ListRow(title: a.name, sub: meta.joined(separator: " · "), first: first, selected: on) {
                IconTile(icon: importAccountIcon(a.type))
            } trailing: {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(on ? Tok.cap : Tok.dim)
            }
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityHint(on ? "Picked. Double-tap to pick it on the next step instead" : "Picks this account")
    }

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            SwitchRow(title: "Auto-sort into categories", sub: "Learns from what you fix", isOn: $autoSort, first: true)
            SwitchRow(title: "Skip duplicates", sub: "Same amount, date and place", isOn: $skipDuplicates)
        }
        .glassCard(padding: 18)
    }

    /// The import that can still be undone.
    @ViewBuilder
    private func lastImportCard(_ L: Ledger) -> some View {
        if let u = router.importUndo {
            VStack(alignment: .leading, spacing: 8) {
                CardHeader(title: "Last import")
                Text("\(u.count) \(u.count == 1 ? "entry" : "entries") added")
                    .font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                if !u.bills.isEmpty {
                    Text("\(u.bills.count) \(u.bills.count == 1 ? "bill" : "bills") marked paid")
                        .font(.geist(13)).foregroundStyle(Tok.sub)
                }
                HStack(spacing: 8) {
                    GlowButton("Undo import", icon: "arrow.uturn.backward", compact: true) {
                        store.undoImport(u)
                        router.importUndo = nil
                    }
                    GlowButton("See in Activity", kind: .outline, compact: true) {
                        router.swap(.activity(account: acct.isEmpty ? nil : acct))
                    }
                }
                .padding(.top, 4)
            }
            .glassCard(padding: 18)
            .transition(.opacity)
        }
    }

    private var helpCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            CardHeader(title: "Good to know")
            helpLine("tablecells", "Statements import from CSV, Excel (.xlsx) and PDF files with text. Most banks offer a CSV or Excel download next to the PDF.")
            helpLine("lock", "A password-protected PDF asks for its password. It’s only used to open the file on this phone.")
            helpLine("checklist", "Rows that can’t be read, like a bad date or a blank amount, are listed after the import with a fix for each.")
        }
        .glassCard(padding: 18)
    }

    private func helpLine(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Tok.cap)
                .frame(width: 20).padding(.top, 2)
                .accessibilityHidden(true)
            Text(text).font(.geist(13.5)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Picking the file

    /// Starts on the account Activity was showing (when opened from one account's Activity),
    /// else the everyday account.
    private func seed() {
        guard !seeded, let L = store.ledger() else { return }
        seeded = true
        let usable = Set(L.accounts.filter { $0.type != .invest }.map(\.id))
        let path = router.path
        if path.count >= 2, case .activity(let a?) = path[path.count - 2], usable.contains(a) {
            acct = a
        } else if let main = L.mainAccountId, usable.contains(main) {
            acct = main
        }
    }

    /// Reads the picked file (inside its security scope) and opens the import flow.
    private func picked(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let e):
            if (e as? CocoaError)?.code != .userCancelled { store.error = e.localizedDescription }
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                guard data.count <= StmtFile.maxBytes else {
                    store.error = "That file is too big for a statement (over 40 MB)."
                    return
                }
                let next = ImportJob(name: url.lastPathComponent, data: data, account: acct.isEmpty ? nil : acct,
                                     autoSort: autoSort, skipDuplicates: skipDuplicates)
                // Let the file picker finish closing before the import screen opens.
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    job = next
                }
            } catch {
                store.error = "That file couldn’t be opened (\(error.localizedDescription))."
            }
        }
    }
}
