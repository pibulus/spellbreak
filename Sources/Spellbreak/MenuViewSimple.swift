//
//  MenuViewSimple.swift
//  Spellbreak
//
//  Menu bar interface showing next break time and quick actions.
//

import SwiftUI

// MARK: - Simple Menu View
/// Minimalist dropdown - clean, readable, single words
struct MenuViewSimple: View {
    @EnvironmentObject var appState: AppState
    @State private var hoveredItem: String? = nil
    var onRequestClose: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            timerStatusCard
                .padding(.top, 10)

            VStack(spacing: 2) {
                // Break Now
                SimpleMenuItem(
                    icon: "moon.stars.fill",
                    title: "Break Now",
                    accent: true,
                    isHovered: hoveredItem == "break"
                ) {
                    onRequestClose()
                    appState.triggerBreak()
                }
                .onHover { hoveredItem = $0 ? "break" : (hoveredItem == "break" ? nil : hoveredItem) }

                // Pause requires a proportional hold and always auto-resumes;
                // Resume and Start remain effortless single clicks.
                if appState.timerRunning {
                    HoldToPauseMenuItem(
                        isHovered: hoveredItem == "timer",
                        onPauseCompleted: {
                            appState.pauseTimer()
                            onRequestClose()
                        }
                    )
                    .onHover { hoveredItem = $0 ? "timer" : (hoveredItem == "timer" ? nil : hoveredItem) }
                } else {
                    SimpleMenuItem(
                        icon: "play.fill",
                        title: appState.timerPaused ? "Resume" : "Start",
                        isHovered: hoveredItem == "timer"
                    ) {
                        onRequestClose()
                        appState.resumeTimer()
                    }
                    .onHover { hoveredItem = $0 ? "timer" : (hoveredItem == "timer" ? nil : hoveredItem) }
                }

                menuDivider

                // Settings…
                SimpleMenuItem(
                    icon: "gearshape",
                    title: "Settings…",
                    shortcutHint: "⌘,",
                    isHovered: hoveredItem == "settings"
                ) {
                    onRequestClose()
                    appState.showPreferences()
                }
                .onHover { hoveredItem = $0 ? "settings" : (hoveredItem == "settings" ? nil : hoveredItem) }

                menuDivider

                // Quit
                SimpleMenuItem(
                    icon: "xmark",
                    title: "Quit",
                    shortcutHint: "⌘Q",
                    isHovered: hoveredItem == "quit"
                ) {
                    onRequestClose()
                    NSApplication.shared.terminate(nil)
                }
                .accessibilityLabel("Quit Spellbreak")
                .onHover { hoveredItem = $0 ? "quit" : (hoveredItem == "quit" ? nil : hoveredItem) }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 9)
        }
        .frame(width: 208)
        .onDisappear {
            hoveredItem = nil
        }
        .background(
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.17, green: 0.14, blue: 0.23),
                        Color(red: 0.12, green: 0.10, blue: 0.17)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Color.spellCream.opacity(0.02)
            }
        )
    }

    private var menuDivider: some View {
        Divider()
            .overlay(Color.spellCream.opacity(0.08))
            .padding(.vertical, 4)
    }

    private var statusSubtext: String {
        if appState.timerRunning {
            if appState.timeRemaining <= 0, let reason = appState.busyHoldReason {
                return "waiting · \(reason)"
            }
            return "until break"
        }
        if hoveredItem == "status-card" {
            return appState.timerPaused ? "click to resume" : "click to start"
        }
        return appState.timerPaused ? "resumes in" : "no break scheduled"
    }

    private var statusAccessibilityValue: String {
        if appState.timerRunning {
            if appState.timeRemaining <= 0, let reason = appState.busyHoldReason {
                return "Waiting for \(reason) to finish"
            }
            return "\(appState.timeRemaining.spokenDuration) until break"
        } else if appState.timerPaused {
            return "Paused, resumes in \(appState.pauseTimeRemaining.spokenDuration)"
        } else {
            return "No break scheduled"
        }
    }

    private var timerStatusCard: some View {
        let canClickCard = !appState.timerRunning
        let isHovered = canClickCard && hoveredItem == "status-card"
        let isActive = appState.timerRunning || appState.timerPaused
        let displayedTime = appState.timerPaused ? appState.pauseTimeRemaining : appState.timeRemaining

        let cardBody = VStack(spacing: 4) {
            // Fixed 32pt headline box prevents a 6pt vertical jump between "20:00" and "Off"
            ZStack {
                if isActive {
                    Text(displayedTime.mmss)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    Color.spellPink,
                                    Color.spellCoral,
                                    Color(red: 1.0, green: 0.78, blue: 0.44)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .opacity(appState.timerPaused ? 0.68 : 1)
                } else {
                    Text("Off")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundColor(.spellCream.opacity(0.85))
                }
            }
            .frame(height: 32)

            Text(statusSubtext)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(isHovered ? .spellCream.opacity(0.92) : .spellCream.opacity(0.60))
                .animation(.easeInOut(duration: 0.14), value: isHovered)
        }
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [
                    Color.spellPink.opacity(isHovered ? 0.18 : (appState.timerRunning ? 0.12 : 0.06)),
                    Color.spellPeach.opacity(isHovered ? 0.12 : (appState.timerRunning ? 0.06 : 0.03))
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.spellPink.opacity(isHovered ? 0.42 : (appState.timerRunning ? 0.26 : 0.14)),
                            Color.spellPeach.opacity(isHovered ? 0.30 : (appState.timerRunning ? 0.16 : 0.09))
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())

        return Group {
            if canClickCard {
                Button {
                    onRequestClose()
                    appState.resumeTimer()
                } label: {
                    cardBody
                }
                .buttonStyle(.plain)
                .onHover { hoveredItem = $0 ? "status-card" : (hoveredItem == "status-card" ? nil : hoveredItem) }
                .accessibilityLabel(appState.timerPaused ? "Resume timer" : "Start timer")
                .accessibilityValue(statusAccessibilityValue)
            } else {
                cardBody
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Break timer")
                    .accessibilityValue(statusAccessibilityValue)
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
    }
}

// MARK: - Hold-to-Pause Menu Item
/// Keeps the exact single-row footprint of SimpleMenuItem while replacing the
/// effortless pause reflex with a tactile, scaling hold that always auto-resumes.
struct HoldToPauseMenuItem: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isHovered: Bool
    let onPauseCompleted: () -> Void

    @State private var isHolding = false
    @State private var holdProgress: Double = 0
    @State private var holdStartedUptime: TimeInterval?
    @State private var holdDurationAtStart: TimeInterval = 4
    @State private var holdTimer: Timer?
    @State private var hasCompletedThisPress = false
    @State private var showTapHint = false
    @State private var tapHintWorkItem: DispatchWorkItem?
    @State private var tapNudgeOffset: CGFloat = 0
    @State private var rowSize: CGSize = .zero
    @FocusState private var isFocused: Bool

    private var isEnabled: Bool {
        appState.canPauseNow
    }

    private var holdSecondsLabel: Int {
        max(1, Int(appState.requiredPauseHoldDuration.rounded()))
    }

    private var pauseMinutesLabel: String {
        "\(Int(PausePolicy.pauseDurationSec / 60))m"
    }

    private var trailingText: String {
        if appState.isPauseLockedByLockMode {
            return "locked"
        }
        if appState.isPauseExhausted {
            return "break due"
        }
        if isHolding {
            let left = max(1, Int(ceil(holdDurationAtStart * (1.0 - holdProgress))))
            return "\(left)s"
        }
        if showTapHint || isHovered {
            return "hold \(holdSecondsLabel)s"
        }
        return pauseMinutesLabel
    }

    private var trailingColor: Color {
        if !isEnabled {
            return .spellCream.opacity(0.38)
        }
        if isHolding {
            return .spellCream.opacity(0.95)
        }
        if showTapHint {
            return .spellPeach
        }
        return .spellCream.opacity(isHovered ? 0.68 : 0.36)
    }

    private var accessibilityValueText: String {
        if appState.isPauseLockedByLockMode {
            return "Locked while break countdown is active"
        }
        if appState.isPauseExhausted {
            return "Pause limit reached; resets after a break"
        }
        if isHolding {
            return "\(Int(holdProgress * 100)) percent"
        }
        return "Hold \(holdSecondsLabel) seconds to pause for \(Int(PausePolicy.pauseDurationSec / 60)) minutes"
    }

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: appState.isPauseLockedByLockMode ? "lock.fill" : "pause.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(
                    isHolding
                        ? LinearGradient(colors: [Color.spellPink, Color.spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(
                            colors: [Color.spellCream.opacity(isEnabled ? (isHovered ? 0.88 : 0.58) : 0.30)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                )
                .frame(width: 18)
                .accessibilityHidden(true)

            Text("Pause")
                .font(.system(size: 13.5, weight: isHolding ? .semibold : .medium, design: .rounded))
                .foregroundColor(
                    Color.spellCream.opacity(isEnabled ? (isHolding || isHovered ? 0.96 : 0.84) : 0.42)
                )
                .lineLimit(1)

            Spacer(minLength: 4)

            Text(trailingText)
                .font(.system(size: 11.5, weight: isHolding || showTapHint ? .semibold : .medium, design: .rounded))
                .monospacedDigit()
                .foregroundColor(trailingColor)
                .lineLimit(1)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isEnabled && isHovered ? Color.spellPink.opacity(0.12) : Color.clear)

                    if holdProgress > 0 {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.spellPink.opacity(0.36),
                                        Color.spellCoral.opacity(0.28)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(0, geo.size.width * holdProgress))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.spellPink.opacity(isHolding ? 0.58 : (isFocused ? 0.78 : (showTapHint ? 0.44 : 0))),
                                    Color.spellCoral.opacity(isHolding ? 0.42 : (isFocused ? 0.72 : (showTapHint ? 0.30 : 0)))
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            lineWidth: isFocused ? 1.5 : 1
                        )
                )
                .onAppear { rowSize = geo.size }
                .onChange(of: geo.size) { rowSize = $0 }
            }
        )
        .offset(x: reduceMotion ? 0 : tapNudgeOffset)
        .animation(.easeOut(duration: 0.12), value: isHovered)
        .contentShape(Rectangle())
        .focusable(isEnabled)
        .focused($isFocused)
        .modifier(MenuKeyboardHoldModifier(
            isEnabled: isEnabled,
            isFocused: isFocused,
            onKeyDown: {
                if !isHolding && !hasCompletedThisPress {
                    beginHold()
                }
            },
            onKeyUp: {
                if isHolding {
                    let elapsed = holdStartedUptime.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0
                    cancelHold(asQuickTap: elapsed < 0.45)
                }
                hasCompletedThisPress = false
            }
        ))
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard isEnabled, !hasCompletedThisPress else { return }
                    let hitRect = CGRect(origin: .zero, size: rowSize).insetBy(dx: -20, dy: -16)
                    let inside = rowSize == .zero || hitRect.contains(value.location)
                    if inside {
                        if !isHolding {
                            beginHold()
                        }
                    } else if isHolding {
                        cancelHold(asQuickTap: false)
                    }
                }
                .onEnded { _ in
                    if isHolding {
                        let elapsed = holdStartedUptime.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0
                        cancelHold(asQuickTap: elapsed < 0.45)
                    }
                    hasCompletedThisPress = false
                }
        )
        .onChange(of: appState.canPauseNow) { allowed in
            if !allowed && isHolding {
                cancelHold(asQuickTap: false)
            }
        }
        .onChange(of: isFocused) { focused in
            if !focused && isHolding {
                cancelHold(asQuickTap: false)
            }
        }
        .onDisappear {
            cleanupHold()
        }
        .disabled(!isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pause")
        .accessibilityValue(accessibilityValueText)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default) {
            if isEnabled {
                completeHold()
            }
        }
    }

    private func beginHold() {
        guard isEnabled else { return }
        tapHintWorkItem?.cancel()
        tapHintWorkItem = nil
        showTapHint = false

        let duration = appState.requiredPauseHoldDuration
        holdDurationAtStart = duration
        holdStartedUptime = ProcessInfo.processInfo.systemUptime
        holdProgress = 0
        isHolding = true
        appState.soundManager?.playSliderGrab()

        holdTimer?.invalidate()
        holdTimer = Timer.scheduledCommonTimer(withTimeInterval: 0.03, tolerance: 0.005, repeats: true) { timer in
            guard isHolding, appState.canPauseNow, let started = holdStartedUptime else {
                timer.invalidate()
                cancelHold(asQuickTap: false)
                return
            }
            // Monotonic elapsed: wall-clock changes cannot stretch or undo the hold.
            let elapsed = max(0, ProcessInfo.processInfo.systemUptime - started)
            let progress = min(1.0, elapsed / max(0.5, holdDurationAtStart))
            holdProgress = progress
            if progress >= 1.0 {
                timer.invalidate()
                holdTimer = nil
                completeHold()
            }
        }
    }

    private func completeHold() {
        guard isEnabled else {
            cancelHold(asQuickTap: false)
            return
        }
        hasCompletedThisPress = true
        isHolding = false
        holdTimer?.invalidate()
        holdTimer = nil
        holdStartedUptime = nil
        holdProgress = 0
        onPauseCompleted()
    }

    private func cancelHold(asQuickTap: Bool) {
        isHolding = false
        holdTimer?.invalidate()
        holdTimer = nil
        holdStartedUptime = nil

        if holdProgress > 0 {
            withAnimation(reduceMotion ? .linear(duration: 0.1) : .spring(duration: 0.28, bounce: 0.3)) {
                holdProgress = 0
            }
        }

        if asQuickTap {
            appState.soundManager?.playSliderTick()
            triggerTapHint()
        }
    }

    private func triggerTapHint() {
        tapHintWorkItem?.cancel()
        withAnimation(.easeOut(duration: 0.14)) {
            showTapHint = true
        }
        if !reduceMotion {
            withAnimation(.easeOut(duration: 0.07)) { tapNudgeOffset = 3 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
                withAnimation(.spring(duration: 0.22, bounce: 0.5)) { tapNudgeOffset = 0 }
            }
        }
        let work = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.2)) {
                showTapHint = false
            }
        }
        tapHintWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
    }

    private func cleanupHold() {
        holdTimer?.invalidate()
        holdTimer = nil
        tapHintWorkItem?.cancel()
        tapHintWorkItem = nil
        isHolding = false
        holdProgress = 0
        holdStartedUptime = nil
        hasCompletedThisPress = false
        showTapHint = false
        tapNudgeOffset = 0
    }
}

