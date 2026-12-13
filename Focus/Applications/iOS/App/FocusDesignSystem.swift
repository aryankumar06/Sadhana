import FocusCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Refined editorial daylight + obsidian design tokens unifying Home, Focus Dial, and Plan-a-Day screens.
struct FocusThemePalette: Sendable {
    let colorScheme: ColorScheme
    let accentColor: Color

    var isDark: Bool { colorScheme == .dark }

    // MARK: - Surfaces

    var canvasBackground: Color {
        isDark
            ? Color(red: 19 / 255, green: 17 / 255, blue: 16 / 255)
            : Color(red: 249 / 255, green: 246 / 255, blue: 241 / 255)
    }

    var cardSurface: Color {
        isDark
            ? Color(red: 31 / 255, green: 27 / 255, blue: 25 / 255)
            : .white
    }

    var elevatedSurface: Color {
        isDark
            ? Color(red: 41 / 255, green: 36 / 255, blue: 33 / 255)
            : Color(red: 243 / 255, green: 239 / 255, blue: 233 / 255)
    }

    var cardBorder: Color {
        isDark
            ? Color.white.opacity(0.08)
            : Color(red: 234 / 255, green: 228 / 255, blue: 218 / 255)
    }

    var peachBannerSurface: Color {
        isDark
            ? Color(red: 49 / 255, green: 35 / 255, blue: 25 / 255)
            : Color(red: 252 / 255, green: 217 / 255, blue: 190 / 255)
    }

    // MARK: - Day Plan Step Surfaces (Image 3 Fidelity)

    var completedStepSurface: Color {
        isDark ? accentColor.opacity(0.20) : accentColor.opacity(0.11)
    }

    var skippedStepSurface: Color {
        isDark
            ? Color(red: 58 / 255, green: 32 / 255, blue: 37 / 255)
            : Color(red: 252 / 255, green: 230 / 255, blue: 235 / 255)
    }

    var planAccentBlue: Color {
        accentColor
    }

    var planSkipRed: Color {
        Color(red: 234 / 255, green: 63 / 255, blue: 63 / 255)
    }

    // MARK: - Editorial Radial Dial Tokens (Synced to Selected Theme Color)

    var dialAccent: Color {
        accentColor
    }

    var dialTrack: Color {
        accentColor.opacity(isDark ? 0.22 : 0.18)
    }

    // MARK: - Inks & Actions

    var espressoSurface: Color {
        isDark
            ? accentColor
            : Color(red: 78 / 255, green: 40 / 255, blue: 12 / 255)
    }

    var espressoForeground: Color {
        guard isDark else { return .white }
        return Self.prefersDarkForeground(on: accentColor)
            ? Color(red: 28 / 255, green: 23 / 255, blue: 20 / 255)
            : .white
    }

    var editorialBlackSurface: Color {
        isDark ? .white : Color(red: 22 / 255, green: 22 / 255, blue: 24 / 255)
    }

    var editorialBlackForeground: Color {
        isDark ? Color(red: 22 / 255, green: 22 / 255, blue: 24 / 255) : .white
    }

    var activeDayCircle: Color {
        isDark ? accentColor : Color(red: 28 / 255, green: 25 / 255, blue: 23 / 255)
    }

    var activeDayForeground: Color {
        isDark ? espressoForeground : .white
    }

    var primaryInk: Color {
        isDark
            ? Color(red: 247 / 255, green: 244 / 255, blue: 239 / 255)
            : Color(red: 29 / 255, green: 26 / 255, blue: 24 / 255)
    }

    var secondaryInk: Color {
        isDark
            ? Color(red: 168 / 255, green: 160 / 255, blue: 152 / 255)
            : Color(red: 118 / 255, green: 110 / 255, blue: 103 / 255)
    }

    var timelineDash: Color {
        isDark
            ? Color.white.opacity(0.18)
            : Color(red: 214 / 255, green: 205 / 255, blue: 195 / 255)
    }

    var routineCheckOrange: Color {
        accentColor
    }

    func foregroundColor(on background: Color) -> Color {
        Self.prefersDarkForeground(on: background)
            ? Color(red: 28 / 255, green: 23 / 255, blue: 20 / 255)
            : .white
    }

    var breakMint: Color {
        isDark
            ? Color(red: 78 / 255, green: 201 / 255, blue: 158 / 255)
            : Color(red: 31 / 255, green: 152 / 255, blue: 109 / 255)
    }

