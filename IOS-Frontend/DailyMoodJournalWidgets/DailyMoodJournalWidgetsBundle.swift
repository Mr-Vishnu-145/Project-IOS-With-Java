import SwiftUI
import WidgetKit

@main
struct DailyMoodJournalWidgetsBundle: WidgetBundle {
    var body: some Widget {
        MoodSummaryWidget()
        DailyPromptWidget()
        EncouragementWidget()
    }
}
