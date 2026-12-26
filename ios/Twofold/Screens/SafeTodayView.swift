import SwiftUI

// Safe to spend today (Safe25Duo / Safe25DuoUsed / Safe25DuoOver, Safe25Fold, Safe25Up and their
// Paper twins): the big number under the coins on Today. The sum is `SafeToday` (Model): what was
// left in this week's jar this morning ÷ the days left in the week (today included), less what's
// been spent from it today. Under it, Monday to Sunday as little jars (ticks for the days gone,
// today's jar as full as what's left of its share), then Week · Month · Spent.
//
// States (the board's three): "Safe today" and the figure; "Done for today" and a grey 0 once
// today's share is spent; "Over this week" and the red minus figure once the week's jar is below
// zero (it refills on Monday). The same block sits on the open Duo's left half, on the folded
// cover and upright.

/// Colours from the boards with no token (`--zi`, `--zm`, `--zg`, the jars).
enum SafeTok {
    /// The grey 0 and the day letters (`--zm`).
    static let zero = Color.dyn(0xA3ACA8, 0x56605B)
    /// Jar edges and the line over Week · Month · Spent (`--zg`).
    static let edge = Color.dyn(0xFFFFFF, 0x16201B, night: 0.32, paper: 0.3)
    /// Inside an empty jar.
    static let jarFill = Color.dyn(0xFFFFFF, 0xFFFFFF, night: 0.05, paper: 0.45)
    /// Today's jar ring: lime in Night, deep mint in Paper.
    static let todayRing = Color.dyn(0xD8F59A, 0x1B6B52)
    static let todayGlow = Color.dyn(0xD8F59A, 0x1B6B52, night: 0.45, paper: 0.5)
    /// Today's jar when the week is over (both looks).
    static let overRing = Color(hex: 0xF5A0A4)
    static let overGlow = Color(hex: 0xF5A0A4, opacity: 0.4)
    /// The jar's water (".mj i": lime to cyan, both looks).
    static let water = LinearGradient(colors: [Color(hex: 0xD8F59A), Color(hex: 0x8FE3F0)], startPoint: .top, endPoint: .bottom)
}

/// The block: caption and figure beside the week's jars, then Week · Month · Spent.
@MainActor
struct SafeTodayBlock: View {
    var L: Ledger
    var safe: SafeToday
    /// The big figure (".n": 68 semibold, −0.05em).
    var figureSize: CGFloat = 68

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 20) {
                figure
                    .layoutPriority(1)
                SafeWeekJars(days: safe.days, over: safe.state == .over)
                    .frame(maxWidth: .infinity)
            }
            .padding(.bottom, 14)
            stats
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice)
    }

    private var caption: String {
        switch safe.state {
        case .left: return "Safe today"
        case .used: return "Done for today"
        case .over: return "Over this week"
        }
    }

    private var value: String {
        switch safe.state {
        case .left: return L.money.num(safe.today)
        case .used: return "0"
        case .over: return L.money.num(safe.left)
        }
    }

    private var color: Color {
        switch safe.state {
        case .left: return Tok.text
        case .used: return SafeTok.zero
        case .over: return Tok.hot
        }
    }

    private var figure: some View {
        VStack(alignment: .leading, spacing: 12) {
            Cap(caption)
                .lineLimit(1)
                .fixedSize()
            Text(value)
                .font(.geist(figureSize, .semibold))
                .tracking(em: -0.05, size: figureSize)
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // ".n": line-height .86.
                .lineBox(0.86, size: figureSize)
                .contentTransition(.numericText())
        }
    }

    private var stats: some View {
        HStack(spacing: 10) {
            if safe.weekly {
                SafeStat(icon: "🫙", label: "Week", value: L.money.num(safe.left))
                Spacer(minLength: 4)
            }
            SafeStat(icon: "🗓️", label: "Month", value: L.money.num(safe.monthLeft))
            Spacer(minLength: 4)
            SafeStat(icon: "💸", label: "Spent", value: L.money.num(safe.monthSpent))
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(SafeTok.edge).frame(height: 1) }
    }

    /// The board's aria line.
    private var voice: String {
        let m = L.money
        let month: String = "This month, \(m.f(safe.monthLeft)) left in the spending jars, \(m.f(safe.monthSpent)) spent."
        let endDay: String = lastDayName
        if !safe.weekly {
            switch safe.state {
            case .left: return "Safe to spend today, \(m.f(safe.today)), from this month’s jars. \(month)"
            case .used: return "Done for today: today’s share of this month’s jars is spent. \(month)"
            case .over: return "This month’s jars are over by \(m.f(-safe.left)). \(month)"
            }
        }
        switch safe.state {
        case .left:
            return "Safe to spend today, \(m.f(safe.today)), from the weekly jar, \(m.f(safe.left)) left until \(endDay). \(month)"
        case .used:
            return "Done for today: today’s share of the weekly jar is spent, \(m.f(safe.left)) left until \(endDay). \(month)"
        case .over:
            return "The weekly jar is over by \(m.f(-safe.left)). It refills on Monday. \(month)"
        }
    }

    /// The weekday the jar's week ends on (Sunday, or earlier when the budget month ends first).
    private var lastDayName: String {
        let names: [String] = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let last: Int = safe.days.lastIndex { $0.kind != .outside } ?? 6
        return names[max(0, min(6, last))]
    }
}

