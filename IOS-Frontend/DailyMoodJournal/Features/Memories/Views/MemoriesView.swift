import SwiftUI

struct MemoriesView: View {
    @State var viewModel: MemoriesViewModel
    let repository: any JournalRepository

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .journalCardStyle()
                }

                reminderToggleCard

                Picker("Memory Filter", selection: $viewModel.selectedScope) {
                    ForEach(MemoriesViewModel.FilterScope.allCases) { scope in
                        Text(scope.rawValue).tag(scope)
                    }
                }
                .pickerStyle(.segmented)

                if !viewModel.collection.onThisDay.isEmpty && viewModel.selectedScope == .all {
                    onThisDayBanner
                }

                if viewModel.isLoading && viewModel.displayedEntries.isEmpty {
                    ProgressView("Loading memories...")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                } else if viewModel.displayedEntries.isEmpty {
                    EmptyStateView(
                        systemImage: "clock.arrow.circlepath",
                        title: emptyTitle,
                        message: emptyMessage
                    )
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.displayedEntries) { entry in
                            memoryRow(entry)
                        }
                    }
                }
            }
            .padding()
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle("Memory Timeline")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadMemories()
        }
        .refreshable {
            await viewModel.loadMemories()
        }
    }

    private var reminderToggleCard: some View {
        Toggle(isOn: $viewModel.memoryRemindersEnabled) {
            VStack(alignment: .leading, spacing: 2) {
                Text("On-This-Day Highlights").font(.subheadline.weight(.semibold))
                Text("Surface your past reflections from earlier months and years.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(AppTheme.accent)
        .journalCardStyle()
    }

    private var onThisDayBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("On This Day", systemImage: "sparkles")
                .font(.headline)
                .foregroundStyle(AppTheme.accent)
            Text("You have \(viewModel.collection.onThisDay.count) past \(viewModel.collection.onThisDay.count == 1 ? "entry" : "entries") from this calendar date in previous years.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .journalCardStyle()
    }

    private func memoryRow(_ entry: JournalEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(entry.journalDate.formattedFullDate)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                Spacer()
                Button {
                    Task { await viewModel.toggleFavorite(for: entry) }
                } label: {
                    Image(systemName: entry.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(entry.isFavorite ? AppTheme.warmAmber : .secondary)
                }
                .accessibilityLabel(entry.isFavorite ? "Remove bookmark" : "Bookmark memory")
            }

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

    private var emptyTitle: String {
        switch viewModel.selectedScope {
        case .all: return "No Historical Memories Yet"
        case .onThisDay: return "No Entries on This Day Yet"
        case .favorites: return "No Bookmarked Memories Yet"
        }
    }

    private var emptyMessage: String {
        switch viewModel.selectedScope {
        case .all:
            return "Memories are drawn strictly from your saved entries in previous months and years."
        case .onThisDay:
            return "Entries written on this calendar date in prior years will appear here automatically."
        case .favorites:
            return "Tap the star on any journal entry to bookmark it as a favorite memory."
        }
    }
}
