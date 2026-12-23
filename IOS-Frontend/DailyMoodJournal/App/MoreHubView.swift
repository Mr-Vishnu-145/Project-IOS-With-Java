import SwiftUI

struct MoreHubView: View {
    @Environment(ThemeManager.self) private var themeManager
    @Environment(\.aiMemoryService) private var aiMemoryService
    let repository: any JournalRepository
    let appLockManager: AppLockManager
    let reminderManager: ReminderManager
    var authSessionManager: AuthSessionManager? = nil

    var body: some View {
        NavigationStack {
            List {
                Section("Reflection & Insights") {
                    NavigationLink {
                        SearchFilterView(
                            viewModel: SearchFilterViewModel(repository: repository),
                            repository: repository
                        )
                    } label: {
                        Label("Search & Filter", systemImage: "magnifyingglass")
                    }

                    NavigationLink {
                        ReflectionPromptsView(
                            viewModel: ReflectionPromptsViewModel(repository: repository),
                            repository: repository
                        )
                    } label: {
                        Label("Reflection Prompts", systemImage: "sparkles")
                    }

                    NavigationLink {
                        StreaksView(
                            viewModel: StreaksViewModel(repository: repository),
                            repository: repository
                        )
                    } label: {
                        Label("Goals & Streaks", systemImage: "flame.fill")
                    }

                    NavigationLink {
                        MemoriesView(
                            viewModel: MemoriesViewModel(repository: repository),
                            repository: repository
                        )
                    } label: {
                        Label("Memory Timeline", systemImage: "clock.arrow.circlepath")
                    }

                    if let aiMemoryService {
                        NavigationLink {
                            AIMemoryView(service: aiMemoryService)
                        } label: {
                            Label("AI Personal Memory", systemImage: "brain.head.profile")
                        }
                    }
                }

                Section("Personalization & Widgets") {
                    NavigationLink {
                        WidgetSettingsView(repository: repository)
                    } label: {
                        Label("Home Screen Widgets", systemImage: "rectangle.3.group")
                    }

                    NavigationLink {
                        PersonalizationStudioView(reminderManager: reminderManager)
                    } label: {
                        Label("Personalization Studio", systemImage: "paintpalette.fill")
                    }

                    NavigationLink {
                        RemindersView(manager: reminderManager)
                    } label: {
                        Label("Smart Reminders", systemImage: "bell.badge.fill")
                    }
                }

                Section("Privacy & Settings") {
                    NavigationLink {
                        PrivacyControlsView(
                            viewModel: SettingsViewModel(
                                repository: repository,
                                appLockManager: appLockManager,
                                authSessionManager: authSessionManager
                            ),
                            repository: repository
                        )
                    } label: {
                        Label("Privacy, Lock & Export", systemImage: "lock.shield.fill")
                    }

                    NavigationLink {
                        SettingsView(
                            viewModel: SettingsViewModel(
                                repository: repository,
                                appLockManager: appLockManager,
                                authSessionManager: authSessionManager
                            ),
                            repository: repository,
                            reminderManager: reminderManager
                        )
                    } label: {
                        Label("App Settings & Data", systemImage: "gearshape.fill")
                    }
                }
            }
            .navigationTitle("Explore")
            .tint(themeManager.accentColor)
        }
    }
}