    func pastelPair(index: Int) -> (background: Color, foreground: Color) {
        let lightPairs: [(Color, Color)] = [
            (Color(red: 253 / 255, green: 227 / 255, blue: 207 / 255), Color(red: 196 / 255, green: 90 / 255, blue: 17 / 255)),
            (Color(red: 226 / 255, green: 240 / 255, blue: 201 / 255), Color(red: 80 / 255, green: 118 / 255, blue: 27 / 255)),
            (Color(red: 252 / 255, green: 224 / 255, blue: 237 / 255), Color(red: 185 / 255, green: 68 / 255, blue: 122 / 255)),
            (Color(red: 220 / 255, green: 240 / 255, blue: 250 / 255), Color(red: 42 / 255, green: 110 / 255, blue: 158 / 255)),
            (Color(red: 233 / 255, green: 228 / 255, blue: 250 / 255), Color(red: 93 / 255, green: 79 / 255, blue: 168 / 255))
        ]
        let darkPairs: [(Color, Color)] = [
            (Color(red: 248 / 255, green: 173 / 255, blue: 55 / 255).opacity(0.20), Color(red: 248 / 255, green: 173 / 255, blue: 55 / 255)),
            (Color(red: 147 / 255, green: 214 / 255, blue: 86 / 255).opacity(0.20), Color(red: 158 / 255, green: 224 / 255, blue: 97 / 255)),
            (Color(red: 242 / 255, green: 125 / 255, blue: 176 / 255).opacity(0.20), Color(red: 248 / 255, green: 148 / 255, blue: 193 / 255)),
            (Color(red: 96 / 255, green: 185 / 255, blue: 245 / 255).opacity(0.20), Color(red: 122 / 255, green: 199 / 255, blue: 248 / 255)),
            (Color(red: 169 / 255, green: 153 / 255, blue: 248 / 255).opacity(0.20), Color(red: 186 / 255, green: 174 / 255, blue: 252 / 255))
        ]
        let set = isDark ? darkPairs : lightPairs
        return set[abs(index) % set.count]
    }

    private static func prefersDarkForeground(on color: Color) -> Bool {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        #if canImport(UIKit)
        guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return true
        }
        #elseif canImport(AppKit)
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else {
            return true
        }
        rgb.getRed(&r, green: &g, blue: &b, alpha: &a)
        #else
        return true
        #endif
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance > 0.52
    }
}

struct FocusWarmCardModifier: ViewModifier {
    let palette: FocusThemePalette
    var cornerRadius: CGFloat = 20
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(palette.cardSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(palette.cardBorder, lineWidth: palette.isDark ? 1 : 0.65)
            )
            .shadow(
                color: palette.isDark ? .clear : Color.black.opacity(0.03),
                radius: 8,
                x: 0,
                y: 3
            )
    }
}

private struct FocusAccentColorEnvironmentKey: EnvironmentKey {
    static let defaultValue: Color = .orange
}

extension EnvironmentValues {
    var focusAccentColor: Color {
        get { self[FocusAccentColorEnvironmentKey.self] }
        set { self[FocusAccentColorEnvironmentKey.self] = newValue }
    }
}

struct FocusWarmListCanvasModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.focusAccentColor) private var accentColor

    func body(content: Content) -> some View {
        let palette = FocusThemePalette(colorScheme: colorScheme, accentColor: accentColor)
        content
            .scrollContentBackground(.hidden)
            .background(palette.canvasBackground)
    }
}

/// Shared minimalist status capsule used for mode, break, and shielding indicators.
struct FocusStatusPill: View {
    let text: String
    var systemImage: String? = nil
    let foreground: Color
    let background: Color

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(background, in: Capsule())
        .foregroundStyle(foreground)
    }
}

extension View {
    func focusWarmCard(
        palette: FocusThemePalette,
        cornerRadius: CGFloat = 20,
        padding: CGFloat = 16
    ) -> some View {
        modifier(FocusWarmCardModifier(palette: palette, cornerRadius: cornerRadius, padding: padding))
    }

    func focusWarmListCanvas() -> some View {
        modifier(FocusWarmListCanvasModifier())
    }
}

/// Cheerful geometric bell + Pomodoro accent illustration.
struct FocusPomodoroHeroIllustration: View {
    let palette: FocusThemePalette

