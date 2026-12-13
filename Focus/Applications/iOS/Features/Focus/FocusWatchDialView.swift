import FocusCore
import SwiftUI

/// Image 4-inspired open editorial radial ring timer dial:
/// thick translucent pastel ring + textured radial ticks inside the progress arc + 60/15/30/45 inner markers + serif central readout.
struct FocusWatchDialView: View {
    let mode: StudySessionMode
    let sessionState: StudySessionState?
    let remainingSeconds: Int
    let totalPlannedSeconds: Int
    let idleMinutes: Int
    let completedCycles: Int
    let targetCycles: Int
    let showSeconds: Bool
    let palette: FocusThemePalette
    var size: CGFloat = 224
    var onSelectMinutes: ((Int) -> Void)? = nil

    private var isActive: Bool {
        sessionState == .active || sessionState == .onBreak
    }

    private var isBreak: Bool {
        sessionState == .onBreak
    }

    private var ringColor: Color {
        isBreak ? palette.breakMint : palette.dialAccent
    }

    private var trackColor: Color {
        isBreak ? palette.breakMint.opacity(0.20) : palette.dialTrack
    }

    /// When idle, displays the dial relative to 60 minutes (so 45m lands cleanly at 9 o'clock like Image 4).
    /// When active/on break, sweeps proportionally to remaining/elapsed time in the segment.
    private var sweepFraction: Double {
        if isActive {
            let total = max(1, totalPlannedSeconds)
            let remaining = max(0, min(total, remainingSeconds))
            return max(0.03, Double(remaining) / Double(total))
        } else {
            let clamped = max(5, min(60, idleMinutes))
            return Double(clamped) / 60.0
        }
    }

