import SwiftUI
import Observation

/// A statement file picked (Import a statement, or Activity), waiting to be imported.
struct ImportJob: Identifiable {
    let id = UUID()
    var name: String
    var data: Data
    /// The account it's for (pre-selected), if any. With one, the flow starts at the column check.
    var account: String?
    /// Suggest categories from what you used before and the keyword rules (on by default).
    var autoSort = true
    /// Lines that look like entries already in Twofold start unticked (on by default).
    var skipDuplicates = true
}

/// What the last statement import did, for the Import page's "Last import" card
/// (Duo5MoreImport): the account, the month, how many lines were added, how many
/// duplicates were skipped, and the lines still waiting for a category. Kept while the
/// app runs. `pickAgain` asks the Import page to open the file picker again
/// ("Choose another file" on a file that couldn't be read).
@MainActor @Observable
final class ImportRecap {
    static let shared = ImportRecap()

    struct Last {
        var acctId: String
        /// "yyyy-MM" of the statement's latest line.
        var month: String
        /// Lines in the file (read and unread).
        var rows: Int
        /// Entries added (the undo's entries).
        var added: Int
        var dupes: Int
        /// Everything this import added, for Undo.
        var undo: ImportUndo
        /// Skipped expenses that still need a category; picked on the Import page.
        var left: [ImportRow]
        /// Fix28Undo: Undo took everything this import added back out.
        var takenBack = false
        /// Fix 30: the statement's spending (every money-out line in the file, transfers and
        /// card payments aside), for the done card's "November statement · 6,240".
        var spent: Double = 0
        /// Fix 30: what the import added, by category (expenses), for the done card's tiles.
        var out: [String: Double] = [:]

        /// The biggest categories it added, at most `count`, biggest first.
        func biggest(_ count: Int = 5) -> [String] {
            let sorted: [(key: String, value: Double)] = out.filter { $0.value > 0.005 }.sorted { a, b in
                a.value != b.value ? a.value > b.value : a.key < b.key
            }
            return sorted.prefix(count).map(\.key)
        }
    }

    /// What `entries` spend, by category (expenses only).
    static func byCategory(_ entries: [ImportEntry]) -> [String: Double] {
        var out: [String: Double] = [:]
        for e in entries where e.tx.type == .expense {
            out[e.tx.cat, default: 0] += e.tx.amt
        }
        return out
    }

    var last: Last?
    var pickAgain = false

    /// Fix28Undo: Undo on the Import page's bar took this import back out: the page says so
    /// ("Taken back out"), with nothing left to add.
    func takenBack(_ u: ImportUndo) {
        guard var l = last, l.undo.txIds == u.txIds else { return }
        l.takenBack = true
        l.left = []
        last = l
    }
}

/// The boards' colours that have no token: the soft body text of state cards (--k15).
enum FlowTok {
    static let body = Color.dyn(0xBAC3BE, 0x46504A)
}

/// A glow pill at the boards' inline sizes (".gg"/".gb" with style="min-height: …;
/// font-size: …; padding: 0 …"), e.g. Import 40/14/16, folded Import 34/13/12, the state
/// cards' 44/14/16, the row fixes 36/13/12. GlowStyle only has its two fixed side paddings.
struct FlowPillStyle: ButtonStyle {
    var height: CGFloat
    var fontSize: CGFloat
    var hPad: CGFloat
    var kind: GlowKind = .glass
    var full = false

    func makeBody(configuration: Configuration) -> some View {
        FlowPillBody(configuration: configuration, height: height, fontSize: fontSize, hPad: hPad, kind: kind, full: full)
    }

    private struct FlowPillBody: View {
        let configuration: ButtonStyleConfiguration
        let height: CGFloat
        let fontSize: CGFloat
        let hPad: CGFloat
        let kind: GlowKind
        let full: Bool
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var reduce

        var body: some View {
            configuration.label
                .font(.geist(fontSize, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(GlowKind.text(kind))
                .padding(.horizontal, hPad)
                .frame(minHeight: height)
                .frame(maxWidth: full ? .infinity : nil)
                .background { GlowFill(kind: kind) }
                .contentShape(Capsule())
                .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.42)
                .animation(reduce ? Motion.fade : Motion.press, value: configuration.isPressed)
        }
    }
}

/// A state card from Duo5StatesEmpty / Duo5StatesImportFail (".card" 18): a 26pt emoji,
/// the 17pt title 8pt below, the soft 14pt text (line-height 1.45) 6pt below, and its
/// buttons (44pt, 14pt, 16pt sides) 12pt below.
struct FlowNoteCard: View {
    var icon: String
    var title: String
    var text: String
    var button: String? = nil
    var primary = false
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(icon).font(.system(size: 26)).frame(height: 34).accessibilityHidden(true)
            Text(title).font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text(text).font(.geist(14)).foregroundStyle(FlowTok.body).lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            if let button {
                Button(button, action: action)
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 16, kind: primary ? .primary : .glass))
                    .padding(.top, 12)
            }
        }
        .glassCard(padding: 18)
    }
}

enum ImportFormat {
    /// Money in on the review list.
    static let moneyIn = Tok.cap

    private static let number: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()

    /// "+AED 1,250.00" or "−AED 38.00"
    static func amount(_ x: Double, _ currency: String) -> String {
        let s = number.string(from: NSNumber(value: abs(x))) ?? String(format: "%.2f", abs(x))
        return (x < 0 ? "−" : "+") + currency + " " + s
    }

    /// Column letters: 0 → A, 26 → AA.
    static func letter(_ c: Int) -> String {
        var n = c + 1
        var s = ""
        while n > 0 {
            let r = (n - 1) % 26
            s = String(Character(Unicode.Scalar(UInt8(65 + r)))) + s
            n = (n - 1) / 26
        }
        return s
    }
}

/// The SF Symbol for an account type (import screens).
func importAccountIcon(_ t: AccountType) -> String {
    switch t {
    case .current: return "building.columns"
    case .cash: return "banknote"
    case .card: return "creditcard"
    case .save: return "leaf"
    case .invest: return "chart.line.uptrend.xyaxis"
    }
}

/// "Joint ··4821": the account's name and, when known, the last four digits.
func importAccountLabel(_ id: String, _ accounts: [Account]) -> String {
    guard let a = accounts.first(where: { $0.id == id }) else { return "the account" }
    guard let l4 = a.last4, !l4.isEmpty else { return a.name }
    return a.name + " ··" + l4
}

/// A file row that couldn't be read as an entry (a date that isn't one, a blank amount).
/// Listed after the import with one fix each ("Part of a file worked").
private struct ImportBadRow: Identifiable {
    enum Problem { case date, amount }
    /// The row's index in the file.
    let id: Int
    var problem: Problem
    /// What the date cell says.
    var dateText: String
    var desc: String
    /// "yyyy-MM-dd" when the date could be read.
    var date: String?
    /// Signed amount (+ in, − out) when it could be read.
    var amount: Double?
    var raw: String
    /// After a fix: the entry it becomes.
    var fixed: ImportRow?