    var body: some View {
        ZStack {
            Circle()
                .fill(palette.routineCheckOrange.opacity(palette.isDark ? 0.16 : 0.14))
                .frame(width: 78, height: 78)

            Group {
                Capsule()
                    .fill(Color(red: 140 / 255, green: 198 / 255, blue: 63 / 255))
                    .frame(width: 3.5, height: 10)
                    .rotationEffect(.degrees(-25))
                    .offset(x: -33, y: -11)

                Capsule()
                    .fill(Color(red: 140 / 255, green: 198 / 255, blue: 63 / 255))
                    .frame(width: 3.5, height: 11)
                    .rotationEffect(.degrees(-68))
                    .offset(x: -37, y: 4)

                Capsule()
                    .fill(Color(red: 140 / 255, green: 198 / 255, blue: 63 / 255))
                    .frame(width: 3.5, height: 10)
                    .rotationEffect(.degrees(25))
                    .offset(x: 33, y: -11)

                Capsule()
                    .fill(Color(red: 140 / 255, green: 198 / 255, blue: 63 / 255))
                    .frame(width: 3.5, height: 11)
                    .rotationEffect(.degrees(68))
                    .offset(x: 37, y: 4)
            }

            Image(systemName: "timer")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(palette.routineCheckOrange)
                .shadow(color: palette.routineCheckOrange.opacity(0.25), radius: 6, x: 0, y: 3)

            Image(systemName: "leaf.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(red: 120 / 255, green: 184 / 255, blue: 52 / 255))
                .offset(x: 10, y: -21)
                .rotationEffect(.degrees(18))
        }
        .frame(width: 82, height: 80)
        .accessibilityHidden(true)
    }
}

/// Horizontally scrollable calendar date ribbon spanning past history and future planning dates.
struct FocusWeekCalendarStrip: View {
    @Binding var selectedDate: Date
    let referenceToday: Date
    let dayMetrics: [StudyDayMetric]
    var plannedDayKeys: Set<String> = []
    let palette: FocusThemePalette

    private var calendar: Calendar {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return cal
    }

    private var scrollableDays: [Date] {
        let todayStart = calendar.startOfDay(for: referenceToday)
        let selectedStart = calendar.startOfDay(for: selectedDate)
        let defaultStart = calendar.date(byAdding: .day, value: -30, to: todayStart) ?? todayStart
        let defaultEnd = calendar.date(byAdding: .day, value: 90, to: todayStart) ?? todayStart
        let selectedBufferStart = calendar.date(byAdding: .day, value: -7, to: selectedStart) ?? selectedStart
        let selectedBufferEnd = calendar.date(byAdding: .day, value: 7, to: selectedStart) ?? selectedStart

        let rangeStart = min(defaultStart, selectedBufferStart)
        let rangeEnd = max(defaultEnd, selectedBufferEnd)
        let totalDays = max(1, (calendar.dateComponents([.day], from: rangeStart, to: rangeEnd).day ?? 120) + 1)
        return (0..<totalDays).compactMap { calendar.date(byAdding: .day, value: $0, to: rangeStart) }
    }

    private var metricByDayKey: [String: StudyDayMetric] {
        var map: [String: StudyDayMetric] = [:]
        for metric in dayMetrics {
            map[metric.calendarDayKey] = metric
        }
        return map
    }

