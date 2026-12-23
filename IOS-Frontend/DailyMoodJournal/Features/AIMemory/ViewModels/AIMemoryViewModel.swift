import Foundation
import Observation

@MainActor
@Observable
final class AIMemoryViewModel {

    private(set) var memories: [AIMemory] = []
    var selectedApprovalFilter: AIMemoryApprovalStatus? = nil
    var showActiveOnly: Bool = false

    private(set) var isLoading: Bool = false
    private(set) var isSaving: Bool = false
    private(set) var mutatingIDs: Set<UUID> = []
    private(set) var errorMessage: String?

    private let service: any AIMemoryServicing

    init(service: any AIMemoryServicing) {
        self.service = service
    }

    var pendingCount: Int {
        memories.filter { $0.approvalStatus == .pending }.count
    }

    func loadMemories() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            memories = try await service.listMemories(
                approvalStatus: selectedApprovalFilter,
                activeOnly: showActiveOnly ? true : nil
            )
        } catch is CancellationError {
            // Ignore task cancellation
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createMemory(
        memoryType: AIMemoryType,
        content: String,
        approvedImmediately: Bool = true
    ) async -> Bool {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSaving else { return false }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            _ = try await service.createMemory(
                memoryType: memoryType,
                content: trimmed,
                sourceType: "USER_DIRECT",
                sourceId: nil,
                approvalStatus: approvedImmediately ? .approved : .pending
            )
            await loadMemories()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func approveMemory(_ memory: AIMemory) async {
        await updateMemory(
            id: memory.id,
            memoryType: nil,
            content: nil,
            approvalStatus: .approved,
            active: true
        )
    }

    func rejectMemory(_ memory: AIMemory) async {
        await updateMemory(
            id: memory.id,
            memoryType: nil,
            content: nil,
            approvalStatus: .rejected,
            active: false
        )
    }

    func editMemory(_ memory: AIMemory, memoryType: AIMemoryType, content: String) async -> Bool {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return await updateMemory(
            id: memory.id,
            memoryType: memoryType,
            content: trimmed,
            approvalStatus: nil,
            active: nil
        )
    }

    func setActive(_ memory: AIMemory, isActive: Bool) async {
        await updateMemory(
            id: memory.id,
            memoryType: nil,
            content: nil,
            approvalStatus: nil,
            active: isActive
        )
    }

    @discardableResult
    private func updateMemory(
        id: UUID,
        memoryType: AIMemoryType?,
        content: String?,
        approvalStatus: AIMemoryApprovalStatus?,
        active: Bool?
    ) async -> Bool {
        guard !mutatingIDs.contains(id) else { return false }
        mutatingIDs.insert(id)
        errorMessage = nil
        defer { mutatingIDs.remove(id) }

        do {
            _ = try await service.updateMemory(
                id: id,
                memoryType: memoryType,
                content: content,
                approvalStatus: approvalStatus,
                active: active
            )
            await loadMemories()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteMemory(_ memory: AIMemory) async {
        guard !mutatingIDs.contains(memory.id) else { return }
        mutatingIDs.insert(memory.id)
        errorMessage = nil
        defer { mutatingIDs.remove(memory.id) }

        do {
            try await service.deleteMemory(id: memory.id)
            await loadMemories()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
