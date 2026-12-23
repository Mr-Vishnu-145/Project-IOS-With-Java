import Foundation
import SwiftUI

@MainActor
protocol AIMemoryServicing: AnyObject {
    func listMemories(approvalStatus: AIMemoryApprovalStatus?, activeOnly: Bool?) async throws -> [AIMemory]
    func createMemory(
        memoryType: AIMemoryType,
        content: String,
        sourceType: String?,
        sourceId: String?,
        approvalStatus: AIMemoryApprovalStatus?
    ) async throws -> AIMemory
    func updateMemory(
        id: UUID,
        memoryType: AIMemoryType?,
        content: String?,
        approvalStatus: AIMemoryApprovalStatus?,
        active: Bool?
    ) async throws -> AIMemory
    func deleteMemory(id: UUID) async throws
}

@MainActor
final class RemoteAIMemoryService: AIMemoryServicing {

    private let client: AuthenticatedAIHTTPClient

    init(client: AuthenticatedAIHTTPClient) {
        self.client = client
    }

    func listMemories(
        approvalStatus: AIMemoryApprovalStatus? = nil,
        activeOnly: Bool? = nil
    ) async throws -> [AIMemory] {
        var components = URLComponents(
            url: client.baseURL.appendingPathComponent("memories"),
            resolvingAgainstBaseURL: false
        )
        var items: [URLQueryItem] = []
        if let approvalStatus {
            items.append(URLQueryItem(name: "approvalStatus", value: approvalStatus.rawValue))
        }
        if let activeOnly {
            items.append(URLQueryItem(name: "activeOnly", value: activeOnly ? "true" : "false"))
        }
        if !items.isEmpty {
            components?.queryItems = items
        }
        guard let url = components?.url else { throw AIServiceError.invalidURL }
        return try await client.perform(URLRequest(url: url), decode: [AIMemory].self)
    }

    func createMemory(
        memoryType: AIMemoryType,
        content: String,
        sourceType: String? = "USER",
        sourceId: String? = nil,
        approvalStatus: AIMemoryApprovalStatus? = .approved
    ) async throws -> AIMemory {
        var request = URLRequest(url: client.baseURL.appendingPathComponent("memories"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try client.encodeBody(
            AIMemoryRequest(
                memoryType: memoryType,
                content: content,
                sourceType: sourceType,
                sourceId: sourceId,
                approvalStatus: approvalStatus
            )
        )
        return try await client.perform(request, decode: AIMemory.self)
    }

    func updateMemory(
        id: UUID,
        memoryType: AIMemoryType? = nil,
        content: String? = nil,
        approvalStatus: AIMemoryApprovalStatus? = nil,
        active: Bool? = nil
    ) async throws -> AIMemory {
        let url = client.baseURL.appendingPathComponent("memories").appendingPathComponent(id.uuidString)
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try client.encodeBody(
            AIMemoryUpdateRequest(
                memoryType: memoryType,
                content: content,
                approvalStatus: approvalStatus,
                active: active
            )
        )
        return try await client.perform(request, decode: AIMemory.self)
    }

    func deleteMemory(id: UUID) async throws {
        let url = client.baseURL.appendingPathComponent("memories").appendingPathComponent(id.uuidString)
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        try await client.performNoContent(request)
    }
}

private struct AIMemoryServiceEnvironmentKey: EnvironmentKey {
    static let defaultValue: (any AIMemoryServicing)? = nil
}

extension EnvironmentValues {
    var aiMemoryService: (any AIMemoryServicing)? {
        get { self[AIMemoryServiceEnvironmentKey.self] }
        set { self[AIMemoryServiceEnvironmentKey.self] = newValue }
    }
}
