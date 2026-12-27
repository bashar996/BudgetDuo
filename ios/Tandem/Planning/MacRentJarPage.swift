import SwiftUI

/// Budget › Rent jar (board MacRent): your own rent only (your parents' rent has its own page).
/// Numbers: `RentJar.state` (Model/RentJar.swift): one cheque every few months on the cheque
/// day, a share of it going into the jar once a month on payday or a day of its own.
/// - Left: the lease's cheques (the last one cleared, the next lit, two later), the big jar with
///   a dashed line for each share (warm with "Should be here" when behind), and the months
///   feeding the next cheque beside it, newest on top (right-click one that's in to take it back
///   out, with Undo).
/// - Right: the next cheque (the cheque paper: its date, which of the year's cheques it is, the
///   amount); what's still to go with when the next share goes in, and Hold to add the oldest
///   month missed (else today's, else the next one; Return works too; Undo after); Save (on
///   payday or a day you pick) and Pay (the day, every N months, the cheque), each written at
///   once; the way to Parents' rent.
/// - The cheque amount and the full set-up open in the side panel (`MacRentSetupPanel`). Not set
///   up: Set up the rent jar, in the side panel.
@MainActor
struct MacRentJarPage: View {
    @Environment(HouseholdStore.self) private var store
    @Environment(MacRouter.self) private var router
    @State private var undo: MacBKUndo?

    var body: some View {
        if let L = store.ledger() {
            let jar: RentJarState? = RentJar.state(L.household, today: L.todayIso)
            let behind: Bool = (jar?.behind ?? 0) > 0
            MacScreen(glow: behind ? PageGlow.rentBehind : PageGlow.rentOnTrack, minHeight: 600) {
                if let j = jar { statusPill(j) }
            } content: {
                MacBKNarrow { narrow in
                    page(L, jar, narrow: narrow)
                }
            }
        }
    }

