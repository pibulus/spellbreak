//
//  Utilities.swift
//  Spellbreak
//
//  Small shared helpers used across the app.
//

import Foundation
import SwiftUI
import AppKit
import CoreAudio
import AudioToolbox
import IOKit.pwr_mgt

// MARK: - Clamped Timing Bounds
enum SpellbreakLimits {
    static let durationOptions: [Double] = [10, 15, 20, 30, 60, 90, 120, 180]
    static let intervalOptions: [Double] = [15, 20, 25, 30, 45, 60, 90, 120, 180]

    static let durationRange: ClosedRange<Double> = 10...180
    static let defaultDurationSec: Double = 20

    static let intervalRange: ClosedRange<Double> = 15...180
    static let defaultIntervalMin: Double = 20

    /// Snaps corrupt or hand-edited UserDefaults (`defaults write` NaN, ±infinity, 1e100,
    /// zero, negative, or off-grid values like 22.5) to the nearest supported slider
    /// option. Shared by the engine, labels, slider and accessibility so every surface
    /// agrees on one finite value and no Int cast can trap.
    static func nearestSupported(_ raw: Double, options: [Double], fallback: Double) -> Double {
        let fallbackOption = options.first(where: { $0 == fallback }) ?? options.first ?? fallback
        guard let lowest = options.first, let highest = options.last else { return fallbackOption }
        guard raw.isFinite, raw > 0 else { return fallbackOption }
        // Bound first so huge finite values (e.g. 1e100) can't tie every option's
        // distance in floating point and snap to the wrong end.
        let bounded = min(max(raw, lowest), highest)
        return options.min { abs($0 - bounded) < abs($1 - bounded) } ?? fallbackOption
    }

    static func clampDuration(_ raw: Double) -> Double {
        nearestSupported(raw, options: durationOptions, fallback: defaultDurationSec)
    }

    static func clampInterval(_ raw: Double) -> Double {
        nearestSupported(raw, options: intervalOptions, fallback: defaultIntervalMin)
    }
}

// MARK: - Pause Policy (Cognitive Ergonomics)
/// Pausing is always bounded and deliberate: every pause auto-resumes, costs a
/// proportional hold that escalates as dodges pile up, and caps per break cycle
/// so Spellbreak can never sit silently disabled for hours.
enum PausePolicy {
    static let pauseDurationSec: TimeInterval = 30 * 60
    static let maxConsecutivePauses: Int = 3
    static let escalationStepSec: TimeInterval = 3
    /// Minimum runway granted on resume so a break paused at 0:04 lands with a
    /// calm countdown pill instead of a jump-scare.
    static let minimumResumeRunwaySec: TimeInterval = 15
    /// Sleep duration long enough to count as a genuine rest away from the screen
    /// and reset consecutive pause friction.
    static let sleepResetThresholdSec: TimeInterval = 15 * 60

    static func canPause(consecutivePauses: Int, lockMode: Bool, inCountdown: Bool) -> Bool {
        guard !(lockMode && inCountdown) else { return false }
        return max(0, consecutivePauses) < maxConsecutivePauses
    }

    /// Hold duration scales with both the configured break length (4s for 10–20s
    /// breaks up to 12s for 3m breaks) and consecutive pauses taken without
    /// completing a break (+3s each).
    static func requiredHoldDuration(breakDurationSec: Double, consecutivePauses: Int) -> TimeInterval {
        let clampedBreak = SpellbreakLimits.clampDuration(breakDurationSec)
        let base = min(max((3.0 + clampedBreak / 20.0).rounded(), 4.0), 12.0)
        let prior = min(max(0, consecutivePauses), maxConsecutivePauses)
        return base + Double(prior) * escalationStepSec
    }

    /// Clamps a persisted auto-resume deadline so corrupt UserDefaults can never
    /// strand Spellbreak paused beyond one pause window.
    static func clampedResumeDate(storedTimestamp: Double, now: Date = Date()) -> Date? {
        guard storedTimestamp.isFinite, storedTimestamp > 0 else { return nil }
        let raw = Date(timeIntervalSince1970: storedTimestamp)
        let maxDate = now.addingTimeInterval(pauseDurationSec)
        return min(raw, maxDate)
    }

