import Foundation
import XCTest
@testable import DailyMoodJournal

// MARK: - HTTP Protocol Stub for Real Networking Verification

private final class AIURLProtocolStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    nonisolated(unsafe) static var recordedRequests: [URLRequest] = []
    nonisolated(unsafe) static var recordedBodyData: [Data] = []

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.recordedRequests.append(request)

        var capturedBody = Data()
        if let body = request.httpBody {
            capturedBody = body
        } else if let stream = request.httpBodyStream {
            stream.open()
            let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
            defer {
                buffer.deallocate()
                stream.close()
            }
            while stream.hasBytesAvailable {
                let read = stream.read(buffer, maxLength: 4096)
                if read > 0 {
                    capturedBody.append(buffer, count: read)
                } else {
                    break
                }
            }
        }
        Self.recordedBodyData.append(capturedBody)

        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    static func reset() {
        requestHandler = nil
        recordedRequests = []
        recordedBodyData = []
    }
}

// MARK: - Service Doubles

@MainActor
private final class MockAIChatService: AIChatServicing {
    var sendHandler: ((UUID?, String) async throws -> AIChatResponse)?
    var listConversationsHandler: ((AIConversationStatus?, Int, Int) async throws -> AIPageResponse<AIConversation>)?
    var getConversationHandler: ((UUID) async throws -> AIConversation)?
    var listMessagesHandler: ((UUID, Int, Int) async throws -> AIPageResponse<AIMessage>)?
    var updateConversationHandler: ((UUID, String?, AIConversationStatus?) async throws -> AIConversation)?
    var deleteConversationHandler: ((UUID) async throws -> Void)?
    var submitFeedbackHandler: ((UUID?, UUID, AIFeedbackRating, String?) async throws -> AIFeedbackResponse)?
    var analyseJournalHandler: ((String, Bool) async throws -> AIJournalAnalysis)?
    var insightsHandler: (() async throws -> AIJournalInsights)?

    private(set) var sendCallCount = 0
    private(set) var lastSentConversationID: UUID?
    private(set) var lastSentMessage: String?
    private(set) var feedbackCallCount = 0

    func sendMessage(conversationId: UUID?, message: String) async throws -> AIChatResponse {
        sendCallCount += 1
        lastSentConversationID = conversationId
        lastSentMessage = message
        if let sendHandler {
            return try await sendHandler(conversationId, message)
        }
        throw AIServiceError.serverError("Mock sendHandler not configured.")
    }

    func listConversations(status: AIConversationStatus?, page: Int, size: Int) async throws -> AIPageResponse<AIConversation> {
        if let listConversationsHandler {
            return try await listConversationsHandler(status, page, size)
        }
        return AIPageResponse(content: [], page: page, size: size, totalElements: 0, totalPages: 0, hasNext: false, hasPrevious: false)
    }

    func getConversation(id: UUID) async throws -> AIConversation {
        if let getConversationHandler {
            return try await getConversationHandler(id)
        }
        return AIConversation(id: id, title: "Conversation", status: .active, createdAt: Date(), updatedAt: Date())
    }

    func listMessages(conversationId: UUID, page: Int, size: Int) async throws -> AIPageResponse<AIMessage> {
        if let listMessagesHandler {
            return try await listMessagesHandler(conversationId, page, size)
        }
        return AIPageResponse(content: [], page: page, size: size, totalElements: 0, totalPages: 0, hasNext: false, hasPrevious: false)
    }

    func updateConversation(id: UUID, title: String?, status: AIConversationStatus?) async throws -> AIConversation {
        if let updateConversationHandler {
            return try await updateConversationHandler(id, title, status)
        }
        return AIConversation(id: id, title: title ?? "Updated", status: status ?? .active, createdAt: Date(), updatedAt: Date())
    }

    func deleteConversation(id: UUID) async throws {
        if let deleteConversationHandler {
            try await deleteConversationHandler(id)
        }
    }

    func submitFeedback(conversationId: UUID?, messageId: UUID, rating: AIFeedbackRating, comment: String?) async throws -> AIFeedbackResponse {
        feedbackCallCount += 1
        if let submitFeedbackHandler {
            return try await submitFeedbackHandler(conversationId, messageId, rating, comment)
        }
        return AIFeedbackResponse(
            id: UUID(),
            conversationId: conversationId ?? UUID(),
            messageId: messageId,
            rating: rating,
            comment: comment,
            createdAt: Date()
        )
    }

