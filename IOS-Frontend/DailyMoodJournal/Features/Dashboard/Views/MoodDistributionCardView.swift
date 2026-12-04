import SwiftUI

/// Displays the persisted mood frequency distribution as calm, readable progress bars.
struct MoodDistributionCardView: View {
    let moodCounts: [MoodCount]
    let totalEntries: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Mood Summary")
                    .font(.headline)
                Spacer()
                Text("\(totalEntries) logged")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if moodCounts.isEmpty {
                Text("Your mood patterns will appear here once you add entries.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(moodCounts.prefix(5)) { item in
                        let fraction = totalEntries > 0 ? Double(item.count) / Double(totalEntries) : 0
                        HStack(spacing: 10) {
                            Text(item.mood.emoji)
                                .font(.body)
                                .accessibilityHidden(true)

                            Text(item.mood.displayName)
                                .font(.subheadline.weight(.medium))
                                .frame(width: 96, alignment: .leading)
                                .lineLimit(1)

                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(item.mood.tintColor.opacity(0.14))
                                    Capsule()
                                        .fill(item.mood.tintColor)
                                        .frame(width: max(8, proxy.size.width * fraction))
                                }
                            }
                            .frame(height: 8)

                            Text("\(item.count)")
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 24, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(item.mood.displayName): \(item.count) entries")
                    }
                }
            }
        }
        .journalCardStyle()
    }
}
