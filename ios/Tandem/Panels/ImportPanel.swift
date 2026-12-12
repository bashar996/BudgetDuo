import SwiftUI
import UniformTypeIdentifiers

/// Statement import (the Electron app's ImportPanel, on the shared Import/ rules): choose or
/// drop a CSV, Excel or PDF file → its password if it has one → which account → the columns
/// (picked automatically, changeable, with a preview, the money in / out choice and the date
/// order) → the review (tick, date, name, category, who, amount, status; All / New /
/// Duplicates / Needs category; set a category for everything ticked) with rows that need a
/// look listed with a fix each → Import n entries, with Undo. Auto-sort and skip duplicates
/// are on by default. A wide panel: the review needs the room.
@MainActor
struct ImportPanel: View {
    var acct: String?

    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router

    private enum Filter: CaseIterable { case all, new, dupes, needs }
    private enum Fix { case columns, order, tick(Int), category(Int) }
    private struct Problem: Identifiable {
        let id: String
        let title: String
        let why: String
        let fix: Fix
        let label: String
    }

    @State private var file: MacStatementFile? = nil
    @State private var loaded: StmtLoaded? = nil
    @State private var reading = false
    @State private var failure = ""
    @State private var needPassword = false
    @State private var wrongPassword = false
    @State private var password = ""
    @State private var acctId = ""
    @State private var mapping = StmtMapping()
    @State private var shape = ""
    @State private var pdfRows: [StmtRawRow] = []
    @State private var raw: [StmtRawRow] = []
    @State private var rows: [StmtRow] = []
    @State private var posOut = false
    @State private var plan: [ImportRow] = []
    /// The plan as the rules made it (to put auto-sorted categories back).
    @State private var base: [ImportRow] = []
    @State private var filter: Filter = .all
    @State private var showCols = false
    @State private var autoSort = true
    @State private var skipDupes = true
    @State private var picking = false
    @State private var error = ""
    @State private var started = false
    @State private var hideProblems = false

    var body: some View {
        if let L = store.ledger() {
            panel(L)
                .onAppear { start(L) }
                .onChange(of: MacImportInbox.shared.pending?.id) { _, _ in takePending() }
                .fileImporter(isPresented: $picking, allowedContentTypes: MacImportInbox.types) { picked($0) }
        }
    }

    // MARK: Frame (wider than PanelFrame)

