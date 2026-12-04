import Foundation
import SwiftUI

/// Represents the emotional state captured in a journal entry.
///
/// Stored as its `rawValue` string inside SwiftData to ensure safe,
/// migration-friendly persistence across app updates.
enum Mood: String, CaseIterable, Codable, Identifiable, Sendable {
    case veryHappy = "Very Happy"
    case happy = "Happy"
    case neutral = "Neutral"
    case sad = "Sad"
    case verySad = "Very Sad"
    case anxious = "Anxious"
    case angry = "Angry"
    case calm = "Calm"
    case grateful = "Grateful"
    case tired = "Tired"

    var id: String { rawValue }

    /// User-facing label matching the mood name.
    var displayName: String { rawValue }

    /// Expressive emoji associated with the mood.
    var emoji: String {
        switch self {
        case .veryHappy: return "😄"
        case .happy: return "🙂"
        case .neutral: return "😐"
        case .sad: return "😔"
        case .verySad: return "😢"
        case .anxious: return "😰"
        case .angry: return "😠"
        case .calm: return "😌"
        case .grateful: return "🙏"
        case .tired: return "😴"
        }
    }

    /// Accessible description read by VoiceOver.
    var accessibilityLabel: String {
        "\(displayName) mood"
    }

    /// Gentle, warm semantic tint color for badges and summary charts.
    var tintColor: Color {
        switch self {
        case .veryHappy: return Color(red: 0.90, green: 0.58, blue: 0.16)
        case .happy: return Color(red: 0.27, green: 0.65, blue: 0.44)
        case .neutral: return Color(red: 0.48, green: 0.53, blue: 0.58)
        case .sad: return Color(red: 0.31, green: 0.52, blue: 0.78)
        case .verySad: return Color(red: 0.24, green: 0.36, blue: 0.65)
        case .anxious: return Color(red: 0.68, green: 0.45, blue: 0.78)
        case .angry: return Color(red: 0.80, green: 0.30, blue: 0.28)
        case .calm: return Color(red: 0.22, green: 0.63, blue: 0.66)
        case .grateful: return Color(red: 0.83, green: 0.44, blue: 0.53)
        case .tired: return Color(red: 0.55, green: 0.48, blue: 0.42)
        }
    }
}
