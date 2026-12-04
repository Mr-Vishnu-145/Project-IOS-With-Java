import SwiftUI

/// Modal filter sheet allowing users to combine Mood, Category, Status, Pinned, and Date Range filters.
struct FilterSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var filter: JournalFilter

    var body: some View {
        NavigationStack {
            Form {
                Section("Mood") {
                    Picker("Mood", selection: $filter.mood) {
                        Text("Any Mood").tag(Mood?.none)
                        ForEach(Mood.allCases) { mood in
                            Text("\(mood.emoji) \(mood.displayName)").tag(Mood?.some(mood))
                        }
                    }
                }

                Section("Category") {
                    Picker("Category", selection: $filter.category) {
                        Text("Any Category").tag(JournalCategory?.none)
                        ForEach(JournalCategory.allCases) { category in
                            Label(category.displayName, systemImage: category.systemImageName)
                                .tag(JournalCategory?.some(category))
                        }
                    }
                }

                Section("Status & Pinning") {
                    Picker("Entry Status", selection: $filter.status) {
                        Text("All Statuses").tag(EntryStatus?.none)
                        ForEach(EntryStatus.allCases) { status in
                            Text(status.displayName).tag(EntryStatus?.some(status))
                        }
                    }

                    Toggle("Pinned Entries Only", isOn: $filter.pinnedOnly)
                        .tint(AppTheme.warmAmber)
                }

                Section("Date Range") {
                    Toggle("Filter by Date Range", isOn: Binding(
                        get: { filter.useDateRange },
                        set: { enabled in
                            filter.useDateRange = enabled
                            if enabled {
                                if filter.startDate == nil {
                                    filter.startDate = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
                                }
                                if filter.endDate == nil {
                                    filter.endDate = Date()
                                }
                            }
                        }
                    ))
                    .tint(AppTheme.accent)

                    if filter.useDateRange {
                        DatePicker(
                            "From",
                            selection: Binding(
                                get: { filter.startDate ?? Date() },
                                set: { filter.startDate = $0 }
                            ),
                            displayedComponents: [.date]
                        )

                        DatePicker(
                            "To",
                            selection: Binding(
                                get: { filter.endDate ?? Date() },
                                set: { filter.endDate = $0 }
                            ),
                            displayedComponents: [.date]
                        )

                        if let start = filter.startDate,
                           let end = filter.endDate,
                           start.startOfDay() > end.endOfDay() {
                            Text(JournalValidationError.invalidDateRange.localizedDescription ?? "Start date must be on or before end date.")
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                    }
                }

                if filter.hasActiveFilters {
                    Section {
                        Button("Clear All Filters", role: .destructive) {
                            filter.clearAll()
                        }
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}