    private func panel(_ L: Ledger) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                PageTitle(cap: file?.name ?? "CSV, Excel or PDF", title: "Import a statement").frame(maxWidth: .infinity, alignment: .leading)
                RoundButton(icon: "xmark", label: "Close", size: 36) { router.close() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) { steps(L) }
                    .padding(.horizontal, 24).padding(.bottom, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            footer(L).padding(.horizontal, 24).padding(.vertical, 16)
        }
        .frame(width: 780)
        .frame(maxHeight: .infinity)
        .background { LinearGradient(colors: [Tok.sheetTop, Tok.sheetBottom], startPoint: .top, endPoint: .bottom) }
        .overlay(alignment: .leading) { Rectangle().fill(Tok.stroke).frame(width: 1) }
        .foregroundStyle(Tok.text)
    }

    @ViewBuilder
    private func steps(_ L: Ledger) -> some View {
        if file == nil {
            dropCard
            switches
        } else if reading {
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text("Reading \(file?.name ?? "the statement")…").font(.geist(14)).foregroundStyle(Tok.sub)
            }
            .glassCard()
        } else if needPassword {
            passwordCard
        } else if !failure.isEmpty {
            failedCard
        } else if loaded != nil {
            accountCard(L)
            if !acctId.isEmpty { loadedSteps(L) }
        }
    }

    @ViewBuilder
    private func loadedSteps(_ L: Ledger) -> some View {
        columnsCard(L)
        if rows.isEmpty {
            noRows.glassCard()
        } else {
            summaryCard(L)
            if !hideProblems { problemsCard(L) }
            reviewCard(L)
        }
    }

    // MARK: Choose a file

    private var dropCard: some View {
        VStack(spacing: 12) {
            IconTile(icon: "📥", size: 56)
            Text("Drop a bank statement here").font(.geist(20, .semibold))
            HStack(spacing: 6) { Tag("CSV"); Tag("Excel"); Tag("PDF") }
            Text("CSV or Excel downloads work best. Text PDFs work too (password-protected ones ask for the password). Nothing leaves this Mac until you import.")
                .font(.geist(13)).foregroundStyle(Tok.sub).multilineTextAlignment(.center)
                .frame(maxWidth: 460).fixedSize(horizontal: false, vertical: true)
            GlowButton("Choose a statement", icon: "doc", kind: .primary) { picking = true }
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .strokeBorder(Tok.stroke, style: StrokeStyle(lineWidth: 1.5, dash: [7, 5])))
    }

    private var switches: some View {
        VStack(alignment: .leading, spacing: 0) {
            SwitchRow(title: "Auto-sort into categories", sub: "Learns from what you fix", isOn: $autoSort, first: true)
            SwitchRow(title: "Skip duplicates", sub: "Same amount, date and place as an entry already in", isOn: $skipDupes)
        }
        .glassCard(padding: 16, radius: 24)
        .onChange(of: autoSort) { _, _ in applyAutoSort() }
        .onChange(of: skipDupes) { _, _ in applyDupes() }
    }

    private var passwordCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This PDF is password-protected").font(.geist(17, .semibold))
            Text(wrongPassword ? "That password didn’t open it. Try again."
                               : "Banks often protect statements with a password (your date of birth or part of your card or account number). It’s only used to open the file on this Mac.")
                .font(.geist(13)).foregroundStyle(wrongPassword ? Tok.hot : Tok.sub).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                SecureField("", text: $password, prompt: Text("Password").foregroundStyle(Tok.sub))
                    .font(.geist(15, .medium)).foregroundStyle(Tok.text)
                    .onSubmit { unlock() }
                    .glassField()
                GlowButton("Unlock", kind: .primary, compact: true) { unlock() }
                    .disabled(password.isEmpty)
            }
            Button("Choose another file") { picking = true }
                .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 40)
        }
        .glassCard()
    }

    private var failedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            IconTile(icon: "📄", size: 44)
            Text("This file couldn’t be read").font(.geist(17, .semibold))
            Text((file?.name ?? "The file") + ": " + failure + " Nothing was added, so your month is as it was.")
                .font(.geist(13)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
            Text("Statements import from CSV, Excel (.xlsx) and PDF files with text. Most banks offer a CSV or Excel download next to the PDF.")
                .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
            GlowButton("Choose another file", kind: .primary, compact: true) { picking = true }
                .padding(.top, 4)
        }
        .glassCard()
    }

    // MARK: Account

    private func pickable(_ L: Ledger) -> [Account] { L.accounts.filter { $0.type != .invest } }

    private func accountCard(_ L: Ledger) -> some View {
        let list = pickable(L)
        let isCard = L.accounts.first { $0.id == acctId }?.type == .card
        return VStack(alignment: .leading, spacing: 10) {
            Cap("Which account is this statement for?")
            if list.isEmpty {
                Text("Add the account under Accounts first, then import its statement.").font(.geist(13)).foregroundStyle(Tok.sub)
                GlowButton("Add an account", icon: "plus", compact: true) {
                    router.go(.accounts)
                    router.open(.account(nil, preset: nil))
                }
            } else {
                FlowRow(spacing: 8) {
                    ForEach(list) { a in
                        Chip(a.name + (a.last4.map { $0.isEmpty ? "" : " ·· " + $0 } ?? ""), on: acctId == a.id, compact: true) { choose(a.id) }
                    }
                }
                if !acctId.isEmpty {
                    Text(isCard
                         ? "A card statement: charges become expenses on the card; a payment to the card can be recorded as a transfer from your current account."
                         : "Money out becomes expenses and money in becomes income on this account. Nothing is saved until you import.")
                        .font(.geist(12)).foregroundStyle(Tok.sub).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .glassCard()
    }

    // MARK: Columns

    private var table: [[String]] {
        if case .table(let t)? = loaded { return t }
        return []
    }

    private func columnsSummary() -> String {
        let t = table
        if t.isEmpty { return "\(rows.count) transaction lines read from the PDF" }
        var parts: [String] = []
        parts.append(mapping.date >= 0 ? "Date: " + colLabel(mapping.date, t) : "No date column")
        if mapping.desc >= 0 { parts.append("Description: " + colLabel(mapping.desc, t)) }
        if mapping.amount >= 0 {
            parts.append("Amount: " + colLabel(mapping.amount, t))
        } else {
            let d = mapping.debit >= 0 ? colLabel(mapping.debit, t) : "—"
            let c = mapping.credit >= 0 ? colLabel(mapping.credit, t) : "—"
            parts.append("Out: " + d + ", In: " + c)
        }
        return parts.joined(separator: " · ")
    }

    private func columnsCard(_ L: Ledger) -> some View {
        let isCard = L.accounts.first { $0.id == acctId }?.type == .card
        let guess = StmtDetect.inferSign(raw, isCard: isCard)
        let t = table
        let isPdf = t.isEmpty
        let single = mapping.amount >= 0 || (mapping.debit < 0 && mapping.credit < 0)
        let showSign = guess.show && (isPdf || single)
        return VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(Motion.quick) { showCols.toggle() } } label: {
                HStack(spacing: 12) {
                    Text("Columns").font(.geist(15, .semibold))
                    Text(columnsSummary()).font(.geist(12)).foregroundStyle(Tok.sub).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showSign && !guess.sure && !showCols { Tag("Check money in / out", .warn) }
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        .rotationEffect(.degrees(showCols ? 90 : 0))
                }
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityValue(showCols ? "Open" : "Folded")
            if showCols {
                if !isPdf {
                    columnPickers(t, single: single)
                    FieldLabel("Dates")
                    HStack(spacing: 8) {
                        Chip("Day first (31/12/2026)", on: mapping.order == .dmy, compact: true) { setOrder(.dmy) }
                        Chip("Month first (12/31/2026)", on: mapping.order == .mdy, compact: true) { setOrder(.mdy) }
                    }
                }
                if showSign {
                    FieldLabel(guess.sure ? "Money in and out" : "Money in and out · couldn’t tell from the file, please check")
                    HStack(spacing: 8) {
                        Chip(isPdf ? "Plain amounts are money in" : "Money out is negative", on: !posOut, compact: true) { setSign(false) }
                        Chip(isPdf ? "Plain amounts are money out" : isCard ? "Charges are positive" : "Money out is positive", on: posOut, compact: true) { setSign(true) }
                    }
                }
                if !isPdf { previewGrid(t) }
            }
        }
        .glassCard()
    }

    @ViewBuilder
    private func columnPickers(_ t: [[String]], single: Bool) -> some View {
        let cols = min(StmtDetect.width(t), 60)
        FieldLabel("Amounts are in")
        HStack(spacing: 8) {
            Chip("One amount column", on: single, compact: true) {
                update { m in
                    if m.amount < 0 { m.amount = m.debit >= 0 ? m.debit : max(0, m.credit) }
                    m.debit = -1; m.credit = -1
                }
            }
            Chip("Money out + money in", on: !single, compact: true) {
                update { m in
                    if m.debit < 0 && m.credit < 0 { m.debit = max(0, m.amount); m.credit = min(cols - 1, max(0, m.amount) + 1) }
                    m.amount = -1
                }
            }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 10) {
            picker("Date", mapping.date, optional: false, t, cols: cols) { c in update { $0.date = c } }
            picker("Description", mapping.desc, optional: true, t, cols: cols) { c in update { $0.desc = c } }
            if single {
                picker("Amount", mapping.amount, optional: false, t, cols: cols) { c in update { $0.amount = c } }
            } else {
                picker("Money out (debit)", mapping.debit, optional: true, t, cols: cols) { c in update { $0.debit = c } }
                picker("Money in (credit)", mapping.credit, optional: true, t, cols: cols) { c in update { $0.credit = c } }
            }
            picker("Balance", mapping.balance, optional: true, t, cols: cols) { c in update { $0.balance = c } }
        }
    }

    private func picker(_ title: String, _ value: Int, optional: Bool, _ t: [[String]], cols: Int,
                        set: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(title)
            Menu {
                if optional { Button("None") { set(-1) } }
                ForEach(0..<cols, id: \.self) { c in Button(colLabel(c, t)) { set(c) } }
            } label: {
                HStack(spacing: 6) {
                    Text(value >= 0 ? colLabel(value, t) : "None").font(.geist(13, .medium)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(Tok.text)
                .glassField()
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .accessibilityLabel("\(title) column")
            .accessibilityValue(value >= 0 ? colLabel(value, t) : "None")
        }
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

    private func letter(_ c: Int) -> String {
        var n = c + 1
        var s = ""
        while n > 0 {
            let r = (n - 1) % 26
            s = String(Character(Unicode.Scalar(UInt8(65 + r)))) + s
            n = (n - 1) / 26
        }
        return s
    }

    private func headerText(_ c: Int, _ t: [[String]]) -> String {
        guard mapping.header >= 0, mapping.header < t.count else { return "" }
        return StmtDetect.cell(t[mapping.header], c)
    }

    private func colLabel(_ c: Int, _ t: [[String]]) -> String {
        let h = headerText(c, t)
        if !h.isEmpty { return letter(c) + " · " + h }
        let sample: String = t.dropFirst(max(0, mapping.header + 1)).prefix(30).map { StmtDetect.cell($0, c) }.first { !$0.isEmpty } ?? ""
        return sample.isEmpty ? "Column " + letter(c) : letter(c) + " · " + String(sample.prefix(18))
    }

    /// The first rows of the file, the columns in use lit.
    private func previewGrid(_ t: [[String]]) -> some View {
        let cols = min(StmtDetect.width(t), 12)
        let sample: [[String]] = Array(t.dropFirst(max(0, mapping.header + 1)).prefix(6))
        return ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { c in
                        let r = role(c)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(letter(c) + (r.map { " · " + $0 } ?? "")).font(.geist(11, .semibold)).lineLimit(1)
                                .foregroundStyle(r == nil ? Tok.sub : Tok.cap)
                            Text(headerText(c, t)).font(.geist(11)).foregroundStyle(Tok.sub).lineLimit(1)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .frame(width: 128, alignment: .leading)
                        .background(r == nil ? Color.clear : Tok.cap.opacity(0.1))
                    }
                }
                ForEach(Array(sample.enumerated()), id: \.offset) { pair in
                    HStack(spacing: 0) {
                        ForEach(0..<cols, id: \.self) { c in
                            Text(StmtDetect.cell(pair.element, c)).font(.geist(12)).lineLimit(1)
                                .foregroundStyle(role(c) == nil ? Tok.sub : Tok.text)
                                .padding(.horizontal, 8).frame(width: 128, height: 30, alignment: .leading)
                        }
                    }
                    .overlay(alignment: .top) { Hairline() }
                }
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Tok.field))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .accessibilityHidden(true)
    }

    private var noRows: some View {
        let isPdf = table.isEmpty
        return Text(isPdf
                    ? "No transactions found in this PDF. It may be a scanned image or an unusual layout; the CSV or Excel download from your bank will work better."
                    : "No rows with a date and an amount. Check the columns above.")
            .font(.geist(14)).foregroundStyle(Tok.sub2).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Summary and switches

    private func summaryCard(_ L: Ledger) -> some View {
        let fresh = plan.filter { !$0.isDuplicate }.count
        let dupes = plan.count - fresh
        let needs = plan.filter { !$0.isDuplicate && $0.kind == .expense && $0.cat == nil }.count
        let sorted = plan.filter { !$0.isDuplicate && $0.cat != nil }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(fresh) new").font(.geist(26, .semibold)).tracking(em: -0.02, size: 26)
                Text("of \(plan.count) lines · " + L.accountName(acctId)).font(.geist(14)).foregroundStyle(Tok.sub)
            }
            HStack(spacing: 8) {
                Tag("\(sorted) sorted", .ok)
                Tag("\(dupes) already in Tandem")
                if needs > 0 { Tag("\(needs) need\(needs == 1 ? "s" : "") a category", .warn) }
            }
            VStack(alignment: .leading, spacing: 0) {
                SwitchRow(title: "Auto-sort into categories", sub: "Learns from what you fix", isOn: $autoSort, first: true)
                SwitchRow(title: "Skip duplicates", sub: "Same amount, date and place as an entry already in", isOn: $skipDupes)
            }
            .onChange(of: autoSort) { _, _ in applyAutoSort() }
            .onChange(of: skipDupes) { _, _ in applyDupes() }
        }
        .glassCard()
    }

    // MARK: Rows that need a look

    private func problems(_ L: Ledger) -> [Problem] {
        var out: [Problem] = []
        // Lines of the file that didn't become a row.
        let t = table
        if !t.isEmpty {
            let used = Set(raw.map(\.i))
            let from = max(0, mapping.header + 1)
            if from < t.count {
                for i in from..<t.count where !used.contains(i) {
                    guard let p = skippedProblem(t[i], index: i) else { continue }
                    out.append(p)
                    if out.count >= 40 { break }
                }
            }
        }
        for (i, r) in plan.enumerated() {
            let title = rowTitle(r)
            if r.on && !r.ready {
                out.append(Problem(id: "c\(i)", title: title, why: "Needs a category before it can be imported", fix: .category(i), label: "Pick a category"))
            } else if !r.on && r.status == .dupe {
                out.append(Problem(id: "d\(i)", title: title, why: r.note, fix: .tick(i), label: "Keep both"))
            } else if !r.on && (r.status == .transfer || r.status == .cardPayment) {
                out.append(Problem(id: "t\(i)", title: title, why: r.note, fix: .tick(i), label: r.kind == .transfer ? "Import as a move" : "Import it anyway"))
            }
        }
        return out
    }

    private func rowTitle(_ r: ImportRow) -> String {
        let n: Int = r.row.i + 1
        return (table.isEmpty ? "Line \(n)" : "Row \(n)") + " · " + r.name
    }

    private func skippedProblem(_ r: [String], index i: Int) -> Problem? {
        let filled = r.filter { !$0.jsTrim.isEmpty }
        if filled.count < 2 { return nil }
        if StmtDetect.noiseRow.test(filled.joined(separator: " ")) { return nil }
        let dateCol = mapping.date >= 0 ? mapping.date : mapping.vdate
        let dateCell = StmtDetect.cell(r, dateCol)
        let desc = StmtDetect.cell(r, mapping.desc)
        let title = "Row \(i + 1)" + (desc.isEmpty ? "" : " · " + String(desc.prefix(40)))
        if dateCell.isEmpty {
            return Problem(id: "s\(i)", title: title, why: "No date in the date column", fix: .columns, label: "Match the columns")
        }
        if StmtDates.parse(dateCell, mapping.order) == nil {
            return Problem(id: "s\(i)", title: title, why: "Date reads " + dateCell, fix: .order, label: "Switch the date order")
        }
        if mapping.amount >= 0 {
            let cell = StmtDetect.cell(r, mapping.amount)
            if cell.isEmpty { return Problem(id: "s\(i)", title: title, why: "Amount is blank", fix: .columns, label: "Match the columns") }
            guard let a = StmtAmounts.parse(cell) else {
                return Problem(id: "s\(i)", title: title, why: "Amount reads " + cell, fix: .columns, label: "Match the columns")
            }
            if a.value == 0 { return nil }
        } else {
            let d = StmtDetect.cell(r, mapping.debit), c = StmtDetect.cell(r, mapping.credit)
            if d.isEmpty && c.isEmpty { return Problem(id: "s\(i)", title: title, why: "Amount is blank", fix: .columns, label: "Match the columns") }
            return nil
        }
        return nil
    }

    @ViewBuilder
    private func problemsCard(_ L: Ledger) -> some View {
        let list = problems(L)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Cap("\(list.count) \(list.count == 1 ? "row needs" : "rows need") a look", color: Tok.hot)
                    Spacer(minLength: 8)
                    Button("Skip these") { skipProblems() }
                        .buttonStyle(.plain).font(.geist(13, .medium)).foregroundStyle(Tok.cap).frame(minHeight: 36)
                }
                Text("The rest are ready. Fix these, or skip them and they stay out of Tandem.")
                    .font(.geist(12)).foregroundStyle(Tok.sub).padding(.bottom, 4)
                ForEach(Array(list.prefix(12).enumerated()), id: \.element.id) { pair in
                    problemRow(L, pair.element, first: pair.offset == 0)
                }
                if list.count > 12 {
                    Text("and \(list.count - 12) more").font(.geist(12)).foregroundStyle(Tok.sub).padding(.top, 6)
                }
            }
            .glassCard()
        }
    }

    @ViewBuilder
    private func problemRow(_ L: Ledger, _ p: Problem, first: Bool) -> some View {
        switch p.fix {
        case .category(let i):
            ListRow(title: p.title, sub: p.why, first: first, trailing: {
                Menu {
                    ForEach(L.rows) { r in Button(r.name) { setCategory(i, r.id) } }
                    Button("Other") { setCategory(i, "other") }
                } label: {
                    Text(p.label).font(.geist(13, .medium)).foregroundStyle(Tok.text)
                        .padding(.horizontal, 14).frame(minHeight: 36)
                        .background(Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1)))
                        .contentShape(Capsule())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
            })
        default:
            ListRow(title: p.title, sub: p.why, first: first, trailing: {
                GlowButton(p.label, compact: true) { run(p.fix) }
            })
        }
    }

    private func run(_ fix: Fix) {
        switch fix {
        case .columns: withAnimation(Motion.quick) { showCols = true }
        case .order: setOrder(mapping.order == .dmy ? .mdy : .dmy)
        case .tick(let i): if i < plan.count { plan[i].on = true }
        case .category: break
        }
    }

    private func skipProblems() {
        for i in plan.indices where plan[i].on && !plan[i].ready { plan[i].on = false }
        hideProblems = true
    }

    // MARK: Review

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

    private func reviewCard(_ L: Ledger) -> some View {
        let shown: [Int] = plan.indices.filter { matches(plan[$0], filter) }
        let allOn = !shown.isEmpty && shown.allSatisfy { plan[$0].on }
        let tickedExp = shown.filter { plan[$0].on && plan[$0].kind == .expense && plan[$0].status != .bill && plan[$0].status != .loan }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases, id: \.self) { f in
                    let n = plan.filter { matches($0, f) }.count
                    Chip("\(filterLabel(f)) · \(n)", on: filter == f, compact: true) { filter = f }
                }
                Spacer(minLength: 8)
                Menu {
                    ForEach(L.rows) { r in Button(r.name) { setCategory(tickedExp, r.id) } }
                    Button("Other (no category)") { setCategory(tickedExp, "other") }
                } label: {
                    Text("Set category for ticked (\(tickedExp.count))").font(.geist(13, .medium)).foregroundStyle(Tok.text)
                        .padding(.horizontal, 14).frame(minHeight: 38)
                        .background(Capsule().fill(Tok.glassGradient).overlay(Capsule().strokeBorder(Tok.stroke, lineWidth: 1)))
                        .contentShape(Capsule())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(tickedExp.isEmpty)
            }
            HStack(spacing: 10) {
                ImportCheck(on: allOn, label: allOn ? "Untick all shown" : "Tick all shown") {
                    for i in shown { plan[i].on = !allOn }
                }
                Text("Date").frame(width: 54, alignment: .leading)
                Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                Text("Category").frame(width: 170, alignment: .leading)
                Text("Who").frame(width: 30)
                Text("Amount").frame(width: 112, alignment: .trailing)
            }
            .font(.geist(12)).foregroundStyle(Tok.sub)
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(shown, id: \.self) { i in
                    ImportReviewRow(row: $plan[i], ledger: L)
                }
            }
            if shown.isEmpty {
                Text("Nothing in this filter.").font(.geist(13)).foregroundStyle(Tok.sub).padding(.vertical, 10)
            }
        }
        .glassCard()
    }

    private func setCategory(_ i: Int, _ id: String) { setCategory([i], id) }

    /// Sets the category of the given rows (not bill or loan matches: theirs comes from the bill or loan).
    private func setCategory(_ list: [Int], _ id: String) {
        for i in list where i < plan.count && plan[i].kind == .expense && plan[i].status != .bill && plan[i].status != .loan {
            plan[i].cat = id
            plan[i].catHow = "user"
            if plan[i].status == .needsCat { plan[i].status = .new; plan[i].note = "" }
        }
    }

    // MARK: Footer

    private func footer(_ L: Ledger) -> some View {
        let ready = plan.filter { $0.on && $0.ready }.count
        let blocked = plan.filter { $0.on && !$0.ready }.count
        let hint: String = !error.isEmpty ? error
            : blocked > 0 ? "\(blocked) ticked \(blocked == 1 ? "row needs" : "rows need") a category: pick one, or it’s left out." : ""
        return VStack(alignment: .leading, spacing: 10) {
            if !hint.isEmpty {
                Text(hint).font(.geist(13, .medium)).foregroundStyle(Tok.hot).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                if file != nil {
                    GlowButton("Choose another file", compact: true) { picking = true }
                }
                Spacer(minLength: 0)
                if !plan.isEmpty {
                    GlowButton(ready == 0 ? "Nothing ticked to import" : "Import \(ready) \(ready == 1 ? "entry" : "entries")", kind: .primary) {
                        runImport(L)
                    }
                    .disabled(ready == 0)
                    .keyboardShortcut(.return, modifiers: .command)
                }
            }
        }
    }

    // MARK: Loading

    private func start(_ L: Ledger) {
        guard !started else { return }
        started = true
        let list = pickable(L)
        if let a = acct, list.contains(where: { $0.id == a }) {
            acctId = a
        } else if list.count == 1 {
            acctId = list[0].id
        }
        takePending()
    }

    private func takePending() {
        guard let f = MacImportInbox.shared.pending else { return }
        MacImportInbox.shared.pending = nil
        take(f)
    }

    private func picked(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let e):
            if (e as? CocoaError)?.code != .userCancelled { error = e.localizedDescription }
        case .success(let url):
            switch MacImportInbox.read(url) {
            case .success(let f): take(f)
            case .failure(let e): error = e.text
            }
        }
    }

    private func take(_ f: MacStatementFile) {
        file = f
        loaded = nil; failure = ""; error = ""; needPassword = false; wrongPassword = false; password = ""
        mapping = StmtMapping(); shape = ""; pdfRows = []; raw = []; rows = []; plan = []; base = []
        filter = .all; showCols = false; hideProblems = false
        read()
    }

    private func read() {
        guard let f = file else { return }
        reading = true
        let data = f.data, name = f.name
        let pw: String? = password.isEmpty ? nil : password
        Task { @MainActor in
            let result = await Task.detached(priority: .userInitiated) { () -> Result<StmtLoaded, StmtFileError> in
                do {
                    return .success(try StmtFile.load(data, name: name, password: pw))
                } catch let e as StmtFileError {
                    return .failure(e)
                } catch {
                    return .failure(.message("This file couldn’t be read (\(error.localizedDescription))."))
                }
            }.value
            guard file?.id == f.id else { return }
            reading = false
            switch result {
            case .success(let l):
                loaded = l
                needPassword = false
                guessAccount(l)
                if !acctId.isEmpty { prepare() }
            case .failure(.needPassword(let wrong)):
                needPassword = true
                wrongPassword = wrong
            case .failure(.message(let m)):
                failure = m
            }
        }
    }

    private func unlock() {
        guard !password.isEmpty, let f = file else { return }
        if StmtPDF.opens(f.data, password: password) {
            needPassword = false
            read()
        } else {
            wrongPassword = true
        }
    }

    /// Picks the account whose last four digits show near the top of the statement.
    private func guessAccount(_ l: StmtLoaded) {
        guard acctId.isEmpty, let L = store.ledger() else { return }
        let text: String
        switch l {
        case .pdf(let lines): text = lines.prefix(60).joined(separator: " ")
        case .table(let t): text = t.prefix(30).map { $0.joined(separator: " ") }.joined(separator: " ")
        }
        let hit = pickable(L).first { a in
            guard let l4 = a.last4, !l4.isEmpty else { return false }
            return RX("(^|[^0-9])" + NSRegularExpression.escapedPattern(for: l4) + "($|[^0-9])").test(text)
        }
        if let hit { acctId = hit.id }
    }

    private func choose(_ id: String) {
        guard id != acctId else { return }
        acctId = id
        if loaded != nil { prepare() }
    }

    private var isCard: Bool { store.accounts.first { $0.id == acctId }?.type == .card }

    /// Detects the columns (or reads the PDF lines) for the chosen account, then applies what
    /// was remembered for this account and file shape.
    private func prepare() {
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
        case .pdf(let lines)?:
            let r = StmtPDF.rows(lines, isCard: isCard)
            pdfRows = r.rows
            shape = "pdf"
            var m = StmtMapping()
            m.order = r.order
            mapping = m
            posOut = StmtDetect.inferSign(r.rows, isCard: isCard).posOut
            if let saved = ImportMemory.load(acct: acctId, shape: shape) { posOut = saved.posOut }
        case nil:
            return
        }
        rebuild()
    }

    /// Rows → plan, then the switches.
    private func rebuild() {
        guard let L = store.ledger() else { return }
        var r: [StmtRawRow]
        switch loaded {
        case .table(let t)?:
            r = StmtDetect.rawRows(t, mapping)
            StmtDetect.prepare(&r, isCard: isCard)
        case .pdf?:
            r = pdfRows
        case nil:
            r = []
        }
        raw = r
        rows = StmtDetect.finalize(r, posOut: posOut)
        if rows.isEmpty || acctId.isEmpty {
            plan = []; base = []
            if loaded != nil && !acctId.isEmpty { showCols = true }
            return
        }
        let ids = StmtDedupe.importIds(acct: acctId, rows: rows)
        let made = ImportPlanner.plan(rows, ids: ids, acctId: acctId, L: L)
        base = made
        plan = made
        hideProblems = false
        if !autoSort { applyAutoSort() }
        if !skipDupes { applyDupes() }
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
        rebuild()
    }

    private func setSign(_ v: Bool) {
        posOut = v
        mapping.posOut = v
        rebuild()
    }

    private func setOrder(_ o: DateOrder) {
        guard case .table? = loaded else { return }
        mapping.order = o
        rebuild()
    }

    /// Auto-sort off: new expense lines wait for a category; on: the rules' categories come back
    /// (except where you picked one).
    private func applyAutoSort() {
        guard base.count == plan.count else { return }
        for i in plan.indices where plan[i].catHow != "user" && base[i].kind == .expense && base[i].status == .new {
            if autoSort {
                plan[i].cat = base[i].cat; plan[i].catHow = base[i].catHow
                plan[i].status = base[i].status; plan[i].note = base[i].note
            } else {
                plan[i].cat = nil; plan[i].catHow = nil
                plan[i].status = .needsCat; plan[i].note = "Needs a category"
            }
        }
    }

    /// Skip duplicates off: lines already in Tandem are ticked too.
    private func applyDupes() {
        guard base.count == plan.count else { return }
        for i in plan.indices where base[i].isDuplicate { plan[i].on = !skipDupes }
    }

    // MARK: Import

    private func runImport(_ L: Ledger) {
        let chosen = plan.filter { $0.on && $0.ready }
        guard !chosen.isEmpty, !acctId.isEmpty else {
            error = plan.contains { $0.on } ? "Pick a category for the ticked rows first." : "Tick at least one row to import."
            return
        }
        let entries = chosen.map { ImportPlanner.entry($0, acctId: acctId) }
        let undo = store.importEntries(entries)
        var m = mapping
        m.posOut = posOut
        ImportMemory.save(m, acct: acctId, shape: shape)
        // Activity shows that account and the budget month of the latest line.
        let latest: String = entries.map { $0.tx.date }.max() ?? L.todayIso
        let key = Period.key(latest, start: L.cycleStart)
        let activity = MacActivityState.shared
        activity.reset()
        activity.month = key >= L.ym ? nil : key
        router.panelBack = nil
        router.panel = nil
        router.go(.activity)
        router.activityAccount = acctId
        router.imported(undo)
    }
}

