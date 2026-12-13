import FocusCore
import Foundation
import Observation

/// Coordinates Focus study sessions, recurring blocking schedules, settings, and live timer presentation.
@MainActor
@Observable
final class FocusSessionViewModel {
    private(set) var activeSession: StudySessionDTO?
    private(set) var recentSessions: [StudySessionDTO] = []
    private(set) var settings: FocusSettingsDTO
    private(set) var schedules: [FocusScheduleDTO] = []
    private(set) var authorizationState: AuthorizationState = .notDetermined
    private(set) var selectionSummary: LocalSelectionSummary = .empty()
    private(set) var hasSessionShields = false
    private(set) var activeScheduleIDs: [UUID] = []
    private(set) var todayFocusedSecondsFromEvents = 0
    private(set) var todayBreakSecondsFromEvents = 0

    private(set) var subjects: [SubjectDTO] = []
    private(set) var lectures: [LectureDTO] = []
    private(set) var dsaProblems: [DSAProblemDTO] = []
    private(set) var tasks: [StudyTaskDTO] = []

    private(set) var isLoading = false
    private(set) var isPerformingAction = false
    var errorMessage: String?
    var warningMessage: String?

    // Composer draft state
    var selectedMode: StudySessionMode = .deepStudy
    var selectedDurationMinutes = 90
    var selectedBreakMinutes = 15
    var selectedTargetCycles = 1
    var customTitle = ""
    var blockDistractions = false {
        didSet {
            if !isApplyingAutomaticBlockingDefault {
                hasUserEditedBlockingToggle = true
            }
        }
    }
    var breakShieldPolicy: BreakShieldPolicy = .liftSessionShields
    var selectedSubjectID: UUID?
    var selectedLectureID: UUID? {
        didSet {
            if selectedLectureID != nil {
                selectedDSAProblemID = nil
            }
        }
    }
    var selectedDSAProblemID: UUID? {
        didSet {
            if selectedDSAProblemID != nil {
                selectedLectureID = nil
            }
        }
    }
    var selectedTaskID: UUID?

    // Sheet & dialog triggers
    var isShowingSettingsSheet = false
    var isShowingAddScheduleSheet = false
    var editingSchedule: FocusScheduleDTO?
    var isShowingDSACompletionDialog = false
    var isShowingStrictCancelConfirmation = false

    @ObservationIgnored private let coordinator: SessionEngineCoordinator
    @ObservationIgnored private let sessionRepository: any StudySessionRepository
    @ObservationIgnored private let workspaceRepository: any StudyWorkspaceRepository
    @ObservationIgnored private let lectureRepository: any LectureRepository
    @ObservationIgnored private let dsaRepository: any DSARepository
    @ObservationIgnored private let selectionStore: (any AppSelectionPersisting)?
    @ObservationIgnored private let clock: any FocusClock
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let appearanceStore: AppAppearanceStore?
    @ObservationIgnored private let onDidMutateState: (@MainActor () async -> Void)?
    @ObservationIgnored private var hasAppliedInitialDefaults = false
    @ObservationIgnored private var hasUserEditedBlockingToggle = false
    @ObservationIgnored private var isApplyingAutomaticBlockingDefault = false

    init(
        coordinator: SessionEngineCoordinator,
        sessionRepository: any StudySessionRepository,
        workspaceRepository: any StudyWorkspaceRepository,
        lectureRepository: any LectureRepository,
        dsaRepository: any DSARepository,
        selectionStore: (any AppSelectionPersisting)? = nil,
        clock: any FocusClock = SystemFocusClock(),
        calendar: Calendar = .current,
        appearanceStore: AppAppearanceStore? = nil,
        onDidMutateState: (@MainActor () async -> Void)? = nil
    ) {
        self.coordinator = coordinator
        self.sessionRepository = sessionRepository
        self.workspaceRepository = workspaceRepository
        self.lectureRepository = lectureRepository
        self.dsaRepository = dsaRepository
        self.selectionStore = selectionStore
        self.clock = clock
        self.calendar = calendar
        self.appearanceStore = appearanceStore
        self.onDidMutateState = onDidMutateState
        let now = clock.now
        self.settings = FocusSettingsDTO(
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )
    }

