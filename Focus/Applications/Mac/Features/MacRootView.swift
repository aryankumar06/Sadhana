import FocusCore
import SwiftUI

enum MacSidebarDestination: String, CaseIterable, Identifiable {
    case today
    case notes
    case focus
    case lectures
    case dsa
    case subjects
    case boards
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .notes: "Notes"
        case .focus: "Focus"
        case .lectures: "Lectures"
        case .dsa: "DSA"
        case .subjects: "Subjects"
        case .boards: "Boards"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "calendar.day.timeline.left"
        case .notes: "note.text"
        case .focus: "timer"
        case .lectures: "play.rectangle.fill"
        case .dsa: "point.3.connected.trianglepath.dotted"
        case .subjects: "books.vertical.fill"
        case .boards: "rectangle.3.group.fill"
        case .settings: "gearshape.fill"
        }
    }
}

struct MacRootView: View {
    @Bindable var environment: MacAppEnvironment
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    @State private var selection: MacSidebarDestination? = .today
    @State private var selectedLectureID: UUID?
    @State private var selectedSubjectFilterID: UUID?

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
    }

    var body: some View {
        NavigationSplitView {
            sidebarContent
        } detail: {
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasBackground)
                .navigationTitle((selection ?? .today).title)
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    Task { await environment.syncAllNow() }
                } label: {
                    Label(
                        environment.cloudSyncStatusViewModel.isSyncing ? "Syncing…" : "Sync",
                        systemImage: environment.cloudSyncStatusViewModel.isSyncing
                            ? "arrow.triangle.2.circlepath"
                            : (environment.isCloudKitEntitled ? "icloud.and.arrow.up.and.down" : "icloud.slash")
                    )
                    .labelStyle(.titleAndIcon)
                }
                .disabled(environment.cloudSyncStatusViewModel.isSyncing)
                .help(
                    environment.isCloudKitEntitled
                        ? "Sync study progress, lectures, notes, and DSA sheets with iCloud (⌘R)"
                        : "Local build: sign Focus-Mac with your Apple Developer team in Xcode to enable iCloud sync"
                )
            }
        }
    }

    private var sidebarContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                FocusAppIconBadge(
                    variant: environment.appearanceStore.themeColor == .saffron ? .obsidian : .saffron,
                    size: 28
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text("Focus")
                        .font(.headline.weight(.semibold))
                    Text("Study & Notes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if let active = environment.sessionViewModel.activeSession, active.state.isOngoing {
                Button {
                    selection = .focus
                } label: {
                    TimelineView(.periodic(from: .now, by: environment.appearanceStore.showTimerSeconds ? 1 : 15)) { timeline in
                        let remaining = active.remainingIntervalSeconds(at: timeline.date)
                        HStack(spacing: 8) {
                            Circle()
                                .fill(active.state == .onBreak ? palette.breakMint : palette.dialAccent)
                                .frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(active.state == .onBreak ? "On Break" : (active.title.isEmpty ? active.mode.displayName : active.title))
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Text(StudySessionStateMachine.formatCountdown(remaining, showSeconds: environment.appearanceStore.showTimerSeconds))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(palette.cardSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(palette.cardBorder, lineWidth: 0.7)
                        )
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }

            List(MacSidebarDestination.allCases, selection: $selection) { item in
                Label(item.title, systemImage: item.systemImage)
                    .tag(item)
            }
            .listStyle(.sidebar)

            Divider()

            Button {
                selection = .settings
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: syncIcon)
                        .foregroundStyle(syncColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(syncSummaryLabel)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                        Text("Blocking stays on iPhone")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .navigationSplitViewColumnWidth(min: 195, ideal: 215, max: 250)
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selection ?? .today {
        case .today:
            MacDashboardView(
                viewModel: environment.dashboardViewModel,
                sessionViewModel: environment.sessionViewModel,
                appearanceStore: environment.appearanceStore,
                isCloudKitEntitled: environment.isCloudKitEntitled,
                onOpenSettings: { selection = .settings },
                onOpenFocus: { selection = .focus },
                onOpenLecture: { lectureID in
                    selectedLectureID = lectureID
                    selection = .lectures
                },
                onOpenDSA: { selection = .dsa },
                onOpenBoards: { selection = .boards }
            )
        case .notes:
            MacNotesView(
                viewModel: environment.notesViewModel,
                onDidMutateNote: {
                    if environment.isCloudKitEntitled {
                        await environment.cloudSyncStatusViewModel.syncNow()
                    }
                    await environment.dashboardViewModel.load()
                    await environment.lecturesViewModel.load()
                }
            )
        case .focus:
            MacFocusTimerView(
                viewModel: environment.sessionViewModel,
                appearanceStore: environment.appearanceStore
            )
        case .lectures:
            MacLecturesView(
                viewModel: environment.lecturesViewModel,
                preselectedLectureID: $selectedLectureID,
                onDidMutateLecture: {
                    if environment.isCloudKitEntitled {
                        await environment.cloudSyncStatusViewModel.syncNow()
                    }
                    await environment.dashboardViewModel.load()
                }
            )
        case .dsa:
            MacDSAView(
                viewModel: environment.dsaSheetsViewModel,
                onDidMutateDSA: {
                    if environment.isCloudKitEntitled {
                        await environment.cloudSyncStatusViewModel.syncNow()
                    }
                    await environment.dashboardViewModel.load()
                }
            )
        case .subjects:
            MacSubjectsView(
                viewModel: environment.subjectsViewModel,
                onOpenSubjectBoards: { subjectID in
                    selectedSubjectFilterID = subjectID
                    selection = .boards
                },
                onDidMutate: {
                    if environment.isCloudKitEntitled {
                        await environment.cloudSyncStatusViewModel.syncNow()
                    }
                    await environment.dashboardViewModel.load()
                }
            )
        case .boards:
            MacBoardsView(
                viewModel: environment.boardsHubViewModel,
                subjectFilterID: $selectedSubjectFilterID,
                onDidMutate: {
                    if environment.isCloudKitEntitled {
                        await environment.cloudSyncStatusViewModel.syncNow()
                    }
                    await environment.dashboardViewModel.load()
                }
            )
        case .settings:
            MacSettingsView(
                viewModel: environment.dashboardViewModel,
                appearanceStore: environment.appearanceStore,
                cloudSyncViewModel: environment.cloudSyncStatusViewModel,
                isCloudKitEntitled: environment.isCloudKitEntitled,
                loadDiagnostics: { await environment.loadLocalDiagnostics() },
                onClearLocalData: { await environment.performClearLocalData() }
            )
        }
    }

    private var syncSummaryLabel: String {
        guard environment.isCloudKitEntitled else {
            return "iCloud needs Xcode Mac signing"
        }
        return environment.cloudSyncStatusViewModel.status.summaryText
    }

    private var syncIcon: String {
        guard environment.isCloudKitEntitled else {
            return "exclamationmark.icloud"
        }
        switch environment.cloudSyncStatusViewModel.status {
        case .idle: return "checkmark.icloud"
        case .syncing: return "arrow.triangle.2.circlepath.icloud"
        case .offline: return "icloud.slash"
        case .accountUnavailable: return "person.crop.circle.badge.exclamationmark"
        case .quotaExceeded: return "exclamationmark.icloud"
        case .failed: return "xmark.icloud"
        }
    }

    private var syncColor: Color {
        guard environment.isCloudKitEntitled else {
            return .orange
        }
        switch environment.cloudSyncStatusViewModel.status {
        case .idle: return .green
        case .syncing: return accentColor
        case .offline, .accountUnavailable, .quotaExceeded: return .orange
        case .failed: return .red
        }
    }
}
