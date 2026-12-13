import FocusCore
import SwiftUI

struct MacSubjectsView: View {
    @Bindable var viewModel: SubjectsViewModel
    let onOpenSubjectBoards: (UUID) -> Void
    let onDidMutate: @MainActor () async -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var isCreatingSubject = false
    @State private var editingSubject: SubjectDTO?

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        subjectHeaderText
                        Spacer()
                        subjectHeaderActions
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        subjectHeaderText
                        subjectHeaderActions
                    }
                }

                if viewModel.summaries.isEmpty && !viewModel.isLoading {
                    Text("No subjects yet. Add one manually or pick CS presets below.")
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 16)], spacing: 16) {
                        ForEach(viewModel.summaries) { summary in
                            subjectCard(summary)
                        }
                    }
                }

                if !viewModel.availablePresets.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Quick Add CS Subjects")
                            .font(.headline.weight(.bold))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(viewModel.availablePresets, id: \.name) { preset in
                                Button {
                                    Task {
                                        await viewModel.createPresetSubject(
                                            name: preset.name,
                                            symbolName: preset.symbol,
                                            colorToken: preset.color
                                        )
                                        await onDidMutate()
                                    }
                                } label: {
                                    Label(preset.name, systemImage: preset.symbol)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .focusWarmCard(palette: palette, cornerRadius: 16, padding: 16)
                }
            }
            .padding(24)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $isCreatingSubject) {
            MacSubjectEditorSheet(existing: nil) { name, details, color, symbol, priority, hours in
                let ok = await viewModel.createSubject(
                    CreateSubjectInput(
                        name: name,
                        details: details,
                        colorToken: color,
                        symbolName: symbol,
                        priority: priority,
                        targetStudyHours: hours
                    )
                )
                if ok { await onDidMutate() }
                return ok
            }
        }
        .sheet(item: $editingSubject) { subject in
            MacSubjectEditorSheet(existing: subject) { name, details, color, symbol, priority, hours in
                var updated = subject
                updated.name = name
                updated.details = details
                updated.colorToken = color
                updated.symbolName = symbol
                updated.priority = priority
                updated.targetStudyHours = hours
                let ok = await viewModel.updateSubject(updated)
                if ok { await onDidMutate() }
                return ok
            }
        }
    }

    private var subjectHeaderText: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Subjects")
                .font(.title2.weight(.bold))
                .foregroundStyle(palette.primaryInk)
            Text("Track CS courses, study targets, and linked boards.")
                .font(.subheadline)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    private var subjectHeaderActions: some View {
        HStack(spacing: 12) {
            Toggle("Show Archived", isOn: Binding(
                get: { viewModel.showArchived },
                set: { value in Task { await viewModel.setShowArchived(value) } }
            ))
            .toggleStyle(.checkbox)

            Button {
                isCreatingSubject = true
            } label: {
                Label("New Subject", systemImage: "plus")
            }
            .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
        }
    }

    private func subjectCard(_ summary: SubjectSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: summary.subject.symbolName)
                    .font(.title3)
                    .foregroundStyle(palette.dialAccent)
                Text(summary.subject.name)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
                Spacer()
                FocusStatusPill(
                    text: summary.subject.priority.displayName,
                    systemImage: "flag",
                    foreground: palette.secondaryInk,
                    background: palette.elevatedSurface
                )
            }

            if !summary.subject.details.isEmpty {
                Text(summary.subject.details)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(2)
            }

            ProgressView(value: summary.completionFraction)
                .tint(palette.dialAccent)

            HStack {
                Text("\(summary.completedTaskCount)/\(summary.totalTaskCount) tasks · \(summary.boardCount) boards")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
                Button("Boards") {
                    onOpenSubjectBoards(summary.subject.id)
                }
                .buttonStyle(.link)
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 16)
        .contextMenu {
            Button("Edit Subject") {
                editingSubject = summary.subject
            }
            Button(summary.subject.isArchived ? "Unarchive" : "Archive") {
                Task {
                    await viewModel.toggleArchived(summary.subject)
                    await onDidMutate()
                }
            }
            Button("Delete", role: .destructive) {
                Task {
                    await viewModel.deleteSubject(id: summary.subject.id)
                    await onDidMutate()
                }
            }
        }
    }
}

struct MacBoardsView: View {
    @Bindable var viewModel: BoardsHubViewModel
    @Binding var subjectFilterID: UUID?
    let onDidMutate: @MainActor () async -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var selectedBoardID: UUID?
    @State private var boardDetailViewModel: BoardDetailViewModel?
    @State private var isCreatingBoard = false

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    private var visibleBoards: [StudyBoardDTO] {
        guard let subjectFilterID else { return viewModel.boards }
        return viewModel.boards.filter { $0.subjectID == subjectFilterID }
    }

