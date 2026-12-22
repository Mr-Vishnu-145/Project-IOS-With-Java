import Foundation
import Observation

@MainActor
@Observable
final class ReflectionPromptsViewModel {

    var selectedCategory: PromptCategory? = nil {
        didSet {
            promptIndex = 0
        }
    }
    var promptIndex: Int = 0
    var responseText: String = ""
    var selectedMood: Mood? = .calm
    var editingReflection: ReflectionResponse?

    private(set) var savedReflections: [ReflectionResponse] = []
    private(set) var availableEntries: [JournalEntry] = []
    private(set) var isLoading: Bool = false
    private(set) var isSaving: Bool = false
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?

    private let repository: any JournalRepository
    private var changeToken: NotificationToken?

    init(
        repository: any JournalRepository,
        notificationCenter: NotificationCenter = .default
    ) {
        self.repository = repository
        self.changeToken = NotificationToken(
            notificationCenter: notificationCenter,
            name: AppConfiguration.reflectionDataDidChangeNotification
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.loadData()
            }
        }
    }

    var activePrompts: [DailyPromptItem] {
        PromptCatalog.prompts(for: selectedCategory)
    }

    var currentPrompt: DailyPromptItem {
        let pool = activePrompts
        guard !pool.isEmpty else { return PromptCatalog.dailyPrompt() }
        return pool[abs(promptIndex) % pool.count]
    }

    var wordCount: Int {
        let trimmed = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        return trimmed.split { $0.isWhitespace || $0.isNewline }.count
    }

    var canSave: Bool {
        !isSaving && !responseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func showNextPrompt() {
        editingReflection = nil
        promptIndex += 1
        statusMessage = nil
        errorMessage = nil
    }

    func loadData() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            async let reflectionsTask = repository.fetchReflections(category: selectedCategory)
            async let entriesTask = repository.fetchEntries(filter: JournalFilter(), sortBy: .newestFirst)
            savedReflections = try await reflectionsTask
            availableEntries = try await entriesTask
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func saveReflection() async {
        guard !isSaving else { return }
        let trimmed = responseText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "Please write a brief reflection before saving."
            return
        }
        guard responseText.count <= AppConfiguration.maxPromptResponseLength else {
            errorMessage = "Reflection must be \(AppConfiguration.maxPromptResponseLength) characters or fewer."
            return
        }

        isSaving = true
        errorMessage = nil
        statusMessage = nil
        defer { isSaving = false }

        let question = editingReflection?.promptQuestion ?? currentPrompt.question
        let category = editingReflection?.promptCategory ?? currentPrompt.category
        let payload = ReflectionResponsePayload(
            promptCategory: category,
            promptQuestion: question,
            responseText: trimmed,
            mood: selectedMood,
            reflectionDate: RemoteJournalRepository.dateOnlyFormatter.string(from: editingReflection?.reflectionDate ?? Date()),
            linkedEntryId: editingReflection?.linkedEntryId
        )

        do {
            if let existing = editingReflection {
                _ = try await repository.updateReflection(id: existing.id, payload: payload)
                statusMessage = "Reflection updated."
                editingReflection = nil
            } else {
                _ = try await repository.createReflection(payload)
                statusMessage = "Reflection saved."
            }
            responseText = ""
            await loadData()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func beginEditing(_ reflection: ReflectionResponse) {
        editingReflection = reflection
        responseText = reflection.responseText
        selectedMood = reflection.mood
        statusMessage = nil
        errorMessage = nil
    }

    func cancelEditing() {
        editingReflection = nil
        responseText = ""
        errorMessage = nil
    }

    func deleteReflection(_ reflection: ReflectionResponse) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        statusMessage = nil
        do {
            try await repository.deleteReflection(id: reflection.id)
            if editingReflection?.id == reflection.id {
                cancelEditing()
            }
            statusMessage = "Reflection deleted."
            await loadData()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func promoteToJournalEntry(_ reflection: ReflectionResponse) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        statusMessage = nil
        do {
            _ = try await repository.promoteReflectionToJournal(id: reflection.id)
            statusMessage = "Saved as a new journal entry."
            await loadData()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func attachReflection(_ reflection: ReflectionResponse, toEntry entry: JournalEntry) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        errorMessage = nil
        statusMessage = nil
        do {
            _ = try await repository.attachReflection(id: reflection.id, toEntryId: entry.id)
            statusMessage = "Attached to \"\(entry.title)\"."
            await loadData()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
