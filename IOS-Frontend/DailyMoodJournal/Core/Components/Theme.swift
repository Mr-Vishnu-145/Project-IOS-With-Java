import Foundation
import Observation
import SwiftUI
import UIKit

/// Supported accent palettes in Personalization Studio.
enum AppAccentTheme: String, CaseIterable, Identifiable, Codable, Sendable {
    case lavender, rose, sage, ocean, sunshine

    var id: String { rawValue }

    var displayName: String { rawValue.capitalized }

    var primaryColor: Color {
        switch self {
        case .lavender: return Color(red: 0.48, green: 0.35, blue: 0.97)
        case .rose: return Color(red: 0.78, green: 0.34, blue: 0.48)
        case .sage: return Color(red: 0.22, green: 0.50, blue: 0.45)
        case .ocean: return Color(red: 0.21, green: 0.45, blue: 0.71)
        case .sunshine: return Color(red: 0.78, green: 0.50, blue: 0.14)
        }
    }

    var secondaryGradientColor: Color {
        switch self {
        case .lavender: return Color(red: 0.85, green: 0.50, blue: 0.72)
        case .rose: return Color(red: 0.91, green: 0.61, blue: 0.49)
        case .sage: return Color(red: 0.43, green: 0.66, blue: 0.57)
        case .ocean: return Color(red: 0.41, green: 0.66, blue: 0.84)
        case .sunshine: return Color(red: 0.89, green: 0.66, blue: 0.42)
        }
    }
}

/// Supported Dynamic Type / preview scaling options.
enum AppTextSizePreference: String, CaseIterable, Identifiable, Sendable {
    case system, compact, comfortable, large

    var id: String { rawValue }

    var displayName: String { rawValue.capitalized }

    var dynamicTypeSize: DynamicTypeSize? {
        switch self {
        case .system: return nil
        case .compact: return .small
        case .comfortable: return .large
        case .large: return .xxLarge
        }
    }
}

/// Optional app-icon choice metadata (requires alternate icon assets in Xcode for runtime switching).
enum AppIconChoice: String, CaseIterable, Identifiable, Sendable {
    case primary = "Default"
    case lavender = "Lavender"
    case sage = "Sage"
    case rose = "Rose"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var alternateIconName: String? {
        switch self {
        case .primary: return nil
        case .lavender: return "AppIcon-Lavender"
        case .sage: return "AppIcon-Sage"
        case .rose: return "AppIcon-Rose"
        }
    }

    var previewColors: [Color] {
        switch self {
        case .primary: return [AppAccentTheme.sage.primaryColor, AppAccentTheme.sage.secondaryGradientColor]
        case .lavender: return [AppAccentTheme.lavender.primaryColor, AppAccentTheme.lavender.secondaryGradientColor]
        case .sage: return [AppAccentTheme.sage.primaryColor, Color(red: 0.35, green: 0.60, blue: 0.53)]
        case .rose: return [AppAccentTheme.rose.primaryColor, AppAccentTheme.rose.secondaryGradientColor]
        }
    }
}

/// Shared color palette, spacing tokens, and reusable card styling
/// tailored for a calm, accessible journaling experience in Light and Dark modes.
enum AppTheme {

    /// Active accent color backed by the user's persisted Personalization Studio selection.
    static var accent: Color {
        let raw = UserDefaults.standard.string(forKey: AppConfiguration.StorageKeys.accentTheme)
        return (raw.flatMap(AppAccentTheme.init(rawValue:)) ?? .sage).primaryColor
    }

    static var accentSecondary: Color {
        let raw = UserDefaults.standard.string(forKey: AppConfiguration.StorageKeys.accentTheme)
        return (raw.flatMap(AppAccentTheme.init(rawValue:)) ?? .sage).secondaryGradientColor
    }

    /// Warm amber highlight for pinned items and callouts.
    static let warmAmber = Color(red: 0.84, green: 0.55, blue: 0.20)

    /// Soft rose-terracotta accent for gratitude / destructive confirmations.
    static let terracotta = Color(red: 0.78, green: 0.36, blue: 0.30)

