# Spellbreak — App Store Listing

Paste-ready copy for App Store Connect. Every claim here is checked against the
code; if a feature changes, change this file with it.

For the step-by-step submission walkthrough, see
[`APP_STORE_SUBMISSION.md`](APP_STORE_SUBMISSION.md).

---

## App Name

Spellbreak

## Subtitle

Gentle Screen Break Timer

## Promotional Text

A menu bar break timer for macOS. Set a rhythm, choose a short pause, and let animated color fill the screen for a moment.

## Description

Spellbreak is a break timer for the Mac menu bar. Choose how often breaks arrive and how long they last. When one begins, a full screen color field fills every display for a short pause.

Choose a look: Aurora shifts with the time of day, Ember stays warm, Violet stays cool, and Surprise rolls a fresh harmonious palette for each break. Turn the optional message on or off, and turn chimes or ambient sound on or off.

A floating 15-second heads-up appears before each break. Start Spellbreak at login, or let it defer breaks while a full screen app is open, microphone input is active, or typing is underway. Time away from the Mac counts as a break. Lock mode hides the hold to skip control.

Breaks last 10 seconds to 3 minutes, at intervals from 15 minutes to 3 hours. Spellbreak runs on macOS 13 or later.

Settings stay on the Mac. Spellbreak has no accounts, ads, or analytics, and makes no network requests of its own. Try it for 7 days, then unlock it with a single purchase. No subscription.

## Keywords

eyes,eye strain,rest,posture,stretch,pause,reminder,focus,menu bar,aurora,20-20-20,mindful

(90 of 100. Drops `screen`, `break`, and `timer` because the app name and subtitle already index them, and omits `pomodoro` because the maximum break length is 3 minutes.)

## Category
Primary: Productivity

## Price

> **Live offer today: A$19 once, unlocked, from spellbreak.app.** The direct DMG
> is built without `-DAPP_STORE`, so no trial and no lock. Both MAS signing
> certificates, `Spellbreak_MAS.provisionprofile`, and `dist/Spellbreak-v1.2.2-mas.pkg`
> are built and verified locally; the App Store columns below describe the MAS
> lane once the App Store Connect app record is created and submitted.

