import SwiftUI

struct CalmCornerView: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ThemeManager.self) private var themeManager
    @State var viewModel: CalmCornerViewModel

    private var reduceMotion: Bool {
        systemReduceMotion || themeManager.reduceMotionOverride
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                    wellnessDisclaimer
                    breathingCard
                    groundingCard
                    gratitudePauseCard
                    mindfulnessTimerCard
                }
                .padding()
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .navigationTitle("Calm Corner")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase != .active {
                    viewModel.pauseAllSessionsForBackground()
                }
            }
            .onDisappear {
                viewModel.pauseAllSessionsForBackground()
            }
        }
    }

    private var wellnessDisclaimer: some View {
        Label("General relaxation & grounding exercises — not medical treatment.", systemImage: "leaf.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(themeManager.accentColor)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(themeManager.accentColor.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var breathingCard: some View {
        let circleScale: CGFloat = reduceMotion
            ? 1.0
            : (viewModel.isBreathingRunning ? viewModel.breathingPhase.targetScale : 0.85)

        return VStack(spacing: 16) {
            HStack {
                Text("Guided Breathing").font(.headline)
                Spacer()
                Picker("Duration", selection: $viewModel.selectedBreathDuration) {
                    Text("1 Min").tag(60)
                    Text("3 Min").tag(180)
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
                .disabled(viewModel.isBreathingRunning)
            }

            ZStack {
                Circle()
                    .fill(themeManager.accentColor.opacity(0.14))
                    .frame(width: 186, height: 186)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [themeManager.secondaryAccentColor, themeManager.accentColor],
                            center: .topLeading,
                            startRadius: 10,
                            endRadius: 120
                        )
                    )
                    .frame(width: 132, height: 132)
                    .scaleEffect(circleScale)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: Double(viewModel.breathingPhase.durationSeconds)),
                        value: viewModel.breathingPhase
                    )
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: viewModel.isBreathingRunning)

                VStack(spacing: 4) {
                    Text(
                        viewModel.didCompleteBreathing
                            ? "Complete"
                            : (viewModel.isBreathingRunning ? viewModel.breathingPhase.rawValue : "Ready")
                    )
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                    Text(
                        viewModel.isBreathingRunning
                            ? "\(viewModel.phaseSecondsRemaining)s"
                            : CalmCornerViewModel.formatCountdown(viewModel.breathingRemaining)
                    )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.9))
                }
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Guided breathing: \(viewModel.breathingPhase.rawValue), \(CalmCornerViewModel.formatCountdown(viewModel.breathingRemaining)) remaining")

            if viewModel.didCompleteBreathing {
                Text("Breathing session complete. Notice how your shoulders and breath feel.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(themeManager.accentColor)
                    .multilineTextAlignment(.center)
            } else {
                Text("Time remaining: \(CalmCornerViewModel.formatCountdown(viewModel.breathingRemaining)) • 4-4-4-2 cadence")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                if viewModel.isBreathingRunning {
                    Button {
                        viewModel.pauseBreathing()
                    } label: {
                        Label("Pause", systemImage: "pause.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(AppTheme.warmAmber)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                } else {
                    Button {
                        viewModel.startOrResumeBreathing()
                    } label: {
                        Label(
                            viewModel.breathingRemaining < viewModel.selectedBreathDuration && !viewModel.didCompleteBreathing ? "Resume" : "Start",
                            systemImage: "play.fill"
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(themeManager.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }

                Button("Reset") {
                    viewModel.resetBreathing()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(AppTheme.screenBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .font(.subheadline.weight(.semibold))
        }
        .journalCardStyle()
    }

    private var groundingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("5-4-3-2-1 Senses Grounding").font(.headline)
                Spacer()
                Text("\(viewModel.groundingCompletedCount) / 5")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(themeManager.accentColor)
            }

            ForEach(Array(viewModel.groundingPrompts.enumerated()), id: \.offset) { index, prompt in
                let isDone = viewModel.groundingCompleted[index]
                Button {
                    viewModel.toggleGroundingStep(at: index)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isDone ? themeManager.accentColor : .secondary)
                        Text(prompt)
                            .font(.subheadline)
                            .foregroundStyle(isDone ? .secondary : .primary)
                            .strikethrough(isDone)
                        Spacer()
                    }
                    .padding(10)
                    .background(isDone ? themeManager.accentColor.opacity(0.10) : AppTheme.screenBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if viewModel.groundingCompletedCount == 5 {
                Text("Grounding complete. Take one calm breath before returning.")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(themeManager.accentColor)
            }

            if viewModel.groundingCompletedCount > 0 {
                Button("Reset Checklist") {
                    viewModel.resetGrounding()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            }
        }
        .journalCardStyle()
    }

    private var gratitudePauseCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Gratitude Pause").font(.headline)
            Text("Name one quiet thing in this moment you feel thankful for.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            TextField("e.g., Warm sunlight or a kind conversation...", text: $viewModel.gratitudeNote)
                .padding(12)
                .background(AppTheme.screenBackground)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            if let message = viewModel.gratitudeSavedMessage {
                Text(message)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(themeManager.accentColor)
            }

            Button {
                viewModel.completeGratitudePause()
            } label: {
                Text("Complete Gratitude Pause")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(themeManager.accentColor.opacity(0.14))
                    .foregroundStyle(themeManager.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .journalCardStyle()
    }

    private var mindfulnessTimerCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Mindfulness Timer").font(.headline)
                Spacer()
                Picker("Mindfulness Duration", selection: $viewModel.selectedMindfulDuration) {
                    Text("1m").tag(60)
                    Text("3m").tag(180)
                    Text("5m").tag(300)
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
                .disabled(viewModel.isMindfulRunning)
            }

            Text(CalmCornerViewModel.formatCountdown(viewModel.mindfulRemaining))
                .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(themeManager.accentColor)

            Text(
                viewModel.didCompleteMindful
                    ? "Mindful moment complete."
                    : "Rest your attention gently on your breath."
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                if viewModel.isMindfulRunning {
                    Button("Pause") { viewModel.pauseMindfulTimer() }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(AppTheme.warmAmber)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Button(viewModel.mindfulRemaining < viewModel.selectedMindfulDuration && !viewModel.didCompleteMindful ? "Resume" : "Start") {
                        viewModel.startOrResumeMindfulTimer()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(themeManager.accentColor)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button("Reset") { viewModel.resetMindfulTimer() }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(AppTheme.screenBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .font(.subheadline.weight(.semibold))
        }
        .journalCardStyle()
    }
}
