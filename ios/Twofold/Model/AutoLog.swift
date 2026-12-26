import Foundation

// Automatic logging (Auto26*, Set26*, Today26*): what a bank's text message or a tapped card says,
// read on this phone, and the rules that decide what gets logged. Foundation only: the Mac app
// and the model tests (TwofoldModelTests) compile it too.
//
// Privacy: the message text itself is never kept, synced or logged. `BankText.read` returns only
// the parsed fields (spend or refund, amount, currency, place, the bank's name, the card's last
// four digits) and only those are stored (`AutoItem`, on this phone) or written (the entry).
//
// The rules:
// - One-time codes, verification codes and declined payments are ignored, and so are salary,
//   money coming in, transfers and cash withdrawals (they aren't spending).
// - A refund is money back: an income entry on the account, never an expense.
// - A tapped card with no amount (or 0) waits `amountWait` (2 minutes) for its bank text, then asks.
// - A text and a card tap with the same amount on this phone within `twinWindow` (10 minutes) are
//   one payment, counted once (they can be split later). Two from the same source never join.
// - A place not seen before asks for its category once; the answer is kept household-wide
//   (`Household.autoCats`, by `merchantKey`).

/// Where an automatic entry came from.
enum AutoSource: String, Codable, Equatable, CaseIterable {
    /// A bank's text message, or a bank app's notification: "Log from Bank Text".
    case text
    /// A tapped card in Wallet (the Apple Pay automation): "Log Card Payment".
    case pay
}

/// Spending, or money back (a refund: income on the account, never an expense).
enum AutoKind: String, Codable, Equatable {
    case spend, refund
}

/// Why a text was left alone. Nothing about it is kept.
enum AutoSkip: String, Equatable {
    /// A one-time password or verification code.
    case code
    /// The payment didn't go through.
    case declined
    /// Salary, a deposit, a transfer in, a card payment received.
    case incoming
    /// Cash from an ATM, or a transfer out: not spending.
    case withdrawal
    /// It looks like spending but has no amount.
    case noAmount
    /// Not about money at all.
    case notMoney
}

/// An amount and its currency code ("AED"; nil when the text gives none).
struct AutoMoney: Equatable {
    var value: Double
    var currency: String?
}

/// What Twofold read in a bank's text: only these fields, never the text.
struct BankRead: Equatable {
    var kind: AutoKind
    /// The payment's amount (the first amount in the text that isn't a balance or a limit).
    var amount: Double
    /// "AED", "USD" … (nil when the text gives none).
    var currency: String?
    /// The place, as the text writes it ("KARAK HOUSE").
    var merchant: String?
    /// The bank, when the text names one ("Emirates NBD").
    var bank: String?
    /// The card's last four digits, when the text gives them.
    var card: String?
    /// Every amount in the text that isn't a balance or a limit, in order (a purchase abroad can
    /// give the charge in your own currency too).
    var amounts: [AutoMoney]
}

enum BankTextResult: Equatable {
    case read(BankRead)
    case skip(AutoSkip)

    var read: BankRead? {
        if case .read(let r) = self { return r }
        return nil
    }
}

// MARK: - Reading a bank text

enum BankText {
    /// Reads a bank's text (or a bank app's notification). The text is only looked at here; the
    /// result holds the parsed fields alone.
    static func read(_ raw: String) -> BankTextResult {
        let t: String = normalize(raw)
        guard !t.isEmpty else { return .skip(.notMoney) }
        let low: String = t.lowercased()
        if isCode(low) { return .skip(.code) }
        if matches(low, declined) { return .skip(.declined) }
        let kind: AutoKind
        if matches(low, refund) {
            kind = .refund
        } else if matches(low, incoming) {
            return .skip(.incoming)
        } else if matches(low, withdrawal) {
            return .skip(.withdrawal)
        } else if matches(low, spend) {
            kind = .spend
        } else {
            return .skip(.notMoney)
        }
        let money: [AutoMoney] = amounts(in: t)
        guard let first = money.first, first.value > 0 else { return .skip(.noAmount) }
        let read = BankRead(kind: kind, amount: first.value, currency: first.currency,
                            merchant: merchant(in: t, kind: kind), bank: bank(in: t), card: card(in: t),
                            amounts: money)
        return .read(read)
    }