    var body: some View {
        HSplitView {
            boardsListPane
                .frame(minWidth: 195, idealWidth: 240, maxWidth: 300)

            boardCanvasPane
                .frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await viewModel.load()
            syncSelection()
        }
        .onChange(of: selectedBoardID) { _, newID in
            if let newID, let board = viewModel.boards.first(where: { $0.id == newID }) {
                boardDetailViewModel = viewModel.makeBoardDetailViewModel(for: board)
            } else {
                boardDetailViewModel = nil
            }
        }
        .sheet(isPresented: $isCreatingBoard) {
            MacCreateBoardSheet(subjects: viewModel.subjects, presetTitles: viewModel.availablePresetTitles) { title, subjectID, mode in
                if let created = await viewModel.createBoard(title: title, subjectID: subjectID, defaultView: mode) {
                    selectedBoardID = created.id
                    boardDetailViewModel = viewModel.makeBoardDetailViewModel(for: created)
                    await onDidMutate()
                }
            }
        }
    }

    private var boardsListPane: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Boards")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Button {
                        isCreatingBoard = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
                    .help("Create Board")
                }

                if !viewModel.subjects.isEmpty {
                    Picker("Subject", selection: $subjectFilterID) {
                        Text("All Subjects").tag(Optional<UUID>.none)
                        ForEach(viewModel.subjects) { subject in
                            Text(subject.name).tag(Optional(subject.id))
                        }
                    }
                    .labelsHidden()
                }
            }
            .padding(14)

            Divider()

            List(visibleBoards, selection: $selectedBoardID) { board in
                VStack(alignment: .leading, spacing: 3) {
                    Text(board.title)
                        .font(.subheadline.weight(.semibold))
                    Text(viewModel.cardSummary(for: board.id))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
                .tag(board.id)
                .contextMenu {
                    Button("Delete Board", role: .destructive) {
                        if selectedBoardID == board.id { selectedBoardID = nil }
                        Task {
                            await viewModel.deleteBoard(id: board.id)
                            await onDidMutate()
                        }
                    }
                }
            }
            .listStyle(.inset)
        }
    }

    @ViewBuilder
    private var boardCanvasPane: some View {
        if let boardDetailViewModel {
            MacBoardDetailPane(
                viewModel: boardDetailViewModel,
                palette: palette,
                onMutated: {
                    await viewModel.load()
                    await onDidMutate()
                }
            )
            .id(boardDetailViewModel.board.id)
        } else {
            ContentUnavailableView(
                "Select or Create a Board",
                systemImage: "rectangle.3.group.fill",
                description: Text("Organize CS Fundamentals, DSA prep, Interview revision, and subtasks offline.")
            )
        }
    }

    private func syncSelection() {
        if selectedBoardID == nil, let first = visibleBoards.first {
            selectedBoardID = first.id
            boardDetailViewModel = viewModel.makeBoardDetailViewModel(for: first)
        }
    }
}

private struct MacBoardDetailPane: View {
    @Bindable var viewModel: BoardDetailViewModel
    let palette: FocusThemePalette
    let onMutated: @MainActor () async -> Void

