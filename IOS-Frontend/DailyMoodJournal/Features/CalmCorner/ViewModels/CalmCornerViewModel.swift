import Foundation
import Observation

enum BreathingPhase: String, Equatable, Sendable {
    case inhale = "Inhale Slowly"
    case hold = "Hold Gently"
    case exhale = "Exhale Softly"
    case pause = "Rest & Pause"

    var durationSeconds: Int {
        switch self {
        case .inhale: return 4
        case .hold: return 4
        case .exhale: return 4
        case .pause: return 2
        }
    }

    var next: BreathingPhase {
        switch self {
        case .inhale: return .hold
        case .hold: return .exhale
        case .exhale: return .pause
        case .pause: return .inhale
        }
    }

    var targetScale: CGFloat {
        switch self {
        case .inhale, .hold: return 1.15
        case .exhale, .pause: return 0.78
        }
    }
}

@MainActor
@Observable
final class CalmCornerViewModel {

    // MARK: - Guided Breathing State
    var selectedBreathDuration: Int = 60 {
        didSet {
            if !isBreathingRunning {
                resetBreathing()
            }
        }
    }
    private(set) var breathingRemaining: Int = 60
    private(set) var breathingPhase: BreathingPhase = .inhale
    private(set) var phaseSecondsRemaining: Int = BreathingPhase.inhale.durationSeconds
    private(set) var isBreathingRunning: Bool = false
    private(set) var didCompleteBreathing: Bool = false

    // MARK: - Five-Senses Grounding State
    let groundingPrompts: [String] = [
        "5 things you can see around you",
        "4 things you can physically touch",
        "3 sounds you can hear right now",
        "2 scents in the air",
        "1 thing you appreciate in this moment"
    ]
    var groundingCompleted: [Bool] = [false, false, false, false, false]

    // MARK: - Gratitude Pause State
    var gratitudeNote: String = ""
    private(set) var gratitudeSavedMessage: String?

    // MARK: - Mindfulness Timer State
    var selectedMindfulDuration: Int = 180 {
        didSet {
            if !isMindfulRunning {
                resetMindfulTimer()
            }
        }
    }
    private(set) var mindfulRemaining: Int = 180
    private(set) var isMindfulRunning: Bool = false
    private(set) var didCompleteMindful: Bool = false

    private var breathingTask: Task<Void, Never>?
    private var mindfulTask: Task<Void, Never>?

    var groundingCompletedCount: Int {
        groundingCompleted.filter { $0 }.count
    }

    // MARK: - Breathing Controls

    func startOrResumeBreathing() {
        guard !isBreathingRunning else { return }
        // Prevent conflicting concurrent sessions.
        if isMindfulRunning {
            pauseMindfulTimer()
        }
        if didCompleteBreathing || breathingRemaining <= 0 {
            breathingRemaining = selectedBreathDuration
            breathingPhase = .inhale
            phaseSecondsRemaining = BreathingPhase.inhale.durationSeconds
            didCompleteBreathing = false
        }

        isBreathingRunning = true
        breathingTask?.cancel()
        breathingTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.isBreathingRunning {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, self.isBreathingRunning else { break }
                self.tickBreathing()
            }
        }
    }

    func pauseBreathing() {
        isBreathingRunning = false
        breathingTask?.cancel()
        breathingTask = nil
    }

    func resetBreathing() {
        pauseBreathing()
        breathingRemaining = selectedBreathDuration
        breathingPhase = .inhale
        phaseSecondsRemaining = BreathingPhase.inhale.durationSeconds
        didCompleteBreathing = false
    }

    private func tickBreathing() {
        guard breathingRemaining > 0 else {
            finishBreathing()
            return
        }
        breathingRemaining -= 1
        phaseSecondsRemaining -= 1

        if breathingRemaining <= 0 {
            finishBreathing()
        } else if phaseSecondsRemaining <= 0 {
            breathingPhase = breathingPhase.next
            phaseSecondsRemaining = breathingPhase.durationSeconds
        }
    }

    private func finishBreathing() {
        pauseBreathing()
        breathingRemaining = 0
        didCompleteBreathing = true
    }

    // MARK: - Grounding Controls

    func toggleGroundingStep(at index: Int) {
        guard groundingCompleted.indices.contains(index) else { return }
        groundingCompleted[index].toggle()
    }

    func resetGrounding() {
        groundingCompleted = Array(repeating: false, count: groundingPrompts.count)
    }

    // MARK: - Gratitude Pause

    func completeGratitudePause() {
        let trimmed = gratitudeNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            gratitudeSavedMessage = "Write one brief sentence to pause on."
            return
        }
        gratitudeNote = ""
        gratitudeSavedMessage = "Gratitude pause completed. Take one slow breath."
    }

    // MARK: - Mindfulness Timer Controls

    func startOrResumeMindfulTimer() {
        guard !isMindfulRunning else { return }
        if isBreathingRunning {
            pauseBreathing()
        }
        if didCompleteMindful || mindfulRemaining <= 0 {
            mindfulRemaining = selectedMindfulDuration
            didCompleteMindful = false
        }

        isMindfulRunning = true
        mindfulTask?.cancel()
        mindfulTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.isMindfulRunning {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, self.isMindfulRunning else { break }
                self.tickMindful()
            }
        }
    }

    func pauseMindfulTimer() {
        isMindfulRunning = false
        mindfulTask?.cancel()
        mindfulTask = nil
    }

    func resetMindfulTimer() {
        pauseMindfulTimer()
        mindfulRemaining = selectedMindfulDuration
        didCompleteMindful = false
    }

    private func tickMindful() {
        guard mindfulRemaining > 0 else {
            finishMindful()
            return
        }
        mindfulRemaining -= 1
        if mindfulRemaining <= 0 {
            finishMindful()
        }
    }

    private func finishMindful() {
        pauseMindfulTimer()
        mindfulRemaining = 0
        didCompleteMindful = true
    }

    // MARK: - Lifecycle Safety

    func pauseAllSessionsForBackground() {
        pauseBreathing()
        pauseMindfulTimer()
    }

    static func formatCountdown(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        return String(format: "%d:%02d", clamped / 60, clamped % 60)
    }
}