    var name: String {
        let n = StmtClean.name(desc)
        return n.isEmpty ? "No description" : n
    }
    var reason: String {
        switch problem {
        case .date: return dateText.isEmpty ? "Has no date" : "Date reads \(dateText)"
        case .amount: return "Amount is blank"
        }
    }
    var action: String { problem == .date ? "Fix date" : "Add amount" }
}

/// Full-screen statement import: (account) → (PDF password) → columns → review → import,
/// then, if some rows need a look, "Part of a file worked" with a fix for each.
/// The rules (columns, signs, names, categories, duplicates) live in Import/ and match the Mac.
@MainActor
struct ImportFlowView: View {
    var job: ImportJob
    /// Called after importing: the account and the budget month (its key, "yyyy-MM") to show in Activity.
    var onDone: (String, String) -> Void

    @Environment(HouseholdStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    private enum Step { case account, loading, failed, columns, review, partial }
    private enum Filter: CaseIterable { case all, new, dupes, needs }

    @State private var step: Step = .account
    @State private var acctId = ""
    @State private var started = false
    @State private var loaded: StmtLoaded?
    @State private var failure = ""
    @State private var password = ""
    @State private var askPassword = false
    @State private var mapping = StmtMapping()
    @State private var shape = ""
    @State private var pdfRows: [StmtRawRow] = []
    @State private var posOut = false
    @State private var plan: [ImportRow] = []
    @State private var filter: Filter = .all
    /// The statement rows the plan was made from (for numbering fixed rows' import ids).
    @State private var stmtRows: [StmtRow] = []
    /// Rows the reader couldn't turn into entries.
    @State private var bad: [ImportBadRow] = []
    /// After the import: plan rows that need a look (skipped duplicates and moves, missing categories).
    @State private var lookIdx: [Int] = []
    @State private var firstUndo: ImportUndo?
    /// What was added, by category (Fix 30's tiles).
    @State private var addedOut: [String: Double] = [:]
    @State private var added = 0
    @State private var latest = ""
    @State private var fixing: ImportBadRow?

    init(job: ImportJob, onDone: @escaping (String, String) -> Void) {
        self.job = job
        self.onDone = onDone
    }

    var body: some View {
        Group {
            if let L = store.ledger() {
                screen(L)
            } else {
                Color.clear
            }
        }
        .background(PageBackground())
        .foregroundStyle(Tok.text)
        .onAppear {
            guard !started else { return }
            started = true
            if let a = job.account, store.accounts.contains(where: { $0.id == a && $0.type != .invest }) {
                acctId = a
                // Import was opened from that account's Activity: straight to reading the file.
                load()
            }
        }
        .sheet(isPresented: $askPassword, onDismiss: {
            // Closed without the right password: back to the first step.
            if loaded == nil && step == .loading && !StmtPDF.opens(job.data, password: password) { step = .account }
        }) {
            PasswordSheet(data: job.data, password: $password) {
                askPassword = false
                load()
            }
        }
        .sheet(item: $fixing) { b in
            ImportFixSheet(bad: b, currency: store.ledger()?.money.currency ?? "") { date, amount in
                applyFix(b.id, date: date, amount: amount)
            }
        }
    }

    @ViewBuilder
    private func screen(_ L: Ledger) -> some View {
        switch step {
        case .account: accountStep(L)
        case .loading: loadingStep
        case .failed: failedStep
        case .columns: columnsStep(L)
        case .review: reviewStep(L)
        case .partial: partialStep(L)
        }
    }

    private var isCard: Bool { store.accounts.first { $0.id == acctId }?.type == .card }

    private var isPdf: Bool {
        if case .pdf? = loaded { return true }
        return false
    }

    // MARK: Frame

    /// Every step: the header (Back when there is one, the caption and title, Close) as on
    /// the boards' pages, the step's cards 14pt apart, and the step's main button pinned at
    /// the bottom. The state boards (Duo5StatesImportFail) title the failed file 26pt and
    /// "Part of a file worked" 20pt; the other steps use the pages' 24pt.
    private func stepFrame<C: View>(kicker: String?, title: String, titleSize: CGFloat = 24, sub: String = "",
                                    button: String? = nil, hint: String? = nil, enabled: Bool = true,
                                    action: @escaping () -> Void, @ViewBuilder content: () -> C) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(kicker: kicker, title: title, titleSize: titleSize)
                if !sub.isEmpty {
                    Text(sub).font(.geist(14)).foregroundStyle(FlowTok.body).lineSpacing(3.5)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 4)
                }
                content()
            }
            .padding(.leading, 20).padding(.trailing, 16).padding(.top, 16).padding(.bottom, 24)
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(button, hint: hint, enabled: enabled, action: action) }
    }

    @ViewBuilder
    private func bottomBar(_ button: String?, hint: String?, enabled: Bool, action: @escaping () -> Void) -> some View {
        if let button {
            VStack(spacing: 8) {
                if let hint {
                    Text(hint).font(.geist(13, .medium)).foregroundStyle(Tok.hot)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                GlowButton(button, kind: .primary, full: true, action: action)
                    .disabled(!enabled)
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
            .background {
                LinearGradient(colors: [Tok.bg.opacity(0), Tok.bg.opacity(0.92), Tok.bg], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }

    private var canGoBack: Bool { step == .columns || step == .review }

    /// Back (the 50pt nav-glass circle, as on folded pages), the caption and the title
    /// (600, -0.02em on the 24/26pt titles), and Close on the right.
    private func header(kicker: String?, title: String, titleSize: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 12) {
            if canGoBack {
                navCircle("chevron.left", label: "Back") { withAnimation(Motion.spring) { back() } }
            }
            VStack(alignment: .leading, spacing: 2) {
                if let kicker, !kicker.isEmpty { Cap(kicker).lineLimit(1) }
                Text(title).font(.geist(titleSize, .semibold))
                    .tracking(em: titleSize >= 24 ? -0.02 : 0, size: titleSize)
                    .foregroundStyle(Tok.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, titleSize < 24 ? 4 : 0)
            .padding(.top, titleSize < 24 ? 4 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            navCircle("xmark", label: "Close") { close() }
        }
    }

    private func navCircle(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            LineGlyph(name: icon, size: 22, weight: 2.4)
                .foregroundStyle(Tok.text)
                .frame(width: 50, height: 50)
                .navGlass(radius: 25)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle(scale: 0.94))
        .accessibilityLabel(label)
    }

    private func back() {
        switch step {
        case .columns: step = .account
        case .review: step = .columns
        case .account, .loading, .failed, .partial: break
        }
    }

    /// Close: after a partial import the rest is already in, so it finishes as Skip does.
    private func close() {
        if step == .partial { finish() } else { dismiss() }
    }

    // MARK: Step 1: account

    private func accountStep(_ L: Ledger) -> some View {
        let accounts = L.accounts.filter { $0.type != .invest }
        return stepFrame(kicker: "Step 1 of 3 · " + job.name, title: "Which account is this statement for?",
                         button: "Continue", enabled: !acctId.isEmpty, action: { accountChosen() }) {
            if accounts.isEmpty {
                EmptyState(icon: "building.columns", title: "No accounts yet",
                           text: "Add the account under More → Accounts first, then import its statement.")
                    .glassCard()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(accounts.enumerated()), id: \.element.id) { i, a in
                        accountRow(a, first: i == 0)
                    }
                }
                .glassCard(padding: 14)
                .rise(0)
            }
            Text(isCard
                 ? "A card statement: charges become expenses on the card; a payment to the card can be recorded as a transfer from your current account."
                 : "Money out becomes expenses and money in becomes income on this account. Nothing is saved until you import.")
                .font(.geist(13)).foregroundStyle(Tok.sub).padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func accountRow(_ a: Account, first: Bool) -> some View {
        let on = acctId == a.id
        let parts: [String?] = [a.type.label, a.bank, a.last4.map { "•• \($0)" }]
        let meta: [String] = parts.compactMap { $0 }.filter { !$0.isEmpty }
        return Button { acctId = a.id } label: {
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
    }

    private func accountChosen() {
        guard !acctId.isEmpty else { return }
        if loaded != nil { prepareColumns() } else { load() }
    }

    // MARK: Reading the file

    private var loadingStep: some View {
        stepFrame(kicker: job.name, title: "Reading the statement…", action: {}) {
            ProgressView().tint(Tok.cap).frame(maxWidth: .infinity).padding(.top, 30)
        }
    }

    /// Duo5StatesImportFail, left: "This file couldn't be read" with what went wrong,
    /// Choose another file (".gb") and, when the file is a table whose columns weren't
    /// recognised, Match the columns (".gg"); under it the 12pt note with the last good import.
    private var failedStep: some View {
        let canMatch: Bool = {
            if case .table? = loaded { return true }
            return false
        }()
        return stepFrame(kicker: nil, title: "Import a statement", titleSize: 26, action: {}) {
            VStack(alignment: .leading, spacing: 0) {
                Text("📄").font(.system(size: 26)).frame(height: 34).accessibilityHidden(true)
                Text("This file couldn’t be read").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
                Text(failure + " Nothing was added, so your month is as it was.")
                    .font(.geist(14)).foregroundStyle(FlowTok.body).lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                FlowRow(spacing: 8) {
                    Button("Choose another file") { chooseAnother() }
                        .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 16, kind: .primary))
                    if canMatch {
                        Button("Match the columns") { withAnimation(Motion.spring) { step = .columns } }
                            .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 16))
                    }
                }
                .padding(.top, 12)
            }
            .glassCard(padding: 18)
            .rise(0)
            Text("CSV and PDF statements work best." + lastGoodImport)
                .font(.geist(12)).foregroundStyle(Tok.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    /// " The last good import was Joint ··4821 in November." (empty before any import).
    private var lastGoodImport: String {
        guard let last = ImportRecap.shared.last else { return "" }
        let name = importAccountLabel(last.acctId, store.accounts)
        return " The last good import was \(name) in \(DateKit.monthName(last.month))."
    }

    /// Back to the Import page, which opens the file picker again.
    private func chooseAnother() {
        ImportRecap.shared.pickAgain = true
        dismiss()
    }

    private func load() {
        step = .loading
        let data = job.data, name = job.name
        let pw: String? = password.isEmpty ? nil : password
        Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<StmtLoaded, StmtFileError> in
                do {
                    return .success(try StmtFile.load(data, name: name, password: pw))
                } catch let e as StmtFileError {
                    return .failure(e)
                } catch {
                    return .failure(.message("This file couldn’t be read (\(error.localizedDescription))."))
                }
            }.value
            switch result {
            case .success(let l):
                loaded = l
                prepareColumns()
            case .failure(.needPassword):
                askPassword = true
            case .failure(.message(let m)):
                failure = m
                step = .failed
            }
        }
    }

    /// Detects the columns (or reads the PDF lines) for the chosen account, then applies
    /// what was remembered for this account and file shape.
    private func prepareColumns() {
        switch loaded {
        case .table(let t)?:
            var m = StmtDetect.detect(t, isCard: isCard)
            shape = StmtDetect.shapeOf(t, m)
            if var saved = ImportMemory.load(acct: acctId, shape: shape) {
                let w = StmtDetect.width(t)
                if saved.columns.allSatisfy({ $0 < w }) && (saved.date >= 0 || saved.vdate >= 0) {
                    saved.header = m.header
                    m = saved
                }
            }
            mapping = m
            posOut = m.posOut
            if m.date < 0 && m.vdate < 0 {
                // No date column recognised: say so, with Match the columns to pick it by hand.
                failure = "\(job.name) has no date column we recognise."
                step = .failed
                return
            }
        case .pdf(let lines)?:
            let r = StmtPDF.rows(lines, isCard: isCard)
            pdfRows = r.rows
            shape = "pdf"
            mapping = StmtMapping()
            posOut = StmtDetect.inferSign(r.rows, isCard: isCard).posOut
            if let saved = ImportMemory.load(acct: acctId, shape: shape) { posOut = saved.posOut }
        case nil:
            step = .account
            return
        }
        step = .columns
    }

    // MARK: Step 2: columns

    private func currentRaw() -> [StmtRawRow] {
        switch loaded {
        case .table(let t)?:
            var r = StmtDetect.rawRows(t, mapping)
            StmtDetect.prepare(&r, isCard: isCard)
            return r
        case .pdf?:
            return pdfRows
        case nil:
            return []
        }
    }

    private func columnsStep(_ L: Ledger) -> some View {
        let raw = currentRaw()
        let rows = StmtDetect.finalize(raw, posOut: posOut)
        let guess = StmtDetect.inferSign(raw, isCard: isCard)
        let table: [[String]]
        if case .table(let t)? = loaded { table = t } else { table = [] }
        let pdf = table.isEmpty
        let showSign = guess.show && (pdf || mapping.amount >= 0)
        let hint: String? = rows.isEmpty ? (pdf ? "No transactions found in this PDF." : "Pick the Date and Amount columns.") : nil
        return stepFrame(kicker: "Step 2 of 3 · " + L.accountName(acctId),
                         title: pdf ? "Check what was read" : "Check the columns",
                         sub: pdf ? "Read from the PDF’s text. Untick anything that looks wrong on the next step." : "Picked automatically. Change any that are wrong.",
                         button: "Continue", hint: hint, enabled: !rows.isEmpty, action: { buildPlan(rows) }) {
            if !pdf {
                let cols = min(StmtDetect.width(table), 60)
                previewGrid(table, cols: min(cols, 12)).rise(0)
                columnPickers(table, cols: cols).rise(1)
            }
            if showSign { signCard(guess).rise(2) }
            parsedPreview(rows, L).rise(3)
        }
    }

    private var oneAmountColumn: Bool { mapping.amount >= 0 || (mapping.debit < 0 && mapping.credit < 0) }

    private func columnPickers(_ table: [[String]], cols: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            picker("Date", mapping.date, optional: false, table, cols: cols) { c in update { $0.date = c } }
            picker("Description", mapping.desc, optional: true, table, cols: cols) { c in update { $0.desc = c } }
            FormLabel("Amounts").padding(.top, 12)
            FlowRow(spacing: 6) {
                Chip("One amount column", on: oneAmountColumn, compact: true) {
                    update { m in
                        if m.amount < 0 { m.amount = m.debit >= 0 ? m.debit : m.credit }
                        m.debit = -1; m.credit = -1
                    }
                }
                Chip("Money out + money in", on: !oneAmountColumn, compact: true) {
                    update { m in
                        if m.debit < 0 && m.credit < 0 { m.debit = m.amount >= 0 ? m.amount : 0 }
                        m.amount = -1
                    }
                }
            }
            if oneAmountColumn {
                picker("Amount", mapping.amount, optional: false, table, cols: cols) { c in update { $0.amount = c } }
            } else {
                picker("Money out (debit)", mapping.debit, optional: true, table, cols: cols) { c in update { $0.debit = c } }
                picker("Money in (credit)", mapping.credit, optional: true, table, cols: cols) { c in update { $0.credit = c } }
            }
            picker("Balance", mapping.balance, optional: true, table, cols: cols) { c in update { $0.balance = c } }
        }
        .glassCard(padding: 18)
    }

    private func signCard(_ guess: SignGuess) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FormLabel("In this file, money out is shown as")
            FlowRow(spacing: 6) {
                Chip("Negative (−120.00)", on: !posOut, compact: true) { posOut = false; mapping.posOut = false }
                Chip("Positive (120.00)", on: posOut, compact: true) { posOut = true; mapping.posOut = true }
            }
            Text(guess.sure ? "Worked out from the file; change it if the preview looks the wrong way round."
                 : "Couldn’t tell from the file. Check the preview below: purchases should show −.")
                .font(.geist(12.5)).foregroundStyle(Tok.sub).padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glassCard(padding: 18)
    }

    /// Changes the mapping, then re-reads the date order and the sign convention.
    private func update(_ change: (inout StmtMapping) -> Void) {
        guard case .table(let t)? = loaded else { return }
        var m = mapping
        change(&m)
        let dateCol = m.date >= 0 ? m.date : m.vdate
        m.order = StmtDates.detectOrder(t.dropFirst(max(0, m.header + 1)).map { StmtDetect.cell($0, dateCol) })
        var r = StmtDetect.rawRows(t, m)
        StmtDetect.prepare(&r, isCard: isCard)
        m.posOut = StmtDetect.inferSign(r, isCard: isCard).posOut
        mapping = m
        posOut = m.posOut
    }

    private func role(_ c: Int) -> String? {
        if c == mapping.date { return "Date" }
        if c == mapping.vdate { return "Value date" }
        if c == mapping.desc { return "Description" }
        if c == mapping.amount { return "Amount" }
        if c == mapping.debit { return "Money out" }
        if c == mapping.credit { return "Money in" }
        if c == mapping.balance { return "Balance" }
        if c == mapping.dir { return "Cr/Dr" }
        return nil
    }

    private func headerText(_ c: Int, _ t: [[String]]) -> String {
        guard mapping.header >= 0, mapping.header < t.count else { return "" }
        return StmtDetect.cell(t[mapping.header], c)
    }

    private func colLabel(_ c: Int, _ t: [[String]]) -> String {
        let letter = ImportFormat.letter(c)
        let h = headerText(c, t)
        if !h.isEmpty { return letter + " · " + h }
        let sample = t.dropFirst(max(0, mapping.header + 1)).prefix(30).map { StmtDetect.cell($0, c) }.first { !$0.isEmpty } ?? ""
        return sample.isEmpty ? "Column " + letter : letter + " · " + String(sample.prefix(18))
    }

    private func picker(_ title: String, _ value: Int, optional: Bool, _ t: [[String]], cols: Int,
                        set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.geist(15)).foregroundStyle(Tok.text).frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                if optional { Button("None") { set(-1) } }
                ForEach(0..<cols, id: \.self) { c in
                    Button(colLabel(c, t)) { set(c) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(value >= 0 ? colLabel(value, t) : "None").font(.geist(14, .medium)).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .foregroundStyle(Tok.text)
                .background(Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1)))
                .contentShape(Capsule())
            }
            .accessibilityLabel("\(title) column")
            .accessibilityValue(value >= 0 ? colLabel(value, t) : "None")
        }
        .padding(.vertical, 3)
    }

    /// The first rows of the file, with the columns in use highlighted.
    private func previewGrid(_ t: [[String]], cols: Int) -> some View {
        let sample = Array(t.dropFirst(max(0, mapping.header + 1)).prefix(6))
        let box = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { c in previewHead(c, t) }
                }
                ForEach(Array(sample.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 0) {
                        ForEach(0..<cols, id: \.self) { c in
                            Text(StmtDetect.cell(row, c)).font(.geist(12.5)).foregroundStyle(Tok.text).lineLimit(1)
                                .padding(.horizontal, 8).frame(width: 128, height: 34, alignment: .leading)
                        }
                    }
                    .overlay(alignment: .top) { Hairline() }
                }
            }
            .background(box.fill(Tok.field))
            .clipShape(box)
            .overlay(box.strokeBorder(Tok.fieldBorder, lineWidth: 1))
        }
        .accessibilityHidden(true)
    }

    private func previewHead(_ c: Int, _ t: [[String]]) -> some View {
        let r = role(c)
        return VStack(alignment: .leading, spacing: 1) {
            Text(ImportFormat.letter(c) + (r.map { " · " + $0 } ?? "")).font(.geist(11.5, .semibold))
                .foregroundStyle(r != nil ? Tok.cap : Tok.sub).lineLimit(1)
            Text(headerText(c, t)).font(.geist(12)).foregroundStyle(Tok.text).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .frame(width: 128, alignment: .leading)
        .background(r != nil ? Tok.cap.opacity(0.16) : Tok.line)
    }

    private func parsedPreview(_ rows: [StmtRow], _ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(rows.isEmpty ? "No transactions yet" : "\(rows.count) transaction\(rows.count == 1 ? "" : "s") found")
                .font(.geist(20, .semibold)).tracking(em: -0.01, size: 20).foregroundStyle(Tok.text)
                .padding(.bottom, 6)
            ForEach(Array(rows.prefix(6).enumerated()), id: \.offset) { i, r in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(DateKit.dateLabel(r.date)).font(.geist(12.5)).foregroundStyle(Tok.sub).frame(width: 84, alignment: .leading)
                    Text(r.desc).font(.geist(14)).foregroundStyle(Tok.text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    AmountText(text: ImportFormat.amount(r.amount, L.money.currency), color: r.amount > 0 ? ImportFormat.moneyIn : Tok.text)
                }
                .padding(.vertical, 9)
                .overlay(alignment: .top) { if i > 0 { Hairline() } }
                .accessibilityElement(children: .combine)
            }
            if rows.count > 6 {
                Text("and \(rows.count - 6) more").font(.geist(12.5)).foregroundStyle(Tok.sub).padding(.top, 8)
            }
        }
        .glassCard(padding: 18)
    }

    private func buildPlan(_ rows: [StmtRow]) {
        guard let L = store.ledger(), !rows.isEmpty else { return }
        stmtRows = rows
        let ids = StmtDedupe.importIds(acct: acctId, rows: rows)
        var p = ImportPlanner.plan(rows, ids: ids, acctId: acctId, L: L).map { autoSorted($0) }
        if !job.skipDuplicates {
            // Skip duplicates is off: likely duplicates start ticked (exact re-imports stay off).
            for i in p.indices where p[i].status == .dupe { p[i].on = true }
        }
        plan = p
        if case .table(let t)? = loaded {
            bad = unreadable(t, mapping, read: Set(rows.map(\.i)))
        } else {
            bad = []
        }
        filter = .all
        step = .review
    }

    /// Auto-sort off: the suggested categories (history and keyword rules) are left for you to pick.
    private func autoSorted(_ row: ImportRow) -> ImportRow {
        var p = row
        guard !job.autoSort, p.kind == .expense, p.status == .new, p.catHow == "history" || p.catHow == "rule" else { return p }
        p.cat = nil
        p.catHow = nil
        p.status = .needsCat
        p.note = "Needs a category"
        return p
    }

    // MARK: Rows the reader couldn't use

    /// Table rows after the header that look like transactions but weren't read: the date isn't
    /// a date, or the amount is blank. Repeated header rows, balance and total lines are left out.
    private func unreadable(_ t: [[String]], _ m: StmtMapping, read: Set<Int>) -> [ImportBadRow] {
        var out: [ImportBadRow] = []
        let start = max(0, m.header + 1)
        guard start < t.count else { return out }
        let used = Set(m.columns)
        for i in start..<t.count where !read.contains(i) {
            if out.count >= 60 { break }
            let r = t[i]
            let filled = r.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if filled.isEmpty { continue }
            let dateCell = StmtDetect.cell(r, m.date >= 0 ? m.date : m.vdate)
            // A header repeated on every page.
            if StmtDetect.roleOf(dateCell) != nil { continue }
            let date: String? = StmtDates.parse(StmtDetect.cell(r, m.date), m.order) ?? StmtDates.parse(StmtDetect.cell(r, m.vdate), m.order)
            var desc = StmtDetect.cell(r, m.desc)
            if desc.isEmpty {
                let others = r.enumerated().filter { pair in
                    !pair.element.isEmpty && !used.contains(pair.offset) && StmtAmounts.parse(pair.element) == nil
                }
                desc = others.map { $0.element }.joined(separator: " ")
            }
            if StmtDetect.noiseRow.test(desc) || StmtDetect.noiseRow.test(filled.joined(separator: " ")) { continue }
            let amount = rowAmount(r, m)
            let raw = filled.joined(separator: " · ")
            if date == nil {
                guard amount != nil, !(dateCell.isEmpty && desc.isEmpty) else { continue }
                out.append(ImportBadRow(id: i, problem: .date, dateText: dateCell, desc: desc, date: nil, amount: amount, raw: raw))
            } else if amount == nil {
                guard !desc.isEmpty else { continue }
                out.append(ImportBadRow(id: i, problem: .amount, dateText: dateCell, desc: desc, date: date, amount: nil, raw: raw))
            }
        }
        return out
    }

    /// A row's signed amount (+ in, − out) under the current mapping, or nil when it's blank.
    private func rowAmount(_ r: [String], _ m: StmtMapping) -> Double? {
        if m.amount >= 0 {
            guard var a = StmtAmounts.parse(StmtDetect.cell(r, m.amount)), a.value != 0 else { return nil }
            if m.dir >= 0 {
                let d = StmtDetect.norm(StmtDetect.cell(r, m.dir))
                if ["cr", "c", "credit"].contains(d) { a.mark = .cr } else if ["dr", "d", "debit"].contains(d) { a.mark = .dr }
            }
            return StmtAmounts.signed(a, posIsOut: posOut)
        }
        let dv = abs(StmtAmounts.parse(StmtDetect.cell(r, m.debit))?.value ?? 0)
        let cv = abs(StmtAmounts.parse(StmtDetect.cell(r, m.credit))?.value ?? 0)
        if dv == 0 && cv == 0 { return nil }
        return cv >= dv ? cv - dv : -(dv - cv)
    }

    /// A fixed row (date picked or amount typed) becomes an entry like any other line.
    private func applyFix(_ id: Int, date: String, amount: Double) {
        guard let k = bad.firstIndex(where: { $0.id == id }), let L = store.ledger(), amount != 0 else { return }
        let b = bad[k]
        let row = StmtRow(i: b.id, date: date, desc: b.desc.isEmpty ? b.raw : b.desc, amount: StmtAmounts.round2(amount),
                          balance: nil, raw: b.raw)
        let ids = StmtDedupe.importIds(acct: acctId, rows: stmtRows + [row])
        guard var p = ImportPlanner.plan([row], ids: [ids.last ?? ""], acctId: acctId, L: L).first else { return }
        p = autoSorted(p)
        // You fixed it, so you want it in.
        p.on = true
        bad[k].date = date
        bad[k].amount = amount
        bad[k].fixed = p
    }

    // MARK: Step 3: review

    private func matches(_ r: ImportRow, _ f: Filter) -> Bool {
        switch f {
        case .all: return true
        case .new: return !r.isDuplicate
        case .dupes: return r.isDuplicate
        case .needs: return r.kind == .expense && r.cat == nil
        }
    }

    private func filterLabel(_ f: Filter) -> String {
        switch f {
        case .all: return "All"
        case .new: return "New"
        case .dupes: return "Duplicates"
        case .needs: return "Needs category"
        }
    }

    private func reviewStep(_ L: Ledger) -> some View {
        let fresh = plan.filter { !$0.isDuplicate }.count
        let dupes = plan.count - fresh
        let needs = plan.filter { !$0.isDuplicate && $0.kind == .expense && $0.cat == nil }.count
        let ready = plan.filter { $0.on && $0.ready }.count
        let blocked = plan.filter { $0.on && !$0.ready }.count
        let shown = plan.indices.filter { matches(plan[$0], filter) }
        var summary = "\(fresh) new · \(dupes) already in Twofold · \(needs) need\(needs == 1 ? "s" : "") a category"
        if !bad.isEmpty { summary += " · \(bad.count) couldn’t be read" }
        let button = ready == 0 ? "Nothing ticked to import" : "Import \(ready) \(ready == 1 ? "entry" : "entries")"
        let hint: String? = blocked > 0 ? "\(blocked) ticked without a category won’t be imported. Pick one, or choose Other." : nil
        return stepFrame(kicker: "Step 3 of 3 · " + L.accountName(acctId), title: "Check and import", sub: summary,
                         button: button, hint: hint, enabled: ready > 0, action: { runImport() }) {
            if !bad.isEmpty {
                Banner(icon: "exclamationmark.triangle", text: "\(bad.count) \(bad.count == 1 ? "row" : "rows") couldn’t be read. You can fix \(bad.count == 1 ? "it" : "them") after the rest is imported.", kind: .warn)
            }
            filterChips
            reviewActions(L, shown: shown)
            reviewList(L, shown: shown)
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(Filter.allCases, id: \.self) { f in
                    let n = plan.filter { matches($0, f) }.count
                    Chip("\(filterLabel(f)) · \(n)", on: filter == f, compact: true) { filter = f }
                }
            }
            .padding(.horizontal, 2).padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func reviewActions(_ L: Ledger, shown: [Int]) -> some View {
        HStack(spacing: 4) {
            Button { for i in shown { plan[i].on = true } } label: { linkText("Select all") }
            Text("·").foregroundStyle(Tok.sub)
            Button { for i in shown { plan[i].on = false } } label: { linkText("None") }
            Spacer(minLength: 8)
            Menu {
                ForEach(L.rows) { r in Button(r.name) { setCategory(r.id) } }
                Button("Other") { setCategory("other") }
            } label: {
                ImportChipFace(text: "Set category for selected", on: false)
            }
        }
        .buttonStyle(.press)
    }

    private func linkText(_ s: String) -> some View {
        Text(s).font(.geist(14, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 44).contentShape(Rectangle())
    }

    private func reviewList(_ L: Ledger, shown: [Int]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(shown, id: \.self) { i in
                    ImportRowView(row: $plan[i], L: L, first: i == shown.first)
                }
            }
            if shown.isEmpty {
                Text("Nothing in this list.").font(.geist(14)).foregroundStyle(Tok.sub)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
            }
        }
        .glassCard(padding: 14)
    }

    /// Sets the category of every ticked expense.
    private func setCategory(_ id: String) {
        // Only the rows on screen, and not bill or loan matches (their category is set by the bill/loan).
        for i in plan.indices where plan[i].on && plan[i].kind == .expense && matches(plan[i], filter)
            && plan[i].status != .bill && plan[i].status != .loan {
            plan[i].cat = id
            plan[i].catHow = "user"
            if plan[i].status == .needsCat { plan[i].status = .new; plan[i].note = "" }
        }
    }

    private func runImport() {
        let chosen = plan.filter { $0.on && $0.ready }
        guard !chosen.isEmpty else { return }
        let entries = chosen.map { ImportPlanner.entry($0, acctId: acctId) }
        let undo = store.importEntries(entries)
        var m = mapping
        m.posOut = posOut
        ImportMemory.save(m, acct: acctId, shape: shape)
        router.imported(undo, store)
        firstUndo = undo
        addedOut = ImportRecap.byCategory(entries)
        added = chosen.count
        // Activity shows the budget month of the latest line.
        latest = entries.map { $0.tx.date }.max() ?? DateKit.iso(Date())
        lookIdx = plan.indices.filter { needsLook(plan[$0]) }
        if lookIdx.isEmpty && bad.isEmpty {
            finish()
        } else {
            step = .partial
        }
    }

    /// Left out of the import but worth a look: a ticked line without a category, a likely
    /// duplicate, or something that looks like a move between your accounts.
    private func needsLook(_ p: ImportRow) -> Bool {
        if p.on { return !p.ready }
        return p.status == .dupe || p.status == .transfer || p.status == .cardPayment
    }

    private func finish() {
        let start: Int = store.ledger()?.cycleStart ?? 1
        let last = latest.isEmpty ? DateKit.iso(Date()) : latest
        record(month: String(last.prefix(7)))
        onDone(acctId, Period.key(last, start: start))
        dismiss()
    }

    /// Keeps what this import did for the Import page's "Last import" card, with the
    /// skipped expenses that still need a category (picked there later).
    private func record(month: String) {
        guard let undo = firstUndo else { return }
        var left: [ImportRow] = []
        if step == .partial {
            left = lookIdx.map { plan[$0] }.filter { $0.kind == .expense && $0.cat == nil && !$0.isDuplicate }
            left += bad.compactMap { $0.fixed }.filter { $0.kind == .expense && $0.cat == nil }
        }
        let dupes = plan.filter { $0.isDuplicate && !$0.on }.count
        let lines: [ImportRow] = plan + bad.compactMap { $0.fixed }
        let spent: Double = lines.filter { $0.kind == .expense }.reduce(0) { $0 + abs($1.row.amount) }
        ImportRecap.shared.last = ImportRecap.Last(acctId: acctId, month: month, rows: plan.count + bad.count,
                                                   added: undo.count, dupes: dupes, undo: undo, left: left,
                                                   spent: spent, out: addedOut)
    }

    // MARK: Part of a file worked

    private var readyToAdd: Int {
        let fromPlan = lookIdx.filter { plan[$0].on && plan[$0].ready }.count
        let fromBad = bad.filter { ($0.fixed?.on ?? false) && ($0.fixed?.ready ?? false) }.count
        return fromPlan + fromBad
    }

    /// Duo5StatesImportFail, right: the 20pt title, "82 of 86 rows added" with what's left,
    /// the rows that need a look (".card" 8 × 18, each with its fix: 36pt, 13pt, 12pt sides),
    /// then Add (once something is fixed) and Skip these rows (44pt, 14pt, 16pt sides).
    private func partialStep(_ L: Ledger) -> some View {
        let total = plan.count + bad.count
        let n = lookIdx.count + bad.count
        let k = readyToAdd
        let rowsWord = n == 1 ? "row needs" : "rows need"
        let pronoun = n == 1 ? "it’s" : "they’re"
        return stepFrame(kicker: nil, title: "Part of a file worked", titleSize: 20, action: {}) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(added) of \(total) rows added").font(.geist(17, .semibold)).foregroundStyle(Tok.text)
                Text("\(n) \(rowsWord) a look before \(pronoun) added. The rest are already in Activity.")
                    .font(.geist(14)).foregroundStyle(FlowTok.body).lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            .glassCard(padding: 18)
            .rise(0)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lookIdx.enumerated()), id: \.element) { pos, i in
                    lookRow(L, i, first: pos == 0)
                }
                ForEach(Array(bad.enumerated()), id: \.element.id) { pos, b in
                    badRow(L, b, first: lookIdx.isEmpty && pos == 0)
                }
            }
            .glassCard(vertical: 8, horizontal: 18)
            .rise(1)
            FlowRow(spacing: 8) {
                if k > 0 {
                    Button("Add \(k) \(k == 1 ? "row" : "rows")") { addFixed() }
                        .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 16, kind: .primary))
                }
                Button("Skip these \(n) \(n == 1 ? "row" : "rows")") { finish() }
                    .buttonStyle(FlowPillStyle(height: 44, fontSize: 14, hPad: 16))
                    .accessibilityHint("The rest stay imported. Rows that need a category wait on the Import page.")
            }
            .rise(2)
        }
    }

    private func rowTitle(_ r: StmtRow, _ name: String) -> String {
        isPdf ? DateKit.dateLabel(r.date) + " · " + name : "Row \(r.i + 1) · " + name
    }

    private func lookRow(_ L: Ledger, _ i: Int, first: Bool) -> some View {
        let p = plan[i]
        let reason = p.note.isEmpty ? "Needs a category" : p.note
        return ListRow(title: rowTitle(p.row, p.name), sub: reason, first: first, trailing: {
            lookAction(L, i)
        })
    }

    @ViewBuilder
    private func lookAction(_ L: Ledger, _ i: Int) -> some View {
        let p = plan[i]
        if p.on && !p.ready {
            categoryMenu(L, label: "Pick a category", on: false) { id in pickCategory(i, id) }
        } else if p.status == .dupe {
            fixButton("Keep both", on: p.on) { keepBoth(i) }
        } else if p.kind == .transfer {
            fixButton("Mark as move", on: p.on) { plan[i].on.toggle() }
        } else if p.status == .transfer {
            moveInMenu(L, i)
        } else if p.kind == .expense {
            categoryMenu(L, label: p.cat.map { L.categoryName($0) } ?? "Pick a category", on: p.on) { id in pickCategory(i, id) }
        } else {
            fixButton("Add it", on: p.on) { plan[i].on.toggle() }
        }
    }

    /// A row's fix (".gg" 36pt, 13pt, 12pt sides); lit once it's done.
    private func fixButton(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { ImportChipFace(text: label, on: on) }
            .buttonStyle(PressStyle(scale: 0.94))
            .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func categoryMenu(_ L: Ledger, label: String, on: Bool, pick: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(L.rows) { r in Button(r.name) { pick(r.id) } }
            Button("Other") { pick("other") }
        } label: {
            ImportChipFace(text: label, on: on)
        }
        .accessibilityLabel("Category: \(label)")
    }

    /// Money in that looks like a move: pick the account it came from.
    private func moveInMenu(_ L: Ledger, _ i: Int) -> some View {
        Menu {
            ForEach(L.accounts.filter { $0.id != acctId }) { a in
                Button("From \(a.name)") { markMoveIn(i, from: a) }
            }
            Button("Add it as income") { plan[i].on = true }
            if plan[i].on { Button("Leave it out") { plan[i].on = false } }
        } label: {
            ImportChipFace(text: plan[i].on ? "Income" : "Mark as move", on: plan[i].on)
        }
        .accessibilityLabel("Mark as move")
    }

    private func pickCategory(_ i: Int, _ id: String) {
        plan[i].cat = id
        plan[i].catHow = "user"
        plan[i].on = true
        if plan[i].status == .needsCat { plan[i].status = .new; plan[i].note = "" }
    }

    /// Keep a likely duplicate as a second entry (it no longer pays the bill the first one paid).
    private func keepBoth(_ i: Int) {
        plan[i].on.toggle()
        if plan[i].on { plan[i].bill = nil }
    }

    private func markMoveIn(_ i: Int, from a: Account) {
        plan[i].kind = .transfer
        plan[i].from = a.id
        plan[i].to = acctId
        plan[i].cat = "transfer"
        plan[i].name = "Transfer from " + a.name
        plan[i].on = true
    }

    private func badRow(_ L: Ledger, _ b: ImportBadRow, first: Bool) -> some View {
        let title = (isPdf ? "" : "Row \(b.id + 1) · ") + b.name
        var sub = b.reason
        if let f = b.fixed {
            sub = DateKit.dateLabel(f.row.date) + " · " + ImportFormat.amount(f.row.amount, L.money.currency)
        }
        return ListRow(title: title, sub: sub, first: first, trailing: {
            badAction(L, b)
        })
    }

    @ViewBuilder
    private func badAction(_ L: Ledger, _ b: ImportBadRow) -> some View {
        if let f = b.fixed, f.on, !f.ready {
            categoryMenu(L, label: "Pick a category", on: false) { id in pickFixedCategory(b.id, id) }
        } else {
            fixButton(b.action, on: b.fixed != nil) { fixing = b }
                .accessibilityHint(b.fixed != nil ? "Fixed. Double-tap to change it" : "")
        }
    }

    private func pickFixedCategory(_ id: Int, _ cat: String) {
        guard let k = bad.firstIndex(where: { $0.id == id }), bad[k].fixed != nil else { return }
        bad[k].fixed?.cat = cat
        bad[k].fixed?.catHow = "user"
        if bad[k].fixed?.status == .needsCat {
            bad[k].fixed?.status = .new
            bad[k].fixed?.note = ""
        }
    }

    /// Adds what was fixed on "Part of a file worked"; Undo takes back the whole import.
    private func addFixed() {
        let fromPlan: [ImportRow] = lookIdx.map { plan[$0] }.filter { $0.on && $0.ready }
        let fromBad: [ImportRow] = bad.compactMap { $0.fixed }.filter { $0.on && $0.ready }
        let chosen = fromPlan + fromBad
        guard !chosen.isEmpty else { finish(); return }
        let entries = chosen.map { ImportPlanner.entry($0, acctId: acctId) }
        let u = store.importEntries(entries)
        let merged = ImportUndo(txIds: (firstUndo?.txIds ?? []) + u.txIds, bills: (firstUndo?.bills ?? []) + u.bills)
        router.imported(merged, store)
        firstUndo = merged
        addedOut.merge(ImportRecap.byCategory(entries), uniquingKeysWith: +)
        added += chosen.count
        let newest = entries.map { $0.tx.date }.max() ?? ""
        if newest > latest { latest = newest }
        finish()
    }
}

