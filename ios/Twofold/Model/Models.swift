import Foundation

/// Who an entry belongs to: partner A (the person who created the household),
/// partner B (the person who joined) or both of you.
enum Who: String, Codable, CaseIterable, Identifiable {
    case a = "A", b = "B", joint = "J"
    var id: String { rawValue }
}

enum TxType: String, Codable, CaseIterable, Identifiable {
    case expense = "exp", income = "inc", transfer = "xfer"
    var id: String { rawValue }
}

enum PotDirection: String, Codable { case into = "in", out = "out" }

enum AccountType: String, Codable, CaseIterable, Identifiable {
    case current, cash, card, save, invest
    var id: String { rawValue }
    var label: String {
        switch self {
        case .current: return "Current account"
        case .cash: return "Cash"
        case .card: return "Credit card"
        case .save: return "Savings"
        case .invest: return "Investment"
        }
    }
}

struct Income: Codable, Equatable {
    var who: Who
    var amt: Double
    var day: Int
}

/// The shared household document: `households/{code}`.
/// Its document ID doubles as the invite code your partner types in.
struct Household: Codable, Equatable {
    var nameA: String
    var nameB: String
    var currency: String
    var members: [String]
    /// uid → "A" / "B"
    var memberWho: [String: String]
    /// category id → monthly limit
    var budgets: [String: Double]
    var incomes: [Income]
    /// "yyyy-MM:index" → done
    var checks: [String: Bool]
    /// "yyyy-MM" → round-ups already moved
    var roundSwept: [String: Double]
    var roundUpPot: String?
    /// Categories you added yourselves (Needs or Wants).
    var custom: [CustomCategory]?
    /// Debt payoff order: "avalanche" (highest interest) or "snowball" (smallest balance).
    var strat: String?
    /// Extra paid towards debt each month, on top of the minimums.
    var extra: Double?
    /// Renamed or regrouped built-in categories: built-in id → new name and group.
    var catOv: [String: CategoryOverride]?
    /// Built-in categories the household removed.
    var catDel: [String]?
    /// Where a category sits on the iPhone Budget page, when you moved it: category id →
    /// "wk", "kids", "home", "fun" (a spending jar) or "bill". Missing = `Catalog.defaultJar`.
    var catJar: [String: String]?
    // Settings shared with the Mac (desktop/src/data/types.ts). Missing = the default.
    /// "Zero-based" (default), "Category limits" or "50/30/20".
    var budgetStyle: String?
    /// Unspent money rolls into next month (default off).
    var rollover: Bool?
    /// The cash cushion the forecast warns about (default 5,000).
    var cushion: Double?
    /// Coach tips on Home (default on).
    var coachTips: Bool?
    /// "One joint pot" (default) or "Split shared costs".
    var splitMode: String?
    /// "50/50" (default), "By income" or "Custom" (then `splitPct`).
    var splitRule: String?
    /// A's share of shared costs in percent when `splitRule` is "Custom" (missing = 50).
    var splitPct: Double?
    /// Settle-up history: record id → who settled, how much, when and who marked it.
    var settleLog: [String: SettleRecord]?
    /// The last change to each budget limit (category id → edit), so two edits made at
    /// the same time (one of you offline) can be spotted and one picked.
    var limitEdits: [String: LimitEdit]?
    /// "yyyy-MM" → amount already settled between you (A owes B is negative).
    var settled: [String: Double]?
    /// Round-ups switched on (default off).
    var roundUps: Bool?
    /// Month-end sweep switched on (default off).
    var sweep: Bool?
    /// Day of the month the budget month starts, 1–28 (missing = 1: calendar months).
    /// See `Period` for how budget months are keyed and named.
    var cycleStart: Int?
    // MARK: Ask25
    /// Payees someone answered No for after a spend ("Is this a subscription?", `BillAsk`):
    /// never asked about again, on either phone. Each is a `BillAsk.key` (missing = none).
    var billAskNo: [String]?
    // MARK: Rent jar (Rent25)
    /// Your own rent: what one cheque is (missing or 0: no rent jar yet). See `RentJar`.
    var rentAmt: Double?
    /// Months between your rent cheques (missing = 3). A share goes into the jar each month, on
    /// `rentSaveDay`.
    var rentEvery: Int?
    /// One of your rent cheques' dates ("yyyy-MM-dd"); the others fall every `rentEvery` months
    /// before and after it, on `rentDay`.
    var rentDate: String?
    /// The day of the month your rent cheques are dated, 1–31 (the month's last day when it's
    /// shorter). Missing = `rentDate`'s own day.
    var rentDay: Int?
    /// The day of the month the share goes into the rent jar, 1–31. Missing = payday (the day
    /// your pay comes in, `Payday.day`), so it follows the pay when that changes.
    var rentSaveDay: Int?
    /// What went into the rent jar for each month: "yyyy-MM" → amount (0: taken back out).
    var rentIn: [String: Double]?
    /// The bill that is your parents' rent (one cheque a month), if any. Its own `day` is the
    /// first day of the month it can be paid.
    var parentsBill: String?
    /// The picked bill's own day before Parents' rent's set-up moved it (its first day), so
    /// removing Parents' rent or picking another bill puts it back. Missing = never moved.
    var parentsBillDay: Int?
    /// The month of the first of your parents' 12 cheques ("yyyy-MM"); a new book of 12 starts
    /// every 12 months from it.
    var parentsFrom: String?
    /// The last day of the month your parents' cheque can be paid before it's late, 1–31.
    /// Missing = two days after the bill's day (the 1st to the 3rd for a bill on the 1st).
    var parentsDayTo: Int?
    /// The category that is your parents' rent (a category id): never a jar, and what's in it
    /// counts once, with the cheques (`RentJar.parentsCat`). Missing = the bill's own category.
    var parentsCat: String?
    /// Fix28: the account the rent jar's money waits in (an account id). Missing or "": with the
    /// everyday money, so the 30-day forecast takes the cheque off its balance. An account the
    /// forecast leaves out (savings, say): the cheque is left out too ("From the rent jar").
    var rentAcct: String?
    /// Fix28: the same for the money put away for the studio cheques.
    var studioAcct: String?
    // MARK: Studio cheques (Chq25)
    /// Cheques for a place you're buying (paid in instalments to the developer): id → cheque.
    /// See `StudioPlan`.
    var studio: [String: StudioCheque]?
    // MARK: Match25
    /// Match your bank, once a month: calendar month ("yyyy-MM") → the bank balances you typed,
    /// the gap left and whether it matched (see `MatchBank`). Missing = never checked.
    var matchLog: [String: MatchRecord]?
    // MARK: Renew25
    /// The renewal check: subscription (bill) id → the renewal ("yyyy-MM-dd") you said you'd keep
    /// it for, so neither phone asks again for that renewal ("" = undone; see `RenewalCheck`).
    var renewKept: [String: String]?
    // MARK: Money date (Date25)
    /// The money date's weekday, 1 Sunday … 7 Saturday (missing = 7, Saturday).
    var moneyDateDay: Int?
    /// The money date's time, minutes after midnight (missing = 1200, 8:00 PM).
    var moneyDateMinute: Int?
    /// Who has tapped their coin for each money date: "yyyy-MM-dd:A" / "yyyy-MM-dd:B" → true.
    var moneyDateSeen: [String: Bool]?
    // MARK: Wait list (Wait26)
    /// Things you'd like but haven't bought, parked for a while first: id → item, waiting or let
    /// go (kept for the month's "stayed yours"). See `WaitList`. Missing = nothing parked.
    var waitList: [String: WaitItem]?
    // MARK: Payday (Pay26)
    /// What was poured on each payday: budget month ("yyyy-MM", `Payday.key`) → the jars poured,
    /// where the left over went and the bank checklist. It records the plan only; no money moves.
    /// The rent jar's pour is `rentIn` (that month's set-aside). Missing = nothing poured yet.
    var paydayLog: [String: PaydayRecord]?
    // MARK: Automatic logging (Auto26)
    /// The category each place was given the first time it logged itself (Just in's "Which
    /// jar?"): `AutoLog.merchantKey` ("KARAK HOUSE") → category id. Kept household-wide, so a
    /// place either of you filed files itself on both phones next time (missing = none yet).
    var autoCats: [String: String]?
    /// Round 28 (Fix28Card): the account picked for a card whose last four digits no account
    /// has (Just in's "Which card is this?"): digits ("2210") → account id. Kept household-wide,
    /// so both phones file that card's payments there next time (missing = none yet).
    var autoCards: [String: String]?
    // MARK: Month in a jar (Month27)
    /// "Try it": the jar to use fewer times, under the budget month it's for ("yyyy-MM"), saved
    /// for both of you. Budget shows it as dots on that jar. Missing = nothing picked.
    var jarTry: [String: JarTry]?
    // MARK: Want to buy (Round 28)
    /// What was bought and logged from Want to buy: id (the thing's own, as it was waiting or
    /// saved up for) → what, how much, when and the entry. Kept for the month's ✅ Bought list; see
    /// `WantList`. Missing = nothing bought yet.
    var wantBought: [String: BoughtWant]?
    // MARK: Leaving
    /// True after one of you left: the invite code doesn't work (firestore.rules) until the other
    /// turns joining back on. Missing = open while there's a free seat.
    var joinClosed: Bool?

