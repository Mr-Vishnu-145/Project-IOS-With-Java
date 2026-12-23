import SwiftUI

struct DashboardView: View {
    @Environment(ThemeManager.self) private var themeManager
    @Environment(\.aiChatService) private var aiChatService
    @State var viewModel: DashboardViewModel
    let repository: any JournalRepository
    let appLockManager: AppLockManager
    let reminderManager: ReminderManager
    let onViewAllEntries: () -> Void
    let onOpenCalendar: () -> Void
    var onOpenAI: (() -> Void)? = nil

    @State private var showingNewEntrySheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    headerSection

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(.red)
                            .journalCardStyle()
                    }

                    statsGridSection
                    addJournalCTA
                    quickShortcutsSection

                    if viewModel.statistics.totalEntries == 0 {
                        EmptyStateView(
                            systemImage: "sparkles",
                            title: "Start Your Reflection Journey",
                            message: "Log how you're feeling today and store reflections in your Java + PostgreSQL backend.",
                            actionTitle: "Write First Entry",
                            action: { showingNewEntrySheet = true }
                        )
                    } else {
                        MoodDistributionCardView(
                            moodCounts: viewModel.statistics.moodDistribution,
                            totalEntries: viewModel.statistics.totalEntries
                        )
                        aiInsightsSection
                        recentEntriesSection
                    }
                }
                .padding()
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingNewEntrySheet = true } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(AppTheme.accent)
                    }
                    .accessibilityLabel("Add Journal Entry")
                }
            }
            .sheet(isPresented: $showingNewEntrySheet, onDismiss: {
                Task { await viewModel.loadDashboard() }
            }) {
                JournalEditorView(
                    viewModel: JournalEditorViewModel(mode: .create, repository: repository)
                )
            }
            .task {
                await viewModel.loadDashboard()
                await viewModel.loadAIInsights(using: aiChatService)
            }
            .refreshable {
                await viewModel.loadDashboard()
                await viewModel.loadAIInsights(using: aiChatService)
            }
        }
    }

    @ViewBuilder
    private var aiInsightsSection: some View {
        if aiChatService != nil {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("IOS AI Insights", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(themeManager.currentTheme.accent)

                    Spacer()

                    if let onOpenAI {
                        Button("Open Chat", action: onOpenAI)
                            .font(.caption.weight(.semibold))
                    }
                }

                if viewModel.isLoadingAIInsights && viewModel.aiInsights == nil {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Loading journal insights...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else if let insightsError = viewModel.aiInsightsError, viewModel.aiInsights == nil {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(insightsError)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Retry") {
                            Task {
                                await viewModel.loadAIInsights(using: aiChatService)
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                } else if let insights = viewModel.aiInsights {
                    Text(insights.evidenceNotice)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !insights.topThemes.isEmpty {
                        insightFrequencyRow(
                            title: "Top Themes",
                            items: insights.topThemes,
                            tint: themeManager.currentTheme.accent
                        )
                    }

                    if !insights.topPossibleEmotions.isEmpty {
                        insightFrequencyRow(
                            title: "Possible Emotions",
                            items: insights.topPossibleEmotions,
                            tint: AppTheme.warmAmber
                        )
                    }

                    HStack {
                        Text("\(insights.analyzedEntriesCount) entries analysed")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            Task {
                                await viewModel.loadAIInsights(using: aiChatService)
                            }
                        } label: {
                            Label("Refresh", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                        }
                        .disabled(viewModel.isLoadingAIInsights)
                    }
                } else {
                    Text("Analyse individual journal entries to unlock longitudinal theme and emotion insights.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .journalCardStyle()
        }
    }

    private func insightFrequencyRow(
        title: String,
        items: [AIJournalInsights.ThemeFrequency],
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items) { item in
                        Text("\(item.label) (\(item.count))")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(tint.opacity(0.14))
                            .foregroundStyle(tint)
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(viewModel.greeting()).font(.title.bold())
            Text(viewModel.formattedDate()).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var statsGridSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                StatCardView(title: "Total Entries", value: "\(viewModel.statistics.totalEntries)", systemImage: "books.vertical.fill", tint: AppTheme.accent)
                StatCardView(title: "This Week", value: "\(viewModel.statistics.entriesThisWeek)", systemImage: "calendar.badge.clock", tint: AppTheme.warmAmber)
            }

            if viewModel.statistics.totalEntries > 0 {
                HStack(spacing: 12) {
                    miniPill(label: "Published", count: viewModel.statistics.publishedCount, tint: EntryStatus.published.badgeColor)
                    miniPill(label: "Drafts", count: viewModel.statistics.draftCount, tint: EntryStatus.draft.badgeColor)
                    miniPill(label: "Pinned", count: viewModel.statistics.pinnedCount, tint: AppTheme.warmAmber)
                }
            }
        }
    }

    private func miniPill(label: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(tint).frame(width: 7, height: 7)
            Text("\(count) \(label)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(AppTheme.cardBorder, lineWidth: 1))
    }

    private var addJournalCTA: some View {
        Button { showingNewEntrySheet = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.and.pencil").font(.headline)
                Text("Add Journal Entry").font(.headline)
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.semibold))
            }
            .padding()
            .background(themeManager.accentColor)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
        }
    }

    private var quickShortcutsSection: some View {
        HStack(spacing: 10) {
            NavigationLink {
                SearchFilterView(
                    viewModel: SearchFilterViewModel(repository: repository),
                    repository: repository
                )
            } label: {
                shortcutTile(title: "Search", systemImage: "magnifyingglass")
            }
            .buttonStyle(.plain)

            NavigationLink {
                ReflectionPromptsView(
                    viewModel: ReflectionPromptsViewModel(repository: repository),
                    repository: repository
                )
            } label: {
                shortcutTile(title: "Prompts", systemImage: "sparkles")
            }
            .buttonStyle(.plain)

            NavigationLink {
                StreaksView(
                    viewModel: StreaksViewModel(repository: repository),
                    repository: repository
                )
            } label: {
                shortcutTile(title: "Streaks", systemImage: "flame.fill")
            }
            .buttonStyle(.plain)

            Button {
                onOpenCalendar()
            } label: {
                shortcutTile(title: "Calendar", systemImage: "calendar")
            }
            .buttonStyle(.plain)
        }
    }

    private func shortcutTile(title: String, systemImage: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(themeManager.accentColor)
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(AppTheme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(AppTheme.cardBorder, lineWidth: 1))
    }

    private var recentEntriesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Recent Entries").font(.headline)
                Spacer()
                Button("View All") { onViewAllEntries() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
            }

            VStack(spacing: 10) {
                ForEach(viewModel.statistics.recentEntries) { entry in
                    NavigationLink {
                        JournalDetailView(
                            viewModel: JournalDetailViewModel(entry: entry, repository: repository),
                            repository: repository
                        )
                    } label: {
                        JournalRowView(entry: entry)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