    @ViewBuilder
    private func page(_ L: Ledger, _ jar: RentJarState?, narrow: Bool) -> some View {
        let cols: [MacCol] = narrow ? [.fixed(260), .flex(1, min: 420)] : [.flex(1, min: 300), .flex(1.32, min: 420)]
        MacColumns(cols, spacing: narrow ? 14 : 20) {
            if let j = jar {
                VStack(spacing: 16) {
                    leaseRow(L, j).rise(0)
                    HStack(alignment: .top, spacing: narrow ? 12 : 16) {
                        jarView(L, j)
                        monthsList(L, j)
                            .frame(width: narrow ? 92 : 112)
                    }
                    .frame(maxHeight: .infinity)
                    .rise(1)
                }
                VStack(spacing: 14) {
                    HStack(spacing: 14) {
                        chequeCard(L, j)
                        toGoCard(L, j)
                    }
                    .frame(minHeight: 200, maxHeight: .infinity)
                    .rise(1)
                    HStack(alignment: .top, spacing: 14) {
                        saveCard(L, j)
                        payCard(L, j)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .rise(2)
                    if let u = undo {
                        MacBKUndoBar(undo: u, run: { runUndo(u) }, expire: { if undo == u { undo = nil } })
                            .macTransition(.opacity)
                    }
                    parentsLink(L).rise(3)
                }
            } else {
                EmptyState(icon: "🏠", title: "Rent paid by cheque?",
                           text: "Add your rent cheque and how often it's due. A share goes into this jar each payday, so the cheque is covered when it comes.",
                           action: (label: "Set up the rent jar", run: { router.open(.rentSetup) }))
                    .glassCard(padding: 22, radius: 24)
                    .frame(maxHeight: .infinity, alignment: .top)
                VStack(spacing: 14) {
                    howCard
                    parentsLink(L)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    // MARK: Words

    private func day(_ iso: String) -> String { RentJar.shortDay(iso) }
    private func month(_ ym: String) -> String { DateKit.monthName(ym, short: true) }

    private func onTrack(_ j: RentJarState) -> Bool { j.behind == 0 && j.dueToday == nil }

    /// "✓ On track", "! 1 month behind", "! Due today".
    private func statusPill(_ j: RentJarState) -> some View {
        let ok = onTrack(j)
        return MacBKPill(text: (ok ? "✓ " : "! ") + j.status, kind: ok ? .ok : .warn, say: "Rent jar, " + j.status)
    }

    /// "Jan 10, 2027"
    private func longDay(_ iso: String) -> String {
        DateKit.date(iso).formatted(.dateTime.month(.abbreviated).day().year())
    }

    // MARK: Left

    /// The lease's cheques (4 across, 70 tall): the last one cleared, the next, two later.
    private func leaseRow(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let h = L.household
        let k: Int? = MacBKRent.step(h, today: L.todayIso)
        let later2: String = k.flatMap { MacBKRent.cheque(h, step: $0 + 2) } ?? j.later
        let cleared: String = j.cleared.last ?? j.next
        let d: String = RentJar.ordinal(RentJar.chequeDay(h))
        let often: String = j.every == 1 ? "every month" : "every \(j.every) months"
        return HStack(spacing: 8) {
            leaf(.done, cleared, small: d, say: "\(day(cleared)) cheque, \(m.f(j.amt)), cleared")
            leaf(.next, j.next, small: d, say: "\(day(j.next)) cheque, \(m.f(j.amt)), next")
            leaf(.later, j.later, small: d, say: "\(day(j.later)) cheque, \(m.f(j.amt)), later")
            leaf(.later, later2, small: d, say: "\(day(later2)) cheque, \(m.f(j.amt)), later")
        }
        .frame(height: 70)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rent cheques, one \(often)")
    }

    private func leaf(_ kind: MacBKLeafKind, _ iso: String, small: String, say: String) -> some View {
        MacBKLeaf(kind: kind, title: month(String(iso.prefix(7))), small: small)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say)
    }

    private func jarView(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let state: String = onTrack(j) ? "on track" : j.status.lowercased()
        let say: String = "Rent jar, \(m.f(j.inJar)) of \(m.f(j.amt)) for the \(day(j.next)) cheque, \(state)"
        let expected: Double? = j.behind > 0 ? j.expectedLevel : nil
        return MacBKRentJar(level: j.level, expected: expected, shares: j.every, warm: j.behind > 0,
                            amount: m.num(j.inJar), of: "of \(m.num(j.amt))")
            .frame(maxWidth: 360, minHeight: 280, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say)
            .accessibilityAddTraits(.isImage)
    }

    /// One row per month feeding the next cheque, newest on top: its circle and the month over
    /// "6,500 in", "due today", "missed" or "on the 25th".
    private func monthsList(_ L: Ledger, _ j: RentJarState) -> some View {
        let rows: [RentMonth] = j.months.reversed()
        let dot: CGFloat = rows.count > 6 ? 28 : 36
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { r in
                monthRow(L, r, dot: dot).frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(.top, 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Monthly set-aside")
    }

    private func monthSub(_ m: Money, _ r: RentMonth) -> String {
        switch r.state {
        case .filled: return "\(m.num(r.put)) in"
        case .due: return "due today"
        case .missed: return "missed"
        case .coming: return "on the \(RentJar.ordinal(r.day))"
        }
    }

    @ViewBuilder
    private func monthRow(_ L: Ledger, _ r: RentMonth, dot: CGFloat) -> some View {
        let m = L.money
        let sub: String = monthSub(m, r)
        let name: String = DateKit.monthName(r.ym)
        let spoken: String = r.state == .filled ? "\(m.f(r.put)) in" : (r.state == .coming ? "goes in on \(DateKit.dateLabel(r.date))" : sub)
        let row = HStack(spacing: 10) {
            MacBKMonthDot(state: r.state, day: r.day, size: dot)
            VStack(alignment: .leading, spacing: 2) {
                Text(month(r.ym)).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text(sub).font(.geist(11.5)).foregroundStyle(Tok.sub)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(spoken)")
        if r.state == .filled {
            row
                .contentShape(Rectangle())
                .contextMenu {
                    Button("Take \(name) back out") { takeOut(L, r) }
                }
                .accessibilityAction(named: "Take \(name) back out") { takeOut(L, r) }
                .help("Right-click to take it back out")
        } else {
            row
        }
    }

    // MARK: Right

    /// The next cheque as cheque paper: "🏠 Rent", its date, "CHEQUE 2 OF 4" and the amount.
    private func chequeCard(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let num: (n: Int, of: Int)? = MacBKRent.number(L.household, today: L.todayIso)
        let numText: String = num.map { "CHEQUE \($0.n) OF \($0.of)" } ?? "NEXT CHEQUE"
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let chip = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("🏠 Rent").font(.geist(17, .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(longDay(j.next)).font(.geist(14, .semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(chip.fill(Color.white.opacity(0.55)))
                    .overlay(chip.strokeBorder(Color(hex: 0x14231C, opacity: 0.35), lineWidth: 1.5))
            }
            Spacer(minLength: 16)
            HStack(alignment: .bottom, spacing: 8) {
                Text(numText).font(.geistMono(12, .medium)).tracking(em: 0.1, size: 12)
                    .foregroundStyle(Color(hex: 0x4B5A52))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(m.num(j.amt)).font(.geist(26, .semibold)).tracking(em: -0.02, size: 26).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.65)))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color(hex: 0x14231C, opacity: 0.35), lineWidth: 1.5))
            }
        }
        .foregroundStyle(MacBKInk.chequeInk)
        .padding(.top, 18).padding(.trailing, 20).padding(.bottom, 16).padding(.leading, 34)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            ZStack(alignment: .leading) {
                shape.fill(LinearGradient(stops: [Gradient.Stop(color: Color(hex: 0xFBFFF9), location: 0),
                                                  Gradient.Stop(color: Color(hex: 0xE2F4E8), location: 0.52),
                                                  Gradient.Stop(color: Color(hex: 0xCFE6F4), location: 1)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                MacBKChequeWaves().stroke(Color(hex: 0x7FBFA8), lineWidth: 1).opacity(0.45)
                MacBKPerfLine()
                    .stroke(MacBKInk.perf, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0.1, 6]))
                    .frame(width: 3)
                    .padding(.leading, 13)
            }
            .clipShape(shape)
            .shadow(color: Color.dyn(0x000000, 0x163C32, night: 0.45, paper: 0.4), radius: 14, y: 12)
        }
        .contentShape(shape)
        .contextMenu {
            Button("Change rent cheques…") { router.open(.rentSetup) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next rent cheque, \(DateKit.dateLabel(j.next)), \(m.f(j.amt))" + (num.map { ", cheque \($0.n) of \($0.of) this year" } ?? ""))
    }

    /// The month whose share Hold to add puts in: the oldest missed, else today's, else the next
    /// one still to come.
    /// A missed or due month only, as on the iPhone: a month still to come goes in on its own day
    /// (payday's pour), so Payday and the bank list never disagree.
    private func target(_ j: RentJarState) -> RentMonth? { j.toPut }

    /// "TO GO", when the next share goes in ("💰 Dec 25" on payday), what's still to put in, and
    /// Hold to add (or "✓ Ready for the cheque").
    private func toGoCard(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let h = L.household
        let onPayday: Bool = j.followsPayday && Payday.hasPay(h)
        let when: String = j.nextShare == L.todayIso ? "Today" : day(j.nextShare)
        let pill: String = j.toGo < 0.5 ? "✓ All in" : (onPayday ? "💰 " : "📅 ") + when
        let pillSay: String = j.toGo < 0.5 ? "All in" : "Next share \(onPayday ? "on payday, " : "")\(j.nextShare == L.todayIso ? "today" : DateKit.dateLabel(j.nextShare))"
        let put: RentMonth? = target(j)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Cap("To go").frame(maxWidth: .infinity, alignment: .leading)
                MacBKPill(text: pill, kind: .ice, say: pillSay)
            }
            Spacer(minLength: 0)
            Text(m.num(j.toGo)).font(.geist(58, .semibold)).tracking(em: -0.04, size: 58).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .macAnimation(Motion.spring, value: j.toGo)
                .accessibilityLabel("\(m.f(j.toGo)) still to put in before the \(day(j.next)) cheque")
            Spacer(minLength: 0)
            if j.toGo < 0.5 {
                MacBKPill(text: "✓ Ready for the cheque", kind: .ok)
                    .frame(maxWidth: .infinity)
            } else if let r = put {
                HoldButton("Hold to add \(m.num(r.share))", doneTitle: "Added \(m.num(r.share))", done: false,
                           holdingTitle: "Keep holding", kind: .primary, full: true,
                           voiceLabel: "Put in \(DateKit.monthName(r.ym)), \(m.f(r.share))", height: 48, fontSize: 15,
                           onConfirm: { add(L, r) })
                    .help("Hold, or press Return, to put \(DateKit.monthName(r.ym))'s \(m.f(r.share)) in the jar")
                    .accessibilityHint("Puts the share in the rent jar. Twofold doesn't move money.")
            } else {
                Text("Up to date. The next share goes in on \(day(j.nextShare)).").font(.geist(13)).foregroundStyle(Tok.sub)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            if onTrack(j) {
                Button { router.open(.studio) } label: {
                    Text("🏗️ Studio cheques").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(maxWidth: .infinity, minHeight: 24).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Open Studio cheques in Plan ahead")
                .accessibilityLabel("Studio cheques")
                .accessibilityHint("Opens Studio cheques in Plan ahead")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// "🫙 Save": on payday or on a day; when; each time.
    private func saveCard(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let h = L.household
        let hasPay: Bool = Payday.hasPay(h)
        let payday: Int = Payday.day(h)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("🫙").font(.system(size: 24)).accessibilityHidden(true)
                Text("Save").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
            }
            MacBKSeg(options: ["On payday", "On a day"], picked: j.followsPayday ? 0 : 1, label: "Save the share") { i in
                if i == 0 {
                    MacBKRent.setSave(store, payday: true, day: j.saveDay)
                } else if j.followsPayday {
                    MacBKRent.setSave(store, payday: false, day: payday)
                }
            }
            .padding(.top, 14).padding(.bottom, 8)
            if j.followsPayday {
                MacBKRow(label: "When the salary comes in", first: true, compact: true) {
                    if hasPay {
                        Text(RentJar.ordinal(payday)).font(.geist(14, .semibold)).foregroundStyle(Tok.text)
                    } else {
                        Button { router.open(.item(.income, who: store.me, id: nil)) } label: {
                            Text("Set your pay").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.press)
                        .accessibilityHint("Opens your pay")
                    }
                }
            } else {
                MacBKRow(label: "Every month, the", first: true, compact: true) {
                    MacBKStepper(label: "Save every month on the", value: RentJar.ordinal(j.saveDay), say: "the \(RentJar.ordinal(j.saveDay))",
                                 less: "A day earlier", more: "A day later", canLess: j.saveDay > 1, canMore: j.saveDay < 31,
                                 minus: { MacBKRent.setSave(store, payday: false, day: j.saveDay - 1) },
                                 plus: { MacBKRent.setSave(store, payday: false, day: j.saveDay + 1) })
                }
            }
            MacBKRow(label: "Each time", compact: true) {
                Text(m.num(j.share)).font(.geist(17, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.top, 16).padding(.horizontal, 18).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// "🧾 Pay": on the (cheque day), every (months), the cheque (opens the set-up).
    private func payCard(_ L: Ledger, _ j: RentJarState) -> some View {
        let m = L.money
        let h = L.household
        let cd: Int = RentJar.chequeDay(h)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("🧾").font(.system(size: 24)).accessibilityHidden(true)
                Text("Pay").font(.geist(16, .semibold)).foregroundStyle(Tok.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button { router.open(.rentSetup) } label: {
                    Text("Change").font(.geist(13, .medium)).foregroundStyle(Tok.cap)
                        .frame(minHeight: 28).contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Your rent cheque, how often, the next date and when the share goes in")
                .accessibilityLabel("Change rent cheques")
                .accessibilityHint("Opens the set-up in the side panel")
            }
            .padding(.bottom, 6)
            MacBKRow(label: "On the", first: true, compact: true) {
                MacBKStepper(label: "Cheques dated on the", value: RentJar.ordinal(cd), say: "the \(RentJar.ordinal(cd))",
                             less: "A day earlier", more: "A day later", canLess: cd > 1, canMore: cd < 31,
                             minus: { MacBKRent.setChequeDay(store, cd - 1) }, plus: { MacBKRent.setChequeDay(store, cd + 1) })
            }
            MacBKRow(label: "Every", compact: true) {
                MacBKStepper(label: "A cheque every", value: MacBKRent.months(j.every), say: MacBKRent.months(j.every),
                             less: "Fewer months", more: "More months",
                             canLess: j.every > MacBKRent.choices[0], canMore: j.every < 12,
                             minus: { MacBKRent.setEvery(store, h, today: L.todayIso, MacBKRent.every(after: j.every, up: false)) },
                             plus: { MacBKRent.setEvery(store, h, today: L.todayIso, MacBKRent.every(after: j.every, up: true)) })
            }
            MacBKRow(label: "Cheque", compact: true) {
                Button { router.open(.rentSetup) } label: {
                    Text(m.num(j.amt)).font(.geist(17, .semibold)).foregroundStyle(Tok.text).monospacedDigit()
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .help("Change the cheque")
                .accessibilityLabel("Cheque, \(m.f(j.amt))")
                .accessibilityHint("Opens the set-up in the side panel")
            }
        }
        .padding(.top, 16).padding(.horizontal, 18).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background { GlassCardBackground(radius: 24) }
    }

    /// 🏡 Parents' rent: its own page.
    private func parentsLink(_ L: Ledger) -> some View {
        let book: ParentsBook? = RentJar.parents(L.household, bills: L.bills, today: L.todayIso)
        let note: String
        if let b = book {
            let mon: String = DateKit.monthName(L.calendarYm, short: true)
            note = b.from == b.to ? "\(mon) \(b.from) · its own page" : "\(mon) \(b.from) to \(b.to) · its own page"
        } else {
            note = "Not set up · its own page"
        }
        return MacSubCard(.parentsRent, note: note)
    }

    private var howCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap("How it works")
            line("🧾", "One cheque every few months", "Every 3 months, say, on the same day")
            line("🫙", "A share each month", "On payday, or a day you pick")
            line("✓", "Ready when it's due", "The jar holds the cheque by its date")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { GlassCardBackground(radius: 24) }
    }

    private func line(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(icon).font(.system(size: 22)).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.geist(15, .semibold)).foregroundStyle(Tok.text)
                Text(sub).font(.geist(12)).foregroundStyle(Tok.sub)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(sub)")
    }

    // MARK: Writing (the plan only; no money moves)

    /// Puts a month's share in the rent jar (`rentIn.<ym>`), with Undo.
    private func add(_ L: Ledger, _ r: RentMonth) {
        let path: String = "rentIn.\(r.ym)"
        let was: Double? = L.household.rentIn?[r.ym]
        store.updateHousehold([path: r.share])
        let text: String = "\(L.money.num(r.share)) put in for \(DateKit.monthName(r.ym))"
        undo = MacBKUndo(text: text, fields: was.map { [path: $0] } ?? [:], drop: was == nil ? [path] : [])
    }

    /// Takes a month back out (`rentIn.<ym>` = 0), with Undo.
    private func takeOut(_ L: Ledger, _ r: RentMonth) {
        let path: String = "rentIn.\(r.ym)"
        store.updateHousehold([path: 0.0])
        undo = MacBKUndo(text: "\(DateKit.monthName(r.ym)) taken back out", fields: [path: r.put])
    }

    private func runUndo(_ u: MacBKUndo) {
        var f: [AnyHashable: Any] = [:]
        for (k, v) in u.fields { f[k] = v }
        store.updateHousehold(f)
        store.removeHouseholdFields(u.drop)
        undo = nil
    }
}

/// The cheque paper's wavy lines: nine waves across, as the board's 340 × 168 pattern.
struct MacBKChequeWaves: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let sx: CGFloat = rect.width / 340
        let sy: CGFloat = rect.height / 168
        for i in 0..<9 {
            let y: CGFloat = CGFloat(40 + 13 * i)
            p.move(to: CGPoint(x: rect.minX, y: rect.minY + y * sy))
            var x: CGFloat = 0
            var up = true
            while x < 340 {
                let cy: CGFloat = up ? y - 30 : y + 30
                p.addQuadCurve(to: CGPoint(x: rect.minX + (x + 85) * sx, y: rect.minY + y * sy),
                               control: CGPoint(x: rect.minX + (x + 42.5) * sx, y: rect.minY + cy * sy))
                x += 85
                up.toggle()
            }
        }
        return p
    }
}
