import XCTest

/// Automatic logging (`BankText`, `AutoLog`): reading UAE bank texts on the phone, and the rules
/// for what gets logged (Auto26*). The banks, places and amounts are made up, in the shape UAE
/// banks' texts take.
final class AutoLogTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_797_000_000)

    private func read(_ s: String, file: StaticString = #filePath, line: UInt = #line) -> BankRead? {
        let r = BankText.read(s)
        guard case .read(let v) = r else {
            XCTFail("Expected a read, got \(r)", file: file, line: line)
            return nil
        }
        return v
    }

    private func skip(_ s: String) -> AutoSkip? {
        if case .skip(let why) = BankText.read(s) { return why }
        return nil
    }

    // MARK: Purchases

    func testThePurchaseOfAED45AtCarrefour() {
        let r = read("Purchase of AED 45.00 at CARREFOUR, DUBAI with card ending 1234. Avl Bal AED 5,210.40")
        XCTAssertEqual(r?.kind, .spend)
        XCTAssertEqual(r?.amount ?? 0, 45, accuracy: 0.001)
        XCTAssertEqual(r?.currency, "AED")
        XCTAssertEqual(r?.merchant, "CARREFOUR")
        XCTAssertEqual(r?.card, "1234")
        // The balance is never taken for the amount.
        XCTAssertEqual(r?.amounts.count, 1)
    }

    func testTheBoardsText() {
        let r = read("Palmera Bank: card purchase of AED 18.00 at KARAK HOUSE on Dec 12, 18:20.")
        XCTAssertEqual(r?.amount ?? 0, 18, accuracy: 0.001)
        XCTAssertEqual(r?.merchant, "KARAK HOUSE")
        XCTAssertEqual(r?.bank, "Palmera Bank")
    }

    func testADebitCardUsedForAnAmountWithTheBalanceAfterIt() {
        let r = read("Your Debit Card XXXX1234 was used for AED 64.50 at CARREFOUR MOE DUBAI AE on 12/12/2026 18:41. Available balance is AED 3,201.55")
        XCTAssertEqual(r?.amount ?? 0, 64.5, accuracy: 0.001)
        XCTAssertEqual(r?.merchant, "CARREFOUR MOE DUBAI AE")
        XCTAssertEqual(r?.card, "1234")
    }

    func testThousandsTheBankAndTheCreditLimit() {
        let r = read("Emirates NBD: Purchase of AED 1,234.50 with Credit Card ending 5678 at AMAZON.AE on 12-DEC-26. Avl Cr. Limit is AED 12,000.00")
        XCTAssertEqual(r?.amount ?? 0, 1234.5, accuracy: 0.001)
        XCTAssertEqual(r?.merchant, "AMAZON.AE")
        XCTAssertEqual(r?.bank, "Emirates NBD")
        XCTAssertEqual(r?.card, "5678")
    }

    func testATransactionOfAnAmountAtAFuelStation() {
        let r = read("Dear Customer, your ADCB Card ending 4321 has been used for a transaction of AED 120.00 at ADNOC 123 DUBAI AE. Avl limit AED 9,880.00")
        XCTAssertEqual(r?.amount ?? 0, 120, accuracy: 0.001)
        XCTAssertEqual(r?.merchant, "ADNOC 123 DUBAI AE")
        XCTAssertEqual(r?.bank, "ADCB")
    }

    func testDhsIsDirhams() {
        let r = read("Transaction of Dhs 35.75 at TALABAT.COM approved on your card **9876.")
        XCTAssertEqual(r?.currency, "AED")
        XCTAssertEqual(r?.amount ?? 0, 35.75, accuracy: 0.001)
        XCTAssertEqual(r?.merchant, "TALABAT.COM")
        XCTAssertEqual(r?.card, "9876")
    }

    func testSpentAtWithTheDateAfterThePlace() {
        let r = read("AED 10.00 spent at RTA PARKING on 12/12 using card ending 1111.")
        XCTAssertEqual(r?.amount ?? 0, 10, accuracy: 0.001)
        XCTAssertEqual(r?.merchant, "RTA PARKING")
    }

    func testACommaBeforeTwoDigitsIsADecimalPoint() {
        XCTAssertEqual(read("Your card ending 2222 was used for AED 45,50 at COSTA COFFEE.")?.amount ?? 0, 45.5, accuracy: 0.001)
        XCTAssertEqual(BankText.number("1,250") ?? 0, 1250, accuracy: 0.001)
        XCTAssertEqual(BankText.number("1,250.75") ?? 0, 1250.75, accuracy: 0.001)
    }

    func testAPlaceWithOfInItsName() {
        XCTAssertEqual(read("Purchase at HOUSE OF CHAI of AED 22.00 on 12/12")?.merchant, "HOUSE OF CHAI")
    }

    func testAMerchantField() {
        let r = read("Merchant: KARAK HOUSE Amount: AED 18.00 Card: XXXX1234 Purchase")
        XCTAssertEqual(r?.merchant, "KARAK HOUSE")
        XCTAssertEqual(r?.amount ?? 0, 18, accuracy: 0.001)
    }

    func testArabicDigitsAndDirhams() {
        let r = read("تم شراء بمبلغ ٤٥٫٠٠ درهم")
        XCTAssertEqual(r?.amount ?? 0, 45, accuracy: 0.001)
        XCTAssertEqual(r?.currency, "AED")
    }

    func testAPurchaseAbroadKeepsEveryAmount() {
        let r = read("Your card ending 1234 was charged USD 12.99 at NETFLIX.COM (AED 47.71).")
        XCTAssertEqual(r?.currency, "USD")
        XCTAssertEqual(r?.merchant, "NETFLIX.COM")
        XCTAssertEqual(r?.amounts.count, 2)
        // In the household's currency: the AED amount the text gives.
        guard let got = r else { return }
        let local = AutoLog.localize(got, to: "AED")
        XCTAssertEqual(local.amount ?? 0, 47.71, accuracy: 0.001)
        XCTAssertNil(local.foreign)
    }

    func testAPurchaseAbroadWithoutYourCurrencyIsAsked() {
        guard let r = read("Purchase of USD 20.00 at BOOKSHOP LONDON with card ending 1234") else { return }
        let local = AutoLog.localize(r, to: "AED")
        XCTAssertNil(local.amount)
        XCTAssertEqual(local.foreign, AutoMoney(value: 20, currency: "USD"))
    }

    // MARK: Refunds: money back

    func testARefundIsMoneyBack() {
        let r = read("Refund of AED 50.00 from NOON has been credited to your card ending 1234.")
        XCTAssertEqual(r?.kind, .refund)
        XCTAssertEqual(r?.amount ?? 0, 50, accuracy: 0.001)
        XCTAssertEqual(r?.merchant, "NOON")
        XCTAssertEqual(read("AED 89.00 reversal received from CARREFOUR on your card ending 1111")?.kind, .refund)
    }

    func testARefundsEntryIsIncomeNotAnExpense() {
        let t = AutoLog.entry(kind: .refund, amount: 50, merchant: "NOON", cat: "shopping", who: .a, acct: "c1",
                              date: "2026-12-12", via: "text", ask: "jar", at: t0)
        XCTAssertEqual(t.type, .income)
        XCTAssertEqual(t.cat, "income")
        XCTAssertNil(t.ask, "A refund never asks for a jar")
        XCTAssertEqual(t.name, "Noon")
        XCTAssertEqual(t.source, "auto")
    }

    // MARK: Ignored

    func testDeclinedPaymentsAreIgnored() {
        XCTAssertEqual(skip("Your transaction of AED 200.00 at ZARA DUBAI MALL was declined due to insufficient funds."), .declined)
        XCTAssertEqual(skip("Purchase of AED 75.00 at LULU was unsuccessful."), .declined)
    }

    func testOneTimeCodesAreIgnored() {
        XCTAssertEqual(skip("Dear customer, 482913 is the OTP for your transaction of AED 1,200.00 at NOON.COM. Do not share."), .code)
        XCTAssertEqual(skip("OTP for purchase of AED 45.00 at AMAZON on card ending 1234 is 556677. Valid for 5 minutes."), .code)
        XCTAssertEqual(skip("Your verification code is 1234"), .code)
        XCTAssertEqual(skip("Use 908172 as your one-time password for the online purchase of AED 300.00"), .code)
    }

    func testAPurchaseWithAnOTPWarningIsStillAPurchase() {
        XCTAssertEqual(read("Purchase of AED 45.00 at LULU. Never share your OTP with anyone.")?.merchant, "LULU")
    }

    func testMoneyComingInAndCashAreNotSpending() {
        XCTAssertEqual(skip("Salary of AED 15,000.00 has been credited to your account XXXX4455."), .incoming)
        XCTAssertEqual(skip("We have received your payment of AED 2,000.00 towards your credit card ending 1234. Thank you."), .incoming)
        XCTAssertEqual(skip("Cash withdrawal of AED 500.00 at ATM DUBAI MALL from your account."), .withdrawal)
        XCTAssertEqual(skip("Hi! Your parcel is on the way."), .notMoney)
        XCTAssertEqual(skip(""), .notMoney)
    }

    func testOnlyTheParsedFieldsComeBack() {
        // BankRead has no field for the message: the text can't be kept by accident.
        let r = read("Purchase of AED 45.00 at CARREFOUR with card ending 1234")
        let mirror = Mirror(reflecting: r as Any)
        let fields: [String] = mirror.children.first.map { Mirror(reflecting: $0.value).children.compactMap(\.label) } ?? []
        XCTAssertEqual(Set(fields), ["kind", "amount", "currency", "merchant", "bank", "card", "amounts"])
    }

    // MARK: Card payments from Wallet

    func testWalletsAmountAsShortcutsPassesIt() {
        XCTAssertEqual(AutoLog.amount(fromShortcut: "AED 64.50"), AutoMoney(value: 64.5, currency: "AED"))
        XCTAssertEqual(AutoLog.amount(fromShortcut: "64.50"), AutoMoney(value: 64.5, currency: nil))
        XCTAssertEqual(AutoLog.amount(fromShortcut: "64,50"), AutoMoney(value: 64.5, currency: nil))
        XCTAssertEqual(AutoLog.amount(fromShortcut: "1,250 AED"), AutoMoney(value: 1250, currency: "AED"))
        XCTAssertEqual(AutoLog.amount(fromShortcut: "$12.99"), AutoMoney(value: 12.99, currency: "USD"))
        XCTAssertNil(AutoLog.amount(fromShortcut: ""))
        XCTAssertNil(AutoLog.amount(fromShortcut: nil))
        XCTAssertEqual(AutoLog.amount(fromShortcut: "0")?.value ?? -1, 0, accuracy: 0.001)
    }

    // MARK: Places

    func testPlacesAreRememberedByTheirTellingWords() {
        XCTAssertEqual(AutoLog.merchantKey("CARREFOUR MOE DUBAI AE"), "CARREFOUR MOE")
        XCTAssertEqual(AutoLog.merchantKey("Carrefour"), "CARREFOUR")
        XCTAssertEqual(AutoLog.merchantKey("KARAK HOUSE LLC"), "KARAK HOUSE")
        XCTAssertEqual(AutoLog.merchantKey("Karak House"), "KARAK HOUSE")
        XCTAssertEqual(AutoLog.merchantKey("ADNOC 123 DUBAI AE"), "ADNOC")
        XCTAssertEqual(AutoLog.merchantKey("McDonald's"), "MCDONALDS")
    }

    func testPlaceNamesForEntries() {
        XCTAssertEqual(AutoLog.displayName("KARAK HOUSE"), "Karak House")
        XCTAssertEqual(AutoLog.displayName("KFC"), "KFC")
        XCTAssertEqual(AutoLog.displayName("ADNOC 123 DUBAI AE"), "Adnoc")
        XCTAssertEqual(AutoLog.displayName("Karak House"), "Karak House")
    }

    func testTheSamePlaceFromATextAndFromWallet() {
        XCTAssertTrue(AutoLog.sameMerchant("CARREFOUR MOE DUBAI AE", "Carrefour"))
        XCTAssertTrue(AutoLog.sameMerchant("KARAK HOUSE", "Karak House"))
        XCTAssertFalse(AutoLog.sameMerchant("LULU", "Carrefour"))
        XCTAssertFalse(AutoLog.sameMerchant(nil, "Carrefour"))
    }

    func testANewPlaceAsksOnceThenFilesItself() {
        var memory: [String: String] = [:]
        XCTAssertNil(AutoLog.category(for: "KARAK HOUSE", memory: memory))
        memory[AutoLog.merchantKey("KARAK HOUSE")] = "dining"
        XCTAssertEqual(AutoLog.category(for: "Karak House", memory: memory), "dining")
        XCTAssertEqual(AutoLog.category(for: "KARAK HOUSE LLC DUBAI", memory: memory), "dining")
        // Another branch of a remembered place.
        memory[AutoLog.merchantKey("CARREFOUR MOE")] = "groceries"
        XCTAssertEqual(AutoLog.category(for: "CARREFOUR CITY CENTRE", memory: memory), "groceries")
    }

    func testANewPlacesEntryAsksForItsJar() {
        let h = Household.new(uid: "u", nameA: "Bashar", nameB: "Eman", currency: "AED")
        let t = AutoLog.entry(kind: .spend, amount: 18, merchant: "KARAK HOUSE", cat: AutoLog.fallbackCategory("KARAK HOUSE", h),
                              who: .a, acct: "c1", date: "2026-12-12", via: "text", ask: "jar", at: t0)
        XCTAssertEqual(t.type, .expense)
        XCTAssertEqual(t.ask, "jar")
        XCTAssertEqual(t.via, "text")
        XCTAssertEqual(t.cat, "dining", "Karak is a first guess for Dining out")
        XCTAssertEqual(t.name, "Karak House")
        XCTAssertEqual(AutoLog.fallbackCategory("SOMEWHERE NEW", h), "shopping")
    }

    func testFirstGuesses() {
        XCTAssertEqual(AutoLog.guess("CARREFOUR MOE"), "groceries")
        XCTAssertEqual(AutoLog.guess("ENOC 1022"), "transport")
        XCTAssertEqual(AutoLog.guess("STARBUCKS DUBAI MALL"), "dining")
        XCTAssertEqual(AutoLog.guess("NETFLIX.COM"), "subs")
        XCTAssertNil(AutoLog.guess("ZZZ TRADING"))
    }

    // MARK: Counting once, waiting for an amount

    private func item(_ s: AutoSource, _ amount: Double?, _ place: String?, at seconds: TimeInterval,
                      state: AutoState = .logged, id: String? = nil) -> AutoItem {
        AutoItem(id: id ?? UUID().uuidString, source: s, kind: .spend, amount: amount, currency: amount == nil ? nil : "AED",
                 merchant: place, at: t0.addingTimeInterval(seconds), state: state)
    }

    func testANewPaymentIsLogged() {
        XCTAssertEqual(AutoLog.decide(item(.text, 18, "KARAK HOUSE", at: 0, state: .unsent), among: []), .log)
    }

    func testATextAndAnApplePayTapWithTheSameAmountAreCountedOnce() {
        let pay = item(.pay, 64.5, "Carrefour", at: 0, id: "pay")
        let text = item(.text, 64.5, "CARREFOUR MOE DUBAI", at: 60, state: .unsent)
        XCTAssertEqual(AutoLog.decide(text, among: [pay]), .join("pay"))
        // And the other way round.
        let text2 = item(.text, 64.5, "CARREFOUR", at: 0, id: "text")
        let pay2 = item(.pay, 64.5, "Carrefour", at: 540, state: .unsent)
        XCTAssertEqual(AutoLog.decide(pay2, among: [text2]), .join("text"))
    }

    func testTwoFromTheSameSourceNeverJoin() {
        let first = item(.text, 64.5, "CARREFOUR", at: 0)
        let second = item(.text, 64.5, "CARREFOUR", at: 30, state: .unsent)
        XCTAssertEqual(AutoLog.decide(second, among: [first]), .log)
        let tap1 = item(.pay, 20, "Parking", at: 0)
        let tap2 = item(.pay, 20, "Parking", at: 10, state: .unsent)
        XCTAssertEqual(AutoLog.decide(tap2, among: [tap1]), .log)
    }

    func testDifferentAmountsOrMoreThanTenMinutesApartAreTwoPayments() {
        let pay = item(.pay, 64.5, "Carrefour", at: 0)
        XCTAssertEqual(AutoLog.decide(item(.text, 64.0, "CARREFOUR", at: 60, state: .unsent), among: [pay]), .log)
        XCTAssertEqual(AutoLog.decide(item(.text, 64.5, "CARREFOUR", at: 601, state: .unsent), among: [pay]), .log)
        XCTAssertEqual(AutoLog.decide(item(.text, 64.5, "CARREFOUR", at: 600, state: .unsent), among: [pay]), .join(pay.id))
    }

    func testAlreadyJoinedHalvesDontJoinAgain() {
        var pay = item(.pay, 64.5, "Carrefour", at: 0)
        pay.twinId = "something"
        XCTAssertEqual(AutoLog.decide(item(.text, 64.5, "CARREFOUR", at: 30, state: .unsent), among: [pay]), .log)
    }

    func testATapWithNoAmountWaits() {
        XCTAssertEqual(AutoLog.decide(item(.pay, nil, "Lulu", at: 0, state: .unsent), among: []), .wait)
        XCTAssertEqual(AutoLog.decide(item(.pay, 0, "Lulu", at: 0, state: .unsent), among: []), .wait)
    }

    func testTheBankTextFillsInTheWaitingTap() {
        let waiting = item(.pay, nil, "Lulu", at: 0, state: .needsAmount, id: "w")
        XCTAssertEqual(AutoLog.decide(item(.text, 86, "LULU HYPERMARKET", at: 70, state: .unsent), among: [waiting]), .fill("w"))
        // One tap waiting and the text names no place (or another spelling): still that tap.
        XCTAssertEqual(AutoLog.decide(item(.text, 86, nil, at: 70, state: .unsent), among: [waiting]), .fill("w"))
    }

    func testWithTwoTapsWaitingTheTextFillsTheSamePlace() {
        let lulu = item(.pay, nil, "Lulu", at: 0, state: .needsAmount, id: "lulu")
        let enoc = item(.pay, nil, "ENOC", at: 20, state: .needsAmount, id: "enoc")
        XCTAssertEqual(AutoLog.decide(item(.text, 86, "LULU HYPERMARKET", at: 70, state: .unsent), among: [enoc, lulu]), .fill("lulu"))
    }

    func testATapWithNoAmountAfterItsTextRidesOnIt() {
        let text = item(.text, 86, "LULU HYPERMARKET", at: 0, id: "t")
        XCTAssertEqual(AutoLog.decide(item(.pay, nil, "Lulu", at: 30, state: .unsent), among: [text]), .join("t"))
    }

    func testTheAmountIsAskedAfterTwoMinutes() {
        let waiting = item(.pay, nil, "Lulu", at: 0, state: .needsAmount)
        XCTAssertFalse(AutoLog.asksAmount(waiting, now: t0.addingTimeInterval(119)))
        XCTAssertTrue(AutoLog.asksAmount(waiting, now: t0.addingTimeInterval(120)))
        var abroad = item(.text, nil, "BOOKSHOP", at: 0, state: .needsAmount)
        abroad.foreign = 20
        XCTAssertTrue(AutoLog.asksAmount(abroad, now: t0), "A charge in another currency asks straight away")
        XCTAssertFalse(AutoLog.asksAmount(item(.pay, 10, "Lulu", at: 0), now: t0.addingTimeInterval(500)))
    }

    func testOldItemsArePruned() {
        let now = t0.addingTimeInterval(3 * 86_400)
        let old = item(.text, 10, "A", at: 0)
        let waiting = item(.pay, nil, "B", at: 0, state: .needsAmount)
        let fresh = item(.text, 10, "C", at: 3 * 86_400 - 60)
        let kept = AutoLog.prune([old, waiting, fresh], now: now)
        XCTAssertEqual(Set(kept.map(\.id)), [waiting.id, fresh.id])
    }

    func testViaLabels() {
        XCTAssertEqual(AutoLog.via([.text]), "text")
        XCTAssertEqual(AutoLog.via([.pay]), "pay")
        XCTAssertEqual(AutoLog.via([.pay, .text]), "text+pay")
    }

    // MARK: The keypad's amounts

    func testUsualAndLastAmountsAtAPlace() {
        func tx(_ id: String, _ date: String, _ name: String, _ amt: Double) -> Tx {
            Tx(id: id, date: date, name: name, cat: "groceries", amt: amt, who: .joint, type: .expense, acct: "c")
        }
        let history = [tx("1", "2026-11-02", "Lulu", 86), tx("2", "2026-11-09", "LULU HYPERMARKET", 64), tx("3", "2026-11-16", "Lulu", 86),
                       tx("4", "2026-11-23", "Lulu", 112), tx("5", "2026-12-01", "Lulu", 40), tx("6", "2026-12-05", "Carrefour", 300)]
        XCTAssertEqual(AutoLog.usual(for: "Lulu", in: history), [86, 112, 40].sorted())
        XCTAssertEqual(AutoLog.last(for: "LULU", in: history) ?? 0, 40, accuracy: 0.001)
        XCTAssertEqual(AutoLog.usual(for: "Nowhere", in: history), [])
    }

    // MARK: The right card (Fix28Card)

    private let shared = Account(id: "shared", name: "Shared card", type: .card, who: .joint, last4: "0937", opening: 0)
    private let joint = Account(id: "joint", name: "Joint", type: .current, who: .joint, last4: "··4821", opening: 0)
    private let emans = Account(id: "emans", name: "Eman’s", type: .card, who: .b, last4: nil, opening: 0)
    private let savings = Account(id: "sav", name: "Savings", type: .save, who: .joint, last4: "7777", opening: 0)
    private let shares = Account(id: "inv", name: "Shares", type: .invest, who: .a, last4: "1111", opening: 0)
    private var accounts: [Account] { [joint, shared, emans, savings, shares] }

    func testTheCardsDigitsInMoreShapes() {
        XCTAssertEqual(read("Palmera Bank: Purchase of AED 18.00 at KARAK HOUSE with card ··0937.")?.card, "0937")
        XCTAssertEqual(read("Purchase of AED 18.00 at KARAK HOUSE with Credit Card 5678")?.card, "5678")
        XCTAssertEqual(read("Card •• 2210 was used for AED 64.00 at LULU")?.card, "2210")
        // As before.
        XCTAssertEqual(read("Your Debit Card XXXX1234 was used for AED 64.50 at CARREFOUR")?.card, "1234")
        XCTAssertNil(read("Card purchase of AED 1234.00 at IKEA")?.card)
    }

    func testTheCardsDigitsInWalletsCardName() {
        XCTAssertEqual(AutoLog.cardDigits(fromName: "Palmera Visa ••0937"), "0937")
        XCTAssertEqual(AutoLog.cardDigits(fromName: "Mastercard 0937"), "0937")
        XCTAssertEqual(AutoLog.cardDigits(fromName: "1234 5678 9012 2210"), "2210")
        XCTAssertNil(AutoLog.cardDigits(fromName: "Joint card"))
        XCTAssertNil(AutoLog.cardDigits(fromName: "Card 12"))
        XCTAssertNil(AutoLog.cardDigits(fromName: nil))
        XCTAssertEqual(AutoLog.lastFour("··0937"), "0937")
        XCTAssertNil(AutoLog.lastFour("937"))
    }

    func testAKnownCardFindsItsAccount() {
        XCTAssertEqual(AutoLog.matchCard("0937", accounts: accounts, memory: nil), .found("shared"))
        // The account keeps "··4821"; the digits still match.
        XCTAssertEqual(AutoLog.matchCard("4821", accounts: accounts, memory: nil), .found("joint"))
        XCTAssertEqual(AutoLog.matchCard("2210", accounts: accounts, memory: nil), .unknown("2210"))
        XCTAssertEqual(AutoLog.matchCard(nil, accounts: accounts, memory: nil), AutoCardMatch.none)
        // Investments never take a payment.
        XCTAssertEqual(AutoLog.matchCard("1111", accounts: accounts, memory: nil), .unknown("1111"))
    }

    func testAnAnsweredCardIsRememberedForBothPhones() {
        XCTAssertEqual(AutoLog.matchCard("2210", accounts: accounts, memory: ["2210": "emans"]), .found("emans"))
        // An account's own digits win over a remembered answer.
        XCTAssertEqual(AutoLog.matchCard("0937", accounts: accounts, memory: ["0937": "emans"]), .found("shared"))
        // A remembered account that's gone asks again.
        XCTAssertEqual(AutoLog.matchCard("2210", accounts: accounts, memory: ["2210": "gone"]), .unknown("2210"))
    }

    func testWhereAnAutomaticEntryGoes() {
        let found = AutoLog.placement(card: "0937", main: "joint", accounts: accounts, memory: nil, jarAsk: "jar")
        XCTAssertEqual(found.acct, "shared")
        XCTAssertEqual(found.ask, "jar")
        let unknown = AutoLog.placement(card: "2210", main: "joint", accounts: accounts, memory: nil, jarAsk: "jar")
        XCTAssertEqual(unknown.acct, "joint")
        XCTAssertEqual(unknown.ask, "card:2210")
        let none = AutoLog.placement(card: nil, main: "joint", accounts: accounts, memory: nil, jarAsk: nil)
        XCTAssertEqual(none.acct, "joint")
        XCTAssertNil(none.ask)
        XCTAssertEqual(AutoLog.askedCard("card:2210"), "2210")
        XCTAssertNil(AutoLog.askedCard("jar"))
        XCTAssertNil(AutoLog.askedCard(nil))
    }

    func testWhichCardIsThisOffersTheCardsItCouldBe() {
        // Cards and current accounts, the ones with no digits yet first; never savings or shares.
        XCTAssertEqual(AutoLog.cardChoices(accounts: accounts).map(\.id), ["emans", "joint", "shared"])
    }

    func testAnAnswerFromTheOtherPhoneOrANewCardMovesTheEntry() {
        let t = Tx(id: "auto-1", date: "2026-12-12", name: "Karak House", cat: "dining", amt: 18, who: .a, type: .expense,
                   acct: "joint", ask: "card:2210")
        XCTAssertNil(AutoLog.answeredCard(t, accounts: accounts, memory: nil))
        XCTAssertEqual(AutoLog.answeredCard(t, accounts: accounts, memory: ["2210": "emans"]), "emans")
        let newCard = Account(id: "new", name: "New card", type: .card, who: .a, last4: "2210", opening: 0)
        XCTAssertEqual(AutoLog.answeredCard(t, accounts: accounts + [newCard], memory: nil), "new")
        // Then the jar, if the place is still new.
        XCTAssertEqual(AutoLog.askAfterCard(t, places: nil), "jar")
        XCTAssertNil(AutoLog.askAfterCard(t, places: ["KARAK HOUSE": "dining"]))
        var refund = t
        refund.type = .income
        XCTAssertNil(AutoLog.askAfterCard(refund, places: nil))
    }

    func testARefundOnANewCardStillAsksWhichCard() {
        let refund = AutoLog.entry(kind: .refund, amount: 40, merchant: "NOON", cat: "shopping", who: .a, acct: "joint",
                                   date: "2026-12-12", via: "text", ask: "card:2210", at: t0)
        XCTAssertEqual(refund.ask, "card:2210")
        let noJar = AutoLog.entry(kind: .refund, amount: 40, merchant: "NOON", cat: "shopping", who: .a, acct: "joint",
                                  date: "2026-12-12", via: "text", ask: "jar", at: t0)
        XCTAssertNil(noJar.ask)
    }

    func testPickingByHandAnswersWhatsAsked() {
        let t = Tx(id: "auto-1", date: "2026-12-12", name: "Karak House", cat: "dining", amt: 18, who: .a, type: .expense,
                   acct: "joint", ask: "card:2210")
        XCTAssertEqual(AutoLog.askAfterEdit(t, cat: "groceries", acct: "joint"), "card:2210")
        XCTAssertNil(AutoLog.askAfterEdit(t, cat: "dining", acct: "shared"))
        var jar = t
        jar.ask = "jar"
        XCTAssertEqual(AutoLog.askAfterEdit(jar, cat: "dining", acct: "shared"), "jar")
        XCTAssertNil(AutoLog.askAfterEdit(jar, cat: "groceries", acct: "joint"))
        XCTAssertNil(AutoLog.askAfterEdit(nil, cat: "dining", acct: "joint"))
    }

    // MARK: What Settings heard (Fix28Set)

    func testASpendingTextWithNoAmountStillGivesThePlace() {
        let r = BankText.readWithoutAmount("Palmera Bank: Your card ending 2210 was used at KARAK HOUSE.")
        XCTAssertEqual(r?.merchant, "KARAK HOUSE")
        XCTAssertEqual(r?.bank, "Palmera Bank")
        XCTAssertEqual(r?.card, "2210")
        XCTAssertEqual(r?.amount, 0)
        // Only for spending with no amount.
        XCTAssertNil(BankText.readWithoutAmount("Purchase of AED 45.00 at CARREFOUR"))
        XCTAssertNil(BankText.readWithoutAmount("Your OTP is 123456"))
    }

    func testTheThreeStates() {
        func heard(_ o: AutoHeard.Outcome) -> AutoHeard { AutoHeard(outcome: o, at: t0) }
        XCTAssertEqual(AutoHeardState.of(nil), .listening)
        XCTAssertEqual(AutoHeardState.of(heard(.ignored)), .listening)
        XCTAssertEqual(AutoHeardState.of(heard(.logged)), .logged)
        XCTAssertEqual(AutoHeardState.of(heard(.noAmount)), .noAmount)
        XCTAssertEqual(AutoHeardState.of(heard(.waiting)), .noAmount)
    }

    func testThePartsRead() {
        let logged = AutoLog.readParts(bank: "Palmera Bank", currency: "AED", amount: 64, merchant: "KARAK HOUSE", card: "0937")
        XCTAssertEqual(logged.map(\.text).joined(separator: " "), "Palmera Bank: AED 64.00 at Karak House with card ··0937")
        XCTAssertEqual(logged.filter { $0.mark != .plain }.map(\.mark), [.amount, .place, .card])
        let missing = AutoLog.readParts(bank: nil, currency: nil, amount: nil, merchant: "KARAK HOUSE", card: nil)
        XCTAssertEqual(missing.map(\.text).joined(separator: " "), "Your bank: Your card was used at Karak House no amount")
        XCTAssertEqual(missing.filter { $0.mark != .plain }.map(\.mark), [.place, .missing])
    }
}
