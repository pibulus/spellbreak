//
//  SpellbreakApp.swift
//  Spellbreak
//
//  Main application entry point managing menu bar presence,
//  overlay presentation, and break scheduling.
//

import SwiftUI
import AppKit
import Combine

// MARK: - Transparent Hosting View
/// Fixes opaque backing issue with NSHostingView over clear windows
final class TransparentHostingView<Content: View>: NSHostingView<Content> {
    override var isOpaque: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        wantsLayer = true
        layer?.isOpaque = false
        layer?.backgroundColor = NSColor.clear.cgColor
    }
}

// MARK: - Keyable Borderless Overlay Window
/// Borderless NSWindows refuse key status by default, which lets keyboard input
/// fall through to windows underneath (like Settings). Primary break windows opt
/// into key status; secondary mirror displays stay non-key.
final class OverlayPanelWindow: NSWindow {
    var allowsKeyStatus: Bool = false
    override var canBecomeKey: Bool { allowsKeyStatus }
    override var canBecomeMain: Bool { allowsKeyStatus }
}

// MARK: - Overlay Window Controller
/// Controller for one display's full-screen break overlay. One per display: a
/// single window stretched across them all only ever drew on one, because with
/// "Displays have separate Spaces" on (macOS's default) windows can't span displays.
final class OverlayWindowController: NSWindowController {
    init(frame: NSRect?, allowsKey: Bool) {
        let window = OverlayPanelWindow(
            contentRect: frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.allowsKeyStatus = allowsKey
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces, .stationary]

        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - Preferences Window Controller
/// Keeps AppState in sync with normal macOS window close behavior (including Escape).
final class PreferencesWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

final class PreferencesWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void

    init(window: NSWindow, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(window: window)
        window.delegate = self
        window.isReleasedWhenClosed = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }
}

// MARK: - Main App
@main
struct SpellbreakApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

// MARK: - App State
/// Central state coordinator handling timers, multi-display overlays, and StoreKit gating.
class AppState: ObservableObject {
    static let showTestBreakNotification = Notification.Name("ShowTestBreak")

    // MARK: - Published Properties
    @Published var timerRunning = false
    @Published var showingOverlay = false
    @Published var showingPreferences = false
    @Published var timeRemaining: TimeInterval = 0
    @Published var timerPaused = false
    @Published var pauseTimeRemaining: TimeInterval = 0
    @Published var consecutivePauses: Int = 0

    // MARK: - Dependencies & Controllers
    weak var soundManager: SoundManager?
    weak var store: Store?
    private var timer: Timer?
    private var statusTimer: Timer?
    private var lastBreakTime: Date = Date()
    private var overlayWindowController: OverlayWindowController?
    private var mirrorWindowControllers: [OverlayWindowController] = []
    private var activeOverlayPalette: AuroraPalette = .time
    private var preferencesWindowController: PreferencesWindowController?
    private var preferencesSelectedTab: Int = 0
    private var preferencesUsingScrollView = false
    private var overlayCancellable: AnyCancellable?
    private var preferencesCancellable: AnyCancellable?
    private var preferencesResizeCancellable: AnyCancellable?
    private var storeAccessCancellable: AnyCancellable?
    private var overlayFailsafe: DispatchWorkItem?
    private var countdownWindowController: BreakCountdownWindowController?
    private var overlayKeyMonitor: Any?
    private var testBreakObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var willSleepObserver: NSObjectProtocol?
    private var screenChangeObserver: NSObjectProtocol?
    private var unlockObserver: NSObjectProtocol?
    private var defaultsObserver: NSObjectProtocol?
    private var currentBreakCountsTowardStats = true
    private var currentBreakResetTimerAnchor = true
    private let breakWarningLeadTime: TimeInterval = 15

    // MARK: - Session Context (for message generation)
    private var sessionBreakCount: Int = 0
    private var sessionSkippedCount: Int = 0
    private var sessionPausedCount: Int = 0
    private var lastBreakCompletedTime: Date?

    // MARK: - Persisted Properties
    @AppStorage("breakIntervalMin") private var breakIntervalMinutes: Double = 20.0
    @AppStorage("lockMode") private var lockMode: Bool = false
    @AppStorage("timerWasRunning") var timerWasRunning: Bool = false
    @AppStorage("lastBreakTimestamp") private var lastBreakTimestamp: Double = 0
    @AppStorage("deferDuringFullscreen") private var deferDuringFullscreen: Bool = true
    @AppStorage("pausedUntilTimestamp") private var pausedUntilTimestamp: Double = 0
    @AppStorage("pausedRemainingSec") private var pausedRemainingSec: Double = 0
    @AppStorage("consecutivePauseCount") private var storedConsecutivePauses: Int = 0
    @AppStorage("lastPauseTimestamp") private var lastPauseTimestamp: Double = 0

    private var pausedRemaining: TimeInterval = 0
    private var pausedUntil: Date?
    private var pausedStartedAt: Date?
    private var sleepAccumulatedWhilePaused: TimeInterval = 0
    private var heldDueBreakForBusyEnvironment = false
    private var lastTickWallClock = Date()
    private var lastTickUptime = ProcessInfo.processInfo.systemUptime
    private var lastAwayPollUptime: TimeInterval = 0
    private var userIsAway = false
    private var typingHoldStartedAt: Date?
    private var appliedBreakInterval: TimeInterval = 0
    private var appliedBreakDuration: TimeInterval = 0
    private var appliedLockMode: Bool = false

