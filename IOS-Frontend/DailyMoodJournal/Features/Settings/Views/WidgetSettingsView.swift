import SwiftUI

struct WidgetSettingsView: View {
    @Environment(ThemeManager.self) private var themeManager
    let repository: any JournalRepository

    @AppStorage(AppConfiguration.StorageKeys.hideSensitiveWidgetContent)
    private var hideSensitiveContent: Bool = false
    @AppStorage(AppConfiguration.StorageKeys.weeklyGoalTarget)
    private var weeklyGoal: Int = AppConfiguration.defaultWeeklyGoal

    @State private var snapshot: WidgetSnapshot = WidgetSnapshotStore.load()
    @State private var statusMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                privacyToggleCard
                previewSection
                setupNotesCard
            }
            .padding()
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle("Home Widgets")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await syncSnapshotFromBackend()
        }
        .onChange(of: hideSensitiveContent) { _, _ in
            Task { await syncSnapshotFromBackend() }
        }
    }

    private var privacyToggleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Hide Sensitive Journal Details", isOn: $hideSensitiveContent)
                .tint(themeManager.accentColor)
            Text("When enabled, Home Screen widgets display your streak and general prompt without showing mood labels or entry titles.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(themeManager.accentColor)
            }
        }
        .journalCardStyle()
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Widget Previews").font(.headline)

            // Small Mood Widget Preview
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(snapshot.hideSensitiveContent ? "🔒" : (snapshot.latestMoodEmoji ?? "😌"))
                        .font(.largeTitle)
                    Spacer()
                    Text("Today's Mood")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(snapshot.hideSensitiveContent ? "Private" : (snapshot.latestMoodName ?? "No Log Yet"))
                        .font(.subheadline.weight(.bold))
                }
                .frame(width: 150, height: 150, alignment: .leading)
                .journalCardStyle()

                // Encouragement Preview
                VStack(alignment: .leading, spacing: 8) {
                    Label("Daily Note", systemImage: "leaf.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(themeManager.accentColor)
                    Spacer()
                    Text("Small honest reflections count just as much as long pages.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
                .journalCardStyle()
            }

            // Medium Mood & Streak Widget Preview
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(snapshot.hideSensitiveContent ? "🔒" : (snapshot.latestMoodEmoji ?? "😌"))
                        .font(.title)
                    VStack(alignment: .leading) {
                        Text(snapshot.hideSensitiveContent ? "Private Reflection" : (snapshot.latestMoodName ?? "Ready to Check In"))
                            .font(.headline)
                        Text("\(snapshot.totalEntries) total entries")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("🔥 \(snapshot.currentStreak)d")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(themeManager.accentColor.opacity(0.15))
                        .foregroundStyle(themeManager.accentColor)
                        .clipShape(Capsule())
                }

                Text(snapshot.hideSensitiveContent ? "Open Daily Mood Journal to view protected reflection details." : (snapshot.latestEntryTitle ?? "Tap to write today's reflection"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .journalCardStyle()

            // Daily Prompt Widget Preview
            VStack(alignment: .leading, spacing: 8) {
                Label("Daily Reflection Prompt", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(themeManager.accentColor)
                Text(snapshot.hideSensitiveContent ? "Tap to open your private prompt." : snapshot.dailyPromptQuestion)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .journalCardStyle()
        }
    }

    private var setupNotesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("WidgetKit Setup Note", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(themeManager.accentColor)
            Text("WidgetKit views and timeline providers are included in DailyMoodJournalWidgets. In Xcode on macOS, ensure both targets share App Group '\(WidgetSnapshotStore.appGroupSuiteName)' under Signing & Capabilities.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .journalCardStyle()
    }

    private func syncSnapshotFromBackend() async {
        do {
            async let entriesTask = repository.fetchEntries(filter: JournalFilter(), sortBy: .newestFirst)
            async let streakTask = repository.fetchStreakStatistics(referenceDate: Date(), weeklyGoal: weeklyGoal)
            let entries = try await entriesTask
            let streak = try await streakTask
            let updated = WidgetSnapshotStore.buildPrivacySafeSnapshot(
                entries: entries,
                streakStats: streak,
                dailyPromptQuestion: PromptCatalog.dailyPrompt().question,
                hideSensitiveContent: hideSensitiveContent,
                accentThemeRaw: themeManager.accentTheme.rawValue
            )
            WidgetSnapshotStore.save(updated)
            snapshot = updated
            statusMessage = "Widget snapshot refreshed."
        } catch {
            var current = WidgetSnapshotStore.load()
            current.hideSensitiveContent = hideSensitiveContent
            current.accentThemeRaw = themeManager.accentTheme.rawValue
            if hideSensitiveContent {
                current.latestMoodName = nil
                current.latestMoodEmoji = "🔒"
                current.latestEntryTitle = nil
            }
            WidgetSnapshotStore.save(current)
            snapshot = current
        }
    }
}