/// The tick box on the review list.
private struct ImportCheck: View {
    var on: Bool
    var label: String
    var toggle: () -> Void
    var body: some View {
        Button(action: toggle) {
            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                .foregroundStyle(on ? Tok.onLit : Color.clear)
                .frame(width: 22, height: 22)
                .background {
                    let s = RoundedRectangle(cornerRadius: 7, style: .continuous)
                    if on {
                        s.fill(Tok.litGradient)
                    } else {
                        s.strokeBorder(Tok.stroke, lineWidth: 1.5)
                    }
                }
                .frame(width: 28, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One statement line on the review list: tick, date, editable name with its status and the
/// bank's text, category, who (click to change) and amount.
@MainActor
private struct ImportReviewRow: View {
    @Binding var row: ImportRow
    var ledger: Ledger

    var body: some View {
        let L = ledger
        let isIn = row.row.amount > 0
        return HStack(alignment: .center, spacing: 10) {
            ImportCheck(on: row.on, label: (row.on ? "Untick " : "Tick ") + row.name) { row.on.toggle() }
            Text(Period.dayMonth(row.row.date)).font(.geist(13)).foregroundStyle(Tok.sub)
                .frame(width: 54, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                TextField("", text: $row.name, prompt: Text("Name").foregroundStyle(Tok.dim))
                    .font(.geist(14, .medium)).foregroundStyle(Tok.text)
                    .accessibilityLabel("Name")
                HStack(spacing: 6) {
                    badge
                    Text(row.row.desc).font(.geist(11)).foregroundStyle(Tok.sub).lineLimit(1)
                        .help(row.row.raw)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            category(L).frame(width: 170, alignment: .leading)
            whoButton(L).frame(width: 30)
            Text((isIn ? "+" : "") + L.money.f(abs(row.row.amount)))
                .font(.geist(14, .medium)).foregroundStyle(isIn ? Tok.cap : Tok.text)
                .lineLimit(1).frame(width: 112, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .overlay(alignment: .top) { Hairline() }
        .opacity(row.on ? 1 : 0.55)
        .macHover(radius: 12, inset: 6)
    }

    @ViewBuilder private var badge: some View {
        let missing = row.kind == .expense && row.cat == nil
        if missing {
            Tag("Needs a category", .warn)
        } else if row.status == .new {
            if row.catHow == "history" { Tag("Like before") }
        } else if !row.note.isEmpty {
            Tag(row.note, badgeKind).help(row.note)
        }
    }

    private var badgeKind: Tag.Kind {
        switch row.status {
        case .needsCat: return .warn
        case .bill, .loan, .income, .salary, .refund: return .ok
        default: return .plain
        }
    }

    @ViewBuilder private func category(_ L: Ledger) -> some View {
        switch row.kind {
        case .expense:
            let missing = row.cat == nil
            let name: String = row.cat.map { L.categoryName($0) } ?? "Pick a category"
            Menu {
                ForEach(L.rows) { r in Button(r.name) { pick(r.id) } }
                Button("Other (no category)") { pick("other") }
            } label: {
                HStack(spacing: 6) {
                    Text(name).font(.geist(13, .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(missing ? Tok.hot : Tok.text)
                .padding(.horizontal, 12).frame(height: 34)
                .background(Capsule().fill(Tok.field).overlay(Capsule().strokeBorder(missing ? Tok.hot.opacity(0.6) : Tok.fieldBorder, lineWidth: 1)))
                .contentShape(Capsule())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .disabled(row.status == .bill || row.status == .loan)
            .accessibilityLabel("Category: " + name)
        case .income:
            Text("Income").font(.geist(13)).foregroundStyle(Tok.sub).padding(.leading, 12)
        case .transfer:
            Text(L.accountName(row.from) + " → " + L.accountName(row.to)).font(.geist(12)).foregroundStyle(Tok.sub)
                .lineLimit(1).padding(.leading, 12)
        }
    }

    @ViewBuilder private func whoButton(_ L: Ledger) -> some View {
        if row.kind != .transfer {
            let name = L.name(row.who)
            Button {
                row.who = row.who == .joint ? .a : row.who == .a ? .b : .joint
            } label: {
                Text(String(name.first ?? "?").uppercased()).font(.geist(11, .semibold)).foregroundStyle(Tok.text)
                    .frame(width: 26, height: 26)
                    .overlay(Circle().strokeBorder(Tok.person(row.who), lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(.press)
            .help(name + " · click to change")
            .accessibilityLabel("Who: " + name)
        }
    }

    private func pick(_ id: String) {
        row.cat = id
        row.catHow = "user"
        if row.status == .needsCat { row.status = .new; row.note = "" }
    }
}
