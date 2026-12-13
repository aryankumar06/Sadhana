import FocusCore
import Foundation
import Observation
import SwiftUI

/// App-wide appearance controller bridging persisted `FocusSettingsDTO` styling preferences
/// (`appearanceMode`, `themeColor`, `fontScale`, `showTimerSeconds`, `hapticsEnabled`) to SwiftUI.
@MainActor
@Observable
final class AppAppearanceStore {
    private static let modeKey = "focus.appearanceMode.cached"
    private static let themeColorKey = "focus.themeColor.cached"
    private static let fontScaleKey = "focus.fontScale.cached"
    private static let showSecondsKey = "focus.showTimerSeconds.cached"
    private static let hapticsKey = "focus.hapticsEnabled.cached"
    private static let onboardingKey = "focus.hasCompletedOnboarding.v1"

    var hasCompletedOnboarding: Bool {
        didSet {
            defaults.set(hasCompletedOnboarding, forKey: Self.onboardingKey)
        }
    }

    var appearanceMode: AppAppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: Self.modeKey)
        }
    }

    var themeColor: AppThemeColor {
        didSet {
            defaults.set(themeColor.rawValue, forKey: Self.themeColorKey)
        }
    }

    var fontScale: AppFontScale {
        didSet {
            defaults.set(fontScale.rawValue, forKey: Self.fontScaleKey)
        }
    }

    var showTimerSeconds: Bool {
        didSet {
            defaults.set(showTimerSeconds, forKey: Self.showSecondsKey)
        }
    }

    var hapticsEnabled: Bool {
        didSet {
            defaults.set(hapticsEnabled, forKey: Self.hapticsKey)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(
        initialMode: AppAppearanceMode? = nil,
        initialThemeColor: AppThemeColor? = nil,
        initialFontScale: AppFontScale? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults

        if let initialMode {
            self.appearanceMode = initialMode
        } else if let savedRaw = defaults.string(forKey: Self.modeKey) {
            self.appearanceMode = AppAppearanceMode.fromRaw(savedRaw)
        } else {
            self.appearanceMode = .system
        }

        if let initialThemeColor {
            self.themeColor = initialThemeColor
        } else if let savedRaw = defaults.string(forKey: Self.themeColorKey) {
            self.themeColor = AppThemeColor.fromRaw(savedRaw)
        } else {
            self.themeColor = .blue
        }

        if let initialFontScale {
            self.fontScale = initialFontScale
        } else if let savedRaw = defaults.string(forKey: Self.fontScaleKey) {
            self.fontScale = AppFontScale.fromRaw(savedRaw)
        } else {
            self.fontScale = .standard
        }

        if defaults.object(forKey: Self.showSecondsKey) != nil {
            self.showTimerSeconds = defaults.bool(forKey: Self.showSecondsKey)
        } else {
            self.showTimerSeconds = true
        }

        if defaults.object(forKey: Self.hapticsKey) != nil {
            self.hapticsEnabled = defaults.bool(forKey: Self.hapticsKey)
        } else {
            self.hapticsEnabled = true
        }

        if defaults.object(forKey: Self.onboardingKey) != nil {
            self.hasCompletedOnboarding = defaults.bool(forKey: Self.onboardingKey)
        } else {
            self.hasCompletedOnboarding = false
        }
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
    }

    func resetOnboarding() {
        hasCompletedOnboarding = false
    }

    func apply(settings: FocusSettingsDTO) {
        appearanceMode = settings.appearanceMode
        themeColor = settings.themeColor
        fontScale = settings.fontScale
        showTimerSeconds = settings.showTimerSeconds
        hapticsEnabled = settings.hapticsEnabled
    }

    func resetPreferencesToDefaults(resetOnboarding: Bool = false) {
        appearanceMode = .system
        themeColor = .blue
        fontScale = .standard
        showTimerSeconds = true
        hapticsEnabled = true
        if resetOnboarding {
            hasCompletedOnboarding = false
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch appearanceMode {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var accentColor: Color {
        Self.color(for: themeColor)
    }

    static func color(for themeColor: AppThemeColor) -> Color {
        themeColor.swiftUIColor
    }

    var preferredDynamicTypeSize: DynamicTypeSize? {
        Self.dynamicTypeSize(for: fontScale)
    }

    static func dynamicTypeSize(for scale: AppFontScale) -> DynamicTypeSize? {
        switch scale {
        case .compact: .medium
        case .standard: nil
        case .large: .xLarge
        case .extraLarge: .xxLarge
        }
    }
}

extension View {
    @ViewBuilder
    func applyFocusFontScale(_ scale: AppFontScale) -> some View {
        if let size = AppAppearanceStore.dynamicTypeSize(for: scale) {
            self.dynamicTypeSize(size)
        } else {
            self
        }
    }
}
