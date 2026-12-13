import FocusCore
import SwiftUI

struct StudyItemEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable var viewModel: BoardDetailViewModel
    let initialColumnID: UUID?
    let editingItem: StudyItemDTO?

    @State private var title: String
    @State private var details: String
    @State private var selectedColumnID: UUID?
    @State private var selectedSubjectID: UUID?
    @State private var kind: StudyItemKind
    @State private var priority: StudyPriority
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var plannedMinutesText: String
    @State private var tagsText: String
    @State private var subtasks: [StudyTaskDTO]
    @State private var draftSubtaskTitles: [String] = []
    @State private var newSubtaskTitle = ""
    @State private var isSaving = false

    init(
        viewModel: BoardDetailViewModel,
        initialColumnID: UUID? = nil,
        editingItem: StudyItemDTO? = nil
    ) {
        self.viewModel = viewModel
        self.initialColumnID = initialColumnID
        self.editingItem = editingItem

        _title = State(initialValue: editingItem?.title ?? "")
        _details = State(initialValue: editingItem?.details ?? "")
        _selectedColumnID = State(initialValue: editingItem?.columnID ?? initialColumnID ?? viewModel.columns.first?.id)
        _selectedSubjectID = State(initialValue: editingItem?.subjectID ?? viewModel.board.subjectID)
        _kind = State(initialValue: editingItem?.kind ?? .general)
        _priority = State(initialValue: editingItem?.priority ?? .none)
        _hasDueDate = State(initialValue: editingItem?.dueDate != nil)
        _dueDate = State(initialValue: editingItem?.dueDate ?? Date())
        _plannedMinutesText = State(
            initialValue: (editingItem?.plannedMinutes ?? 0) > 0 ? "\(editingItem?.plannedMinutes ?? 0)" : ""
        )
        _tagsText = State(initialValue: SortOrderCalculator.formatTags(editingItem?.tags ?? []))
        _subtasks = State(initialValue: editingItem?.subtasks ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Card") {
                    TextField("Title", text: $title)
                    TextField("Notes or details", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section("Classification") {
                    Picker("Column", selection: $selectedColumnID) {
                        Text("Unassigned").tag(UUID?.none)
                        ForEach(viewModel.columns) { column in
                            Text(column.title).tag(UUID?.some(column.id))
                        }
                    }

                    Picker("Subject", selection: $selectedSubjectID) {
                        Text("None").tag(UUID?.none)
                        ForEach(viewModel.subjects) { subject in
                            Text(subject.name).tag(UUID?.some(subject.id))
                        }
                    }

                    Picker("Type", selection: $kind) {
                        ForEach(StudyItemKind.allCases, id: \.self) { itemKind in
                            Text(itemKind.displayName).tag(itemKind)
                        }
                    }

                    Picker("Priority", selection: $priority) {
                        ForEach(StudyPriority.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                }

                Section("Schedule & Effort") {
                    Toggle("Due Date", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("Date", selection: $dueDate, displayedComponents: [.date])
                    }
                    TextField("Planned Minutes (optional)", text: $plannedMinutesText)
                        .keyboardType(.numberPad)
                    TextField("Tags (comma separated)", text: $tagsText)
                        .textInputAutocapitalization(.never)
                }

                subtasksSection

                if let editingItem {
                    Section {
                        Button("Delete Card", role: .destructive) {
                            Task {
                                await viewModel.deleteCard(itemID: editingItem.id, deleteUnderlyingTask: true)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .focusWarmListCanvas()
            .navigationTitle(editingItem == nil ? "New Card" : "Edit Card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
    }

    @ViewBuilder
    private var subtasksSection: some View {
        Section("Subtasks") {
            if let editingItem, editingItem.taskID != nil {
                ForEach(subtasks) { subtask in
                    HStack {
                        Button {
                            Task {
                                if let updated = await viewModel.toggleSubtask(subtask),
                                   let index = subtasks.firstIndex(where: { $0.id == updated.id }) {
                                    subtasks[index] = updated
                                }
                            }
                        } label: {
                            Image(systemName: subtask.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(subtask.isCompleted ? .green : .secondary)
                        }
                        .buttonStyle(.plain)

                        Text(subtask.title)
                            .strikethrough(subtask.isCompleted)
                            .foregroundStyle(subtask.isCompleted ? .secondary : .primary)

                        Spacer()

                        Button(role: .destructive) {
                            Task {
                                await viewModel.deleteSubtask(id: subtask.id)
                                subtasks.removeAll { $0.id == subtask.id }
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            } else {
                ForEach(Array(draftSubtaskTitles.enumerated()), id: \.offset) { index, draftTitle in
                    HStack {
                        Image(systemName: "circle")
                            .foregroundStyle(.secondary)
                        Text(draftTitle)
                        Spacer()
                        Button(role: .destructive) {
                            draftSubtaskTitles.remove(at: index)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            HStack {
                TextField("Add subtask", text: $newSubtaskTitle)
                Button("Add") {
                    Task { await addSubtask() }
                }
                .disabled(newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func addSubtask() async {
        let trimmed = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let parentTaskID = editingItem?.taskID {
            if let created = await viewModel.addSubtask(parentTaskID: parentTaskID, title: trimmed) {
                subtasks.append(created)
                newSubtaskTitle = ""
            }
        } else {
            draftSubtaskTitles.append(trimmed)
            newSubtaskTitle = ""
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let plannedMinutes = max(0, Int(plannedMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0)
        let tags = SortOrderCalculator.parseTags(tagsText)
        let resolvedDueDate = hasDueDate ? dueDate : nil

        let succeeded: Bool
        if let editingItem {
            let input = UpdateCardInput(
                itemID: editingItem.id,
                title: title,
                details: details,
                subjectID: selectedSubjectID,
                columnID: selectedColumnID,
                kind: kind,
                priority: priority,
                dueDate: resolvedDueDate,
                plannedMinutes: plannedMinutes,
                tags: tags
            )
            succeeded = await viewModel.updateCard(input)
        } else {
            let input = CreateCardInput(
                boardID: viewModel.board.id,
                columnID: selectedColumnID,
                subjectID: selectedSubjectID,
                title: title,
                details: details,
                kind: kind,
                priority: priority,
                dueDate: resolvedDueDate,
                plannedMinutes: plannedMinutes,
                tags: tags
            )
            succeeded = await viewModel.createCard(input, initialSubtaskTitles: draftSubtaskTitles)
        }

        if succeeded {
            dismiss()
        }
    }
}
