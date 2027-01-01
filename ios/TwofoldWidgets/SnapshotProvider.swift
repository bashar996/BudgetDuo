import SwiftUI
import WidgetKit

/// One moment of a widget: the snapshot the app last wrote (nil: nothing yet).
struct TwofoldEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    /// The widget gallery and placeholders: the board's made-up numbers.
    var isSample = false

    /// Today's numbers, or nil when there's no snapshot or its week is over.
    var today: WidgetDay? { snapshot?.numbers(at: date) }
    var bill: WidgetSnapshot.NextBill? { snapshot?.nextBill(at: date) }
    var quickLog: QuickLogDay { snapshot?.quickLog(at: date) ?? .openApp }
    var currency: String { snapshot?.currency ?? "AED" }
}

/// Reads the App Group snapshot. The app reloads the widgets whenever the numbers change; the
/// timeline adds an entry each midnight for a week, so the jars move on to the next day (and,
/// after the week ends, the widget asks for Twofold to be opened) even when the app isn't.
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> TwofoldEntry {
        TwofoldEntry(date: Date(), snapshot: WidgetSnapshot.sample(), isSample: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (TwofoldEntry) -> Void) {
        let now = Date()
        if let s = WidgetSnapshot.load() {
            completion(TwofoldEntry(date: now, snapshot: s))
        } else if context.isPreview {
            completion(TwofoldEntry(date: now, snapshot: WidgetSnapshot.sample(now), isSample: true))
        } else {
            completion(TwofoldEntry(date: now, snapshot: nil))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TwofoldEntry>) -> Void) {
        let now = Date()
        let s = WidgetSnapshot.load()
        var entries: [TwofoldEntry] = [TwofoldEntry(date: now, snapshot: s)]
        let cal = WidgetSnapshot.calendar
        var day = cal.startOfDay(for: now)
        for _ in 0..<7 {
            guard let next = cal.date(byAdding: .day, value: 1, to: day) else { break }
            entries.append(TwofoldEntry(date: next, snapshot: s))
            day = next
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}