    static let budgetStyles = ["Zero-based", "Category limits", "50/30/20"]
    static let splitModes = ["One joint pot", "Split shared costs"]
    static let splitRules = ["50/50", "By income", "Custom"]

    static func new(uid: String, nameA: String, nameB: String, currency: String) -> Household {
        Household(nameA: nameA, nameB: nameB, currency: currency, members: [uid], memberWho: [uid: Who.a.rawValue],
                  budgets: [:], incomes: [Income(who: .a, amt: 0, day: 1), Income(who: .b, amt: 0, day: 1)],
                  checks: [:], roundSwept: [:], roundUpPot: nil, custom: [], strat: "avalanche", extra: 0)
    }
}

/// One settle-up: `amount` is what was owed (> 0: B paid A; < 0: A paid B), for budget
/// month `ym`; `by` is who marked it (A or B), `at` when.
struct SettleRecord: Codable, Equatable, Identifiable {
    var id: String
    var ym: String
    var amount: Double
    var by: Who
    var at: Date
    /// Who paid the other: B when B owed A.
    var payer: Who { amount > 0 ? .b : .a }

    init(id: String, ym: String, amount: Double, by: Who, at: Date) {
        self.id = id; self.ym = ym; self.amount = amount; self.by = by; self.at = at
    }

