import Foundation
import SwiftUI

/// Publication state of a local journal entry.
///
/// Note: Both `Draft` and `Published` entries remain completely private
/// on the user's device. `Published` simply indicates a completed reflection.
enum EntryStatus: String, CaseIterable, Codable, Identifiable, Sendable {
    case draft = "Draft"
    case published = "Published"

    var id: String { rawValue }

    var displayName: String { rawValue }

    var systemImageName: String {
        switch self {
        case .draft: return "doc.text"
        case .published: return "checkmark.seal"
        }
    }

    var badgeColor: Color {
        switch self {
        case .draft: return Color(red: 0.78, green: 0.52, blue: 0.16)
        case .published: return Color(red: 0.24, green: 0.58, blue: 0.43)
        }
    }
}
