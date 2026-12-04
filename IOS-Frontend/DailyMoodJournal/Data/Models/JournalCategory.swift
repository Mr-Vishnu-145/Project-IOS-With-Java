import Foundation

/// Life area or topic associated with a journal reflection.
enum JournalCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case personal = "Personal"
    case family = "Family"
    case friends = "Friends"
    case studies = "Studies"
    case work = "Work"
    case healthAndWellness = "Health and Wellness"
    case achievements = "Achievements"
    case other = "Other"

    var id: String { rawValue }

    var displayName: String { rawValue }

    /// SF Symbol name representing the category cleanly without external assets.
    var systemImageName: String {
        switch self {
        case .personal: return "person.crop.circle"
        case .family: return "house.and.flag"
        case .friends: return "person.2"
        case .studies: return "book.closed"
        case .work: return "briefcase"
        case .healthAndWellness: return "heart.text.square"
        case .achievements: return "star.circle"
        case .other: return "square.grid.2x2"
        }
    }
}
