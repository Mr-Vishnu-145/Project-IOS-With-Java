import SwiftUI
import WidgetKit

struct MoodJournalWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct MoodJournalTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> MoodJournalWidgetEntry {
        MoodJournalWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (MoodJournalWidgetEntry) -> Void) {
        let snap = context.isPreview ? WidgetSnapshot.placeholder : WidgetSnapshotStore.load()
        completion(MoodJournalWidgetEntry(date: Date(), snapshot: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MoodJournalWidgetEntry>) -> Void) {
        let now = Date()
        let snap = WidgetSnapshotStore.load()
        let entry = MoodJournalWidgetEntry(date: now, snapshot: snap)

        // Refresh periodically (hourly) as iOS controls exact WidgetKit scheduling budgets.
        let nextRefresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }
}