    /// Western digits, plain spaces, one line.
    static func normalize(_ raw: String) -> String {
        var out: String = ""
        out.reserveCapacity(raw.count)
        for u in raw.unicodeScalars {
            let v: UInt32 = u.value
            if (0x0660...0x0669).contains(v) {
                out.unicodeScalars.append(Unicode.Scalar(v - 0x0660 + 48) ?? u)
            } else if (0x06F0...0x06F9).contains(v) {
                out.unicodeScalars.append(Unicode.Scalar(v - 0x06F0 + 48) ?? u)
            } else if v == 0x066B {
                out.append(".")
            } else if v == 0x066C {
                out.append(",")
            } else if v == 0x200F || v == 0x200E || v == 0x061C {
                // Direction marks (Arabic currency signs carry them): dropped.
                continue
            } else if CharacterSet.whitespacesAndNewlines.contains(u) {
                out.append(" ")
            } else {
                out.unicodeScalars.append(u)
            }
        }
        let parts: [Substring] = out.split(separator: " ", omittingEmptySubsequences: true)
        return parts.joined(separator: " ")
    }

    // MARK: Kinds

    // A one-time code: the code phrase with the code after it ("Your OTP is 123456", "OTP for
    // AED 45 at X is 123456"), "123456 is your OTP", or "Use 123456". A footer such as "Never
    // share your OTP with anyone" on a purchase text doesn't count.
    private static let codePhrase = "(?:otp|one[- ]?time ?(?:password|passcode|code|pin)|verification code|security code|authentication code|activation code|passcode|secure code)"
    private static let codes: [String] = [
        "\(codePhrase)\\s*(?:is|:|-)?\\s*\\d{4,8}\\b",
        "\\b\\d{4,8}\\b[^.]{0,20}\\b(?:is|as) (?:your|the) (?:otp|one[- ]?time|verification|security|authentication|passcode|secure)",
        "\\buse \\d{4,8}\\b",
        "\\b\\d{4,8} is (?:your|the)\\b",
        "\(codePhrase).{0,100}?\\bis\\s*:?\\s*\\d{4,8}\\b",
        "رمز التحقق|رمز التفعيل|رمز لمرة واحدة|كلمة المرور لمرة واحدة|كلمة مرور لمرة واحدة",
    ]
    private static let declined: [String] = [
        "declin", "not successful", "unsuccessful", "not approved", "\\brejected\\b", "\\bfailed\\b",
        "insufficient", "could not be (?:processed|completed)", "was not completed", "مرفوض", "رفض", "فشل",
    ]
    private static let refund: [String] = [
        "refund", "\\breversal\\b", "\\breversed\\b", "credited back", "money back", "chargeback", "استرداد", "مسترد",
    ]
    private static let incoming: [String] = [
        "\\bcredited\\b", "\\breceived\\b", "\\bdeposit(?:ed)?\\b", "\\bsalary\\b", "\\binward\\b",
        "thank you for your payment", "إيداع", "راتب",
    ]
    private static let withdrawal: [String] = [
        "\\batm\\b", "cash withdrawal", "\\bwithdrawn\\b", "\\bwithdrawal\\b", "\\btransfer(?:red)?\\b",
        "\\bremittance\\b", "سحب", "تحويل",
    ]
    private static let spend: [String] = [
        "purchase", "\\bspent\\b", "\\bspend\\b", "debited", "deducted", "\\bpaid\\b", "payment (?:of|to|at|for)",
        "transaction (?:of|at|for)", "\\btxn\\b", "\\btrx\\b", "\\bpos\\b", "\\bwas used\\b", "has been used",
        "\\bused (?:for|at)\\b", "\\bcharged\\b", "apple pay", "شراء", "خصم", "تم استخدام",
    ]

    static func isCode(_ low: String) -> Bool { matches(low, codes) }

    private static func matches(_ s: String, _ patterns: [String]) -> Bool {
        for p in patterns where first(p, in: s) != nil { return true }
        return false
    }

    // MARK: Amounts

