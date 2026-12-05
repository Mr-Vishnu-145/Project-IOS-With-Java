import SwiftUI

struct JournalDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @State var viewModel: JournalDetailViewModel
    let repository: any JournalRepository

    @AppStorage(AppConfiguration.StorageKeys.confirmBeforeDelete)
    private var confirmBeforeDelete: Bool = true

    @State private var showingEditSheet = false
    @State private var showingDeleteConfirmation = false

    var body: some View {
        Group {
            if viewModel.isEntryMissing {
                EmptyStateView(
                    systemImage: "doc.questionmark",
                    title: "Entry No Longer Available",
                    message: "This journal entry was deleted.",
                    actionTitle: "Go Back",
                    action: { dismiss() }
                )
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(AppTheme.screenBackground.ignoresSafeArea())
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if let errorMessage = viewModel.errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .journalCardStyle()
                        }

                        headerCard
                        notesCard
                        actionsCard
                        metadataCard
                    }
                    .padding()
                }
                .background(AppTheme.screenBackground.ignoresSafeArea())
            }
        }
        .navigationTitle("Reflection")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.reload()
        }
        .toolbar {
            if !viewModel.isEntryMissing {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.toggleFavorite() }
                    } label: {
                        Image(systemName: viewModel.entry.isFavorite ? "star.fill" : "star")
                            .foregroundStyle(viewModel.entry.isFavorite ? AppTheme.warmAmber : .primary)
                    }
                    .accessibilityLabel(viewModel.entry.isFavorite ? "Remove from Favorite Memories" : "Favorite Memory")

                    Button {
                        Task { await viewModel.togglePin() }
                    } label: {
                        Image(systemName: viewModel.entry.isPinned ? "pin.fill" : "pin")
                            .foregroundStyle(viewModel.entry.isPinned ? AppTheme.warmAmber : .primary)
                    }
                    Button("Edit") { showingEditSheet = true }
                }
            }
        }
        .sheet(isPresented: $showingEditSheet, onDismiss: {
            Task { await viewModel.reload() }
        }) {
            JournalEditorView(
                viewModel: JournalEditorViewModel(mode: .edit(viewModel.entry), repository: repository)
            )
        }
        .confirmationDialog(
            "Delete this journal entry?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Entry", role: .destructive) {
                Task {
                    if await viewModel.deleteEntry() {
                        dismiss()
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text(viewModel.entry.mood.emoji)
                    .font(.largeTitle)
                    .frame(width: 56, height: 56)
                    .background(viewModel.entry.mood.tintColor.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.entry.title).font(.title3.bold())
                    Text(viewModel.entry.journalDate.formattedFullDate).font(.subheadline).foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                MoodBadgeView(mood: viewModel.entry.mood)
                StatusBadgeView(status: viewModel.entry.status)
                if viewModel.entry.isPinned { PinnedBadgeView() }
            }

            Label(viewModel.entry.category.displayName, systemImage: viewModel.entry.category.systemImageName)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

            if !viewModel.entry.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(viewModel.entry.tags, id: \.self) { tag in
                            Text("#\(tag)")
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(AppTheme.accent.opacity(0.12))
                                .foregroundStyle(AppTheme.accent)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .journalCardStyle(highlighted: viewModel.entry.isPinned)
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reflection Notes").font(.headline)
            Text(viewModel.entry.notesPreview)
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .journalCardStyle()
    }

    private var actionsCard: some View {
        VStack(spacing: 10) {
            Button { showingEditSheet = true } label: {
                Label("Edit Entry", systemImage: "pencil")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(AppTheme.accent.opacity(0.14))
                    .foregroundStyle(AppTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 10) {
                Button {
                    Task { await viewModel.togglePin() }
                } label: {
                    Label(
                        viewModel.entry.isPinned ? "Unpin" : "Pin Entry",
                        systemImage: viewModel.entry.isPinned ? "pin.slash" : "pin.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(AppTheme.warmAmber.opacity(0.14))
                    .foregroundStyle(AppTheme.warmAmber)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button {
                    Task { await viewModel.toggleStatus() }
                } label: {
                    Label(
                        viewModel.entry.status == .draft ? "Publish" : "Move to Draft",
                        systemImage: viewModel.entry.status == .draft ? "checkmark.seal" : "doc.text"
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(AppTheme.screenBackground)
                    .foregroundStyle(.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            Button(role: .destructive) {
                if confirmBeforeDelete {
                    showingDeleteConfirmation = true
                } else {
                    Task {
                        if await viewModel.deleteEntry() {
                            dismiss()
                        }
                    }
                }
            } label: {
                Label("Delete Entry", systemImage: "trash")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color.red.opacity(0.12))
                    .foregroundStyle(.red)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .journalCardStyle()
    }

    private var metadataCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Details").font(.subheadline.weight(.semibold))
            HStack {
                Text("Created").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(viewModel.entry.createdAt.formattedDateTime).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            HStack {
                Text("Last Updated").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text(viewModel.entry.updatedAt.formattedDateTime).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .journalCardStyle()
    }
}