    @State private var isAddingCard = false
    @State private var targetColumnForNewCard: UUID?
    @State private var editingItem: StudyItemDTO?
    @State private var isAddingColumn = false
    @State private var newColumnTitle = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    boardTitleBlock
                    Spacer(minLength: 12)
                    boardControls
                }
                VStack(alignment: .leading, spacing: 10) {
                    boardTitleBlock
                    boardControls
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            if viewModel.viewMode == .kanban {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(viewModel.columns) { column in
                            kanbanColumn(column)
                        }
                    }
                    .padding(20)
                }
            } else {
                List(viewModel.filteredItems) { item in
                    cardRow(item)
                }
                .listStyle(.inset)
            }
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $isAddingCard) {
            MacBoardCardEditorSheet(
                boardID: viewModel.board.id,
                columns: viewModel.columns,
                subjects: viewModel.subjects,
                initialColumnID: targetColumnForNewCard,
                existingItem: nil
            ) { title, details, colID, subjID, kind, priority, dueDate, minutes, tags, subtasks in
                let ok = await viewModel.createCard(
                    CreateCardInput(
                        boardID: viewModel.board.id,
                        columnID: colID,
                        subjectID: subjID,
                        title: title,
                        details: details,
                        kind: kind,
                        priority: priority,
                        dueDate: dueDate,
                        plannedMinutes: minutes,
                        tags: tags
                    ),
                    initialSubtaskTitles: subtasks
                )
                if ok { await onMutated() }
                return ok
            }
        }
        .sheet(item: $editingItem) { item in
            MacBoardCardEditorSheet(
                boardID: viewModel.board.id,
                columns: viewModel.columns,
                subjects: viewModel.subjects,
                initialColumnID: item.columnID,
                existingItem: item
            ) { title, details, colID, subjID, kind, priority, dueDate, minutes, tags, _ in
                let ok = await viewModel.updateCard(
                    UpdateCardInput(
                        itemID: item.id,
                        title: title,
                        details: details,
                        subjectID: subjID,
                        columnID: colID,
                        kind: kind,
                        priority: priority,
                        dueDate: dueDate,
                        plannedMinutes: minutes,
                        tags: tags
                    )
                )
                if ok { await onMutated() }
                return ok
            }
        }
        .alert("New Column", isPresented: $isAddingColumn) {
            TextField("Column name", text: $newColumnTitle)
            Button("Cancel", role: .cancel) { newColumnTitle = "" }
            Button("Add") {
                let name = newColumnTitle
                newColumnTitle = ""
                Task {
                    _ = await viewModel.createColumn(title: name)
                    await onMutated()
                }
            }
        }
    }

    private var boardTitleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(viewModel.board.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
                .lineLimit(1)
            Text("\(viewModel.filteredItems.count) card\(viewModel.filteredItems.count == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    private var boardControls: some View {
        HStack(spacing: 10) {
            TextField("Filter cards…", text: $viewModel.filter.searchQuery)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 140, maxWidth: 210)

            FocusMacSegmentedControl(
                options: BoardViewMode.allCases,
                selection: Binding(
                    get: { viewModel.viewMode },
                    set: { mode in Task { await viewModel.updateViewMode(mode) } }
                ),
                title: \.displayName,
                palette: palette
            )

            Button("Add Column") {
                isAddingColumn = true
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))

            Button {
                targetColumnForNewCard = viewModel.columns.first?.id
                isAddingCard = true
            } label: {
                Label("Add Card", systemImage: "plus")
            }
            .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
        }
    }

    private func kanbanColumn(_ column: BoardColumnDTO) -> some View {
        let items = viewModel.items(in: column.id)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(column.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text("\(items.count)")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(palette.elevatedSurface, in: Capsule())
                Spacer()
                Button {
                    targetColumnForNewCard = column.id
                    isAddingCard = true
                } label: {
                    Image(systemName: "plus")
                        .foregroundStyle(palette.secondaryInk)
                }
                .buttonStyle(.borderless)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(items) { item in
                        cardRow(item)
                    }
                }
            }
        }
        .frame(width: 276)
        .padding(14)
        .background(palette.cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.cardBorder, lineWidth: 0.7))
    }

    private func cardRow(_ item: StudyItemDTO) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Button {
                    Task {
                        await viewModel.toggleCompletion(for: item)
                        await onMutated()
                    }
                } label: {
                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(item.isCompleted ? palette.dialAccent : palette.secondaryInk)
                }
                .buttonStyle(.plain)

                Button {
                    editingItem = item
                } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .strikethrough(item.isCompleted)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                if item.priority != .none {
                    Text(item.priority.displayName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(item.priority == .high ? .orange : palette.secondaryInk)
                }
                if let subjectName = viewModel.subjectName(for: item.subjectID) {
                    Text("· \(subjectName)")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                }
                if !item.subtasks.isEmpty {
                    let done = item.subtasks.filter(\.isCompleted).count
                    Text("· \(done)/\(item.subtasks.count) subtasks")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .padding(10)
        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contextMenu {
            Menu("Move to Column") {
                ForEach(viewModel.columns) { col in
                    Button(col.title) {
                        Task {
                            await viewModel.moveCard(itemID: item.id, toColumnID: col.id)
                            await onMutated()
                        }
                    }
                }
            }
            Button("Delete Card", role: .destructive) {
                Task {
                    await viewModel.deleteCard(itemID: item.id)
                    await onMutated()
                }
            }
        }
    }
}

private struct MacSubjectEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let existing: SubjectDTO?
    let onSave: (String, String, String, String, StudyPriority, Double?) async -> Bool

    @State private var name: String
    @State private var details: String
    @State private var priority: StudyPriority
    @State private var hoursText: String
    @State private var colorToken: String
    @State private var symbolName: String

    init(
        existing: SubjectDTO?,
        onSave: @escaping (String, String, String, String, StudyPriority, Double?) async -> Bool
    ) {
        self.existing = existing
        self.onSave = onSave
        _name = State(initialValue: existing?.name ?? "")
        _details = State(initialValue: existing?.details ?? "")
        _priority = State(initialValue: existing?.priority ?? .medium)
        _hoursText = State(initialValue: existing?.targetStudyHours.map { String(format: "%.0f", $0) } ?? "")
        _colorToken = State(initialValue: existing?.colorToken ?? "blue")
        _symbolName = State(initialValue: existing?.symbolName ?? "book.closed")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Subject Name", text: $name)
                TextField("Description", text: $details)
                Picker("Priority", selection: $priority) {
                    ForEach(StudyPriority.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                TextField("Target Study Hours (optional)", text: $hoursText)
            }
            .formStyle(.grouped)
            .navigationTitle(existing == nil ? "New Subject" : "Edit Subject")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let hours = Double(hoursText.trimmingCharacters(in: .whitespacesAndNewlines))
                            if await onSave(name, details, colorToken, symbolName, priority, hours) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .frame(width: 420, height: 300)
    }
}

