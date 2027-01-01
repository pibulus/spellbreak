# Privacy Policy for Spellbreak

*Last updated: January 2, 2027*

## Data Collection

Spellbreak collects zero data.

- No analytics, tracking, telemetry, or crash reporting
- No developer-server network requests of its own (the app carries no network entitlement; Mac App Store builds communicate with Apple through StoreKit for product metadata, trials, purchases, and entitlement verification)
- No accounts or cloud storage
- No camera access
- No audio recording or microphone capture

## Local Activity Checks

When **Pause while busy** is enabled, Spellbreak inspects local macOS system metadata so a break waits out calls, presentations, drags, and active typing. These reads stay in memory, are never transmitted, and are not written to logs:

- **Fullscreen windows**: reads the on-screen window list reported by macOS (owner name, window layer, and bounds) to detect a window covering a display, including notched-MacBook full-screen spaces. Window titles and screen contents are never read.
- **Audio input classification**: queries Core Audio for each device's name, transport type, input/output stream counts, and `kAudioDevicePropertyDeviceIsRunningSomewhere` running flag. Only dedicated physical microphone inputs count as busy; virtual/loopback routers and full-duplex audio interfaces are skipped. Audio samples are never captured, read, or requested, and macOS does not prompt for microphone permission.
- **Display-sleep assertions**: queries IOKit (`IOPMCopyAssertionsByProcess` and `IOPMCopyAssertionsStatus`) for assertion type, process name, and assertion reason string to detect active calls, screen sharing, recording, or hands-off video playback. Process names and reasons are matched in memory and not retained.
- **Input timing**: queries Quartz (`CGEventSource.secondsSinceLastEventType`) for elapsed seconds since the last keyboard/mouse event and reads the current mouse-button state and `NSEvent.pressedMouseButtons`. Keystrokes, key content, and screen contents are never inspected or recorded. This is timing only, not global keystroke logging.
- **Local shortcuts**: keyboard events delivered to Spellbreak's own windows are handled locally for the break overlay (Space hold-to-skip, M mute, Escape pulse), menu hold-to-pause, and standard shortcuts. They are not recorded and are not captured system-wide.

Turning **Pause while busy** off in Settings stops the busy deferral checks.

To count time away from the Mac as a completed break, Spellbreak also checks total input idle seconds via `CGEventSource` alongside `IOPMCopyAssertionsStatus` display-awake state and macOS screen-lock/display-sleep notifications. These values stay in memory and are discarded when no longer needed.

## Local Storage

Settings stay in standard macOS `UserDefaults` inside the app container and never leave the Mac:

- Timing preferences (`breakIntervalMin`, `breakDurationSec`, `lockMode`, `deferDuringFullscreen`)
- Visual, audio, and message preferences (`visualTheme`, `showBreakMessage`, `musicEnabled`, `soundEffectsEnabled`)
- Session continuity keys (`hasLaunchedBefore`, `timerWasRunning`, `lastBreakTimestamp`, `pausedUntilTimestamp`, `pausedRemainingSec`, `consecutivePauseCount`, `lastPauseTimestamp`)
- Recently displayed break lines (`recentBreakMessages`) so lines do not repeat immediately
- Mac App Store builds only: local entitlement bookkeeping (`storeLastVerifiedGrantAt`, `storeTrialClockHighWater`, `storeLastSeenUptime`, `storeLastSeenWall`) used to bound verification grace and detect implausible clock changes; this is derived from StoreKit entitlement state and is not purchase analytics.

## System Permissions

Spellbreak does not request macOS privacy permissions (camera, microphone, screen recording, Accessibility, Input Monitoring, or global keyboard access) for its checks. **Launch at Login** uses `SMAppService` and remains off until enabled in Settings. App Store review and runtime status of these local metadata queries should still be verified on a clean account.

## Purchases

- **Mac App Store build**: the 7-day trial and one-time unlock are non-consumable In-App Purchases processed by Apple via StoreKit. Apple processes product metadata, purchase, restore, and entitlement state; Spellbreak reads verified entitlement results and never sees payment details or Apple Account credentials.
- **Standalone direct build**: runs unlocked outside the App Store with no StoreKit linkage, license server, receipt check, or payment record on the Mac.

## Website

The Spellbreak app operates locally with no developer servers or analytics; Mac App Store builds communicate with Apple via StoreKit for product metadata, trial and unlock verification. Separately, the website at `spellbreak.app` counts aggregate page views on self-hosted hardware without cookies, ad trackers, or personal profiles. Square processes direct checkout on its own site.

## Contact

Privacy questions: pibulus@gmail.com

## Updates

Material changes to this policy will update the date at the top of this page.
