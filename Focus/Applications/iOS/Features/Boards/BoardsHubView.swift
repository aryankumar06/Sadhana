import FocusCore
import SwiftUI

struct BoardsHubView: View {
    @Bindable var viewModel: BoardsHubViewModel

    @State private var isCreateSheetPresented = false
    @State private var newBoardTitle = ""
    @State private var newBoardSubjectID: UUID?
    @State private var newBoardDefaultView: BoardViewMode = .kanban

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            if viewModel.boards.isEmpty && !viewModel.isLoading {
                Section {
                    ContentUnavailableView {
                        Label("No Study Boards", systemImage: "rectangle.3.group")
                    } description: {
                        Text("Create a Kanban or List board to organize study items and tasks.")
                    } actions: {
                        Button("New Board") {
                            prepareAndPresentCreateSheet()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                Section(viewModel.scopedSubject == nil ? "Study Boards" : "Boards") {
                    ForEach(viewModel.boards) { board in
                        NavigationLink {
                            BoardDetailView(viewModel: viewModel.makeBoardDetailViewModel(for: board))
                        } label: {
                            boardRow(board)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button("Delete", role: .destructive) {
                                Task { await viewModel.deleteBoard(id: board.id) }
                            }
                        }
                    }
                }
            }

            if viewModel.scopedSubject == nil && !viewModel.availablePresetTitles.isEmpty {
                Section("Quick Add Boards") {
                    ForEach(viewModel.availablePresetTitles, id: \.self) { title in
                        Button {
                            Task {
                                _ = await viewModel.createBoard(title: title, subjectID: nil, defaultView: .kanban)
                            }
                        } label: {
                            Label(title, systemImage: "plus.circle")
                        }
                    }
                }
            }
        }
        .focusWarmListCanvas()
        .navigationTitle(viewModel.scopedSubject?.name ?? "Boards")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    prepareAndPresentCreateSheet()
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load()
        }
        .sheet(isPresented: $isCreateSheetPresented) {
            createBoardSheet
        }
    }

    private func boardRow(_ board: StudyBoardDTO) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(board.title)
                .font(.headline)

            HStack(spacing: 8) {
                if viewModel.scopedSubject == nil, let subjectName = viewModel.subjectName(for: board) {
                    Text(subjectName)
                    Text("·")
                }
                Text(board.defaultView.displayName)
                Text("·")
                Text(viewModel.cardSummary(for: board.id))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var createBoardSheet: some View {
        NavigationStack {
            Form {
                Section("Board") {
                    TextField("Board Title", text: $newBoardTitle)

                    if viewModel.scopedSubject == nil {
                        Picker("Subject", selection: $newBoardSubjectID) {
                            Text("No Subject").tag(UUID?.none)
                            ForEach(viewModel.subjects) { subject in
                                Text(subject.name).tag(UUID?.some(subject.id))
                            }
                        }
                    }

                    Picker("Default View", selection: $newBoardDefaultView) {
                        ForEach(BoardViewMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                }
            }
            .navigationTitle("New Board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isCreateSheetPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task {
                            let created = await viewModel.createBoard(
                                title: newBoardTitle,
                                subjectID: newBoardSubjectID,
                                defaultView: newBoardDefaultView
                            )
                            if created != nil {
                                isCreateSheetPresented = false
                            }
                        }
                    }
                    .disabled(newBoardTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func prepareAndPresentCreateSheet() {
        newBoardTitle = ""
        newBoardSubjectID = viewModel.scopedSubject?.id
        newBoardDefaultView = .kanban
        isCreateSheetPresented = true
    }
}
