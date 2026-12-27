import SwiftUI

// Round 28 (Fix28Real, Fix28Undo): paying a bill the same way everywhere (Bills, Today, Budget,
// Subscriptions), with the one Undo bar after paying and after un-paying, and the keypad that
// types a bill's real amount.

/// Pays and un-pays bill charges, and offers Undo for each (`Router.offerUndo`).
@MainActor
enum BillPayKit {
    /// Pays one charge ("Phone bills paid · Undo").
    /// - `amount`: a typed amount (Fix28Real), logged dated today; nil logs what the month is
    ///   planned at (`BillAmount.planned`), dated the day it's due.
    /// - `change`: the bill with its new amounts ("Just December" or "Every month"), saved with
    ///   the payment. Without one, a subscription's price for the next charge becomes its price
    ///   from this month on (the months before keep theirs).
    /// Undo deletes that payment (marking the month not paid again) and puts the old amounts back.
    static func pay(_ b: Bill, due: String, weekly: Bool, amount typed: Double? = nil, change: Bill? = nil,
                    _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        let ym: String = String(due.prefix(7))
        var nb: Bill = change ?? b
        if change == nil, nb.sub, let n = nb.nextAmt {
            nb = BillAmount.everyMonth(nb, from: ym, amount: n)
        }
        let amount: Double = typed ?? BillAmount.planned(nb, ym: ym)
        let date: String = typed == nil ? due : L.todayIso
        let save: Bool = BillAmount.differs(nb, b)
        let t: Tx = store.payBill(nb, due: due, weekly: weekly, amount: amount, date: date,
                                  account: L.mainAccountId, saveAmounts: save)
        let before: Bill = b
        let name: String = b.name
        router.offerUndo(text: "\(name) paid", hint: "Marks \(name) not paid again and takes the payment out") {
            store.deleteEntry(t)
            if save { store.setBillAmounts(before) }
        }
    }

    static func pay(_ r: BillRow, amount: Double? = nil, change: Bill? = nil,
                    _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        pay(r.bill, due: r.due, weekly: false, amount: amount, change: change, L, store, router)
    }

    /// Un-pays one charge ("Phone bills not paid · Undo"): deletes its payment, which marks the
    /// month not paid. Undo puts that exact entry back (same id, amount, date and account). A
    /// month marked paid with no entry is just marked not paid (Undo marks it paid again).
    static func unpay(_ b: Bill, due: String, weekly: Bool, payment: Tx?,
                      _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        let ym: String = String(due.prefix(7))
        let name: String = b.name
        let found: Tx? = payment ?? (weekly ? nil : L.tx.first { $0.id == "bill-\(b.id)-\(ym)" })
        if let t = found {
            store.deleteEntry(t)
            let amount: String = L.money.f(t.amt)
            router.offerUndo(.back, text: "\(name) not paid", hint: "Puts the \(amount) payment back") {
                store.restore(t)
            }
        } else if !weekly {
            let id: String = b.id
            store.setBillPaid(id, ym: ym, false)
            router.offerUndo(.back, text: "\(name) not paid", hint: "Marks \(name) paid again") {
                store.setBillPaid(id, ym: ym, true)
            }
        }
    }

    static func unpay(_ r: BillRow, payment: Tx? = nil, _ L: Ledger, _ store: HouseholdStore, _ router: Router) {
        unpay(r.bill, due: r.due, weekly: false, payment: payment, L, store, router)
    }

    /// The bill with a typed amount, for `pay(change:)`: that month only or every month from it.
    /// A weekly charge's "just this one" changes no month (only its payment has the amount).
    static func change(_ b: Bill, due: String, weekly: Bool, amount: Double, everyMonth: Bool) -> Bill? {
        if weekly && !everyMonth { return nil }
        let c: Bill = BillAmount.change(b, ym: String(due.prefix(7)), amount: amount, everyMonth: everyMonth)
        return BillAmount.differs(c, b) ? c : nil
    }
}

/// Fix28Real: "This payment" and the amount being typed (58pt, with the caret), how it compares
/// ("22 more than planned"), Just December | Every month (Just December first, as the default),
/// then the keypad (1–9, point, 0, delete; 52pt pills, 64 upright and on iPhones, 7 apart),
/// then Cancel (104 wide) and Hold to pay the typed amount (52pt). The typed amount starts as the
/// planned one; the first key replaces it.
@MainActor
struct BillAmountPad: View {
    var name: String
    /// What this payment is planned at.
    var planned: Double
    /// "December": the month "Just December" keeps the amount to.
    var monthName: String
    /// A weekly subscription's charge: "Just this one" | "From now on".
    var weekly: Bool = false
    var money: Money
    var onCancel: () -> Void
    /// The typed amount, and whether it's for every month from this one.
    var onPay: (Double, Bool) -> Void

    @State private var text: String
    @State private var fresh = true
    @State private var every = false
    @State private var caret = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(Router.self) private var router
    @Environment(\.railShown) private var railShown
    @Environment(\.halfPane) private var halfPane

    init(name: String, planned: Double, monthName: String, weekly: Bool = false, money: Money,
         onCancel: @escaping () -> Void, onPay: @escaping (Double, Bool) -> Void) {
        self.name = name
        self.planned = planned
        self.monthName = monthName
        self.weekly = weekly
        self.money = money
        self.onCancel = onCancel
        self.onPay = onPay
        _text = State(initialValue: BillAmount.text(planned))
    }

