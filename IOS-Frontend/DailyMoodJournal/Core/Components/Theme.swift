import SwiftUI
import UIKit

/// Shared color palette, spacing tokens, and reusable card styling
/// tailored for a calm, accessible journaling experience in Light and Dark modes.
enum AppTheme {

    // MARK: - Colors

    /// Warm sage-teal primary brand accent.
    static let accent = Color(red: 0.22, green: 0.50, blue: 0.45)

    /// Warm amber highlight for pinned items and callouts.
    static let warmAmber = Color(red: 0.84, green: 0.55, blue: 0.20)

    /// Soft rose-terracotta accent for gratitude / destructive confirmations.
    static let terracotta = Color(red: 0.78, green: 0.36, blue: 0.30)

    /// Adaptive warm background for primary screens.
    static let screenBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.09, green: 0.10, blue: 0.10, alpha: 1.0)
            : UIColor(red: 0.97, green: 0.96, blue: 0.94, alpha: 1.0)
    })

    /// Adaptive elevated surface for journal cards and dashboard tiles.
    static let cardBackground = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.14, green: 0.15, blue: 0.15, alpha: 1.0)
            : UIColor(red: 1.00, green: 0.99, blue: 0.98, alpha: 1.0)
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
