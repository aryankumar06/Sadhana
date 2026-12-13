import FocusCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Organized multi-tab owner Settings workspace for Appearance, Focus/Blocking, Study Preferences, and iCloud/Watch Sync.
struct SettingsView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case appearance
        case focus
        case study
        case sync

        var id: String { rawValue }

        var title: String {
            switch self {
            case .appearance: "Appearance"
            case .focus: "Focus"
            case .study: "Study"
            case .sync: "Sync"
            }
        }
    }

    struct LocalDiagnosticsSummary: Equatable {
        var storageDescription: String
        var subjectsCount: Int
        var lecturesCount: Int
        var dsaProblemsCount: Int
        var sessionsCount: Int
        var schedulesCount: Int
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let appearanceStore: AppAppearanceStore
    let cloudSyncViewModel: CloudSyncStatusViewModel?
    let watchStatusViewModel: WatchStatusViewModel?
    let blockingViewModel: FocusPoCViewModel?
    let loadDiagnostics: (() async -> LocalDiagnosticsSummary)?
    let onClearLocalData: (() async -> String?)?
    let onSave: (FocusSettingsDTO) async -> Void

    @State private var selectedTab: Tab
    @State private var draft: FocusSettingsDTO
    @State private var dailyGoalHoursText: String
    @State private var selectedAppIcon: FocusLogoVariant
    @State private var iconErrorMessage: String?
    @State private var diagnostics: LocalDiagnosticsSummary?
    @State private var isSaving = false
    @State private var isShowingClearDataConfirmation = false
    @State private var isClearingLocalData = false
    @State private var clearDataStatusMessage: String?
    @State private var clearDataSucceeded = false

    init(
        settings: FocusSettingsDTO,
        initialTab: Tab = .appearance,
        appearanceStore: AppAppearanceStore,
        cloudSyncViewModel: CloudSyncStatusViewModel? = nil,
        watchStatusViewModel: WatchStatusViewModel? = nil,
        blockingViewModel: FocusPoCViewModel? = nil,
        loadDiagnostics: (() async -> LocalDiagnosticsSummary)? = nil,
        onClearLocalData: (() async -> String?)? = nil,
        onSave: @escaping (FocusSettingsDTO) async -> Void
    ) {
        _selectedTab = State(initialValue: initialTab)
        _draft = State(initialValue: settings)
        let hours = Double(settings.dailyFocusGoalSeconds) / 3600.0
        let formattedHours = hours.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(hours))
            : String(format: "%.1f", hours)
        _dailyGoalHoursText = State(initialValue: formattedHours)

        #if canImport(UIKit)
        let currentAltName = UIApplication.shared.alternateIconName
        let matched = FocusLogoVariant.allCases.first { $0.alternateIconName == currentAltName } ?? .obsidian
        _selectedAppIcon = State(initialValue: matched)
        #else
        _selectedAppIcon = State(initialValue: .obsidian)
        #endif

        self.appearanceStore = appearanceStore
        self.cloudSyncViewModel = cloudSyncViewModel
        self.watchStatusViewModel = watchStatusViewModel
        self.blockingViewModel = blockingViewModel
        self.loadDiagnostics = loadDiagnostics
        self.onClearLocalData = onClearLocalData
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Settings Section", selection: $selectedTab) {
                    ForEach(Tab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.bar)

                Form {
                    switch selectedTab {
                    case .appearance:
                        appearanceTabContent
                    case .focus:
                        focusTabContent
                    case .study:
                        studyTabContent
                    case .sync:
                        syncTabContent
                    }
                }
                .focusWarmListCanvas()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") {
                        Task { await commitAndDismiss() }
                    }
                    .disabled(isSaving)
                }
            }
            .task {
                if let loadDiagnostics {
                    diagnostics = await loadDiagnostics()
                }
                await watchStatusViewModel?.refresh()
                await cloudSyncViewModel?.refreshStatus()
            }
        }
        .preferredColorScheme(appearanceStore.preferredColorScheme)
        .tint(appearanceStore.accentColor)
        .applyFocusFontScale(appearanceStore.fontScale)
        .alert("Clear All Local Data?", isPresented: $isShowingClearDataConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Data", role: .destructive) {
                Task { await performClearLocalData() }
            }
        } message: {
            Text("This permanently erases all local subjects, boards, tasks, lectures, notes, DSA sheets, study sessions, coding profiles, app selections, caches, and sync state on this iPhone. Data already stored in your private iCloud container is not deleted.")
        }
    }

    // MARK: - Appearance Tab

    @ViewBuilder
    private var appearanceTabContent: some View {
        Section {
            Picker("Color Mode", selection: appearanceBinding) {
                ForEach(AppAppearanceMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Theme Mode")
        } footer: {
            Text("Follows iOS system appearance or locks Light or Dark across the app.")
        }

        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(AppThemeColor.allCases) { colorOption in
                    Button {
                        draft.themeColor = colorOption
                        appearanceStore.themeColor = colorOption
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(AppAppearanceStore.color(for: colorOption))
                                .frame(width: 20, height: 20)
                                .overlay {
                                    if draft.themeColor == colorOption {
                                        Image(systemName: "checkmark")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                            Text(colorOption.displayName)
                                .font(.caption.weight(draft.themeColor == colorOption ? .semibold : .regular))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(draft.themeColor == colorOption
                                      ? AppAppearanceStore.color(for: colorOption).opacity(0.14)
                                      : Color(.secondarySystemGroupedBackground))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(
                                    draft.themeColor == colorOption
                                    ? AppAppearanceStore.color(for: colorOption)
                                    : Color.clear,
                                    lineWidth: 1.5
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Theme Color \(colorOption.displayName)")
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Theme Accent Color")
        }

        Section {
            Picker("Text Size", selection: fontScaleBinding) {
                ForEach(AppFontScale.allCases) { scale in
                    Text(scale.displayName).tag(scale)
                }
            }
            .pickerStyle(.segmented)

            Text(draft.fontScale.sampleSubtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("Typography & Readability")
        }

        Section {
            Toggle("Show Seconds on Focus Countdown", isOn: showSecondsBinding)
        } footer: {
            Text("Turn off for calm minute-level focus blocks (e.g. \"42m remaining\") instead of ticking seconds.")
        }

        Section {
            HStack(spacing: 16) {
                ForEach(FocusLogoVariant.allCases) { variant in
                    Button {
                        applyAlternateIcon(variant)
                    } label: {
                        VStack(spacing: 6) {
                            FocusAppIconBadge(variant: variant, size: 54)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(
                                            selectedAppIcon == variant ? AppAppearanceStore.color(for: draft.themeColor) : Color.clear,
                                            lineWidth: 2.5
                                        )
                                        .padding(-3)
                                )
                            Text(variant.displayName)
                                .font(.caption.weight(selectedAppIcon == variant ? .semibold : .regular))
                                .foregroundStyle(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("App Icon \(variant.displayName)")
                }
            }
            if let iconErrorMessage {
                Text(iconErrorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Home Screen App Icon")
        } footer: {
            Text("Switch between Obsidian (default), Saffron, and Light Home Screen icon styles.")
        }

        Section("Live Preview") {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    FocusAppIconBadge(variant: selectedAppIcon, size: 28)
                    Label("Deep Study", systemImage: "brain.head.profile")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AppAppearanceStore.color(for: draft.themeColor))
                    Spacer()
                    Text(draft.showTimerSeconds ? "44:58" : "45m")
                        .font(.title3.weight(.semibold).monospacedDigit())
                }
                Text("Operating Systems — Process Scheduling")
                    .font(.headline)
                Text("Consistent readability during 5–10 hour CS lectures and DSA revision.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Focus & Blocking Tab

    @ViewBuilder
    private var focusTabContent: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([25, 45, 60, 90], id: \.self) { mins in
                        Button("\(mins)m") {
                            draft.defaultSessionMinutes = mins
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(draft.defaultSessionMinutes == mins ? AppAppearanceStore.color(for: draft.themeColor) : .gray.opacity(0.35))
                        .foregroundStyle(draft.defaultSessionMinutes == mins ? .white : .primary)
                    }
                }
                .padding(.vertical, 2)
            }

            Stepper(
                "Default study block: \(draft.defaultSessionMinutes) min",
                value: $draft.defaultSessionMinutes,
                in: 5...180,
                step: 5
            )

            Stepper(
                "Default break: \(draft.defaultBreakMinutes) min",
                value: $draft.defaultBreakMinutes,
                in: 0...60,
                step: 5
            )
        } header: {
            Text("Session Durations")
        }

        Section {
            Toggle("Auto-Enable Blocking on Start", isOn: $draft.autoBlockOnFocusStart)

            Picker("During Breaks", selection: $draft.breakShieldPolicy) {
                ForEach(BreakShieldPolicy.allCases) { policy in
                    Text(policy.displayName).tag(policy)
                }
            }

            if let blockingViewModel {
                NavigationLink {
                    FocusPoCView(viewModel: blockingViewModel)
                        .navigationTitle("Screen Time Blocking")
                } label: {
                    LabeledContent("Screen Time & Blocked Apps") {
                        Text(blockingViewModel.authorizationState.isAuthorized ? "Authorized" : "Setup Needed")
                            .foregroundStyle(blockingViewModel.authorizationState.isAuthorized ? .green : .orange)
                    }
                }
            }
        } header: {
            Text("Distraction Blocking")
        } footer: {
            Text("Breaks only affect session shields. Overlapping recurring schedules remain active.")
        }

        Section {
            Toggle("Strict Cancellation Prompt", isOn: $draft.strictMode)
            Toggle("Haptic Cues (iPhone & Watch)", isOn: hapticsBinding)
        } header: {
            Text("Discipline & Feedback")
        } footer: {
            Text("Strict mode asks for explicit confirmation before ending an ongoing study block early.")
        }
    }

    // MARK: - Study & Alerts Tab

    @ViewBuilder
    private var studyTabContent: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([6, 8, 10], id: \.self) { hours in
                        Button("\(hours)h") {
                            dailyGoalHoursText = "\(hours)"
                            draft.dailyFocusGoalSeconds = hours * 3600
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(draft.dailyFocusGoalSeconds == hours * 3600 ? AppAppearanceStore.color(for: draft.themeColor) : .gray.opacity(0.35))
                        .foregroundStyle(draft.dailyFocusGoalSeconds == hours * 3600 ? .white : .primary)
                    }
                }
                .padding(.vertical, 2)
            }

            HStack {
                Text("Custom Goal (hours)")
                Spacer()
                TextField("Hours", text: $dailyGoalHoursText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
            }
        } header: {
            Text("Daily Focused Time Target")
        } footer: {
            Text("Counts recorded focus blocks only. Breaks and unstarted plans are tracked separately.")
        }

        Section {
            Picker("Day Rollover Hour", selection: $draft.calendarDayResetHour) {
                ForEach(0...6, id: \.self) { hour in
                    Text(String(format: "%02d:00", hour)).tag(hour)
                }
            }
        } header: {
            Text("Study Day Boundary")
        } footer: {
            Text("Late-night study past midnight counts toward the previous study day before this hour.")
        }

        Section {
            Picker("DSA Revision Spacing", selection: $draft.revisionPreset) {
                ForEach(DSARevisionPreset.allCases) { preset in
                    Text(preset.displayName).tag(preset)
                }
            }
        } header: {
            Text("DSA Spaced Revision Schedule")
        } footer: {
            Text("Applied when completing spaced revisions on DSA problems.")
        }

        Section {
            Toggle("Session & Break End Alerts", isOn: $draft.notificationsEnabled)
            #if canImport(UIKit)
            Button("Open iOS Notification Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            #endif
        } header: {
            Text("Notifications")
        }
    }

    // MARK: - Sync & Devices Tab

    @ViewBuilder
    private var syncTabContent: some View {
        if let cloudSyncViewModel {
            CloudSyncStatusSection(viewModel: cloudSyncViewModel)
        }

        if let watchStatusViewModel {
            Section {
                LabeledContent("WatchConnectivity") {
                    Text(watchStatusViewModel.reachability.activationStateLabel)
                        .foregroundStyle(watchStatusViewModel.reachability.isPaired ? .green : .secondary)
                }
                LabeledContent("Paired Apple Watch") {
                    Text(watchStatusViewModel.reachability.isPaired ? "Yes" : "None Detected")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Watch App Status") {
                    if !watchStatusViewModel.reachability.isPaired {
                        Text("Not Paired")
                            .foregroundStyle(.secondary)
                    } else {
                        Text(watchStatusViewModel.reachability.isReachable ? "Reachable" : (watchStatusViewModel.reachability.isWatchAppInstalled ? "Background / Queued" : "Not Installed"))
                            .foregroundStyle(watchStatusViewModel.reachability.isReachable ? .green : .secondary)
                    }
                }
                if let syncedAt = watchStatusViewModel.reachability.lastContextSyncedAt {
                    LabeledContent("Last Watch Push") {
                        Text(syncedAt.formatted(date: .omitted, time: .shortened))
                            .foregroundStyle(.secondary)
                    }
                }
                if let statusMsg = watchStatusViewModel.reachability.lastStatusMessage, !statusMsg.isEmpty {
                    Text(statusMsg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button {
                    Task { await watchStatusViewModel.pushContextNow() }
                } label: {
                    HStack {
                        Text("Push State to Apple Watch")
                        if watchStatusViewModel.isPushing {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(watchStatusViewModel.isPushing)
            } header: {
                Text("Apple Watch Companion")
            } footer: {
                Text("iPhone remains the primary authority. Watch waits for iPhone confirmation before showing a focus session as active.")
            }
        }

        if let diagnostics {
            Section("Local Storage & Library") {
                LabeledContent("App Group Container", value: diagnostics.storageDescription)
                LabeledContent("Subjects", value: "\(diagnostics.subjectsCount)")
                LabeledContent("Lectures", value: "\(diagnostics.lecturesCount)")
                LabeledContent("DSA Problems", value: "\(diagnostics.dsaProblemsCount)")
                LabeledContent("Focus Sessions", value: "\(diagnostics.sessionsCount)")
                LabeledContent("Blocking Schedules", value: "\(diagnostics.schedulesCount)")
            }
        }

        Section("Setup & Guide") {
            Button {
                appearanceStore.resetOnboarding()
                dismiss()
            } label: {
                Label("Review Onboarding Walkthrough", systemImage: "sparkles.rectangle.stack")
            }
        }

        if onClearLocalData != nil {
            dangerZoneSection
        }
    }

    private var dangerZoneSection: some View {
        Section {
            if let clearDataStatusMessage {
                Label(
                    clearDataStatusMessage,
                    systemImage: clearDataSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(clearDataSucceeded ? .green : .red)
            }

            Button(role: .destructive) {
                isShowingClearDataConfirmation = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "trash.fill")
                        .foregroundStyle(.red)
                    Text(isClearingLocalData ? "Clearing Local Data…" : "Clear Data")
                        .fontWeight(.semibold)
                        .foregroundStyle(.red)
                    Spacer()
                    Text("DANGER")
                        .font(.caption2.weight(.heavy))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.red, in: Capsule())
                        .foregroundStyle(.white)
                }
            }
            .disabled(isClearingLocalData)
        } header: {
            HStack(spacing: 6) {
                Text("Danger Zone")
                Text("LOCAL RESET")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.red)
            }
        } footer: {
            Text("Removes all locally stored study workspace items, lectures, DSA sheets, sessions, coding profiles, Screen Time app selection, and cached sync state.")
        }
    }

    // MARK: - Live Bindings & Persistence

    private var appearanceBinding: Binding<AppAppearanceMode> {
        Binding(
            get: { draft.appearanceMode },
            set: { newValue in
                draft.appearanceMode = newValue
                appearanceStore.appearanceMode = newValue
            }
        )
    }

    private var fontScaleBinding: Binding<AppFontScale> {
        Binding(
            get: { draft.fontScale },
            set: { newValue in
                draft.fontScale = newValue
                appearanceStore.fontScale = newValue
            }
        )
    }

    private var showSecondsBinding: Binding<Bool> {
        Binding(
            get: { draft.showTimerSeconds },
            set: { newValue in
                draft.showTimerSeconds = newValue
                appearanceStore.showTimerSeconds = newValue
            }
        )
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(
            get: { draft.hapticsEnabled },
            set: { newValue in
                draft.hapticsEnabled = newValue
                appearanceStore.hapticsEnabled = newValue
            }
        )
    }

    private func commitAndDismiss() async {
        isSaving = true
        defer { isSaving = false }

        if let parsedHours = Double(dailyGoalHoursText.replacingOccurrences(of: ",", with: ".")),
           parsedHours >= 0.25 {
            draft.dailyFocusGoalSeconds = max(900, Int((parsedHours * 3600).rounded()))
        }
        appearanceStore.apply(settings: draft)
        await onSave(draft)
        dismiss()
    }

    private func performClearLocalData() async {
        guard let onClearLocalData else { return }
        isClearingLocalData = true
        clearDataStatusMessage = nil
        defer { isClearingLocalData = false }

        if let errorText = await onClearLocalData() {
            clearDataSucceeded = false
            clearDataStatusMessage = "Could not clear all local data: \(errorText)"
        } else {
            clearDataSucceeded = true
            clearDataStatusMessage = "All local study data, caches, and selections were erased."
            if let loadDiagnostics {
                diagnostics = await loadDiagnostics()
            }
            draft = FocusSettingsDTO(metadata: draft.metadata)
            dailyGoalHoursText = "6"
        }
    }

    private func applyAlternateIcon(_ variant: FocusLogoVariant) {
        selectedAppIcon = variant
        #if canImport(UIKit)
        guard UIApplication.shared.supportsAlternateIcons else {
            iconErrorMessage = "Alternate icons require an iPhone Home Screen build."
            return
        }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(variant.alternateIconName)
                iconErrorMessage = nil
            } catch {
                iconErrorMessage = error.localizedDescription
            }
        }
        #endif
    }
}