    /// Remaining break countdown when resuming from a pause: counts active screen
    /// time spent paused against the remaining interval (so working through a 30m
    /// pause doesn't stretch a 45m cycle to 75m), while always granting at least
    /// the 15s heads-up runway when a break is now due.
    static func resumedBreakRemaining(
        pausedRemaining: TimeInterval,
        elapsedWhilePaused: TimeInterval = 0,
        breakInterval: TimeInterval
    ) -> TimeInterval {
        let safeInterval = max(minimumResumeRunwaySec, breakInterval.isFinite ? breakInterval : SpellbreakLimits.defaultIntervalMin * 60)
        guard pausedRemaining.isFinite, pausedRemaining >= 0 else { return safeInterval }
        let safeElapsed = elapsedWhilePaused.isFinite ? max(0, elapsedWhilePaused) : 0
        let adjusted = pausedRemaining - safeElapsed
        return min(max(adjusted, minimumResumeRunwaySec), safeInterval)
    }
}

// MARK: - Palette
extension Color {
    /// Spellbreak's signature gradient colors
    static let spellPink = Color(red: 0.95, green: 0.4, blue: 0.8)
    static let spellCoral = Color(red: 1.0, green: 0.6, blue: 0.5)
    static let spellPeach = Color(red: 1.0, green: 0.7, blue: 0.5)

    /// Warm near-white for break text and overlay chrome. Absolute white is never
    /// used anywhere in the fleet — on a dark aurora it reads as a hole punched in
    /// the screen, where cream reads as light.
    static let spellCream = Color(red: 0.984, green: 0.953, blue: 0.906)

    /// Warm near-black for ink on light chips. Absolute black is as banned as
    /// absolute white, and on a cream chip it reads as a hole rather than as type.
    static let spellInk = Color(red: 0.118, green: 0.090, blue: 0.078)
}

