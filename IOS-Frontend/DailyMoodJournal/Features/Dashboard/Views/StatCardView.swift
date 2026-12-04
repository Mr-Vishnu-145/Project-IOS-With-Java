import SwiftUI

/// Compact metric card used on the Dashboard.
struct StatCardView: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                    .padding(8)
                    .background(tint.opacity(0.14))
                    .clipShape(Circle())
                    .accessibilityHidden(true)
                Spacer()
            }

            Text(value)
                .font(.title.bold().monospacedDigit())
                .foregroundStyle(.primary)

            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .journalCardStyle()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)")
    }
}