    var body: some View {
        let lookup = metricByDayKey
        let days = scrollableDays
        let selectedKey = Self.dayKey(for: selectedDate, calendar: calendar)

        VStack(spacing: 8) {
            HStack(spacing: 6) {
                #if os(macOS)
                Button {
                    if let prev = calendar.date(byAdding: .day, value: -7, to: selectedDate) {
                        withAnimation(.snappy(duration: 0.22)) {
                            selectedDate = prev
                        }
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.caption.weight(.bold))
                        .frame(width: 24, height: 34)
                }
                .buttonStyle(.bordered)
                .help("Previous 7 days")
                #endif

                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 8) {
                            ForEach(days, id: \.self) { day in
                                let key = Self.dayKey(for: day, calendar: calendar)
                                let isSelected = key == selectedKey
                                let isToday = calendar.isDate(day, inSameDayAs: referenceToday)
                                let isFuture = calendar.startOfDay(for: day) > calendar.startOfDay(for: referenceToday)
                                let dayOfMonth = calendar.component(.day, from: day)
                                let isMonthBoundary = dayOfMonth == 1
                                let metric = lookup[key]
                                let hasFocus = (metric?.focusedSeconds ?? 0) > 0
                                let metGoal = metric?.metDailyGoal ?? false
                                let hasPlanned = plannedDayKeys.contains(key)

                                Button {
                                    withAnimation(.snappy(duration: 0.22)) {
                                        selectedDate = day
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        Text(
                                            isMonthBoundary
                                                ? day.formatted(.dateTime.month(.abbreviated)).uppercased()
                                                : day.formatted(.dateTime.weekday(.abbreviated))
                                        )
                                        .font(.caption2.weight(isSelected || isToday || isMonthBoundary ? .bold : .medium))
                                        .foregroundStyle(
                                            isMonthBoundary && !isSelected
                                                ? palette.routineCheckOrange
                                                : (isSelected ? palette.primaryInk : palette.secondaryInk)
                                        )
                                        .lineLimit(1)

                                        ZStack {
                                            Circle()
                                                .fill(isSelected ? palette.activeDayCircle : palette.cardSurface)
                                                .frame(width: 42, height: 42)
                                                .overlay(
                                                    Circle()
                                                        .strokeBorder(
                                                            metGoal
                                                                ? palette.routineCheckOrange
                                                                : (isToday && !isSelected ? palette.activeDayCircle.opacity(0.45) : palette.cardBorder),
                                                            lineWidth: metGoal ? 1.8 : (isToday && !isSelected ? 1.4 : 0.7)
                                                        )
                                                )

                                            Text("\(dayOfMonth)")
                                                .font(.subheadline.weight(isSelected ? .bold : .medium))
                                                .monospacedDigit()
                                                .foregroundStyle(isSelected ? palette.activeDayForeground : palette.primaryInk)

                                            if !isSelected && (hasFocus || (isFuture && hasPlanned)) {
                                                Circle()
                                                    .fill(hasFocus ? palette.routineCheckOrange : palette.dialAccent.opacity(0.78))
                                                    .frame(width: 4.5, height: 4.5)
                                                    .offset(y: 14)
                                            }
                                        }
                                    }
                                    .frame(width: 44)
                                }
                                .id(key)
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))")
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onAppear {
                        proxy.scrollTo(selectedKey, anchor: .center)
                    }
                    .onChange(of: selectedKey) { _, targetKey in
                        withAnimation(.snappy(duration: 0.25)) {
                            proxy.scrollTo(targetKey, anchor: .center)
                        }
                    }
                }

                #if os(macOS)
                Button {
                    if let next = calendar.date(byAdding: .day, value: 7, to: selectedDate) {
                        withAnimation(.snappy(duration: 0.22)) {
                            selectedDate = next
                        }
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .frame(width: 24, height: 34)
                }
                .buttonStyle(.bordered)
                .help("Next 7 days")
                #endif
            }

            if !calendar.isDate(selectedDate, inSameDayAs: referenceToday) {
                HStack {
                    Spacer()

                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            selectedDate = referenceToday
                        }
                    } label: {
                        Label("Back to Today", systemImage: "arrow.uturn.backward.circle.fill")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(palette.elevatedSurface, in: Capsule())
                            .foregroundStyle(palette.routineCheckOrange)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }
        }
    }

    private static func dayKey(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }
}

/// Monthly calendar + weekly consistency card inspired by clean minimal editorial calendars
/// with month navigation, active focus day highlights, future planned-task dots, and right-hand weekly checks.
struct FocusMonthlyCalendarCard: View {
    @Binding var selectedDate: Date
    @Binding var displayedMonth: Date
    let referenceToday: Date
    let streakDays: Int
    let metricsByDayKey: [String: StudyDayMetric]
    let plannedDayKeys: Set<String>
    let palette: FocusThemePalette

    private var calendar: Calendar {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return cal
    }

