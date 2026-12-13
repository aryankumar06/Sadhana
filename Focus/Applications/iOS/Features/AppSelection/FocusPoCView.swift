import FamilyControls
import FocusCore
import SwiftUI

struct FocusPoCView: View {
    @Bindable var viewModel: FocusPoCViewModel
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            statusSection
            if let message = viewModel.errorMessage {
                errorSection(message)
            }
            authorizationSection
            selectionSection
            enforcementSection
            diagnosticsSection
        }
        .focusWarmListCanvas()
        .familyActivityPicker(
            isPresented: $viewModel.isPickerPresented,
            selection: $viewModel.selection
        )
    }

    // MARK: - Status

    private var statusSection: some View {
        Section {
            Label(
                viewModel.isBlockingActive ? "Blocking Active" : "Blocking Inactive",
                systemImage: viewModel.isBlockingActive ? "lock.fill" : "lock.open"
            )
            .font(.title2.weight(.semibold))
            .padding(.vertical, 4)

            LabeledContent("Screen Time access", value: viewModel.authorizationTitle)

            if viewModel.isBlockingActive, let startedAt = viewModel.blockingStartedAt {
                LabeledContent("Started") {
                    Text(startedAt, format: .dateTime.month().day().hour().minute())
                }
            }
        }
    }

    private func errorSection(_ message: String) -> some View {
        Section {
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
        }
    }

    // MARK: - Authorization

    private var authorizationSection: some View {
        Section {
            switch viewModel.authorizationState {
            case .approved:
                Label("Screen Time access granted", systemImage: "checkmark.circle")
            case .notDetermined:
                Button("Authorize Screen Time") {
                    Task { await viewModel.requestAuthorization() }
                }
                .disabled(viewModel.isWorking)
            case .denied:
                Text("Screen Time access is off for Focus. Open Settings, choose Screen Time, and allow Focus. Then return to this screen.")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                Button("Try Again") {
                    Task { await viewModel.requestAuthorization() }
                }
                .disabled(viewModel.isWorking)
            case .unavailable(let reason):
                Text(reason)
                Button("Try Again") {
                    Task { await viewModel.requestAuthorization() }
                }
                .disabled(viewModel.isWorking)
            case .failed(let message):
                Text(message)
                Button("Try Again") {
                    Task { await viewModel.requestAuthorization() }
                }
                .disabled(viewModel.isWorking)
            }
        } header: {
            Text("Screen Time Authorization")
        } footer: {
            Text("Focus asks only for your own Screen Time access on this iPhone.")
        }
    }

    // MARK: - Selection

    private var selectionSection: some View {
        Section {
            Button(viewModel.hasSelection ? "Edit Selection" : "Choose Apps and Websites") {
                viewModel.presentPicker()
            }
            .disabled(!viewModel.canChooseApps)

            LabeledContent("Apps", value: "\(viewModel.selectionSummary.applicationCount)")
            LabeledContent("Categories", value: "\(viewModel.selectionSummary.categoryCount)")
            LabeledContent("Websites", value: "\(viewModel.selectionSummary.webDomainCount)")

            LabeledContent("Stored in") {
                Text(viewModel.storageDescription)
                    .multilineTextAlignment(.trailing)
            }

            Button("Clear Selection", role: .destructive) {
                Task { await viewModel.clearSelection() }
            }
            .disabled(!viewModel.hasSelection || viewModel.isWorking)
        } header: {
            Text("Apps to Block")
        } footer: {
            if !viewModel.isAuthorized {
                Text("Authorize Screen Time to choose apps.")
            } else if viewModel.isUsingFallbackStorage {
                Text("Your selection is stored only on this iPhone, in app-private storage.")
            } else {
                Text("Your selection is stored only on this iPhone.")
            }
        }
    }

    // MARK: - Enforcement

    private var enforcementSection: some View {
        Section {
            if viewModel.isBlockingActive {
                Button("Stop Blocking", role: .destructive) {
                    Task { await viewModel.stopBlocking() }
                }
                .disabled(!viewModel.canStopBlocking)
            } else {
                Button("Start Blocking") {
                    Task { await viewModel.startBlocking() }
                }
                .disabled(!viewModel.canStartBlocking)
            }
        } header: {
            Text("Blocking")
        } footer: {
            if let hint = viewModel.startBlockingHint {
                Text(hint)
            } else {
                Text("Applying Screen Time shields on iPhone blocks launching selected apps and suppresses their notification banners while active.")
            }
        }
    }

    // MARK: - Diagnostics

    private var diagnosticsSection: some View {
        Section {
            LabeledContent("Last check") {
                Text(viewModel.lastReconciliationDescription)
                    .multilineTextAlignment(.trailing)
            }
            if viewModel.isRunningOnSimulator {
                Text("This is the iOS Simulator. Screen Time blocking cannot be verified here; run on a physical iPhone to confirm that selected apps are actually shielded.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Diagnostics")
        }
    }
}
