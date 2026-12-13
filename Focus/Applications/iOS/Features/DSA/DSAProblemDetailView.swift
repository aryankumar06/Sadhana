import FocusCore
import SwiftUI

struct DSAProblemDetailView: View {
    @Bindable var viewModel: DSAProblemDetailViewModel
    @Environment(\.openURL) private var openURL

    @State private var title: String
    @State private var urlString: String
    @State private var topicID: UUID?
    @State private var difficulty: DSADifficulty
    @State private var status: DSAProblemStatus
    @State private var notesText: String
    @State private var solutionApproach: String
    @State private var tagsText: String
    @State private var customPracticeMinutes = ""
    @State private var manualRevisionDate: Date

    init(viewModel: DSAProblemDetailViewModel) {
        self.viewModel = viewModel
        _title = State(initialValue: viewModel.problem.title)
        _urlString = State(initialValue: viewModel.problem.urlString)
        _topicID = State(initialValue: viewModel.problem.topicID)
        _difficulty = State(initialValue: viewModel.problem.difficulty)
        _status = State(initialValue: viewModel.problem.status)
        _notesText = State(initialValue: viewModel.problem.notesText)
        _solutionApproach = State(initialValue: viewModel.problem.solutionApproach)
        _tagsText = State(initialValue: SortOrderCalculator.formatTags(viewModel.problem.tags))
        _manualRevisionDate = State(
            initialValue: viewModel.problem.nextRevisionDate
                ?? Calendar.current.date(byAdding: .day, value: 1, to: Date())
                ?? Date()
        )
    }

