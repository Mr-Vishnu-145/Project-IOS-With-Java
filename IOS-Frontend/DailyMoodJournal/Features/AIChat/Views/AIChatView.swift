import SwiftUI

struct AIChatView: View {
    @Environment(ThemeManager.self) private var themeManager
    @Environment(\.aiMemoryService) private var aiMemoryService

    @State private var viewModel: AIChatViewModel
    @State private var showingHistory = false
    @State private var showingMemorySheet = false
    @State private var renamingActive = false
    @State private var renameDraft = ""
    @State private var confirmingDeleteActive = false

    private let starterPrompts = [
        "Help me turn today's reflection into one realistic habit.",
        "What patterns might be holding back my focus this week?",
        "Let's design a calm evening wind-down routine.",
        "Help me prioritize one meaningful goal for tomorrow."
    ]

    init(service: any AIChatServicing) {
        _viewModel = State(initialValue: AIChatViewModel(service: service))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                messageScrollArea

                if let feedbackStatus = viewModel.feedbackStatusMessage {
                    statusBanner(text: feedbackStatus, isError: false) {
                        viewModel.dismissFeedbackStatus()
                    }
                } else if let feedbackError = viewModel.feedbackErrorMessage {
                    statusBanner(text: feedbackError, isError: true) {
                        viewModel.dismissFeedbackStatus()
                    }
                }

                if let errorMessage = viewModel.errorMessage {
                    errorBanner(message: errorMessage)
                }

                composerBar
            }
            .background(themeManager.currentTheme.screenBackground.ignoresSafeArea())
            .navigationTitle(viewModel.conversationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingHistory = true
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                    .accessibilityLabel("Conversation history")
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if aiMemoryService != nil {
                        Button {
                            showingMemorySheet = true
                        } label: {
                            Image(systemName: "brain.head.profile")
                        }
                        .accessibilityLabel("AI Personal Memory")
                    }

                    if let active = viewModel.activeConversation {
                        Menu {
                            Button {
                                renameDraft = active.title
                                renamingActive = true
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }

                            Button(role: .destructive) {
                                confirmingDeleteActive = true
                            } label: {
                                Label("Delete Conversation", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("Conversation options")
                    }

                    Button {
                        viewModel.startNewConversation()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("New conversation")
                }
            }
            .sheet(isPresented: $showingHistory) {
                ConversationHistorySheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showingMemorySheet) {
                if let aiMemoryService {
                    NavigationStack {
                        AIMemoryView(service: aiMemoryService)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Done") {
                                        showingMemorySheet = false
                                    }
                                }
                            }
                    }
                }
            }
            .alert("Rename Conversation", isPresented: $renamingActive) {
                TextField("Title", text: $renameDraft)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    if let active = viewModel.activeConversation {
                        Task {
                            await viewModel.renameConversation(active, newTitle: renameDraft)
                        }
                    }
                }
            }
            .confirmationDialog(
                "Delete Conversation?",
                isPresented: $confirmingDeleteActive,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let active = viewModel.activeConversation {
                        Task {
                            await viewModel.deleteConversation(active)
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently deletes the current conversation and its messages.")
            }
        }
    }

    private var messageScrollArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if viewModel.hasNextMessagesPage {
                        Button {
                            Task {
                                await viewModel.loadEarlierMessages()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if viewModel.isLoadingMessages {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                                Text(viewModel.isLoadingMessages ? "Loading earlier messages..." : "Load earlier messages")
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.vertical, 6)
                        }
                        .disabled(viewModel.isLoadingMessages)
                    }

                    if viewModel.messages.isEmpty && !viewModel.isLoadingMessages && !viewModel.isSending {
                        emptyConversationState
                    } else {
                        ForEach(viewModel.messages) { message in
                            AIChatBubbleView(
                                message: message,
                                submittedFeedback: viewModel.feedbackByMessageID[message.id],
                                isSubmittingFeedback: viewModel.feedbackSubmittingIDs.contains(message.id)
                            ) { rating, comment in
                                Task {
                                    await viewModel.submitFeedback(for: message, rating: rating, comment: comment)
                                }
                            }
                            .id(message.id)
                        }
                    }

                    if viewModel.isSending {
                        typingIndicatorBubble
                            .id("typing-indicator")
                    }

                    if viewModel.isLoadingMessages && viewModel.messages.isEmpty {
                        ProgressView("Loading messages...")
                            .padding(.vertical, 24)
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("bottom-anchor")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: viewModel.messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom-anchor", anchor: .bottom)
                }
            }
            .onChange(of: viewModel.isSending) { _, sending in
                if sending {
                    withAnimation(.easeOut(duration: 0.2)) {
                        proxy.scrollTo("bottom-anchor", anchor: .bottom)
                    }
                }
            }
        }
    }

    private var emptyConversationState: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 36))
                    .foregroundStyle(themeManager.currentTheme.accent)
                    .padding(14)
                    .background(themeManager.currentTheme.accent.opacity(0.12))
                    .clipShape(Circle())

                Text("IOS Personal Growth AI")
                    .font(.title3.weight(.semibold))

                Text("A private space to explore habits, discipline, clarity, and reflections with supportive guidance grounded in what you choose to share.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 20)

            VStack(alignment: .leading, spacing: 10) {
                Text("Start with a prompt")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                ForEach(starterPrompts, id: \.self) { prompt in
                    Button {
                        Task {
                            await viewModel.sendQuickPrompt(prompt)
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.up.forward.circle.fill")
                                .foregroundStyle(themeManager.currentTheme.accent)
                            Text(prompt)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                            Spacer()
                        }
                        .padding(12)
                        .background(themeManager.currentTheme.cardBackground)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(themeManager.currentTheme.cardBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isSending)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private var typingIndicatorBubble: some View {
        HStack {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Thinking...")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(themeManager.currentTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(themeManager.currentTheme.cardBorder, lineWidth: 1)
            )

            Spacer()
        }
    }

    private func errorBanner(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            if viewModel.lastFailedPrompt != nil {
                Button("Retry") {
                    Task {
                        await viewModel.retryLastSend()
                    }
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Button {
                viewModel.dismissError()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.red.opacity(0.08))
    }

    private func statusBanner(text: String, isError: Bool, onDismiss: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .orange : themeManager.currentTheme.accent)
            Text(text)
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background((isError ? Color.orange : themeManager.currentTheme.accent).opacity(0.1))
    }

    private var composerBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message IOS AI...", text: $viewModel.composerText, axis: .vertical)
                .lineLimit(1...5)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(themeManager.currentTheme.cardBackground)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(themeManager.currentTheme.cardBorder, lineWidth: 1)
                )

            if viewModel.isSending {
                Button {
                    viewModel.cancelActiveSend()
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Cancel request")
            } else {
                Button {
                    Task {
                        await viewModel.sendCurrentMessage()
                    }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(viewModel.canSend ? themeManager.currentTheme.accent : Color.secondary.opacity(0.4))
                }
                .disabled(!viewModel.canSend)
                .accessibilityLabel("Send message")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(themeManager.currentTheme.screenBackground)
    }
}
