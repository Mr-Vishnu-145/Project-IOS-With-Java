import SwiftUI

struct AIChatBubbleView: View {
    @Environment(ThemeManager.self) private var themeManager

    let message: AIMessage
    let submittedFeedback: AIFeedbackRating?
    let isSubmittingFeedback: Bool
    let onFeedback: (AIFeedbackRating, String?) -> Void

    @State private var showingCommentSheet = false
    @State private var pendingRating: AIFeedbackRating = .notHelpful
    @State private var feedbackComment: String = ""

    private var isUser: Bool {
        message.role == .user
    }

    var body: some View {
        HStack {
            if isUser {
                Spacer(minLength: 48)
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
                if !isUser {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(themeManager.currentTheme.accent)
                        Text("IOS AI")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                Text(message.content)
                    .font(.body)
                    .foregroundStyle(isUser ? Color.white : Color.primary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(bubbleBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(bubbleBorder, lineWidth: isUser ? 0 : 1)
                    )

                if message.status == .failed {
                    Label("Response could not be completed", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.orange)
                }

                HStack(spacing: 10) {
                    Text(message.createdAt, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    if !isUser && message.status == .success {
                        feedbackControls
                    }
                }
            }

            if !isUser {
                Spacer(minLength: 36)
            }
        }
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $showingCommentSheet) {
            feedbackCommentSheet
        }
    }

    @ViewBuilder
    private var bubbleBackground: some View {
        if isUser {
            themeManager.currentTheme.accent
        } else {
            themeManager.currentTheme.cardBackground
        }
    }

    private var bubbleBorder: Color {
        themeManager.currentTheme.cardBorder
    }

    @ViewBuilder
    private var feedbackControls: some View {
        if let submittedFeedback {
            Label(
                submittedFeedback == .helpful ? "Helpful" : "Not helpful",
                systemImage: submittedFeedback == .helpful ? "hand.thumbsup.fill" : "hand.thumbsdown.fill"
            )
            .font(.caption2.weight(.medium))
            .foregroundStyle(submittedFeedback == .helpful ? themeManager.currentTheme.accent : .secondary)
        } else if isSubmittingFeedback {
            ProgressView()
                .controlSize(.mini)
        } else {
            HStack(spacing: 6) {
                Button {
                    onFeedback(.helpful, nil)
                } label: {
                    Image(systemName: "hand.thumbsup")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mark helpful")

                Button {
                    pendingRating = .notHelpful
                    feedbackComment = ""
                    showingCommentSheet = true
                } label: {
                    Image(systemName: "hand.thumbsdown")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mark not helpful")
            }
        }
    }

    private var feedbackCommentSheet: some View {
        NavigationStack {
            Form {
                Section("Tell us what could be better (optional)") {
                    TextField("Optional feedback comment", text: $feedbackComment, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle("Feedback")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showingCommentSheet = false
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Submit") {
                        let trimmed = feedbackComment.trimmingCharacters(in: .whitespacesAndNewlines)
                        onFeedback(pendingRating, trimmed.isEmpty ? nil : trimmed)
                        showingCommentSheet = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
