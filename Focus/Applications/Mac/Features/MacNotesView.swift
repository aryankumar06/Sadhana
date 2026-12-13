import FocusCore
import SwiftUI

/// Apple Notes-inspired responsive Mac study notes workspace.
/// Connects standalone study notes and lecture notes in one clean searchable master-detail surface.
struct MacNotesView: View {
    @Bindable var viewModel: MacNotesViewModel
    let onDidMutateNote: @MainActor () async -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var selectedNoteID: UUID?
    @FocusState private var focusedBlockID: UUID?

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    private var selectedNote: NoteDTO? {
        guard let selectedNoteID else { return nil }
        return viewModel.notes.first(where: { $0.id == selectedNoteID })
    }

    var body: some View {
        HSplitView {
            notesListColumn
                .frame(minWidth: 230, idealWidth: 270, maxWidth: 330)

            notesEditorColumn
                .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await viewModel.load()
            if selectedNoteID == nil {
                selectedNoteID = viewModel.filteredNotes.first?.id
            }
        }
        .onDisappear {
            Task { await viewModel.flushPendingSaves() }
        }
    }

    // MARK: - Left Apple Notes List Column

    private var notesListColumn: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Text("Notes")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)

                    Spacer()

                    Button {
                        Task {
                            if let created = await viewModel.createNote() {
                                selectedNoteID = created.id
                                if let firstBlock = created.blocks.first {
                                    focusedBlockID = firstBlock.id
                                }
                                await onDidMutateNote()
                            }
                        }
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.body.weight(.medium))
                    }
                    .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
                    .keyboardShortcut("n", modifiers: .command)
                    .help("New Note (⌘N)")
                }

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                    TextField("Search notes", text: $viewModel.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.subheadline)
                    if !viewModel.searchQuery.isEmpty {
                        Button {
                            viewModel.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                if !viewModel.subjects.isEmpty {
                    Picker("Subject Filter", selection: $viewModel.selectedSubjectID) {
                        Text("All Subjects").tag(Optional<UUID>.none)
                        ForEach(viewModel.subjects) { subject in
                            Text(subject.name).tag(Optional(subject.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()

            if viewModel.filteredNotes.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "note.text")
                        .font(.title2)
                        .foregroundStyle(palette.secondaryInk)
                    Text(viewModel.notes.isEmpty ? "No Notes Yet" : "No Matching Notes")
                        .font(.headline)
                        .foregroundStyle(palette.primaryInk)
                    Text("Create clean study notes for OS, DBMS, DSA patterns, or lecture summaries.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)

                    Button("New Note") {
                        Task {
                            if let created = await viewModel.createNote() {
                                selectedNoteID = created.id
                                await onDidMutateNote()
                            }
                        }
                    }
                    .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(selection: $selectedNoteID) {
                    if !viewModel.pinnedNotes.isEmpty {
                        Section("Pinned") {
                            ForEach(viewModel.pinnedNotes) { note in
                                noteListRow(note)
                            }
                        }
                    }

                    Section(viewModel.pinnedNotes.isEmpty ? "All Notes" : "Notes") {
                        ForEach(viewModel.unpinnedNotes) { note in
                            noteListRow(note)
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .background(palette.cardSurface.opacity(0.45))
    }

    private func noteListRow(_ note: NoteDTO) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if note.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(palette.dialAccent)
                }
                Text(note.title.isEmpty ? "Untitled Note" : note.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
            }

            HStack(spacing: 6) {
                Text(note.metadata.updatedAt.formatted(date: .abbreviated, time: .omitted))
                    .foregroundStyle(palette.secondaryInk)
                Text(note.previewText.isEmpty ? "No additional text" : note.previewText)
                    .foregroundStyle(palette.secondaryInk.opacity(0.85))
                    .lineLimit(1)
            }
            .font(.caption)

            if let subjectName = viewModel.subjectName(for: note.subjectID) {
                Text(subjectName)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(palette.dialAccent)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
        .tag(note.id)
        .contextMenu {
            Button(note.isPinned ? "Unpin Note" : "Pin Note") {
                Task {
                    await viewModel.togglePin(noteID: note.id)
                    await onDidMutateNote()
                }
            }
            Button("Delete Note", role: .destructive) {
                let id = note.id
                if selectedNoteID == id {
                    selectedNoteID = nil
                }
                Task {
                    await viewModel.deleteNote(id: id)
                    await onDidMutateNote()
                }
            }
        }
    }

    // MARK: - Right Apple Notes Writing Canvas

    @ViewBuilder
    private var notesEditorColumn: some View {
        if let note = selectedNote {
            MacNoteEditorCanvas(
                note: note,
                viewModel: viewModel,
                palette: palette,
                focusedBlockID: $focusedBlockID,
                onDelete: {
                    let id = note.id
                    selectedNoteID = viewModel.filteredNotes.first(where: { $0.id != id })?.id
                    Task {
                        await viewModel.deleteNote(id: id)
                        await onDidMutateNote()
                    }
                },
                onDidMutateNote: onDidMutateNote
            )
            .id(note.id)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "note.text")
                    .font(.system(size: 38))
                    .foregroundStyle(palette.secondaryInk.opacity(0.65))
                Text("Select or Create a Note")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text("Everything saves locally and syncs across devices when CloudKit is signed.")
                    .font(.subheadline)
                    .foregroundStyle(palette.secondaryInk)
                    .multilineTextAlignment(.center)
                Button {
                    Task {
                        if let created = await viewModel.createNote() {
                            selectedNoteID = created.id
                            await onDidMutateNote()
                        }
                    }
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
                .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct MacNoteEditorCanvas: View {
    let note: NoteDTO
    @Bindable var viewModel: MacNotesViewModel
    let palette: FocusThemePalette
    var focusedBlockID: FocusState<UUID?>.Binding
    let onDelete: () -> Void
    let onDidMutateNote: @MainActor () async -> Void

    @Environment(\.openURL) private var openURL

    @State private var titleText: String
    @State private var newTimestampText = ""

    init(
        note: NoteDTO,
        viewModel: MacNotesViewModel,
        palette: FocusThemePalette,
        focusedBlockID: FocusState<UUID?>.Binding,
        onDelete: @escaping () -> Void,
        onDidMutateNote: @escaping @MainActor () async -> Void
    ) {
        self.note = note
        self.viewModel = viewModel
        self.palette = palette
        self.focusedBlockID = focusedBlockID
        self.onDelete = onDelete
        self.onDidMutateNote = onDidMutateNote
        _titleText = State(initialValue: note.title)
    }

    var body: some View {
        VStack(spacing: 0) {
            editorTopMetaBar
            Divider()
            formattingToolbar
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(note.metadata.updatedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)

                    if let lecture = viewModel.lecture(for: note.lectureID) {
                        HStack(spacing: 8) {
                            Image(systemName: "play.rectangle.fill")
                                .foregroundStyle(palette.dialAccent)
                            Text("Lecture: \(lecture.title)")
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                            Spacer()
                            if let url = lecture.resumeURL {
                                Button("Open Lecture") {
                                    openURL(url)
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    TextField("Note Title", text: $titleText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(palette.primaryInk)
                        .onChange(of: titleText) { _, newValue in
                            viewModel.scheduleTitleAutosave(noteID: note.id, newTitle: newValue)
                        }

                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(note.blocks) { block in
                            canvasBlockRow(block)
                        }

                        Button {
                            appendBlock(kind: .paragraph)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text("Continue writing…")
                            }
                            .font(.subheadline)
                            .foregroundStyle(palette.secondaryInk.opacity(0.75))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(.horizontal, 36)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .background(palette.canvasBackground)
    }

    private var editorTopMetaBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                subjectMenuPicker
                Spacer()
                editorActionButtons
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    subjectMenuPicker
                    Spacer()
                    editorActionButtons
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private var subjectMenuPicker: some View {
        HStack(spacing: 6) {
            Image(systemName: "folder")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
            Picker("Subject", selection: Binding(
                get: { note.subjectID },
                set: { newSubjectID in
                    Task {
                        await viewModel.assignSubject(noteID: note.id, subjectID: newSubjectID)
                        await onDidMutateNote()
                    }
                }
            )) {
                Text("General Note").tag(Optional<UUID>.none)
                ForEach(viewModel.subjects) { subject in
                    Text(subject.name).tag(Optional(subject.id))
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
    }

    private var editorActionButtons: some View {
        HStack(spacing: 8) {
            Button {
                Task {
                    await viewModel.togglePin(noteID: note.id)
                    await onDidMutateNote()
                }
            } label: {
                Image(systemName: note.isPinned ? "pin.fill" : "pin")
                    .foregroundStyle(note.isPinned ? palette.dialAccent : palette.primaryInk)
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
            .help(note.isPinned ? "Unpin Note" : "Pin Note")

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
            .help("Delete Note")
        }
    }

    private var formattingToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                formatChip(title: "Title", systemImage: "textformat.size.larger", kind: .heading)
                formatChip(title: "Body", systemImage: "text.alignleft", kind: .paragraph)
                formatChip(title: "Bullet", systemImage: "list.bullet", kind: .bullet)
                formatChip(title: "Checklist", systemImage: "checklist", kind: .checklist)
                formatChip(title: "Code", systemImage: "chevron.left.forwardslash.chevron.right", kind: .code)

                if note.lectureID != nil {
                    Divider().frame(height: 18)
                    TextField("MM:SS", text: $newTimestampText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 72)
                    Button("+ Timestamp") {
                        let secs = LectureProgressCalculator.parseTimestamp(newTimestampText)
                        newTimestampText = ""
                        appendBlock(kind: .bullet, timestampSeconds: secs)
                    }
                    .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
                    .disabled(LectureProgressCalculator.parseTimestamp(newTimestampText) == nil)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
        }
        .background(palette.cardSurface.opacity(0.6))
    }

    private func formatChip(title: String, systemImage: String, kind: NoteBlockKind) -> some View {
        Button {
            appendBlock(kind: kind)
        } label: {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.medium))
        }
        .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
    }

    private func canvasBlockRow(_ block: NoteBlockDTO) -> some View {
        let textBinding = Binding(
            get: { block.text },
            set: { newValue in
                var updated = block
                updated.text = newValue
                viewModel.scheduleBlockAutosave(updated)
            }
        )

        return HStack(alignment: .top, spacing: 10) {
            leadingMarker(for: block)
                .padding(.top, block.kind == .heading ? 5 : 3)

            TextField(placeholder(for: block.kind), text: textBinding, axis: .vertical)
                .textFieldStyle(.plain)
                .font(font(for: block.kind))
                .lineSpacing(4)
                .strikethrough(block.kind == .checklist && block.isChecked)
                .foregroundStyle(
                    block.kind == .checklist && block.isChecked
                        ? palette.secondaryInk
                        : palette.primaryInk
                )
                .focused(focusedBlockID, equals: block.id)
                .padding(block.kind == .code ? 10 : 2)
                .background(
                    block.kind == .code ? palette.elevatedSurface : Color.clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .onSubmit {
                    appendBlock(kind: block.kind == .checklist ? .checklist : (block.kind == .bullet ? .bullet : .paragraph))
                }

            if let ts = block.lectureTimestampSeconds,
               let lecture = viewModel.lecture(for: note.lectureID),
               let url = YouTubeURLParser.resumeURL(
                   videoID: lecture.videoID,
                   originalURL: lecture.canonicalURL,
                   positionSeconds: ts
               ) {
                Button(LectureProgressCalculator.formatTimestamp(ts)) {
                    openURL(url)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .font(.caption2.monospacedDigit())
            }

            if note.blocks.count > 1 {
                Button {
                    Task {
                        await viewModel.deleteBlock(id: block.id, noteID: note.id)
                        await onDidMutateNote()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk.opacity(0.6))
                }
                .buttonStyle(.plain)
                .padding(.top, 5)
            }
        }
        .padding(.leading, CGFloat(block.indentLevel) * 18)
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func leadingMarker(for block: NoteBlockDTO) -> some View {
        switch block.kind {
        case .checklist:
            Button {
                var updated = block
                updated.isChecked.toggle()
                Task {
                    await viewModel.updateBlockImmediately(updated)
                    await onDidMutateNote()
                }
            } label: {
                Image(systemName: block.isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(block.isChecked ? palette.dialAccent : palette.secondaryInk)
            }
            .buttonStyle(.plain)
        case .bullet:
            Circle()
                .fill(palette.dialAccent)
                .frame(width: 5, height: 5)
                .padding(.top, 6)
                .padding(.horizontal, 4)
        case .heading:
            Text("H")
                .font(.caption2.weight(.bold))
                .foregroundStyle(palette.secondaryInk)
                .frame(width: 14)
        case .code:
            Image(systemName: "curlybraces")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
                .padding(.top, 8)
        case .paragraph:
            EmptyView()
        }
    }

    private func placeholder(for kind: NoteBlockKind) -> String {
        switch kind {
        case .heading: "Heading"
        case .bullet: "List item"
        case .checklist: "To-do item"
        case .code: "Code snippet…"
        case .paragraph: "Write a note…"
        }
    }

    private func font(for kind: NoteBlockKind) -> Font {
        switch kind {
        case .heading: .system(size: 17, weight: .bold)
        case .code: .system(size: 13, design: .monospaced)
        default: .system(size: 14)
        }
    }

    private func appendBlock(kind: NoteBlockKind, timestampSeconds: Int? = nil) {
        Task {
            if let created = await viewModel.addBlock(to: note.id, kind: kind, timestampSeconds: timestampSeconds) {
                focusedBlockID.wrappedValue = created.id
                await onDidMutateNote()
            }
        }
    }
}
