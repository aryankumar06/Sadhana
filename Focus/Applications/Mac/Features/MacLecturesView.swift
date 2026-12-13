import FocusCore
import SwiftUI

struct MacLecturesView: View {
    @Bindable var viewModel: LecturesViewModel
    @Binding var preselectedLectureID: UUID?
    let onDidMutateLecture: @MainActor () async -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var selectedLectureID: UUID?
    @State private var isAddSheetPresented = false
    @State private var detailViewModel: LectureDetailViewModel?

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    var body: some View {
        HSplitView {
            lectureListPane
                .frame(minWidth: 220, idealWidth: 280, maxWidth: 350)

            lectureDetailPane
                .frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await viewModel.load()
            syncInitialSelection()
        }
        .onChange(of: preselectedLectureID) { _, newValue in
            if let newValue {
                selectedLectureID = newValue
                preselectedLectureID = nil
            }
        }
        .onChange(of: selectedLectureID) { _, newID in
            if let newID, let found = viewModel.lectures.first(where: { $0.id == newID }) {
                detailViewModel = viewModel.makeDetailViewModel(for: found)
            } else {
                detailViewModel = nil
            }
        }
        .sheet(isPresented: $isAddSheetPresented) {
            MacAddLectureSheet(viewModel: viewModel) { created in
                selectedLectureID = created.id
                detailViewModel = viewModel.makeDetailViewModel(for: created)
                Task { await onDidMutateLecture() }
            }
        }
    }

    // MARK: - Master List