    /// Lenient: a damaged record must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        ym = (try? c.decode(String.self, forKey: .ym)) ?? ""
        amount = (try? c.decode(Double.self, forKey: .amount)) ?? 0
        by = (try? c.decode(Who.self, forKey: .by)) ?? .a
        at = (try? c.decode(Date.self, forKey: .at)) ?? .distantPast
    }
}

/// A budget limit change: the new value, the value it was changed from, who and when.
struct LimitEdit: Codable, Equatable {
    var v: Double
    var from: Double
    var by: Who
    var at: Date

    init(v: Double, from: Double, by: Who, at: Date) {
        self.v = v; self.from = from; self.by = by; self.at = at
    }

    /// Lenient: a damaged edit must never stop the household from loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        v = (try? c.decode(Double.self, forKey: .v)) ?? 0
        from = (try? c.decode(Double.self, forKey: .from)) ?? -1
        by = (try? c.decode(Who.self, forKey: .by)) ?? .a
        at = (try? c.decode(Date.self, forKey: .at)) ?? .distantPast
    }
}

/// Two changes to one limit at the same time: pick one (Budget shows both).
struct LimitConflict: Identifiable, Equatable {
    var cat: String
    var mine: LimitEdit
    var theirs: LimitEdit
    var id: String { cat }
}

/// `households/{code}/tx/{id}`
struct Tx: Codable, Identifiable, Equatable {
    var id: String
    /// "yyyy-MM-dd"
    var date: String
    var name: String
    /// A category id, or "income" / "transfer"
    var cat: String
    var amt: Double
    var who: Who
    var type: TxType
    var note: String?
    var billId: String?
    var acct: String
    var to: String?
    var pot: String?
    var potDir: PotDirection?
    var createdAt: Date?
    /// A loan payment: the loan's id (`debts/{id}`). Also set on a card installment plan's entries.
    var debtId: String?
    /// "installment" or "extra" (missing = installment). "fee": a card plan's processing fee
    /// (linked to the plan, but not a payment).
    var debtPart: String?
    /// Statement import: stable ID of the statement line ("imp_…", the same on the Mac),
    /// so a statement imported on either device isn't imported again.
    var importId: String?
    /// "import" for entries that came from a statement; "auto" for ones that logged themselves
    /// (Auto26: a bank text or a tapped card, through the Shortcuts actions).
    var source: String?
    /// Auto26: how an automatic entry arrived, for its Just in row: "text" (a bank text), "pay"
    /// (a tapped card) or "text+pay" (both, counted once). Nil: logged by hand.
    var via: String?
    /// Auto26: what Just in still asks about this entry: "jar" (a new place: which category?),
    /// or (Round 28) "card:2210" (a card no account has: "Which card is this?", shown as "Not
    /// sure yet"; the jar is asked after it). Cleared once someone answers, on either phone.
    /// Nil: nothing.
    var ask: String?

