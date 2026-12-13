import FocusCore
import SwiftUI

struct MacSettingsView: View {
    @Bindable var viewModel: DashboardViewModel
    @Bindable var appearanceStore: AppAppearanceStore
    @Bindable var cloudSyncViewModel: CloudSyncStatusViewModel
    let isCloudKitEntitled: Bool
    let loadDiagnostics: () async -> MacLocalDiagnosticsSummary
    let onClearLocalData: () async -> String?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var draft: FocusSettingsDTO
    @State private var dailyGoalHoursText: String
    @State private var diagnostics: MacLocalDiagnosticsSummary?
    @State private var isSaving = false
    @State private var isShowingClearDataConfirmation = false
    @State private var isClearingLocalData = false
    @State private var clearDataStatusMessage: String?
    @State private var clearDataSucceeded = false

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    init(
        viewModel: DashboardViewModel,
        appearanceStore: AppAppearanceStore,
        cloudSyncViewModel: CloudSyncStatusViewModel,
        isCloudKitEntitled: Bool,
        loadDiagnostics: @escaping () async -> MacLocalDiagnosticsSummary,
        onClearLocalData: @escaping () async -> String?
    ) {
        self.viewModel = viewModel
        self.appearanceStore = appearanceStore
        self.cloudSyncViewModel = cloudSyncViewModel
        self.isCloudKitEntitled = isCloudKitEntitled
        self.loadDiagnostics = loadDiagnostics
        self.onClearLocalData = onClearLocalData
        _draft = State(initialValue: viewModel.settings)
        let hours = Double(viewModel.settings.dailyFocusGoalSeconds) / 3600.0
        _dailyGoalHoursText = State(
            initialValue: hours.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(hours)) : String(format: "%.1f", hours)
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Settings")
                        .font(.title3.weight(.semibold))
                    Text("Appearance, study preferences, iCloud sync, and local reset.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(isSaving ? "Saving…" : "Save Preferences") {
                    Task { await commitPreferences() }
                }
                .buttonStyle(FocusMacPrimaryButtonStyle(palette: palette))
                .disabled(isSaving)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)

            Divider()

