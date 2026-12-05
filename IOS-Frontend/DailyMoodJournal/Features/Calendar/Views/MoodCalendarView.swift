import SwiftUI

struct MoodCalendarView: View {
    @State var viewModel: MoodCalendarViewModel
    let repository: any JournalRepository

    @State private var showingNewEntrySheet = false

    private let calendar = Calendar.current

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .journalCardStyle()
                    }

                    calendarCard
                    moodLegendCard
                    selectedDateCard
                }
                .padding()
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .navigationTitle("Mood Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Today") { viewModel.jumpToToday() }
                        .font(.subheadline.weight(.semibold))
                }
            }
            .task {
                await viewModel.loadEntries()
            }
            .refreshable {
                await viewModel.loadEntries()
            }
            .sheet(isPresented: $showingNewEntrySheet) {
                JournalEditorView(
                    viewModel: JournalEditorViewModel(
                        mode: .create,
                        repository: repository,
                        initialDate: viewModel.selectedDate
                    )
                )
            }
        }
    }

    private var calendarCard: some View {
        VStack(spacing: 14) {
            HStack {
                Button { viewModel.previousMonth() } label: {
                    Image(systemName: "chevron.left")
                        .padding(8)
                        .background(AppTheme.screenBackground)
                        .clipShape(Circle())
                }
                .accessibilityLabel("Previous month")

                Spacer()

                Text(viewModel.monthTitle)
                    .font(.headline)

                Spacer()

                Button { viewModel.nextMonth() } label: {
                    Image(systemName: "chevron.right")
                        .padding(8)
                        .background(AppTheme.screenBackground)
                        .clipShape(Circle())
                }
                .accessibilityLabel("Next month")
            }

            HStack(spacing: 4) {
                ForEach(viewModel.weekdaySymbols, id: \.self) { symbol in
                    Text(symbol)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(viewModel.monthGridDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        dayCell(for: date)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .journalCardStyle()
    }

    private func dayCell(for date: Date) -> some View {
        let dayEntries = viewModel.entries(on: date)
        let primaryMood = dayEntries.first?.mood
        let isToday = calendar.isDateInToday(date)
        let isSelected = calendar.isDate(date, inSameDayAs: viewModel.selectedDate)
        let dimmed = viewModel.highlightedMood != nil && primaryMood != viewModel.highlightedMood
        let dayNumber = calendar.component(.day, from: date)

        return Button {
            viewModel.selectDate(date)
        } label: {
            VStack(spacing: 2) {
                Text("\(dayNumber)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(primaryMood?.tintColor ?? .primary)

                if !dayEntries.isEmpty {
                    HStack(spacing: 2) {
                        ForEach(0..<min(dayEntries.count, 3), id: \.self) { _ in
                            Circle()
                                .fill(primaryMood?.tintColor ?? AppTheme.accent)
                                .frame(width: 4, height: 4)
                        }
                    }
                } else {
                    Spacer().frame(height: 4)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                (primaryMood?.tintColor.opacity(0.16) ?? AppTheme.screenBackground)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(
                        isSelected ? Color.primary : (isToday ? AppTheme.accent : Color.clear),
                        lineWidth: isSelected ? 2 : 1.5
                    )
            )
            .opacity(dimmed ? 0.3 : 1.0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: date, entries: dayEntries))
    }

    private func accessibilityLabel(for date: Date, entries: [JournalEntry]) -> String {
        if entries.isEmpty {
            return "\(date.formattedMediumDate), no entries"
        }
        let moodText = entries.first?.mood.displayName ?? ""
        return "\(date.formattedMediumDate), \(entries.count) entries, primary mood \(moodText)"
    }

    private var moodLegendCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Mood Legend").font(.subheadline.weight(.semibold))
                Spacer()
                if viewModel.highlightedMood != nil {
                    Button("Show All") {
                        viewModel.highlightedMood = nil
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.accent)
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 6)], spacing: 6) {
                ForEach(Mood.allCases) { mood in
                    let isActive = viewModel.highlightedMood == mood
                    Button {
                        viewModel.toggleMoodHighlight(mood)
                    } label: {
                        HStack(spacing: 4) {
                            Text(mood.emoji)
                            Text(mood.displayName).font(.caption2.weight(.semibold)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 6)
                        .background(mood.tintColor.opacity(0.15))
                        .foregroundStyle(mood.tintColor)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(isActive ? mood.tintColor : Color.clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .journalCardStyle()
    }

    private var selectedDateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.selectedDate.formattedFullDate)
                        .font(.headline)
                    Text("\(viewModel.selectedDayEntries.count) \(viewModel.selectedDayEntries.count == 1 ? "entry" : "entries")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    showingNewEntrySheet = true
                } label: {
                    Label("Add", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }

            if !viewModel.selectedDayMoodSummary.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(viewModel.selectedDayMoodSummary, id: \.mood) { item in
                            HStack(spacing: 4) {
                                MoodBadgeView(mood: item.mood)
                                if item.count > 1 {
                                    Text("×\(item.count)")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }

            if viewModel.selectedDayEntries.isEmpty {
                EmptyStateView(
                    systemImage: "calendar.badge.plus",
                    title: "No Entries on This Date",
                    message: "Tap Add above to write a reflection for \(viewModel.selectedDate.formattedMediumDate)."
                )
            } else {
                ForEach(viewModel.selectedDayEntries) { entry in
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
