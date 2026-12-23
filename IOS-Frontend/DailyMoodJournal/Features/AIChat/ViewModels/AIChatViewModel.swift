import Foundation
import Observation

@MainActor
@Observable
final class AIChatViewModel {

    private(set) var activeConversation: AIConversation?
    private(set) var messages: [AIMessage] = []
    var composerText: String = ""

    private(set) var conversations: [AIConversation] = []
    var conversationFilter: AIConversationStatus? = .active
    private(set) var currentConversationsPage: Int = 0
    private(set) var hasNextConversationsPage: Bool = false

    private(set) var currentMessagesPage: Int = 0
    private(set) var hasNextMessagesPage: Bool = false

    private(set) var isSending: Bool = false
    private(set) var isLoadingConversations: Bool = false
    private(set) var isLoadingMessages: Bool = false
    private(set) var isUpdatingConversation: Bool = false

    private(set) var errorMessage: String?
    private(set) var historyErrorMessage: String?
    private(set) var lastFailedPrompt: String?

    private(set) var feedbackByMessageID: [UUID: AIFeedbackRating] = [:]
    private(set) var feedbackSubmittingIDs: Set<UUID> = []
    private(set) var feedbackStatusMessage: String?
    private(set) var feedbackErrorMessage: String?

    private let service: any AIChatServicing
    private let pageSize: Int = 20
    private let messagesPageSize: Int = 50
    private var activeSendTask: Task<Void, Never>?
    private var activeLoadTask: Task<Void, Never>?

    init(service: any AIChatServicing) {
        self.service = service
    }

    var canSend: Bool {
        !isSending && !composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var conversationTitle: String {
        activeConversation?.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? (activeConversation?.title ?? "IOS AI")
            : "New Conversation"
    }

    func startNewConversation() {
        activeSendTask?.cancel()
        activeLoadTask?.cancel()
        isSending = false
        isLoadingMessages = false
        activeConversation = nil
        messages = []
        currentMessagesPage = 0
        hasNextMessagesPage = false
        errorMessage = nil
        lastFailedPrompt = nil
        feedbackStatusMessage = nil
        feedbackErrorMessage = nil
    }

    func cancelActiveSend() {
        activeSendTask?.cancel()
        activeSendTask = nil
        isSending = false
    }

    func dismissError() {
        errorMessage = nil
    }

    func dismissFeedbackStatus() {
        feedbackStatusMessage = nil
        feedbackErrorMessage = nil
    }

    func sendCurrentMessage() async {
        let trimmed = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending else { return }
        composerText = ""
        await performSend(trimmed)
    }

    func sendQuickPrompt(_ prompt: String) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSending else { return }
        await performSend(trimmed)
    }

    func retryLastSend() async {
        guard let prompt = lastFailedPrompt, !isSending else { return }
        await performSend(prompt)
    }

