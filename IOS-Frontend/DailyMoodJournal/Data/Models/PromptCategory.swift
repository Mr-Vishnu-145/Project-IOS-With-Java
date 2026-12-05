import Foundation
import SwiftUI

/// Reflection prompt categories matching backend `PromptCategory`.
enum PromptCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case gratitude = "Gratitude"
    case selfGrowth = "Self-Growth"
    case relationships = "Relationships"
    case dailyWins = "Daily Wins"
    case emotionalAwareness = "Emotional Awareness"
    case personalReflection = "Personal Reflection"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var systemImageName: String {
        switch self {
        case .gratitude: return "heart.circle"
        case .selfGrowth: return "leaf.circle"
        case .relationships: return "person.2.circle"
        case .dailyWins: return "star.circle"
        case .emotionalAwareness: return "waveform.path.ecg"
        case .personalReflection: return "sparkles"
        }
    }

    var tintColor: Color {
        switch self {
        case .gratitude: return Color(red: 0.83, green: 0.44, blue: 0.53)
        case .selfGrowth: return Color(red: 0.24, green: 0.58, blue: 0.43)
        case .relationships: return Color(red: 0.28, green: 0.52, blue: 0.78)
        case .dailyWins: return Color(red: 0.84, green: 0.55, blue: 0.20)
        case .emotionalAwareness: return Color(red: 0.55, green: 0.40, blue: 0.80)
        case .personalReflection: return Color(red: 0.30, green: 0.58, blue: 0.65)
        }
    }
}