            Form {
                Section("Appearance") {
                    Picker("Color Mode", selection: Binding(
                        get: { draft.appearanceMode },
                        set: { newValue in
                            draft.appearanceMode = newValue
                            appearanceStore.appearanceMode = newValue
                        }
                    )) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 8)], spacing: 8) {
                        ForEach(AppThemeColor.allCases) { colorOption in
                            Button {
                                draft.themeColor = colorOption
                                appearanceStore.themeColor = colorOption
                            } label: {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(AppAppearanceStore.color(for: colorOption))
                                        .frame(width: 16, height: 16)
                                    Text(colorOption.displayName)
                                        .font(.caption.weight(draft.themeColor == colorOption ? .semibold : .regular))
                                        .lineLimit(1)
                                    Spacer()
                                    if draft.themeColor == colorOption {
                                        Image(systemName: "checkmark")
                                            .font(.caption2.weight(.bold))
                                    }
                                }
                                .padding(8)
                                .background(
                                    draft.themeColor == colorOption
                                        ? AppAppearanceStore.color(for: colorOption).opacity(0.14)
                                        : Color.secondary.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 8)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Picker("Text Size", selection: Binding(
                        get: { draft.fontScale },
                        set: { newValue in
                            draft.fontScale = newValue
                            appearanceStore.fontScale = newValue
                        }
                    )) {
                        ForEach(AppFontScale.allCases) { scale in
                            Text(scale.displayName).tag(scale)
                        }
                    }
                    .pickerStyle(.segmented)

                    Toggle("Show Seconds on Countdown", isOn: Binding(
                        get: { draft.showTimerSeconds },
                        set: { newValue in
                            draft.showTimerSeconds = newValue
                            appearanceStore.showTimerSeconds = newValue
                        }
                    ))
                }

                Section("Study Targets & Focus") {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            Text("Daily Goal:")
                            goalPresetButtons
                            TextField("Hours", text: $dailyGoalHoursText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 72)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                goalPresetButtons
                            }
                            TextField("Custom Goal (hours)", text: $dailyGoalHoursText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 140)
                        }
                    }

                    Stepper("Default Session: \(draft.defaultSessionMinutes)m", value: $draft.defaultSessionMinutes, in: 5...180, step: 5)
                    Stepper("Default Break: \(draft.defaultBreakMinutes)m", value: $draft.defaultBreakMinutes, in: 0...45, step: 5)

                    Picker("Day Rollover Hour", selection: $draft.calendarDayResetHour) {
                        ForEach(0...6, id: \.self) { hour in
                            Text(String(format: "%02d:00", hour)).tag(hour)
                        }
                    }

                    Picker("DSA Revision Spacing", selection: $draft.revisionPreset) {
                        ForEach(DSARevisionPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }

                    Toggle("Strict Mode (Confirm Cancel)", isOn: $draft.strictMode)
                    Toggle("Notifications (Session End & 20m Pre-Study Alerts)", isOn: $draft.notificationsEnabled)
                }

                Section("iCloud Sync (Private Database)") {
                    LabeledContent("Container", value: CloudSyncConstants.containerIdentifier)
                    LabeledContent(
                        "Status",
                        value: isCloudKitEntitled
                            ? cloudSyncViewModel.status.summaryText
                            : "Local-only build — requires Apple Developer Mac provisioning profile"
                    )
                    if let lastSyncedAt = cloudSyncViewModel.lastSyncedAt {
                        LabeledContent("Last Synced", value: lastSyncedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                    if cloudSyncViewModel.pendingCount > 0 {
                        LabeledContent("Queued Changes", value: "\(cloudSyncViewModel.pendingCount)")
                    }
                    Button {
                        Task { await cloudSyncViewModel.syncNow() }
                    } label: {
                        Text(cloudSyncViewModel.isSyncing ? "Syncing…" : (cloudSyncViewModel.isQuotaPaused ? "Retry Upload" : "Sync Now"))
                    }
                    .disabled(cloudSyncViewModel.isSyncing || !isCloudKitEntitled)

                    Text(
                        isCloudKitEntitled
                            ? "Screen Time app blocking and FamilyControls remain exclusively on your iPhone. Study boards, lectures, notes, DSA sheets, and sessions sync automatically between iPhone and Mac."
                            : "To enable Mac <-> iPhone CloudKit sync: open Focus/Focus.xcodeproj in Xcode -> select Focus-Mac target -> Signing & Capabilities -> register your Mac device, then rebuild with ./Focus/Scripts/build_mac_dmg.sh --signed."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                if let diagnostics {
                    Section("Local Storage Summary") {
                        LabeledContent("Subjects", value: "\(diagnostics.subjectsCount)")
                        LabeledContent("Lectures", value: "\(diagnostics.lecturesCount)")
                        LabeledContent("DSA Problems", value: "\(diagnostics.dsaProblemsCount)")
                        LabeledContent("Sessions", value: "\(diagnostics.sessionsCount)")
                        LabeledContent("Storage Folder", value: diagnostics.storageDescription)
                            .lineLimit(2)
                    }
                }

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
                    Text("Erases local SwiftData records, lecture caches, coding profiles, and sync state on this Mac. Does not delete records stored on iCloud.")
                }
            }
            .formStyle(.grouped)
        }
        .task {
            draft = viewModel.settings
            diagnostics = await loadDiagnostics()
            await cloudSyncViewModel.refreshStatus()
        }
        .alert("Clear All Local Data on This Mac?", isPresented: $isShowingClearDataConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Data", role: .destructive) {
                Task { await performClear() }
            }
        } message: {
            Text("This permanently erases all local subjects, boards, tasks, lectures, notes, DSA sheets, sessions, coding profiles, and cached sync state on this Mac. Data already synced to iCloud Private Database is preserved.")
        }
    }

    @ViewBuilder
    private var goalPresetButtons: some View {
        ForEach([4, 6, 8, 10], id: \.self) { hours in
            let selected = draft.dailyFocusGoalSeconds == hours * 3600
            Button {
                dailyGoalHoursText = "\(hours)"
                draft.dailyFocusGoalSeconds = hours * 3600
            } label: {
                Text("\(hours)h")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .foregroundStyle(selected ? .white : palette.primaryInk)
                    .background(
                        selected ? AppAppearanceStore.color(for: draft.themeColor) : palette.elevatedSurface,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private func commitPreferences() async {
        isSaving = true
        defer { isSaving = false }
        if let parsedHours = Double(dailyGoalHoursText.replacingOccurrences(of: ",", with: ".")),
           parsedHours >= 0.25 {
            draft.dailyFocusGoalSeconds = max(900, Int((parsedHours * 3600).rounded()))
        }
        appearanceStore.apply(settings: draft)
        await viewModel.updateSettings(draft)
    }

    private func performClear() async {
        isClearingLocalData = true
        clearDataStatusMessage = nil
        defer { isClearingLocalData = false }

        if let errorText = await onClearLocalData() {
            clearDataSucceeded = false
            clearDataStatusMessage = "Could not clear all local data: \(errorText)"
        } else {
            clearDataSucceeded = true
            clearDataStatusMessage = "All local Mac study data and caches were erased."
            diagnostics = await loadDiagnostics()
            draft = viewModel.settings
            dailyGoalHoursText = "6"
        }
    }
}