    private var monthGridWeeks: [[Date]] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let firstWeek = calendar.dateInterval(of: .weekOfYear, for: monthInterval.start) else {
            return []
        }
        let monthEnd = calendar.date(byAdding: .day, value: -1, to: monthInterval.end) ?? monthInterval.end
        var weeks: [[Date]] = []
        var cursor = firstWeek.start
        while cursor <= monthEnd || weeks.count < 5 {
            let row = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: cursor) }
            weeks.append(row)
            guard let next = calendar.date(byAdding: .day, value: 7, to: cursor) else { break }
            cursor = next
            if weeks.count >= 6 { break }
        }
        return weeks
    }

    private var activeMonthDayCount: Int {
        monthGridWeeks.flatMap { $0 }.filter { day in
            calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
                && (metricsByDayKey[Self.dayKey(for: day, calendar: calendar)]?.focusedSeconds ?? 0) > 0
        }.count
    }

    private var plannedMonthDayCount: Int {
        monthGridWeeks.flatMap { $0 }.filter { day in
            calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
                && plannedDayKeys.contains(Self.dayKey(for: day, calendar: calendar))
        }.count
    }

    var body: some View {
        let weeks = monthGridWeeks

        VStack(alignment: .leading, spacing: 14) {
            // Month title + navigation arrows
            HStack(spacing: 10) {
                Text(Self.monthTitle(for: displayedMonth))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(palette.primaryInk)

                Spacer()

                if !calendar.isDate(displayedMonth, equalTo: referenceToday, toGranularity: .month) {
                    Button("Today") {
                        withAnimation(.snappy(duration: 0.22)) {
                            displayedMonth = referenceToday
                            selectedDate = referenceToday
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.dialAccent)
                }

                Button {
                    shiftMonth(by: -1)
                } label: {
                    Image(systemName: "arrow.left")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                        .frame(width: 30, height: 30)
                        .background(palette.elevatedSurface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous month")

                Button {
                    shiftMonth(by: 1)
                } label: {
                    Image(systemName: "arrow.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                        .frame(width: 30, height: 30)
                        .background(palette.elevatedSurface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next month")
            }

            // Clean streak & monthly counts header (Image 2 alignment)
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Study Streak")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                    Text("\(streakDays) Day\(streakDays == 1 ? "" : "s")")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(palette.primaryInk)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Active Days")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                    Text("\(activeMonthDayCount)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(palette.primaryInk)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Planned Days")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(palette.secondaryInk)
                    Text("\(plannedMonthDayCount)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(palette.dialAccent)
                }
            }

            // Weekday labels + Weekly Check header
            HStack(spacing: 4) {
                ForEach(["M", "T", "W", "T", "F", "S", "S"], id: \.self) { label in
                    Text(label)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(palette.secondaryInk)
                        .frame(maxWidth: .infinity)
                }
                Text("Wk")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.secondaryInk)
                    .frame(width: 28)
            }

            // Month Day Rows + Right-Hand Streak Rail (Image 1 + Image 2 synthesis)
            VStack(spacing: 6) {
                ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                    let weekHasStudy = week.contains { day in
                        (metricsByDayKey[Self.dayKey(for: day, calendar: calendar)]?.focusedSeconds ?? 0) > 0
                    }

                    HStack(spacing: 4) {
                        ForEach(week, id: \.self) { day in
                            monthDayCell(for: day)
                        }

                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(weekHasStudy ? palette.dialAccent.opacity(palette.isDark ? 0.22 : 0.16) : palette.elevatedSurface.opacity(0.6))
                                .frame(width: 28, height: 34)
                            if weekHasStudy {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.dialAccent)
                            } else {
                                Circle()
                                    .strokeBorder(palette.cardBorder, lineWidth: 1)
                                    .frame(width: 14, height: 14)
                            }
                        }
                    }
                }
            }

            // Concise Legend Row
            HStack(spacing: 14) {
                legendItem(color: palette.activeDayCircle, label: "Selected")
                legendItem(color: palette.dialAccent, label: "Studied / Goal")
                legendItem(color: palette.dialAccent.opacity(0.45), label: "Planned Tasks")
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(palette.secondaryInk)
        }
        .focusWarmCard(palette: palette, cornerRadius: 22, padding: 16)
    }

    @ViewBuilder
    private func monthDayCell(for day: Date) -> some View {
        let inDisplayedMonth = calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDate)
        let isToday = calendar.isDate(day, inSameDayAs: referenceToday)
        let key = Self.dayKey(for: day, calendar: calendar)
        let metric = metricsByDayKey[key]
        let hasFocus = (metric?.focusedSeconds ?? 0) > 0
        let metGoal = metric?.metDailyGoal ?? false
        let hasPlannedTasks = plannedDayKeys.contains(key)

        Button {
            withAnimation(.snappy(duration: 0.22)) {
                selectedDate = day
                if !inDisplayedMonth {
                    displayedMonth = day
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(
                        isSelected
                            ? palette.activeDayCircle
                            : (hasFocus ? palette.dialAccent.opacity(palette.isDark ? 0.24 : 0.16) : .clear)
                    )
                    .frame(width: 34, height: 34)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                metGoal && !isSelected
                                    ? palette.dialAccent
                                    : (isToday && !isSelected ? palette.activeDayCircle.opacity(0.45) : .clear),
                                lineWidth: metGoal ? 1.5 : 1.1
                            )
                    )

                Text("\(calendar.component(.day, from: day))")
                    .font(.caption.weight(isSelected || isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(
                        isSelected
                            ? palette.activeDayForeground
                            : (inDisplayedMonth ? palette.primaryInk : palette.secondaryInk.opacity(0.42))
                    )

                if hasPlannedTasks && !isSelected {
                    Circle()
                        .fill(palette.dialAccent)
                        .frame(width: 4.5, height: 4.5)
                        .offset(y: 13)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .abbreviated, time: .omitted))
    }

    private func legendItem(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
        }
    }

    private func shiftMonth(by delta: Int) {
        guard let next = calendar.date(byAdding: .month, value: delta, to: displayedMonth) else { return }
        withAnimation(.snappy(duration: 0.22)) {
            displayedMonth = next
        }
    }

    private static func monthTitle(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: date)
    }

    private static func dayKey(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }
}

