import FocusCore
import Foundation
import SwiftUI
import XCTest
@testable import FocusiOS

@MainActor
final class SettingsAndWatchUnitTests: XCTestCase {
    func testAppAppearanceStoreAppliesPersistsAndMapsThemeFontSecondsAndHaptics() {
        let suiteName = "focus.settings.extended.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppAppearanceStore(defaults: defaults)
        XCTAssertEqual(store.themeColor, .blue)
        XCTAssertEqual(store.fontScale, .standard)
        XCTAssertNil(AppAppearanceStore.dynamicTypeSize(for: .standard))
        XCTAssertTrue(store.showTimerSeconds)
        XCTAssertTrue(store.hapticsEnabled)

        let now = Date(timeIntervalSince1970: 1_750_500_000)
        let customSettings = FocusSettingsDTO(
            dailyFocusGoalSeconds: 8 * 3600,
            defaultSessionMinutes: 60,
            defaultBreakMinutes: 10,
            breakShieldPolicy: .keepSessionShields,
            strictMode: true,
            notificationsEnabled: false,
            calendarDayResetHour: 3,
            appearanceMode: .dark,
            themeColor: .indigo,
            fontScale: .large,
            showTimerSeconds: false,
            hapticsEnabled: false,
            autoBlockOnFocusStart: true,
            revisionPreset: .intensive,
            metadata: RecordMetadata(createdAt: now, updatedAt: now)
        )
        store.apply(settings: customSettings)

        XCTAssertEqual(store.preferredColorScheme, .dark)
        XCTAssertEqual(store.themeColor, .indigo)
        XCTAssertEqual(store.fontScale, .large)
        XCTAssertEqual(AppAppearanceStore.dynamicTypeSize(for: .large), .xLarge)
        XCTAssertEqual(AppAppearanceStore.dynamicTypeSize(for: .compact), .medium)
        XCTAssertEqual(AppAppearanceStore.dynamicTypeSize(for: .extraLarge), .xxLarge)
        XCTAssertFalse(store.showTimerSeconds)
        XCTAssertFalse(store.hapticsEnabled)

        let reloaded = AppAppearanceStore(defaults: defaults)
        XCTAssertEqual(reloaded.appearanceMode, .dark)
        XCTAssertEqual(reloaded.themeColor, .indigo)
        XCTAssertEqual(reloaded.fontScale, .large)
        XCTAssertFalse(reloaded.showTimerSeconds)
        XCTAssertFalse(reloaded.hapticsEnabled)
    }

    func testCountdownFormatterRespectsShowSecondsPreference() {
        XCTAssertEqual(StudySessionStateMachine.formatCountdown(44 * 60 + 5, showSeconds: true), "44:05")
        XCTAssertEqual(StudySessionStateMachine.formatCountdown(44 * 60 + 5, showSeconds: false), "45m")
        XCTAssertEqual(StudySessionStateMachine.formatCountdown(90 * 60, showSeconds: false), "1h 30m")
        XCTAssertEqual(StudySessionStateMachine.formatCountdown(0, showSeconds: false), "0m")
    }

    func testLogoVariantsAndSaffronThemeColorMapCorrectly() {
        XCTAssertNil(FocusLogoVariant.obsidian.alternateIconName)
        XCTAssertEqual(FocusLogoVariant.saffron.alternateIconName, "AppIconSaffron")
        XCTAssertEqual(FocusLogoVariant.light.alternateIconName, "AppIconLight")
        XCTAssertEqual(AppThemeColor.saffron.displayName, "Saffron")
    }

    func testOnboardingCompletionPersistsAndResetsCleanly() {
        let suiteName = "focus.onboarding.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppAppearanceStore(defaults: defaults)
        XCTAssertFalse(store.hasCompletedOnboarding)

        store.completeOnboarding()
        XCTAssertTrue(store.hasCompletedOnboarding)
        XCTAssertTrue(AppAppearanceStore(defaults: defaults).hasCompletedOnboarding)

        store.resetOnboarding()
        XCTAssertFalse(store.hasCompletedOnboarding)
        XCTAssertFalse(AppAppearanceStore(defaults: defaults).hasCompletedOnboarding)
    }
}
