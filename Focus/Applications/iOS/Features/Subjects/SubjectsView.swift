import FocusCore
import SwiftUI

struct SubjectsView: View {
    @Bindable var viewModel: SubjectsViewModel

    @State private var isCreatingSubject = false
    @State private var editingSubject: SubjectDTO?

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            if viewModel.summaries.isEmpty && !viewModel.isLoading {
                Section {
                    ContentUnavailableView {
                        Label("No Subjects Yet", systemImage: "books.vertical")
                    } description: {
                        Text("Create a computer science subject or add one from the common courses below.")
                    } actions: {
                        Button("New Subject") {
                            isCreatingSubject = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                Section("Subjects") {
                    ForEach(viewModel.summaries) { summary in
                        NavigationLink {
                            BoardsHubView(viewModel: viewModel.makeBoardsHubViewModel(for: summary.subject))
                        } label: {
                            subjectRow(summary)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button("Delete", role: .destructive) {
                                Task { await viewModel.deleteSubject(id: summary.id) }
                            }
                            Button(summary.subject.isArchived ? "Unarchive" : "Archive") {
                                Task { await viewModel.toggleArchived(summary.subject) }
                            }
                            .tint(.orange)
                            Button("Edit") {
                                editingSubject = summary.subject
                            }
                            .tint(.blue)
                        }
                    }
                }
            }

            if !viewModel.availablePresets.isEmpty {
                Section("Quick Add CS Subjects") {
                    ForEach(viewModel.availablePresets, id: \.name) { preset in
                        Button {
                            Task {
                                await viewModel.createPresetSubject(
                                    name: preset.name,
                                    symbolName: preset.symbol,
                                    colorToken: preset.color
                                )
                            }
                        } label: {
                            Label(preset.name, systemImage: "plus.circle")
                        }
                    }
                }
            }
        }
        .focusWarmListCanvas()
        .navigationTitle("Subjects")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Toggle("Show Archived", isOn: Binding(
                        get: { viewModel.showArchived },
                        set: { newValue in
                            Task { await viewModel.setShowArchived(newValue) }
                        }
                    ))
                } label: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isCreatingSubject = true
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
        .sheet(isPresented: $isCreatingSubject) {
            SubjectEditorSheet { input, _ in
                await viewModel.createSubject(input)
            }
        }
        .sheet(item: $editingSubject) { subject in
            SubjectEditorSheet(existingSubject: subject) { _, updated in
                guard let updated else { return false }
                return await viewModel.updateSubject(updated)
            }
        }
    }

    private func subjectRow(_ summary: SubjectSummary) -> some View {
        HStack(spacing: 12) {
            Image(systemName: summary.subject.symbolName)
                .foregroundStyle(SubjectVisualStyle.color(for: summary.subject.colorToken))
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(summary.subject.name)
                        .font(.headline)
                    if summary.subject.isArchived {
                        Text("Archived")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if !summary.subject.details.isEmpty {
                    Text(summary.subject.details)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 10) {
                    Text("\(summary.boardCount) board\(summary.boardCount == 1 ? "" : "s")")
                    Text("·")
                    Text("\(summary.completedTaskCount)/\(summary.totalTaskCount) tasks")
                    if summary.subject.priority != .none {
                        Text("·")
                        Text(summary.subject.priority.displayName)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if summary.totalTaskCount > 0 {
                    ProgressView(value: summary.completionFraction)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
