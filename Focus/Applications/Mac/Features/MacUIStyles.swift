import SwiftUI

/// Primary tactile button style anchored to Focus's warm theme palette rather than system accent overrides.
struct FocusMacPrimaryButtonStyle: ButtonStyle {
    let palette: FocusThemePalette
    var isCompact: Bool = false
    var overrideBackground: Color?
    var overrideForeground: Color?

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(isCompact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, isCompact ? 11 : 14)
            .padding(.vertical, isCompact ? 6 : 7)
            .foregroundStyle(overrideForeground ?? palette.espressoForeground)
            .background(
                (overrideBackground ?? palette.espressoSurface)
                    .opacity(isEnabled ? (configuration.isPressed ? 0.84 : 1.0) : 0.45),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Secondary neutral surface button style with hairline border for Apple Notes-level restraint.
struct FocusMacSecondaryButtonStyle: ButtonStyle {
    let palette: FocusThemePalette
    var isCompact: Bool = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(isCompact ? .caption.weight(.medium) : .subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, isCompact ? 10 : 12)
            .padding(.vertical, isCompact ? 6 : 7)
            .foregroundStyle(palette.primaryInk)
            .background(
                palette.elevatedSurface
                    .opacity(isEnabled ? (configuration.isPressed ? 0.72 : 1.0) : 0.45),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.cardBorder, lineWidth: 0.75)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// Harmonized horizontal segmented selector with no external collapsing label.
struct FocusMacSegmentedControl<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    let palette: FocusThemePalette

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.caption.weight(isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .foregroundStyle(isSelected ? palette.espressoForeground : palette.secondaryInk)
                        .background(
                            isSelected ? palette.espressoSurface : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(palette.elevatedSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(palette.cardBorder, lineWidth: 0.7)
        )
        .fixedSize()
    }
}