/// "🫙 Week 306": the label 13 medium in the soft grey, the figure 16 semibold.
private struct SafeStat: View {
    var icon: String
    var label: String
    var value: String

    var body: some View {
        HStack(spacing: 6) {
            Text(icon).font(.system(size: 12))
            Text(label).font(.geist(13, .medium)).foregroundStyle(SafeTok.zero)
            Text(value).font(.geist(16, .semibold)).monospacedDigit().foregroundStyle(Tok.text)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// Monday to Sunday (".sfd": seven columns 6 apart, bottoms level).
private struct SafeWeekJars: View {
    var days: [SafeDay]
    var over: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(days) { d in
                VStack(spacing: 6) {
                    SafeMiniJar(day: d, over: over)
                    Text(d.letter).font(.geist(11, .semibold))
                        .foregroundStyle(d.kind == .today ? Tok.text : SafeTok.zero)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// One day's little jar (".mj"): 32 wide at most, 36 tall, 8 / 12 corners, a 1.5 edge; today's
/// 40 × 50 with a 2pt lit ring (red when the week is over). Days gone are faded with a tick.
private struct SafeMiniJar: View {
    var day: SafeDay
    var over: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let now: Bool = day.kind == .today
        let top: CGFloat = now ? 10 : 8
        let bottom: CGFloat = now ? 15 : 12
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                           bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
        ZStack(alignment: .bottom) {
            shape.fill(SafeTok.jarFill)
            water
            if day.kind == .past {
                Text("✓").font(.system(size: 11, weight: .semibold)).foregroundStyle(SafeTok.zero)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipShape(shape)
        .overlay { shape.stroke(ring, lineWidth: now ? 2 : 1.5) }
        .shadow(color: now ? glow : .clear, radius: now ? 10 : 0)
        .frame(maxWidth: now ? 40 : 32)
        .frame(height: now ? 50 : 36)
        .opacity(day.kind == .past ? 0.5 : (day.kind == .outside ? 0.3 : 1))
    }

    private var water: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Rectangle().fill(SafeTok.water)
                    .frame(height: g.size.height * CGFloat(max(0, min(1, day.level))))
            }
            // ".mj i{transition:height .8s}"; Reduce Motion: no slide.
            .animation(reduce ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.8), value: day.level)
        }
    }

    private var ring: Color {
        guard day.kind == .today else { return SafeTok.edge }
        return over ? SafeTok.overRing : SafeTok.todayRing
    }

    private var glow: Color { over ? SafeTok.overGlow : SafeTok.todayGlow }
}

/// Safe today, or what it needs while nothing is budgeted: reads the weekly jar's carry choice
/// (Budget, this phone) and lays out the block, or a link to Budget.
@MainActor
struct SafeTodaySlot: View {
    var L: Ledger
    var figureSize: CGFloat = 68
    @AppStorage(WeekCarry.defaultsKey) private var carryRaw = WeekCarry.spread.rawValue
    @Environment(Router.self) private var router

    var body: some View {
        if let safe = SafeToday.compute(L, carry: WeekCarry(rawValue: carryRaw) ?? .spread) {
            SafeTodayBlock(L: L, safe: safe, figureSize: figureSize)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Cap("Safe today")
                Button { router.select(.budget) } label: {
                    HStack(spacing: 4) {
                        Text("Set this month’s budget to see it").font(.geist(15, .medium))
                        TodayChevron().stroke(style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                            .frame(width: 12, height: 12)
                    }
                    .foregroundStyle(Tok.cap)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .padding(.vertical, -10)
                .accessibilityHint("Opens Budget")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