    private func performSend(_ trimmedPrompt: String) async {
        guard !isSending else { return }

        errorMessage = nil
        lastFailedPrompt = nil
        feedbackStatusMessage = nil
        feedbackErrorMessage = nil
        isSending = true

        let targetConversationID = activeConversation?.id
        let optimisticUserMessageID = UUID()
        let optimisticUserMessage = AIMessage(
            id: optimisticUserMessageID,
            conversationId: targetConversationID ?? UUID(),
            role: .user,
            content: trimmedPrompt,
            status: .success,
            createdAt: Date()
        )
        messages.append(optimisticUserMessage)

        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await self.service.sendMessage(
                    conversationId: targetConversationID,
                    message: trimmedPrompt
                )
                try Task.checkCancellation()

                if let index = self.messages.firstIndex(where: { $0.id == optimisticUserMessageID }) {
                    self.messages[index] = AIMessage(
                        id: optimisticUserMessageID,
                        conversationId: response.conversationId,
                        role: .user,
                        content: trimmedPrompt,
                        status: .success,
                        createdAt: optimisticUserMessage.createdAt
                    )
                }

                let assistantMessage = AIMessage(
                    id: response.messageId,
                    conversationId: response.conversationId,
                    role: .assistant,
                    content: response.answer,
                    status: response.status,
                    createdAt: response.createdAt
                )
                if !self.messages.contains(where: { $0.id == assistantMessage.id }) {
                    self.messages.append(assistantMessage)
                }

                if self.activeConversation == nil || self.activeConversation?.id != response.conversationId {
                    let synthesizedTitle = Self.makeConversationTitle(from: trimmedPrompt)
                    self.activeConversation = AIConversation(
                        id: response.conversationId,
                        title: synthesizedTitle,
                        status: .active,
                        createdAt: response.createdAt,
                        updatedAt: response.createdAt
                    )
                    Task { [weak self] in
                        await self?.refreshActiveConversationMetadata(id: response.conversationId)
                    }
                } else if var current = self.activeConversation {
                    current.updatedAt = response.createdAt
                    self.activeConversation = current
                    self.upsertConversationInList(current)
                }

                self.isSending = false
                self.activeSendTask = nil
            } catch is CancellationError {
                self.messages.removeAll { $0.id == optimisticUserMessageID }
                if self.composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.composerText = trimmedPrompt
                }
                self.isSending = false
                self.activeSendTask = nil
            } catch {
                self.messages.removeAll { $0.id == optimisticUserMessageID }
                self.lastFailedPrompt = trimmedPrompt
                self.errorMessage = error.localizedDescription
                self.isSending = false
                self.activeSendTask = nil
            }
        }

        activeSendTask = task
        await task.value
    }

    private func refreshActiveConversationMetadata(id: UUID) async {
        do {
            let fetched = try await service.getConversation(id: id)
            if activeConversation?.id == id {
                activeConversation = fetched
            }
            upsertConversationInList(fetched)
        } catch {
            // Keep locally synthesized title when metadata refresh fails silently.
        }
    }

    func loadConversations(reset: Bool = true) async {
        if reset {
            currentConversationsPage = 0
        }
        guard !isLoadingConversations else { return }

        isLoadingConversations = true
        historyErrorMessage = nil
        defer { isLoadingConversations = false }

        do {
            let page = try await service.listConversations(
                status: conversationFilter,
                page: currentConversationsPage,
                size: pageSize
            )
            if reset {
                conversations = page.content
            } else {
                let existingIDs = Set(conversations.map(\.id))
                let appended = page.content.filter { !existingIDs.contains($0.id) }
                conversations.append(contentsOf: appended)
            }
            hasNextConversationsPage = page.hasNext
        } catch is CancellationError {
            // Ignore task cancellation
        } catch {
            historyErrorMessage = error.localizedDescription
        }
    }

    func loadMoreConversations() async {
        guard hasNextConversationsPage, !isLoadingConversations else { return }
        currentConversationsPage += 1
        await loadConversations(reset: false)
    }

    func openConversation(_ conversation: AIConversation) async {
        activeSendTask?.cancel()
        activeLoadTask?.cancel()
        isSending = false
        errorMessage = nil
        lastFailedPrompt = nil
        feedbackStatusMessage = nil
        feedbackErrorMessage = nil

        activeConversation = conversation
        messages = []
        currentMessagesPage = 0
        hasNextMessagesPage = false
        isLoadingMessages = true

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isLoadingMessages = false
                self.activeLoadTask = nil
            }
            do {
                let page = try await self.service.listMessages(
                    conversationId: conversation.id,
                    page: 0,
                    size: self.messagesPageSize
                )
                try Task.checkCancellation()
                guard self.activeConversation?.id == conversation.id else { return }
                self.messages = Self.sortedChronologically(page.content)
                self.currentMessagesPage = page.page
                self.hasNextMessagesPage = page.hasNext
            } catch is CancellationError {
                // Ignore task cancellation
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
        activeLoadTask = task
        await task.value
    }

    func loadEarlierMessages() async {
        guard let conversation = activeConversation, hasNextMessagesPage, !isLoadingMessages else {
            return
        }
        isLoadingMessages = true
        defer { isLoadingMessages = false }

        do {
            let nextPage = currentMessagesPage + 1
            let page = try await service.listMessages(
                conversationId: conversation.id,
                page: nextPage,
                size: messagesPageSize
            )
            guard activeConversation?.id == conversation.id else { return }
            let existingIDs = Set(messages.map(\.id))
            let newItems = page.content.filter { !existingIDs.contains($0.id) }
            messages = Self.sortedChronologically(messages + newItems)
            currentMessagesPage = page.page
            hasNextMessagesPage = page.hasNext
        } catch is CancellationError {
            // Ignore task cancellation
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func renameConversation(_ conversation: AIConversation, newTitle: String) async {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isUpdatingConversation else { return }

        isUpdatingConversation = true
        historyErrorMessage = nil
        defer { isUpdatingConversation = false }

        do {
            let updated = try await service.updateConversation(
                id: conversation.id,
                title: trimmed,
                status: nil
            )
            upsertConversationInList(updated)
            if activeConversation?.id == updated.id {
                activeConversation = updated
            }
        } catch {
            historyErrorMessage = error.localizedDescription
        }
    }

    func setConversationStatus(_ conversation: AIConversation, status: AIConversationStatus) async {
        guard !isUpdatingConversation else { return }

        isUpdatingConversation = true
        historyErrorMessage = nil
        defer { isUpdatingConversation = false }

        do {
            let updated = try await service.updateConversation(
                id: conversation.id,
                title: nil,
                status: status
            )
            if let filter = conversationFilter, updated.status != filter {
                conversations.removeAll { $0.id == updated.id }
            } else {
                upsertConversationInList(updated)
            }
            if activeConversation?.id == updated.id {
                activeConversation = updated
            }
        } catch {
            historyErrorMessage = error.localizedDescription
        }
    }

    func deleteConversation(_ conversation: AIConversation) async {
        guard !isUpdatingConversation else { return }

        isUpdatingConversation = true
        historyErrorMessage = nil
        defer { isUpdatingConversation = false }

        do {
            try await service.deleteConversation(id: conversation.id)
            conversations.removeAll { $0.id == conversation.id }
            if activeConversation?.id == conversation.id {
                startNewConversation()
            }
        } catch {
            historyErrorMessage = error.localizedDescription
        }
    }

    func submitFeedback(
        for message: AIMessage,
        rating: AIFeedbackRating,
        comment: String? = nil
    ) async {
        guard message.role == .assistant else { return }
        guard feedbackByMessageID[message.id] == nil else {
            feedbackStatusMessage = "Feedback already submitted for this response."
            return
        }
        guard !feedbackSubmittingIDs.contains(message.id) else { return }

        feedbackSubmittingIDs.insert(message.id)
        feedbackErrorMessage = nil
        feedbackStatusMessage = nil
        defer { feedbackSubmittingIDs.remove(message.id) }

        let conversationID = activeConversation?.id ?? message.conversationId
        do {
            let saved = try await service.submitFeedback(
                conversationId: conversationID,
                messageId: message.id,
                rating: rating,
                comment: comment
            )
            feedbackByMessageID[message.id] = saved.rating
            feedbackStatusMessage = saved.rating == .helpful
                ? "Thanks — marked as helpful."
                : "Thanks — feedback recorded."
        } catch let error as AIServiceError {
            if case .conflict = error {
                feedbackByMessageID[message.id] = rating
                feedbackStatusMessage = "Feedback was already recorded for this message."
            } else {
                feedbackErrorMessage = error.localizedDescription
            }
        } catch {
            feedbackErrorMessage = error.localizedDescription
        }
    }

    private func upsertConversationInList(_ conversation: AIConversation) {
        if let index = conversations.firstIndex(where: { $0.id == conversation.id }) {
            conversations[index] = conversation
        } else {
            conversations.insert(conversation, at: 0)
        }
    }

    private static func sortedChronologically(_ items: [AIMessage]) -> [AIMessage] {
        items.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt < rhs.createdAt
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private static func makeConversationTitle(from prompt: String) -> String {
        let singleLine = prompt
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if singleLine.count <= 48 {
            return singleLine
        }
        let endIndex = singleLine.index(singleLine.startIndex, offsetBy: 45)
        return String(singleLine[..<endIndex]) + "..."
    }
}
