import SwiftUI
import WidgetKit

// Quick log in every size and state, with WidNewLog's made-up amounts. The canvas switches these
// between light, dark, tinted and clear; "Looks" shows them side by side.

#if DEBUG
private enum QuickLogSample {
    static func entry(_ jars: [QuickJar]?, monthOver: Bool = false) -> TwofoldEntry {
        var s = WidgetSnapshot.sample()
        s.quick = jars
        if monthOver { s.monthTo = "2000-01-31" }
        return TwofoldEntry(date: Date(), snapshot: s)
    }

    static let full: [QuickJar] = WidgetSnapshot.sampleJars.map { (j: QuickJar) -> QuickJar in
        var j = j
        j.left = j.available
        return j
    }
    /// Groceries is 30 over, Dining out nearly used.
    static let low: [QuickJar] = {
        var jars = WidgetSnapshot.sampleJars
        jars[0].left = -30
        jars[1].left = 30
        return jars
    }()

    static let board = entry(WidgetSnapshot.sampleJars)
    static let lowAndEmpty = entry(low)
    static let allFull = entry(full)
    static let two = entry(Array(WidgetSnapshot.sampleJars.prefix(2)))
    static let noLimits = entry([])
    static let newMonth = entry(WidgetSnapshot.sampleJars, monthOver: true)
    static let signedOut = TwofoldEntry(date: Date(), snapshot: nil)
}

#Preview("Small", as: .systemSmall) {
    LogSpendingWidget()
} timeline: {
    QuickLogSample.board
    QuickLogSample.lowAndEmpty
    QuickLogSample.allFull
    QuickLogSample.two
    QuickLogSample.noLimits
    QuickLogSample.newMonth
    QuickLogSample.signedOut
}

#Preview("Medium", as: .systemMedium) {
    LogSpendingWidget()
} timeline: {
    QuickLogSample.board
    QuickLogSample.lowAndEmpty
    QuickLogSample.allFull
    QuickLogSample.two
    QuickLogSample.noLimits
    QuickLogSample.newMonth
    QuickLogSample.signedOut
}

#Preview("Lock Screen", as: .accessoryCircular) {
    LogSpendingWidget()
} timeline: {
    QuickLogSample.board
    QuickLogSample.signedOut
}

/// Small and medium in our three drawings: dark, light, and the white one Tinted and Clear use
/// (the emoji turn grey only where the system does the tinting).
private struct QuickLogLooks: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                look(.dark, .dark, light: false)
                look(.light, .light, light: true)
                look(.mono, .mono, light: nil)
            }
            .padding(20)
        }
        .background(Color(hex: 0x3A3560))
    }

    private func look(_ p: WPalette, _ g: GlassStyle, light: Bool?) -> some View {
        VStack(spacing: 12) {
            tile(p, g, light: light, day: .jars(QuickLogSample.low), medium: false)
            tile(p, g, light: light, day: .jars(WidgetSnapshot.sampleJars), medium: true)
        }
    }

    private func tile(_ p: WPalette, _ g: GlassStyle, light: Bool?, day: QuickLogDay, medium: Bool) -> some View {
        QuickLogHome(day: day, currency: "AED", palette: p, style: g, medium: medium)
            .frame(width: medium ? 338 : 158, height: 158)
            .background {
                if let light {
                    QuickLogBackground(light: light, newMonth: false, medium: medium)
                } else {
                    Color.black.opacity(0.35)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
}

#Preview("Looks") { QuickLogLooks() }
#endif
