import SwiftUI

/// Displays whether a local journal entry is a `Draft` or `Published` reflection.
struct StatusBadgeView: View {
    let status: EntryStatus

    var body: some View {
        Label(status.displayName, systemImage: status.systemImageName)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(status.badgeColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(status.badgeColor.opacity(0.14))
            .clipShape(Capsule())
            .accessibilityLabel("Status: \(status.displayName)")
    }
}

/// Small amber badge indicating that a journal entry is pinned.
struct PinnedBadgeView: View {
    var compact: Bool = false

    var body: some View {
        Group {
            if compact {
                Image(systemName: "pin.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AppTheme.warmAmber)
                    .padding(6)
                    .background(AppTheme.warmAmber.opacity(0.15))
                    .clipShape(Circle())
            } else {
                Label("Pinned", systemImage: "pin.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(AppTheme.warmAmber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(AppTheme.warmAmber.opacity(0.15))
                    .clipShape(Capsule())
            }
        }
        .accessibilityLabel("Pinned entry")
    }
}
