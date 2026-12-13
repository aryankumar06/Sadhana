import FocusCore
import SwiftUI
import UniformTypeIdentifiers

struct MacDSAView: View {
    @Bindable var viewModel: DSASheetsViewModel
    let onDidMutateDSA: @MainActor () async -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor
    @Environment(\.openURL) private var openURL

    @State private var selectedSheetID: UUID?
    @State private var sheetDetailViewModel: DSASheetDetailViewModel?
    @State private var isNewSheetPresented = false
    @State private var editingPlatform: CodingPlatform?

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    var body: some View {
        HSplitView {
            sheetsAndProfilesSidebar
                .frame(minWidth: 230, idealWidth: 270, maxWidth: 340)

            sheetDetailWorkspace
                .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await viewModel.load()
            syncInitialSelection()
        }
        .onChange(of: selectedSheetID) { _, newID in
            if let newID, let sheet = viewModel.summaries.first(where: { $0.sheet.id == newID })?.sheet {
                sheetDetailViewModel = viewModel.makeDetailViewModel(for: sheet)
            } else {
                sheetDetailViewModel = nil
            }
        }
        .sheet(isPresented: $isNewSheetPresented) {
            MacCreateDSASheetDialog(viewModel: viewModel) { created in
                selectedSheetID = created.id
                sheetDetailViewModel = viewModel.makeDetailViewModel(for: created)
                Task { await onDidMutateDSA() }
            }
        }
        .sheet(item: $editingPlatform) { platform in
            MacCodingProfileEditorSheet(
                platform: platform,
                existingProfile: viewModel.profile(for: platform),
                isSyncing: viewModel.isSyncingProfiles,
                statusMessage: viewModel.profileStatusMessage
            ) { handle, rating, rank, solved in
                await viewModel.saveAndSyncProfile(
                    platform: platform,
                    handleInput: handle,
                    manualRating: rating,
                    manualRankLabel: rank,
                    manualSolved: solved
                )
            } onDelete: {
                await viewModel.removeProfile(platform: platform)
            }
        }
    }

    // MARK: - Left Column: Analytics, Sheets, Coding Profiles

