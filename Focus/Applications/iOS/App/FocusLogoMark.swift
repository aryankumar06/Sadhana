import FocusCore
import SwiftUI

extension AppThemeColor {
    var swiftUIColor: Color {
        switch self {
        case .saffron: Color(red: 248.0 / 255.0, green: 173.0 / 255.0, blue: 55.0 / 255.0)
        case .blue: Color.blue
        case .indigo: Color.indigo
        case .teal: Color.teal
        case .green: Color.green
        case .orange: Color.orange
        case .rose: Color.pink
        }
    }
}

/// Exact geometric palette and variants derived from the Focus horizon mark.
enum FocusLogoVariant: String, CaseIterable, Identifiable, Sendable {
    case obsidian
    case saffron
    case light

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .obsidian: "Obsidian"
        case .saffron: "Saffron"
        case .light: "Light"
        }
    }

    /// `nil` restores the primary `AppIcon`; non-nil names match `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`.
    var alternateIconName: String? {
        switch self {
        case .obsidian: nil
        case .saffron: "AppIconSaffron"
        case .light: "AppIconLight"
        }
    }

    var backgroundColor: Color {
        switch self {
        case .obsidian: Color(red: 36.0 / 255.0, green: 30.0 / 255.0, blue: 26.0 / 255.0)
        case .saffron: Color(red: 248.0 / 255.0, green: 173.0 / 255.0, blue: 55.0 / 255.0)
        case .light: Color(red: 252.0 / 255.0, green: 249.0 / 255.0, blue: 244.0 / 255.0)
        }
    }

    var markColor: Color {
        switch self {
        case .obsidian: Color(red: 248.0 / 255.0, green: 173.0 / 255.0, blue: 55.0 / 255.0)
        case .saffron: Color(red: 36.0 / 255.0, green: 30.0 / 255.0, blue: 26.0 / 255.0)
        case .light: Color(red: 222.0 / 255.0, green: 116.0 / 255.0, blue: 5.0 / 255.0)
        }
    }
}

/// Pure vector Focus logo mark matching the horizon-sliced sun circle (`0.638` cut start, `0.068` thickness).
struct FocusLogoMark: View {
    var color: Color = FocusLogoVariant.obsidian.markColor

    var body: some View {
        GeometryReader { proxy in
            let d = min(proxy.size.width, proxy.size.height)
            let cutStart = d * 0.638
            let cutHeight = max(1.0, d * 0.068)

            Circle()
                .fill(color)
                .frame(width: d, height: d)
                .mask {
                    Path { path in
                        path.addRect(CGRect(x: 0, y: 0, width: d, height: cutStart))
                        path.addRect(
                            CGRect(
                                x: 0,
                                y: cutStart + cutHeight,
                                width: d,
                                height: max(0, d - (cutStart + cutHeight))
                            )
                        )
                    }
                }
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Squircle Focus badge matching the Home Screen icon proportions (`0.5227` centered mark ratio).
struct FocusAppIconBadge: View {
    var variant: FocusLogoVariant = .obsidian
    var size: CGFloat = 32

    var body: some View {
        let cornerRadius = size * 0.225
        let markSize = size * 0.5227

        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(variant.backgroundColor)
            FocusLogoMark(color: variant.markColor)
                .frame(width: markSize, height: markSize)
        }
        .frame(width: size, height: size)
        .overlay {
            if variant == .light {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 0.75)
            }
        }
        .accessibilityHidden(true)
    }
}
