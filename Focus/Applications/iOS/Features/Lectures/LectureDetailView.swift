import FocusCore
import SwiftUI

struct LectureDetailView: View {
    @Bindable var viewModel: LectureDetailViewModel
    @Environment(\.openURL) private var openURL

    @State private var isEditingLecture = false
    @State private var lastPositionInput = ""
    @State private var rangeStartInput = ""
    @State private var rangeEndInput = ""

    @State private var newBlockKind: NoteBlockKind = .bullet
    @State private var newBlockText = ""
    @State private var newBlockTimestamp = ""

    @State private var newTodoTitle = ""
    @State private var promotingTask: StudyTaskDTO?

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            lectureOverviewSection
            progressSection
            notesSection
            todosSection
        }
        .focusWarmListCanvas()
        .navigationTitle(viewModel.lecture.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") {
                    isEditingLecture = true
                }
            }
        }
        .task {
            await viewModel.load()
            syncPositionInput()
        }
        .onDisappear {
            Task { await viewModel.flushPendingBlockSaves() }
        }
        .sheet(isPresented: $isEditingLecture) {
            EditLectureSheet(viewModel: viewModel)
        }
        .sheet(item: $promotingTask) { task in
            PromoteTaskToBoardSheet(viewModel: viewModel, task: task)
        }
    }

    // MARK: - Overview

    private var lectureOverviewSection: some View {
        Section {
            CachedThumbnailView(
                videoID: viewModel.lecture.videoID,
                thumbnailURL: viewModel.lecture.thumbnailURL,
                cache: viewModel.thumbnailCache
            )
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.lecture.title)
                    .font(.headline)

                if !viewModel.lecture.channelName.isEmpty {
                    Text(viewModel.lecture.channelName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    if let subjectName = viewModel.subjectName(for: viewModel.lecture.subjectID) {
                        Text(subjectName)
                        Text("·")
                    }
                    Text("Priority: \(viewModel.lecture.priority.displayName)")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                Text(viewModel.progressSummaryText)
                    .font(.subheadline)
                    .padding(.top, 2)

                if let fraction = viewModel.lecture.completionFraction {
                    ProgressView(value: fraction)
                }
            }

            HStack(spacing: 12) {
                if let openURLTarget = viewModel.lecture.openURL {
                    Button {
                        openURL(openURLTarget)
                    } label: {
                        Label("Open Lecture", systemImage: "arrow.up.right.square")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                if let resumeURLTarget = viewModel.lecture.resumeURL, viewModel.lecture.lastPositionSeconds > 0 {
                    Button {
                        openURL(resumeURLTarget)
                    } label: {
                        Label(
                            "Continue \(LectureProgressCalculator.formatTimestamp(viewModel.lecture.lastPositionSeconds))",
                            systemImage: "play.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: - Progress

    private var progressSection: some View {
        Section {
            LabeledContent("Last position") {
                Text(LectureProgressCalculator.formatTimestamp(viewModel.lecture.lastPositionSeconds))
                    .monospacedDigit()
            }

            if let remaining = viewModel.lecture.remainingSeconds {
                LabeledContent("Remaining") {
                    Text(LectureProgressCalculator.formatDurationSummary(remaining))
                }
            }

            HStack {
                TextField("Position (e.g. 03:45 or 01:24:30)", text: $lastPositionInput)
                    .textInputAutocapitalization(.never)
                Button("Set") {
                    Task {
                        if await viewModel.updateLastPosition(timestampText: lastPositionInput) {
                            syncPositionInput()
                        }
                    }
                }
                .disabled(lastPositionInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Log watched segment")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    TextField("Start (00:00)", text: $rangeStartInput)
                        .textInputAutocapitalization(.never)
                    Text("–")
                    TextField("End (01:30)", text: $rangeEndInput)
                        .textInputAutocapitalization(.never)
                    Button("Add") {
                        Task {
                            if await viewModel.addWatchedRange(startText: rangeStartInput, endText: rangeEndInput) {
                                rangeStartInput = rangeEndInput
                                rangeEndInput = ""
                                syncPositionInput()
                            }
                        }
                    }
                    .disabled(
                        rangeStartInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || rangeEndInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            }

            ForEach(viewModel.watchedRanges) { range in
                HStack {
                    Text("\(LectureProgressCalculator.formatTimestamp(range.startSeconds)) – \(LectureProgressCalculator.formatTimestamp(range.endSeconds))")
                        .font(.subheadline.monospacedDigit())
                    Spacer()
                    Text(LectureProgressCalculator.formatDurationSummary(range.durationSeconds))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .swipeActions(edge: .trailing) {
                    Button("Remove", role: .destructive) {
                        Task { await viewModel.removeWatchedRange(range) }
                    }
                }
            }

            Toggle("Mark lecture complete", isOn: Binding(
                get: { viewModel.lecture.isMarkedComplete },
                set: { value in
                    Task { await viewModel.setMarkedComplete(value) }
                }
            ))
        } header: {
            Text("Manual Progress")
        } footer: {
            Text("Lecture watch progress is tracked separately and never counted as focused study session time.")
        }
    }

    // MARK: - Notes

    private var notesSection: some View {
        Section {
            if let note = viewModel.primaryNote, !note.blocks.isEmpty {
                ForEach(note.blocks) { block in
                    NoteBlockRowView(
                        block: block,
                        lectureVideoID: viewModel.lecture.videoID,
                        originalURL: viewModel.lecture.originalURL,
                        onEdit: { updated in
                            viewModel.scheduleBlockAutosave(updated)
                        },
                        onCommit: { updated in
                            Task { await viewModel.updateBlockImmediately(updated) }
                        },
                        onToggleChecklist: {
                            Task { await viewModel.toggleChecklistBlock(block) }
                        },
                        onJumpTimestamp: { seconds in
                            if let url = YouTubeURLParser.resumeURL(
                                videoID: viewModel.lecture.videoID,
                                originalURL: viewModel.lecture.originalURL,
                                positionSeconds: seconds
                            ) {
                                openURL(url)
                            }
                        }
                    )
                    .swipeActions(edge: .trailing) {
                        Button("Delete", role: .destructive) {
                            Task { await viewModel.deleteBlock(id: block.id) }
                        }
                    }
                }
            } else {
                Text("No notes yet. Add headings, bullets, checklists, or timestamped notes below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Picker("Block Type", selection: $newBlockKind) {
                    ForEach(NoteBlockKind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                .pickerStyle(.segmented)

                TextField("Write a note...", text: $newBlockText, axis: .vertical)
                    .lineLimit(1...4)

                HStack {
                    TextField("Timestamp (optional, e.g. 01:24:30)", text: $newBlockTimestamp)
                        .font(.caption)
                        .textInputAutocapitalization(.never)

                    if viewModel.lecture.lastPositionSeconds > 0 &&
                        newBlockTimestamp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button("@ \(LectureProgressCalculator.formatTimestamp(viewModel.lecture.lastPositionSeconds))") {
                            newBlockTimestamp = LectureProgressCalculator.formatTimestamp(viewModel.lecture.lastPositionSeconds)
                        }
                        .font(.caption.monospacedDigit())
                        .buttonStyle(.bordered)
                    }

                    Button("Add Note") {
                        let kind = newBlockKind
                        let text = newBlockText
                        let ts = newBlockTimestamp
                        Task {
                            if await viewModel.addNoteBlock(kind: kind, text: text, timestampText: ts) != nil {
                                newBlockText = ""
                                newBlockTimestamp = ""
                            }
                        }
                    }
                    .disabled(newBlockText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Lecture Notes")
        } footer: {
            Text("Notes autosave locally per block and remain available offline.")
        }
    }

    // MARK: - Lecture Todos

    private var todosSection: some View {
        Section {
            ForEach(viewModel.tasks) { task in
                HStack(alignment: .top, spacing: 10) {
                    Button {
                        Task { await viewModel.toggleTodo(taskID: task.id) }
                    } label: {
                        Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(task.isCompleted ? .green : .secondary)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .strikethrough(task.isCompleted)
                            .foregroundStyle(task.isCompleted ? .secondary : .primary)

                        if let boardID = task.linkedBoardID {
                            Text("On board: \(viewModel.boardTitle(for: boardID) ?? "Linked")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if task.linkedCardID == nil && !viewModel.boards.isEmpty {
                        Button("Add to Board") {
                            promotingTask = task
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button("Delete", role: .destructive) {
                        Task { await viewModel.deleteTodo(taskID: task.id) }
                    }
                }
            }

            HStack {
                TextField("New lecture task", text: $newTodoTitle)
                Button("Add") {
                    let title = newTodoTitle
                    Task {
                        if await viewModel.addTodo(title: title) {
                            newTodoTitle = ""
                        }
                    }
                }
                .disabled(newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        } header: {
            Text("Lecture Tasks")
        } footer: {
            Text("Tasks added to a board share one canonical task state—completing in either view updates both.")
        }
    }

    private func syncPositionInput() {
        if viewModel.lecture.lastPositionSeconds > 0 {
            lastPositionInput = LectureProgressCalculator.formatTimestamp(viewModel.lecture.lastPositionSeconds)
        }
    }
}

private struct NoteBlockRowView: View {
    let block: NoteBlockDTO
    let lectureVideoID: String
    let originalURL: String
    let onEdit: (NoteBlockDTO) -> Void
    let onCommit: (NoteBlockDTO) -> Void
    let onToggleChecklist: () -> Void
    let onJumpTimestamp: (Int) -> Void

    @State private var text: String

    init(
        block: NoteBlockDTO,
        lectureVideoID: String,
        originalURL: String,
        onEdit: @escaping (NoteBlockDTO) -> Void,
        onCommit: @escaping (NoteBlockDTO) -> Void,
        onToggleChecklist: @escaping () -> Void,
        onJumpTimestamp: @escaping (Int) -> Void
    ) {
        self.block = block
        self.lectureVideoID = lectureVideoID
        self.originalURL = originalURL
        self.onEdit = onEdit
        self.onCommit = onCommit
        self.onToggleChecklist = onToggleChecklist
        self.onJumpTimestamp = onJumpTimestamp
        _text = State(initialValue: block.text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                leadingControl

                TextField("Note", text: $text, axis: .vertical)
                    .font(blockFont)
                    .strikethrough(block.kind == .checklist && block.isChecked)
                    .foregroundStyle(block.kind == .checklist && block.isChecked ? .secondary : .primary)
                    .onChange(of: text) { _, newValue in
                        guard newValue != block.text else { return }
                        var updated = block
                        updated.text = newValue
                        onEdit(updated)
                    }
                    .onSubmit {
                        var updated = block
                        updated.text = text
                        onCommit(updated)
                    }
            }

            if let ts = block.lectureTimestampSeconds {
                Button {
                    onJumpTimestamp(ts)
                } label: {
                    Label(LectureProgressCalculator.formatTimestamp(ts), systemImage: "clock")
                        .font(.caption.monospacedDigit())
                }
                .buttonStyle(.borderless)
            }
        }
        .onChange(of: block.text) { _, externalText in
            if externalText != text {
                text = externalText
            }
        }
    }

    @ViewBuilder
    private var leadingControl: some View {
        switch block.kind {
        case .checklist:
            Button(action: onToggleChecklist) {
                Image(systemName: block.isChecked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(block.isChecked ? .green : .secondary)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        case .bullet:
            Text("•")
                .foregroundStyle(.secondary)
                .padding(.top, 1)
        case .heading, .paragraph, .code:
            EmptyView()
        }
    }

    private var blockFont: Font {
        switch block.kind {
        case .heading: .headline
        case .code: .footnote.monospaced()
        case .paragraph, .bullet, .checklist: .body
        }
    }
}

private struct EditLectureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: LectureDetailViewModel

    @State private var title: String
    @State private var channelName: String
    @State private var seriesTitle: String
    @State private var subjectID: UUID?
    @State private var priority: StudyPriority
    @State private var hoursText: String
    @State private var minutesText: String

    init(viewModel: LectureDetailViewModel) {
        self.viewModel = viewModel
        _title = State(initialValue: viewModel.lecture.title)
        _channelName = State(initialValue: viewModel.lecture.channelName)
        _seriesTitle = State(initialValue: viewModel.lecture.seriesTitle)
        _subjectID = State(initialValue: viewModel.lecture.subjectID)
        _priority = State(initialValue: viewModel.lecture.priority)
        if let duration = viewModel.lecture.durationSeconds {
            _hoursText = State(initialValue: "\(duration / 3600)")
            _minutesText = State(initialValue: "\((duration % 3600) / 60)")
        } else {
            _hoursText = State(initialValue: "")
            _minutesText = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Lecture") {
                    TextField("Title", text: $title)
                    TextField("Channel", text: $channelName)
                    TextField("Course / Series", text: $seriesTitle)
                    Picker("Subject", selection: $subjectID) {
                        Text("None").tag(UUID?.none)
                        ForEach(viewModel.subjects) { subject in
                            Text(subject.name).tag(UUID?.some(subject.id))
                        }
                    }
                    Picker("Priority", selection: $priority) {
                        ForEach(StudyPriority.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                }

                Section("Total Duration (Optional)") {
                    HStack {
                        TextField("Hours", text: $hoursText)
                            .keyboardType(.numberPad)
                        Text("h")
                            .foregroundStyle(.secondary)
                        TextField("Minutes", text: $minutesText)
                            .keyboardType(.numberPad)
                        Text("m")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .focusWarmListCanvas()
            .navigationTitle("Edit Lecture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let hours = max(0, Int(hoursText) ?? 0)
                        let mins = max(0, Int(minutesText) ?? 0)
                        let duration = hours * 3600 + mins * 60
                        Task {
                            let ok = await viewModel.updateLectureMetadata(
                                title: title,
                                channelName: channelName,
                                subjectID: subjectID,
                                priority: priority,
                                durationSeconds: duration > 0 ? duration : nil,
                                seriesTitle: seriesTitle
                            )
                            if ok { dismiss() }
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct PromoteTaskToBoardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: LectureDetailViewModel
    let task: StudyTaskDTO

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(task.title)
                        .font(.headline)
                } header: {
                    Text("Task")
                }

                Section("Choose Board") {
                    ForEach(viewModel.boards) { board in
                        Button {
                            Task {
                                if await viewModel.promoteTodoToBoard(taskID: task.id, boardID: board.id) != nil {
                                    dismiss()
                                }
                            }
                        } label: {
                            HStack {
                                Text(board.title)
                                Spacer()
                                Text(board.defaultView.displayName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .focusWarmListCanvas()
            .navigationTitle("Add Task to Board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
