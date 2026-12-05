import SwiftUI

struct StreaksView: View {
    @State var viewModel: StreaksViewModel
    let repository: any JournalRepository

    @State private var showingNewEntrySheet = false

    private let calendar = Calendar.current

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .journalCardStyle()
                }

                heroStreakCard
                weeklyProgressCard
                goalCustomizationCard
                monthlyConsistencyCard
                milestonesSection
            }
            .padding()
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle("Goals & Streaks")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadStreaks()
        }
        .refreshable {
            await viewModel.loadStreaks()
        }
        .onChange(of: viewModel.weeklyGoal) { _, _ in
            Task { await viewModel.loadStreaks() }
        }
        .sheet(isPresented: $showingNewEntrySheet) {
            JournalEditorView(
                viewModel: JournalEditorViewModel(mode: .create, repository: repository)
            )
        }
    }

    private var heroStreakCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Current Streak")
                        .font(.caption.weight(.semibold))
                        .opacity(0.9)
                    Text("🔥 \(viewModel.stats.currentStreak) \(viewModel.stats.currentStreak == 1 ? "Day" : "Days")")
                        .font(.largeTitle.bold())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Longest Streak")
                        .font(.caption.weight(.semibold))
                        .opacity(0.9)
                    Text("\(viewModel.stats.longestStreak) Days")
                        .font(.title3.bold())
                }
            }

            Text(viewModel.encouragingMessage)
                .font(.subheadline)
                .opacity(0.95)

            HStack {
                Label(
                    viewModel.stats.todayLogged ? "Checked in today" : "Not logged yet today",
                    systemImage: viewModel.stats.todayLogged ? "checkmark.circle.fill" : "circle.dashed"
                )
                .font(.caption.weight(.semibold))

                Spacer()

                if !viewModel.stats.todayLogged {
                    Button("Log Today") {
                        showingNewEntrySheet = true
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.24))
                    .clipShape(Capsule())
                }
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [AppTheme.accent, AppTheme.accentSecondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
    }

    private var weeklyProgressCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Weekly Goal Progress")
                    .font(.headline)
                Spacer()
                Text("\(viewModel.stats.entriesThisWeek) / \(viewModel.weeklyGoal) days")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.accent)
            }

            ProgressView(value: viewModel.weeklyProgressFraction)
                .tint(AppTheme.accent)

            let weekStart = Date().startOfWeek(calendar: calendar)
            HStack(spacing: 8) {
                ForEach(0..<7, id: \.self) { offset in
                    if let day = calendar.date(byAdding: .day, value: offset, to: weekStart) {
                        let isLogged = viewModel.stats.activeDatesThisWeek.contains { calendar.isDate($0, inSameDayAs: day) }
                        VStack(spacing: 4) {
                            Text(day.formatted(.dateTime.weekday(.narrow)))
                                .font(.caption2.weight(.semibold))
                            Image(systemName: isLogged ? "checkmark.circle.fill" : "circle")
                                .font(.caption)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isLogged ? AppTheme.accent.opacity(0.16) : AppTheme.screenBackground)
                        .foregroundStyle(isLogged ? AppTheme.accent : .secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .journalCardStyle()
    }

    private var goalCustomizationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Weekly Target")
                .font(.headline)
            Stepper(value: $viewModel.weeklyGoal, in: 1...7) {
                Text("\(viewModel.weeklyGoal) \(viewModel.weeklyGoal == 1 ? "day" : "days") per week")
                    .font(.subheadline)
            }
            Text("A journaling day counts once per calendar date, even if you write multiple entries.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .journalCardStyle()
    }

    private var monthlyConsistencyCard: some View {
        let now = Date()
        let monthTitle = now.formatted(.dateTime.month(.wide).year())
        let daysInMonth = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        let activeDayNumbers = Set(viewModel.stats.activeDatesInMonth.map { calendar.component(.day, from: $0) })

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(monthTitle) Consistency").font(.headline)
                Spacer()
                Text("\(activeDayNumbers.count) active days")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(1...daysInMonth, id: \.self) { day in
                    let active = activeDayNumbers.contains(day)
                    Text("\(day)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(active ? AppTheme.accent : AppTheme.screenBackground)
                        .foregroundStyle(active ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .journalCardStyle()
    }

    private var milestonesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Achievements").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(viewModel.milestones) { milestone in
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: milestone.systemImage)
                            .font(.title3)
                            .foregroundStyle(milestone.isUnlocked ? AppTheme.accent : .secondary)
                        Text(milestone.title)
                            .font(.subheadline.weight(.bold))
                        Text(milestone.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Text(milestone.isUnlocked ? "Unlocked" : "In Progress")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background((milestone.isUnlocked ? AppTheme.accent : Color.secondary).opacity(0.14))
                            .foregroundStyle(milestone.isUnlocked ? AppTheme.accent : .secondary)
                            .clipShape(Capsule())
                    }
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
                    .opacity(milestone.isUnlocked ? 1 : 0.72)
                    .journalCardStyle()
                }
            }
        }
    }
}