    func onSceneBecameActive() async {
        do {
            let snapshot = try await coordinator.reconcileOnLaunch()
            applyEngineSnapshot(snapshot)
        } catch {
            errorMessage = error.localizedDescription
        }
        await load()
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let loadedSettings = try await sessionRepository.fetchSettings()
            settings = loadedSettings
            appearanceStore?.apply(settings: loadedSettings)

            let todayKey = StudySessionStateMachine.calendarDayKey(
                for: clock.now,
                resetHour: loadedSettings.calendarDayResetHour,
                calendar: calendar
            )

            async let fetchedActive = sessionRepository.fetchActiveSession()
            async let fetchedHistory = sessionRepository.fetchRecentSessions(limit: 20)
            async let fetchedSchedules = sessionRepository.fetchSchedules(includeDisabled: true)
            async let fetchedFocused = sessionRepository.fetchTotalFocusedSeconds(calendarDayKey: todayKey)
            async let fetchedBreak = sessionRepository.fetchTotalBreakSeconds(calendarDayKey: todayKey)
            async let fetchedSubjects = workspaceRepository.fetchSubjectSummaries(includeArchived: false)
            async let fetchedLectures = lectureRepository.fetchLectures(subjectID: nil)
            async let fetchedProblems = dsaRepository.fetchProblems(sheetID: nil)
            async let fetchedTasks = workspaceRepository.fetchTasks(subjectID: nil)

            let (
                active,
                history,
                allSchedules,
                focusedSeconds,
                breakSeconds,
                subjectSummaries,
                allLectures,
                allProblems,
                openTasks
            ) = try await (
                fetchedActive,
                fetchedHistory,
                fetchedSchedules,
                fetchedFocused,
                fetchedBreak,
                fetchedSubjects,
                fetchedLectures,
                fetchedProblems,
                fetchedTasks
            )

            activeSession = active
            recentSessions = history.filter { $0.state.isTerminal }
            schedules = allSchedules
            todayFocusedSecondsFromEvents = focusedSeconds
            todayBreakSecondsFromEvents = breakSeconds
            subjects = subjectSummaries.map(\.subject)
            lectures = allLectures
            dsaProblems = allProblems
            tasks = openTasks.filter { !$0.isCompleted }
            breakShieldPolicy = loadedSettings.breakShieldPolicy

            if let selectionStore, let loadedSelection = try? await selectionStore.loadSelectionSummary() {
                selectionSummary = loadedSelection.summary
            }

            if !hasAppliedInitialDefaults {
                hasAppliedInitialDefaults = true
                selectedDurationMinutes = loadedSettings.defaultSessionMinutes
                selectedBreakMinutes = loadedSettings.defaultBreakMinutes
            }

            // Re-sync auto-blocking whenever the user newly grants Screen Time access or selects apps,
            // unless the user manually toggled Distraction Blocking off/on during this session.
            if !hasUserEditedBlockingToggle {
                let canAutoBlock = loadedSettings.autoBlockOnFocusStart
                    && authorizationState.isAuthorized
                    && (selectionStore == nil || !selectionSummary.isEmpty)
                isApplyingAutomaticBlockingDefault = true
                blockDistractions = canAutoBlock
                isApplyingAutomaticBlockingDefault = false
            }

            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func selectMode(_ mode: StudySessionMode) {
        selectedMode = mode
        selectedDurationMinutes = mode.defaultBlockMinutes
        selectedBreakMinutes = mode.defaultBreakMinutes
        selectedTargetCycles = mode.defaultTargetCycles
        switch mode {
        case .lecture:
            selectedDSAProblemID = nil
        case .dsaPractice:
            selectedLectureID = nil
        case .pomodoro, .deepStudy, .revision, .custom:
            break
        }
    }

    /// Launches a Pomodoro session cleanly from Home or Focus shortcuts using owner blocking preferences.
    func startQuickPomodoro(
        blockMinutes: Int = 25,
        breakMinutes: Int = 5,
        cycles: Int = 4,
        title: String = "Pomodoro"
    ) async {
        selectedMode = .pomodoro
        selectedDurationMinutes = blockMinutes
        selectedBreakMinutes = breakMinutes
        selectedTargetCycles = cycles
        customTitle = title
        await startSession()
    }

    func startSession() async {
        isPerformingAction = true
        defer { isPerformingAction = false }

        let trimmedTitle = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTitle: String = if !trimmedTitle.isEmpty {
            trimmedTitle
        } else if let lectureID = selectedLectureID,
                  let lecture = lectures.first(where: { $0.id == lectureID }) {
            lecture.title
        } else if let problemID = selectedDSAProblemID,
                  let problem = dsaProblems.first(where: { $0.id == problemID }) {
            problem.title
        } else {
            selectedMode.displayName
        }

        let input = StartStudySessionInput(
            title: effectiveTitle,
            mode: selectedMode,
            blockMinutes: selectedDurationMinutes,
            breakMinutes: selectedBreakMinutes,
            targetCycles: selectedTargetCycles,
            blockDistractions: blockDistractions,
            breakShieldPolicy: breakShieldPolicy,
            source: .iphone,
            subjectID: selectedSubjectID,
            lectureID: selectedLectureID,
            dsaProblemID: selectedDSAProblemID,
            studyTaskID: selectedTaskID
        )

        do {
            let snapshot = try await coordinator.startSession(input)
            applyEngineSnapshot(snapshot)
            customTitle = ""
            errorMessage = nil
            await load()
            await onDidMutateState?()
        } catch {
            errorMessage = error.localizedDescription
            await load()
        }
    }

    func startBreak() async {
        isPerformingAction = true
        defer { isPerformingAction = false }

        do {
            let snapshot = try await coordinator.startBreak()
            applyEngineSnapshot(snapshot)
            errorMessage = nil
            await load()
            await onDidMutateState?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func resumeFromBreak() async {
        isPerformingAction = true
        defer { isPerformingAction = false }

        do {
            let snapshot = try await coordinator.resumeFocusBlock()
            applyEngineSnapshot(snapshot)
            errorMessage = nil
            await load()
            await onDidMutateState?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func requestCompleteAction() async {
        if let active = activeSession, active.mode == .dsaPractice, active.dsaProblemID != nil {
            isShowingDSACompletionDialog = true
        } else {
            await completeSession()
        }
    }

    func completeSession(
        dsaOutcome: DSAProblemStatus? = nil,
        incrementDSAAttempt: Bool = true
    ) async {
        guard let finishingSession = activeSession else { return }
        isPerformingAction = true
        defer { isPerformingAction = false }

        do {
            let snapshot = try await coordinator.finishSession(kind: .completed)
            applyEngineSnapshot(snapshot)

            if finishingSession.mode == .dsaPractice,
               let problemID = finishingSession.dsaProblemID {
                let savedSession = try? await sessionRepository.fetchSession(id: finishingSession.id)
                let recordedSeconds = savedSession?.focusedSeconds ?? finishingSession.liveFocusedSeconds(at: clock.now)
                if recordedSeconds > 0 || incrementDSAAttempt || dsaOutcome != nil {
                    _ = try await dsaRepository.recordPractice(
                        problemID: problemID,
                        additionalSeconds: recordedSeconds,
                        incrementAttempt: incrementDSAAttempt,
                        newStatus: dsaOutcome
                    )
                }
            }

            errorMessage = nil
            await load()
            await onDidMutateState?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func cancelSession() async {
        isPerformingAction = true
        defer { isPerformingAction = false }

        do {
            let snapshot = try await coordinator.finishSession(kind: .cancelled)
            applyEngineSnapshot(snapshot)
            errorMessage = nil
            await load()
            await onDidMutateState?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func updateSettings(_ newSettings: FocusSettingsDTO) async {
        do {
            let saved = try await sessionRepository.updateSettings(newSettings)
            settings = saved
            appearanceStore?.apply(settings: saved)
            breakShieldPolicy = saved.breakShieldPolicy
            blockDistractions = saved.autoBlockOnFocusStart && authorizationState.isAuthorized
            errorMessage = nil
            await load()
            await onDidMutateState?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createSchedule(_ input: CreateFocusScheduleInput) async {
        do {
            _ = try await coordinator.createSchedule(input)
            errorMessage = nil
            await onSceneBecameActive()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func updateSchedule(_ input: UpdateFocusScheduleInput) async {
        do {
            _ = try await coordinator.updateSchedule(input)
            errorMessage = nil
            await onSceneBecameActive()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func toggleScheduleEnabled(_ schedule: FocusScheduleDTO) async {
        await updateSchedule(
            UpdateFocusScheduleInput(
                id: schedule.id,
                title: schedule.title,
                mode: schedule.mode,
                startHour: schedule.startHour,
                startMinute: schedule.startMinute,
                endHour: schedule.endHour,
                endMinute: schedule.endMinute,
                weekdaysMask: schedule.weekdaysMask,
                isEnabled: !schedule.isEnabled,
                subjectID: schedule.subjectID,
                lectureID: schedule.lectureID,
                dsaProblemID: schedule.dsaProblemID
            )
        )
    }

    func deleteSchedule(id: UUID) async {
        do {
            try await coordinator.deleteSchedule(id: id)
            errorMessage = nil
            await onSceneBecameActive()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Presentation & Metrics (Strictly Separated)

    /// Actual focused seconds today, separating open focus interval from break time and planned time.
    func todayFocusedSeconds(at date: Date) -> Int {
        guard let active = activeSession, active.state == .active else {
            return todayFocusedSecondsFromEvents
        }
        let openFocusDelta = max(0, active.liveFocusedSeconds(at: date) - active.focusedSeconds)
        return todayFocusedSecondsFromEvents + openFocusDelta
    }

    /// Actual break seconds today. Never added into `todayFocusedSeconds(at:)`.
    func todayBreakSeconds(at date: Date) -> Int {
        guard let active = activeSession, active.state == .onBreak else {
            return todayBreakSecondsFromEvents
        }
        let openBreakDelta = max(0, active.liveBreakSeconds(at: date) - active.breakSeconds)
        return todayBreakSecondsFromEvents + openBreakDelta
    }

    func todayGoalFraction(at date: Date) -> Double {
        guard settings.dailyFocusGoalSeconds > 0 else { return 0 }
        return min(1.0, Double(todayFocusedSeconds(at: date)) / Double(settings.dailyFocusGoalSeconds))
    }

    func resolvedLinkLabel(for session: StudySessionDTO) -> String? {
        if let lectureID = session.lectureID,
           let lecture = lectures.first(where: { $0.id == lectureID }) {
            return "Lecture: \(lecture.title)"
        }
        if let problemID = session.dsaProblemID,
           let problem = dsaProblems.first(where: { $0.id == problemID }) {
            return "DSA: \(problem.title)"
        }
        if let subjectID = session.subjectID,
           let subject = subjects.first(where: { $0.id == subjectID }) {
            return "Subject: \(subject.name)"
        }
        if let taskID = session.studyTaskID,
           let task = tasks.first(where: { $0.id == taskID }) {
            return "Task: \(task.title)"
        }
        return nil
    }

    private func applyEngineSnapshot(_ snapshot: SessionEngineSnapshot) {
        activeSession = snapshot.activeSession
        authorizationState = snapshot.authorizationState
        hasSessionShields = snapshot.hasSessionShields
        activeScheduleIDs = snapshot.activeScheduleIDs
        warningMessage = snapshot.warningMessage
    }
}