    private static let keys: [String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", ".", "0", "⌫"]

    /// Fix 33c: the keys are 64 high upright, on iPhones and in a half pane; 52 on the open Duo
    /// (as BillsView's `wide`: isWide && !halfPane) and folded.
    private var keyHeight: CGFloat { (router.isWide && !halfPane) || railShown ? 52 : 64 }

    private var value: Double { BillAmount.value(text) }
    private var shown: String { text.isEmpty ? "0" : text }

    var body: some View {
        VStack(spacing: 0) {
            amountCard
            keypad.padding(.top, 12)
            HStack(spacing: 10) {
                Button(action: onCancel) { Text("Cancel") }
                    .buttonStyle(GlowStyle(kind: .glass, full: true, height: 52, fontSize: 15, hPad: 16))
                    .frame(width: 104)
                    .accessibilityHint("Keeps the planned amount")
                HoldButton("Hold to pay \(shown)", doneTitle: "Paid", done: false, holdingTitle: "Keep holding",
                           kind: .primary, full: true, voiceLabel: "Pay \(name), \(money.f(value))",
                           height: 52, fontSize: 15) {
                    if value > 0 { onPay(value, every) }
                }
                .opacity(value > 0 ? 1 : 0.45)
                .allowsHitTesting(value > 0)
                .accessibilityHint(every ? "Logs it today and makes it the amount every month from now on"
                                         : "Logs it today. Other months stay as planned")
            }
            .padding(.top, 12)
        }
    }

    /// ".card.bhero" (16 × 18): the cap, the amount with its caret, the comparison, the choice.
    private var amountCard: some View {
        let diff: String = BillAmount.versus(value, planned: planned, num: money.num)
        return VStack(spacing: 0) {
            Cap("This payment")
            HStack(spacing: 2) {
                Text(shown)
                    .font(.geist(58, .semibold)).tracking(em: -0.05, size: 58)
                    .monospacedDigit()
                    .foregroundStyle(Tok.text)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                // The caret blinks (Reduce Motion: it stays).
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(BillAmountPad.caretColor)
                    .frame(width: 3, height: 48)
                    .opacity(caret || reduce ? 1 : 0)
            }
            .frame(minHeight: 64)
            .padding(.top, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("This payment, \(money.f(value))")
            .accessibilityAddTraits(.updatesFrequently)
            Text(diff)
                .font(.geist(14)).foregroundStyle(Tok.sub)
                .padding(.top, 6)
            choice.padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16).padding(.horizontal, 18)
        .background { GlassCardBackground() }
        .task(id: reduce) {
            guard !reduce else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(550)) } catch { return }
                caret.toggle()
            }
        }
    }

    /// ".seg2": a 4pt-padded pill (wash, hairline) with two 44pt halves; the picked one light
    /// (#F2FFF9 to #BDEFD9, #0B120F), the other soft.
    private var choice: some View {
        HStack(spacing: 4) {
            seg(weekly ? "Just this one" : "Just \(monthName)", on: !every) { every = false }
            seg(weekly ? "From now on" : "Every month", on: every) { every = true }
        }
        .padding(4)
        .background(Capsule().fill(BillAmountPad.wash))
        .overlay(Capsule().strokeBorder(BillAmountPad.line, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Use this amount for")
    }

    private func seg(_ title: String, on: Bool, _ pick: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.pick(reduce, Motion.quick)) { pick() }
        } label: {
            Text(title)
                .font(.geist(14, .semibold))
                .lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(on ? Color(hex: 0x0B120F) : Tok.sub)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if on {
                        Capsule().fill(LinearGradient(colors: [Color(hex: 0xF2FFF9), Color(hex: 0xBDEFD9)],
                                                      startPoint: .top, endPoint: .bottom))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// ".kp": three columns, 7 apart.
    private var keypad: some View {
        let cols: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 7), count: 3)
        return LazyVGrid(columns: cols, spacing: 7) {
            ForEach(BillAmountPad.keys, id: \.self) { (k: String) in
                BillPadKey(key: k, height: keyHeight) { press(k) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Keypad")
    }

    private func press(_ k: String) {
        let next: String = BillAmount.press(text, k, fresh: fresh)
        fresh = false
        withAnimation(Motion.pick(reduce, Motion.quick)) { text = next }
    }

    /// --za: the caret (#9FE8CF, Paper #1B6B52).
    static let caretColor = Color.dyn(0x9FE8CF, 0x1B6B52)
    /// --zw, --zl
    static let wash = Color.dyn(0xFFFFFF, 0x16201B, night: 0.06, paper: 0.06)
    static let line = Color.dyn(0xFFFFFF, 0x16201B, night: 0.12, paper: 0.13)
}

/// ".key" (52pt pill, 64 upright and on iPhones): 24pt digits on a soft glass gradient with a
/// hairline (Paper: white).
private struct BillPadKey: View {
    var key: String
    var height: CGFloat = 52
    var tap: () -> Void

    private static let top = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.09, paper: 1)
    private static let bottom = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.03, paper: 0.66)
    private static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.1, paper: 0.12)

    var body: some View {
        Button(action: tap) {
            Group {
                if key == "⌫" {
                    Image(systemName: "delete.left").font(.system(size: 20, weight: .medium))
                } else {
                    Text(key).font(.geist(24))
                }
            }
            .foregroundStyle(Tok.text)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Capsule().fill(LinearGradient(colors: [BillPadKey.top, BillPadKey.bottom],
                                                      startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(BillPadKey.edge, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle(scale: 0.94, animation: Motion.bounce))
        .accessibilityLabel(key == "⌫" ? "Delete" : key == "." ? "Point" : key)
    }
}
