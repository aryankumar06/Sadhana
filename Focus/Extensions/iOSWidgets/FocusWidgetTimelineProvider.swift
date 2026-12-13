import FocusCore
import SwiftUI
import WidgetKit

struct FocusWidgetTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetDisplaySnapshot
}

/// Shared WidgetKit timeline provider reading only the minimal App Group JSON snapshot.
/// Compiled into both iOS (`Focus-Widgets`) and watchOS (`Focus-WatchWidgets`) extensions.
struct FocusWidgetTimelineProvider: TimelineProvider {
    private let store = WidgetSnapshotStore()

    func placeholder(in context: Context) -> FocusWidgetTimelineEntry {
        let now = Date()
        return FocusWidgetTimelineEntry(date: now, snapshot: .placeholder(at: now))
    }

    func getSnapshot(in context: Context, completion: @escaping (FocusWidgetTimelineEntry) -> Void) {
        let now = Date()
        let snapshot = context.isPreview ? WidgetDisplaySnapshot.placeholder(at: now) : store.loadSnapshot(now: now)
        completion(FocusWidgetTimelineEntry(date: now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FocusWidgetTimelineEntry>) -> Void) {
        let now = Date()
        let snapshot = store.loadSnapshot(now: now)
        let boundaryDates = snapshot.timelineBoundaryDates(from: now)
        let entries = boundaryDates.map { date in
            FocusWidgetTimelineEntry(date: date, snapshot: snapshot)
        }
        let reloadDate = snapshot.nextReloadDate(from: now)
        completion(Timeline(entries: entries, policy: .after(reloadDate)))
    }
}