private struct MacCreateBoardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let subjects: [SubjectDTO]
    let presetTitles: [String]
    let onCreate: (String, UUID?, BoardViewMode) async -> Void

    @State private var title = ""
    @State private var subjectID: UUID?
    @State private var defaultView: BoardViewMode = .kanban

    var body: some View {
        NavigationStack {
            Form {
                TextField("Board Title", text: $title)
                if !presetTitles.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(presetTitles, id: \.self) { preset in
                                Button(preset) { title = preset }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                }
                Picker("Subject", selection: $subjectID) {
                    Text("General").tag(Optional<UUID>.none)
                    ForEach(subjects) { Text($0.name).tag(Optional($0.id)) }
                }
                Picker("Default View", selection: $defaultView) {
                    ForEach(BoardViewMode.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Board")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task {
                            await onCreate(title, subjectID, defaultView)
                            dismiss()
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .frame(width: 440, height: 320)
    }
}

private struct MacBoardCardEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let boardID: UUID
    let columns: [BoardColumnDTO]
    let subjects: [SubjectDTO]
    let existingItem: StudyItemDTO?
    let onSave: (String, String, UUID?, UUID?, StudyItemKind, StudyPriority, Date?, Int, [String], [String]) async -> Bool

    @State private var title: String
    @State private var details: String
    @State private var columnID: UUID?
    @State private var subjectID: UUID?
    @State private var kind: StudyItemKind
    @State private var priority: StudyPriority
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var plannedMinutes: Int
    @State private var tagsText: String
    @State private var subtasksText = ""

    init(
        boardID: UUID,
        columns: [BoardColumnDTO],
        subjects: [SubjectDTO],
        initialColumnID: UUID?,
        existingItem: StudyItemDTO?,
        onSave: @escaping (String, String, UUID?, UUID?, StudyItemKind, StudyPriority, Date?, Int, [String], [String]) async -> Bool
    ) {
        self.boardID = boardID
        self.columns = columns
        self.subjects = subjects
        self.existingItem = existingItem
        self.onSave = onSave
        _title = State(initialValue: existingItem?.title ?? "")
        _details = State(initialValue: existingItem?.details ?? "")
        _columnID = State(initialValue: existingItem?.columnID ?? initialColumnID ?? columns.first?.id)
        _subjectID = State(initialValue: existingItem?.subjectID)
        _kind = State(initialValue: existingItem?.kind ?? .general)
        _priority = State(initialValue: existingItem?.priority ?? .medium)
        _hasDueDate = State(initialValue: existingItem?.dueDate != nil)
        _dueDate = State(initialValue: existingItem?.dueDate ?? Date())
        _plannedMinutes = State(initialValue: existingItem?.plannedMinutes ?? 30)
        _tagsText = State(initialValue: existingItem?.tags.joined(separator: ", ") ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Card Title", text: $title)
                TextField("Notes / Details", text: $details, axis: .vertical)
                Picker("Column", selection: $columnID) {
                    ForEach(columns) { Text($0.title).tag(Optional($0.id)) }
                }
                Picker("Subject", selection: $subjectID) {
                    Text("None").tag(Optional<UUID>.none)
                    ForEach(subjects) { Text($0.name).tag(Optional($0.id)) }
                }
                Picker("Priority", selection: $priority) {
                    ForEach(StudyPriority.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Stepper("Effort: \(plannedMinutes)m", value: $plannedMinutes, in: 0...300, step: 15)
                Toggle("Due Date", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Due", selection: $dueDate, displayedComponents: .date)
                }
                TextField("Tags (comma separated)", text: $tagsText)
                if existingItem == nil {
                    TextField("Initial subtasks (comma separated)", text: $subtasksText)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(existingItem == nil ? "New Study Card" : "Edit Study Card")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let tags = tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                            let subtasks = subtasksText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                            if await onSave(title, details, columnID, subjectID, kind, priority, hasDueDate ? dueDate : nil, plannedMinutes, tags, subtasks) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .frame(width: 480, height: 470)
    }
}
