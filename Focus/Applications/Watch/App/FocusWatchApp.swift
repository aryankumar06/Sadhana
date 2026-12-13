import SwiftUI

@main
struct FocusWatchApp: App {
    @State private var viewModel = WatchFocusViewModel()

    var body: some Scene {
        WindowGroup {
            WatchRootView(viewModel: viewModel)
        }
    }
}
