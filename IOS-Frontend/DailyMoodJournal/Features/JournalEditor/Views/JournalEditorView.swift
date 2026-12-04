import SwiftUI

struct JournalEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State var viewModel: JournalEditorViewModel
    @FocusState private var focusedField: Field?
    @State private var dismissTask: Task<Void, Never>?

    private enum Field { case title, notes }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let successMessage = viewModel.successMessage {
                        bannerView(message: successMessage, systemImage: "checkmark.circle.fill", tint: AppTheme.accent)
                    }
                    if let validationError = viewModel.validationErrorMessage {
                        bannerView(message: validationError, systemImage: "exclamationmark.triangle.fill", tint: AppTheme.terracotta)
                    }
                    if let saveError = viewModel.saveErrorMessage {
                        bannerView(message: saveError, systemImage: "xmark.octagon.fill", tint: .red)
                    }

                    titleSection
                    moodSection
                    metadataSection
                    notesSection
                    statusAndPinSection
                }
                .padding()
            }
            .background(AppTheme.screenBackground.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .interactiveDismissDisabled(viewModel.isSaving || viewModel.didSaveSuccessfully)
            .navigationTitle(viewModel.mode.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: viewModel.title) { _, _ in viewModel.clearErrors() }
            .onChange(of: viewModel.notes) { _, _ in viewModel.clearErrors() }
            .onDisappear { dismissTask?.cancel() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(!viewModel.canSubmit)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { submit() } label: {
                        if viewModel.isSaving { ProgressView() }
                        else { Text(viewModel.mode.submitButtonTitle).fontWeight(.semibold) }
                    }
                    .disabled(!viewModel.canSubmit)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                }
            }
        }
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Title").font(.subheadline.weight(.semibold))
                Spacer()
                CharacterCounterView(currentCount: viewModel.titleCharacterCount, maxCount: AppConfiguration.maxTitleLength)
            }
            TextField("How would you title today's reflection?", text: $viewModel.title)
                .textInputAutocapitalization(.sentences)
                .focused($focusedField, equals: .title)
                .padding(12)
                .background(AppTheme.screenBackground)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .journalCardStyle()
    }

    private var moodSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How are you feeling?").font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 8)], spacing: 8) {
                ForEach(Mood.allCases) { mood in
                    let isSelected = viewModel.mood == mood
                    Button { viewModel.mood = mood } label: {
                        VStack(spacing: 4) {
                            Text(mood.emoji).font(.title2)
                            Text(mood.displayName).font(.caption.weight(isSelected ? .semibold : .regular)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(isSelected ? mood.tintColor.opacity(0.18) : AppTheme.screenBackground)
                        .foregroundStyle(isSelected ? mood.tintColor : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(isSelected ? mood.tintColor : AppTheme.cardBorder, lineWidth: isSelected ? 1.5 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .journalCardStyle()
    }

    private var metadataSection: some View {
        VStack(spacing: 14) {
            HStack {
                Label("Category", systemImage: "folder").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Category", selection: $viewModel.category) {
                    ForEach(JournalCategory.allCases) { category in
                        Label(category.displayName, systemImage: category.systemImageName).tag(category)
                    }
                }
                .pickerStyle(.menu)
                .tint(AppTheme.accent)
            }
            Divider()
            DatePicker(selection: $viewModel.journalDate, displayedComponents: [.date]) {
                Label("Journal Date", systemImage: "calendar").font(.subheadline.weight(.semibold))
            }
            .tint(AppTheme.accent)
        }
        .journalCardStyle()
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Reflection Notes").font(.subheadline.weight(.semibold))
                Spacer()
                CharacterCounterView(currentCount: viewModel.notesCharacterCount, maxCount: AppConfiguration.maxNotesLength)
            }
            TextEditor(text: $viewModel.notes)
                .font(.body)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 160)
                .padding(4)
                .focused($focusedField, equals: .notes)
                .background(AppTheme.screenBackground)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .journalCardStyle()
    }

    private var statusAndPinSection: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Entry Status").font(.subheadline.weight(.semibold))
                Picker("Entry Status", selection: $viewModel.status) {
                    ForEach(EntryStatus.allCases) { status in
                        Text(status.displayName).tag(status)
                    }
                }
                .pickerStyle(.segmented)
            }
            Divider()
            Toggle(isOn: $viewModel.isPinned) {
                Label("Pin this entry", systemImage: "pin.fill").font(.subheadline.weight(.semibold))
            }
            .tint(AppTheme.warmAmber)

            if viewModel.status == .published {
                Button { submit(overrideStatus: .draft) } label: {
                    Label("Save as Draft Instead", systemImage: "doc.text")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(AppTheme.screenBackground)
                        .foregroundStyle(AppTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .disabled(!viewModel.canSubmit)
            }
        }
        .journalCardStyle()
    }

    private func bannerView(message: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(message).font(.subheadline.weight(.medium))
            Spacer()
        }
        .padding(12)
        .background(tint.opacity(0.14))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func submit(overrideStatus: EntryStatus? = nil) {
        focusedField = nil
        dismissTask?.cancel()
        dismissTask = Task {
            let didSucceed = await viewModel.save(overrideStatus: overrideStatus)
            guard didSucceed else { return }
            try? await Task.sleep(for: .milliseconds(550))
            guard !Task.isCancelled else { return }
            dismiss()
        }
    }
}
