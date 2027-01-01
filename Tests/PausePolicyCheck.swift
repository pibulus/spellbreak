//
//  PausePolicyCheck.swift
//  Spellbreak
//
//  Compiles against the real Utilities.swift and SpellTextGenerator.swift to pin
//  Spellbreak's bounded pause, relative hold-to-pause scaling, and auto-resume
//  runway behavior. Run with: ./scripts/pause-policy-check.sh
//

import Foundation

@main
struct PausePolicyCheck {
    static func main() {
        // 1. Base hold scales proportionally with configured break duration
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 10, consecutivePauses: 0) == 4)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 20, consecutivePauses: 0) == 4)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 30, consecutivePauses: 0) == 5)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 60, consecutivePauses: 0) == 6)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 90, consecutivePauses: 0) == 8)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 120, consecutivePauses: 0) == 9)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 180, consecutivePauses: 0) == 12)
        print("ok: hold-to-pause scales proportionally across break durations (4s–12s)")

        // 2. Escalation adds +3s per consecutive pause without completing a break
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 20, consecutivePauses: 1) == 7)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 20, consecutivePauses: 2) == 10)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 180, consecutivePauses: 1) == 15)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: 180, consecutivePauses: 2) == 18)

        // Corrupt inputs stay safely bounded
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: .nan, consecutivePauses: -5) == 4)
        precondition(PausePolicy.requiredHoldDuration(breakDurationSec: .infinity, consecutivePauses: 99) == 13)
        print("ok: consecutive pause escalation and corrupt-input bounds hold")

        // 3. Pause cap & Lock mode countdown guard
        precondition(PausePolicy.canPause(consecutivePauses: 0, lockMode: false, inCountdown: false))
        precondition(PausePolicy.canPause(consecutivePauses: 2, lockMode: false, inCountdown: true))
        precondition(!PausePolicy.canPause(consecutivePauses: 3, lockMode: false, inCountdown: false))
        precondition(PausePolicy.canPause(consecutivePauses: 0, lockMode: true, inCountdown: false))
        precondition(!PausePolicy.canPause(consecutivePauses: 0, lockMode: true, inCountdown: true))
        print("ok: 3-pause cap and Lock mode countdown lock enforced")

        // 4. Persisted auto-resume deadline clamping
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        precondition(PausePolicy.clampedResumeDate(storedTimestamp: 0, now: now) == nil)
        precondition(PausePolicy.clampedResumeDate(storedTimestamp: -100, now: now) == nil)
        precondition(PausePolicy.clampedResumeDate(storedTimestamp: .nan, now: now) == nil)
        precondition(PausePolicy.clampedResumeDate(storedTimestamp: .infinity, now: now) == nil)

        let validFuture = now.addingTimeInterval(12 * 60)
        precondition(PausePolicy.clampedResumeDate(storedTimestamp: validFuture.timeIntervalSince1970, now: now) == validFuture)

        let tamperedFarFuture = now.addingTimeInterval(365 * 86_400)
        let clamped = PausePolicy.clampedResumeDate(storedTimestamp: tamperedFarFuture.timeIntervalSince1970, now: now)
        precondition(clamped == now.addingTimeInterval(PausePolicy.pauseDurationSec))

        let expiredPast = now.addingTimeInterval(-300)
        precondition(PausePolicy.clampedResumeDate(storedTimestamp: expiredPast.timeIntervalSince1970, now: now) == expiredPast)
        print("ok: auto-resume deadline clamps tampered timestamps and detects expiry")

        // 5. Resume runway counts active elapsed pause time and pads due breaks to 15s
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 4, elapsedWhilePaused: 0, breakInterval: 1200) == 15)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 4, elapsedWhilePaused: 120, breakInterval: 1200) == 15)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 900, elapsedWhilePaused: 1800, breakInterval: 1200) == 15)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 2502, elapsedWhilePaused: 300, breakInterval: 2700) == 2202)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 2502, elapsedWhilePaused: 1800, breakInterval: 2700) == 702)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 720, elapsedWhilePaused: 0, breakInterval: 1200) == 720)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 2400, elapsedWhilePaused: 0, breakInterval: 1200) == 1200)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: 0, elapsedWhilePaused: 0, breakInterval: 1200) == 15)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: -5, elapsedWhilePaused: 0, breakInterval: 1200) == 1200)
        precondition(PausePolicy.resumedBreakRemaining(pausedRemaining: .nan, elapsedWhilePaused: .nan, breakInterval: 1200) == 1200)
        print("ok: resumed break runway counts active paused screen time and pads due breaks to 15s")

        // 6. SpellTextGenerator handles pausedCount smoothly
        let line = SpellTextGenerator.generateMessage(breakCount: 1, skippedCount: 0, lastBreakInterval: 600, pausedCount: 2)
        precondition(!line.isEmpty)
        print("ok: SpellTextGenerator accepts pausedCount (\"\(line)\")")

        print("PausePolicy check passed")
    }
}