For the App Store build, the app is **Free** and the price lives on the unlock
in-app purchase: **US$9.99 · A$14.99**, one time, after a 7-day trial. Setup and
reasoning are in the
[submission guide](APP_STORE_SUBMISSION.md#pricing).

## In-App Purchases
Two non-consumables: app → Monetization → In-App Purchases. A first IAP has to
ship *with* an app version, so attach both to 1.2.2 before you submit. Product IDs
must match `Store.swift` exactly.

| | Trial | Unlock |
| --- | --- | --- |
| Reference name | 7-Day Trial | Unlock |
| Product ID | `com.pabloalvarado.spellbreak.trial` | `com.pabloalvarado.spellbreak.unlock` |
| Type | Non-Consumable | Non-Consumable |
| Price | Free ($0) | US$9.99 base, Australia set to A$14.99 |
| Display name (30) | 7-Day Trial | Unlock Spellbreak |
| Description (45) | Try scheduled breaks free for 7 days. | Scheduled breaks for good. One purchase. |
| Family Sharing | Off | On (can't be turned off later) |
| Review screenshot | `screenshots/iap-review/iap-01-trial-7day.png` (Settings before trial: "Try Free for 7 Days") | `screenshots/iap-review/iap-02-unlock.png` (Settings during trial: "Unlock · A$14.99") |
| Review notes | Free time-based trial per guideline 3.1.1. Its purchase date starts the 7-day clock. | One-time unlock of scheduled breaks once the trial ends. |

The trial *must* be named "7-Day Trial". That's Apple's convention for trials
on one-time purchases, and App Review checks for it.

## Age Rating
Answer the questionnaire like this; App Store Connect computes the rating as you
go (expect **4+**):
- In-App Controls: Parental Controls **No** · Age Assurance **No**
- Capabilities: Unrestricted Web Access **No** · User-Generated Content **No** ·
  Social Media **No** · Messaging and Chat **No** · Advertising **No**
- Mature Themes: all **None**
- Medical or Wellness: Medical or Treatment Information **None** ·
  Health or Wellness Topics **Infrequent** (it's a break reminder; answer honestly)
- Sexuality or Nudity: all **None**
- Violence: all **None**
- Chance-Based Activities: all **No / None**

## App Privacy ("nutrition label")
**Data Not Collected.** Nothing leaves the Mac: no analytics, no crash
reporting, no network calls. Matches `PrivacyInfo.xcprivacy` (no tracking, no
collected data types; UserDefaults declared with reason CA92.1 and system boot
time declared with reason 35F9.1). The trial and unlock go through the App Store;
Spellbreak sees only whether they're owned, never payment details, so the answer
stays the same.

## Export Compliance
Handled by `ITSAppUsesNonExemptEncryption = false` in Info.plist — App Store
Connect won't ask.

## Content Rights
"Does your app contain, show, or access third-party content?" → **No**, provided
the sounds in `Resources/Sounds` are yours or licensed for commercial use.
Confirm that before you answer.

## Copyright
`2026 Pablo Alvarado`

## App Review Information
Sign-in required: **No**. Contact: your name, phone, email.

**Notes** (paste as-is):

> Spellbreak is a menu bar app with no Dock icon. After launch, look for the
> moon-and-stars icon in the menu bar; the first launch also opens Settings.
>
> To see a break right away: click "Test Break" at the bottom of Settings, or
> click the menu bar icon and choose "Break Now".
>
> During a break:
> • Press and hold the small "skip" ring at the bottom centre (or hold Space) for
>   about 2 seconds to skip. The ring appears 2 seconds into the break.
> • Press M or click the speaker icon in the bottom-left corner to mute or play
>   ambient sound. Command-Q quits Spellbreak at any time.
> • The break also ends on its own after the set duration (20 seconds by default).
> • "Lock mode" (in Settings) hides the skip ring and is off by default. Even when
>   on, a break lasts at most 3 minutes.
>
> "Pause while busy": automatic breaks wait while another app is full screen or
> the microphone is in use (e.g. a video call), and for a pause in typing (up to
> 30 seconds). Spellbreak reads only whether the input device is running, through
> Core Audio, and when a key was last pressed, through Quartz. It never captures
> audio or keystrokes, so there are no permission prompts. Test Break and Break
> Now ignore this.
>
> After a few minutes away from the keyboard and mouse, a due break waits and the
> interval starts over on return. With several displays, the break shows on the
> one with the pointer and the others dim to match.
>
> Spellbreak is free to download with a 7-day trial, then a one-time unlock
> (two Non-Consumable in-app purchases per Guideline 3.1.1: `7-Day Trial`
> [`com.pabloalvarado.spellbreak.trial`, Price Tier 0] and `Unlock Spellbreak`
> [`com.pabloalvarado.spellbreak.unlock`]). Until the trial starts, Test Break
> and Break Now work at all times, while scheduled breaks require an active trial
> or unlock: start the free week with "Try Free for 7 Days" at the bottom of
> Settings. When the trial ends, scheduled breaks pause until unlocked (Test
> Break and Break Now remain available); "Restore Purchase" beside the unlock
> button syncs with the App Store and reports current purchase status.
>
> Spellbreak requests no system permissions (the 15-second heads-up is an in-app
> floating pill, not a system notification). No account or sign-in.

## Screenshots

2880×1800 (16:10) — upload `screenshots/appstore/*-2880x1800.png`, in order.
Generated by `scripts/generate-appstore-cards.py`; see the submission guide for
adding real captures.

1. **01-break-the-spell** — A pause from the screen, with animated aurora color.
2. **02-menu-bar** — Menu bar popover (`Break Now`, `Pause`, `Settings…`) alongside the 15-second heads-up countdown pill.
3. **03-make-it-yours** — Settings window (`Time` tab): cadence sliders, Lock mode, Pause while busy, and Autostart.
4. **04-street-smart-wisdom** — Short generated phrases; messages are optional.
5. **05-living-shaders** — Breaks from 10 seconds to 3 minutes, every 15 minutes to 3 hours.
6. **06-hold-to-skip** — Hold briefly to skip, or enable Lock mode to hide skip controls.
7. **07-no-subscriptions** — Local preferences; no account, tracking, ads, or subscription.

## URLs

- Support URL: https://spellbreak.app/support — live dedicated support page with zero external checkout CTAs
- Marketing URL: *(leave blank in App Store Connect — avoids Guideline 3.1.1 cross-link to direct Square checkout on `spellbreak.app`)*
- Privacy Policy URL: https://spellbreak.app/privacy — live (`HTTP 200`), zero external checkout CTAs

---

## What's New
The first App Store version has no "What's New" field. For later updates:

**1.2.2**
• Breaks cover every display, landing on the one with the pointer.
• Time away from the Mac counts as a break, and so does sleep.
• A break that comes due mid-sentence waits for a pause in typing.
• Break messages notice when several have been skipped, and won't repeat for days.
• Choose Aurora, Ember, Violet, or Surprise. Hide the message for a word-free break.
• Full VoiceOver, Reduce Motion, Reduce Transparency, and keyboard support.
