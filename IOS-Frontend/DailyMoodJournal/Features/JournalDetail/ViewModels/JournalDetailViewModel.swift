import Foundation
import Observation

@MainActor
@Observable
final class JournalDetailViewModel {

    private(set) var entry: JournalEntry
    private(set) var errorMessage: String?
    private(set) var didDelete: Bool = false
    private(set) var isEntryMissing: Bool = false

    private(set) var aiAnalysis: AIJournalAnalysis?
    private(set) var isAnalysingWithAI: Bool = false
    private(set) var aiAnalysisError: String?

    private let repository: any JournalRepository
    private let aiService: (any AIChatServicing)?
    private var changeToken: NotificationToken?

    init(
        entry: JournalEntry,
        repository: any JournalRepository,
        aiService: (any AIChatServicing)? = nil,
        notificationCenter: NotificationCenter = .default
    ) {
        self.entry = entry
        self.repository = repository
        self.aiService = aiService
        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.journalDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.reload()
            }
        }
    }

    func reload() async {
        guard !didDelete else { return }
        do {
            entry = try await repository.fetchEntry(id: entry.id)
            isEntryMissing = false
        } catch {
            isEntryMissing = true
            errorMessage = error.localizedDescription
        }
    }

    func togglePin() async {
        errorMessage = nil
        do {
            entry = try await repository.setPinned(!entry.isPinned, for: entry.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleFavorite() async {
        errorMessage = nil
        do {
            entry = try await repository.setFavorite(!entry.isFavorite, for: entry.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleStatus() async {
        errorMessage = nil
        let nextStatus: EntryStatus = entry.status == .draft ? .published : .draft
        do {
            entry = try await repository.updateStatus(nextStatus, for: entry.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteEntry() async -> Bool {
        errorMessage = nil
        do {
            try await repository.deleteEntry(id: entry.id)
            didDelete = true
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func analyseWithAI(refresh: Bool = false, using serviceOverride: (any AIChatServicing)? = nil) async {
        let activeService = serviceOverride ?? aiService
        guard let activeService else { return }
        guard !isAnalysingWithAI else { return }

        isAnalysingWithAI = true
        aiAnalysisError = nil
        defer { isAnalysingWithAI = false }

        do {
            aiAnalysis = try await activeService.analyseJournalEntry(entryId: entry.id, refresh: refresh)
        } catch is CancellationError {
            // Ignore task cancellation
        } catch {
            aiAnalysisError = error.localizedDescription
        }
    }
}
