import SwiftUI

struct AIMemoryView: View {
    @Environment(ThemeManager.self) private var themeManager

    @State private var viewModel: AIMemoryViewModel
    @State private var showingAddSheet = false
    @State private var editingMemory: AIMemory?
    @State private var deletingMemory: AIMemory?

    @State private var draftType: AIMemoryType = .goal
    @State private var draftContent: String = ""

    init(service: any AIMemoryServicing) {
        _viewModel = State(initialValue: AIMemoryViewModel(service: service))
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label("You are in control", systemImage: "lock.shield.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(themeManager.currentTheme.accent)
                    Text("IOS AI only uses memories that you explicitly approve and keep active. This is separate from your Journal Memory Timeline.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
            }

            Section("Filter") {
                Picker("Approval Status", selection: $viewModel.selectedApprovalFilter) {
                    Text("All").tag(Optional<AIMemoryApprovalStatus>.none)
                    Text("Pending").tag(Optional(AIMemoryApprovalStatus.pending))
                    Text("Approved").tag(Optional(AIMemoryApprovalStatus.approved))
                    Text("Rejected").tag(Optional(AIMemoryApprovalStatus.rejected))
                }
                .pickerStyle(.segmented)
                .onChange(of: viewModel.selectedApprovalFilter) { _, _ in
                    Task {
                        await viewModel.loadMemories()
                    }
                }

                Toggle("Active memories only", isOn: $viewModel.showActiveOnly)
                    .onChange(of: viewModel.showActiveOnly) { _, _ in
                        Task {
                            await viewModel.loadMemories()
                        }
                    }
            }

            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if viewModel.isLoading && viewModel.memories.isEmpty {
                Section {
                    HStack {
                        Spacer()
                        ProgressView("Loading AI memories...")
                        Spacer()
                    }
                    .padding(.vertical, 16)
                }
            } else if viewModel.memories.isEmpty {
                Section {
                    EmptyStateView(
                        systemImage: "brain.head.profile",
                        title: "No AI Memories",
                        message: "Add a personal goal, habit, or preference, or approve suggestions surfaced during your conversations.",
                        actionTitle: "Add Memory"
                    ) {
                        draftType = .goal
                        draftContent = ""
                        showingAddSheet = true
                    }
                }
            } else {
                Section("Personal Context (\(viewModel.memories.count))") {
                    ForEach(viewModel.memories) { memory in
                        memoryRow(memory)
                    }
                }
            }
        }
        .navigationTitle("AI Personal Memory")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    draftType = .goal
                    draftContent = ""
                    showingAddSheet = true
                } label: {
                    Label("Add Memory", systemImage: "plus")
                }
            }
        }
        .task {
            await viewModel.loadMemories()
        }
        .refreshable {
            await viewModel.loadMemories()
        }
        .sheet(isPresented: $showingAddSheet) {
            memoryEditorSheet(
                title: "New AI Memory",
                confirmTitle: "Save"
            ) {
                let success = await viewModel.createMemory(
                    memoryType: draftType,
                    content: draftContent,
                    approvedImmediately: true
                )
                if success {
                    showingAddSheet = false
                }
            } onCancel: {
                showingAddSheet = false
            }
        }
        .sheet(item: $editingMemory) { memory in
            memoryEditorSheet(
                title: "Edit AI Memory",
                confirmTitle: "Update"
            ) {
                let success = await viewModel.editMemory(
                    memory,
                    memoryType: draftType,
                    content: draftContent
                )
                if success {
                    editingMemory = nil
                }
            } onCancel: {
                editingMemory = nil
            }
        }
        .confirmationDialog(
            "Delete AI Memory?",
            isPresented: Binding(
                get: { deletingMemory != nil },
                set: { if !$0 { deletingMemory = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = deletingMemory {
                    Task {
                        await viewModel.deleteMemory(target)
                    }
                }
                deletingMemory = nil
            }
            Button("Cancel", role: .cancel) {
                deletingMemory = nil
            }
        } message: {
            Text("IOS AI will immediately stop using this personal memory in future conversations.")
        }
    }

    private func memoryRow(_ memory: AIMemory) -> some View {
        let isMutating = viewModel.mutatingIDs.contains(memory.id)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(memory.memoryType.displayName, systemImage: memory.memoryType.systemImageName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(themeManager.currentTheme.accent)

                Spacer()

                approvalBadge(for: memory.approvalStatus)
            }

            Text(memory.content)
                .font(.body)
                .foregroundStyle(memory.active ? .primary : .secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Text(memory.active ? "Active in AI context" : "Paused")
                    .font(.caption)
                    .foregroundStyle(memory.active ? .green : .secondary)

                Spacer()

                if isMutating {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    if memory.approvalStatus == .pending {
                        Button("Approve") {
                            Task {
                                await viewModel.approveMemory(memory)
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button("Reject", role: .destructive) {
                            Task {
                                await viewModel.rejectMemory(memory)
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else if memory.approvalStatus == .approved {
                        Button(memory.active ? "Deactivate" : "Activate") {
                            Task {
                                await viewModel.setActive(memory, isActive: !memory.active)
                            }
                        }
                        .font(.caption.weight(.medium))
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deletingMemory = memory
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                draftType = memory.memoryType
                draftContent = memory.content
                editingMemory = memory
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.blue)
        }
        .contextMenu {
            Button {
                draftType = memory.memoryType
                draftContent = memory.content
                editingMemory = memory
            } label: {
                Label("Edit", systemImage: "pencil")
            }

            if memory.approvalStatus == .approved {
                Button {
                    Task {
                        await viewModel.setActive(memory, isActive: !memory.active)
                    }
                } label: {
                    Label(memory.active ? "Deactivate" : "Activate", systemImage: memory.active ? "pause.circle" : "play.circle")
                }
            }

            Button(role: .destructive) {
                deletingMemory = memory
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func approvalBadge(for status: AIMemoryApprovalStatus) -> some View {
        let color: Color
        switch status {
        case .pending:
            color = .orange
        case .approved:
            color = .green
        case .rejected:
            color = .red
        }

        return Text(status.displayName)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.14))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private func memoryEditorSheet(
        title: String,
        confirmTitle: String,
        onSave: @escaping () async -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        let canSave = !draftContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.isSaving

        return NavigationStack {
            Form {
                Section("Category") {
                    Picker("Memory Type", selection: $draftType) {
                        ForEach(AIMemoryType.allCases) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                }

                Section("Details") {
                    TextField("e.g., I want to write for 15 minutes every morning", text: $draftContent, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle) {
                        Task {
                            await onSave()
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}
