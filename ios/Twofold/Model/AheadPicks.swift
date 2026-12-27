import Foundation

// Plan ahead on the Mac (Round 29, board MacPlan), from the same numbers as the iPhone's Plan ahead
// (`MoneyAhead`, Fix28Plan) so both devices show the same coins, the same opening pick and the same
// "can wait":
// - `AheadPicks.payments`: one coin per payment under the 30-day chart (a day's plain bills share
//   one coin, as on the iPhone), and pay as a coin of its own (the board's 💰 on payday).
// - `AheadPicks.opening`: the payment the chart opens on (fix 23): the biggest one going out on or
//   before the lowest day, of those the balance counts when there are any; the later one on a tie.
// - `AheadPicks.beforePayday`: the lowest day falls in the week before pay comes in ("Dec 22,
//   before payday").
// - `AheadPicks.canWait`: while the forecast dips under the cushion, what Want to buy could hold
//   back (everything waiting, plus what the buys being saved up for need this month) and the first
//   payday after the lowest day ("1,100 can wait for Feb 25").
// - `AheadMonth`: a month of money (what comes in, the bills, the budget, the buys' coins this
//   month, the studio cheques' part and what's left), as the iPhone's month bar and Studio
//   cheques' "Fits your month" work it out.

/// One coin under the 30-day chart.
struct AheadPayment: Identifiable, Equatable {
    let id: String
    /// "yyyy-MM-dd"
    let iso: String
    /// Days from today.
    let offset: Int
    var name: String
    var note: String
    /// What moves, always positive (`comesIn` says which way).
    var amount: Double
    let icon: String
    let kind: AheadKind
    /// It moves the forecast's balance (false: a cheque paid from money kept outside it).
    let counted: Bool
    /// The Coming up items it stands for (a day's bills share one coin).
    var items: [String]

    /// Pay coming in.
    var comesIn: Bool { kind == .pay }
    /// How many payments share it.
    var count: Int { items.count }

    /// The household field that says where a cheque's money waits (rent or studio), else nil.
    var keptField: String? {
        switch kind {
        case .rent: return "rentAcct"
        case .studio: return "studioAcct"
        default: return nil
        }
    }
}

enum AheadPicks {
    /// Every payment going out by date (a day's plain bills on one coin), and, with `pay`, pay
    /// coming in on its day.
    static func payments(_ items: [AheadItem], today: String, pay: Bool = true) -> [AheadPayment] {
        var out: [AheadPayment] = []
        for it in items {
            let offset: Int = max(0, Period.daysBetween(today, it.iso))
            if it.amt < 0 {
                if it.kind == .bill, let i = out.firstIndex(where: { $0.iso == it.iso && $0.kind == .bill }) {
                    let names: String = out[i].count == 1 ? out[i].name : out[i].note
                    out[i].note = names + ", " + it.name
                    out[i].name = "Bills"
                    out[i].amount += -it.amt
                    out[i].items.append(it.id)
                    continue
                }
                out.append(AheadPayment(id: it.id, iso: it.iso, offset: offset, name: it.name, note: it.note,
                                        amount: -it.amt, icon: it.icon, kind: it.kind, counted: it.counted,
                                        items: [it.id]))
            } else if pay && it.kind == .pay && it.amt > 0 {
                out.append(AheadPayment(id: it.id, iso: it.iso, offset: offset, name: it.name, note: it.note,
                                        amount: it.amt, icon: it.icon, kind: .pay, counted: it.counted,
                                        items: [it.id]))
            }
        }
        return out
    }

    /// The payment the chart opens on: the biggest one going out on or before the lowest day (of
    /// those the balance counts, when there are any; the later one on a tie). nil with none.
    static func opening(_ pays: [AheadPayment], lowIndex: Int) -> AheadPayment? {
        let before: [AheadPayment] = pays.filter { !$0.comesIn && $0.offset <= lowIndex }
        let counted: [AheadPayment] = before.filter(\.counted)
        let pool: [AheadPayment] = counted.isEmpty ? before : counted
        var best: AheadPayment?
        for p in pool where p.amount >= (best?.amount ?? 0) { best = p }
        return best
    }

    /// The coin a Coming up item is on.
    static func coin(for item: String, in pays: [AheadPayment]) -> AheadPayment? {
        pays.first { $0.items.contains(item) }
    }

