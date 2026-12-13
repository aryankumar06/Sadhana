import FocusCore
import SwiftUI

struct BoardDetailView: View {
    @Bindable var viewModel: BoardDetailViewModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var cardComposerContext: CardComposerContext?
    @State private var isAddColumnPresented = false
    @State private var newColumnTitle = ""
    @State private var renamingColumn: BoardColumnDTO?
    @State private var renameColumnTitle = ""

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    private struct CardComposerContext: Identifiable {
        let id = UUID()
        let initialColumnID: UUID?
        let editingItem: StudyItemDTO?
    }

    var body: some View {
        VStack(spacing: 0) {
            headerControls

            if let errorMessage = viewModel.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, 6)
            }

            if viewModel.viewMode == .kanban {
                kanbanContent
            } else {
                listContent
            }
        }
        .navigationTitle(viewModel.board.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $viewModel.filter.searchQuery,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search cards, tags, subtasks"
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    filterMenu
                    Button {
                        cardComposerContext = CardComposerContext(
                            initialColumnID: viewModel.columns.first?.id,
                            editingItem: nil
                        )
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .task {
            await viewModel.load()
        }
        .sheet(item: $cardComposerContext) { context in
            StudyItemEditorSheet(
                viewModel: viewModel,
                initialColumnID: context.initialColumnID,
                editingItem: context.editingItem
            )
        }
        .alert("New Column", isPresented: $isAddColumnPresented) {
            TextField("Column title", text: $newColumnTitle)
            Button("Cancel", role: .cancel) { newColumnTitle = "" }
            Button("Add") {
                let title = newColumnTitle
                newColumnTitle = ""
                Task { _ = await viewModel.createColumn(title: title) }
            }
        }
        .alert("Rename Column", isPresented: Binding(
            get: { renamingColumn != nil },
            set: { if !$0 { renamingColumn = nil } }
        )) {
            TextField("Column title", text: $renameColumnTitle)
            Button("Cancel", role: .cancel) { renamingColumn = nil }
            Button("Save") {
                guard let column = renamingColumn else { return }
                let title = renameColumnTitle
                renamingColumn = nil
                Task { _ = await viewModel.renameColumn(id: column.id, title: title) }
            }
        }
    }

    // MARK: - Header & Filters

    private var headerControls: some View {
        VStack(spacing: 8) {
            HStack {
                Picker("View", selection: Binding(
                    get: { viewModel.viewMode },
                    set: { mode in
                        Task { await viewModel.updateViewMode(mode) }
                    }
                )) {
                    ForEach(BoardViewMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Spacer(minLength: 12)

                Text("\(viewModel.completedItemCount)/\(viewModel.totalItemCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            if viewModel.filter.isFilteringActive {
                HStack {
                    Text("\(viewModel.filteredItems.count) shown")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if viewModel.filter.sortByPriority {
                        Text("· Sorted by priority")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Clear Filters") {
                        viewModel.clearFilters()
                    }
                    .font(.caption)
                }
                .padding(.horizontal)
            }
        }
        .padding(.bottom, 6)
    }

    private var filterMenu: some View {
        Menu {
            Menu("Completion") {
                ForEach(CompletionFilter.allCases, id: \.self) { option in
                    Button {
                        viewModel.filter.completion = option
                    } label: {
                        if viewModel.filter.completion == option {
                            Label(option.displayName, systemImage: "checkmark")
                        } else {
                            Text(option.displayName)
                        }
                    }
                }
            }

            Menu("Priority") {
                Button {
                    viewModel.filter.priority = nil
                } label: {
                    if viewModel.filter.priority == nil {
                        Label("All Priorities", systemImage: "checkmark")
                    } else {
                        Text("All Priorities")
                    }
                }
                ForEach(StudyPriority.allCases.reversed(), id: \.self) { level in
                    Button {
                        viewModel.filter.priority = level
                    } label: {
                        if viewModel.filter.priority == level {
                            Label(level.displayName, systemImage: "checkmark")
                        } else {
                            Text(level.displayName)
                        }
                    }
                }
            }

            Menu("Column") {
                Button {
                    viewModel.filter.columnID = nil
                } label: {
                    if viewModel.filter.columnID == nil {
                        Label("All Columns", systemImage: "checkmark")
                    } else {
                        Text("All Columns")
                    }
                }
                ForEach(viewModel.columns) { column in
                    Button {
                        viewModel.filter.columnID = column.id
                    } label: {
                        if viewModel.filter.columnID == column.id {
                            Label(column.title, systemImage: "checkmark")
                        } else {
                            Text(column.title)
                        }
                    }
                }
            }

            if !viewModel.subjects.isEmpty {
                Menu("Subject") {
                    Button {
                        viewModel.filter.subjectID = nil
                    } label: {
                        if viewModel.filter.subjectID == nil {
                            Label("All Subjects", systemImage: "checkmark")
                        } else {
                            Text("All Subjects")
                        }
                    }
                    ForEach(viewModel.subjects) { subject in
                        Button {
                            viewModel.filter.subjectID = subject.id
                        } label: {
                            if viewModel.filter.subjectID == subject.id {
                                Label(subject.name, systemImage: "checkmark")
                            } else {
                                Text(subject.name)
                            }
                        }
                    }
                }
            }

            Divider()

            Toggle("Sort by Priority", isOn: $viewModel.filter.sortByPriority)

            if viewModel.filter.isFilteringActive {
                Button("Clear Filters", role: .destructive) {
                    viewModel.clearFilters()
                }
            }
        } label: {
            Image(systemName: viewModel.filter.isFilteringActive
                ? "line.3.horizontal.decrease.circle.fill"
                : "line.3.horizontal.decrease.circle")
        }
    }

    // MARK: - Kanban View

    private var kanbanContent: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(viewModel.columns) { column in
                    kanbanColumnView(column: column, items: viewModel.items(in: column.id))
                }

                if !viewModel.inboxItems.isEmpty {
                    kanbanUnassignedColumnView(items: viewModel.inboxItems)
                }

                addColumnButton
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .background(palette.canvasBackground)
    }

    private func kanbanColumnView(column: BoardColumnDTO, items: [StudyItemDTO]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(column.title)
                    .font(.headline)
                    .foregroundStyle(palette.primaryInk)
                Text("\(items.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
                Button {
                    cardComposerContext = CardComposerContext(initialColumnID: column.id, editingItem: nil)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)

                Menu {
                    Button("Rename Column") {
                        renameColumnTitle = column.title
                        renamingColumn = column
                    }
                    if !column.isDoneColumn {
                        Button("Delete Column", role: .destructive) {
                            Task { await viewModel.deleteColumn(id: column.id) }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)

            ScrollView(.vertical) {
                LazyVStack(spacing: 8) {
                    if items.isEmpty {
                        Text("No cards")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                    } else {
                        ForEach(items) { item in
                            kanbanCardRow(item)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
        }
        .frame(width: 296)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(palette.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 0.7)
        )
    }

    private func kanbanUnassignedColumnView(items: [StudyItemDTO]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Unassigned")
                    .font(.headline)
                    .foregroundStyle(palette.primaryInk)
                Text("\(items.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(palette.secondaryInk)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)

            ScrollView(.vertical) {
                LazyVStack(spacing: 8) {
                    ForEach(items) { item in
                        kanbanCardRow(item)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
        }
        .frame(width: 296)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(palette.elevatedSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 0.7)
        )
    }

    private func kanbanCardRow(_ item: StudyItemDTO) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Button {
                    Task { await viewModel.toggleCompletion(for: item) }
                } label: {
                    Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(item.isCompleted ? .green : .secondary)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.subheadline.weight(.medium))
                        .strikethrough(item.isCompleted)
                        .foregroundStyle(item.isCompleted ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !item.details.isEmpty {
                        Text(item.details)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    cardMetadataLine(item)
                }

                Menu {
                    Button("Edit Card") {
                        cardComposerContext = CardComposerContext(initialColumnID: item.columnID, editingItem: item)
                    }
                    Menu("Move to Column") {
                        ForEach(viewModel.columns) { column in
                            Button {
                                Task { await viewModel.moveCard(itemID: item.id, toColumnID: column.id) }
                            } label: {
                                if item.columnID == column.id {
                                    Label(column.title, systemImage: "checkmark")
                                } else {
                                    Text(column.title)
                                }
                            }
                        }
                    }
                    Divider()
                    Button("Delete Card", role: .destructive) {
                        Task { await viewModel.deleteCard(itemID: item.id) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .padding(4)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(12)
        .background(palette.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 0.65)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            cardComposerContext = CardComposerContext(initialColumnID: item.columnID, editingItem: item)
        }
    }

    private var addColumnButton: some View {
        Button {
            newColumnTitle = ""
            isAddColumnPresented = true
        } label: {
            Label("Add Column", systemImage: "plus")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.primaryInk)
                .frame(width: 180, height: 48)
                .background(palette.elevatedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(palette.cardBorder, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - List View

    private var listContent: some View {
        List {
            if viewModel.filteredItems.isEmpty && !viewModel.isLoading {
                ContentUnavailableView {
                    Label("No Matching Cards", systemImage: "checklist")
                } description: {
                    Text(viewModel.filter.isFilteringActive
                         ? "Try clearing filters or changing your search."
                         : "Tap + to add your first study card.")
                }
            } else if viewModel.filter.sortByPriority {
                Section("Sorted by Priority") {
                    ForEach(viewModel.filteredItems) { item in
                        listRow(item, showColumn: true)
                    }
                }
            } else {
                ForEach(viewModel.columns) { column in
                    let columnItems = viewModel.items(in: column.id)
                    if !columnItems.isEmpty || !viewModel.filter.isFilteringActive {
                        Section {
                            if columnItems.isEmpty {
                                Text("No cards")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(columnItems) { item in
                                    listRow(item, showColumn: false)
                                }
                            }
                        } header: {
                            HStack {
                                Text(column.title)
                                Spacer()
                                Text("\(columnItems.count)")
                                    .font(.caption.monospacedDigit())
                            }
                        }
                    }
                }

                if !viewModel.inboxItems.isEmpty {
                    Section("Unassigned") {
                        ForEach(viewModel.inboxItems) { item in
                            listRow(item, showColumn: false)
                        }
                    }
                }
            }
        }
        .focusWarmListCanvas()
        .refreshable {
            await viewModel.load()
        }
    }

    private func listRow(_ item: StudyItemDTO, showColumn: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                Task { await viewModel.toggleCompletion(for: item) }
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.isCompleted ? .green : .secondary)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.body)
                    .strikethrough(item.isCompleted)
                    .foregroundStyle(item.isCompleted ? .secondary : .primary)

                if showColumn {
                    Text(viewModel.columnTitle(for: item.columnID))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                cardMetadataLine(item)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                cardComposerContext = CardComposerContext(initialColumnID: item.columnID, editingItem: item)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Delete", role: .destructive) {
                Task { await viewModel.deleteCard(itemID: item.id) }
            }
        }
    }

    @ViewBuilder
    private func cardMetadataLine(_ item: StudyItemDTO) -> some View {
        let parts = metadataParts(for: item)
        if !parts.isEmpty {
            Text(parts.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private func metadataParts(for item: StudyItemDTO) -> [String] {
        var parts: [String] = []
        if item.priority != .none {
            parts.append(item.priority.displayName)
        }
        if item.kind != .general {
            parts.append(item.kind.displayName)
        }
        if let subjectName = viewModel.subjectName(for: item.subjectID) {
            parts.append(subjectName)
        }
        if let dueDate = item.dueDate {
            parts.append(dueDate.formatted(date: .abbreviated, time: .omitted))
        }
        if item.plannedMinutes > 0 {
            parts.append("\(item.plannedMinutes)m")
        }
        if !item.subtasks.isEmpty {
            let done = item.subtasks.filter(\.isCompleted).count
            parts.append("\(done)/\(item.subtasks.count) subtasks")
        }
        if !item.tags.isEmpty {
            parts.append(item.tags.map { "#\($0)" }.joined(separator: " "))
        }
        return parts
    }
}
