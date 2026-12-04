import SwiftUI

/// Reusable card row presenting a summary of a single `JournalEntry`.
struct JournalRowView: View {
    let entry: JournalEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Text(entry.mood.emoji)
                    .font(.title2)
                    .frame(width: 40, height: 40)
                    .background(entry.mood.tintColor.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(entry.title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if entry.isPinned {
                            PinnedBadgeView(compact: true)
                        }
                    }

                    HStack(spacing: 8) {
                        Label(entry.category.displayName, systemImage: entry.category.systemImageName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        Text("•")
                            .font(.caption)
                            .foregroundStyle(.tertiary)

                        Text(entry.journalDate.formattedMediumDate)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 0)
            }

            Text(entry.notesPreview)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack(spacing: 8) {
                MoodBadgeView(mood: entry.mood)
                StatusBadgeView(status: entry.status)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .journalCardStyle(highlighted: entry.isPinned)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        var parts = [
            entry.title,
            entry.mood.accessibilityLabel,
            entry.category.displayName,
            entry.journalDate.formattedMediumDate,
            entry.status.displayName
        ]
        if entry.isPinned {
            parts.append("Pinned")
        }
        return parts.joined(separator: ", ")
    }
}
