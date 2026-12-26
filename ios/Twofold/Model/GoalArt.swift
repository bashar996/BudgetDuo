import Foundation

// Goal25 ("Goals: your pots, as pictures"). Each goal is a picture that fills with colour
// from the bottom as its pot fills: grey above the waterline, colour below it, with marks at
// a quarter, half and three quarters. One of four drawn pictures, or the couple's own photo.
// The maths here is Foundation only, so the Mac and the model tests share it.

/// A goal's picture. The raw value is what `Goal.pic` stores.
enum GoalPicture: String, CaseIterable, Identifiable {
    case beach, house, school, light, photo

    var id: String { rawValue }

    /// The four drawn pictures, in the picker's order.
    static let drawn: [GoalPicture] = [.beach, .house, .school, .light]

    /// The picker's emoji (Goal25's ".pk").
    var emoji: String {
        switch self {
        case .beach: return "🏖️"
        case .house: return "🏡"
        case .school: return "🎒"
        case .light: return "🛟"
        case .photo: return "📷"
        }
    }

    /// What VoiceOver calls it.
    var label: String {
        switch self {
        case .beach: return "Beach picture"
        case .house: return "House picture"
        case .school: return "School picture"
        case .light: return "Lighthouse picture"
        case .photo: return "Your own photo"
        }
    }

    /// The image in the app's asset catalog (nil for your own photo).
    var asset: String? {
        switch self {
        case .beach: return "GoalBeach"
        case .house: return "GoalHouse"
        case .school: return "GoalSchool"
        case .light: return "GoalLighthouse"
        case .photo: return nil
        }
    }
}

enum GoalArt {
    /// A drawn picture that fits the goal's name: a rainy-day fund is the lighthouse, a home
    /// the house, school fees the school bag, anything else the beach.
    static func guess(_ name: String) -> GoalPicture {
        let n = name.lowercased()
        let table: [([String], GoalPicture)] = [
            (["emergency", "rainy", "buffer", "safety", "cushion"], .light),
            (["house", "home", "deposit", "flat", "apartment", "rent", "mortgage"], .house),
            (["school", "fees", "tuition", "education", "uni", "college", "nursery"], .school),
        ]
        for (words, p) in table where words.contains(where: { (w: String) -> Bool in n.contains(w) }) { return p }
        return .beach
    }

    /// The picture a goal shows: the one picked (your photo only once it has arrived),
    /// else one from its name.
    static func picture(_ g: Goal, hasPhoto: Bool) -> GoalPicture {
        if let raw = g.pic, let p = GoalPicture(rawValue: raw) {
            if p != .photo || hasPhoto { return p }
        }
        return guess(g.name)
    }

    /// How full the picture is, 0…1 (a goal with no target is full once anything is in it).
    static func fill(saved: Double, target: Double) -> Double {
        guard target > 0 else { return saved > 0 ? 1 : 0 }
        let r = saved / target
        guard r.isFinite else { return 0 }
        return max(0, min(1, r))
    }

    /// "42%": the fill as a whole percent (never over 100).
    static func percent(saved: Double, target: Double) -> Int {
        Int((fill(saved: saved, target: target) * 100).rounded())
    }

    /// The marks on the big picture: a quarter, half and three quarters.
    static let marks: [Double] = [0.25, 0.5, 0.75]

    /// Which marks the water has reached.
    static func marksReached(_ fill: Double) -> [Bool] {
        marks.map { (m: Double) -> Bool in fill + 0.0001 >= m }
    }

    /// The hold's amount when a goal has no monthly amount.
    static let defaultStep: Double = 500

    /// What "Hold to add" puts in: the goal's monthly amount (or 500), but never more than is
    /// left to reach it. 0 once it's reached.
    static func holdAmount(_ g: Goal, saved: Double) -> Double {
        let base: Double = g.monthly > 0 ? g.monthly : defaultStep
        let left: Double = g.target - saved
        guard left > 0.004 else { return 0 }
        return (min(base, left) * 100).rounded() / 100
    }

    /// The month a goal is needed by ("yyyy-MM"), or nil when it has none. The Mac writes
    /// "yyyy-MM", the desktop may write "" for none.
    static func neededBy(_ due: String?) -> String? {
        guard let d = due, d.count >= 7 else { return nil }
        let ym = String(d.prefix(7))
        let p = ym.split(separator: "-").compactMap { Int($0) }
        guard p.count == 2, p[0] > 1900, (1...12).contains(p[1]) else { return nil }
        return ym
    }

    /// What it takes each month to reach the goal by its month (from this month on, this
    /// month included); nil without a month or once it's reached.
    static func neededEachMonth(_ g: Goal, saved: Double, nowYm: String) -> Double? {
        guard let ym = neededBy(g.due) else { return nil }
        let left: Double = g.target - saved
        guard left > 0.004 else { return nil }
        let (y0, m0) = DateKit.parts(nowYm)
        let (y1, m1) = DateKit.parts(ym)
        let months: Int = max(1, (y1 * 12 + m1) - (y0 * 12 + m0) + 1)
        return left / Double(months)
    }

    // MARK: Your own photo

    /// The longest side a goal photo is stored at, in pixels.
    static let photoMaxSide: Double = 600
    /// Its JPEG quality.
    static let photoQuality: Double = 0.6
    /// The most a stored photo may weigh: well under Firestore's 1 MB document limit.
    static let photoMaxBytes = 700_000

    /// The size a photo is stored at: scaled down (never up) so its longest side is at most
    /// `maxSide`, keeping its shape; at least 1 × 1.
    static func fitSize(width: Double, height: Double, maxSide: Double = photoMaxSide) -> (width: Int, height: Int) {
        guard width > 0, height > 0, width.isFinite, height.isFinite else { return (1, 1) }
        let s: Double = min(1, maxSide / max(width, height))
        let w = max(1, Int((width * s).rounded()))
        let h = max(1, Int((height * s).rounded()))
        return (w, h)
    }
}