    func analyseJournalEntry(entryId: String, refresh: Bool) async throws -> AIJournalAnalysis {
        if let analyseJournalHandler {
            return try await analyseJournalHandler(entryId, refresh)
        }
        throw AIServiceError.serverError("Mock analyseJournalHandler not configured.")
    }

    func fetchJournalInsights() async throws -> AIJournalInsights {
        if let insightsHandler {
            return try await insightsHandler()
        }
        throw AIServiceError.serverError("Mock insightsHandler not configured.")
    }
}

@MainActor
private final class MockAIMemoryService: AIMemoryServicing {
    var memories: [AIMemory] = []
    var shouldThrowError: Error?

    func listMemories(approvalStatus: AIMemoryApprovalStatus?, activeOnly: Bool?) async throws -> [AIMemory] {
        if let shouldThrowError { throw shouldThrowError }
        return memories.filter { item in
            let matchesStatus = approvalStatus == nil || item.approvalStatus == approvalStatus
            let matchesActive = activeOnly != true || item.active
            return matchesStatus && matchesActive
        }
    }

    func createMemory(
        memoryType: AIMemoryType,
        content: String,
        sourceType: String?,
        sourceId: String?,
        approvalStatus: AIMemoryApprovalStatus?
    ) async throws -> AIMemory {
        if let shouldThrowError { throw shouldThrowError }
        let now = Date()
        let created = AIMemory(
            id: UUID(),
            memoryType: memoryType,
            content: content,
            sourceType: sourceType,
            sourceId: sourceId,
            approvalStatus: approvalStatus ?? .pending,
            active: approvalStatus == .approved,
            createdAt: now,
            updatedAt: now
        )
        memories.insert(created, at: 0)
        return created
    }

    func updateMemory(
        id: UUID,
        memoryType: AIMemoryType?,
        content: String?,
        approvalStatus: AIMemoryApprovalStatus?,
        active: Bool?
    ) async throws -> AIMemory {
        if let shouldThrowError { throw shouldThrowError }
        guard let index = memories.firstIndex(where: { $0.id == id }) else {
            throw AIServiceError.notFound("Memory not found.")
        }
        var current = memories[index]
        if let memoryType { current.memoryType = memoryType }
        if let content { current.content = content }
        if let approvalStatus { current.approvalStatus = approvalStatus }
        if let active { current.active = active }
        current.updatedAt = Date()
        memories[index] = current
        return current
    }

    func deleteMemory(id: UUID) async throws {
        if let shouldThrowError { throw shouldThrowError }
        memories.removeAll { $0.id == id }
    }
}

@MainActor
private final class StubAIJournalRepository: JournalRepository {
    var entry: JournalEntry

    init(entry: JournalEntry) {
        self.entry = entry
    }

    func fetchEntries(filter: JournalFilter, sortBy: JournalSortOption) async throws -> [JournalEntry] { [entry] }
    func fetchEntry(id: String) async throws -> JournalEntry { entry }
    func fetchDashboardStatistics(referenceDate: Date) async throws -> DashboardStatistics { .empty }
    func fetchStreakStatistics(referenceDate: Date, weeklyGoal: Int) async throws -> StreakStatistics { .empty }
    func fetchMemories(referenceDate: Date) async throws -> MemoriesCollection {
        MemoriesCollection(favorites: [], sameDayPreviousYears: [], recentHighlights: [])
    }

    func createEntry(
        title: String,
        notes: String,
        mood: Mood,
        category: JournalCategory,
        journalDate: Date,
        status: EntryStatus,
        isPinned: Bool,
        isFavorite: Bool,
        promptCategory: PromptCategory?,
        promptQuestion: String?,
        tags: [String]
    ) async throws -> JournalEntry { entry }

    func updateEntry(_ entry: JournalEntry) async throws -> JournalEntry { entry }
    func setPinned(_ isPinned: Bool, for id: String) async throws -> JournalEntry { entry }
    func setFavorite(_ isFavorite: Bool, for id: String) async throws -> JournalEntry { entry }
    func updateStatus(_ status: EntryStatus, for id: String) async throws -> JournalEntry { entry }
    func deleteEntry(id: String) async throws {}
    func exportEntries(format: ExportFormat) async throws -> ExportFileResult {
        ExportFileResult(filename: "export.json", data: Data(), contentType: "application/json")
    }
}

// MARK: - Tests

@MainActor
final class AIChatTests: XCTestCase {