extension Timer {
    /// Creates a timer on the main run loop in .common mode so it keeps
    /// firing during event tracking (open menus, slider drags).
    static func scheduledCommonTimer(
        withTimeInterval interval: TimeInterval,
        tolerance: TimeInterval = 0,
        repeats: Bool,
        block: @escaping (Timer) -> Void
    ) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats, block: block)
        if tolerance > 0 {
            timer.tolerance = tolerance
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

extension TimeInterval {
    /// Countdown format ("7:05") shared by the menu bar and popover; safe on NaN/overflow.
    var mmss: String {
        guard isFinite else { return "0:00" }
        let clamped = min(max(self, 0), 359_999)
        let total = Int(clamped)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// Spoken VoiceOver countdown ("7 minutes, 5 seconds" or "18 seconds").
    var spokenDuration: String {
        guard isFinite else { return "0 seconds" }
        let total = Int(min(max(self, 0), 359_999))
        let mins = total / 60
        let secs = total % 60
        let minPart = mins == 1 ? "1 minute" : "\(mins) minutes"
        let secPart = secs == 1 ? "1 second" : "\(secs) seconds"
        if mins > 0 && secs > 0 {
            return "\(minPart), \(secPart)"
        } else if mins > 0 {
            return minPart
        } else {
            return secPart
        }
    }
}

// MARK: - Is the user in the middle of something?
/// A break that lands on top of a fullscreen game or a live video call is not a break,
/// it's an interruption. Same for a film, a presentation, or a meeting.
enum ScreenBusy {
    struct ScreenGeometry {
        let quartzFrame: CGRect
        let notchTopInset: CGFloat
    }

    /// Why a break is being held. Confirmed live calls, microphone use and dedicated
    /// fullscreen spaces stay protected; heuristic/ambiguous signals are bounded and
    /// surfaced so the menu can say what the timer is waiting for.
    enum BusyReason: Equatable {
        case fullscreen
        case microphone
        case callOrShare
        case watchedVideo
        case ambiguous

        /// Short physical reason shown in the menu. Never an app name or assertion text.
        var label: String {
            switch self {
            case .fullscreen: return "full screen"
            case .microphone: return "audio input"
            case .callOrShare: return "call or share"
            case .watchedVideo: return "watched video"
            case .ambiguous: return "unknown activity"
            }
        }
    }

    struct BusyCheck: Equatable {
        let busy: Bool
        let reason: BusyReason?
        let isAmbiguous: Bool

        static let clear = BusyCheck(busy: false, reason: nil, isAmbiguous: false)
    }

    /// Tri-state detector: unknown (nil) is kept distinct from a confirmed clear
    /// read so a failed system query never becomes a silent indefinite hold.
    static func isBusy() -> Bool {
        check().busy
    }

    static func check() -> BusyCheck {
        let fullscreen = fullscreenCheck()
        if fullscreen == true {
            return BusyCheck(busy: true, reason: .fullscreen, isAmbiguous: false)
        }
        let mic = microphoneCheck()
        if mic == true {
            return BusyCheck(busy: true, reason: .microphone, isAmbiguous: false)
        }
        let assertions = screenRecordingOrWatchedVideoCheck()
        if assertions.busy {
            return BusyCheck(busy: true, reason: assertions.reason ?? .callOrShare, isAmbiguous: assertions.reason == .watchedVideo)
        }
        let unknown = fullscreen == nil || mic == nil || assertions.failed
        if unknown {
            return BusyCheck(busy: false, reason: .ambiguous, isAmbiguous: true)
        }
        return .clear
    }

    /// Seconds since the last keyboard, mouse or trackpad event, system-wide. Quartz
    /// answers without Input Monitoring permission: it's a timestamp, never the events.
    static func secondsSinceLastInput() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInputEvent)
    }

    /// Seconds since the last key press anywhere. Same deal: when, never which key.
    static func secondsSinceLastKeystroke() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    }

    /// True while any mouse or trackpad button is held down (dragging a file, scrubbing
    /// a timeline, resizing a window).
    static func isMouseButtonDown() -> Bool {
        NSEvent.pressedMouseButtons != 0
    }

    /// kCGAnyInputEventType — every event type at once, ~0 in the C header
    private static let anyInputEvent = CGEventType(rawValue: ~0)!

    /// Processes whose whole job is keeping the Mac awake while working — never treat
    /// them as an active film or screen share, or scheduled breaks would stop all day.
    private static let sleepBlockerProcesses: Set<String> = [
        "caffeinate", "caffeine", "amphetamine", "keepingyouawake", "lungo",
        "owly", "theine", "nosleep", "insomniax", "wimoweh", "jiggler", "spellbreak"
    ]

    /// Processes (or assertion substrings) that indicate active screen recording,
    /// screen sharing, live calls (even when muted), or live presentations.
    private static let captureProcessMarkers: [String] = [
        "quicktime", "obs", "loom", "screencapture", "replay", "cleanshot",
        "screenflow", "screen studio", "screenstudio", "snagit", "camtasia",
        "kap", "descript", "zoom", "cpthost", "teams", "webex", "webrtc",
        "discord", "slack", "facetime", "avconferenced", "whatsapp", "signal",
        "gather", "keynote", "powerpoint"
    ]

    private static let captureReasonMarkers: [String] = [
        "screen capture", "screen recording", "screen share", "screenshare",
        "screencapture", "screen broadcast", "recording", "webrtc",
        "videoconference", "video call"
    ]

    /// Virtual or loopback audio routers (e.g. BlackHole, eqMac, Aggregate Devices)
    /// often stay running whenever music plays — never mistake them for a live mic.
    private static let virtualAudioNameMarkers: [String] = [
        "blackhole", "soundflower", "loopback", "vb-cable", "vbcable",
        "background music", "eqmac", "obs virtual", "ndi audio",
        "existential audio", "rogue amoeba", "soundsource", "sonarworks"
    ]

    /// Pure evaluator for a single display-sleep power assertion, shared with tests.
    static func isBusyAssertion(
        processName: String,
        reason: String,
        handsOffInput: Bool
    ) -> Bool {
        let proc = processName.lowercased()
        if sleepBlockerProcesses.contains(proc) { return false }

        let lowerReason = reason.lowercased()
        let isCaptureOrCall = captureProcessMarkers.contains { proc.contains($0) }
            || captureReasonMarkers.contains { lowerReason.contains($0) }

        return isCaptureOrCall || handsOffInput
    }

    /// Pure classifier: does this assertion identify a call/share/recorder (confirmed,
    /// protected indefinitely) or merely hands-off playback (bounded heuristic)?
    static func busyAssertionReason(
        processName: String,
        reason: String,
        handsOffInput: Bool
    ) -> BusyReason? {
        guard isBusyAssertion(processName: processName, reason: reason, handsOffInput: handsOffInput) else {
            return nil
        }
        let proc = processName.lowercased()
        let lowerReason = reason.lowercased()
        let isCaptureOrCall = captureProcessMarkers.contains { proc.contains($0) }
            || captureReasonMarkers.contains { lowerReason.contains($0) }
        return isCaptureOrCall ? .callOrShare : .watchedVideo
    }

    /// Pure evaluator for CoreAudio input devices: returns true only for dedicated
    /// physical audio inputs (e.g. Built-in Mic, iPhone Continuity Mic, AirPods HFP
    /// input, standalone USB mics). Skips virtual/loopback routers (BlackHole, eqMac,
    /// Aggregate Devices) AND full-duplex hardware interfaces (outputStreamCount > 0,
    /// e.g. Scarlett 2i2 USB) because CoreAudio's `DeviceIsRunningSomewhere` is
    /// device-wide and fires on plain music playback through a duplex interface.
    static func shouldInspectAudioInputDevice(
        inputStreamCount: Int,
        outputStreamCount: Int,
        transportType: UInt32,
        name: String
    ) -> Bool {
        guard inputStreamCount > 0, outputStreamCount == 0 else { return false }
        return !isVirtualOrLoopbackAudioDevice(transportType: transportType, name: name)
    }

    /// Pure evaluator for CoreAudio input devices: returns true for virtual/loopback
    /// routers that must be ignored by microphone detection.
    static func isVirtualOrLoopbackAudioDevice(
        transportType: UInt32,
        name: String
    ) -> Bool {
        if transportType == kAudioDeviceTransportTypeVirtual
            || transportType == kAudioDeviceTransportTypeAggregate {
            return true
        }
        let lowerName = name.lowercased()
        return virtualAudioNameMarkers.contains { lowerName.contains($0) }
    }

    /// Inspects per-process display-sleep assertions (`IOPMCopyAssertionsByProcess`) so
    /// screen recordings / shares / calls always hold breaks, and windowed video playback
    /// holds breaks when the user is watching (hands off mouse + keyboard for 15s+)
    /// without getting tricked by stay-awake tools or active browsing next to a video.
    static func isScreenRecordingOrWatchedVideoActive() -> Bool {
        screenRecordingOrWatchedVideoCheck().busy
    }

    static func screenRecordingOrWatchedVideoCheck() -> (busy: Bool, reason: BusyReason?, failed: Bool) {
        var rawAssertions: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&rawAssertions) == kIOReturnSuccess,
              let byPid = rawAssertions?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
        else { return (false, nil, true) }

        let handsOffInput = secondsSinceLastInput() >= 15
        var watchedVideo = false

        for (_, list) in byPid {
            for entry in list {
                let type = (entry["AssertionTrueType"] as? String)
                    ?? (entry["AssertType"] as? String)
                    ?? ""
                guard type == "PreventUserIdleDisplaySleep" || type == "NoDisplaySleepAssertion" else {
                    continue
                }

                let proc = (entry["Process Name"] as? String) ?? ""
                let reason = (entry["AssertName"] as? String) ?? ""
                if let classified = busyAssertionReason(processName: proc, reason: reason, handsOffInput: handsOffInput) {
                    if classified == .callOrShare {
                        return (true, .callOrShare, false)
                    }
                    watchedVideo = true
                }
            }
        }
        return (watchedVideo, watchedVideo ? .watchedVideo : nil, false)
    }

    /// Is something keeping the display awake — a playing video, a call? It's how
    /// macOS knows not to dim the screen mid-film, and it's the difference between
    /// a still keyboard and an empty chair: someone gazing at YouTube is in the
    /// trance, not away from it. If powerd won't say, assume nothing is.
    static func displayIsHeldAwake() -> Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let assertions = status?.takeRetainedValue() as? [String: Int] else { return false }
        // kIOPMAssertPreventUserIdleDisplaySleep, and its older name. Both are
        // CFSTR() macros, which Swift can't import, hence the literals.
        return (assertions["PreventUserIdleDisplaySleep"] ?? 0) > 0
            || (assertions["NoDisplaySleepAssertion"] ?? 0) > 0
    }

    static func aFullscreenAppIsRunning() -> Bool {
        fullscreenCheck() == true
    }

    /// nil means the window list could not be read (unknown), not a confirmed clear.
    static func fullscreenCheck() -> Bool? {
        // Query WITHOUT .excludeDesktopElements so we can distinguish a maximized window
        // on a regular Desktop Space (where Finder's desktop window is on-screen) from a
        // dedicated macOS Full Screen Space on a notched MacBook (where the window sits
        // below safeAreaInsets.top AND Finder's desktop is NOT on-screen for that display).
        let options: CGWindowListOption = [.optionOnScreenOnly]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }

        let screens = NSScreen.screens
        guard !screens.isEmpty else { return false }
        let primaryHeight = screens[0].frame.height

        let geometries: [ScreenGeometry] = screens.map { screen in
            // Convert AppKit bottom-left origin to Quartz top-left origin so multi-monitor
            // bounds match exact displays instead of only comparing width/height.
            let quartzY = primaryHeight - (screen.frame.origin.y + screen.frame.height)
            let quartzRect = CGRect(
                x: screen.frame.origin.x,
                y: quartzY,
                width: screen.frame.width,
                height: screen.frame.height
            )
            // On notched MacBooks, Full Screen Spaces sit below the camera housing (~33-38pt).
            let menuInset = max(0, screen.frame.maxY - screen.visibleFrame.maxY)
            let notchInset = screen.safeAreaInsets.top > 0
                ? max(screen.safeAreaInsets.top, menuInset)
                : 0
            return ScreenGeometry(quartzFrame: quartzRect, notchTopInset: notchInset)
        }

        return isScreenCoveredByFullscreenWindow(screens: geometries, windows: windows)
    }

    /// Pure geometry evaluator shared with ScreenBusyCheck so both classic full-frame
    /// windows and notched-MacBook Full Screen Spaces can be regression-tested.
    static func isScreenCoveredByFullscreenWindow(
        screens: [ScreenGeometry],
        windows: [[String: Any]]
    ) -> Bool {
        guard !screens.isEmpty else { return false }

        // Track which displays currently have Finder's desktop layer on-screen (meaning
        // that display is on a normal Desktop Space, NOT a dedicated Full Screen Space).
        var desktopSpaceScreenIndices = Set<Int>()
        for window in windows {
            guard let layer = window[kCGWindowLayer as String] as? Int, layer < 0,
                  let owner = window[kCGWindowOwnerName as String] as? String, owner == "Finder",
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let x = bounds["X"] as? CGFloat,
                  let y = bounds["Y"] as? CGFloat,
                  let width = bounds["Width"] as? CGFloat,
                  let height = bounds["Height"] as? CGFloat
            else { continue }

            for (idx, screen) in screens.enumerated() {
                if abs(screen.quartzFrame.origin.x - x) <= 2 &&
                   abs(screen.quartzFrame.origin.y - y) <= 2 &&
                   abs(screen.quartzFrame.width - width) <= 2 &&
                   abs(screen.quartzFrame.height - height) <= 2 {
                    desktopSpaceScreenIndices.insert(idx)
                }
            }
        }

        for window in windows {
            // Layer 0 is the normal document layer. Our own overlay sits far above it,
            // as do the menu bar and the dock, so this skips the system's furniture.
            guard let layer = window[kCGWindowLayer as String] as? Int, layer == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let x = bounds["X"] as? CGFloat,
                  let y = bounds["Y"] as? CGFloat,
                  let width = bounds["Width"] as? CGFloat,
                  let height = bounds["Height"] as? CGFloat,
                  let owner = window[kCGWindowOwnerName as String] as? String,
                  owner != "Spellbreak"
            else { continue }

            for (idx, screen) in screens.enumerated() {
                let frame = screen.quartzFrame
                let matchesX = abs(frame.origin.x - x) <= 2 && abs(frame.width - width) <= 2
                guard matchesX else { continue }

                // 1. Classic full-frame window (borderless game, Keynote presentation, video player)
                if abs(frame.origin.y - y) <= 2 && abs(frame.height - height) <= 2 {
                    return true
                }

                // 2. Notched MacBook native Full Screen Space: macOS places the window right below
                //    the camera housing (Y ≈ frame.minY + notchTopInset, Height ≈ frame.height - notchTopInset)
                //    on a dedicated Space where Finder's desktop is NOT on-screen.
                if screen.notchTopInset > 0 && !desktopSpaceScreenIndices.contains(idx) {
                    let expectedY = frame.origin.y + screen.notchTopInset
                    let expectedH = frame.height - screen.notchTopInset
                    if abs(expectedY - y) <= 3 && abs(expectedH - height) <= 3 {
                        return true
                    }
                }
            }
        }

        return false
    }

    /// Checks if any dedicated physical microphone input device (built-in mic,
    /// AirPods input, Continuity mic, standalone USB mic) is actively capturing audio,
    /// while skipping virtual/loopback routers (BlackHole, eqMac, Aggregate) and
    /// full-duplex audio interfaces (where DeviceIsRunningSomewhere fires on playback).
    static func isMicrophoneInUse() -> Bool {
        microphoneCheck() == true
    }

    /// nil means at least one read failed and no active microphone was confirmed, so
    /// the result is unknown rather than a confirmed clear.
    static func microphoneCheck() -> Bool? {
        var devicesAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddress,
            0,
            nil,
            &dataSize
        ) == noErr, dataSize > 0 else {
            return nil
        }

        let count = Int(dataSize) / MemoryLayout<AudioObjectID>.size
        var deviceIDs = [AudioObjectID](repeating: AudioObjectID(kAudioObjectUnknown), count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddress,
            0,
            nil,
            &dataSize,
            &deviceIDs
        ) == noErr else {
            return nil
        }

        var readFailed = false
        for deviceID in deviceIDs where deviceID != AudioObjectID(kAudioObjectUnknown) {
            var inputStreamsAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var inputStreamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(deviceID, &inputStreamsAddr, 0, nil, &inputStreamSize) == noErr,
                  inputStreamSize > 0 else {
                continue
            }

            var outputStreamsAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var outputStreamSize: UInt32 = 0
            let outputSizeStatus = AudioObjectGetPropertyDataSize(deviceID, &outputStreamsAddr, 0, nil, &outputStreamSize)
            guard outputSizeStatus == noErr else {
                // Without the output stream count a duplex interface can't be ruled out.
                readFailed = true
                continue
            }

            var transportType: UInt32 = kAudioDeviceTransportTypeUnknown
            var transportSize = UInt32(MemoryLayout<UInt32>.size)
            var transportAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyTransportType,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectGetPropertyData(deviceID, &transportAddr, 0, nil, &transportSize, &transportType)

            var nameRef: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var nameAddr = AudioObjectPropertyAddress(
                mSelector: kAudioObjectPropertyName,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let name: String
            if AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, &nameRef) == noErr,
               let cfName = nameRef?.takeRetainedValue() as String? {
                name = cfName
            } else {
                name = ""
            }

            let inCount = Int(inputStreamSize) / MemoryLayout<AudioStreamID>.size
            let outCount = Int(outputStreamSize) / MemoryLayout<AudioStreamID>.size
            guard shouldInspectAudioInputDevice(
                inputStreamCount: inCount,
                outputStreamCount: outCount,
                transportType: transportType,
                name: name
            ) else {
                continue
            }

            var isRunning: UInt32 = 0
            var runningSize = UInt32(MemoryLayout<UInt32>.size)
            var runningAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let runningStatus = AudioObjectGetPropertyData(deviceID, &runningAddr, 0, nil, &runningSize, &isRunning)
            if runningStatus == noErr {
                if isRunning != 0 { return true }
            } else {
                readFailed = true
            }
        }

        return readFailed ? nil : false
    }
}
