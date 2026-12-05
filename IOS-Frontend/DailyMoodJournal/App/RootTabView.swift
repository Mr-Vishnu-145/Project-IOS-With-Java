import SwiftUI

/// Primary 5-tab container integrating existing workflows with Calendar, Calm Corner, and More hub.
struct RootTabView: View {
    enum Tab: Hashable {
        case dashboard, journal, calendar, calm, more
    }

    @Environment(ThemeManager.self) private var themeManager
    let repository: any JournalRepository
    let appLockManager: AppLockManager
    let reminderManager: ReminderManager
    var authSessionManager: AuthSessionManager? = nil

    @State private var selectedTab: Tab = .dashboard

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(
                viewModel: DashboardViewModel(repository: repository),
                repository: repository,
                appLockManager: appLockManager,
                reminderManager: reminderManager,
                onViewAllEntries: { selectedTab = .journal },
                onOpenCalendar: { selectedTab = .calendar }
            )
            .tabItem { Label("Home", systemImage: "house.fill") }
            .tag(Tab.dashboard)

            JournalListView(
                viewModel: JournalListViewModel(repository: repository),
                repository: repository
            )
            .tabItem { Label("Journal", systemImage: "book.pages.fill") }
            .tag(Tab.journal)

            MoodCalendarView(
                viewModel: MoodCalendarViewModel(repository: repository),
                repository: repository
            )
            .tabItem { Label("Calendar", systemImage: "calendar") }
            .tag(Tab.calendar)

            CalmCornerView(
                viewModel: CalmCornerViewModel()
            )
            .tabItem { Label("Calm", systemImage: "leaf.fill") }
            .tag(Tab.calm)

            MoreHubView(
                repository: repository,
                appLockManager: appLockManager,
                reminderManager: reminderManager,
                authSessionManager: authSessionManager
            )
            .tabItem { Label("More", systemImage: "square.grid.2x2.fill") }
            .tag(Tab.more)
        }
        .tint(themeManager.accentColor)
    }
}
