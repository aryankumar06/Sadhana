import FocusCore
import SwiftUI

/// Calm, structured 3-step onboarding explaining Focus's local-first study workspace,
/// individual Screen Time blocking, daily study target, and optional Private iCloud sync.
struct OnboardingSheet: View {
    @Bindable var appearanceStore: AppAppearanceStore
    let dashboardViewModel: DashboardViewModel
    let blockingViewModel: FocusPoCViewModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var currentPage = 0
    @State private var selectedGoalHours: Int
    @State private var isSavingGoal = false

    private let goalHourOptions = [4, 6, 8, 10]

    init(
        appearanceStore: AppAppearanceStore,
        dashboardViewModel: DashboardViewModel,
        blockingViewModel: FocusPoCViewModel
    ) {
        self.appearanceStore = appearanceStore
        self.dashboardViewModel = dashboardViewModel
        self.blockingViewModel = blockingViewModel
        let currentHours = max(1, Int((Double(dashboardViewModel.settings.dailyFocusGoalSeconds) / 3600.0).rounded()))
        _selectedGoalHours = State(initialValue: [4, 6, 8, 10].contains(currentHours) ? currentHours : 6)
    }

    private var palette: FocusThemePalette {
        FocusThemePalette(colorScheme: colorScheme, accentColor: appearanceStore.accentColor)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                palette.canvasBackground
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    TabView(selection: $currentPage) {
                        workspacePage
                            .tag(0)
                        screenTimePage
                            .tag(1)
                        goalAndSyncPage
                            .tag(2)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))