// MARK: - Shared DSA Visualization Components

/// Clean circular completion gauge for DSA sheets and overall mastery overview.
struct DSAProgressRing: View {
    let completed: Int
    let total: Int
    var size: CGFloat = 68
    var lineWidth: CGFloat = 7
    let palette: FocusThemePalette

    private var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(completed) / Double(total)))
    }

    private var percentText: String {
        "\(Int((fraction * 100).rounded()))%"
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(palette.elevatedSurface, lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    fraction >= 1 && total > 0 ? palette.breakMint : palette.dialAccent,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.snappy(duration: 0.3), value: fraction)

            VStack(spacing: 1) {
                Text(percentText)
                    .font(.system(size: size * 0.23, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.primaryInk)
                Text("\(completed)/\(total)")
                    .font(.system(size: max(9, size * 0.14), weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(palette.secondaryInk)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(completed) of \(total) solved, \(percentText)")
    }
}

/// Interactive Easy / Medium / Hard progress cards that optionally act as one-tap filters.
struct DSADifficultyBreakdownStrip: View {
    let breakdown: DSADifficultyBreakdown
    var selectedDifficulty: DSADifficulty? = nil
    let palette: FocusThemePalette
    var onToggleDifficulty: ((DSADifficulty) -> Void)? = nil

    private struct Item: Identifiable {
        let difficulty: DSADifficulty
        let completed: Int
        let total: Int
        let tint: Color

        var id: DSADifficulty { difficulty }
    }

    private var items: [Item] {
        [
            Item(
                difficulty: .easy,
                completed: breakdown.easyCompleted,
                total: breakdown.easyTotal,
                tint: Color(red: 34 / 255, green: 162 / 255, blue: 95 / 255)
            ),
            Item(
                difficulty: .medium,
                completed: breakdown.mediumCompleted,
                total: breakdown.mediumTotal,
                tint: Color(red: 230 / 255, green: 138 / 255, blue: 32 / 255)
            ),
            Item(
                difficulty: .hard,
                completed: breakdown.hardCompleted,
                total: breakdown.hardTotal,
                tint: Color(red: 222 / 255, green: 68 / 255, blue: 68 / 255)
            )
        ]
    }

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items) { item in
                let isSelected = selectedDifficulty == item.difficulty
                let fraction = item.total > 0 ? min(1, Double(item.completed) / Double(item.total)) : 0

                let cardContent = VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(item.tint)
                            .frame(width: 7, height: 7)
                        Text(item.difficulty.displayName)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isSelected ? item.tint : palette.primaryInk)
                        Spacer(minLength: 2)
                    }

                    Text("\(item.completed)/\(item.total)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(palette.secondaryInk)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(item.tint.opacity(palette.isDark ? 0.22 : 0.14))
                            Capsule()
                                .fill(item.tint)
                                .frame(width: geo.size.width * fraction)
                        }
                    }
                    .frame(height: 5)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected ? item.tint.opacity(palette.isDark ? 0.22 : 0.12) : palette.elevatedSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isSelected ? item.tint : Color.clear, lineWidth: 1.4)
                )

                if let onToggleDifficulty {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            onToggleDifficulty(item.difficulty)
                        }
                    } label: {
                        cardContent
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Filter \(item.difficulty.displayName), \(item.completed) of \(item.total) solved")
                } else {
                    cardContent
                }
            }
        }
    }
}
