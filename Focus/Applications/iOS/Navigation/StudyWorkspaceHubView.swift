import SwiftUI

struct StudyWorkspaceHubView: View {
    enum Segment: String, CaseIterable, Identifiable {
        case subjects = "Subjects"
        case boards = "Boards"

        var id: String { rawValue }
    }

    let subjectsViewModel: SubjectsViewModel
    let boardsHubViewModel: BoardsHubViewModel

    @State private var selectedSegment: Segment = .subjects

    var body: some View {
        Group {
            switch selectedSegment {
            case .subjects:
                SubjectsView(viewModel: subjectsViewModel)
            case .boards:
                BoardsHubView(viewModel: boardsHubViewModel)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Workspace", selection: $selectedSegment) {
                    ForEach(Segment.allCases) { segment in
                        Text(segment.rawValue).tag(segment)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 220)
            }
        }
    }
}