    /// Currency words → codes. Longer spellings first, so "DHS" wins over "DH".
    private static let currencyWords: [(String, String)] = [
        ("DIRHAMS", "AED"), ("DIRHAM", "AED"), ("DHS", "AED"), ("DH", "AED"), ("د.إ", "AED"), ("درهم", "AED"),
        ("$", "USD"), ("€", "EUR"), ("£", "GBP"),
    ]
    private static let codesList: [String] = [
        "AED", "USD", "EUR", "GBP", "SAR", "QAR", "KWD", "BHD", "OMR", "INR", "PKR", "EGP", "JOD", "TRY", "CHF",
        "CAD", "AUD", "JPY", "CNY", "PHP", "LKR", "BDT", "SGD", "HKD", "THB", "MYR", "ZAR",
    ]
    private static var currencyPattern: String {
        let words: [String] = currencyWords.map { NSRegularExpression.escapedPattern(for: $0.0) }
        return (codesList + words).joined(separator: "|")
    }
    private static let numberPattern = "\\d{1,3}(?:,\\d{3})+(?:\\.\\d{1,3})?|\\d+(?:[.,]\\d{1,3})?"

    /// Every amount with a currency in the text, in order, leaving out balances and limits
    /// ("Avl Bal AED 5,000", "AED 12,000 available").
    static func amounts(in t: String) -> [AutoMoney] {
        let cur: String = currencyPattern
        let num: String = numberPattern
        let before = "(?<![A-Za-z])(\(cur))\\.?\\s?(\(num))"
        let after = "(\(num))\\s?(\(cur))(?![A-Za-z])"
        var found: [(loc: Int, end: Int, money: AutoMoney)] = []
        let ns = t as NSString
        for (pattern, curGroup, numGroup) in [(before, 1, 2), (after, 2, 1)] {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for m in re.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
                let whole: NSRange = m.range
                if found.contains(where: { whole.location < $0.end && $0.loc < whole.location + whole.length }) { continue }
                let c: String = ns.substring(with: m.range(at: curGroup))
                let n: String = ns.substring(with: m.range(at: numGroup))
                guard let v = number(n), v > 0 else { continue }
                if isBalance(ns, whole) { continue }
                found.append((loc: whole.location, end: whole.location + whole.length, money: AutoMoney(value: v, currency: code(c))))
            }
        }
        return found.sorted { $0.loc < $1.loc }.map { $0.money }
    }

    /// "1,234.50" → 1234.5; "45,50" → 45.5 (a comma before two digits is a decimal point).
    static func number(_ s: String) -> Double? {
        var n: String = s
        if n.contains(".") {
            n = n.replacingOccurrences(of: ",", with: "")
        } else if let comma = n.lastIndex(of: ",") {
            let tail: Int = n.distance(from: comma, to: n.endIndex) - 1
            n = tail == 3 ? n.replacingOccurrences(of: ",", with: "") : n.replacingOccurrences(of: ",", with: ".")
        }
        guard let v = Double(n), v.isFinite else { return nil }
        return (v * 100).rounded() / 100
    }

    /// A currency word as a code ("Dhs" → "AED").
    static func code(_ word: String) -> String {
        let up: String = word.uppercased()
        if let w = currencyWords.first(where: { $0.0.uppercased() == up }) { return w.1 }
        return up
    }

    private static func isBalance(_ ns: NSString, _ r: NSRange) -> Bool {
        let start: Int = max(0, r.location - 28)
        let prefix: String = ns.substring(with: NSRange(location: start, length: r.location - start)).lowercased()
        if first("(?:bal|balance|available|avl|avail|limit|outstanding|due)\\b[^0-9]{0,14}$", in: prefix) != nil { return true }
        let end: Int = r.location + r.length
        let suffix: String = ns.substring(with: NSRange(location: end, length: min(24, ns.length - end))).lowercased()
        return first("^\\s*(?:is\\s+)?(?:available|avl|avail|bal\\b|balance|limit|remaining)", in: suffix) != nil
    }

    // MARK: Place, bank, card

    /// Where a place's name ends: a comma, a full stop and a space, the end, or a word that
    /// starts what comes after it ("on Dec 12", "using card", "Avl Bal").
    private static var placeEnd: String {
        let words = "on|using|with|via|from|for|by|card|ref|txn|avl|avail|available|bal|balance|is|has|was|dated|date|in|amount|amt|approved|successful|completed"
        let cur: String = currencyPattern
        return "(?=$|[,;|]|\\.\\s|\\.$|\\s*\\(|\\s+(?:\(words))\\b|\\s+\\d{1,2}[-/]\\d{1,2}|\\s+of\\s+(?:\(cur))|\\s+(?:\(cur))\\.?\\s?\\d)"
    }

    /// The place, as written ("KARAK HOUSE"), or nil.
    static func merchant(in t: String, kind: AutoKind) -> String? {
        var patterns: [String] = ["\\bmerchant(?:\\s+name)?\\s*[:\\-]\\s*(.+?)(?=$|[,;|]|\\.\\s|\\s+(?:on|date|amount|amt|card|ref)\\b)"]
        if kind == .refund {
            patterns.append("\\b(?:from|by|at)\\s+(?!\\d)(?!your\\b)(?!the\\b)(.+?)\(placeEnd)")
        } else {
            patterns.append("\\bat\\s+(?!\\d)(?!your\\b)(.+?)\(placeEnd)")
            patterns.append("\\b(?:to|towards)\\s+(?!\\d)(?!your\\b)(?!the\\b)(.+?)\(placeEnd)")
        }
        for p in patterns {
            guard let s = capture(p, in: t) else { continue }
            let cleaned: String = s.trimmingCharacters(in: CharacterSet(charactersIn: " .-:*"))
            if cleaned.isEmpty || cleaned.allSatisfy({ $0.isNumber || $0 == " " }) { continue }
            return String(cleaned.prefix(48))
        }
        return nil
    }

    private static let banks: [(String, String)] = [
        ("emirates nbd", "Emirates NBD"), ("enbd", "Emirates NBD"), ("emirates islamic", "Emirates Islamic"),
        ("adcb", "ADCB"), ("first abu dhabi", "FAB"), ("fab", "FAB"), ("mashreq", "Mashreq"),
        ("dubai islamic", "DIB"), ("dib", "DIB"), ("adib", "ADIB"), ("rakbank", "RAKBANK"), ("rak bank", "RAKBANK"),
        ("commercial bank of dubai", "CBD"), ("cbd", "CBD"), ("hsbc", "HSBC"), ("citibank", "Citibank"),
        ("standard chartered", "Standard Chartered"), ("wio", "Wio"), ("liv", "Liv"), ("nbf", "NBF"),
        ("ajman bank", "Ajman Bank"), ("sharjah islamic", "Sharjah Islamic Bank"),
    ]

    /// The bank's name when the text has one: a bank Twofold knows, or the "Palmera Bank:" a
    /// text starts with.
    static func bank(in t: String) -> String? {
        let low: String = t.lowercased()
        for (word, name) in banks where first("\\b\(NSRegularExpression.escapedPattern(for: word))\\b", in: low) != nil {
            return name
        }
        return capture("^([A-Za-z][A-Za-z&. ]{0,24}?\\bbank)\\b", in: t)
    }

    /// The card's last four digits ("card ending 1234", "Card XXXX1234", "**1234").
    static func card(in t: String) -> String? {
        capture("(?:ending(?:\\s+(?:with|in))?|[x*]{2,}|card\\s+no\\.?|card\\s+number)\\s*[:\\-]?\\s*[x*]*\\s*(\\d{4})\\b", in: t)
    }

    // MARK: Regex helpers

    private static func first(_ pattern: String, in s: String) -> NSRange? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let r: NSRange = re.rangeOfFirstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length))
        return r.location == NSNotFound ? nil : r
    }

    private static func capture(_ pattern: String, in s: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else { return nil }
        let r: NSRange = m.range(at: 1)
        guard r.location != NSNotFound else { return nil }
        return ns.substring(with: r)
    }
}

