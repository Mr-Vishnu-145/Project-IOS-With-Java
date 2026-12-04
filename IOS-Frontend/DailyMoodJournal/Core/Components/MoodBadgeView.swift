import SwiftUI

/// Compact pill displaying a mood emoji and optional text label with accessible contrast.
struct MoodBadgeView: View {
    let mood: Mood
    var showLabel: Bool = true

    var body: some View {
        HStack(spacing: 5) {
            Text(mood.emoji)
                .font(.subheadline)
                .accessibilityHidden(true)
            if showLabel {
                Text(mood.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(mood.tintColor)
            }
        }
        .padding(.horizontal, showLabel ? 10 : 8)
        .padding(.vertical, 5)
        .background(mood.tintColor.opacity(0.14))
        .clipShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mood.accessibilityLabel)
    }
}