/// A chip-looking label for menus and row fixes (a `Chip` is a button, and a menu needs its
/// own label). `.gg` at 36pt / 13pt semibold / 12pt sides (Duo5StatesImportFail's fixes);
/// `chip` is the ".chip" look at the same size (Duo5MoreImport's "Pick a category"). Lit
/// (white-mint, Paper ink) when `on`.
struct ImportChipFace: View {
    var text: String
    var on: Bool
    var chip = false
    var body: some View {
        Text(text).font(.geist(13, chip || on ? .medium : .semibold)).lineLimit(1)
            .padding(.horizontal, 12).frame(minHeight: 36)
            .foregroundStyle(on ? Tok.onLit : chip ? Tok.chipText : Tok.ggText)
            .background {
                if on {
                    Capsule().fill(Tok.litGradient).shadow(color: Tok.glow.opacity(0.3), radius: 10)
                } else if chip {
                    Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1))
                } else {
                    GlowFill(kind: .glass)
                }
            }
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.25), value: on)
    }
}

/// One statement line on the review list: tick, date, editable name, amount, category,
/// who and its status.
@MainActor
private struct ImportRowView: View {
    @Binding var row: ImportRow
    var L: Ledger
    var first = false

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            tick
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(DateKit.dateLabel(row.row.date)).font(.geist(12.5)).foregroundStyle(Tok.sub)
                    Spacer(minLength: 8)
                    AmountText(text: ImportFormat.amount(row.row.amount, L.money.currency),
                               color: row.row.amount > 0 ? ImportFormat.moneyIn : Tok.text)
                }
                TextField("", text: $row.name, prompt: Text("Name").foregroundStyle(Tok.sub))
                    .font(.geist(16, .medium))
                    .foregroundStyle(Tok.text)
                    .submitLabel(.done)
                    .accessibilityLabel("Name")
                Text(row.row.desc).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(2)
                HStack(spacing: 6) {
                    kindControl
                    Menu {
                        ForEach([Who.joint, .a, .b]) { w in Button(L.name(w)) { row.who = w } }
                    } label: { pill(L.name(row.who), strong: false) }
                    .accessibilityLabel("Who: \(L.name(row.who))")
                }
                .padding(.top, 2)
                if !row.note.isEmpty {
                    Text(row.note).font(.geist(12, .medium)).foregroundStyle(badgeText)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(badgeFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { if !first { Hairline() } }
        .opacity(row.on ? 1 : 0.62)
    }

    private var tick: some View {
        let box = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Button { row.on.toggle() } label: {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                .foregroundStyle(row.on ? Tok.onLit : .clear)
                .frame(width: 26, height: 26)
                .background {
                    if row.on {
                        box.fill(Tok.litGradient)
                    } else {
                        box.strokeBorder(Tok.stroke, lineWidth: 1.5)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(row.on ? "Will be imported" : "Skipped")
        .accessibilityHint("Ticks or unticks \(row.name)")
        .accessibilityAddTraits(row.on ? .isSelected : [])
    }

    @ViewBuilder
    private var kindControl: some View {
        switch row.kind {
        case .expense:
            Menu {
                ForEach(L.rows) { r in Button(r.name) { pick(r.id) } }
                Button("Other") { pick("other") }
            } label: {
                pill(row.cat.map { L.categoryName($0) } ?? "Pick a category", strong: row.cat == nil)
            }
            .accessibilityLabel("Category: \(row.cat.map { L.categoryName($0) } ?? "none")")
        case .income:
            pill("Income", strong: false)
        case .transfer:
            pill(L.accountName(row.from) + " → " + L.accountName(row.to), strong: false)
        }
    }

    private func pill(_ text: String, strong: Bool) -> some View {
        Text(text).font(.geist(13, .medium)).lineLimit(1)
            .padding(.horizontal, 12).frame(height: 34)
            .foregroundStyle(strong ? Tok.hot : Tok.text)
            .background(Capsule().fill(strong ? Tok.hot.opacity(0.12) : Tok.field))
            .overlay(Capsule().strokeBorder(strong ? Tok.hot.opacity(0.6) : Tok.fieldBorder, lineWidth: 1))
            .padding(.vertical, 5)
            .contentShape(Rectangle())
    }

    private func pick(_ id: String) {
        row.cat = id
        row.catHow = "user"
        if row.status == .needsCat { row.status = .new; row.note = "" }
    }

    private var badgeFill: Color {
        switch row.status {
        case .needsCat: return Tok.hot.opacity(0.12)
        case .imported, .dupe: return Tok.line
        case .bill, .loan: return Tok.cap.opacity(0.16)
        case .transfer, .cardPayment: return Tok.field
        case .income, .salary, .refund: return ImportFormat.moneyIn.opacity(0.12)
        case .new: return .clear
        }
    }

    private var badgeText: Color {
        switch row.status {
        case .needsCat: return Tok.hot
        case .income, .salary, .refund, .bill, .loan: return ImportFormat.moneyIn
        default: return Tok.sub2
        }
    }
}

/// Fix one row the reader couldn't use: pick its date, or type its amount.
@MainActor
private struct ImportFixSheet: View {
    var bad: ImportBadRow
    var currency: String
    var onFix: (String, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var amount = ""
    @State private var out = true
    @State private var loaded = false

    private var canUse: Bool {
        switch bad.problem {
        case .date: return (bad.amount ?? 0) != 0
        case .amount: return (parseAmount(amount) ?? 0) > 0
        }
    }

    var body: some View {
        FitSheet {
            Cap(bad.action)
            Text(bad.name).font(.geist(24, .semibold)).tracking(em: -0.02, size: 24).foregroundStyle(Tok.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
            Text(bad.raw).font(.geist(12.5)).foregroundStyle(Tok.sub).lineLimit(3).padding(.top, 6)
            switch bad.problem {
            case .date:
                if let a = bad.amount {
                    Text(ImportFormat.amount(a, currency)).font(.geist(15, .medium)).foregroundStyle(a > 0 ? ImportFormat.moneyIn : Tok.text)
                        .padding(.top, 8)
                }
                DatePicker("Date", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Tok.cap)
                    .padding(.top, 8)
            case .amount:
                if let d = bad.date {
                    Text(DateKit.dateLabel(d)).font(.geist(15, .medium)).foregroundStyle(Tok.text).padding(.top, 8)
                }
                SheetField(placeholder: "Amount (\(currency))", text: $amount, keyboard: .decimalPad).padding(.top, 12)
                HStack(spacing: 8) {
                    Chip("Money out", on: out) { out = true }
                    Chip("Money in", on: !out) { out = false }
                }
                .padding(.top, 10)
            }
            GlowButton(bad.problem == .date ? "Use this date" : "Use this amount", kind: .primary, full: true) { use() }
                .disabled(!canUse)
                .padding(.top, 16)
        }
        .onAppear(perform: prefill)
    }

    private func prefill() {
        guard !loaded else { return }
        loaded = true
        if let f = bad.fixed {
            date = DateKit.date(f.row.date)
            amount = String(format: "%.2f", abs(f.row.amount))
            out = f.row.amount < 0
        }
    }

    private func use() {
        switch bad.problem {
        case .date:
            onFix(DateKit.iso(date), bad.amount ?? 0)
        case .amount:
            let v = abs(parseAmount(amount) ?? 0)
            onFix(bad.date ?? DateKit.iso(Date()), out ? -v : v)
        }
        dismiss()
    }
}

/// The password for a locked PDF statement. Checked here, so a wrong one stays on the sheet.
private struct PasswordSheet: View {
    var data: Data
    @Binding var password: String
    var onUnlock: () -> Void
    @State private var wrong = false
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        FitSheet {
            Cap("Password-protected PDF")
            Text("Enter the statement’s password").font(.geist(24, .semibold)).tracking(em: -0.02, size: 24)
                .foregroundStyle(Tok.text).padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Banks often use part of your date of birth, card or account number. It’s only used to open the file on this phone.")
                .font(.geist(13.5)).foregroundStyle(Tok.sub).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            SecureField("", text: $password, prompt: Text("Password").foregroundStyle(Tok.sub))
                .font(.geist(17, .medium))
                .foregroundStyle(Tok.text)
                .textContentType(.password)
                .focused($focused)
                .submitLabel(.go)
                .onSubmit { tryUnlock() }
                .onChange(of: password) { _, _ in wrong = false }
                .padding(.horizontal, 16).frame(height: 52)
                .background(shape.fill(Tok.field))
                .overlay(shape.strokeBorder(focused ? Tok.cap : Tok.fieldBorder, lineWidth: focused ? 2 : 1))
                .padding(.top, 14)
                .accessibilityLabel("Password")
            Text(wrong ? "That password didn’t open it. Try again." : " ")
                .font(.geist(13, .semibold)).foregroundStyle(Tok.hot).padding(.top, 8)
            GlowButton("Open statement", kind: .primary, full: true) { tryUnlock() }
                .disabled(password.isEmpty)
                .padding(.top, 4)
        }
        .onAppear { focused = true }
    }

    private func tryUnlock() {
        guard !password.isEmpty else { return }
        if StmtPDF.opens(data, password: password) { onUnlock() } else { wrong = true }
    }
}