    var month: String { String(date.prefix(7)) }
}

/// `households/{code}/accounts/{id}`.
/// The live balance is never stored: it is `opening` plus every entry that
/// touches the account, so two phones editing at once can never disagree.
struct Account: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var type: AccountType
    var who: Who
    var bank: String?
    var last4: String?
    var opening: Double
    var limit: Double?
    var apy: Double?
    /// Card interest rate (APR %); used by the debt plan.
    var apr: Double?
    /// Investments only: the amount put in. Gain = balance − cost.
    var cost: Double?
    var createdAt: Date?
    /// Cards: day of the month the statement is made.
    var statementDay: Int?
    /// Cards: day of the month the payment is due.
    var dueDay: Int?
    /// Cards: the minimum payment is this % of the balance (5 if missing) …
    var minPct: Double?
    /// … but at least this much (100 if missing).
    var minFloor: Double?
}

/// `households/{code}/bills/{id}`
struct Bill: Codable, Identifiable, Equatable {
    var id: String
    var day: Int
    var name: String
    var amt: Double
    var cat: String
    var sub: Bool
    /// "yyyy-MM" → paid
    var paid: [String: Bool]
    /// Set when the bill shows a loan's installment (paying it logs a loan payment).
    var debtId: String?

    // Subscriptions (`sub`, Sub8*). All optional, so older documents still read.
    /// How often it charges: "week", "month" (nil means month) or "year".
    var cycle: String?
    /// A day it charges ("yyyy-MM-dd"): weekly ones repeat every 7 days from it, yearly ones
    /// on its month and day. Monthly ones charge on `day`.
    var anchor: String?
    /// Paused: no charges until it's resumed.
    var paused: Bool?
    /// Its last charge ("yyyy-MM-dd"): "stop after the next charge".
    var stopAfter: String?
    /// The price from the next charge on (`amt` stays the current price until then).
    var nextAmt: Double?
    /// An emoji for its tile and its coin on the calendar.
    var icon: String?

    // Round 28 (Fix28Real, `BillAmount`): the real amount typed on a bill's page. Optional, so
    // older documents still read.
    /// "yyyy-MM" → that month's own amount ("Just December"); other months keep theirs.
    var amts: [String: Double]?
    /// "yyyy-MM" → what the bill was before "Every month" changed it from that month on, so the
    /// months before still show what they were.
    var amtBefore: [String: Double]?

    // Fix 16 (Skip a month, `BillSkip`): optional, so older documents still read.
    /// "yyyy-MM" → that month's payment is skipped: neither due, late nor paid. A month paid
    /// counts as paid whatever this says.
    var skip: [String: Bool]?
}

/// A savings pot (`households/{code}/goals/{id}`). Like accounts, what's saved is
/// `startSaved` plus every deposit and withdrawal tagged with the pot.
struct Goal: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var target: Double
    var startSaved: Double
    var monthly: Double
    var acct: String
    var due: String?
    /// Auto-save each payday is switched on (shown on the Mac).
    var auto: Bool?
    var createdAt: Date?
    /// Goal25: the goal's picture: "beach", "house", "school", "light" or "photo" (your own
    /// photo, kept in `goalPhotos/{id}`). Missing = picked from the name (`GoalArt.picture`).
    var pic: String?
}

/// Your own photo for a goal (Goal25): `households/{code}/goalPhotos/{goal id}`. A small JPEG
/// (at most `GoalArt.photoMaxSide` px, well under Firestore's 1 MB document limit), kept
/// apart from the goal so the goals stay light and both phones see the same picture.
struct GoalPhoto: Codable, Identifiable, Equatable {
    /// The goal's id.
    var id: String
    var jpeg: Data
    var at: Date?
    /// Who added it ("A" or "B").
    var by: String?
}

