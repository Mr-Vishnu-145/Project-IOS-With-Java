import SwiftUI

/// Live character counter showing current usage against a maximum limit.
struct CharacterCounterView: View {
    let currentCount: Int
    let maxCount: Int

    private var isNearLimit: Bool {
        Double(currentCount) >= Double(maxCount) * 0.9
    }

    private var isOverLimit: Bool {
        currentCount > maxCount
    }

    var body: some View {
        Text("\(currentCount) / \(maxCount)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(
                isOverLimit ? Color.red : (isNearLimit ? AppTheme.warmAmber : Color.secondary)
            )
            .accessibilityLabel("\(currentCount) of \(maxCount) characters used")
    }
}