    private var sheetsAndProfilesSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("DSA")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)
                    Spacer()
                    Button {
                        isNewSheetPresented = true
                    } label: {
                        Label("New", systemImage: "plus")
                    }
                    .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
                }

                if viewModel.globalAnalytics.totalProblems > 0 {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            DSAProgressRing(
                                completed: viewModel.globalAnalytics.completedProblems,
                                total: viewModel.globalAnalytics.totalProblems,
                                size: 56,
                                lineWidth: 6,
                                palette: palette
                            )
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(viewModel.globalAnalytics.completedProblems)/\(viewModel.globalAnalytics.totalProblems) solved")
                                    .font(.subheadline.weight(.bold))
                                Text("\(viewModel.globalAnalytics.dueRevisionsCount) due · \(viewModel.globalAnalytics.activePracticeDaysThisWeek)/7d active")
                                    .font(.caption2)
                                    .foregroundStyle(palette.secondaryInk)
                            }
                        }

                        DSADifficultyBreakdownStrip(
                            breakdown: viewModel.globalAnalytics.difficultyBreakdown,
                            palette: palette
                        )
                    }
                    .focusWarmCard(palette: palette, cornerRadius: 14, padding: 12)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Sheets")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)

                    if viewModel.summaries.isEmpty {
                        Text("No sheets yet. Bold strategy freestyling prep.")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    } else {
                        ForEach(viewModel.summaries) { summary in
                            let isSelected = selectedSheetID == summary.sheet.id
                            Button {
                                selectedSheetID = summary.sheet.id
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(summary.sheet.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(palette.primaryInk)
                                        Spacer()
                                        Text("\(Int((summary.completionFraction * 100).rounded()))%")
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(palette.dialAccent)
                                    }
                                    ProgressView(value: summary.completionFraction)
                                        .tint(palette.dialAccent)
                                    Text("\(summary.completedCount)/\(summary.totalProblems) solved · \(summary.topicCount) topics")
                                        .font(.caption2)
                                        .foregroundStyle(palette.secondaryInk)
                                }
                                .padding(10)
                                .background(
                                    isSelected ? palette.dialAccent.opacity(0.14) : palette.elevatedSurface,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(isSelected ? palette.dialAccent : palette.cardBorder, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete Sheet", role: .destructive) {
                                    let id = summary.sheet.id
                                    if selectedSheetID == id { selectedSheetID = nil }
                                    Task {
                                        await viewModel.deleteSheet(id: id)
                                        await onDidMutateDSA()
                                    }
                                }
                            }
                        }
                    }
                }

                if !viewModel.availablePresets.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Quick Start Curated Sheets")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.secondaryInk)
                        ForEach(viewModel.availablePresets, id: \.name) { preset in
                            Button {
                                Task {
                                    await viewModel.createPresetSheet(
                                        name: preset.name,
                                        sourceLabel: preset.sourceLabel,
                                        details: preset.details
                                    )
                                    syncInitialSelection()
                                    await onDidMutateDSA()
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(preset.name)
                                            .font(.caption.weight(.semibold))
                                        Text(preset.sourceLabel)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.down.circle.fill")
                                        .foregroundStyle(palette.dialAccent)
                                }
                                .padding(8)
                                .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Coding Profiles")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(palette.secondaryInk)
                        Spacer()
                        if viewModel.codingProfiles.contains(where: { $0.platform.supportsLiveSync }) {
                            Button(viewModel.isSyncingProfiles ? "Syncing…" : "Refresh") {
                                Task { await viewModel.refreshAllLiveProfiles() }
                            }
                            .buttonStyle(.link)
                            .font(.caption2)
                        }
                    }

                    ForEach(CodingPlatform.allCases) { platform in
                        let profile = viewModel.profile(for: platform)
                        HStack(spacing: 8) {
                            Image(systemName: platform.symbolName)
                                .foregroundStyle(palette.dialAccent)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(platform.displayName)
                                    .font(.caption.weight(.semibold))
                                Text(profile?.primarySummaryText ?? "Not connected")
                                    .font(.caption2)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if let profile, let url = profile.profileURL {
                                Button {
                                    openURL(url)
                                } label: {
                                    Image(systemName: "arrow.up.right.square")
                                }
                                .buttonStyle(.borderless)
                            }
                            Button(profile == nil ? "Add" : "Edit") {
                                editingPlatform = platform
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(8)
                        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .padding(14)
        }
    }

    // MARK: - Right Sheet Detail + Responsive Inspector

    @ViewBuilder
    private var sheetDetailWorkspace: some View {
        if let sheetDetailViewModel {
            MacDSASheetDetailPane(
                viewModel: sheetDetailViewModel,
                palette: palette,
                onDidMutate: {
                    await viewModel.load()
                    await onDidMutateDSA()
                }
            )
            .id(sheetDetailViewModel.sheet.id)
        } else {
            ContentUnavailableView(
                "Select a DSA Sheet",
                systemImage: "point.3.connected.trianglepath.dotted",
                description: Text("Add Striver A2Z, Blind 75, NeetCode 150, or import your own CSV.")
            )
        }
    }

    private func syncInitialSelection() {
        if selectedSheetID == nil, let first = viewModel.summaries.first?.sheet {
            selectedSheetID = first.id
            sheetDetailViewModel = viewModel.makeDetailViewModel(for: first)
        } else if let selectedSheetID,
                  let found = viewModel.summaries.first(where: { $0.sheet.id == selectedSheetID })?.sheet,
                  sheetDetailViewModel == nil {
            sheetDetailViewModel = viewModel.makeDetailViewModel(for: found)
        }
    }
}

private struct MacDSASheetDetailPane: View {
    @Bindable var viewModel: DSASheetDetailViewModel
    let palette: FocusThemePalette
    let onDidMutate: @MainActor () async -> Void

    @Environment(\.openURL) private var openURL

    @State private var selectedProblemID: UUID?
    @State private var problemInspectorVM: DSAProblemDetailViewModel?
    @State private var isInspectorPresented = false
    @State private var isTopicCoverageExpanded = false
    @State private var collapsedTopics: Set<String> = []
    @State private var isImportCSVPresented = false
    @State private var isAddProblemPresented = false

    var body: some View {
        problemsColumn
            .inspector(isPresented: $isInspectorPresented) {
                if let problemInspectorVM {
                    MacDSAProblemInspectorPane(
                        viewModel: problemInspectorVM,
                        palette: palette,
                        onClose: { isInspectorPresented = false },
                        onDidUpdate: {
                            await viewModel.load()
                            await onDidMutate()
                        }
                    )
                    .id(problemInspectorVM.problem.id)
                    .inspectorColumnWidth(min: 270, ideal: 310, max: 380)
                } else {
                    ContentUnavailableView(
                        "Pick a Problem",
                        systemImage: "chevron.left.forwardslash.chevron.right",
                        description: Text("Select any problem row to edit notes, log practice time, or schedule revisions.")
                    )
                    .inspectorColumnWidth(min: 270, ideal: 310, max: 380)
                }
            }
            .task {
                await viewModel.load()
            }
            .onChange(of: selectedProblemID) { _, newID in
                if let newID, let match = viewModel.problems.first(where: { $0.id == newID }) {
                    problemInspectorVM = viewModel.makeProblemDetailViewModel(for: match)
                    isInspectorPresented = true
                } else {
                    problemInspectorVM = nil
                    isInspectorPresented = false
                }
            }
            .fileImporter(
                isPresented: $isImportCSVPresented,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                if case let .success(urls) = result, let url = urls.first {
                    Task { await importCSVFile(from: url) }
                }
            }
            .sheet(isPresented: $isAddProblemPresented) {
                MacAddDSAProblemSheet(viewModel: viewModel) {
                    Task { await onDidMutate() }
                }
            }
    }

    private var problemsColumn: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        sheetHeaderTitle
                        Spacer()
                        sheetHeaderActions
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        sheetHeaderTitle
                        sheetHeaderActions
                    }
                }

                if viewModel.problems.isEmpty && !viewModel.isLoading && viewModel.canPopulateCuratedQuestions {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sheet's empty.")
                                .font(.headline.weight(.bold))
                            Text("Load ordered curated problems offline with one click.")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        Spacer()
                        Button("Load Questions") {
                            Task {
                                _ = await viewModel.populateCuratedQuestions()
                                await onDidMutate()
                            }
                        }
                        .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
                    }
                    .focusWarmCard(palette: palette, cornerRadius: 14, padding: 14)
                }

                VStack(alignment: .leading, spacing: 10) {
                    TextField("Search problems, topics, tags…", text: $viewModel.filter.searchQuery)
                        .textFieldStyle(.roundedBorder)

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            statusFilterMenu
                            difficultyFilterMenu
                            Toggle("Due Revision Only", isOn: $viewModel.filter.onlyDueRevisions)
                                .toggleStyle(.checkbox)
                            Spacer(minLength: 0)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                statusFilterMenu
                                difficultyFilterMenu
                            }
                            Toggle("Due Revision Only", isOn: $viewModel.filter.onlyDueRevisions)
                                .toggleStyle(.checkbox)
                        }
                    }
                }

                if !viewModel.analytics.topicProgress.isEmpty {
                    DisclosureGroup(isExpanded: $isTopicCoverageExpanded) {
                        VStack(spacing: 6) {
                            ForEach(viewModel.analytics.topicProgress) { topic in
                                HStack {
                                    Text(topic.topicName)
                                        .font(.caption.weight(.medium))
                                    Spacer()
                                    Text("\(topic.completedProblems)/\(topic.totalProblems)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(palette.secondaryInk)
                                }
                                ProgressView(value: topic.completionFraction)
                                    .tint(palette.dialAccent)
                            }
                        }
                        .padding(.top, 8)
                    } label: {
                        HStack {
                            Text("Topic Coverage")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            Text("\(viewModel.analytics.topicProgress.count) topics")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                    .focusWarmCard(palette: palette, cornerRadius: 14, padding: 12)
                }

                ForEach(viewModel.groupedSections) { section in
                    let isCollapsed = collapsedTopics.contains(section.id)
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            if isCollapsed {
                                collapsedTopics.remove(section.id)
                            } else {
                                collapsedTopics.insert(section.id)
                            }
                        } label: {
                            HStack {
                                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                    .font(.caption.weight(.bold))
                                Text(section.topicName)
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                Text("\(section.solvedCount)/\(section.totalCount)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(palette.secondaryInk)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if !isCollapsed {
                            ForEach(section.problems) { problem in
                                problemRow(problem)
                            }
                        }
                    }
                    .focusWarmCard(palette: palette, cornerRadius: 14, padding: 12)
                }
            }
            .padding(22)
        }
    }

    private var statusFilterMenu: some View {
        Picker("Status", selection: $viewModel.filter.status) {
            Text("All Statuses").tag(Optional<DSAProblemStatus>.none)
            ForEach(DSAProblemStatus.allCases, id: \.self) { Text($0.displayName).tag(Optional($0)) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }

    private var difficultyFilterMenu: some View {
        Picker("Difficulty", selection: $viewModel.filter.difficulty) {
            Text("All Difficulties").tag(Optional<DSADifficulty>.none)
            ForEach([DSADifficulty.easy, .medium, .hard], id: \.self) { Text($0.displayName).tag(Optional($0)) }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }

    private var sheetHeaderTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(viewModel.sheet.name)
                .font(.title3.weight(.semibold))
                .foregroundStyle(palette.primaryInk)
            Text("\(viewModel.analytics.completedProblems)/\(viewModel.analytics.totalProblems) solved · \(viewModel.analytics.dueRevisionsCount) revisions due")
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    private var sheetHeaderActions: some View {
        HStack(spacing: 8) {
            Button {
                isInspectorPresented.toggle()
            } label: {
                Image(systemName: "sidebar.right")
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))
            .help("Toggle problem notes & revision inspector")
            .disabled(problemInspectorVM == nil && selectedProblemID == nil)

            Button("Import CSV") {
                isImportCSVPresented = true
            }
            .buttonStyle(FocusMacSecondaryButtonStyle(palette: palette, isCompact: true))

            Button {
                isAddProblemPresented = true
            } label: {
                Label("Add Problem", systemImage: "plus")
            }
            .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, isCompact: true))
        }
    }

    private func problemRow(_ problem: DSAProblemDTO) -> some View {
        let isSelected = selectedProblemID == problem.id
        return HStack(spacing: 10) {
            Button {
                Task {
                    await viewModel.toggleQuickSolve(problem)
                    await onDidMutate()
                }
            } label: {
                Image(systemName: problem.status.isSolvedOrMastered ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(problem.status.isSolvedOrMastered ? palette.breakMint : palette.secondaryInk)
            }
            .buttonStyle(.plain)

            Button {
                selectedProblemID = problem.id
                problemInspectorVM = viewModel.makeProblemDetailViewModel(for: problem)
                isInspectorPresented = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(problem.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(problem.difficulty.displayName)
                            .foregroundStyle(difficultyColor(problem.difficulty))
                        Text("· \(problem.status.displayName)")
                            .foregroundStyle(palette.secondaryInk)
                        if problem.timeSpentSeconds > 0 {
                            Text("· \(LectureProgressCalculator.formatDurationSummary(problem.timeSpentSeconds))")
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                    .font(.caption2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let url = problem.validURL {
                Button {
                    openURL(url)
                } label: {
                    Image(systemName: "arrow.up.right.square")
                }
                .buttonStyle(.borderless)
                .help("Open problem in browser")
            }
        }
        .padding(8)
        .background(
            isSelected ? palette.dialAccent.opacity(0.14) : palette.elevatedSurface,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    private func difficultyColor(_ diff: DSADifficulty) -> Color {
        switch diff {
        case .easy: .green
        case .medium: .orange
        case .hard: .red
        case .unrated: palette.secondaryInk
        }
    }

    private func importCSVFile(from url: URL) async {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess { url.stopAccessingSecurityScopedResource() }
        }
        if let data = try? Data(contentsOf: url),
           let text = String(data: data, encoding: .utf8) {
            _ = await viewModel.importCSV(text: text, overwriteProgress: false)
            await onDidMutate()
        }
    }
}

private struct MacDSAProblemInspectorPane: View {
    @Bindable var viewModel: DSAProblemDetailViewModel
    let palette: FocusThemePalette
    let onClose: () -> Void
    let onDidUpdate: @MainActor () async -> Void

    @Environment(\.openURL) private var openURL

    @State private var selectedStatus: DSAProblemStatus
    @State private var approachText: String
    @State private var notesText: String
    @State private var logMinutes = 25
    @State private var revisionDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()

    init(
        viewModel: DSAProblemDetailViewModel,
        palette: FocusThemePalette,
        onClose: @escaping () -> Void,
        onDidUpdate: @escaping @MainActor () async -> Void
    ) {
        self.viewModel = viewModel
        self.palette = palette
        self.onClose = onClose
        self.onDidUpdate = onDidUpdate
        _selectedStatus = State(initialValue: viewModel.problem.status)
        _approachText = State(initialValue: viewModel.problem.solutionApproach)
        _notesText = State(initialValue: viewModel.problem.notesText)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    Text(viewModel.problem.title)
                        .font(.headline.weight(.bold))
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Text(viewModel.problem.platform.displayName)
                    Text("·")
                    Text(viewModel.problem.difficulty.displayName)
                    Text("· \(viewModel.problem.attemptCount) attempts")
                }
                .font(.caption)
                .foregroundStyle(palette.secondaryInk)

                if let url = viewModel.problem.validURL {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Open Problem in Browser", systemImage: "safari")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
                }

                HStack {
                    Text("Status")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                    Spacer()
                    Picker("Status", selection: $selectedStatus) {
                        ForEach(DSAProblemStatus.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Solution Approach")
                        .font(.caption.weight(.semibold))
                    TextEditor(text: $approachText)
                        .font(.body)
                        .frame(height: 82)
                        .padding(6)
                        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Problem Notes")
                        .font(.caption.weight(.semibold))
                    TextEditor(text: $notesText)
                        .font(.body)
                        .frame(height: 100)
                        .padding(6)
                        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8))
                }

                Button("Save Notes & Status") {
                    Task {
                        let ok = await viewModel.updateProblem(
                            UpdateDSAProblemInput(
                                id: viewModel.problem.id,
                                topicID: viewModel.problem.topicID,
                                title: viewModel.problem.title,
                                urlString: viewModel.problem.urlString,
                                platform: viewModel.problem.platform,
                                difficulty: viewModel.problem.difficulty,
                                status: selectedStatus,
                                notesText: notesText,
                                solutionApproach: approachText,
                                tags: viewModel.problem.tags
                            )
                        )
                        if ok { await onDidUpdate() }
                    }
                }
                .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette, overrideBackground: palette.dialAccent, overrideForeground: .white))

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Log Practice")
                        .font(.caption.weight(.semibold))
                    HStack {
                        Stepper("\(logMinutes)m", value: $logMinutes, in: 5...180, step: 5)
                        Button("Log +Attempt") {
                            Task {
                                await viewModel.recordPractice(
                                    additionalMinutes: logMinutes,
                                    incrementAttempt: true,
                                    newStatus: selectedStatus
                                )
                                await onDidUpdate()
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Spaced Revision")
                        .font(.caption.weight(.semibold))
                    DatePicker("Next Review", selection: $revisionDate, displayedComponents: .date)
                    Button("Schedule Date") {
                        Task {
                            await viewModel.scheduleManualRevision(date: revisionDate)
                            await onDidUpdate()
                        }
                    }
                    .buttonStyle(.bordered)

                    Text("Mark Revision Result:")
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                    HStack(spacing: 6) {
                        Button("Easy") {
                            Task { await viewModel.completeRevision(outcome: .easy); await onDidUpdate() }
                        }
                        Button("Hard") {
                            Task { await viewModel.completeRevision(outcome: .hard); await onDidUpdate() }
                        }
                        Button("Forgot") {
                            Task { await viewModel.completeRevision(outcome: .forgot); await onDidUpdate() }
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(16)
        }
        .background(palette.cardSurface)
        .task {
            await viewModel.load()
            selectedStatus = viewModel.problem.status
            approachText = viewModel.problem.solutionApproach
            notesText = viewModel.problem.notesText
        }
    }
}

private struct MacCreateDSASheetDialog: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: DSASheetsViewModel
    let onCreated: (DSASheetDTO) -> Void

    @State private var name = ""
    @State private var sourceLabel = ""
    @State private var details = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Sheet Name", text: $name)
                TextField("Source (e.g. Custom / Striver)", text: $sourceLabel)
                TextField("Description", text: $details)
            }
            .formStyle(.grouped)
            .navigationTitle("New DSA Sheet")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task {
                            if let created = await viewModel.createSheet(
                                CreateDSASheetInput(name: name, details: details, sourceLabel: sourceLabel)
                            ) {
                                onCreated(created)
                                dismiss()
                            }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .frame(width: 420, height: 260)
    }
}

private struct MacAddDSAProblemSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: DSASheetDetailViewModel
    let onAdded: () -> Void

    @State private var title = ""
    @State private var urlString = ""
    @State private var topicID: UUID?
    @State private var difficulty: DSADifficulty = .medium

    init(viewModel: DSASheetDetailViewModel, onAdded: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onAdded = onAdded
        _topicID = State(initialValue: viewModel.topics.first?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Problem Title", text: $title)
                TextField("URL (https://...)", text: $urlString)
                if !viewModel.topics.isEmpty {
                    Picker("Topic", selection: $topicID) {
                        Text("Uncategorized").tag(Optional<UUID>.none)
                        ForEach(viewModel.topics) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
                Picker("Difficulty", selection: $difficulty) {
                    ForEach([DSADifficulty.easy, .medium, .hard, .unrated], id: \.self) { Text($0.displayName).tag($0) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Add DSA Problem")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        Task {
                            if await viewModel.addProblem(
                                CreateDSAProblemInput(
                                    sheetID: viewModel.sheet.id,
                                    topicID: topicID,
                                    title: title,
                                    urlString: urlString,
                                    platform: DSAPlatform.detect(fromURLString: urlString),
                                    difficulty: difficulty
                                )
                            ) != nil {
                                onAdded()
                                dismiss()
                            }
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .frame(width: 440, height: 300)
    }
}

private struct MacCodingProfileEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let platform: CodingPlatform
    let existingProfile: CodingProfileDTO?
    let isSyncing: Bool
    let statusMessage: String?
    let onSave: (String, Int?, String?, Int?) async -> Bool
    let onDelete: () async -> Void

    @State private var handleInput: String
    @State private var ratingText: String
    @State private var rankText: String
    @State private var solvedText: String

    init(
        platform: CodingPlatform,
        existingProfile: CodingProfileDTO?,
        isSyncing: Bool,
        statusMessage: String?,
        onSave: @escaping (String, Int?, String?, Int?) async -> Bool,
        onDelete: @escaping () async -> Void
    ) {
        self.platform = platform
        self.existingProfile = existingProfile
        self.isSyncing = isSyncing
        self.statusMessage = statusMessage
        self.onSave = onSave
        self.onDelete = onDelete
        _handleInput = State(initialValue: existingProfile?.handle ?? "")
        _ratingText = State(initialValue: existingProfile?.rating.map(String.init) ?? "")
        _rankText = State(initialValue: existingProfile?.rankLabel ?? "")
        _solvedText = State(initialValue: existingProfile?.totalSolved.map(String.init) ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("\(platform.displayName) Username or Profile URL", text: $handleInput)
                Text(platform.syncCapabilityHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !platform.supportsLiveSync {
                    TextField("Rating (optional)", text: $ratingText)
                    TextField("Rank / Stars (optional)", text: $rankText)
                    TextField("Solved Count (optional)", text: $solvedText)
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                if existingProfile != nil {
                    Button("Remove Connected Profile", role: .destructive) {
                        Task {
                            await onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(platform.displayName)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSyncing ? "Syncing…" : (platform.supportsLiveSync ? "Save & Sync" : "Save")) {
                        Task {
                            let ok = await onSave(
                                handleInput,
                                Int(ratingText.trimmingCharacters(in: .whitespacesAndNewlines)),
                                rankText.trimmingCharacters(in: .whitespacesAndNewlines),
                                Int(solvedText.trimmingCharacters(in: .whitespacesAndNewlines))
                            )
                            if ok { dismiss() }
                        }
                    }
                    .disabled(handleInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSyncing)
                }
            }
        }
        .frame(width: 440, height: 320)
    }
}
