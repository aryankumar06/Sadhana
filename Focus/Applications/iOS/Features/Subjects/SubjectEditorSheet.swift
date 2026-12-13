import FocusCore
import SwiftUI

enum SubjectVisualStyle {
    static let colorTokens: [(token: String, label: String, color: Color)] = [
        ("blue", "Blue", .blue),
        ("indigo", "Indigo", .indigo),
        ("teal", "Teal", .teal),
        ("green", "Green", .green),
        ("orange", "Orange", .orange),
        ("red", "Red", .red),
        ("gray", "Gray", .gray),
    ]

    static let symbolChoices: [String] = [
        "book",
        "cpu",
        "cylinder.split.1x2",
        "network",
        "cube",
        "memorychip",
        "point.3.connected.trianglepath.dotted",
        "square.stack.3d.up",
        "terminal",
        "doc.text",
    ]

    static func color(for token: String) -> Color {
        colorTokens.first(where: { $0.token == token })?.color ?? .secondary
    }
}

struct SubjectEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let existingSubject: SubjectDTO?
    let onSave: (CreateSubjectInput, SubjectDTO?) async -> Bool

    @State private var name: String
    @State private var details: String
    @State private var colorToken: String
    @State private var symbolName: String
    @State private var priority: StudyPriority
    @State private var hasTargetDate: Bool
    @State private var targetDate: Date
    @State private var targetHoursText: String
    @State private var isSaving = false

    init(
        existingSubject: SubjectDTO? = nil,
        onSave: @escaping (CreateSubjectInput, SubjectDTO?) async -> Bool
    ) {
        self.existingSubject = existingSubject
        self.onSave = onSave
        _name = State(initialValue: existingSubject?.name ?? "")
        _details = State(initialValue: existingSubject?.details ?? "")
        _colorToken = State(initialValue: existingSubject?.colorToken ?? "blue")
        _symbolName = State(initialValue: existingSubject?.symbolName ?? "book")
        _priority = State(initialValue: existingSubject?.priority ?? .medium)
        _hasTargetDate = State(initialValue: existingSubject?.targetCompletionDate != nil)
        _targetDate = State(initialValue: existingSubject?.targetCompletionDate ?? Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date())
        if let hours = existingSubject?.targetStudyHours {
            _targetHoursText = State(initialValue: hours.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(hours))" : "\(hours)")
        } else {
            _targetHoursText = State(initialValue: "")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Subject") {
                    TextField("Name (e.g. Operating Systems)", text: $name)
                    TextField("Notes or scope", text: $details, axis: .vertical)
                        .lineLimit(2...5)
                }

                Section("Priority & Goals") {
                    Picker("Priority", selection: $priority) {
                        ForEach(StudyPriority.allCases, id: \.self) { level in
                            Text(level.displayName).tag(level)
                        }
                    }

                    Toggle("Target Completion Date", isOn: $hasTargetDate)
                    if hasTargetDate {
                        DatePicker("Target Date", selection: $targetDate, displayedComponents: .date)
                    }

                    TextField("Target Study Hours (optional)", text: $targetHoursText)
                        .keyboardType(.decimalPad)
                }

                Section("Appearance") {
                    Picker("Color", selection: $colorToken) {
                        ForEach(SubjectVisualStyle.colorTokens, id: \.token) { entry in
                            Label(entry.label, systemImage: "circle.fill")
                                .foregroundStyle(entry.color)
                                .tag(entry.token)
                        }
                    }

                    Picker("Symbol", selection: $symbolName) {
                        ForEach(SubjectVisualStyle.symbolChoices, id: \.self) { symbol in
                            Label(symbol, systemImage: symbol).tag(symbol)
                        }
                    }
                }
            }
            .focusWarmListCanvas()
            .navigationTitle(existingSubject == nil ? "New Subject" : "Edit Subject")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        let parsedHours = Double(targetHoursText.trimmingCharacters(in: .whitespacesAndNewlines))
        let resolvedDate = hasTargetDate ? targetDate : nil

        if var existing = existingSubject {
            existing.name = name
            existing.details = details
            existing.colorToken = colorToken
            existing.symbolName = symbolName
            existing.priority = priority
            existing.targetCompletionDate = resolvedDate
            existing.targetStudyHours = parsedHours
            if await onSave(CreateSubjectInput(name: name), existing) {
                dismiss()
            }
        } else {
            let input = CreateSubjectInput(
                name: name,
                details: details,
                colorToken: colorToken,
                symbolName: symbolName,
                priority: priority,
                targetCompletionDate: resolvedDate,
                targetStudyHours: parsedHours
            )
            if await onSave(input, nil) {
                dismiss()
            }
        }
    }
}