    /// Adaptive warm background for primary screens.
    static let screenBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.08, green: 0.08, blue: 0.11, alpha: 1.0)
            : UIColor(red: 0.98, green: 0.97, blue: 0.99, alpha: 1.0)
    })

    /// Adaptive elevated surface for journal cards and dashboard tiles.
    static let cardBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.13, green: 0.12, blue: 0.17, alpha: 1.0)
            : UIColor(red: 1.00, green: 0.99, blue: 1.00, alpha: 1.0)
    })

    /// Subtle tint for pinned entry cards.
    static let pinnedCardTint = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.20, green: 0.17, blue: 0.12, alpha: 1.0)
            : UIColor(red: 1.00, green: 0.97, blue: 0.91, alpha: 1.0)
    })

    /// Subtle hairline border around cards.
    static let cardBorder = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.08)
            : UIColor.black.withAlphaComponent(0.06)
    })

    // MARK: - Layout Tokens

    static let cornerRadius: CGFloat = 16
    static let smallCornerRadius: CGFloat = 10
    static let cardPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 20
}

/// Reactive personalization coordinator persisted via `UserDefaults`.
@MainActor
@Observable
final class ThemeManager {
    private let userDefaults: UserDefaults

    var accentTheme: AppAccentTheme {
        didSet {
            userDefaults.set(accentTheme.rawValue, forKey: AppConfiguration.StorageKeys.accentTheme)
        }
    }

    var appearancePreference: AppearancePreference {
        didSet {
            userDefaults.set(appearancePreference.rawValue, forKey: AppConfiguration.StorageKeys.appearancePreference)
        }
    }

    var textSizePreference: AppTextSizePreference {
        didSet {
            userDefaults.set(textSizePreference.rawValue, forKey: AppConfiguration.StorageKeys.textSizePreference)
        }
    }

    var reduceMotionOverride: Bool {
        didSet {
            userDefaults.set(reduceMotionOverride, forKey: AppConfiguration.StorageKeys.reduceMotionOverride)
        }
    }

    var selectedAppIcon: AppIconChoice {
        didSet {
            userDefaults.set(selectedAppIcon.rawValue, forKey: AppConfiguration.StorageKeys.selectedAppIcon)
        }
    }

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults

        if let rawAccent = userDefaults.string(forKey: AppConfiguration.StorageKeys.accentTheme),
           let parsedAccent = AppAccentTheme(rawValue: rawAccent) {
            self.accentTheme = parsedAccent
        } else {
            self.accentTheme = .sage
        }

        if let rawAppearance = userDefaults.string(forKey: AppConfiguration.StorageKeys.appearancePreference),
           let parsedAppearance = AppearancePreference(rawValue: rawAppearance) {
            self.appearancePreference = parsedAppearance
        } else {
            self.appearancePreference = .system
        }

        if let rawSize = userDefaults.string(forKey: AppConfiguration.StorageKeys.textSizePreference),
           let parsedSize = AppTextSizePreference(rawValue: rawSize) {
            self.textSizePreference = parsedSize
        } else {
            self.textSizePreference = .system
        }

        self.reduceMotionOverride = userDefaults.bool(forKey: AppConfiguration.StorageKeys.reduceMotionOverride)

        if let rawIcon = userDefaults.string(forKey: AppConfiguration.StorageKeys.selectedAppIcon),
           let parsedIcon = AppIconChoice(rawValue: rawIcon) {
            self.selectedAppIcon = parsedIcon
        } else {
            self.selectedAppIcon = .primary
        }
    }

    var accentColor: Color { accentTheme.primaryColor }
    var secondaryAccentColor: Color { accentTheme.secondaryGradientColor }

    func resetToDefaults() {
        accentTheme = .sage
        appearancePreference = .system
        textSizePreference = .system
        reduceMotionOverride = false
        selectedAppIcon = .primary
    }
}

/// Applies consistent rounded card elevation, padding, and subtle border.
struct JournalCardModifier: ViewModifier {
    var isHighlighted: Bool = false

    func body(content: Content) -> some View {
        content
            .padding(AppTheme.cardPadding)
            .background(isHighlighted ? AppTheme.pinnedCardTint : AppTheme.cardBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous)
                    .stroke(
                        isHighlighted ? AppTheme.warmAmber.opacity(0.45) : AppTheme.cardBorder,
                        lineWidth: isHighlighted ? 1.2 : 1
                    )
            )
            .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 2)
    }
}

extension View {
    /// Wraps a view in the standard rounded journal card appearance.
    func journalCardStyle(highlighted: Bool = false) -> some View {
        modifier(JournalCardModifier(isHighlighted: highlighted))
    }
}