    // MARK: - Computed Properties
    private var breakInterval: TimeInterval {
        SpellbreakLimits.clampInterval(breakIntervalMinutes) * 60
    }

    private var currentBreakDurationSec: TimeInterval {
        let raw = UserDefaults.standard.object(forKey: "breakDurationSec") as? Double
            ?? SpellbreakLimits.defaultDurationSec
        return SpellbreakLimits.clampDuration(raw)
    }

    var isInBreakCountdown: Bool {
        timerRunning
            && !showingOverlay
            && timeRemaining > 0
            && timeRemaining <= breakWarningLeadTime
            && breakInterval > breakWarningLeadTime
    }

    var isPauseLockedByLockMode: Bool {
        lockMode && isInBreakCountdown
    }

    var isPauseExhausted: Bool {
        consecutivePauses >= PausePolicy.maxConsecutivePauses
    }

    var canPauseNow: Bool {
        timerRunning
            && !showingOverlay
            && PausePolicy.canPause(
                consecutivePauses: consecutivePauses,
                lockMode: lockMode,
                inCountdown: isInBreakCountdown
            )
    }

    var requiredPauseHoldDuration: TimeInterval {
        PausePolicy.requiredHoldDuration(
            breakDurationSec: currentBreakDurationSec,
            consecutivePauses: consecutivePauses
        )
    }

    init(soundManager: SoundManager? = nil, store: Store? = nil) {
        self.soundManager = soundManager
        self.store = store

        setupCombineObservers()
        bindStoreAccess()
        appliedBreakInterval = breakInterval
        appliedBreakDuration = currentBreakDurationSec
        appliedLockMode = lockMode
        restoreTimerState()

        #if DEBUG
        // Debug hook: SPELLBREAK_FIRE_NOW=1 fires a test break 3s after launch
        if ProcessInfo.processInfo.environment["SPELLBREAK_FIRE_NOW"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.triggerBreak(countsTowardStats: false, resetsTimerAnchor: false)
            }
        }
        #endif

        testBreakObserver = NotificationCenter.default.addObserver(
            forName: Self.showTestBreakNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.triggerBreak(
                resetTimerSchedule: false,
                countsTowardStats: false,
                resetsTimerAnchor: false
            )
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleSystemWake()
        }

        willSleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.soundManager?.stopAmbientImmediately()
            if self.showingOverlay {
                self.showingOverlay = false
            }
        }

        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.handleScreenParametersChanged()
        }

        unlockObserver = NotificationCenter.default.addObserver(
            forName: Store.didUnlockScheduledBreaks,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, !self.timerRunning else { return }
            self.resetConsecutivePauses()
            self.resumeTimer(freshInterval: true)
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            self?.handleBreakIntervalDidChangeIfNeeded()
        }
    }

    deinit {
        timer?.invalidate()
        statusTimer?.invalidate()
        overlayFailsafe?.cancel()
        countdownWindowController?.close()

        if let observer = testBreakObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let observer = willSleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let observer = screenChangeObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = unlockObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let observer = defaultsObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        if let monitor = overlayKeyMonitor {
            NSEvent.removeMonitor(monitor)
        }

        overlayCancellable?.cancel()
        preferencesCancellable?.cancel()
        preferencesResizeCancellable?.cancel()
        storeAccessCancellable?.cancel()
    }

    private func bindStoreAccess() {
        guard let store else { return }
        storeAccessCancellable = store.$access
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                // If StoreKit resolves to .notStarted / .trialEnded (e.g. after a launch
                // restore or trial expiry or refund), halt scheduled timers cleanly.
                if (self.timerRunning || self.timerPaused) && !self.scheduledBreaksAllowed {
                    self.resetConsecutivePauses()
                    self.stopTimer()
                }
            }
    }

    func startTimer() {
        guard scheduledBreaksAllowed else {
            showPreferences()
            return
        }
        stopTimer()
        appliedBreakInterval = breakInterval
        timerRunning = true
        lastBreakTime = Date()
        timeRemaining = breakInterval

        timerWasRunning = true
        lastBreakTimestamp = lastBreakTime.timeIntervalSince1970

        lastTickWallClock = Date()
        lastTickUptime = ProcessInfo.processInfo.systemUptime
        userIsAway = false
        heldDueBreakForBusyEnvironment = false
        typingHoldStartedAt = nil

        scheduleRepeatingBreakTimer()
        startStatusTimer()
        updateTimeRemainingAndWarning()
    }

    func stopTimer() {
        timerPaused = false
        pausedRemaining = 0
        pausedUntil = nil
        pausedStartedAt = nil
        sleepAccumulatedWhilePaused = 0
        heldDueBreakForBusyEnvironment = false
        typingHoldStartedAt = nil
        pauseTimeRemaining = 0
        pausedUntilTimestamp = 0
        pausedRemainingSec = 0
        timer?.invalidate()
        timer = nil
        statusTimer?.invalidate()
        statusTimer = nil
        timerRunning = false
        timeRemaining = 0
        hideCountdownPill()

        timerWasRunning = false
    }

    /// True when the environment itself should defer breaks (user away, fullscreen app,
    /// active mic/call, screen sharing/recording, or watched video). Used both to hold
    /// due breaks and to suppress the floating countdown pill.
    private func isEnvironmentBusy() -> Bool {
        if userIsAway { return true }
        guard deferDuringFullscreen else { return false }
        return ScreenBusy.isBusy()
    }

    private func grantPostBusyRunway() {
        heldDueBreakForBusyEnvironment = false
        typingHoldStartedAt = nil
        let runway = min(breakWarningLeadTime, breakInterval)
        lastBreakTime = Date().addingTimeInterval(runway - breakInterval)
        lastBreakTimestamp = lastBreakTime.timeIntervalSince1970
        timeRemaining = runway
        scheduleRepeatingBreakTimer()
        updateCountdownPill()
    }

    private func isMidSentence() -> Bool {
        let activelyTypingOrDragging = ScreenBusy.secondsSinceLastKeystroke() < 2
            || ScreenBusy.isMouseButtonDown()
        guard activelyTypingOrDragging else {
            typingHoldStartedAt = nil
            return false
        }
        let started = typingHoldStartedAt ?? Date()
        typingHoldStartedAt = started
        return Date().timeIntervalSince(started) < 30
    }

    @discardableResult
    private func restartIntervalIfUserCameBack() -> Bool {
        let idleSeconds = ScreenBusy.secondsSinceLastInput()
        let awayThreshold = max(3 * 60, currentBreakDurationSec)

        if idleSeconds >= awayThreshold {
            // Poll IOPMCopyAssertionsStatus at most once every 5s while idle so background
            // powerd IPC stays negligible.
            let nowUptime = ProcessInfo.processInfo.systemUptime
            if !userIsAway && (nowUptime - lastAwayPollUptime >= 5) {
                lastAwayPollUptime = nowUptime
                if !ScreenBusy.displayIsHeldAwake() {
                    userIsAway = true
                }
            }
            if userIsAway {
                return false
            }
        }

        guard userIsAway else { return false }
        userIsAway = false
        heldDueBreakForBusyEnvironment = false
        typingHoldStartedAt = nil
        resetConsecutivePauses()

        if timerPaused {
            // Stepping away for 3+ minutes while paused already gave the eyes a real break.
            let now = Date()
            pausedRemaining = breakInterval
            pausedRemainingSec = breakInterval
            pausedStartedAt = now
            lastPauseTimestamp = now.timeIntervalSince1970
            sleepAccumulatedWhilePaused = 0
            return true
        }

        guard timerRunning else { return false }
        lastBreakTime = Date()
        lastBreakTimestamp = lastBreakTime.timeIntervalSince1970
        scheduleRepeatingBreakTimer()
        return true
    }

    private func resetConsecutivePauses() {
        consecutivePauses = 0
        storedConsecutivePauses = 0
        lastPauseTimestamp = 0
    }

    private func measureSleepDurationAndAdvanceClock() -> TimeInterval {
        let now = Date()
        let uptime = ProcessInfo.processInfo.systemUptime
        let slept = max(0, now.timeIntervalSince(lastTickWallClock) - (uptime - lastTickUptime))
        lastTickWallClock = now
        lastTickUptime = uptime
        return slept
    }

    func pauseTimer() {
        guard canPauseNow else { return }

        let now = Date()
        let remaining = max(0, breakInterval - now.timeIntervalSince(lastBreakTime))
        let resumeDate = now.addingTimeInterval(PausePolicy.pauseDurationSec)

        timer?.invalidate()
        timer = nil
        timerRunning = false
        timerWasRunning = false
        hideCountdownPill()

        pausedRemaining = remaining
        pausedRemainingSec = remaining
        pausedUntil = resumeDate
        pausedStartedAt = now
        sleepAccumulatedWhilePaused = 0
        heldDueBreakForBusyEnvironment = false
        typingHoldStartedAt = nil
        pausedUntilTimestamp = resumeDate.timeIntervalSince1970
        lastPauseTimestamp = now.timeIntervalSince1970
        consecutivePauses = min(consecutivePauses + 1, PausePolicy.maxConsecutivePauses)
        storedConsecutivePauses = consecutivePauses
        sessionPausedCount += 1

        lastTickWallClock = now
        lastTickUptime = ProcessInfo.processInfo.systemUptime

        timerPaused = true
        timeRemaining = remaining
        pauseTimeRemaining = PausePolicy.pauseDurationSec
        startStatusTimer()
        soundManager?.playToggleOff()
    }

    func resumeTimer(
        freshInterval: Bool = false,
        playFeedback: Bool = true,
        elapsedWhilePausedOverride: TimeInterval? = nil
    ) {
        guard scheduledBreaksAllowed else {
            showPreferences()
            return
        }
        let wasPaused = timerPaused || pausedUntil != nil || elapsedWhilePausedOverride != nil
        let savedRemaining = pausedRemaining
        let restedDuringSleep = sleepAccumulatedWhilePaused >= max(60, currentBreakDurationSec)
        let elapsedActive: TimeInterval
        if let override = elapsedWhilePausedOverride {
            elapsedActive = max(0, override)
        } else if let startedAt = pausedStartedAt {
            elapsedActive = max(0, Date().timeIntervalSince(startedAt) - sleepAccumulatedWhilePaused)
        } else {
            elapsedActive = 0
        }

        let remaining: TimeInterval
        if freshInterval || restedDuringSleep || !wasPaused {
            remaining = breakInterval
        } else {
            remaining = PausePolicy.resumedBreakRemaining(
                pausedRemaining: savedRemaining,
                elapsedWhilePaused: elapsedActive,
                breakInterval: breakInterval
            )
        }

        startTimer()

        lastBreakTime = Date().addingTimeInterval(remaining - breakInterval)
        lastBreakTimestamp = lastBreakTime.timeIntervalSince1970
        updateTimeRemainingAndWarning()
        if playFeedback {
            soundManager?.playToggleOn()
        }
    }

    private var scheduledBreaksAllowed: Bool {
        store?.allowsScheduledBreaks ?? true
    }

    private func lockScheduledBreaks() {
        resetConsecutivePauses()
        stopTimer()
        showPreferences()
    }

    private func restartTimer() {
        stopTimer()
        startTimer()
    }

    private func handleBreakIntervalDidChangeIfNeeded() {
        let nextInterval = breakInterval
        let nextDuration = currentBreakDurationSec
        let nextLockMode = lockMode

        if abs(nextDuration - appliedBreakDuration) > 0.5 || nextLockMode != appliedLockMode {
            appliedBreakDuration = nextDuration
            appliedLockMode = nextLockMode
            objectWillChange.send()
        }

        guard abs(nextInterval - appliedBreakInterval) > 0.5 else { return }
        appliedBreakInterval = nextInterval
        if timerRunning {
            restartTimer()
        } else if timerPaused {
            pausedRemaining = min(pausedRemaining, nextInterval)
            pausedRemainingSec = pausedRemaining
            timeRemaining = pausedRemaining
        }
    }

    private func scheduleRepeatingBreakTimer() {
        timer?.invalidate()
        timer = Timer.scheduledCommonTimer(
            withTimeInterval: max(0.1, breakInterval),
            tolerance: 1.0,
            repeats: true
        ) { [weak self] _ in
            self?.checkAndTriggerBreak()
        }
    }

    func checkAndTriggerBreak() {
        guard timerRunning else { return }
        guard !restartIntervalIfMacSlept() else { return }
        guard !restartIntervalIfUserCameBack() else { return }
        if isEnvironmentBusy() {
            heldDueBreakForBusyEnvironment = true
            return
        }
        if heldDueBreakForBusyEnvironment {
            grantPostBusyRunway()
            return
        }
        if deferDuringFullscreen && isMidSentence() {
            return
        }
        guard scheduledBreaksAllowed else {
            lockScheduledBreaks()
            return
        }
        triggerBreak(resetTimerSchedule: false)
    }

    @discardableResult
    private func restartIntervalIfMacSlept() -> Bool {
        let slept = measureSleepDurationAndAdvanceClock()

        if slept >= PausePolicy.sleepResetThresholdSec {
            resetConsecutivePauses()
        }

        guard timerRunning, slept >= max(60, currentBreakDurationSec) else { return false }

        heldDueBreakForBusyEnvironment = false
        typingHoldStartedAt = nil
        let now = Date()
        lastBreakTime = now
        lastBreakTimestamp = now.timeIntervalSince1970
        scheduleRepeatingBreakTimer()
        return true
    }

    func triggerBreak(
        resetTimerSchedule: Bool = true,
        countsTowardStats: Bool = true,
        resetsTimerAnchor: Bool = true
    ) {
        guard !showingOverlay else { return }

        currentBreakCountsTowardStats = countsTowardStats
        currentBreakResetTimerAnchor = resetsTimerAnchor
        heldDueBreakForBusyEnvironment = false
        typingHoldStartedAt = nil

        if resetsTimerAnchor {
            lastBreakTime = Date()
            lastBreakTimestamp = lastBreakTime.timeIntervalSince1970
        }

        if timerRunning && resetTimerSchedule {
            scheduleRepeatingBreakTimer()
        }

        hideCountdownPill()
        showingOverlay = true
        showOverlayWindow()
        armOverlayFailsafe()
    }

    private func armOverlayFailsafe() {
        overlayFailsafe?.cancel()
        let failsafe = DispatchWorkItem { [weak self] in
            guard let self = self, self.showingOverlay else { return }
            self.markBreakCompleted()
            self.showingOverlay = false
        }
        overlayFailsafe = failsafe
        DispatchQueue.main.asyncAfter(deadline: .now() + currentBreakDurationSec + 30, execute: failsafe)
    }

    func markBreakCompleted() {
        guard currentBreakCountsTowardStats else {
            currentBreakCountsTowardStats = true
            return
        }

        sessionBreakCount += 1
        sessionPausedCount = 0
        lastBreakCompletedTime = Date()
        resetConsecutivePauses()

        // If "Break Now" was taken and completed while paused, clear stale pause
        // debt and resume on a fresh interval rather than firing a second break later.
        if timerPaused && currentBreakResetTimerAnchor && scheduledBreaksAllowed {
            resumeTimer(freshInterval: true, playFeedback: false)
        }
    }

    func markBreakSkipped() {
        guard currentBreakCountsTowardStats else {
            currentBreakCountsTowardStats = true
            return
        }

        sessionSkippedCount += 1
    }

    func getBreakContext() -> (
        breakCount: Int,
        skippedCount: Int,
        lastBreakInterval: TimeInterval?,
        pausedCount: Int
    ) {
        let interval: TimeInterval? = lastBreakCompletedTime.map { Date().timeIntervalSince($0) }
        return (sessionBreakCount, sessionSkippedCount, interval, sessionPausedCount)
    }

    private func setupCombineObservers() {
        overlayCancellable = $showingOverlay
            .removeDuplicates()
            .sink { [weak self] showing in
                guard let self else { return }
                if !showing {
                    self.overlayFailsafe?.cancel()
                    self.overlayFailsafe = nil
                    if let monitor = self.overlayKeyMonitor {
                        NSEvent.removeMonitor(monitor)
                        self.overlayKeyMonitor = nil
                    }
                    self.overlayWindowController?.close()
                    self.overlayWindowController = nil
                    self.mirrorWindowControllers.forEach { $0.close() }
                    self.mirrorWindowControllers = []

                    // If a Test Break just ended right before a scheduled break was due
                    // (or right as a timed pause expired), grant a 60s cushion so a
                    // second break doesn't fire 1 second later.
                    if !self.currentBreakResetTimerAnchor {
                        let postTestGrace: TimeInterval = 60
                        if self.timerRunning {
                            let elapsed = max(0, Date().timeIntervalSince(self.lastBreakTime))
                            let remaining = self.breakInterval - elapsed
                            if remaining < postTestGrace {
                                self.lastBreakTime = Date().addingTimeInterval(postTestGrace - self.breakInterval)
                                self.lastBreakTimestamp = self.lastBreakTime.timeIntervalSince1970
                                self.scheduleRepeatingBreakTimer()
                                self.updateTimeRemainingAndWarning()
                            }
                        } else if self.timerPaused {
                            self.sleepAccumulatedWhilePaused += self.currentBreakDurationSec
                            let minResumeDate = Date().addingTimeInterval(postTestGrace)
                            if let currentResume = self.pausedUntil, currentResume < minResumeDate {
                                self.pausedUntil = minResumeDate
                                self.pausedUntilTimestamp = minResumeDate.timeIntervalSince1970
                                self.pauseTimeRemaining = postTestGrace
                            }
                        }
                    }
                    self.currentBreakResetTimerAnchor = true
                }
            }

        preferencesCancellable = $showingPreferences
            .removeDuplicates()
            .sink { [weak self] showing in
                if !showing {
                    self?.preferencesResizeCancellable?.cancel()
                    self?.preferencesResizeCancellable = nil
                    guard let controller = self?.preferencesWindowController else { return }
                    self?.preferencesWindowController = nil
                    controller.close()
                }
            }
    }

    func showPreferences(selectingTab tab: Int? = nil) {
        if let tab {
            preferencesSelectedTab = tab
        }
        showingPreferences = true

        if preferencesWindowController == nil {
            guard let soundManager, let store else { return }
            let preferences = PreferencesView(initialTab: preferencesSelectedTab)
                .environmentObject(soundManager)
                .environmentObject(store)

            let styleMask: NSWindow.StyleMask = [.titled, .closable]
            let titleBarHeight = NSWindow.frameRect(forContentRect: .zero, styleMask: styleMask).height
            let fittingHeight = NSHostingView(rootView: preferences).fittingSize.height
            let availableHeight = max(480, (NSScreen.main?.visibleFrame.height ?? .greatestFiniteMagnitude) - titleBarHeight)
            let contentHeight = min(fittingHeight, availableHeight)

            let window = PreferencesWindow(
                contentRect: NSRect(x: 0, y: 0, width: 560, height: contentHeight),
                styleMask: styleMask,
                backing: .buffered,
                defer: false
            )
            window.title = "Spellbreak Settings"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(red: 0.16, green: 0.14, blue: 0.22, alpha: 1.0)
            applyPreferencesContentView(to: window, rootView: preferences, fittingHeight: fittingHeight, availableHeight: availableHeight)
            window.center()
            window.collectionBehavior = [.moveToActiveSpace]
            window.isMovableByWindowBackground = false
            window.styleMask.remove(.resizable)

            preferencesWindowController = PreferencesWindowController(window: window) { [weak self] in
                self?.handlePreferencesWindowClosed()
            }

            // Re-fit smoothly whenever StoreKit resolves trial/unlock state or products load
            // so the unlock row & caption never clip at the bottom on first launch.
            preferencesResizeCancellable = Publishers.CombineLatest3(
                store.$access,
                store.$unlockProduct,
                store.$problem
            )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _ in
                self?.refitPreferencesWindowIfNeeded()
            }
        } else if let tab {
            NotificationCenter.default.post(
                name: PreferencesView.selectTabNotification,
                object: nil,
                userInfo: ["tab": tab]
            )
        }

        preferencesWindowController?.showWindow(nil)
        preferencesWindowController?.window?.makeKeyAndOrderFront(nil)
        preferencesWindowController?.window?.makeFirstResponder(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func applyPreferencesContentView<V: View>(
        to window: NSWindow,
        rootView: V,
        fittingHeight: CGFloat,
        availableHeight: CGFloat
    ) {
        let needsScroll = fittingHeight > availableHeight
        preferencesUsingScrollView = needsScroll
        let contentHeight = min(fittingHeight, availableHeight)
        if needsScroll {
            window.contentView = NSHostingView(
                rootView: ScrollView { rootView }
                    .frame(width: 560, height: contentHeight)
            )
        } else {
            window.contentView = NSHostingView(rootView: rootView)
        }
    }

    private func refitPreferencesWindowIfNeeded() {
        guard let window = preferencesWindowController?.window,
              let soundManager,
              let store else { return }

        let probe = PreferencesView(initialTab: preferencesSelectedTab)
            .environmentObject(soundManager)
            .environmentObject(store)
        let styleMask: NSWindow.StyleMask = [.titled, .closable]
        let titleBarHeight = NSWindow.frameRect(forContentRect: .zero, styleMask: styleMask).height
        let screen = window.screen ?? NSScreen.main
        let availableHeight = max(480, (screen?.visibleFrame.height ?? .greatestFiniteMagnitude) - titleBarHeight)
        let fittingHeight = NSHostingView(rootView: probe).fittingSize.height
        let needsScroll = fittingHeight > availableHeight
        if needsScroll != preferencesUsingScrollView {
            applyPreferencesContentView(
                to: window,
                rootView: probe,
                fittingHeight: fittingHeight,
                availableHeight: availableHeight
            )
        }
        let targetContentHeight = min(fittingHeight, availableHeight)
        let currentContentHeight = window.contentLayoutRect.height

        guard abs(targetContentHeight - currentContentHeight) > 2 else { return }

        // Keep top-left corner anchored while growing/shrinking downward, clamped onto visibleFrame
        let oldFrame = window.frame
        var newFrame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 560, height: targetContentHeight))
        newFrame.origin.x = oldFrame.origin.x
        newFrame.origin.y = oldFrame.maxY - newFrame.height
        if let visible = screen?.visibleFrame, newFrame.minY < visible.minY {
            newFrame.origin.y = visible.minY
        }
        window.setFrame(newFrame, display: true, animate: false)
    }

    private func handlePreferencesWindowClosed() {
        preferencesResizeCancellable?.cancel()
        preferencesResizeCancellable = nil
        preferencesWindowController = nil
        if showingPreferences {
            showingPreferences = false
        }
    }

    private func showOverlayWindow() {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            showingOverlay = false
            return
        }
        let pointer = NSEvent.mouseLocation
        let primaryScreen = screens.first { NSMouseInRect(pointer, $0.frame, false) }
            ?? NSScreen.main
            ?? screens.first

        overlayWindowController = OverlayWindowController(frame: primaryScreen?.frame, allowsKey: true)
        guard let window = overlayWindowController?.window,
              let soundManager else {
            showingOverlay = false
            return
        }

        let palette = AuroraPalette.resolve(theme: UserDefaults.standard.string(forKey: "visualTheme") ?? "aurora")
        activeOverlayPalette = palette
        let overlayView = OverlayWindow(palette: palette)
            .environmentObject(self)
            .environmentObject(soundManager)

        window.contentView = TransparentHostingView(rootView: overlayView)
        window.isOpaque = false
        window.backgroundColor = NSColor.clear
        window.isReleasedWhenClosed = false

        installOverlayKeyMonitor()
        rebuildMirrorWindows(screens: screens, excluding: primaryScreen, palette: palette)

        mirrorWindowControllers.forEach { $0.window?.orderFrontRegardless() }
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(self)
        NSApp.activate(ignoringOtherApps: true)

        reassertOverlayVisibility(attempt: 1)
    }

    private func installOverlayKeyMonitor() {
        if let existing = overlayKeyMonitor {
            NSEvent.removeMonitor(existing)
            overlayKeyMonitor = nil
        }

        overlayKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self, self.showingOverlay else { return event }

            // Allow standard Command, Control, and Option shortcuts (Command-Q, VoiceOver chords, etc.) through untouched
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if !modifiers.intersection([.command, .control, .option]).isEmpty {
                return event
            }

            switch event.keyCode {
            case 48: // Tab — allow Full Keyboard Access focus traversal between overlay controls
                return event
            case 53: // Escape — gentle pulse, never system beep
                if event.type == .keyDown && !event.isARepeat {
                    NotificationCenter.default.post(name: OverlayWindow.escapePressed, object: nil)
                }
                return nil
            case 49: // Space — hold to skip (accessibility & keyboard parity with pointer hold)
                if event.type == .keyDown && !event.isARepeat {
                    NotificationCenter.default.post(
                        name: OverlayWindow.holdSkipChanged,
                        object: nil,
                        userInfo: ["pressing": true]
                    )
                } else if event.type == .keyUp {
                    NotificationCenter.default.post(
                        name: OverlayWindow.holdSkipChanged,
                        object: nil,
                        userInfo: ["pressing": false]
                    )
                }
                return nil
            case 46: // M — mute/unmute ambient audio during a break
                if event.type == .keyDown && !event.isARepeat {
                    NotificationCenter.default.post(name: OverlayWindow.toggleMute, object: nil)
                }
                return nil
            default:
                // Swallow stray keys during a break so they neither leak into Settings
                // behind the overlay nor trigger NSBeep().
                return nil
            }
        }
    }

    private func rebuildMirrorWindows(screens: [NSScreen], excluding primaryScreen: NSScreen?, palette: AuroraPalette) {
        mirrorWindowControllers.forEach { $0.close() }
        mirrorWindowControllers = screens
            .filter { $0.frame != primaryScreen?.frame }
            .map { screen in
                let mirror = OverlayWindowController(frame: screen.frame, allowsKey: false)
                mirror.window?.contentView = TransparentHostingView(rootView: OverlayMirror(palette: palette))
                mirror.window?.isReleasedWhenClosed = false
                return mirror
            }
    }

    /// Keep the interactive primary break window on a live display if monitors
    /// connect, disconnect, or enter clamshell mode mid-break.
    private func handleScreenParametersChanged() {
        if showingPreferences {
            refitPreferencesWindowIfNeeded()
        }
        guard showingOverlay else { return }

        let screens = NSScreen.screens
        guard let targetScreen = screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? screens.first,
              let primaryWindow = overlayWindowController?.window else {
            showingOverlay = false
            return
        }

        primaryWindow.setFrame(targetScreen.frame, display: true)
        rebuildMirrorWindows(screens: screens, excluding: targetScreen, palette: activeOverlayPalette)
        mirrorWindowControllers.forEach { $0.window?.orderFrontRegardless() }
        primaryWindow.orderFrontRegardless()
        primaryWindow.makeKeyAndOrderFront(self)
    }

    private func reassertOverlayVisibility(attempt: Int) {
        guard attempt <= 5 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 * Double(attempt)) { [weak self] in
            guard let self = self,
                  self.showingOverlay,
                  let window = self.overlayWindowController?.window,
                  !window.occlusionState.contains(.visible) else { return }
            self.mirrorWindowControllers.forEach { $0.window?.orderFrontRegardless() }
            window.orderFrontRegardless()
            self.reassertOverlayVisibility(attempt: attempt + 1)
        }
    }

    private func startStatusTimer() {
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledCommonTimer(
            withTimeInterval: 1.0,
            tolerance: 0.25,
            repeats: true
        ) { [weak self] _ in
            self?.updateTimeRemainingAndWarning()
        }
    }

    private func handleSystemWake() {
        if timerPaused {
            updateTimeRemainingAndWarning()
            return
        }
        guard timerRunning else { return }
        if !restartIntervalIfMacSlept() {
            let elapsed = max(0, Date().timeIntervalSince(lastBreakTime))
            let remaining = breakInterval - elapsed
            let wakeGracePeriod: TimeInterval = 180
            if remaining < wakeGracePeriod {
                lastBreakTime = Date().addingTimeInterval(wakeGracePeriod - breakInterval)
                lastBreakTimestamp = lastBreakTime.timeIntervalSince1970
                scheduleRepeatingBreakTimer()
            }
        }
        updateTimeRemainingAndWarning()
    }

    private func updateTimeRemainingAndWarning() {
        guard timerRunning else {
            hideCountdownPill()
            if timerPaused {
                let slept = measureSleepDurationAndAdvanceClock()
                if slept > 5 {
                    sleepAccumulatedWhilePaused += slept
                }
                if sleepAccumulatedWhilePaused >= PausePolicy.sleepResetThresholdSec {
                    resetConsecutivePauses()
                }
                restartIntervalIfUserCameBack()
                guard !showingOverlay else { return }
                guard let resumeDate = pausedUntil else {
                    if scheduledBreaksAllowed {
                        resumeTimer(freshInterval: false, playFeedback: false)
                    } else {
                        lockScheduledBreaks()
                    }
                    return
                }
                let remainingPause = resumeDate.timeIntervalSinceNow
                if remainingPause <= 0 {
                    if scheduledBreaksAllowed {
                        let restedDuringSleep = sleepAccumulatedWhilePaused >= max(60, currentBreakDurationSec)
                        resumeTimer(freshInterval: restedDuringSleep, playFeedback: false)
                    } else {
                        lockScheduledBreaks()
                    }
                    return
                }
                pauseTimeRemaining = remainingPause
                timeRemaining = pausedRemaining
            } else {
                timeRemaining = 0
                pauseTimeRemaining = 0
            }
            return
        }

        restartIntervalIfMacSlept()
        restartIntervalIfUserCameBack()

        let elapsed = max(0, Date().timeIntervalSince(lastBreakTime))
        let remaining = breakInterval - elapsed

        if remaining <= 0 {
            timeRemaining = 0
            hideCountdownPill()

            guard !showingOverlay else { return }
            if isEnvironmentBusy() {
                heldDueBreakForBusyEnvironment = true
                return
            }
            if heldDueBreakForBusyEnvironment {
                // Coming out of a call, fullscreen app, or screen share: grant a calm
                // 15s heads-up pill instead of blindsiding immediately on hangup.
                grantPostBusyRunway()
                return
            }
            if deferDuringFullscreen && isMidSentence() {
                return
            }
            if scheduledBreaksAllowed {
                triggerBreak(resetTimerSchedule: true)
            } else {
                lockScheduledBreaks()
            }
            return
        }

        timeRemaining = remaining
        updateCountdownPill()
    }

    /// Show the floating countdown pill during the final seconds before a
    /// break; hide it when busy or away so it never photobombs fullscreen apps or calls.
    /// Deliberately excludes active typing so keystrokes neither flicker the pill nor
    /// burn the 30s post-due typing grace early.
    private func updateCountdownPill() {
        let shouldShow = scheduledBreaksAllowed
            && !userIsAway
            && timerRunning
            && !showingOverlay
            && timeRemaining > 0
            && timeRemaining <= breakWarningLeadTime
            && breakInterval > breakWarningLeadTime
            && !isEnvironmentBusy()

        guard shouldShow else {
            hideCountdownPill()
            return
        }

        if countdownWindowController == nil {
            countdownWindowController = BreakCountdownWindowController(appState: self)
        } else {
            countdownWindowController?.updateScreenPositionIfNeeded()
        }
        countdownWindowController?.window?.orderFrontRegardless()
    }

    private func hideCountdownPill() {
        guard let controller = countdownWindowController else { return }
        countdownWindowController = nil

        guard let window = controller.window else {
            controller.close()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.35
            window.animator().alphaValue = 0
        }, completionHandler: {
            controller.close()
        })
    }

    private func restoreTimerState() {
        let now = Date()
        if lastPauseTimestamp > 0,
           now.timeIntervalSince1970 - lastPauseTimestamp < PausePolicy.pauseDurationSec * 2 {
            consecutivePauses = min(max(0, storedConsecutivePauses), PausePolicy.maxConsecutivePauses)
        } else {
            resetConsecutivePauses()
        }

        // Restore an active timed pause (or auto-resume if its window elapsed while closed)
        if let resumeDate = PausePolicy.clampedResumeDate(storedTimestamp: pausedUntilTimestamp, now: now) {
            guard scheduledBreaksAllowed else {
                stopTimer()
                return
            }
            let remainingPause = resumeDate.timeIntervalSince(now)
            let savedBreakRemaining = pausedRemainingSec.isFinite ? min(max(0, pausedRemainingSec), breakInterval) : 0
            let startedAt = lastPauseTimestamp > 0
                ? Date(timeIntervalSince1970: lastPauseTimestamp)
                : resumeDate.addingTimeInterval(-PausePolicy.pauseDurationSec)
            if remainingPause > 0 {
                pausedUntil = resumeDate
                pausedStartedAt = startedAt
                sleepAccumulatedWhilePaused = 0
                pausedUntilTimestamp = resumeDate.timeIntervalSince1970
                pausedRemaining = savedBreakRemaining
                pausedRemainingSec = savedBreakRemaining
                timerPaused = true
                timeRemaining = savedBreakRemaining
                pauseTimeRemaining = remainingPause
                lastTickWallClock = now
                lastTickUptime = ProcessInfo.processInfo.systemUptime
                startStatusTimer()
                return
            } else {
                pausedRemaining = savedBreakRemaining
                let expiredAgo = now.timeIntervalSince(resumeDate)
                let startFresh = expiredAgo >= breakInterval
                if startFresh {
                    resetConsecutivePauses()
                }
                resumeTimer(
                    freshInterval: startFresh,
                    playFeedback: false,
                    elapsedWhilePausedOverride: max(0, now.timeIntervalSince(startedAt))
                )
                return
            }
        }

        guard timerWasRunning && lastBreakTimestamp > 0 else { return }
        guard scheduledBreaksAllowed else {
            timerWasRunning = false
            return
        }

        let lastBreak = Date(timeIntervalSince1970: lastBreakTimestamp)
        let elapsed = max(0, now.timeIntervalSince(lastBreak))

        if elapsed < breakInterval {
            lastBreakTime = lastBreak
            timerRunning = true

            let remainingTime = breakInterval - elapsed
            timer = Timer.scheduledCommonTimer(
                withTimeInterval: max(0.1, remainingTime),
                tolerance: 0.5,
                repeats: false
            ) { [weak self] _ in
                self?.checkAndTriggerBreak()
                guard let self = self, self.timerRunning else { return }
                self.scheduleRepeatingBreakTimer()
            }

            startStatusTimer()
            updateTimeRemainingAndWarning()
        } else if elapsed < breakInterval * 2 {
            timerRunning = true
            timerWasRunning = true

            let grace: TimeInterval = 5
            lastBreakTime = Date().addingTimeInterval(grace - breakInterval)
            timer = Timer.scheduledCommonTimer(withTimeInterval: grace, repeats: false) { [weak self] _ in
                guard let self = self else { return }
                self.checkAndTriggerBreak()
                if self.timerRunning {
                    self.scheduleRepeatingBreakTimer()
                }
            }

            startStatusTimer()
            updateTimeRemainingAndWarning()
        } else {
            timerWasRunning = false
        }
    }
}