    var body: some View {
        Form {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
            }

            Section("Quick Status") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(DSAProblemStatus.allCases, id: \.self) { item in
                            let selected = status == item
                            let tint = statusTint(for: item)
                            Button {
                                status = item
                                Task { await saveEdits() }
                            } label: {
                                Text(item.displayName)
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(selected ? tint.opacity(0.18) : Color.secondary.opacity(0.10), in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .strokeBorder(selected ? tint : Color.clear, lineWidth: 1.2)
                                    )
                                    .foregroundStyle(selected ? tint : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section("Problem") {
                TextField("Title", text: $title)
                TextField("HTTPS URL", text: $urlString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                if let validURL = viewModel.problem.validURL {
                    Button {
                        openURL(validURL)
                    } label: {
                        Label("Open on \(viewModel.problem.platform.displayName)", systemImage: "arrow.up.right.square")
                    }
                }

                Picker("Topic", selection: $topicID) {
                    Text("Uncategorized").tag(UUID?.none)
                    ForEach(viewModel.topics) { topic in
                        Text(topic.name).tag(UUID?.some(topic.id))
                    }
                }

                Picker("Difficulty", selection: $difficulty) {
                    ForEach(DSADifficulty.allCases, id: \.self) { level in
                        Text(level.displayName).tag(level)
                    }
                }

                Picker("Status", selection: $status) {
                    ForEach(DSAProblemStatus.allCases, id: \.self) { state in
                        Text(state.displayName).tag(state)
                    }
                }

                TextField("Tags (comma separated)", text: $tagsText)
                    .textInputAutocapitalization(.never)
            }

            Section("Practice Log") {
                LabeledContent("Attempts", value: "\(viewModel.problem.attemptCount)")
                LabeledContent(
                    "Recorded Time",
                    value: LectureProgressCalculator.formatDurationSummary(viewModel.problem.timeSpentSeconds)
                )
                if let solvedAt = viewModel.problem.solvedAt {
                    LabeledContent("First Solved") {
                        Text(solvedAt, format: .dateTime.month().day().year())
                    }
                }

                HStack(spacing: 8) {
                    Button("+15m Attempt") {
                        Task { await logPractice(minutes: 15, newStatus: nil) }
                    }
                    .buttonStyle(.bordered)
                    Button("+30m Solved") {
                        Task { await logPractice(minutes: 30, newStatus: .solved) }
                    }
                    .buttonStyle(.borderedProminent)
                }

                HStack {
                    TextField("Custom minutes", text: $customPracticeMinutes)
                        .keyboardType(.numberPad)
                    Button("Log") {
                        let mins = max(0, Int(customPracticeMinutes.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0)
                        customPracticeMinutes = ""
                        Task { await logPractice(minutes: mins, newStatus: nil) }
                    }
                    .disabled((Int(customPracticeMinutes) ?? 0) <= 0)
                }
            }

            Section {
                if let nextDate = viewModel.problem.nextRevisionDate {
                    LabeledContent("Next Revision") {
                        Text(nextDate, format: .dateTime.month().day().year())
                            .foregroundStyle(viewModel.isRevisionDue ? .orange : .primary)
                    }
                }

                HStack(spacing: 8) {
                    Button("Easy") {
                        Task { await recordRevision(outcome: .easy) }
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Hard") {
                        Task { await recordRevision(outcome: .hard) }
                    }
                    .buttonStyle(.bordered)

                    Button("Forgot") {
                        Task { await recordRevision(outcome: .forgot) }
                    }
                    .buttonStyle(.bordered)
                }

                DatePicker("Set Manual Date", selection: $manualRevisionDate, displayedComponents: .date)
                Button("Update Revision Date") {
                    Task { await viewModel.scheduleManualRevision(date: manualRevisionDate) }
                }

                ForEach(viewModel.completedRevisions) { rev in
                    HStack {
                        Text("Revision #\(rev.sequenceNumber)")
                        Spacer()
                        Text(rev.outcome.displayName)
                            .foregroundStyle(.secondary)
                        if let completedAt = rev.completedAt {
                            Text(completedAt, format: .dateTime.month().day())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Revision Workflow")
            } footer: {
                Text("Completing a problem once marks it Solved. Promote to Mastered only after sustained successful revisions.")
            }

            Section("Solution Approach & Notes") {
                TextField("Solution Approach", text: $solutionApproach, axis: .vertical)
                    .lineLimit(3...8)
                TextField("Notes", text: $notesText, axis: .vertical)
                    .lineLimit(3...8)
            }
        }
        .focusWarmListCanvas()
        .navigationTitle(viewModel.problem.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    Task { await saveEdits() }
                }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isSaving)
            }
        }
        .task {
            await viewModel.load()
            syncFieldsFromModel()
        }
    }

    private func logPractice(minutes: Int, newStatus: DSAProblemStatus?) async {
        await viewModel.recordPractice(
            additionalMinutes: minutes,
            incrementAttempt: true,
            newStatus: newStatus
        )
        syncFieldsFromModel()
    }

    private func recordRevision(outcome: RevisionOutcome) async {
        await viewModel.completeRevision(outcome: outcome)
        syncFieldsFromModel()
    }

    private func saveEdits() async {
        let input = UpdateDSAProblemInput(
            id: viewModel.problem.id,
            topicID: topicID,
            title: title,
            urlString: urlString,
            platform: DSAPlatform.detect(fromURLString: urlString),
            difficulty: difficulty,
            status: status,
            notesText: notesText,
            solutionApproach: solutionApproach,
            tags: SortOrderCalculator.parseTags(tagsText)
        )
        if await viewModel.updateProblem(input) {
            syncFieldsFromModel()
        }
    }

    private func syncFieldsFromModel() {
        title = viewModel.problem.title
        urlString = viewModel.problem.urlString
        topicID = viewModel.problem.topicID
        difficulty = viewModel.problem.difficulty
        status = viewModel.problem.status
        notesText = viewModel.problem.notesText
        solutionApproach = viewModel.problem.solutionApproach
        tagsText = SortOrderCalculator.formatTags(viewModel.problem.tags)
        if let nextDate = viewModel.problem.nextRevisionDate {
            manualRevisionDate = nextDate
        }
    }

    private func statusTint(for problemStatus: DSAProblemStatus) -> Color {
        switch problemStatus {
        case .notStarted: .secondary
        case .inProgress: .blue
        case .solved: .green
        case .needsRevision: .orange
        case .mastered: .indigo
        }
    }
}