struct CustomCategory: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    /// "needs" or "wants"
    var g: String
}

/// A new name and group for a built-in category (`household.catOv`).
struct CategoryOverride: Codable, Equatable {
    var name: String
    /// "needs" or "wants"
    var g: String
}

/// Something owned outside an account, valued by hand: `households/{code}/assets/{id}`.
struct Asset: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    /// "property", "vehicle", "gold", "business" or "other"
    var kind: String
    var value: Double
    var createdAt: Date?

    /// Same kinds and labels as the Mac (`ASSET_KINDS`).
    static let kinds: [(id: String, label: String)] = [
        ("property", "Property"), ("vehicle", "Vehicle"), ("gold", "Gold & jewellery"), ("business", "Business"), ("other", "Other"),
    ]

    var kindLabel: String { Asset.kinds.first { $0.id == kind }?.label ?? "Other" }
}

/// A rate change on a variable-rate loan: from that month on ("yyyy-MM"), the new annual %.
struct RateChange: Codable, Equatable, Hashable {
    var from: String
    var rate: Double
}

/// A loan: `households/{code}/debts/{id}`. Every field after `createdAt` is optional so
/// loans saved by older builds still load. The outstanding balance of a loan with a
/// schedule is worked out by `Loans.loanState` from its payments, never read from `balance`.
struct Debt: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    /// Older, simple loans: the balance owed. Loans with a schedule keep the amount borrowed here.
    var balance: Double
    /// Kept equal to `rate` for older builds.
    var apr: Double
    /// Kept equal to the installment for older builds.
    var min: Double
    var createdAt: Date?
    /// "personal", "car", "mortgage", "student" or "other"; "cardplan" for a card installment
    /// plan (`acct` is then the card; see "Card installment plans" in Loans.swift).
    var kind: String?
    var lender: String?
    /// Amount borrowed.
    var principal: Double?
    /// Annual rate in %.
    var rate: Double?
    /// "reducing" (missing) or "flat"
    var rateType: String?
    var termMonths: Int?
    /// Date of the first installment, "yyyy-MM-dd"; its day is the payment day.
    var firstDue: String?
    /// The bank's installment; missing = calculated.
    var installment: Double?
    /// Installments paid before the loan was added to Twofold.
    var paidBefore: Int?
    var rateChanges: [RateChange]?
    /// Early-settlement fee, % of the outstanding principal.
    var fee: Double?
    /// Account the installments come out of.
    var acct: String?
    /// Linked bill that shows the installment under Bills.
    var billId: String?
    // Card installment plans only (kind "cardplan"):
    /// Budget category the installments are posted in.
    var cat: String?
    /// One-off processing fee, posted once when the plan is added.
    var procFee: Double?
    /// Highest installment number already posted on the card (starts at paidBefore).
    var billedThrough: Int?

    var kindLabel: String {
        switch kind ?? "" {
        case "personal": return "Personal loan"
        case "car": return "Car loan"
        case "mortgage": return "Mortgage"
        case "student": return "Student loan"
        case "cardplan": return "Installment plan"
        default: return "Loan"
        }
    }
}

/// Something you're saving up for, with each partner's vote:
/// `households/{code}/planned/{id}`
struct Planned: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    /// The expected cost (0 when you don't know it yet).
    var cost: Double
    var A: Bool
    var B: Bool
    var createdAt: Date?
    // Plan7*: all optional, so older documents still read.
    /// The month you expect to buy it ("yyyy-MM").
    var month: String?
    /// "need" or "want".
    var kind: String?
    /// Set aside for it so far.
    var saved: Double?
    var note: String?
    /// An emoji for its row.
    var icon: String?
    // Round 28 (Want to buy, `WantList`): all optional, so older documents, the Mac and the
    // desktop app still read and keep it.
    /// Its jar: the budget category it's logged in when it's bought (missing: Shopping).
    var cat: String?
    /// What one coin is: set aside a month (missing: worked out from its month).
    var monthly: Double?
    /// The day it was parked on the wait list ("yyyy-MM-dd"), when it waited first.
    var from: String?
}

/// A trip or event with its own budget: `households/{code}/events/{id}`
struct Trip: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var when: String
    var budget: Double
    var spent: Double
    var createdAt: Date?
}