    var body: some View {
        let ringWidth = max(14, size * 0.125)
        let centerRadius = size / 2 - ringWidth / 2
        let headAngleDeg = -90.0 + (360.0 * sweepFraction)
        let headRad = Angle.degrees(headAngleDeg).radians
        let headX = size / 2 + cos(headRad) * centerRadius
        let headY = size / 2 + sin(headRad) * centerRadius

        ZStack {
            // Soft outer track circle
            Circle()
                .stroke(trackColor, lineWidth: ringWidth)
                .frame(width: size - ringWidth, height: size - ringWidth)

            // Active progress arc + inner textured radial dashes (matching Image 4)
            Canvas { context, canvasSize in
                let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
                let arcRadius = (min(canvasSize.width, canvasSize.height) - ringWidth) / 2

                var arcPath = Path()
                arcPath.addArc(
                    center: center,
                    radius: arcRadius,
                    startAngle: .degrees(-90),
                    endAngle: .degrees(headAngleDeg),
                    clockwise: false
                )
                context.stroke(
                    arcPath,
                    with: .color(ringColor),
                    style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                )

                // Dense radial tick marks inside the active sweep arc
                let totalTicks = 120
                let activeTickLimit = Int((Double(totalTicks) * sweepFraction).rounded())
                let innerR = arcRadius - ringWidth * 0.27
                let outerR = arcRadius + ringWidth * 0.27

                for index in 0..<activeTickLimit {
                    let deg = -90.0 + (Double(index) / Double(totalTicks)) * 360.0
                    let rad = Angle.degrees(deg).radians
                    var tick = Path()
                    tick.move(to: CGPoint(
                        x: center.x + CGFloat(cos(rad)) * innerR,
                        y: center.y + CGFloat(sin(rad)) * innerR
                    ))
                    tick.addLine(to: CGPoint(
                        x: center.x + CGFloat(cos(rad)) * outerR,
                        y: center.y + CGFloat(sin(rad)) * outerR
                    ))
                    context.stroke(
                        tick,
                        with: .color(Color.black.opacity(palette.isDark ? 0.28 : 0.16)),
                        lineWidth: max(0.8, size * 0.0055)
                    )
                }
            }
            .frame(width: size, height: size)

            // Directional thumb cap glyph at arc head
            Image(systemName: "arrow.up")
                .font(.system(size: max(8, ringWidth * 0.42), weight: .bold))
                .foregroundStyle(palette.foregroundColor(on: ringColor))
                .rotationEffect(.degrees(headAngleDeg + 90))
                .position(x: headX, y: headY)
                .allowsHitTesting(false)

            // Inner cardinal scale numbers: 60 / 15 / 30 / 45
            cardinalMarkers(ringWidth: ringWidth)

            // Center open readout (editorial serif display matching Image 4)
            VStack(spacing: max(1, size * 0.015)) {
                if isActive {
                    Text(StudySessionStateMachine.formatCountdown(remainingSeconds, showSeconds: showSeconds))
                        .font(.system(size: max(19, size * 0.172), weight: .regular, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text(isBreak ? "BREAK" : "LEFT")
                        .font(.system(size: max(8, size * 0.056), weight: .semibold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(isBreak ? palette.breakMint : palette.secondaryInk)
                } else {
                    Text("\(idleMinutes)")
                        .font(.system(size: max(26, size * 0.24), weight: .regular, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(palette.primaryInk)

                    Text("MINS")
                        .font(.system(size: max(8, size * 0.056), weight: .semibold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(palette.secondaryInk)
                }

                if targetCycles > 1 && isActive {
                    let currentCycle = isBreak
                        ? min(targetCycles, completedCycles)
                        : min(targetCycles, completedCycles + 1)
                    HStack(spacing: 4) {
                        ForEach(1...min(6, targetCycles), id: \.self) { idx in
                            Circle()
                                .fill(idx <= currentCycle ? ringColor : palette.cardBorder)
                                .frame(width: max(4, size * 0.032), height: max(4, size * 0.032))
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(.horizontal, ringWidth * 1.45)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            onSelectMinutes == nil ? nil :
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard !isActive, let onSelectMinutes else { return }
                    let center = CGPoint(x: size / 2, y: size / 2)
                    let dx = value.location.x - center.x
                    let dy = value.location.y - center.y
                    var degrees = atan2(dy, dx) * 180.0 / .pi + 90.0
                    if degrees < 0 { degrees += 360.0 }
                    let rawMins = Int((degrees / 360.0 * 60.0).rounded())
                    let stepped = max(5, min(60, ((rawMins + 2) / 5) * 5))
                    onSelectMinutes(stepped)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isActive
                ? "\(mode.displayName), \(StudySessionStateMachine.formatDuration(remainingSeconds)) remaining"
                : "\(idleMinutes) minutes selected on Focus dial"
        )
    }

    private func cardinalMarkers(ringWidth: CGFloat) -> some View {
        let markerRadius = size / 2 - ringWidth - max(10, size * 0.068)
        let fontSize = max(8, size * 0.064)

        return ZStack {
            Text("60")
                .offset(y: -markerRadius)
            Text("15")
                .offset(x: markerRadius)
            Text("30")
                .offset(y: markerRadius)
            Text("45")
                .offset(x: -markerRadius)
        }
        .font(.system(size: fontSize, weight: .medium, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(palette.secondaryInk.opacity(0.85))
        .allowsHitTesting(false)
    }
}

/// Home Screen Watch Card displaying the Image 4 radial dial directly on Today when Focus or Pomodoro is active/on break.
struct FocusHomeWatchCard: View {
    let session: StudySessionDTO
    let showSeconds: Bool
    let shieldsApplied: Bool
    let isPerformingAction: Bool
    let palette: FocusThemePalette
    let onTakeBreak: () -> Void
    let onResumeFocus: () -> Void
    let onComplete: () -> Void
    let onOpenFocus: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            let remaining = session.remainingIntervalSeconds(at: timeline.date)
            let isBreak = session.state == .onBreak
            let currentCycle = isBreak
                ? min(max(1, session.targetCycles), session.completedCycles)
                : min(max(1, session.targetCycles), session.completedCycles + 1)
            let plannedSegmentSeconds = isBreak
                ? max(60, session.plannedBreakSeconds)
                : max(60, session.plannedBlockSeconds)

            HStack(spacing: 16) {
                FocusWatchDialView(
                    mode: session.mode,
                    sessionState: session.state,
                    remainingSeconds: remaining,
                    totalPlannedSeconds: plannedSegmentSeconds,
                    idleMinutes: max(5, plannedSegmentSeconds / 60),
                    completedCycles: session.completedCycles,
                    targetCycles: session.targetCycles,
                    showSeconds: showSeconds,
                    palette: palette,
                    size: 132
                )

                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isBreak ? palette.breakMint : palette.dialAccent)
                            .frame(width: 7, height: 7)
                        Text(isBreak ? "On Break" : "Focusing")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isBreak ? palette.breakMint : palette.dialAccent)
                            .lineLimit(1)

                        Spacer()

                        Button(action: onOpenFocus) {
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(palette.secondaryInk)
                                .frame(width: 28, height: 28)
                                .background(palette.elevatedSurface, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Open Focus studio")
                    }

                    Text(session.title.isEmpty ? session.mode.displayName : session.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(palette.primaryInk)
                        .lineLimit(2)

                    HStack(spacing: 6) {
                        if session.targetCycles > 1 {
                            Label("\(currentCycle)/\(session.targetCycles)", systemImage: "repeat")
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(palette.elevatedSurface, in: Capsule())
                                .foregroundStyle(palette.primaryInk)
                        }

                        if shieldsApplied && !isBreak {
                            Label("Shielded", systemImage: "shield.checkered")
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(palette.dialAccent.opacity(0.14), in: Capsule())
                                .foregroundStyle(palette.dialAccent)
                        }
                    }

                    HStack(spacing: 8) {
                        if session.state == .active {
                            Button(action: onTakeBreak) {
                                Label("Break", systemImage: "pause.fill")
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(palette.editorialBlackSurface, in: Capsule())
                                    .foregroundStyle(palette.editorialBlackForeground)
                            }
                            .buttonStyle(.plain)
                            .disabled(isPerformingAction)
                        } else if session.state == .onBreak {
                            Button(action: onResumeFocus) {
                                Label("Resume", systemImage: "play.fill")
                                    .font(.caption.weight(.bold))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(palette.editorialBlackSurface, in: Capsule())
                                    .foregroundStyle(palette.editorialBlackForeground)
                            }
                            .buttonStyle(.plain)
                            .disabled(isPerformingAction)
                        }

                        Button(action: onComplete) {
                            Label("Done", systemImage: "checkmark")
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(palette.elevatedSurface, in: Capsule())
                                .foregroundStyle(palette.primaryInk)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(palette.cardBorder, lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(isPerformingAction)
                    }
                    .padding(.top, 2)
                }
            }
            .focusWarmCard(palette: palette, cornerRadius: 24, padding: 16)
        }
    }
}
