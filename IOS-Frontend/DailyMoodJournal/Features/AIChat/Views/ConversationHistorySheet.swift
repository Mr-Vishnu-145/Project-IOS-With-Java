import SwiftUI

struct ConversationHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @Bindable var viewModel: AIChatViewModel

    @State private var renamingConversation: AIConversation?
    @State private var renameDraft: String = ""
    @State private var deletingConversation: AIConversation?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Status", selection: $viewModel.conversationFilter) {
                        Text("Active").tag(Optional(AIConversationStatus.active))
                        Text("Archived").tag(Optional(AIConversationStatus.archived))
                        Text("All").tag(Optional<AIConversationStatus>.none)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: viewModel.conversationFilter) { _, _ in
                        Task {
                            await viewModel.loadConversations(reset: true)
                        }
                    }
                }

                if let errorMessage = viewModel.historyErrorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                if viewModel.conversations.isEmpty && !viewModel.isLoadingConversations {
                    Section {
                        EmptyStateView(
                            systemImage: "bubble.left.and.bubble.right",
                            title: "No conversations yet",
                            message: "Start a chat with IOS AI to reflect on goals, habits, and personal growth.",
                            actionTitle: "New Conversation"
                        ) {
                            viewModel.startNewConversation()
                            dismiss()
                        }
                    }
                } else {
                    Section("History") {
                        ForEach(viewModel.conversations) { conversation in
                            conversationRow(conversation)
                        }

                        if viewModel.hasNextConversationsPage {
                            Button {
                                Task {
                                    await viewModel.loadMoreConversations()
                                }
                            } label: {
                                HStack {
                                    Spacer()
                                    if viewModel.isLoadingConversations {
                                        ProgressView()
                                    } else {
                                        Text("Load More")
                                            .fontWeight(.semibold)
                                    }
                                    Spacer()
                                }
                            }
                            .disabled(viewModel.isLoadingConversations)
                        }
                    }
                }
            }
            .navigationTitle("Conversations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        viewModel.startNewConversation()
                        dismiss()
                    } label: {
                        Label("New Chat", systemImage: "square.and.pencil")
                    }
                }
            }
            .task {
                await viewModel.loadConversations(reset: true)
            }
            .refreshable {
                await viewModel.loadConversations(reset: true)
            }
            .alert("Rename Conversation", isPresented: Binding(
                get: { renamingConversation != nil },
                set: { if !$0 { renamingConversation = nil } }
            )) {
                TextField("Title", text: $renameDraft)
                Button("Cancel", role: .cancel) {
                    renamingConversation = nil
                }
                Button("Save") {
                    if let target = renamingConversation {
                        Task {
                            await viewModel.renameConversation(target, newTitle: renameDraft)
                        }
                    }
                    renamingConversation = nil
                }
            }
            .confirmationDialog(
                "Delete Conversation?",
                isPresented: Binding(
                    get: { deletingConversation != nil },
                    set: { if !$0 { deletingConversation = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let target = deletingConversation {
                        Task {
                            await viewModel.deleteConversation(target)
                        }
                    }
                    deletingConversation = nil
                }
                Button("Cancel", role: .cancel) {
                    deletingConversation = nil
                }
            } message: {
                Text("This permanently deletes the conversation and its messages from your IOS AI history.")
            }
        }
    }

    private func conversationRow(_ conversation: AIConversation) -> some View {
        Button {
            Task {
                await viewModel.openConversation(conversation)
                dismiss()
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(conversation.title.isEmpty ? "Untitled Conversation" : conversation.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if viewModel.activeConversation?.id == conversation.id {
                            Text("Active")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(themeManager.currentTheme.accent.opacity(0.15))
                                .foregroundStyle(themeManager.currentTheme.accent)
                                .clipShape(Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        Text(conversation.updatedAt, style: .relative)
                        Text("•")
                        Text(conversation.status.displayName)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deletingConversation = conversation
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                let targetStatus: AIConversationStatus = conversation.status == .active ? .archived : .active
                Task {
                    await viewModel.setConversationStatus(conversation, status: targetStatus)
                }
            } label: {
                Label(
                    conversation.status == .active ? "Archive" : "Restore",
                    systemImage: conversation.status == .active ? "archivebox" : "tray.and.arrow.up"
                )
            }
            .tint(.orange)
        }
        .contextMenu {
            Button {
                renameDraft = conversation.title
                renamingConversation = conversation
            } label: {
                Label("Rename", systemImage: "pencil")
            }

            Button {
                let targetStatus: AIConversationStatus = conversation.status == .active ? .archived : .active
                Task {
                    await viewModel.setConversationStatus(conversation, status: targetStatus)
                }
            } label: {
                Label(
                    conversation.status == .active ? "Archive" : "Restore",
                    systemImage: conversation.status == .active ? "archivebox" : "tray.and.arrow.up"
                )
            }

            Divider()

            Button(role: .destructive) {
                deletingConversation = conversation
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}