// MARK: - Keyboard Hold Parity (macOS 13+ Space/Return hold + macOS 14+ focus effect)
private struct MenuKeyboardHoldModifier: ViewModifier {
    let isEnabled: Bool
    let isFocused: Bool
    let onKeyDown: () -> Void
    let onKeyUp: () -> Void

    @State private var legacyKeyMonitor: Any?
    @State private var legacyHeldKeyCode: UInt16?

    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content
                .focusEffectDisabled()
                .onKeyPress(keys: [.space, .return], phases: [.down, .repeat, .up]) { press in
                    guard isEnabled else { return .ignored }
                    if press.phase == .down {
                        onKeyDown()
                        return .handled
                    } else if press.phase == .repeat {
                        return .handled
                    } else if press.phase == .up {
                        onKeyUp()
                        return .handled
                    }
                    return .ignored
                }
        } else {
            content
                .onChange(of: isFocused) { focused in
                    syncLegacyKeyMonitor(active: focused && isEnabled)
                }
                .onChange(of: isEnabled) { enabled in
                    syncLegacyKeyMonitor(active: isFocused && enabled)
                }
                .onDisappear {
                    syncLegacyKeyMonitor(active: false)
                }
        }
    }

    private func syncLegacyKeyMonitor(active: Bool) {
        if let existing = legacyKeyMonitor {
            NSEvent.removeMonitor(existing)
            legacyKeyMonitor = nil
        }
        if !active {
            legacyHeldKeyCode = nil
            return
        }
        legacyKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
            // Pair every consumed keyDown with its keyUp even if modifiers change
            // in between, so adding Option before release can never complete a hold.
            if let heldKey = legacyHeldKeyCode, event.type == .keyUp, event.keyCode == heldKey {
                legacyHeldKeyCode = nil
                onKeyUp()
                return nil
            }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard modifiers.intersection([.command, .control, .option]).isEmpty else { return event }
            guard event.keyCode == 49 || event.keyCode == 36 else { return event } // Space or Return
            if event.type == .keyDown {
                if !event.isARepeat {
                    legacyHeldKeyCode = event.keyCode
                    onKeyDown()
                } else if legacyHeldKeyCode == nil {
                    legacyHeldKeyCode = event.keyCode
                }
                return nil
            } else if event.type == .keyUp {
                legacyHeldKeyCode = nil
                onKeyUp()
                return nil
            }
            return event
        }
    }
}

// MARK: - Simple Menu Item
struct SimpleMenuItem: View {
    let icon: String
    let title: String
    var shortcutHint: String? = nil
    var accent: Bool = false
    let isHovered: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(
                        accent
                            ? LinearGradient(colors: [Color.spellPink, Color.spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing)
                            : LinearGradient(colors: [Color.spellCream.opacity(isHovered ? 0.88 : 0.58)], startPoint: .top, endPoint: .bottom)
                    )
                    .frame(width: 18)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: 13.5, weight: accent ? .semibold : .medium, design: .rounded))
                    .foregroundColor(accent ? .spellCream : Color.spellCream.opacity(isHovered ? 0.96 : 0.84))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let shortcutHint {
                    Text(shortcutHint)
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundColor(.spellCream.opacity(isHovered ? 0.55 : 0.36))
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovered ? Color.spellPink.opacity(0.12) : Color.clear)
            )
            .animation(.easeOut(duration: 0.12), value: isHovered)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
