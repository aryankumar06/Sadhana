import FocusCore
import SwiftUI

struct LecturesListView: View {
    @Bindable var viewModel: LecturesViewModel
    @Environment(\.openURL) private var openURL

    @State private var isAddSheetPresented = false

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            if viewModel.filteredLectures.isEmpty && !viewModel.isLoading {
                Section {
                    ContentUnavailableView {
                        Label("No Lectures Yet", systemImage: "play.rectangle")
                    } description: {
                        Text("Paste a YouTube lecture URL to create a structured lecture card with progress, notes, and todos.")
                    } actions: {
                        Button("Add Lecture") {
                            isAddSheetPresented = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                Section {
                    ForEach(viewModel.filteredLectures) { lecture in
                        NavigationLink {
                            LectureDetailView(viewModel: viewModel.makeDetailViewModel(for: lecture))
                        } label: {
                            lectureRow(lecture)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button("Delete", role: .destructive) {
                                Task { await viewModel.deleteLecture(id: lecture.id) }
                            }
                            if let resumeURL = lecture.resumeURL {
                                Button(lecture.lastPositionSeconds > 0 ? "Continue" : "Open") {
                                    openURL(resumeURL)
                                }
                                .tint(.blue)
                            }
                        }
                    }
                }
            }
        }
        .focusWarmListCanvas()
        .navigationTitle("Lectures")
        .searchable(text: $viewModel.searchQuery, prompt: "Search lectures or channels")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                subjectFilterMenu
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isAddSheetPresented = true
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
        .sheet(isPresented: $isAddSheetPresented) {
            AddLectureSheet(viewModel: viewModel)
        }
    }

    private var subjectFilterMenu: some View {
        Menu {
            Button {
                viewModel.selectedSubjectID = nil
            } label: {
                if viewModel.selectedSubjectID == nil {
                    Label("All Subjects", systemImage: "checkmark")
                } else {
                    Text("All Subjects")
                }
            }
            ForEach(viewModel.subjects) { subject in
                Button {
                    viewModel.selectedSubjectID = subject.id
                } label: {
                    if viewModel.selectedSubjectID == subject.id {
                        Label(subject.name, systemImage: "checkmark")
                    } else {
                        Text(subject.name)
                    }
                }
            }
        } label: {
            Image(systemName: viewModel.selectedSubjectID == nil
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill")
        }
    }

    private func lectureRow(_ lecture: LectureDTO) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CachedThumbnailView(
                videoID: lecture.videoID,
                thumbnailURL: lecture.thumbnailURL,
                cache: viewModel.thumbnailCache
            )
            .frame(width: 96, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(lecture.title)
                    .font(.headline)
                    .lineLimit(2)

                if !lecture.channelName.isEmpty {
                    Text(lecture.channelName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    if let subjectName = viewModel.subjectName(for: lecture.subjectID) {
                        Text(subjectName)
                        Text("·")
                    }
                    Text(lecture.priority.displayName)
                    if lecture.lastPositionSeconds > 0 {
                        Text("·")
                        Text("At \(LectureProgressCalculator.formatTimestamp(lecture.lastPositionSeconds))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if let fraction = lecture.completionFraction, let total = lecture.durationSeconds {
                    ProgressView(value: fraction)
                    Text("\(LectureProgressCalculator.formatDurationSummary(lecture.watchedSeconds)) / \(LectureProgressCalculator.formatDurationSummary(total))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else if lecture.watchedSeconds > 0 {
                    Text("Watched: \(LectureProgressCalculator.formatDurationSummary(lecture.watchedSeconds))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