// MARK: - What waits on this phone

/// Where an automatic payment is up to (on this phone).
enum AutoState: String, Codable, Equatable {
    /// A tapped card with no amount (or a charge in another currency): waits for its bank text,
    /// then asks (`AutoLog.asksAmount`).
    case needsAmount
    /// Read, but not written yet (the phone wasn't signed in, or didn't know the household):
    /// written when the app opens.
    case unsent
    /// Written: `txId` is its entry.
    case logged
    /// The other half of a payment counted once: it lives on `twinId`'s entry.
    case joined
    /// Put away without logging (the amount ask was dismissed).
    case dismissed
}

/// One automatic payment on this phone (the pending queue): the parsed fields only.
struct AutoItem: Codable, Identifiable, Equatable {
    var id: String
    var source: AutoSource
    var kind: AutoKind
    /// nil or 0: missing.
    var amount: Double?
    var currency: String?
    /// The place, as the text or Wallet wrote it.
    var merchant: String?
    var bank: String?
    var card: String?
    /// When it arrived on this phone.
    var at: Date
    var state: AutoState
    /// The entry it wrote (or, joined, nil: see `twinId`).
    var txId: String?
    /// The other half when a text and a card tap were counted once.
    var twinId: String?
    /// Counted once, not confirmed yet: Just in asks "Yes, one payment" / "No, they're two".
    var askTwin: Bool?
    /// "No, they're two payments": the second entry.
    var extraTxId: String?
    /// A charge in another currency, as the text gave it (the amount in yours is asked for).
    var foreign: Double?

