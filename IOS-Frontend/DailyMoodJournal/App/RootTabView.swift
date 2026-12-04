import SwiftUI

/// Primary 4-tab container for the SwiftUI iOS client backed by Java + MySQL.
struct RootTabView: View {
    enum Tab: Hashable {
        case dashboard, journal, search, settings
    }

    let repository: any JournalRepository
    let appLockManager: AppLockManager

    @State private var selectedTab: Tab = .dashboard

    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(
                viewModel: DashboardViewModel(repository: repository),
                repository: repository,
                onViewAllEntries: { selectedTab = .journal }
            )
            .tabItem { Label("Dashboard", systemImage: "house.fill") }
            .tag(Tab.dashboard)

            JournalListView(
                viewModel: JournalListViewModel(repository: repository),
                repository: repository
            )
            .tabItem { Label("Journal", systemImage: "book.pages.fill") }
            .tag(Tab.journal)

            SearchFilterView(
                viewModel: SearchFilterViewModel(repository: repository),
                repository: repository
            )
            .tabItem { Label("Search", systemImage: "magnifyingglass") }
            .tag(Tab.search)

            SettingsView(
                viewModel: SettingsViewModel(
                    repository: repository,
                    appLockManager: appLockManager
                )
            )
            .tabItem { Label("Settings", systemImage: "gearshape.fill") }
            .tag(Tab.settings)
        }
        .tint(AppTheme.accent)
    }
}
