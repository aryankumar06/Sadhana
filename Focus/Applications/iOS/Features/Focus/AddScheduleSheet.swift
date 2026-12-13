import FocusCore
import SwiftUI

struct AddScheduleSheet: View {
    @Environment(\.dismiss) private var dismiss

    let existingSchedule: FocusScheduleDTO?
    let subjects: [SubjectDTO]
    let onSave: (CreateFocusScheduleInput) -> Void

    @State private var title: String
    @State private var mode: StudySessionMode
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var weekdaysMask: Int
    @State private var isEnabled: Bool
    @State private var selectedSubjectID: UUID?

    private let weekdayLabels = ["S", "M", "T", "W", "T", "F", "S"]

    init(
        existingSchedule: FocusScheduleDTO?,
        subjects: [SubjectDTO],
        onSave: @escaping (CreateFocusScheduleInput) -> Void
    ) {
        self.existingSchedule = existingSchedule
        self.subjects = subjects
        self.onSave = onSave

        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let startDate = cal.date(
            bySettingHour: existingSchedule?.startHour ?? 9,
            minute: existingSchedule?.startMinute ?? 0,
            second: 0,
            of: today
        ) ?? today
        let endDate = cal.date(
            bySettingHour: existingSchedule?.endHour ?? 12,
            minute: existingSchedule?.endMinute ?? 0,
            second: 0,
            of: today
        ) ?? today

        _title = State(initialValue: existingSchedule?.title ?? "")
        _mode = State(initialValue: existingSchedule?.mode ?? .deepStudy)
        _startTime = State(initialValue: startDate)
        _endTime = State(initialValue: endDate)
        _weekdaysMask = State(initialValue: existingSchedule?.weekdaysMask ?? FocusScheduleDTO.allWeekdaysMask)
        _isEnabled = State(initialValue: existingSchedule?.isEnabled ?? true)
        _selectedSubjectID = State(initialValue: existingSchedule?.subjectID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Schedule") {
                    TextField("Title (e.g. Morning Deep Work)", text: $title)
                    Picker("Study Mode", selection: $mode) {
                        ForEach(StudySessionMode.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    DatePicker("Starts", selection: $startTime, displayedComponents: .hourAndMinute)
                    DatePicker("Ends", selection: $endTime, displayedComponents: .hourAndMinute)
                    Toggle("Enabled", isOn: $isEnabled)
                }

                Section("Days") {
                    HStack(spacing: 8) {
                        ForEach(0..<7, id: \.self) { index in
                            let bit = 1 << index
                            let isSelected = (weekdaysMask & bit) != 0
                            Button(weekdayLabels[index]) {
                                if isSelected {
                                    weekdaysMask &= ~bit
                                } else {
                                    weekdaysMask |= bit
                                }
                            }
                            .buttonStyle(.bordered)
                            .tint(isSelected ? .accentColor : .secondary)
                        }
                    }
                    Text("Intervals shorter than 15 minutes may be rejected by DeviceActivity on device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if !subjects.isEmpty {
                    Section("Optional Link") {
                        Picker("Subject", selection: $selectedSubjectID) {
                            Text("None").tag(Optional<UUID>.none)
                            ForEach(subjects) { subject in
                                Text(subject.name).tag(Optional(subject.id))
                            }
                        }
                    }
                }
            }
            .focusWarmListCanvas()
            .navigationTitle(existingSchedule == nil ? "New Schedule" : "Edit Schedule")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cal = Calendar.current
                        let startComps = cal.dateComponents([.hour, .minute], from: startTime)
                        let endComps = cal.dateComponents([.hour, .minute], from: endTime)
                        onSave(
                            CreateFocusScheduleInput(
                                title: title,
                                mode: mode,
                                startHour: startComps.hour ?? 9,
                                startMinute: startComps.minute ?? 0,
                                endHour: endComps.hour ?? 12,
                                endMinute: endComps.minute ?? 0,
                                weekdaysMask: weekdaysMask,
                                isEnabled: isEnabled,
                                subjectID: selectedSubjectID
                            )
                        )
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || weekdaysMask == 0)
                }
            }
        }
    }
}
