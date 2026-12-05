import Foundation
import Observation

struct StreakMilestone: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let systemImage: String
    let isUnlocked: Bool
}

@MainActor
@Observable
final class StreaksViewModel {

    private(set) var stats: StreakStatistics = .empty
    private(set) var isLoading: Bool = false
    private(set) var errorMessage: String?

    var weeklyGoal: Int {
        didSet {
            let clamped = max(1, min(7, weeklyGoal))
            if weeklyGoal != clamped {
                weeklyGoal = clamped
                return
            }
            userDefaults.set(weeklyGoal, forKey: AppConfiguration.StorageKeys.weeklyGoalTarget)
        }
    }

    private let repository: any JournalRepository
    private let userDefaults: UserDefaults
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        userDefaults: UserDefaults = .standard,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.userDefaults = userDefaults
        let savedGoal = userDefaults.object(forKey: AppConfiguration.StorageKeys.weeklyGoalTarget) as? Int
        self.weeklyGoal = max(1, min(7, savedGoal ?? AppConfiguration.defaultWeeklyGoal))

        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadStreaks()
            }
        }
    }

    var weeklyProgressFraction: Double {
        guard weeklyGoal > 0 else { return 0 }
        return min(1.0, Double(stats.entriesThisWeek) / Double(weeklyGoal))
    }

    var encouragingMessage: String {
        if stats.todayLogged {
            return "You've logged a reflection today. Showing up consistently builds quiet clarity."
        }
        if stats.currentStreak > 0 {
            return "You have a \(stats.currentStreak)-day rhythm going. Take a gentle moment whenever you're ready."
        }
        return "Every reflection counts, whether daily or once a week. Start fresh whenever it suits you."
    }

    var milestones: [StreakMilestone] {
        [
            StreakMilestone(
                id: "first",
                title: "First Reflection",
                subtitle: "Log at least 1 journaling day",
                systemImage: "leaf.fill",
                isUnlocked: stats.totalActiveDays >= 1
            ),
            StreakMilestone(
                id: "three",
                title: "3-Day Flow",
                subtitle: "Reach a 3-day streak",
                systemImage: "flame.fill",
                isUnlocked: stats.longestStreak >= 3
            ),
            StreakMilestone(
                id: "weekly",
                title: "Weekly Goal Met",
                subtitle: "Reach \(weeklyGoal) journaling days this week",
                systemImage: "checkmark.seal.fill",
                isUnlocked: stats.entriesThisWeek >= weeklyGoal
            ),
            StreakMilestone(
                id: "seven",
                title: "7-Day Rhythm",
                subtitle: "Reach a 7-day longest streak",
                systemImage: "star.fill",
                isUnlocked: stats.longestStreak >= 7
            )
        ]
    }

    func loadStreaks(referenceDate: Date = Date()) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            stats = try await repository.fetchStreakStatistics(referenceDate: referenceDate, weeklyGoal: weeklyGoal)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