    /// Pay comes in within a week after the lowest day.
    static func beforePayday(_ a: AheadForecast, today: String) -> Bool {
        a.items.contains { (it: AheadItem) -> Bool in
            guard it.kind == .pay, it.amt > 0 else { return false }
            let k: Int = Period.daysBetween(today, it.iso)
            return k > a.lowIndex && k - a.lowIndex <= 7
        }
    }

    /// What Want to buy could hold back: everything waiting, plus what the buys being saved up
    /// for need this month (their next coins).
    static func held(_ L: Ledger) -> Double {
        WantList.waitingTotal(WantList.waiting(L.household)) + WantList.monthTotal(L.planned, nowYm: L.calendarYm)
    }

    /// While the forecast dips under the cushion: what can wait (`held`) and until when (the first
    /// payday after the lowest day). nil while it stays at or above the cushion, without accounts or
    /// pay, or when nothing waits or needs money.
    static func canWait(_ a: AheadForecast, cushion: Double, hasAccounts: Bool, hasPay: Bool, held: Double,
                        today: String, payday: Int) -> (amount: Double, until: String)? {
        guard hasAccounts, hasPay, a.low < cushion, held >= 0.5 else { return nil }
        let lowIso: String = Period.addDays(today, a.lowIndex)
        return (held, WaitList.nextPayday(after: lowIso, day: payday))
    }

    /// `canWait` from the ledger.
    static func canWait(_ L: Ledger, _ a: AheadForecast) -> (amount: Double, until: String)? {
        canWait(a, cushion: L.cushion, hasAccounts: !L.accounts.isEmpty, hasPay: !L.household.incomes.isEmpty,
                held: held(L), today: L.todayIso, payday: StudioPlan.payday(L.household))
    }
}

/// A month of money: what comes in, the bills, the budget, what the buys being saved up for need
/// this month, the studio cheques' part this month, and what's left.
struct AheadMonth: Equatable {
    let income: Double
    let bills: Double
    let budget: Double
    let buys: Double
    let cheques: Double

    var left: Double { income - bills - budget - buys - cheques }

    init(income: Double, bills: Double, budget: Double, buys: Double, cheques: Double) {
        self.income = income; self.bills = bills; self.budget = budget; self.buys = buys; self.cheques = cheques
    }

    init(_ L: Ledger) {
        income = L.income
        bills = AheadMonth.bills(L)
        budget = AheadMonth.budget(L)
        buys = AheadMonth.buysTotal(L)
        cheques = StudioPlan.thisMonth(StudioPlan.rows(L.household, today: L.todayIso), nowYm: L.calendarYm)
    }

    /// What the buys being saved up for need this month together (each one's next coin).
    static func buysTotal(_ L: Ledger) -> Double {
        WantList.monthTotal(L.planned, nowYm: L.calendarYm)
    }

    /// As Budget's bills: each bill this month (what was paid, else its amount; a loan's bill counts
    /// with the debts), each debt's monthly payment (card plans post into a category, so they're
    /// left out) and the payoff plan's extra.
    static func bills(_ L: Ledger) -> Double {
        let loanIds = Set(L.debts.map(\.id))
        var sum = 0.0
        for r in L.billRows {
            if let id = r.bill.debtId, loanIds.contains(id) { continue }
            let key = "bill-\(r.bill.id)-\(r.paidKey)"
            let paid: Tx? = r.isPaid ? L.tx.first(where: { $0.id == key }) : nil
            sum += paid?.amt ?? r.bill.amt
        }
        let planIds = Set(L.plans.map(\.id))
        let debts: Double = L.allDebts.filter { !planIds.contains($0.id) }.reduce(0.0) { $0 + $1.min }
        return sum + debts + L.extraPayment
    }

    /// The spending jars' limits (categories that aren't bills), pocket money, the goals' monthly
    /// savings and the rent jar's share each month.
    static func budget(_ L: Ledger) -> Double {
        var sum = L.goalsMonthly + RentJar.monthly(L.household)
        for r in L.rows {
            if r.group == .personal {
                sum += r.limit
                continue
            }
            let j = L.jar(of: r)
            if j != "bill" { sum += r.limit }
        }
        return sum
    }
}