    init(id: String = UUID().uuidString, source: AutoSource, kind: AutoKind = .spend, amount: Double?,
         currency: String? = nil, merchant: String? = nil, bank: String? = nil, card: String? = nil,
         at: Date, state: AutoState = .unsent) {
        self.id = id; self.source = source; self.kind = kind; self.amount = amount; self.currency = currency
        self.merchant = merchant; self.bank = bank; self.card = card; self.at = at; self.state = state
    }

    var hasAmount: Bool { (amount ?? 0) >= 0.005 }
}

/// What to do with an automatic payment that just arrived.
enum AutoDecision: Equatable {
    /// A new entry.
    case log
    /// No amount: wait for the bank text (then ask).
    case wait
    /// The bank text for a card tap that is waiting for its amount (this item's id): one payment.
    case fill(String)
    /// The other half of a payment already logged (this item's id): counted once.
    case join(String)
}

enum AutoLog {
    /// A card tap with no amount waits this long for its bank text before asking.
    static let amountWait: TimeInterval = 120
    /// A text and a card tap this close together, with the same amount, are one payment.
    static let twinWindow: TimeInterval = 600
    /// How long finished items stay on this phone (for the twin window and Just in).
    static let keep: TimeInterval = 2 * 86_400
    /// How long items still waiting (for an amount, or to be written) stay.
    static let keepWaiting: TimeInterval = 14 * 86_400

    /// What to do with `new`, given what arrived recently on this phone.
    static func decide(_ new: AutoItem, among recent: [AutoItem]) -> AutoDecision {
        let others: [AutoItem] = recent.filter { $0.id != new.id }
        func near(_ o: AutoItem) -> Bool { abs(o.at.timeIntervalSince(new.at)) <= twinWindow }
        func closer(_ a: AutoItem, _ b: AutoItem) -> Bool {
            abs(a.at.timeIntervalSince(new.at)) < abs(b.at.timeIntervalSince(new.at))
        }
        let written: (AutoItem) -> Bool = { $0.state == .logged || $0.state == .unsent }

        guard new.hasAmount else {
            // A card tap without an amount: its bank text may already be in.
            if new.source == .pay {
                let texts: [AutoItem] = others.filter {
                    $0.source == .text && $0.kind == .spend && $0.twinId == nil && written($0) && near($0)
                }
                let same: [AutoItem] = texts.filter { sameMerchant($0.merchant, new.merchant) }
                if let t = same.min(by: closer) ?? (new.merchant == nil && texts.count == 1 ? texts.first : nil) {
                    return .join(t.id)
                }
            }
            return .wait
        }
        guard let amt = new.amount else { return .wait }

        // A bank text for a card tap that is waiting for its amount.
        if new.source == .text && new.kind == .spend {
            let waiting: [AutoItem] = others.filter {
                $0.source == .pay && $0.state == .needsAmount && $0.twinId == nil && near($0) && $0.foreign == nil
            }
            let same: [AutoItem] = waiting.filter { sameMerchant($0.merchant, new.merchant) }
            if let w = same.min(by: closer) ?? (waiting.count == 1 ? waiting.first : nil) {
                return .fill(w.id)
            }
        }

        // The same payment from the other source: counted once. Never two from the same source.
        let twins: [AutoItem] = others.filter {
            $0.source != new.source && $0.kind == new.kind && $0.twinId == nil && written($0) && $0.hasAmount
                && abs(($0.amount ?? 0) - amt) < 0.005 && near($0) && sameCurrency($0.currency, new.currency)
        }
        if let t = twins.min(by: closer) { return .join(t.id) }
        return .log
    }