                    VStack(spacing: 14) {
                        HStack(spacing: 8) {
                            ForEach(0..<3, id: \.self) { index in
                                Capsule()
                                    .fill(index == currentPage ? palette.dialAccent : palette.timelineDash)
                                    .frame(width: index == currentPage ? 20 : 7, height: 7)
                                    .animation(.snappy(duration: 0.2), value: currentPage)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Step \(currentPage + 1) of 3")

                        bottomActionBar
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
                    .padding(.bottom, 22)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Skip") {
                        completeAndClose()
                    }
                    .foregroundStyle(palette.secondaryInk)
                }
            }
        }
        .preferredColorScheme(appearanceStore.preferredColorScheme)
        .tint(appearanceStore.accentColor)
        .applyFocusFontScale(appearanceStore.fontScale)
        .interactiveDismissDisabled()
    }

    // MARK: - Pages

    private var workspacePage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                headerIcon("books.vertical.fill", tint: palette.dialAccent)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Study without losing the plot.")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.primaryInk)

                    Text("Keep notes, long YouTube lectures, DSA sheets, and Screen Time blocks in one place, offline-first.")
                        .font(.subheadline)
                        .lineSpacing(3)
                        .foregroundStyle(palette.secondaryInk)
                }

                VStack(alignment: .leading, spacing: 12) {
                    featureRow(
                        icon: "rectangle.3.group",
                        title: "Subjects & Kanban Boards",
                        detail: "Track syllabus tasks offline with single-source-of-truth completion."
                    )
                    Divider()
                    featureRow(
                        icon: "play.rectangle",
                        title: "Long-Form Lectures & Notes",
                        detail: "Log manual timestamps, resume links, and autosaved bullet notes."
                    )
                    Divider()
                    featureRow(
                        icon: "point.3.connected.trianglepath.dotted",
                        title: "Curated DSA Sheets & Revisions",
                        detail: "Practice Striver A2Z, Blind 75, and NeetCode 150 with spaced revisions."
                    )
                }
                .focusWarmCard(palette: palette, cornerRadius: 20, padding: 16)
            }
            .padding(24)
        }
    }

    private var screenTimePage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                headerIcon("shield.checkered", tint: palette.dialAccent)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Personal distraction blocking.")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.primaryInk)

                    Text("Focus uses Apple's individual Screen Time authorization so only you choose which distracting apps are shielded during study blocks.")
                        .font(.subheadline)
                        .lineSpacing(3)
                        .foregroundStyle(palette.secondaryInk)
                }

                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Screen Time Access")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(palette.primaryInk)
                            Text(blockingViewModel.authorizationTitle)
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                        Spacer()
                        FocusStatusPill(
                            text: blockingViewModel.isAuthorized ? "Ready" : "Optional Now",
                            systemImage: blockingViewModel.isAuthorized ? "checkmark.circle.fill" : "lock.shield",
                            foreground: blockingViewModel.isAuthorized ? palette.breakMint : palette.dialAccent,
                            background: (blockingViewModel.isAuthorized ? palette.breakMint : palette.dialAccent).opacity(0.14)
                        )
                    }

                    if blockingViewModel.authorizationState == .notDetermined {
                        Button {
                            Task { await blockingViewModel.requestAuthorization() }
                        } label: {
                            Text("Grant Individual Screen Time Access")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(palette.espressoSurface, in: Capsule())
                                .foregroundStyle(palette.espressoForeground)
                        }
                        .buttonStyle(.plain)
                        .disabled(blockingViewModel.isWorking)
                    }

                    Text("Your app selections stay encrypted on this iPhone inside App Group storage and never leave your device.")
                        .font(.caption)
                        .foregroundStyle(palette.secondaryInk)
                }
                .focusWarmCard(palette: palette, cornerRadius: 20, padding: 16)
            }
            .padding(24)
        }
    }

    private var goalAndSyncPage: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                headerIcon("target", tint: palette.dialAccent)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Set a realistic daily study target.")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(palette.primaryInk)

                    Text("Focus measures focused study time separately from breaks and lecture runtime so your daily metrics stay honest.")
                        .font(.subheadline)
                        .lineSpacing(3)
                        .foregroundStyle(palette.secondaryInk)
                }

                VStack(alignment: .leading, spacing: 14) {
                    Text("Daily Focused Goal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primaryInk)

                    HStack(spacing: 10) {
                        ForEach(goalHourOptions, id: \.self) { hours in
                            let selected = selectedGoalHours == hours
                            Button {
                                selectedGoalHours = hours
                            } label: {
                                Text("\(hours)h")
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(
                                        selected ? palette.espressoSurface : palette.elevatedSurface,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                    .foregroundStyle(selected ? palette.espressoForeground : palette.primaryInk)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider()

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "icloud")
                            .foregroundStyle(palette.dialAccent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Local-first, iCloud-optional")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.primaryInk)
                            Text("Everything works offline immediately. Personal iCloud Private Database sync and Apple Watch control are configurable anytime in Settings.")
                                .font(.caption)
                                .foregroundStyle(palette.secondaryInk)
                        }
                    }
                }
                .focusWarmCard(palette: palette, cornerRadius: 20, padding: 16)
            }
            .padding(24)
        }
    }

    // MARK: - Navigation Footer

    private var bottomActionBar: some View {
        HStack(spacing: 12) {
            if currentPage > 0 {
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        currentPage -= 1
                    }
                } label: {
                    Text("Back")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 13)
                        .background(palette.elevatedSurface, in: Capsule())
                        .foregroundStyle(palette.primaryInk)
                }
                .buttonStyle(.plain)
            }

            Button {
                if currentPage < 2 {
                    withAnimation(.snappy(duration: 0.22)) {
                        currentPage += 1
                    }
                } else {
                    Task { await saveGoalAndClose() }
                }
            } label: {
                Text(currentPage < 2 ? "Continue" : (isSavingGoal ? "Saving…" : "Start Studying"))
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(palette.espressoSurface, in: Capsule())
                    .foregroundStyle(palette.espressoForeground)
            }
            .buttonStyle(.plain)
            .disabled(isSavingGoal)
        }
    }

    private func headerIcon(_ symbol: String, tint: Color) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(tint.opacity(palette.isDark ? 0.20 : 0.14))
            .frame(width: 56, height: 56)
            .overlay(
                Image(systemName: symbol)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(tint)
            )
    }

    private func featureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.dialAccent)
                .frame(width: 24)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primaryInk)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(palette.secondaryInk)
            }
        }
    }

    private func saveGoalAndClose() async {
        isSavingGoal = true
        defer { isSavingGoal = false }
        var updated = dashboardViewModel.settings
        updated.dailyFocusGoalSeconds = max(3600, selectedGoalHours * 3600)
        await dashboardViewModel.updateSettings(updated)
        completeAndClose()
    }

    private func completeAndClose() {
        appearanceStore.completeOnboarding()
        dismiss()
    }
}
