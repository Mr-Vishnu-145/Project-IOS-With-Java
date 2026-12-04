import SwiftUI

/// Clean, calming launch screen displayed briefly on startup before entering
/// the main app or presenting the local App Lock overlay.
struct LaunchSplashView: View {
    var body: some View {
        ZStack {
            AppTheme.screenBackground
                .ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(AppTheme.accent.opacity(0.15))
                        .frame(width: 96, height: 96)

                    Image(systemName: "book.pages.fill")
                        .font(.system(size: 44, weight: .medium))
                        .foregroundStyle(AppTheme.accent)
                }
                .accessibilityHidden(true)

                VStack(spacing: 6) {
                    Text("Daily Mood Journal")
                        .font(.title2.weight(.bold))

                    Text("A quiet space for daily reflection")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Launching Daily Mood Journal")
    }
}