    /// Just in asks for the amount: a card tap after its 2 minutes, or a charge in another
    /// currency straight away.
    static func asksAmount(_ item: AutoItem, now: Date) -> Bool {
        guard item.state == .needsAmount else { return false }
        if item.foreign != nil || item.source == .text { return true }
        return now.timeIntervalSince(item.at) >= amountWait
    }

    /// Drops what's old: finished items after 2 days, waiting ones after 14; at most 200 kept.
    static func prune(_ items: [AutoItem], now: Date) -> [AutoItem] {
        let kept: [AutoItem] = items.filter { (i: AutoItem) -> Bool in
            let age: TimeInterval = now.timeIntervalSince(i.at)
            let waiting: Bool = i.state == .needsAmount || i.state == .unsent || (i.askTwin ?? false)
            return age < (waiting ? keepWaiting : keep)
        }
        let sorted: [AutoItem] = kept.sorted { $0.at > $1.at }
        return Array(sorted.prefix(200))
    }

    static func sameCurrency(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return true }
        return a.uppercased() == b.uppercased()
    }

    /// A text says "CARREFOUR MOE DUBAI", Wallet says "Carrefour": the same place. Unknown on
    /// either side doesn't count as the same.
    static func sameMerchant(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return false }
        let ka: String = merchantKey(a)
        let kb: String = merchantKey(b)
        guard !ka.isEmpty, !kb.isEmpty else { return false }
        if ka == kb { return true }
        let fa: String = ka.split(separator: " ").first.map(String.init) ?? ka
        let fb: String = kb.split(separator: " ").first.map(String.init) ?? kb
        return fa.count >= 3 && fa == fb
    }

    // MARK: Places

    /// Words that don't tell places apart: company forms, cities, countries.
    private static let noise: Set<String> = [
        "LLC", "L", "FZE", "FZCO", "FZ", "FZC", "CO", "LTD", "TRADING", "THE", "BRANCH", "BR", "DUBAI", "DXB",
        "ABU", "DHABI", "AUH", "SHARJAH", "SHJ", "AJMAN", "RAK", "FUJAIRAH", "AIN", "AE", "UAE", "ARE", "UNITED",
        "ARAB", "EMIRATES", "WWW", "COM", "LIMITED", "EST", "ESTABLISHMENT", "SHOP",
    ]

    /// The key a place is remembered by (household-wide): its first two telling words, in
    /// capitals ("Carrefour MOE Dubai" → "CARREFOUR MOE", "KARAK HOUSE LLC" → "KARAK HOUSE").
    /// Only A–Z, 0–9 and single spaces, so it's safe as a Firestore field name.
    static func merchantKey(_ s: String) -> String {
        let up: String = s.uppercased()
        var cleaned: String = ""
        for ch in up.unicodeScalars {
            if (ch.value >= 65 && ch.value <= 90) || (ch.value >= 48 && ch.value <= 57) {
                cleaned.unicodeScalars.append(ch)
            } else if ch == "'" || ch == "’" {
                continue
            } else {
                cleaned.append(" ")
            }
        }
        let words: [String] = cleaned.split(separator: " ").map(String.init).filter { w in
            !noise.contains(w) && !w.allSatisfy({ $0.isNumber }) && w.count >= 2
        }
        return words.prefix(2).joined(separator: " ")
    }

    /// The place's name for its entry: "KARAK HOUSE" → "Karak House", "KFC" stays, the city
    /// at the end goes ("CARREFOUR MOE, DUBAI AE" → "Carrefour Moe").
    static func displayName(_ s: String) -> String {
        var words: [String] = s.split(separator: " ").map(String.init)
        while let last = words.last, words.count > 1 {
            let bare: String = last.uppercased().trimmingCharacters(in: CharacterSet.punctuationCharacters)
            if noise.contains(bare) || bare.allSatisfy({ $0.isNumber }) { words.removeLast() } else { break }
        }
        let letters: String = words.joined().filter { $0.isLetter }
        let shouting: Bool = !letters.isEmpty && letters.allSatisfy { $0.isUppercase || !$0.isCased }
        guard shouting else { return words.joined(separator: " ") }
        let out: [String] = words.map { (w: String) -> String in
            let ls: Int = w.filter { $0.isLetter }.count
            if ls <= 3 { return w }
            return w.prefix(1).uppercased() + w.dropFirst().lowercased()
        }
        return out.joined(separator: " ")
    }

    /// The category this household gave the place, if it did.
    static func category(for merchant: String?, memory: [String: String]?) -> String? {
        guard let merchant, let memory, !memory.isEmpty else { return nil }
        let key: String = merchantKey(merchant)
        guard !key.isEmpty else { return nil }
        if let c = memory[key] { return c }
        let first: String = key.split(separator: " ").first.map(String.init) ?? key
        guard first.count >= 4 else { return nil }
        let hit: String? = memory.keys.sorted().first { (k: String) -> Bool in
            (k.split(separator: " ").first.map(String.init) ?? k) == first
        }
        return hit.flatMap { memory[$0] }
    }

    /// A first guess for a new place, from well-known names (the Just in highlights it).
    /// One of the built-in category ids, or nil.
    static func guess(_ merchant: String?) -> String? {
        guard let merchant else { return nil }
        let up: String = " " + merchant.uppercased() + " "
        let table: [(String, [String])] = [
            ("groceries", ["CARREFOUR", "LULU", "SPINNEYS", "WAITROSE", "UNION COOP", "CHOITHRAM", "GRANDIOSE", "VIVA ",
                           "NESTO", "AL MAYA", "WEST ZONE", "KIBSONS", "INSTASHOP", "SUPERMARKET", "HYPERMARKET", "GROCER"]),
            ("transport", ["ENOC", "ADNOC", "EMARAT", "EPPCO", "CAREEM", "UBER", " RTA", "SALIK", " NOL ", "PARKIN",
                           "MAWAQIF", "PARKING", "TAXI", "PETROL", "FUEL"]),
            ("dining", ["TALABAT", "DELIVEROO", "KARAK", "CAFE", "COFFEE", "STARBUCKS", "COSTA", "TIM HORTONS",
                        "MCDONALD", " KFC ", "RESTAURANT", "SHAWARMA", "PIZZA", "BURGER", "BAKERY", "KITCHEN", "GRILL"]),
            ("health", ["PHARMACY", " ASTER ", "BOOTS", "CLINIC", "HOSPITAL", "MEDICAL", "DENTAL"]),
            ("utilities", ["DEWA", "SEWA", "ADDC", "FEWA", "ETISALAT", " DU ", "EMPOWER", "VIRGIN MOBILE"]),
            ("subs", ["NETFLIX", "SPOTIFY", "APPLE.COM", "ICLOUD", " OSN", "SHAHID", "YOUTUBE", "ANGHAMI", "DISNEY"]),
            ("fun", [" VOX ", "REEL CINEMA", "CINEMA", "NOVO", "BOWLING"]),
            ("shopping", ["AMAZON", "NOON", "IKEA", "CENTREPOINT", " MAX ", "H&M", "ZARA", "SHARAF DG", "VIRGIN MEGASTORE"]),
        ]
        for (cat, words) in table where words.contains(where: { up.contains($0) }) { return cat }
        return nil
    }

    // MARK: Amounts on the keypad

    /// What's usually spent at a place (up to `limit`, smallest first): the amounts its entries
    /// had most often, most recent first among equals.
    static func usual(for name: String, in tx: [Tx], limit: Int = 3) -> [Double] {
        let key: String = merchantKey(name)
        guard !key.isEmpty else { return [] }
        var count: [Double: Int] = [:]
        var latest: [Double: String] = [:]
        for t in tx where t.type == .expense && merchantKey(t.name) == key {
            let a: Double = (t.amt * 100).rounded() / 100
            count[a, default: 0] += 1
            if t.date > (latest[a] ?? "") { latest[a] = t.date }
        }
        let ranked: [Double] = count.keys.sorted { (x: Double, y: Double) -> Bool in
            let cx: Int = count[x] ?? 0
            let cy: Int = count[y] ?? 0
            if cx != cy { return cx > cy }
            return (latest[x] ?? "") > (latest[y] ?? "")
        }
        return Array(ranked.prefix(limit)).sorted()
    }

    /// The last amount spent at a place ("Same as last time · 86").
    static func last(for name: String, in tx: [Tx]) -> Double? {
        let key: String = merchantKey(name)
        guard !key.isEmpty else { return nil }
        let hits: [Tx] = tx.filter { $0.type == .expense && merchantKey($0.name) == key }
        let best: Tx? = hits.max { (a: Tx, b: Tx) -> Bool in
            if a.date != b.date { return a.date < b.date }
            return (a.createdAt ?? .distantPast) < (b.createdAt ?? .distantPast)
        }
        return best?.amt
    }

    // MARK: Currencies

    /// The amount in the household's currency: the read amount when it's in that currency (or
    /// gives none); else another amount in the text that is; else nil (Just in asks), with the
    /// foreign charge.
    static func localize(_ read: BankRead, to currency: String) -> (amount: Double?, foreign: AutoMoney?) {
        let home: String = currency.uppercased()
        if sameCurrency(read.currency, home) { return (read.amount, nil) }
        if let local = read.amounts.first(where: { ($0.currency ?? "").uppercased() == home }) { return (local.value, nil) }
        return (nil, AutoMoney(value: read.amount, currency: read.currency))
    }

    /// A card payment's amount as Shortcuts passes it: "AED 64.50", "64.50", "64,50", "د.إ.‏ 64.50".
    static func amount(fromShortcut raw: String?) -> AutoMoney? {
        guard let raw else { return nil }
        let t: String = BankText.normalize(raw)
        guard !t.isEmpty else { return nil }
        if let m = BankText.amounts(in: t).first { return m }
        guard let re = try? NSRegularExpression(pattern: "\\d{1,3}(?:,\\d{3})+(?:\\.\\d{1,3})?|\\d+(?:[.,]\\d{1,3})?") else { return nil }
        let ns = t as NSString
        guard let m = re.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)),
              let v = BankText.number(ns.substring(with: m.range)) else { return nil }
        return AutoMoney(value: v, currency: nil)
    }

    // MARK: Entries

    /// How an entry got here, on its Just in row: "text", "pay" or both ("text+pay", counted once).
    static func via(_ sources: [AutoSource]) -> String {
        let has: (AutoSource) -> Bool = { s in sources.contains(s) }
        if has(.text) && has(.pay) { return "text+pay" }
        return has(.pay) ? "pay" : "text"
    }

    /// The entry for an automatic payment. A refund is income on the account (never an expense);
    /// `ask` is "jar" when the place is new (Just in asks for its category once).
    static func entry(kind: AutoKind, amount: Double, merchant: String?, cat: String, who: Who, acct: String,
                      date: String, via: String, ask: String?, at: Date) -> Tx {
        let place: String = merchant.map(displayName) ?? ""
        let refund: Bool = kind == .refund
        let name: String = place.isEmpty ? (refund ? "Refund" : "Card payment") : place
        return Tx(id: "", date: date, name: name, cat: refund ? "income" : cat, amt: (amount * 100).rounded() / 100,
                  who: who, type: refund ? .income : .expense, note: refund ? "Refund" : nil, billId: nil, acct: acct,
                  to: nil, pot: nil, potDir: nil, createdAt: at, debtId: nil, debtPart: nil, importId: nil,
                  source: "auto", via: via, ask: refund ? nil : ask)
    }

    /// The category a new place is filed in until someone picks: the guess, else Shopping, else
    /// the household's first everyday category.
    static func fallbackCategory(_ merchant: String?, _ h: Household) -> String {
        let cats: [Category] = Catalog.effective(h).filter { $0.group != .personal }
        if let g = guess(merchant), cats.contains(where: { $0.id == g }) { return g }
        if cats.contains(where: { $0.id == "shopping" }) { return "shopping" }
        return (cats.first(where: { $0.variable }) ?? cats.first)?.id ?? "shopping"
    }
}