    override func tearDown() {
        AIURLProtocolStub.reset()
        super.tearDown()
    }

    private func makeMockedHTTPClient(
        token: @escaping @MainActor () -> String? = { "initial-jwt" },
        refresh: (@MainActor () async throws -> String)? = nil
    ) -> AuthenticatedAIHTTPClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [AIURLProtocolStub.self]
        let session = URLSession(configuration: config)
        return AuthenticatedAIHTTPClient(
            baseURL: URL(string: "https://example.test/api/ai")!,
            session: session,
            accessTokenProvider: token,
            tokenRefreshHandler: refresh
        )
    }

    private func makeHTTPResponse(url: URL, statusCode: Int, json: String = "{}") -> (HTTPURLResponse, Data) {
        let response = HTTPURLResponse(
            url: url,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (response, Data(json.utf8))
    }

    // Scenarios 1 & 2: User sends first AI message (null conversationId) and second message in same conversation
    func testSendFirstAndSecondMessageReusesReturnedConversationId() async throws {
        let client = makeMockedHTTPClient()
        let service = RemoteAIChatService(httpClient: client)
        let vm = AIChatViewModel(service: service)

        let conversationUUID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let msg1UUID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let msg2UUID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

        var requestIndex = 0
        AIURLProtocolStub.requestHandler = { request in
            requestIndex += 1
            let url = request.url!
            if url.path.hasSuffix("/chat") {
                if requestIndex == 1 {
                    return self.makeHTTPResponse(url: url, statusCode: 200, json: """
                    {
                      "conversationId": "\(conversationUUID.uuidString)",
                      "messageId": "\(msg1UUID.uuidString)",
                      "answer": "Let's start with one consistent 10-minute habit.",
                      "status": "SUCCESS",
                      "createdAt": "2026-12-22T10:00:00Z"
                    }
                    """)
                } else {
                    return self.makeHTTPResponse(url: url, statusCode: 200, json: """
                    {
                      "conversationId": "\(conversationUUID.uuidString)",
                      "messageId": "\(msg2UUID.uuidString)",
                      "answer": "Great — pick an exact cue right after breakfast.",
                      "status": "SUCCESS",
                      "createdAt": "2026-12-22T10:01:00Z"
                    }
                    """)
                }
            }
            return self.makeHTTPResponse(url: url, statusCode: 200, json: """
            {
              "id": "\(conversationUUID.uuidString)",
              "title": "Build discipline",
              "status": "ACTIVE",
              "createdAt": "2026-12-22T10:00:00Z",
              "updatedAt": "2026-12-22T10:00:00Z"
            }
            """)
        }

        vm.composerText = "I want to build discipline."
        await vm.sendCurrentMessage()

        XCTAssertEqual(vm.activeConversation?.id, conversationUUID)
        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertEqual(vm.messages.first?.role, .user)
        XCTAssertEqual(vm.messages.last?.role, .assistant)
        XCTAssertEqual(vm.messages.last?.id, msg1UUID)

        let firstChatBody = try XCTUnwrap(
            AIURLProtocolStub.recordedBodyData.first.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        )
        XCTAssertTrue(firstChatBody["conversationId"] is NSNull)
        XCTAssertEqual(firstChatBody["message"] as? String, "I want to build discipline.")

        vm.composerText = "How should I schedule it?"
        await vm.sendCurrentMessage()

        XCTAssertEqual(vm.activeConversation?.id, conversationUUID)
        XCTAssertEqual(vm.messages.count, 4)
        XCTAssertEqual(vm.messages.last?.id, msg2UUID)

        let chatBodies = zip(AIURLProtocolStub.recordedRequests, AIURLProtocolStub.recordedBodyData)
            .filter { $0.0.url?.path.hasSuffix("/chat") == true }
            .map { $0.1 }
        let secondChatBody = try XCTUnwrap(
            chatBodies.last.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        )
        XCTAssertEqual((secondChatBody["conversationId"] as? String)?.lowercased(), conversationUUID.uuidString.lowercased())
    }

    // Scenarios 3, 4, 5 & 6: Conversation history, reopen, pagination, rename, and delete
    func testConversationHistoryOpenRenameAndDelete() async {
        let service = MockAIChatService()
        let vm = AIChatViewModel(service: service)

        let conv1 = AIConversation(id: UUID(), title: "Morning Focus", status: .active, createdAt: Date().addingTimeInterval(-3600), updatedAt: Date().addingTimeInterval(-1800))
        let conv2 = AIConversation(id: UUID(), title: "Evening Reflection", status: .active, createdAt: Date().addingTimeInterval(-7200), updatedAt: Date().addingTimeInterval(-3600))

        service.listConversationsHandler = { _, page, size in
            if page == 0 {
                return AIPageResponse(content: [conv1], page: 0, size: size, totalElements: 2, totalPages: 2, hasNext: true, hasPrevious: false)
            }
            return AIPageResponse(content: [conv2], page: 1, size: size, totalElements: 2, totalPages: 2, hasNext: false, hasPrevious: true)
        }

        let olderMsg = AIMessage(id: UUID(), conversationId: conv2.id, role: .user, content: "Earlier prompt", status: .success, createdAt: Date().addingTimeInterval(-200))
        let newerMsg = AIMessage(id: UUID(), conversationId: conv2.id, role: .assistant, content: "Earlier response", status: .success, createdAt: Date().addingTimeInterval(-100))
        service.listMessagesHandler = { id, page, size in
            XCTAssertEqual(id, conv2.id)
            return AIPageResponse(content: [newerMsg, olderMsg], page: page, size: size, totalElements: 2, totalPages: 1, hasNext: false, hasPrevious: false)
        }

        await vm.loadConversations(reset: true)
        XCTAssertEqual(vm.conversations, [conv1])
        XCTAssertTrue(vm.hasNextConversationsPage)

        await vm.loadMoreConversations()
        XCTAssertEqual(vm.conversations, [conv1, conv2])
        XCTAssertFalse(vm.hasNextConversationsPage)

        await vm.openConversation(conv2)
        XCTAssertEqual(vm.activeConversation?.id, conv2.id)
        XCTAssertEqual(vm.messages.map(\.id), [olderMsg.id, newerMsg.id])

        service.updateConversationHandler = { id, title, status in
            AIConversation(id: id, title: title ?? conv2.title, status: status ?? .active, createdAt: conv2.createdAt, updatedAt: Date())
        }
        await vm.renameConversation(conv2, newTitle: "Renamed Evening Plan")
        XCTAssertEqual(vm.activeConversation?.title, "Renamed Evening Plan")

        var deletedID: UUID?
        service.deleteConversationHandler = { id in
            deletedID = id
        }
        await vm.deleteConversation(conv2)
        XCTAssertEqual(deletedID, conv2.id)
        XCTAssertNil(vm.activeConversation)
        XCTAssertTrue(vm.messages.isEmpty)
        XCTAssertFalse(vm.conversations.contains(where: { $0.id == conv2.id }))
    }

    // Scenario 7: User submits feedback and duplicate submissions are blocked
    func testFeedbackSubmissionPreventsDuplicates() async {
        let service = MockAIChatService()
        let vm = AIChatViewModel(service: service)

        let conversationID = UUID()
        let assistantMessage = AIMessage(
            id: UUID(),
            conversationId: conversationID,
            role: .assistant,
            content: "Try writing down one priority tonight.",
            status: .success,
            createdAt: Date()
        )

        await vm.submitFeedback(for: assistantMessage, rating: .helpful, comment: "Very practical")
        XCTAssertEqual(service.feedbackCallCount, 1)
        XCTAssertEqual(vm.feedbackByMessageID[assistantMessage.id], .helpful)

        await vm.submitFeedback(for: assistantMessage, rating: .notHelpful, comment: nil)
        XCTAssertEqual(service.feedbackCallCount, 1)
    }

    // Scenarios 8, 9 & 10: List, approve, edit, toggle active, and delete AI memories
    func testAIMemoryLifecycleListApproveEditAndDelete() async {
        let memoryService = MockAIMemoryService()
        let pending = AIMemory(
            id: UUID(),
            memoryType: .goal,
            content: "Read 20 pages before bed",
            sourceType: "CONVERSATION",
            sourceId: nil,
            approvalStatus: .pending,
            active: false,
            createdAt: Date(),
            updatedAt: Date()
        )
        memoryService.memories = [pending]

        let vm = AIMemoryViewModel(service: memoryService)
        await vm.loadMemories()
        XCTAssertEqual(vm.memories.count, 1)
        XCTAssertEqual(vm.pendingCount, 1)

        await vm.approveMemory(pending)
        XCTAssertEqual(vm.memories.first?.approvalStatus, .approved)
        XCTAssertEqual(vm.memories.first?.active, true)

        let editedSuccess = await vm.editMemory(vm.memories[0], memoryType: .habit, content: "Read 25 pages every evening")
        XCTAssertTrue(editedSuccess)
        XCTAssertEqual(vm.memories.first?.memoryType, .habit)
        XCTAssertEqual(vm.memories.first?.content, "Read 25 pages every evening")

        await vm.setActive(vm.memories[0], isActive: false)
        XCTAssertEqual(vm.memories.first?.active, false)

        await vm.deleteMemory(vm.memories[0])
        XCTAssertTrue(vm.memories.isEmpty)
    }

    // Scenario 11 & 12: Journal entry analysis and Dashboard journal insights without modifying entry
    func testJournalAnalysisAndDashboardInsights() async {
        let chatService = MockAIChatService()
        let entryID = UUID().uuidString
        let entry = JournalEntry(
            id: entryID,
            title: "Deep work sprint",
            notes: "Finished design review without checking phone.",
            mood: .happy,
            category: .work,
            journalDate: Date(),
            createdAt: Date(),
            updatedAt: Date(),
            status: .published,
            isPinned: false
        )
        let repo = StubAIJournalRepository(entry: entry)

        chatService.analyseJournalHandler = { requestedID, refresh in
            XCTAssertEqual(requestedID, entryID)
            return AIJournalAnalysis(
                journalEntryId: requestedID,
                mainThemes: ["Focus", "Phone discipline"],
                possibleEmotions: ["Pride", "Calm"],
                challenges: ["Distraction temptation"],
                achievements: ["Completed design review"],
                suggestions: ["Keep phone in another room tomorrow morning"],
                followUpQuestion: "What helped you stay locked in today?",
                interpretationNotice: "AI reflection is supportive and never alters your original journal entry.",
                refreshed: refresh,
                updatedAt: Date()
            )
        }

        let detailVM = JournalDetailViewModel(entry: entry, repository: repo, aiService: chatService)
        await detailVM.analyseWithAI()
        XCTAssertEqual(detailVM.aiAnalysis?.mainThemes, ["Focus", "Phone discipline"])
        XCTAssertEqual(detailVM.entry.notes, entry.notes)

        chatService.insightsHandler = {
            AIJournalInsights(
                analyzedEntriesCount: 4,
                sufficientEvidence: true,
                evidenceNotice: "Based on 4 analysed journal entries.",
                topThemes: [.init(label: "Focus", count: 3)],
                topPossibleEmotions: [.init(label: "Calm", count: 3)],
                recentAnalyses: []
            )
        }

        let dashboardVM = DashboardViewModel(repository: repo, aiService: chatService)
        await dashboardVM.loadAIInsights()
        XCTAssertEqual(dashboardVM.aiInsights?.analyzedEntriesCount, 4)
        XCTAssertEqual(dashboardVM.aiInsights?.topThemes.first?.label, "Focus")
    }

    // Scenario 13: Access token expires during request -> single refresh -> retry succeeds
    func testExpiredAccessTokenRefreshesOnceAndRetries() async throws {
        var currentToken = "expired-token"
        var refreshCount = 0

        let client = makeMockedHTTPClient(
            token: { currentToken },
            refresh: {
                refreshCount += 1
                currentToken = "fresh-token"
                return currentToken
            }
        )
        let service = RemoteAIChatService(httpClient: client)

        let conversationID = UUID()
        let messageID = UUID()
        var attempt = 0

        AIURLProtocolStub.requestHandler = { request in
            attempt += 1
            let authHeader = request.value(forHTTPHeaderField: "Authorization")
            if attempt == 1 {
                XCTAssertEqual(authHeader, "Bearer expired-token")
                return self.makeHTTPResponse(url: request.url!, statusCode: 401, json: #"{"message":"Token expired"}"#)
            }
            XCTAssertEqual(authHeader, "Bearer fresh-token")
            return self.makeHTTPResponse(url: request.url!, statusCode: 200, json: """
            {
              "conversationId": "\(conversationID.uuidString)",
              "messageId": "\(messageID.uuidString)",
              "answer": "Recovered after token refresh.",
              "status": "SUCCESS",
              "createdAt": "2026-12-22T10:00:00Z"
            }
            """)
        }

        let response = try await service.sendMessage(conversationId: nil, message: "Hello")
        XCTAssertEqual(refreshCount, 1)
        XCTAssertEqual(attempt, 2)
        XCTAssertEqual(response.answer, "Recovered after token refresh.")
    }

    // Scenario 14 & 15: Network unavailable and HTTP 429 rate limit handling + retry recovery
    func testOfflineAndRateLimitErrorsSurfaceCleanlyAndAllowRetry() async {
        let client = makeMockedHTTPClient()
        let service = RemoteAIChatService(httpClient: client)
        let vm = AIChatViewModel(service: service)

        AIURLProtocolStub.requestHandler = { _ in
            throw URLError(.notConnectedToInternet)
        }
        vm.composerText = "Help me plan my week"
        await vm.sendCurrentMessage()
        XCTAssertNotNil(vm.errorMessage)
        XCTAssertEqual(vm.lastFailedPrompt, "Help me plan my week")

        AIURLProtocolStub.requestHandler = { request in
            self.makeHTTPResponse(url: request.url!, statusCode: 429, json: #"{"message":"Too many AI requests. Please wait."}"#)
        }
        await vm.retryLastSend()
        XCTAssertEqual(vm.errorMessage, "Too many AI requests. Please wait.")
        XCTAssertEqual(vm.lastFailedPrompt, "Help me plan my week")
    }

    // Scenario 16: Switching accounts prevents cross-user state leakage
    func testAccountSwitchIsolatesAIConversationsAndMemories() async {
        var activeAccountToken = "user-a-token"
        let client = makeMockedHTTPClient(token: { activeAccountToken })

        let chatServiceUserA = RemoteAIChatService(httpClient: client)
        let memoryServiceUserA = RemoteAIMemoryService(httpClient: client)
        let chatVMUserA = AIChatViewModel(service: chatServiceUserA)
        let memoryVMUserA = AIMemoryViewModel(service: memoryServiceUserA)

        let userAConvID = UUID()
        let userAMemID = UUID()
        let userBConvID = UUID()

        AIURLProtocolStub.requestHandler = { request in
            let auth = request.value(forHTTPHeaderField: "Authorization")
            if request.url!.path.hasSuffix("/conversations") {
                if auth == "Bearer user-a-token" {
                    return self.makeHTTPResponse(url: request.url!, statusCode: 200, json: """
                    {"content":[{"id":"\(userAConvID.uuidString)","title":"User A Private Chat","status":"ACTIVE","createdAt":"2026-12-22T10:00:00Z","updatedAt":"2026-12-22T10:00:00Z"}],"page":0,"size":20,"totalElements":1,"totalPages":1,"hasNext":false,"hasPrevious":false}
                    """)
                }
                return self.makeHTTPResponse(url: request.url!, statusCode: 200, json: """
                {"content":[{"id":"\(userBConvID.uuidString)","title":"User B Private Chat","status":"ACTIVE","createdAt":"2026-12-22T10:00:00Z","updatedAt":"2026-12-22T10:00:00Z"}],"page":0,"size":20,"totalElements":1,"totalPages":1,"hasNext":false,"hasPrevious":false}
                """)
            }
            if auth == "Bearer user-a-token" {
                return self.makeHTTPResponse(url: request.url!, statusCode: 200, json: """
                [{"id":"\(userAMemID.uuidString)","memoryType":"GOAL","content":"User A secret goal","sourceType":"USER_DIRECT","sourceId":null,"approvalStatus":"APPROVED","active":true,"createdAt":"2026-12-22T10:00:00Z","updatedAt":"2026-12-22T10:00:00Z"}]
                """)
            }
            return self.makeHTTPResponse(url: request.url!, statusCode: 200, json: "[]")
        }

        await chatVMUserA.loadConversations()
        await memoryVMUserA.loadMemories()
        XCTAssertEqual(chatVMUserA.conversations.map(\.title), ["User A Private Chat"])
        XCTAssertEqual(memoryVMUserA.memories.map(\.content), ["User A secret goal"])

        // Simulate user logout + account switch (DailyMoodJournalApp recreates view hierarchy via .id(activeUser.id))
        activeAccountToken = "user-b-token"
        let chatVMUserB = AIChatViewModel(service: RemoteAIChatService(httpClient: client))
        let memoryVMUserB = AIMemoryViewModel(service: RemoteAIMemoryService(httpClient: client))
        await chatVMUserB.loadConversations()
        await memoryVMUserB.loadMemories()

        XCTAssertEqual(chatVMUserB.conversations.map(\.title), ["User B Private Chat"])
        XCTAssertFalse(chatVMUserB.conversations.contains(where: { $0.id == userAConvID }))
        XCTAssertTrue(memoryVMUserB.memories.isEmpty)
    }
}
