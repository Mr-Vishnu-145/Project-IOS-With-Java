import SwiftUI

struct JournalListView: View {
    @State var viewModel: JournalListViewModel
    let repository: any JournalRepository

    @AppStorage(AppConfiguration.StorageKeys.confirmBeforeDelete)
    private var confirmBeforeDelete: Bool = true

    @State private var showingNewEntrySheet = false
    @State private var entryPendingDeletion: JournalEntry?

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.entries.isEmpty {
                    ScrollView {
                        EmptyStateView(
                            systemImage: "book.closed",
                            title: "No Journal Entries Yet",
                            message: "Your reflections from the Java + PostgreSQL backend will appear here.",
                            actionTitle: "Add Journal Entry",
                            action: { showingNewEntrySheet = true }
                        )
                        .padding()
                    }
                    .background(AppTheme.screenBackground.ignoresSafeArea())
                } else {
                    List {
                        if let errorMessage = viewModel.errorMessage {
                            Section {
                                Text(errorMessage).font(.footnote).foregroundStyle(.red)
                            }
                        }

                        if !viewModel.pinnedEntries.isEmpty {
                            Section {
                                ForEach(viewModel.pinnedEntries) { entry in
                                    rowNavigationLink(for: entry)
                                }
                            } header: {
                                Label("Pinned", systemImage: "pin.fill")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppTheme.warmAmber)
                            }
                        }

                        if !viewModel.unpinnedEntries.isEmpty {
                            Section {
                                ForEach(viewModel.unpinnedEntries) { entry in
                                    rowNavigationLink(for: entry)
                                }
                            } header: {
                                Text(viewModel.pinnedEntries.isEmpty ? "All Entries" : "Entries")
                                    .font(.caption.weight(.semibold))
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(AppTheme.screenBackground.ignoresSafeArea())
                    .refreshable {
                        await viewModel.loadEntries()
                    }
                }
            }
            .navigationTitle("Journal")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort By", selection: $viewModel.sortOption) {
                            ForEach(JournalSortOption.listSortOptions) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                    } label: {
                        Label("Sort", systemImage: "arrow.up.arrow.down")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingNewEntrySheet = true } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(AppTheme.accent)
                    }
                }
            }
            .onChange(of: viewModel.sortOption) { _, _ in
                Task { await viewModel.loadEntries() }
            }
            .sheet(isPresented: $showingNewEntrySheet, onDismiss: {
                Task { await viewModel.loadEntries() }
            }) {
                JournalEditorView(
                    viewModel: JournalEditorViewModel(mode: .create, repository: repository)
                )
            }
            .confirmationDialog(
                "Delete this journal entry?",
                isPresented: Binding(
                    get: { entryPendingDeletion != nil },
                    set: { if !$0 { entryPendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete Entry", role: .destructive) {
                    if let target = entryPendingDeletion {
                        entryPendingDeletion = nil
                        Task { await viewModel.deleteEntry(target) }
                    }
                }
                Button("Cancel", role: .cancel) { entryPendingDeletion = nil }
            }
            .task {
                await viewModel.loadEntries()
            }
        }
    }

    private func rowNavigationLink(for entry: JournalEntry) -> some View {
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
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                Task { await viewModel.togglePin(for: entry) }
            } label: {
                Label(entry.isPinned ? "Unpin" : "Pin", systemImage: entry.isPinned ? "pin.slash" : "pin")
            }
            .tint(AppTheme.warmAmber)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                if confirmBeforeDelete {
                    entryPendingDeletion = entry
                } else {
                    Task { await viewModel.deleteEntry(entry) }
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}
