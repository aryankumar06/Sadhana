import FocusCore
import SwiftUI
import UniformTypeIdentifiers

struct DSASheetDetailView: View {
    @Bindable var viewModel: DSASheetDetailViewModel
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var isAddProblemPresented = false
    @State private var isImportCSVPresented = false
    @State private var isAddTopicPresented = false
    @State private var newTopicName = ""
    @State private var isTopicCoverageExpanded = false
    @State private var collapsedTopics: Set<String> = []

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if let errorMessage = viewModel.errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 14)
                    }

                    if viewModel.problems.isEmpty && !viewModel.isLoading && viewModel.canPopulateCuratedQuestions {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Sheet's empty.")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                            Text("Pull in ordered topics and direct problem links offline.")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                            Button {
                                Task { _ = await viewModel.populateCuratedQuestions() }
                            } label: {
                                Label("Load Questions", systemImage: "arrow.down.circle.fill")
                                    .font(.subheadline.weight(.bold))
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(palette.espressoSurface)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 16)
                    }

                    analyticsCard
                    quickFilterStrip
                    viewModeControlBar(scrollProxy: scrollProxy)
                    topicsSection

                    if viewModel.filter.isFilteringActive {
                        filterSummaryCard
                    }

                    problemsContentSection

                    Color.clear
                        .frame(height: 92)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
            }
            .background(palette.canvasBackground.ignoresSafeArea())
        }
        .navigationTitle(viewModel.sheet.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $viewModel.filter.searchQuery, prompt: "Search problems, topics, tags")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 12) {
                    filterMenu
                    Menu {
                        Button {
                            isAddProblemPresented = true
                        } label: {
                            Label("Add Problem", systemImage: "plus")
                        }
                        Button {
                            isAddTopicPresented = true
                        } label: {
                            Label("Add Topic", systemImage: "folder.badge.plus")
                        }
                        Button {
                            isImportCSVPresented = true
                        } label: {
                            Label("Import CSV", systemImage: "doc.badge.plus")
                        }
                        if viewModel.canPopulateCuratedQuestions {
                            Divider()
                            Button {
                                Task { _ = await viewModel.populateCuratedQuestions() }
                            } label: {
                                Label("Load Missing Curated Questions", systemImage: "arrow.down.doc")
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .task {
            await viewModel.load()
        }
        .refreshable {
            await viewModel.load()
        }
        .sheet(isPresented: $isAddProblemPresented) {
            AddDSAProblemSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $isImportCSVPresented) {
            ImportDSACSVSheet(viewModel: viewModel)
        }
        .alert("New Topic", isPresented: $isAddTopicPresented) {
            TextField("Topic Name", text: $newTopicName)
            Button("Cancel", role: .cancel) { newTopicName = "" }
            Button("Add") {
                let name = newTopicName
                newTopicName = ""
                Task { _ = await viewModel.addTopic(name: name) }
            }
        }
    }

    // MARK: - Interactive Summary Card

    private var analyticsCard: some View {
        let analytics = viewModel.analytics

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                DSAProgressRing(
                    completed: analytics.completedProblems,
                    total: analytics.totalProblems,
                    size: 72,
                    lineWidth: 7.5,
                    palette: palette
                )

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 14) {
                        sheetStatColumn(title: "Todo", value: "\(analytics.notStartedProblems)", tint: palette.secondaryInk)
                        sheetStatColumn(title: "Doing", value: "\(analytics.inProgressProblems)", tint: .blue)
                        sheetStatColumn(title: "Revise", value: "\(analytics.needsRevisionProblems)", tint: .orange)
                        sheetStatColumn(
                            title: "Due",
                            value: "\(analytics.dueRevisionsCount)",
                            tint: analytics.dueRevisionsCount > 0 ? .red : palette.secondaryInk
                        )
                    }

                    Text(
                        analytics.totalPracticeSeconds > 0
                            ? "Focused: \(LectureProgressCalculator.formatDurationSummary(analytics.totalPracticeSeconds))"
                            : "0m logged. Staring at the sheet doesn't count."
                    )
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                }
            }

            DSADifficultyBreakdownStrip(
                breakdown: analytics.difficultyBreakdown,
                selectedDifficulty: viewModel.filter.difficulty,
                palette: palette
            ) { tapped in
                viewModel.filter.difficulty = (viewModel.filter.difficulty == tapped) ? nil : tapped
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 20, padding: 15)
    }

    private func sheetStatColumn(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(palette.secondaryInk)
        }
    }

    // MARK: - Quick Interactive Filter Strip

    private var quickFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                quickChip(
                    title: "All",
                    isSelected: viewModel.filter.status == nil && !viewModel.filter.onlyDueRevisions,
                    tint: palette.dialAccent
                ) {
                    viewModel.filter.status = nil
                    viewModel.filter.onlyDueRevisions = false
                }

                quickChip(
                    title: "Pending",
                    isSelected: viewModel.filter.status == .notStarted,
                    tint: palette.primaryInk
                ) {
                    toggleStatusFilter(.notStarted)
                }

                quickChip(
                    title: "In Progress",
                    isSelected: viewModel.filter.status == .inProgress,
                    tint: .blue
                ) {
                    toggleStatusFilter(.inProgress)
                }

                quickChip(
                    title: "Solved",
                    isSelected: viewModel.filter.status == .solved,
                    tint: palette.breakMint
                ) {
                    toggleStatusFilter(.solved)
                }

                quickChip(
                    title: "Needs Revision",
                    isSelected: viewModel.filter.status == .needsRevision,
                    tint: .orange
                ) {
                    toggleStatusFilter(.needsRevision)
                }

                quickChip(
                    title: "Due Now",
                    isSelected: viewModel.filter.onlyDueRevisions,
                    tint: .red
                ) {
                    viewModel.filter.onlyDueRevisions.toggle()
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func quickChip(
        title: String,
        isSelected: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) {
                action()
            }
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    isSelected
                        ? tint.opacity(palette.isDark ? 0.26 : 0.16)
                        : palette.cardSurface,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? tint : palette.cardBorder, lineWidth: isSelected ? 1.3 : 0.7)
                )
                .foregroundStyle(isSelected ? tint : palette.primaryInk)
        }
        .buttonStyle(.plain)
    }

    private func toggleStatusFilter(_ status: DSAProblemStatus) {
        viewModel.filter.status = (viewModel.filter.status == status) ? nil : status
    }

    private func viewModeControlBar(scrollProxy: ScrollViewProxy) -> some View {
        let sections = viewModel.groupedSections
        let allCollapsed = !sections.isEmpty && sections.allSatisfy { collapsedTopics.contains($0.id) }

        return HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            viewModel.groupByTopic.toggle()
                        }
                    } label: {
                        Label(
                            viewModel.groupByTopic ? "Grouped" : "List",
                            systemImage: viewModel.groupByTopic ? "folder.fill" : "list.bullet"
                        )
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(palette.elevatedSurface, in: Capsule())
                        .foregroundStyle(palette.primaryInk)
                    }
                    .buttonStyle(.plain)

                    if viewModel.groupByTopic && sections.count > 1 {
                        Button {
                            withAnimation(.snappy(duration: 0.22)) {
                                if allCollapsed {
                                    collapsedTopics.removeAll()
                                } else {
                                    collapsedTopics = Set(sections.map(\.id))
                                }
                            }
                        } label: {
                            Label(
                                allCollapsed ? "Expand All" : "Collapse All",
                                systemImage: allCollapsed ? "chevron.down.circle" : "chevron.up.circle"
                            )
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(palette.elevatedSurface, in: Capsule())
                            .foregroundStyle(palette.secondaryInk)
                        }
                        .buttonStyle(.plain)

                        Menu {
                            ForEach(sections) { section in
                                Button {
                                    collapsedTopics.remove(section.id)
                                    withAnimation(.snappy(duration: 0.28)) {
                                        scrollProxy.scrollTo("topic-section-\(section.id)", anchor: .top)
                                    }
                                } label: {
                                    HStack {
                                        Text(section.topicName)
                                        Text("\(section.solvedCount)/\(section.totalCount)")
                                    }
                                }
                            }
                        } label: {
                            Label("Jump", systemImage: "arrow.down.to.line")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .background(palette.elevatedSurface, in: Capsule())
                                .foregroundStyle(palette.dialAccent)
                        }
                    }
                }
            }

            Text("\(viewModel.filteredProblems.count)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(palette.secondaryInk)
        }
    }

    // MARK: - Expandable Topic Coverage

    private var topicsSection: some View {
        let topics = viewModel.analytics.topicProgress
        let completedTopics = topics.filter { $0.totalProblems > 0 && $0.completedProblems >= $0.totalProblems }.count

        return VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy(duration: 0.22)) {
                    isTopicCoverageExpanded.toggle()
                }
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Topic Coverage")
                                .font(.headline.weight(.bold))
                                .foregroundStyle(palette.primaryInk)
                            Text(
                                topics.isEmpty
                                    ? "No topics yet"
                                    : "\(topics.count) topics · \(completedTopics) done"
                            )
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                        }
                        Spacer()
                        Image(systemName: isTopicCoverageExpanded ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                            .font(.title3)
                            .foregroundStyle(palette.dialAccent)
                    }

                    if !topics.isEmpty {
                        GeometryReader { geo in
                            let fraction = viewModel.analytics.totalProblems > 0
                                ? min(1, Double(viewModel.analytics.completedProblems) / Double(viewModel.analytics.totalProblems))
                                : 0
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(palette.elevatedSurface)
                                Capsule()
                                    .fill(palette.dialAccent)
                                    .frame(width: geo.size.width * fraction)
                            }
                        }
                        .frame(height: 6)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle topic coverage breakdown")

            if isTopicCoverageExpanded {
                Divider()

                if topics.isEmpty {
                    Text("No topics yet. Add topics below or load a curated sheet.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                } else {
                    VStack(spacing: 8) {
                        ForEach(topics) { progress in
                            let isFiltered = viewModel.filter.topicID == progress.topicID && progress.topicID != nil
                            Button {
                                if let topicID = progress.topicID {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        viewModel.filter.topicID = isFiltered ? nil : topicID
                                    }
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(progress.topicName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(isFiltered ? palette.dialAccent : palette.primaryInk)
                                        Spacer()
                                        if isFiltered {
                                            Text("Filtering")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(palette.dialAccent)
                                        }
                                        Text("\(progress.completedProblems)/\(progress.totalProblems)")
                                            .font(.caption.weight(.semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(palette.secondaryInk)
                                    }

                                    if progress.totalProblems > 0 {
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule()
                                                    .fill(palette.cardSurface)
                                                Capsule()
                                                    .fill(progress.completionFraction >= 1 ? palette.breakMint : palette.dialAccent)
                                                    .frame(width: geo.size.width * progress.completionFraction)
                                            }
                                        }
                                        .frame(height: 5)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(isFiltered ? palette.dialAccent.opacity(palette.isDark ? 0.20 : 0.10) : palette.elevatedSurface)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if let topicID = progress.topicID {
                                    Button("Delete Topic", systemImage: "trash", role: .destructive) {
                                        Task { await viewModel.deleteTopic(id: topicID) }
                                    }
                                }
                            }
                        }
                    }
                }

                if !viewModel.availableStandardTopics.isEmpty {
                    Menu {
                        ForEach(viewModel.availableStandardTopics, id: \.self) { name in
                            Button(name) {
                                Task { _ = await viewModel.addTopic(name: name) }
                            }
                        }
                    } label: {
                        Label("Quick Add Topic", systemImage: "folder.badge.plus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.dialAccent)
                    }
                }
            }
        }
        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 15)
    }

    // MARK: - Problems Below Topic Coverage

    @ViewBuilder
    private var problemsContentSection: some View {
        if viewModel.filteredProblems.isEmpty && !viewModel.isLoading {
            VStack(spacing: 10) {
                Image(systemName: "list.bullet.rectangle")
                    .font(.title2)
                    .foregroundStyle(palette.secondaryInk)
                Text("Nothing matches.")
                    .font(.headline)
                    .foregroundStyle(palette.primaryInk)
                Text(viewModel.filter.isFilteringActive
                     ? "Loosen those filters before pretending no problems exist."
                     : "Add a question, load a sheet, or import a CSV.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(palette.secondaryInk)
                if viewModel.filter.isFilteringActive {
                    Button("Clear Filters") {
                        viewModel.clearFilters()
                    }
                    .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity)
            .focusWarmCard(palette: palette, cornerRadius: 18, padding: 20)
        } else if viewModel.groupByTopic {
            ForEach(viewModel.groupedSections) { group in
                let isExpanded = !collapsedTopics.contains(group.id)
                let topicFraction = group.totalCount > 0 ? min(1, Double(group.solvedCount) / Double(group.totalCount)) : 0

                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            if collapsedTopics.contains(group.id) {
                                collapsedTopics.remove(group.id)
                            } else {
                                collapsedTopics.insert(group.id)
                            }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 8) {
                                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.dialAccent)
                                    .frame(width: 14)

                                Text(group.topicName)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.primaryInk)
                                    .lineLimit(1)

                                if group.totalCount > 0 && group.solvedCount >= group.totalCount {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.caption)
                                        .foregroundStyle(palette.breakMint)
                                }

                                Spacer()

                                Text("\(group.solvedCount)/\(group.totalCount)")
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(palette.elevatedSurface, in: Capsule())
                                    .foregroundStyle(palette.primaryInk)
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(palette.elevatedSurface)
                                    Capsule()
                                        .fill(topicFraction >= 1 ? palette.breakMint : palette.dialAccent)
                                        .frame(width: geo.size.width * topicFraction)
                                }
                            }
                            .frame(height: 4)
                        }
                        .focusWarmCard(palette: palette, cornerRadius: 15, padding: 12)
                    }
                    .id("topic-section-\(group.id)")
                    .buttonStyle(.plain)

                    if isExpanded {
                        ForEach(group.problems) { problem in
                            problemNavigationRow(problem)
                        }
                    }
                }
            }
        } else {
            ForEach(viewModel.filteredProblems) { problem in
                problemNavigationRow(problem)
            }
        }
    }

    private var filterSummaryCard: some View {
        HStack {
            Label("\(viewModel.filteredProblems.count) matching problems", systemImage: "line.3.horizontal.decrease.circle.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.dialAccent)
            Spacer()
            Button("Clear") {
                withAnimation(.snappy(duration: 0.2)) {
                    viewModel.clearFilters()
                }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(palette.primaryInk)
        }
        .focusWarmCard(palette: palette, cornerRadius: 14, padding: 11)
    }

    private func problemNavigationRow(_ problem: DSAProblemDTO) -> some View {
        let isDone = problem.status.isSolvedOrMastered

        return HStack(spacing: 12) {
            Button {
                Task { await viewModel.toggleQuickSolve(problem) }
            } label: {
                statusBadgeIcon(for: problem.status)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Toggle solved status for \(problem.title)")

            NavigationLink {
                DSAProblemDetailView(viewModel: viewModel.makeProblemDetailViewModel(for: problem))
            } label: {
                problemRowLabel(problem)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Menu {
                    Section("Set Status") {
                        ForEach(DSAProblemStatus.allCases, id: \.self) { status in
                            Button {
                                Task { await viewModel.setProblemStatus(problem, to: status) }
                            } label: {
                                if problem.status == status {
                                    Label(status.displayName, systemImage: "checkmark")
                                } else {
                                    Text(status.displayName)
                                }
                            }
                        }
                    }
                    Divider()
                    Button("Delete Problem", systemImage: "trash", role: .destructive) {
                        Task { await viewModel.deleteProblem(id: problem.id) }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(width: 30, height: 30)
                        .background(palette.elevatedSurface, in: Circle())
                }

                if let url = problem.validURL {
                    Button {
                        openURL(url)
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.espressoForeground)
                            .frame(width: 30, height: 30)
                            .background(palette.espressoSurface, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open \(problem.title) problem link")
                }
            }
        }
        .opacity(isDone ? 0.84 : 1.0)
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 12)
        .contextMenu {
            Section("Set Status") {
                ForEach(DSAProblemStatus.allCases, id: \.self) { status in
                    Button {
                        Task { await viewModel.setProblemStatus(problem, to: status) }
                    } label: {
                        if problem.status == status {
                            Label(status.displayName, systemImage: "checkmark")
                        } else {
                            Text(status.displayName)
                        }
                    }
                }
            }
            if let url = problem.validURL {
                Button("Open Problem Link", systemImage: "safari") {
                    openURL(url)
                }
            }
            Button("Delete", systemImage: "trash", role: .destructive) {
                Task { await viewModel.deleteProblem(id: problem.id) }
            }
        }
    }

    private func statusBadgeIcon(for status: DSAProblemStatus) -> some View {
        let (symbol, color): (String, Color) = switch status {
        case .notStarted: ("circle", palette.secondaryInk)
        case .inProgress: ("circle.lefthalf.filled", .blue)
        case .solved: ("checkmark.circle.fill", palette.breakMint)
        case .needsRevision: ("arrow.clockwise.circle.fill", .orange)
        case .mastered: ("checkmark.seal.fill", .indigo)
        }
        return Image(systemName: symbol)
            .font(.title3)
            .foregroundStyle(color)
    }

    private func problemRowLabel(_ problem: DSAProblemDTO) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(problem.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(problem.status.isSolvedOrMastered ? palette.secondaryInk : palette.primaryInk)
                .strikethrough(problem.status.isSolvedOrMastered, color: palette.secondaryInk)
                .lineLimit(2)

            HStack(spacing: 6) {
                if problem.difficulty != .unrated {
                    let diffTint = difficultyColor(problem.difficulty)
                    Text(problem.difficulty.displayName)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(diffTint.opacity(palette.isDark ? 0.22 : 0.13), in: Capsule())
                        .foregroundStyle(diffTint)
                }

                if problem.status == .needsRevision || problem.status == .inProgress || problem.status == .mastered {
                    Text(problem.status.displayName)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.elevatedSurface, in: Capsule())
                        .foregroundStyle(palette.primaryInk)
                }

                if !viewModel.groupByTopic, !problem.topicName.isEmpty {
                    Text(problem.topicName)
                        .font(.caption2)
                        .foregroundStyle(palette.secondaryInk)
                        .lineLimit(1)
                }

                if problem.attemptCount > 0 {
                    Text("\(problem.attemptCount) att.")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .padding(.vertical, 1)
    }

    private func difficultyColor(_ difficulty: DSADifficulty) -> Color {
        switch difficulty {
        case .easy: Color(red: 34 / 255, green: 162 / 255, blue: 95 / 255)
        case .medium: Color(red: 230 / 255, green: 138 / 255, blue: 32 / 255)
        case .hard: Color(red: 222 / 255, green: 68 / 255, blue: 68 / 255)
        case .unrated: palette.secondaryInk
        }
    }

    private var filterMenu: some View {
        Menu {
            Menu("Status") {
                Button("All Statuses") { viewModel.filter.status = nil }
                ForEach(DSAProblemStatus.allCases, id: \.self) { status in
                    Button {
                        viewModel.filter.status = status
                    } label: {
                        if viewModel.filter.status == status {
                            Label(status.displayName, systemImage: "checkmark")
                        } else {
                            Text(status.displayName)
                        }
                    }
                }
            }

            Menu("Difficulty") {
                Button("All Difficulties") { viewModel.filter.difficulty = nil }
                ForEach(DSADifficulty.allCases, id: \.self) { diff in
                    Button {
                        viewModel.filter.difficulty = diff
                    } label: {
                        if viewModel.filter.difficulty == diff {
                            Label(diff.displayName, systemImage: "checkmark")
                        } else {
                            Text(diff.displayName)
                        }
                    }
                }
            }

            if !viewModel.topics.isEmpty {
                Menu("Topic") {
                    Button("All Topics") { viewModel.filter.topicID = nil }
                    ForEach(viewModel.topics) { topic in
                        Button {
                            viewModel.filter.topicID = topic.id
                        } label: {
                            if viewModel.filter.topicID == topic.id {
                                Label(topic.name, systemImage: "checkmark")
                            } else {
                                Text(topic.name)
                            }
                        }
                    }
                }
            }

            Divider()

            Toggle("Revision Due Only", isOn: $viewModel.filter.onlyDueRevisions)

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
}

private struct AddDSAProblemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: DSASheetDetailViewModel

    @State private var title = ""
    @State private var urlString = ""
    @State private var topicID: UUID?
    @State private var difficulty: DSADifficulty = .medium
    @State private var status: DSAProblemStatus = .notStarted
    @State private var notesText = ""
    @State private var solutionApproach = ""
    @State private var tagsText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Problem") {
                    TextField("Title", text: $title)
                    TextField("HTTPS URL (optional)", text: $urlString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }

                Section("Classification") {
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
                        ForEach(DSAProblemStatus.allCases, id: \.self) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    TextField("Tags (comma separated)", text: $tagsText)
                        .textInputAutocapitalization(.never)
                }

                Section("Notes & Approach") {
                    TextField("Solution Approach (optional)", text: $solutionApproach, axis: .vertical)
                        .lineLimit(2...5)
                    TextField("Notes (optional)", text: $notesText, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle("Add Problem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let created = await viewModel.addProblem(
                                CreateDSAProblemInput(
                                    sheetID: viewModel.sheet.id,
                                    topicID: topicID,
                                    title: title,
                                    urlString: urlString,
                                    difficulty: difficulty,
                                    status: status,
                                    notesText: notesText,
                                    solutionApproach: solutionApproach,
                                    tags: SortOrderCalculator.parseTags(tagsText)
                                )
                            )
                            if created != nil {
                                dismiss()
                            }
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct ImportDSACSVSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: DSASheetDetailViewModel

    @State private var csvText = ""
    @State private var overwriteProgress = false
    @State private var isFileImporterPresented = false
    @State private var fileLoadError: String?
    @State private var report: DSACSVImportReport?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        isFileImporterPresented = true
                    } label: {
                        Label("Choose CSV File", systemImage: "folder")
                    }
                    TextEditor(text: $csvText)
                        .font(.footnote.monospaced())
                        .frame(minHeight: 160)
                } header: {
                    Text("CSV Data")
                } footer: {
                    Text("Required column: title. Optional: topic, difficulty, url, status, tags, notes, approach.")
                }

                Section {
                    Toggle("Overwrite existing problem status", isOn: $overwriteProgress)
                } footer: {
                    Text("Re-importing matches existing problems by URL or title+topic without duplicating.")
                }

                if let fileLoadError {
                    Section {
                        Text(fileLoadError)
                            .foregroundStyle(.red)
                    }
                }

                if let report {
                    Section("Import Summary") {
                        LabeledContent("Inserted", value: "\(report.insertedCount)")
                        LabeledContent("Updated", value: "\(report.updatedCount)")
                        LabeledContent("Topics Created", value: "\(report.createdTopicCount)")
                        LabeledContent("Skipped", value: "\(report.skippedCount)")
                        if !report.warnings.isEmpty {
                            ForEach(report.warnings.prefix(5)) { warning in
                                Text("Line \(warning.lineNumber): \(warning.message)")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Import CSV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        Task {
                            fileLoadError = nil
                            report = await viewModel.importCSV(text: csvText, overwriteProgress: overwriteProgress)
                        }
                    }
                    .disabled(csvText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case let .success(urls):
                    guard let url = urls.first else { return }
                    let didAccess = url.startAccessingSecurityScopedResource()
                    defer {
                        if didAccess {
                            url.stopAccessingSecurityScopedResource()
                        }
                    }
                    do {
                        csvText = try String(contentsOf: url, encoding: .utf8)
                        fileLoadError = nil
                    } catch {
                        fileLoadError = "Could not read CSV file: \(error.localizedDescription)"
                    }
                case let .failure(error):
                    fileLoadError = error.localizedDescription
                }
            }
        }
    }
}
