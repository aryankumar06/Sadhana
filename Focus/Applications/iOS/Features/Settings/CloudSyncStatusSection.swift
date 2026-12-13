import FocusCore
import SwiftUI

struct CloudSyncStatusSection: View {
    @Bindable var viewModel: CloudSyncStatusViewModel

    var body: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: statusIconName)
                    .foregroundStyle(statusColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.status.summaryText)
                        .font(.subheadline.weight(.medium))
                    if let lastSyncedAt = viewModel.lastSyncedAt {
                        Text("Last synced \(lastSyncedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if viewModel.pendingCount > 0 {
                LabeledContent("Queued changes") {
                    Text("\(viewModel.pendingCount)")
                        .monospacedDigit()
                }
            }

            Button {
                Task { await viewModel.syncNow() }
            } label: {
                HStack {
                    Text(viewModel.isQuotaPaused ? "Retry Upload After Freeing Storage" : "Sync Now")
                    if viewModel.isSyncing {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(viewModel.isSyncing)

            Text("Screen Time permissions, selected apps, and active shields remain local to this iPhone.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } header: {
            Text("iCloud Sync (Private Database)")
        }
        .task {
            await viewModel.refreshStatus()
        }
    }

    private var statusIconName: String {
        switch viewModel.status {
        case .idle: "icloud"
        case .syncing: "arrow.triangle.2.circlepath.icloud"
        case .offline: "icloud.slash"
        case .accountUnavailable: "person.crop.circle.badge.exclamationmark"
        case .quotaExceeded: "exclamationmark.icloud"
        case .failed: "xmark.icloud"
        }
    }

    private var statusColor: Color {
        switch viewModel.status {
        case .idle: .green
        case .syncing: .accentColor
        case .offline, .accountUnavailable, .quotaExceeded: .orange
        case .failed: .red
        }
    }
}
