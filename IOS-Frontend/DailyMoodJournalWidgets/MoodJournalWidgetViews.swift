import SwiftUI
import WidgetKit

private extension WidgetSnapshot {
    var widgetAccentColor: Color {
        switch accentThemeRaw {
        case "lavender": return Color(red: 0.48, green: 0.35, blue: 0.97)
        case "rose": return Color(red: 0.78, green: 0.34, blue: 0.48)
        case "ocean": return Color(red: 0.21, green: 0.45, blue: 0.71)
        case "sunshine": return Color(red: 0.78, green: 0.50, blue: 0.14)
        default: return Color(red: 0.22, green: 0.50, blue: 0.45)
        }
    }
}

struct MoodSummaryWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: MoodJournalWidgetEntry

    var body: some View {
        let snap = entry.snapshot
        let accent = snap.widgetAccentColor

        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(snap.hideSensitiveContent ? "🔒" : (snap.latestMoodEmoji ?? "😌"))
                            .font(.largeTitle)
                        Spacer()
                        Text("🔥 \(snap.currentStreak)d")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accent)
                    }
                    Spacer()
                    Text("Latest Mood")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(snap.hideSensitiveContent ? "Private" : (snap.latestMoodName ?? "No Entry Yet"))
                        .font(.headline)
                        .lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(snap.hideSensitiveContent ? "🔒" : (snap.latestMoodEmoji ?? "😌"))
                            .font(.title)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(snap.hideSensitiveContent ? "Private Reflection" : (snap.latestMoodName ?? "Ready to Log"))
                                .font(.headline)
                            Text("\(snap.totalEntries) total entries")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("🔥 \(snap.currentStreak) Day Streak")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.16))
                            .foregroundStyle(accent)
                            .clipShape(Capsule())
                    }
                    Spacer()
                    Text(
                        snap.hideSensitiveContent
                            ? "Open Daily Mood Journal to unlock your protected entry."
                            : (snap.latestEntryTitle ?? "Tap to capture today's reflection.")
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct DailyPromptWidgetView: View {
    let entry: MoodJournalWidgetEntry

    var body: some View {
        let snap = entry.snapshot
        let accent = snap.widgetAccentColor

        VStack(alignment: .leading, spacing: 8) {
            Label("Daily Reflection Prompt", systemImage: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
            Spacer()
            Text(snap.hideSensitiveContent ? "Open Daily Mood Journal to view today's reflection prompt." : snap.dailyPromptQuestion)
                .font(.subheadline.weight(.semibold))
                .lineLimit(3)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct EncouragementWidgetView: View {
    let entry: MoodJournalWidgetEntry

    var body: some View {
        let accent = entry.snapshot.widgetAccentColor
        VStack(alignment: .leading, spacing: 8) {
            Label("Gentle Note", systemImage: "leaf.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent)
            Spacer()
            Text("Small honest reflections count just as much as long pages.")
                .font(.subheadline.weight(.medium))
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct MoodSummaryWidget: Widget {
    let kind: String = "MoodSummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MoodJournalTimelineProvider()) { entry in
            MoodSummaryWidgetView(entry: entry)
        }
        .configurationDisplayName("Mood & Streak")
        .description("View your latest mood check-in and journaling streak.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct DailyPromptWidget: Widget {
    let kind: String = "DailyPromptWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MoodJournalTimelineProvider()) { entry in
            DailyPromptWidgetView(entry: entry)
        }
        .configurationDisplayName("Reflection Prompt")
        .description("A gentle daily prompt to inspire your reflection.")
        .supportedFamilies([.systemMedium])
    }
}

struct EncouragementWidget: Widget {
    let kind: String = "EncouragementWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MoodJournalTimelineProvider()) { entry in
            EncouragementWidgetView(entry: entry)
        }
        .configurationDisplayName("Daily Encouragement")
        .description("A calm mindfulness reminder on your Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    MoodSummaryWidget()
} timeline: {
    MoodJournalWidgetEntry(date: Date(), snapshot: .placeholder)
}

#Preview(as: .systemMedium) {
    DailyPromptWidget()
} timeline: {
    MoodJournalWidgetEntry(date: Date(), snapshot: .placeholder)
}