    private var lectureListPane: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Lectures")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Button {
                        isAddSheetPresented = true
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                    .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
                }

                TextField("Search lectures or channels", text: $viewModel.searchQuery)
                    .textFieldStyle(.roundedBorder)

                if !viewModel.subjects.isEmpty {
                    Picker("Subject", selection: $viewModel.selectedSubjectID) {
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

            if viewModel.filteredLectures.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "play.rectangle")
                        .font(.largeTitle)
                        .foregroundStyle(palette.secondaryInk)
                    Text("No lectures saved.")
                        .font(.headline)
                    Text("Paste any YouTube lecture URL to track timestamps, watched ranges, and notes offline.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(viewModel.filteredLectures, selection: $selectedLectureID) { lecture in
                    HStack(spacing: 10) {
                        CachedThumbnailView(
                            videoID: lecture.videoID,
                            thumbnailURL: lecture.thumbnailURL,
                            cache: viewModel.thumbnailCache
                        )
                        .frame(width: 72, height: 42)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            Text(lecture.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)

                            if !lecture.channelName.isEmpty {
                                Text(lecture.channelName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            HStack(spacing: 6) {
                                Text(LectureProgressCalculator.formatTimestamp(lecture.lastPositionSeconds))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(palette.dialAccent)
                                if let fraction = lecture.completionFraction {
                                    Text("· \(Int((fraction * 100).rounded()))%")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    .tag(lecture.id)
                    .contextMenu {
                        Button("Delete Lecture", role: .destructive) {
                            let id = lecture.id
                            if selectedLectureID == id {
                                selectedLectureID = nil
                            }
                            Task {
                                await viewModel.deleteLecture(id: id)
                                await onDidMutateLecture()
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    // MARK: - Detail Pane

    @ViewBuilder
    private var lectureDetailPane: some View {
        if let detailViewModel {
            MacLectureDetailPane(
                viewModel: detailViewModel,
                palette: palette,
                onDelete: {
                    let id = detailViewModel.lecture.id
                    selectedLectureID = nil
                    Task {
                        await viewModel.deleteLecture(id: id)
                        await onDidMutateLecture()
                    }
                },
                onMutated: {
                    await viewModel.load()
                    await onDidMutateLecture()
                }
            )
            .id(detailViewModel.lecture.id)
        } else {
            ContentUnavailableView(
                "Select a Lecture",
                systemImage: "play.rectangle.fill",
                description: Text("Track timestamps, resume in your Mac browser, take timestamp-linked notes, and sync progress to iPhone.")
            )
        }
    }

    private func syncInitialSelection() {
        if let preselected = preselectedLectureID,
           let match = viewModel.lectures.first(where: { $0.id == preselected }) {
            selectedLectureID = match.id
            detailViewModel = viewModel.makeDetailViewModel(for: match)
            preselectedLectureID = nil
        } else if selectedLectureID == nil, let first = viewModel.filteredLectures.first {
            selectedLectureID = first.id
            detailViewModel = viewModel.makeDetailViewModel(for: first)
        } else if let currentID = selectedLectureID,
                  let found = viewModel.lectures.first(where: { $0.id == currentID }),
                  detailViewModel == nil {
            detailViewModel = viewModel.makeDetailViewModel(for: found)
        }
    }
}

private struct MacLectureDetailPane: View {
    @Bindable var viewModel: LectureDetailViewModel
    let palette: FocusThemePalette
    let onDelete: () -> Void
    let onMutated: @MainActor () async -> Void

    @Environment(\.openURL) private var openURL

    @State private var lastPositionText = ""
    @State private var rangeStartText = ""
    @State private var rangeEndText = ""
    @State private var newBlockKind: NoteBlockKind = .bullet
    @State private var newBlockText = ""
    @State private var newBlockTimestampText = ""
    @State private var newTodoTitle = ""
    @State private var isEditingMetadata = false
    @State private var promotingTask: StudyTaskDTO?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .focusWarmCard(palette: palette, cornerRadius: 12, padding: 10)
                    }

                    heroCard(compact: width < 580)
                    progressCard(compact: width < 640)

                    if width >= 740 {
                        HStack(alignment: .top, spacing: 18) {
                            notesCard
                                .frame(maxWidth: .infinity)
                            todosCard
                                .frame(width: min(300, width * 0.36))
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 18) {
                            notesCard
                            todosCard
                        }
                    }
                }
                .padding(22)
            }
        }
        .task {
            await viewModel.load()
            syncInputs()
        }
        .onDisappear {
            Task { await viewModel.flushPendingBlockSaves() }
        }
        .sheet(isPresented: $isEditingMetadata) {
            MacEditLectureMetadataSheet(viewModel: viewModel) {
                Task { await onMutated() }
            }
        }
        .sheet(item: $promotingTask) { task in
            MacPromoteLectureTodoSheet(viewModel: viewModel, task: task) {
                Task { await onMutated() }
            }
        }
    }

    @ViewBuilder
    private func heroCard(compact: Bool) -> some View {
        Group {
            if compact {
                VStack(alignment: .leading, spacing: 12) {
                    thumbnailPreview
                        .frame(maxWidth: .infinity)
                        .frame(height: 170)
                    heroMetadataStack
                }
            } else {
                HStack(alignment: .top, spacing: 16) {
                    thumbnailPreview
                        .frame(width: 220, height: 124)
                    heroMetadataStack
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 16)
    }

    private var thumbnailPreview: some View {
        CachedThumbnailView(
            videoID: viewModel.lecture.videoID,
            thumbnailURL: viewModel.lecture.thumbnailURL,
            cache: viewModel.thumbnailCache
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var heroMetadataStack: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(viewModel.lecture.title)
                .font(.title3.weight(.bold))
                .foregroundStyle(palette.primaryInk)

            HStack(spacing: 8) {
                if !viewModel.lecture.channelName.isEmpty {
                    Text(viewModel.lecture.channelName)
                        .foregroundStyle(palette.secondaryInk)
                }
                if let subjectName = viewModel.subjectName(for: viewModel.lecture.subjectID) {
                    FocusStatusPill(
                        text: subjectName,
                        systemImage: "book.closed",
                        foreground: palette.dialAccent,
                        background: palette.dialAccent.opacity(0.14)
                    )
                }
                FocusStatusPill(
                    text: viewModel.lecture.priority.displayName,
                    systemImage: "flag",
                    foreground: palette.primaryInk,
                    background: palette.elevatedSurface
                )
            }
            .font(.caption)

            Text(viewModel.progressSummaryText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.primaryInk)

            if let fraction = viewModel.lecture.completionFraction {
                ProgressView(value: fraction)
                    .tint(palette.dialAccent)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    heroButtons
                    Spacer()
                    deleteButton
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        heroButtons
                    }
                    HStack {
                        Spacer()
                        deleteButton
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    @ViewBuilder
    private var heroButtons: some View {
        if let resumeURL = viewModel.lecture.resumeURL, viewModel.lecture.lastPositionSeconds > 0 {
            Button {
                openURL(resumeURL)
            } label: {
                Label(
                    "Resume \(LectureProgressCalculator.formatTimestamp(viewModel.lecture.lastPositionSeconds))",
                    systemImage: "play.fill"
                )
            }
            .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
        }

        if let openURLTarget = viewModel.lecture.openURL {
            Button {
                openURL(openURLTarget)
            } label: {
                Label("YouTube", systemImage: "arrow.up.right.square")
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
        }

        Button("Edit Details") {
            isEditingMetadata = true
        }
        .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
    }

    private var deleteButton: some View {
        Button(role: .destructive, action: onDelete) {
            Image(systemName: "trash")
        }
        .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
        .help("Delete Lecture")
    }

    private func progressCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Lecture Progress")
                    .font(.headline.weight(.bold))
                Spacer()
                Toggle("Completed", isOn: Binding(
                    get: { viewModel.lecture.isMarkedComplete },
                    set: { newValue in
                        Task {
                            await viewModel.setMarkedComplete(newValue)
                            await onMutated()
                        }
                    }
                ))
                .toggleStyle(.checkbox)
            }

            if compact {
                VStack(alignment: .leading, spacing: 10) {
                    positionControlRow
                    segmentControlRow
                }
            } else {
                HStack(spacing: 12) {
                    positionControlRow
                    Divider().frame(height: 22)
                    segmentControlRow
                }
            }

            if !viewModel.watchedRanges.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.watchedRanges) { range in
                            HStack(spacing: 6) {
                                Text("\(LectureProgressCalculator.formatTimestamp(range.startSeconds)) – \(LectureProgressCalculator.formatTimestamp(range.endSeconds))")
                                    .font(.caption.monospacedDigit())
                                Button {
                                    Task {
                                        await viewModel.removeWatchedRange(range)
                                        await onMutated()
                                    }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption2)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(palette.elevatedSurface, in: Capsule())
                        }
                    }
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 16)
    }

    private var positionControlRow: some View {
        HStack(spacing: 6) {
            TextField("Last pos (HH:MM:SS)", text: $lastPositionText)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 110, maxWidth: 150)
            Button("Save Position") {
                Task {
                    if await viewModel.updateLastPosition(timestampText: lastPositionText) {
                        syncInputs()
                        await onMutated()
                    }
                }
            }
            .buttonStyle(.bordered)
        }
    }

    private var segmentControlRow: some View {
        HStack(spacing: 6) {
            TextField("Start", text: $rangeStartText)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 72, maxWidth: 96)
            Text("–")
            TextField("End", text: $rangeEndText)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 72, maxWidth: 96)
            Button("Log Segment") {
                Task {
                    if await viewModel.addWatchedRange(startText: rangeStartText, endText: rangeEndText) {
                        rangeStartText = rangeEndText
                        rangeEndText = ""
                        syncInputs()
                        await onMutated()
                    }
                }
            }
            .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
        }
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Lecture Notes (Autosaved)")
                    .font(.headline.weight(.semibold))
                Spacer()
                if let totalBlocks = viewModel.primaryNote?.blocks.count, totalBlocks > 0 {
                    Text("\(totalBlocks) blocks")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
            }

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Picker("Kind", selection: $newBlockKind) {
                        ForEach(NoteBlockKind.allCases, id: \.self) { kind in
                            Text(kind.displayName).tag(kind)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 110)

                    TextField("Timestamp (optional)", text: $newBlockTimestampText)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 150)

                    Spacer(minLength: 0)
                }

                HStack(spacing: 8) {
                    TextField("Add heading, bullet, checklist, or code snippet…", text: $newBlockText)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            addNoteBlockAction()
                        }

                    Button("Add") {
                        addNoteBlockAction()
                    }
                    .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
                    .disabled(newBlockText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            if let blocks = viewModel.primaryNote?.blocks, !blocks.isEmpty {
                VStack(spacing: 8) {
                    ForEach(blocks) { block in
                        noteBlockRow(block)
                    }
                }
            } else {
                Text("No notes yet. Drop timestamps like 01:24:30 so you can jump back later.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.vertical, 6)
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 16)
    }

    private func noteBlockRow(_ block: NoteBlockDTO) -> some View {
        let textBinding = Binding(
            get: { block.text },
            set: { newText in
                var updated = block
                updated.text = newText
                viewModel.scheduleBlockAutosave(updated)
            }
        )

        return HStack(spacing: 8) {
            if block.kind == .checklist {
                Button {
                    Task {
                        await viewModel.toggleChecklistBlock(block)
                        await onMutated()
                    }
                } label: {
                    Image(systemName: block.isChecked ? "checkmark.square.fill" : "square")
                        .foregroundStyle(block.isChecked ? palette.dialAccent : palette.secondaryInk)
                }
                .buttonStyle(.plain)
            } else if block.kind == .bullet {
                Text("•")
                    .fontWeight(.bold)
                    .foregroundStyle(palette.dialAccent)
            } else if block.kind == .heading {
                Image(systemName: "textformat.size.larger")
                    .font(.caption)
                    .foregroundStyle(palette.dialAccent)
            }

            TextField("Note", text: textBinding, axis: .vertical)
                .textFieldStyle(.plain)
                .font(noteFont(for: block.kind))

            if let ts = block.lectureTimestampSeconds,
               let jumpURL = YouTubeURLParser.resumeURL(
                   videoID: viewModel.lecture.videoID,
                   originalURL: viewModel.lecture.canonicalURL,
                   positionSeconds: ts
               ) {
                Button(LectureProgressCalculator.formatTimestamp(ts)) {
                    openURL(jumpURL)
                }
                .buttonStyle(.bordered)
                .font(.caption2.monospacedDigit())
            }

            Button(role: .destructive) {
                Task {
                    await viewModel.deleteBlock(id: block.id)
                    await onMutated()
                }
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
        }
        .padding(8)
        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var todosCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lecture Todos")
                .font(.headline.weight(.bold))

            HStack(spacing: 6) {
                TextField("New todo", text: $newTodoTitle)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        addTodoAction()
                    }
                Button("Add") {
                    addTodoAction()
                }
                .buttonStyle(.bordered)
                .disabled(newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if viewModel.tasks.isEmpty {
                Text("No todos attached to this lecture yet.")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            } else {
                ForEach(viewModel.tasks) { task in
                    HStack(spacing: 8) {
                        Button {
                            Task {
                                await viewModel.toggleTodo(taskID: task.id)
                                await onMutated()
                            }
                        } label: {
                            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(task.isCompleted ? palette.dialAccent : palette.secondaryInk)
                        }
                        .buttonStyle(.plain)

                        Text(task.title)
                            .font(.subheadline)
                            .strikethrough(task.isCompleted)
                            .lineLimit(2)

                        Spacer()

                        if task.linkedBoardID == nil {
                            Button {
                                promotingTask = task
                            } label: {
                                Image(systemName: "rectangle.badge.plus")
                            }
                            .buttonStyle(.borderless)
                            .help("Promote to Study Board")
                        }

                        Button(role: .destructive) {
                            Task {
                                await viewModel.deleteTodo(taskID: task.id)
                                await onMutated()
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(8)
                    .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 16)
    }

    private func noteFont(for kind: NoteBlockKind) -> Font {
        switch kind {
        case .heading: .headline.weight(.bold)
        case .code: .system(.body, design: .monospaced)
        default: .body
        }
    }

    private func syncInputs() {
        lastPositionText = LectureProgressCalculator.formatTimestamp(viewModel.lecture.lastPositionSeconds)
    }

    private func addNoteBlockAction() {
        let text = newBlockText
        let ts = newBlockTimestampText
        Task {
            if await viewModel.addNoteBlock(kind: newBlockKind, text: text, timestampText: ts) != nil {
                newBlockText = ""
                newBlockTimestampText = ""
                await onMutated()
            }
        }
    }

    private func addTodoAction() {
        let title = newTodoTitle
        Task {
            if await viewModel.addTodo(title: title) {
                newTodoTitle = ""
                await onMutated()
            }
        }
    }
}

private struct MacAddLectureSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: LecturesViewModel
    let onCreated: (LectureDTO) -> Void

    @State private var urlInput = ""
    @State private var titleInput = ""
    @State private var channelInput = ""
    @State private var durationMinutesInput = ""
    @State private var selectedSubjectID: UUID?
    @State private var priority: StudyPriority = .medium
    @State private var lookupResult: LecturesViewModel.MetadataLookupResult?
    @State private var isFetching = false

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    TextField("Paste YouTube URL", text: $urlInput)
                    Button(isFetching ? "Fetching…" : "Preview") {
                        Task { await lookup() }
                    }
                    .disabled(urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isFetching)
                }

                if let warning = lookupResult?.warningMessage {
                    Text(warning)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                TextField("Lecture Title", text: $titleInput)
                TextField("Channel Name", text: $channelInput)
                TextField("Total Duration (minutes, optional)", text: $durationMinutesInput)

                Picker("Subject", selection: $selectedSubjectID) {
                    Text("Unassigned").tag(Optional<UUID>.none)
                    ForEach(viewModel.subjects) { subject in
                        Text(subject.name).tag(Optional(subject.id))
                    }
                }

                Picker("Priority", selection: $priority) {
                    ForEach(StudyPriority.allCases, id: \.self) { level in
                        Text(level.displayName).tag(level)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add YouTube Lecture")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .disabled(titleInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .frame(width: 500, height: 390)
    }

    private func lookup() async {
        isFetching = true
        defer { isFetching = false }
        let result = await viewModel.lookupMetadata(for: urlInput)
        lookupResult = result
        if let meta = result.metadata {
            if titleInput.isEmpty { titleInput = meta.title }
            if channelInput.isEmpty { channelInput = meta.channelName }
        }
    }

    private func save() async {
        let minutes = Int(durationMinutesInput.trimmingCharacters(in: .whitespacesAndNewlines))
        let trimmedTitle = titleInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = CreateLectureInput(
            subjectID: selectedSubjectID,
            originalURL: urlInput.trimmingCharacters(in: .whitespacesAndNewlines),
            canonicalURL: lookupResult?.canonicalURL ?? "",
            videoID: lookupResult?.videoID ?? "",
            title: trimmedTitle.isEmpty ? (lookupResult?.metadata?.title ?? "Untitled Lecture") : trimmedTitle,
            channelName: channelInput.trimmingCharacters(in: .whitespacesAndNewlines),
            channelURL: lookupResult?.metadata?.channelURL ?? "",
            thumbnailURL: lookupResult?.metadata?.thumbnailURL ?? "",
            durationSeconds: minutes.map { $0 * 60 },
            priority: priority,
            metadataStatus: lookupResult?.metadata != nil ? .fetched : .manual,
            metadataFetchedAt: lookupResult?.metadata != nil ? Date() : nil,
            initialPositionSeconds: lookupResult?.initialTimestampSeconds ?? 0
        )
        if let created = await viewModel.createLecture(input) {
            onCreated(created)
            dismiss()
        }
    }
}

private struct MacEditLectureMetadataSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: LectureDetailViewModel
    let onSaved: () -> Void

    @State private var title: String
    @State private var channelName: String
    @State private var subjectID: UUID?
    @State private var priority: StudyPriority
    @State private var durationMinutesText: String
    @State private var seriesTitle: String

    init(viewModel: LectureDetailViewModel, onSaved: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onSaved = onSaved
        _title = State(initialValue: viewModel.lecture.title)
        _channelName = State(initialValue: viewModel.lecture.channelName)
        _subjectID = State(initialValue: viewModel.lecture.subjectID)
        _priority = State(initialValue: viewModel.lecture.priority)
        _durationMinutesText = State(initialValue: viewModel.lecture.durationSeconds.map { "\($0 / 60)" } ?? "")
        _seriesTitle = State(initialValue: viewModel.lecture.seriesTitle)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextField("Channel", text: $channelName)
                TextField("Series", text: $seriesTitle)
                TextField("Duration (minutes)", text: $durationMinutesText)
                Picker("Subject", selection: $subjectID) {
                    Text("Unassigned").tag(Optional<UUID>.none)
                    ForEach(viewModel.subjects) { subject in
                        Text(subject.name).tag(Optional(subject.id))
                    }
                }
                Picker("Priority", selection: $priority) {
                    ForEach(StudyPriority.allCases, id: \.self) { level in
                        Text(level.displayName).tag(level)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Edit Lecture")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let mins = Int(durationMinutesText.trimmingCharacters(in: .whitespacesAndNewlines))
                            let ok = await viewModel.updateLectureMetadata(
                                title: title,
                                channelName: channelName,
                                subjectID: subjectID,
                                priority: priority,
                                durationSeconds: mins.map { $0 * 60 },
                                seriesTitle: seriesTitle
                            )
                            if ok {
                                onSaved()
                                dismiss()
                            }
                        }
                    }
                }
            }
        }
        .frame(width: 440, height: 340)
    }
}

private struct MacPromoteLectureTodoSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: LectureDetailViewModel
    let task: StudyTaskDTO
    let onPromoted: () -> Void

    @State private var selectedBoardID: UUID?

    init(viewModel: LectureDetailViewModel, task: StudyTaskDTO, onPromoted: @escaping () -> Void) {
        self.viewModel = viewModel
        self.task = task
        self.onPromoted = onPromoted
        _selectedBoardID = State(initialValue: viewModel.boards.first?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(task.title)
                    .font(.headline)
                Picker("Target Board", selection: $selectedBoardID) {
                    ForEach(viewModel.boards) { board in
                        Text(board.title).tag(Optional(board.id))
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Promote Todo to Board")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Promote") {
                        guard let boardID = selectedBoardID else { return }
                        Task {
                            if await viewModel.promoteTodoToBoard(taskID: task.id, boardID: boardID) != nil {
                                onPromoted()
                                dismiss()
                            }
                        }
                    }
                    .disabled(selectedBoardID == nil)
                }
            }
        }
        .frame(width: 380, height: 220)
    }
}
