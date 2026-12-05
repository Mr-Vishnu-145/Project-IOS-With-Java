import SwiftUI

struct SearchFilterView: View {
    @State var viewModel: SearchFilterViewModel
    let repository: any JournalRepository

    @State private var showingFilterSheet = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                activeFilterStrip

                Group {
                    if let errorMessage = viewModel.errorMessage {
                        ScrollView {
                            EmptyStateView(
                                systemImage: "exclamationmark.triangle",
                                title: "Invalid Filter Range",
                                message: errorMessage,
                                actionTitle: "Clear Filters",
                                action: { Task { await viewModel.clearAllFilters() } }
                            )
                            .padding()
                        }
                    } else if viewModel.results.isEmpty {
                        ScrollView {
                            EmptyStateView(
                                systemImage: "magnifyingglass",
                                title: viewModel.hasActiveFilters ? "No Matching Entries" : "Nothing to Search Yet",
                                message: viewModel.hasActiveFilters
                                    ? "Try adjusting your search keywords or clearing active filters."
                                    : "Create a journal entry first, then search across your journal entries here.",
                                actionTitle: viewModel.hasActiveFilters ? "Clear All Filters" : nil,
                                action: viewModel.hasActiveFilters ? { Task { await viewModel.clearAllFilters() } } : nil
                            )
                            .padding()
                        }
                    } else {
                        List {
                            Section {
                                ForEach(viewModel.results) { entry in
                                    ZStack {
                                        NavigationLink {
                                            JournalDetailView(
                                                viewModel: JournalDetailViewModel(entry: entry, repository: repository),
                                                repository: repository
                                            )
                                        } label: {
                                            EmptyView()
                                        }
                                        .opacity(0)

                                        JournalRowView(entry: entry)
                                    }
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                }
                            } header: {
                                Text("\(viewModel.results.count) \(viewModel.results.count == 1 ? "result" : "results")")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .navigationTitle("Search & Filter")
            .searchable(
                text: $viewModel.filter.searchText,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search titles or notes"
            )
            .onChange(of: viewModel.filter) { _, _ in
                Task { await viewModel.applySearchAndFilters() }
            }
            .onChange(of: viewModel.sortOption) { _, _ in
                Task { await viewModel.applySearchAndFilters() }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort By", selection: $viewModel.sortOption) {
                            ForEach(JournalSortOption.searchSortOptions) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingFilterSheet = true } label: {
                        Label(
                            viewModel.activeFacetCount > 0 ? "Filter (\(viewModel.activeFacetCount))" : "Filter",
                            systemImage: viewModel.activeFacetCount > 0
                                ? "line.3.horizontal.decrease.circle.fill"
                                : "line.3.horizontal.decrease.circle"
                        )
                    }
                }
            }
            .sheet(isPresented: $showingFilterSheet) {
                FilterSheetView(filter: $viewModel.filter)
            }
            .task {
                await viewModel.applySearchAndFilters()
            }
        }
    }

    @ViewBuilder
    private var activeFilterStrip: some View {
        if viewModel.hasActiveFilters {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let mood = viewModel.filter.mood {
                        filterChip("\(mood.emoji) \(mood.displayName)") { viewModel.filter.mood = nil }
                    }
                    if let category = viewModel.filter.category {
                        filterChip(category.displayName) { viewModel.filter.category = nil }
                    }
                    if let status = viewModel.filter.status {
                        filterChip(status.displayName) { viewModel.filter.status = nil }
                    }
                    if viewModel.filter.pinnedOnly {
                        filterChip("Pinned") { viewModel.filter.pinnedOnly = false }
                    }
                    if viewModel.filter.useDateRange {
                        filterChip("Date Range") {
                            viewModel.filter.useDateRange = false
                            viewModel.filter.startDate = nil
                            viewModel.filter.endDate = nil
                        }
                    }
                    Button("Clear All") {
                        Task { await viewModel.clearAllFilters() }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.terracotta)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .background(AppTheme.cardBackground)
        }
    }

    private func filterChip(_ title: String, onRemove: @escaping () -> Void) -> some View {
        Button(action: onRemove) {
            HStack(spacing: 4) {
                Text(title).font(.caption.weight(.medium))
                Image(systemName: "xmark.circle.fill").font(.caption2)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppTheme.accent.opacity(0.14))
            .foregroundStyle(AppTheme.accent)
            .clipShape(Capsule())
        }
    }
}
