import SwiftUI

struct ReflectionPromptsView: View {
    @State var viewModel: ReflectionPromptsViewModel
    let repository: any JournalRepository

    @State private var showingNewEntrySheet = false
    @State private var reflectionToAttach: ReflectionResponse?
    @FocusState private var isEditorFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                categoryFilterStrip
                promptCard
                editorCard

                if let status = viewModel.statusMessage {
                    statusBanner(text: status, systemImage: "checkmark.circle.fill", tint: AppTheme.accent)
                }
                if let error = viewModel.errorMessage {
                    statusBanner(text: error, systemImage: "exclamationmark.triangle.fill", tint: AppTheme.terracotta)
                }

                savedReflectionsSection
            }
            .padding()
        }
        .background(AppTheme.screenBackground.ignoresSafeArea())
        .navigationTitle("Reflection Prompts")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await viewModel.loadData()
        }
        .refreshable {
            await viewModel.loadData()
        }
        .onChange(of: viewModel.selectedCategory) { _, _ in
            Task { await viewModel.loadData() }
        }
        .sheet(isPresented: $showingNewEntrySheet) {
            JournalEditorView(
                viewModel: JournalEditorViewModel(
                    mode: .create,
                    repository: repository,
                    initialPromptCategory: viewModel.currentPrompt.category,
                    initialPromptQuestion: viewModel.currentPrompt.question,
                    initialNotes: viewModel.responseText
                )
            )
        }
        .sheet(item: $reflectionToAttach) { reflection in
            attachEntrySheet(for: reflection)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isEditorFocused = false }
            }
        }
    }

    private var categoryFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(title: "All", isSelected: viewModel.selectedCategory == nil) {
                    viewModel.selectedCategory = nil
                }
                ForEach(PromptCategory.allCases) { category in
                    categoryChip(title: category.displayName, isSelected: viewModel.selectedCategory == category) {
                        viewModel.selectedCategory = category
                    }
                }
            }
        }
    }

    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? AppTheme.accent : AppTheme.cardBackground)
                .foregroundStyle(isSelected ? .white : .primary)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(AppTheme.cardBorder, lineWidth: isSelected ? 0 : 1))
        }
        .buttonStyle(.plain)
    }

    private var promptCard: some View {
        let prompt = viewModel.currentPrompt
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    viewModel.editingReflection?.promptCategory.displayName ?? prompt.category.displayName,
                    systemImage: prompt.category.systemImageName
                )
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.22))
                .clipShape(Capsule())

                Spacer()

                Button {
                    viewModel.showNextPrompt()
                } label: {
                    Label("Another Prompt", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.22))
                        .clipShape(Capsule())
                }
                .accessibilityLabel("Show another reflection prompt")
            }

            Text(viewModel.editingReflection?.promptQuestion ?? prompt.question)
                .font(.title3.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [AppTheme.accent, AppTheme.accentSecondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(viewModel.editingReflection == nil ? "Your Reflection" : "Editing Saved Reflection")
                    .font(.headline)
                Spacer()
                Text("\(viewModel.wordCount) \(viewModel.wordCount == 1 ? "word" : "words")")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            TextEditor(text: $viewModel.responseText)
                .font(.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 130)
                .padding(8)
                .focused($isEditorFocused)
                .background(AppTheme.screenBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                Text("Mood").font(.subheadline.weight(.medium))
                Spacer()
                Picker("Mood", selection: $viewModel.selectedMood) {
                    Text("None").tag(Mood?.none)
                    ForEach(Mood.allCases) { mood in
                        Text("\(mood.emoji) \(mood.displayName)").tag(Mood?.some(mood))
                    }
                }
                .pickerStyle(.menu)
                .tint(AppTheme.accent)
            }

            HStack(spacing: 10) {
                Button {
                    isEditorFocused = false
                    Task { await viewModel.saveReflection() }
                } label: {
                    if viewModel.isSaving {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text(viewModel.editingReflection == nil ? "Save Reflection" : "Update Reflection")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 12)
                .background(viewModel.canSave ? AppTheme.accent : AppTheme.accent.opacity(0.4))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .disabled(!viewModel.canSave)

                if viewModel.editingReflection != nil {
                    Button("Cancel") {
                        viewModel.cancelEditing()
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(AppTheme.screenBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }

            Button {
                showingNewEntrySheet = true
            } label: {
                Label("Open in New Journal Entry", systemImage: "square.and.pencil")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(AppTheme.accent.opacity(0.14))
                    .foregroundStyle(AppTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .journalCardStyle()
    }

    private var savedReflectionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Reflection History").font(.headline)
                Spacer()
                if viewModel.isLoading {
                    ProgressView()
                } else {
                    Text("\(viewModel.savedReflections.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if viewModel.savedReflections.isEmpty && !viewModel.isLoading {
                EmptyStateView(
                    systemImage: "sparkles",
                    title: "No Saved Reflections Yet",
                    message: "Answer a prompt above to build your personal reflection history."
                )
            } else {
                ForEach(viewModel.savedReflections) { reflection in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(reflection.promptCategory.displayName, systemImage: reflection.promptCategory.systemImageName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(reflection.promptCategory.tintColor)
                            Spacer()
                            Text(reflection.reflectionDate.formattedMediumDate)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Text(reflection.promptQuestion)
                            .font(.subheadline.weight(.semibold))

                        Text(reflection.responseText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            if let mood = reflection.mood {
                                MoodBadgeView(mood: mood)
                            }
                            Text("\(reflection.wordCount) words")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if reflection.linkedEntryId != nil {
                                Label("Linked", systemImage: "link")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(AppTheme.accent)
                            }
                            Spacer()
                        }

                        Divider()

                        HStack(spacing: 12) {
                            Button("Edit") {
                                viewModel.beginEditing(reflection)
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)

                            Button("Save as Entry") {
                                Task { await viewModel.promoteToJournalEntry(reflection) }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)

                            Button("Attach") {
                                reflectionToAttach = reflection
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.warmAmber)

                            Spacer()

                            Button("Delete", role: .destructive) {
                                Task { await viewModel.deleteReflection(reflection) }
                            }
                            .font(.caption.weight(.semibold))
                        }
                    }
                    .journalCardStyle()
                }
            }
        }
    }

    private func attachEntrySheet(for reflection: ReflectionResponse) -> some View {
        NavigationStack {
            List {
                if viewModel.availableEntries.isEmpty {
                    Text("No journal entries available yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.availableEntries) { entry in
                        Button {
                            reflectionToAttach = nil
                            Task { await viewModel.attachReflection(reflection, toEntry: entry) }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title).font(.headline).foregroundStyle(.primary)
                                Text("\(entry.mood.emoji) \(entry.mood.displayName) • \(entry.journalDate.formattedMediumDate)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Attach to Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { reflectionToAttach = nil }
                }
            }
        }
    }

    private func statusBanner(text: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(text).font(.footnote.weight(.medium))
            Spacer()
        }
        .padding(12)
        .background(tint.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
