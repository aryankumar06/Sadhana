import FocusCore
import SwiftUI

struct AddLectureSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable var viewModel: LecturesViewModel

    @State private var urlText = ""
    @State private var title = ""
    @State private var channelName = ""
    @State private var channelURL = ""
    @State private var thumbnailURL = ""
    @State private var videoID = ""
    @State private var canonicalURL = ""
    @State private var initialPositionSeconds = 0
    @State private var selectedSubjectID: UUID?
    @State private var priority: StudyPriority = .high
    @State private var durationHoursText = ""
    @State private var durationMinutesText = ""
    @State private var seriesTitle = ""
    @State private var metadataStatus: LectureMetadataStatus = .manual
    @State private var metadataFetchedAt: Date?
    @State private var lookupWarning: String?
    @State private var isFetchingMetadata = false
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Paste YouTube lecture URL", text: $urlText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)

                    Button {
                        Task { await fetchPreview() }
                    } label: {
                        HStack {
                            Text(isFetchingMetadata ? "Fetching Preview..." : "Fetch YouTube Info")
                            if isFetchingMetadata {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isFetchingMetadata)
                } header: {
                    Text("YouTube Link")
                } footer: {
                    if let lookupWarning {
                        Text(lookupWarning)
                            .foregroundStyle(.orange)
                    } else {
                        Text("Fetches public title, channel, and thumbnail via YouTube oEmbed. Manual entry always works offline or if a video restricts embedding.")
                    }
                }

                if !videoID.isEmpty || !title.isEmpty {
                    Section("Preview") {
                        HStack(spacing: 12) {
                            CachedThumbnailView(
                                videoID: videoID,
                                thumbnailURL: thumbnailURL,
                                cache: viewModel.thumbnailCache
                            )
                            .frame(width: 112, height: 63)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(title.isEmpty ? "Untitled Lecture" : title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                                if !channelName.isEmpty {
                                    Text(channelName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Text(metadataStatus.displayName)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("Lecture Details") {
                    TextField("Lecture Title (required)", text: $title)
                    TextField("Channel or Instructor (optional)", text: $channelName)
                    TextField("Course / Series (optional)", text: $seriesTitle)

                    Picker("Subject", selection: $selectedSubjectID) {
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

                Section {
                    HStack {
                        TextField("Hours", text: $durationHoursText)
                            .keyboardType(.numberPad)
                        Text("h")
                            .foregroundStyle(.secondary)
                        TextField("Minutes", text: $durationMinutesText)
                            .keyboardType(.numberPad)
                        Text("m")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Total Duration (Optional)")
                } footer: {
                    Text("YouTube oEmbed does not report duration. Enter duration manually to track completion percentage.")
                }
            }
            .focusWarmListCanvas()
            .navigationTitle("Add Lecture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private var canSave: Bool {
        let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasURL = !urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return hasTitle && hasURL && !isSaving
    }

    private func fetchPreview() async {
        isFetchingMetadata = true
        defer { isFetchingMetadata = false }

        let result = await viewModel.lookupMetadata(for: urlText)
        videoID = result.videoID
        canonicalURL = result.canonicalURL
        if let start = result.initialTimestampSeconds, start > 0 {
            initialPositionSeconds = start
        }

        if let metadata = result.metadata {
            title = metadata.title
            channelName = metadata.channelName
            channelURL = metadata.channelURL
            thumbnailURL = metadata.thumbnailURL
            metadataStatus = .fetched
            metadataFetchedAt = Date()
            lookupWarning = nil
        } else {
            metadataStatus = result.warningMessage == nil ? .manual : .failed
            lookupWarning = result.warningMessage
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let trimmedOriginal = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedVideoID = videoID
        var resolvedCanonical = canonicalURL
        var resolvedStart = initialPositionSeconds
        if resolvedVideoID.isEmpty, let parsed = try? YouTubeURLParser.parse(trimmedOriginal) {
            resolvedVideoID = parsed.videoID
            resolvedCanonical = parsed.canonicalURL.absoluteString
            resolvedStart = max(resolvedStart, parsed.initialTimestampSeconds ?? 0)
        }

        let hours = max(0, Int(durationHoursText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0)
        let mins = max(0, Int(durationMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0)
        let totalDuration = hours * 3600 + mins * 60

        let input = CreateLectureInput(
            subjectID: selectedSubjectID,
            originalURL: trimmedOriginal,
            canonicalURL: resolvedCanonical.isEmpty ? trimmedOriginal : resolvedCanonical,
            videoID: resolvedVideoID,
            title: title,
            channelName: channelName,
            channelURL: channelURL,
            thumbnailURL: thumbnailURL,
            durationSeconds: totalDuration > 0 ? totalDuration : nil,
            priority: priority,
            metadataStatus: metadataStatus,
            metadataFetchedAt: metadataFetchedAt,
            seriesTitle: seriesTitle,
            initialPositionSeconds: resolvedStart
        )

        if await viewModel.createLecture(input) != nil {
            dismiss()
        }
    }
}
