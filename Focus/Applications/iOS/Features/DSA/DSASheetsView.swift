import FocusCore
import SwiftUI

struct DSASheetsView: View {
    @Bindable var viewModel: DSASheetsViewModel
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var isNewSheetPresented = false
    @State private var editingPlatform: CodingPlatform?
    @State private var newName = ""
    @State private var newSource = ""
    @State private var newDetails = ""
    @State private var selectedSubjectID: UUID?
    @State private var hasTargetDate = false
    @State private var targetDate = Calendar.current.date(byAdding: .month, value: 2, to: Date()) ?? Date()

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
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

                if viewModel.globalAnalytics.totalProblems > 0 {
                    practiceHeroCard
                }

                sheetsSection

                if !viewModel.availablePresets.isEmpty {
                    quickStartSection
                }

                codingProfilesSection

                Color.clear
                    .frame(height: 92)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
        }
        .background(palette.canvasBackground.ignoresSafeArea())
        .navigationTitle("DSA")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    resetForm()
                    isNewSheetPresented = true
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
        .sheet(isPresented: $isNewSheetPresented) {
            newSheetForm
        }
        .sheet(item: $editingPlatform) { platform in
            CodingProfileEditorSheet(
                platform: platform,
                existingProfile: viewModel.profile(for: platform),
                isSyncing: viewModel.isSyncingProfiles,
                statusMessage: viewModel.profileStatusMessage
            ) { handleInput, manualRating, manualRank, manualSolved in
                await viewModel.saveAndSyncProfile(
                    platform: platform,
                    handleInput: handleInput,
                    manualRating: manualRating,
                    manualRankLabel: manualRank,
                    manualSolved: manualSolved
                )
            } onDelete: {
                await viewModel.removeProfile(platform: platform)
            }
        }
    }

    // MARK: - Practice Overview Hero

    private var practiceHeroCard: some View {
        let analytics = viewModel.globalAnalytics

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                DSAProgressRing(
                    completed: analytics.completedProblems,
                    total: analytics.totalProblems,
                    size: 74,
                    lineWidth: 7.5,
                    palette: palette
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text("Progress")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)

                    HStack(spacing: 12) {
                        statChip(
                            title: "Solved",
                            value: "\(analytics.completedProblems)",
                            tint: palette.breakMint
                        )
                        statChip(
                            title: "Due",
                            value: "\(analytics.dueRevisionsCount)",
                            tint: analytics.dueRevisionsCount > 0 ? .orange : palette.secondaryInk
                        )
                        statChip(
                            title: "7d Active",
                            value: "\(analytics.activePracticeDaysThisWeek)/7",
                            tint: palette.dialAccent
                        )
                    }

                    Text(
                        analytics.totalPracticeSeconds > 0
                            ? "Logged: \(LectureProgressCalculator.formatDurationSummary(analytics.totalPracticeSeconds))"
                            : "0m logged. Problems won't solve themselves."
                    )
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                }
            }

            DSADifficultyBreakdownStrip(
                breakdown: analytics.difficultyBreakdown,
                palette: palette
            )
        }
        .focusWarmCard(palette: palette, cornerRadius: 20, padding: 16)
    }

    private func statChip(title: String, value: String, tint: Color) -> some View {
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

    // MARK: - Active DSA Sheets

    private var sheetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Sheets")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                if !viewModel.summaries.isEmpty {
                    Text("\(viewModel.summaries.count) active")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(palette.secondaryInk)
                }
            }

            if viewModel.summaries.isEmpty && !viewModel.isLoading {
                VStack(spacing: 12) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.title2)
                        .foregroundStyle(palette.dialAccent)
                    Text("No sheets yet.")
                        .font(.headline)
                        .foregroundStyle(palette.primaryInk)
                    Text("Bold strategy freestyling interview prep. Grab Striver A2Z, Blind 75, or NeetCode 150 below.")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(palette.secondaryInk)
                    Button("New Custom Sheet") {
                        resetForm()
                        isNewSheetPresented = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.espressoSurface)
                }
                .frame(maxWidth: .infinity)
                .focusWarmCard(palette: palette, cornerRadius: 18, padding: 20)
            } else {
                ForEach(viewModel.summaries) { summary in
                    NavigationLink {
                        DSASheetDetailView(viewModel: viewModel.makeDetailViewModel(for: summary.sheet))
                    } label: {
                        sheetCard(summary)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Delete Sheet", systemImage: "trash", role: .destructive) {
                            Task { await viewModel.deleteSheet(id: summary.id) }
                        }
                    }
                }
            }
        }
    }

    private func sheetCard(_ summary: DSASheetSummary) -> some View {
        let pct = summary.totalProblems > 0
            ? Int((summary.completionFraction * 100).rounded())
            : 0

        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary.sheet.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)

                    HStack(spacing: 6) {
                        if !summary.sheet.sourceLabel.isEmpty {
                            Text(summary.sheet.sourceLabel)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(palette.elevatedSurface, in: Capsule())
                                .foregroundStyle(palette.secondaryInk)
                        }
                        Text("\(summary.topicCount) topics")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                }

                Spacer()

                if summary.dueRevisionsCount > 0 {
                    Text("\(summary.dueRevisionsCount) due")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                        .foregroundStyle(.orange)
                }

                Text("\(pct)%")
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.dialAccent.opacity(palette.isDark ? 0.22 : 0.14), in: Capsule())
                    .foregroundStyle(palette.dialAccent)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.secondaryInk)
            }

            if summary.totalProblems > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(palette.elevatedSurface)
                        Capsule()
                            .fill(summary.completionFraction >= 1 ? palette.breakMint : palette.dialAccent)
                            .frame(width: geo.size.width * min(1, max(0, summary.completionFraction)))
                    }
                }
                .frame(height: 7)
            }

            HStack(spacing: 12) {
                Label(
                    summary.totalProblems > 0
                        ? "\(summary.completedCount)/\(summary.totalProblems) solved"
                        : "Empty, tap to load",
                    systemImage: summary.totalProblems > 0 ? "checkmark.circle.fill" : "tray"
                )
                .foregroundStyle(summary.completedCount > 0 ? palette.breakMint : palette.secondaryInk)

                if summary.masteredProblems > 0 {
                    Text("·")
                    Text("\(summary.masteredProblems) mastered")
                }

                Spacer()
            }
            .font(.caption.weight(.medium))
            .monospacedDigit()
        }
        .focusWarmCard(palette: palette, cornerRadius: 18, padding: 15)
    }

    // MARK: - Quick Start Presets

    private var quickStartSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Templates")
                .font(.headline.weight(.bold))
                .foregroundStyle(palette.primaryInk)

            VStack(spacing: 10) {
                ForEach(viewModel.availablePresets, id: \.name) { preset in
                    Button {
                        Task {
                            await viewModel.createPresetSheet(
                                name: preset.name,
                                sourceLabel: preset.sourceLabel,
                                details: preset.details
                            )
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(palette.dialAccent)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.name)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(palette.primaryInk)
                                Text(preset.details)
                                    .font(.caption)
                                    .foregroundStyle(palette.secondaryInk)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Text("Add")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(palette.espressoSurface, in: Capsule())
                                .foregroundStyle(palette.espressoForeground)
                        }
                        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 13)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Coding Profiles

    private var codingProfilesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Coding Profiles")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                Spacer()
                if viewModel.codingProfiles.contains(where: { $0.platform.supportsLiveSync }) {
                    Button {
                        Task { await viewModel.refreshAllLiveProfiles() }
                    } label: {
                        if viewModel.isSyncingProfiles {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Label("Sync", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(palette.elevatedSurface, in: Capsule())
                                .foregroundStyle(palette.primaryInk)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isSyncingProfiles)
                }
            }

            if let profileStatus = viewModel.profileStatusMessage {
                Text(profileStatus)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ],
                spacing: 10
            ) {
                ForEach(CodingPlatform.allCases) { platform in
                    let saved = viewModel.profile(for: platform)
                    codingProfileCard(platform: platform, saved: saved)
                }
            }
        }
    }

    private func codingProfileCard(platform: CodingPlatform, saved: CodingProfileDTO?) -> some View {
        let tint = platformAccentColor(platform)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: platform.symbolName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                    .frame(width: 26, height: 26)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text(platform.displayName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)

                Spacer(minLength: 2)

                if let saved, let url = saved.profileURL {
                    Button {
                        openURL(url)
                    } label: {
                        Image(systemName: "arrow.up.right.square")
                            .font(.caption)
                            .foregroundStyle(palette.secondaryInk)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open \(platform.displayName) profile")
                }
            }

            if let saved {
                Text("@\(saved.handle)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(tint)
                    .lineLimit(1)

                Text(saved.primarySummaryText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                    .lineLimit(1)
            } else {
                Text("Connect handle")
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 82, alignment: .topLeading)
        .focusWarmCard(palette: palette, cornerRadius: 16, padding: 12)
        .contentShape(Rectangle())
        .onTapGesture {
            editingPlatform = platform
        }
        .contextMenu {
            if saved != nil {
                Button("Remove Profile", systemImage: "trash", role: .destructive) {
                    Task { await viewModel.removeProfile(platform: platform) }
                }
            }
        }
    }

    private func platformAccentColor(_ platform: CodingPlatform) -> Color {
        switch platform {
        case .github: palette.primaryInk
        case .leetcode: .orange
        case .codeforces: .blue
        case .codechef: Color(red: 145 / 255, green: 86 / 255, blue: 44 / 255)
        }
    }

    private var newSheetForm: some View {
        NavigationStack {
            Form {
                Section("Sheet") {
                    TextField("Sheet Name (e.g. Custom Graph Prep)", text: $newName)
                    TextField("Source (optional)", text: $newSource)
                    TextField("Description (optional)", text: $newDetails, axis: .vertical)
                        .lineLimit(2...4)

                    if !viewModel.subjects.isEmpty {
                        Picker("Subject", selection: $selectedSubjectID) {
                            Text("None").tag(UUID?.none)
                            ForEach(viewModel.subjects) { subject in
                                Text(subject.name).tag(UUID?.some(subject.id))
                            }
                        }
                    }
                }

                Section("Goal") {
                    Toggle("Target Completion Date", isOn: $hasTargetDate)
                    if hasTargetDate {
                        DatePicker("Target Date", selection: $targetDate, displayedComponents: .date)
                    }
                }
            }
            .navigationTitle("New DSA Sheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isNewSheetPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        Task {
                            let created = await viewModel.createSheet(
                                CreateDSASheetInput(
                                    subjectID: selectedSubjectID,
                                    name: newName,
                                    details: newDetails,
                                    sourceLabel: newSource,
                                    targetCompletionDate: hasTargetDate ? targetDate : nil
                                )
                            )
                            if created != nil {
                                isNewSheetPresented = false
                            }
                        }
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func resetForm() {
        newName = ""
        newSource = ""
        newDetails = ""
        selectedSubjectID = nil
        hasTargetDate = false
    }
}

private struct CodingProfileEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let platform: CodingPlatform
    let existingProfile: CodingProfileDTO?
    let isSyncing: Bool
    let statusMessage: String?
    let onSave: @Sendable (String, Int?, String?, Int?) async -> Bool
    let onDelete: @Sendable () async -> Void

    @State private var handleInput: String
    @State private var manualRatingText: String
    @State private var manualRankText: String
    @State private var manualSolvedText: String
    @State private var isSubmitting = false

    init(
        platform: CodingPlatform,
        existingProfile: CodingProfileDTO?,
        isSyncing: Bool,
        statusMessage: String?,
        onSave: @escaping @Sendable (String, Int?, String?, Int?) async -> Bool,
        onDelete: @escaping @Sendable () async -> Void
    ) {
        self.platform = platform
        self.existingProfile = existingProfile
        self.isSyncing = isSyncing
        self.statusMessage = statusMessage
        self.onSave = onSave
        self.onDelete = onDelete
        _handleInput = State(initialValue: existingProfile?.handle ?? "")
        _manualRatingText = State(initialValue: existingProfile?.rating.map(String.init) ?? "")
        _manualRankText = State(initialValue: existingProfile?.rankLabel ?? "")
        _manualSolvedText = State(initialValue: existingProfile?.totalSolved.map(String.init) ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Username or profile URL", text: $handleInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("\(platform.displayName) Profile")
                } footer: {
                    Text(platform.syncCapabilityHint)
                }

                if !platform.supportsLiveSync {
                    Section("Manual Snapshot (Optional)") {
                        TextField("Current Rating (e.g., 1640)", text: $manualRatingText)
                            .keyboardType(.numberPad)
                        TextField("Stars / Division (e.g., 3★)", text: $manualRankText)
                        TextField("Problems Solved", text: $manualSolvedText)
                            .keyboardType(.numberPad)
                    }
                }

                if let statusMessage, !statusMessage.isEmpty {
                    Section {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                if let existing = existingProfile {
                    Section("Saved Stats") {
                        LabeledContent("Handle", value: existing.handle)
                        LabeledContent("Summary", value: existing.primarySummaryText)
                        if let secondary = existing.secondarySummaryText {
                            LabeledContent("Details", value: secondary)
                        }
                        if let url = existing.profileURL {
                            Button("Open in Browser") {
                                openURL(url)
                            }
                        }
                    }

                    Section {
                        Button("Remove Profile", role: .destructive) {
                            Task {
                                await onDelete()
                                dismiss()
                            }
                        }
                    }
                }
            }
            .navigationTitle(platform.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSubmitting || isSyncing ? "Saving…" : (platform.supportsLiveSync ? "Save & Sync" : "Save")) {
                        isSubmitting = true
                        Task {
                            let ok = await onSave(
                                handleInput,
                                Int(manualRatingText.trimmingCharacters(in: .whitespaces)),
                                manualRankText,
                                Int(manualSolvedText.trimmingCharacters(in: .whitespaces))
                            )
                            isSubmitting = false
                            if ok { dismiss() }
                        }
                    }
                    .disabled(isSubmitting || handleInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
