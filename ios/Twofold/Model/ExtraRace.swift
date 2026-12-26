import Foundation

// Budget › Extra to debt (Fix28Extra): the bolt's race. A track from now to the normal end (the
// flag): the faster plan's end is the bolt, so each + or − on the extra moves it. Both dates come
// from the same plans as Debts and Plan ahead (`Ledger.payoffNormal`, `Ledger.payoffFaster`).
// - The track runs from 3% ("Now") to 96% (the normal end). When the normal plan never ends, the
//   flag still stands at 96% and the track spans the faster plan (or ten years when neither ends).
// - The bolt sits at the faster end, never past the flag.
// - Years are marked where each January falls, between 15% and 88% (clear of "Now" and the flag),
//   at most four of them.

/// A year marked under the track.
struct ExtraYear: Equatable {
    let label: String
    /// Along the track, 0…1.
    let x: Double
}

struct ExtraRace: Equatable {
    let normalMonths: Int
    let fasterMonths: Int
    /// Months between the two ends (0 when either never ends).
    let monthsSooner: Int
    /// Interest the faster plan saves.
    let interestSaved: Double
    /// Months the track spans.
    let span: Int
    /// The flag (the normal end), 0…1.
    let flagX: Double
    /// The bolt (the faster end), 0…1.
    let boltX: Double
    let years: [ExtraYear]

    static let start = 0.03
    static let end = 0.96
    static let never = 720

    var normalEnds: Bool { normalMonths < ExtraRace.never }
    var fasterEnds: Bool { fasterMonths < ExtraRace.never }

    /// Where a month (from this one) sits on a track spanning `span` months.
    static func x(_ months: Int, span: Int) -> Double {
        let f: Double = Double(max(0, months)) / Double(max(1, span))
        return start + (end - start) * min(1, f)
    }

    static func make(normal: DebtPlan, faster: DebtPlan, nowYm: String) -> ExtraRace {
        let nEnds = normal.months < never
        let fEnds = faster.months < never
        let span: Int = nEnds ? normal.months : (fEnds ? faster.months : 120)
        let sooner: Int = nEnds && fEnds ? max(0, normal.months - faster.months) : 0
        let saved: Double = max(0, normal.interest - faster.interest)
        let bolt: Double = fEnds ? x(faster.months, span: span) : end
        let (y0, _) = DateKit.parts(nowYm)
        var marks: [ExtraYear] = []
        var y = y0 + 1
        while marks.count < 40 {
            let m = Ledger.monthsBetween(nowYm, "\(y)-01")
            if m > span { break }
            let at = x(m, span: span)
            if at >= 0.15 && at <= 0.88 { marks.append(ExtraYear(label: String(y), x: at)) }
            y += 1
        }
        if marks.count > 4 {
            let step = Int((Double(marks.count) / 4).rounded(.up))
            marks = marks.enumerated().filter { $0.offset % step == 0 }.map(\.element)
        }
        return ExtraRace(normalMonths: normal.months, fasterMonths: faster.months, monthsSooner: sooner,
                         interestSaved: saved, span: span, flagX: end, boltX: bolt, years: marks)
    }
}
