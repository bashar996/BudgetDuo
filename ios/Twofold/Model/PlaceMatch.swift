import Foundation

// Log spending fills itself in (Round 28: Fix28Log, Fix28LogNew). Foundation only: the Mac app
// and the model tests (TwofoldModelTests) compile it too.
//
// The rules:
// - A known place is one with an earlier spend of the same name, ignoring case and spaces
//   ("karak house" = "Karak House" = "KarakHouse"), or one with a saved Just in rule
//   (`Household.autoCats`, by `AutoLog.merchantKey`). It brings back the jar, the person and the
//   account of its latest spend ("✨ Like last time"); a rule alone brings back its jar, and the
//   person and account of the latest spend at that place when there is one.
// - A new place picks no jar ("Which jar?"): Save waits until one is picked. Who is this phone's
//   person and Paid from the account last used.
// - Whatever was picked by hand (or given by the page that opened Log spending) is never changed
//   by a later match.
// - Entries still waiting for their jar on Just in (`Tx.ask`) don't count: their jar is a guess.

/// What a known place brings back.
struct PlaceHit: Equatable {
    /// The jar (a category id the household has).
    var cat: String
    /// Who logged its latest spend (nil: no spend there yet, only a Just in rule).
    var who: Who?
    /// The account its latest spend was paid from (nil: none, or that account is gone).
    var acct: String?
    /// True when an earlier spend of the same name matched; false for a Just in rule.
    var fromEntry: Bool
}

/// Which of jar, who and paid from were picked by hand, so a place match leaves them alone.
struct PlacePicks: OptionSet, Equatable {
    let rawValue: Int
    static let jar = PlacePicks(rawValue: 1)
    static let who = PlacePicks(rawValue: 2)
    static let acct = PlacePicks(rawValue: 4)
}

/// Jar, who and paid from as Log spending holds them. `cat` "" means no jar picked yet.
struct PlaceChoice: Equatable {
    var cat: String
    var who: Who
    var acct: String
}

enum PlaceMatch {
    /// The name as places are compared: lower case, no spaces ("Karak  House " → "karakhouse").
    static func key(_ name: String) -> String {
        String(name.lowercased().filter { !$0.isWhitespace })
    }

    /// `a` is newer than `b`: a later date, then made later.
    static func newer(_ a: Tx, _ b: Tx) -> Bool {
        if a.date != b.date { return a.date > b.date }
        return (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
    }

    private static func latest(_ list: [Tx]) -> Tx? {
        var best: Tx?
        for t in list {
            if let b = best {
                if newer(t, b) { best = t }
            } else {
                best = t
            }
        }
        return best
    }

    /// Spends whose jar can be brought back: expenses in a jar the household still has, not
    /// still waiting for their jar on Just in.
    private static func usable(_ tx: [Tx], jars: Set<String>) -> [Tx] {
        tx.filter { (t: Tx) -> Bool in t.type == .expense && t.ask == nil && jars.contains(t.cat) }
    }

    /// The place typed, if it's known. `jars`: the household's category ids; `accounts`: the
    /// accounts a spend can be paid from (an account that's gone isn't brought back).
    static func find(_ name: String, in tx: [Tx], rules: [String: String]?, jars: Set<String>,
                     accounts: Set<String>) -> PlaceHit? {
        let k: String = key(name)
        guard !k.isEmpty else { return nil }
        let spends: [Tx] = usable(tx, jars: jars)
        if let t = latest(spends.filter { key($0.name) == k }) {
            let acct: String? = accounts.contains(t.acct) ? t.acct : nil
            return PlaceHit(cat: t.cat, who: t.who, acct: acct, fromEntry: true)
        }
        guard let cat = AutoLog.category(for: name, memory: rules), jars.contains(cat) else { return nil }
        let mk: String = AutoLog.merchantKey(name)
        let same: Tx? = mk.isEmpty ? nil : latest(spends.filter { AutoLog.merchantKey($0.name) == mk })
        let acct: String? = same.flatMap { accounts.contains($0.acct) ? $0.acct : nil }
        return PlaceHit(cat: cat, who: same?.who, acct: acct, fromEntry: false)
    }

    /// Jar, who and paid from for the place typed: a known place's, else no jar, `me` and
    /// `lastAcct`. Anything in `picks` stays as it is.
    static func apply(_ hit: PlaceHit?, to current: PlaceChoice, picks: PlacePicks, me: Who,
                      lastAcct: String) -> PlaceChoice {
        var out: PlaceChoice = current
        if !picks.contains(.jar) { out.cat = hit?.cat ?? "" }
        if !picks.contains(.who) { out.who = hit?.who ?? me }
        if !picks.contains(.acct) { out.acct = hit?.acct ?? lastAcct }
        return out
    }

    /// Spends logged by hand: not a bill or loan payment, not from a statement.
    private static func byHand(_ t: Tx) -> Bool {
        t.type == .expense && t.billId == nil && t.debtId == nil && t.source != "import"
    }

    /// The account spending was last paid from: the newest spend `me` made (by when it was
    /// made, then its date), else anyone's; only accounts in `allowed`. Nil: none yet.
    static func lastAccount(_ tx: [Tx], me: Who, allowed: Set<String>) -> String? {
        let spends: [Tx] = tx.filter { byHand($0) && allowed.contains($0.acct) }
        func made(_ a: Tx, _ b: Tx) -> Bool {
            let ca: Date = a.createdAt ?? .distantPast
            let cb: Date = b.createdAt ?? .distantPast
            if ca != cb { return ca > cb }
            return a.date > b.date
        }
        if let mine = spends.filter({ $0.who == me }).sorted(by: made).first { return mine.acct }
        return spends.sorted(by: made).first?.acct
    }

    /// The places spent at most recently, newest first, each once (as its latest spend writes
    /// it), for the chips under the field. Bill and loan payments, entries still waiting for
    /// their jar, and names in `skip` (compared as `key`: the jar names an entry gets when it's
    /// saved without a place) are left out.
    static func recent(_ tx: [Tx], limit: Int = 3, skip: Set<String> = []) -> [String] {
        let spends: [Tx] = tx.filter { (t: Tx) -> Bool in
            t.type == .expense && t.billId == nil && t.debtId == nil && t.ask == nil
        }
        .sorted(by: newer)
        var seen: Set<String> = skip
        var out: [String] = []
        for t in spends where out.count < limit {
            let name: String = t.name.trimmingCharacters(in: .whitespaces)
            let k: String = key(name)
            guard !k.isEmpty, !seen.contains(k) else { continue }
            seen.insert(k)
            out.append(name)
        }
        return out
    }
}
