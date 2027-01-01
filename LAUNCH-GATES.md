# Spellbreak launch gates — human / portal / legal sign-off

Code-side audit findings (#02–#14, #16, #19–#25) are addressed in the source,
scripts and docs. The gates below cannot be closed by code alone. Record owner,
date and evidence for each before announcing availability. Any open P0/P1 = No-Go
for that channel.

## Portal & commercial clearance (P0 / P1)

- [ ] **#01 App Store Connect app record + products.** Complete Paid Apps
      agreement/tax/banking (and EU DSA trader verification if selling in EU).
      Create the Mac app record (`com.pabloalvarado.spellbreak`, Productivity,
      English, Free), create both non-consumables
      `com.pabloalvarado.spellbreak.trial` (Tier 0) and
      `com.pabloalvarado.spellbreak.unlock` (US$9.99 base / A$14.99 AU override),
      verify storefront availability and Family Sharing, deliver a corrected
      build via Transporter, process it, and attach both IAPs to the first
      submission. Keep MAS out of public sales copy until actually released.
- [ ] **#17 Asset & name rights.** For each item below record author, source
      file, license, commercial distribution grant for app + marketing, and
      decide AU/US/EU name clearance (`Spellbreak` conflicts with a prior game):

      | Asset | Source path |
      | --- | --- |
      | Ambient loop | `Sources/Spellbreak/Resources/Sounds/ambient_loop.m4a` |
      | Chime / SFX (7 MP3s) | `Sources/Spellbreak/Resources/Sounds/*.mp3` |
      | App icon + asset catalog | `Sources/Spellbreak/Resources/Assets.xcassets/` |
      | DMG background | `Sources/Spellbreak/Resources/dmg-background.tiff` |
      | Store cards / IAP shots / preview | `screenshots/**` (also see #15) |
      | Website art / OG cards / video | `../spellbreak-site/static`, `launch/` |

- [ ] **#18 Direct merchant proof.** 2027-01-02 live probe: `/api/payment/create`
      returned 200; Square payment link order was DRAFT, A$19.00 AUD (1900),
      location `LS821EYMQCANH`, one line item, redirect host `square.link`; the
      probe link was deleted via Square API, retrieve returned 404 and checkout
      URL returned 404. Still human: controlled sandbox paid order for email
      recovery text, download on a second device, and refund handling
      consistent with "Easy refunds anytime"; document support/refund procedure.
- [ ] **Accept the honor-system sale model** (no purchaser verification,
      license server, or per-buyer revocation; `/success` and GitHub downloads
      are public) or change the product before promoting.

## Human verification matrix (from audit §12)

- [ ] **M1** Certificates/Identifiers & Profiles: team V433H655PN, active
      explicit Mac App ID, distribution profile status/expiry, matching app +
      installer cert fingerprints (never run `asc-provision.ts` for diagnostics;
      it now refuses to replace an existing profile without
      `--recreate-profile`).
- [ ] **M2** StoreKit Testing + TestFlight in segregated sandbox accounts:
      clean non-owner → manual breaks work → Start denied / pending → terms
      visible → trial confirmation → one active timer → relaunch → device B same
      original date → expires awake/asleep → manual breaks remain → localized
      one-time unlock → restore on B → cancellation, Ask to Buy pending/approval,
      declined verification, empty restore, sync cancel, offline launch,
      missing products, **test** refund/revocation (during and after trial),
      family recipient (unlock shared, trial personal), and #02/#03 ordering
      fixtures (hung enumeration, suspended snapshot A + newer B, termination
      between delivery and finish). Record only state/timing/build/storefront.
- [ ] **#15 Recapture real assets.** Capture actual TestFlight/Direct candidate
      UI at 2880×1800 / 1440×900 for 01–07 and both IAP states in AU sandbox
      (real localized `displayPrice`, real terms, current hold cues). Omit
      `screenshots/app-preview/Spellbreak-AppPreview-1920x1080.mov` unless
      replaced with real screen recording. Current `screenshots/appstore/*` and
      `screenshots/iap-review/*` are reconstructed renders — do not upload.
- [ ] **M3** Paste public fields only; privacy/support URLs; blank marketing
      URL; age/rights answers; contact + review notes; manual release; verify
      public listing before announcing.
- [ ] **#19 Channel switching on disposable Macs.** Install Direct then MAS over
      it (same bundle ID/executable/preferences), reverse order, and launch both
      copies (single-instance handoff is now enforced in code). Confirm one
      login item, one timer, valid preferences, independent Apple ownership
      proof, and publish channel-specific reinstall/recovery guidance outside
      MAS purchase UI. About now shows `Direct`/`App Store` + version + build.
- [ ] **D1–D3** Production Direct build + notarization (human authorization),
      clean offline first-open on both architectures, GitHub draft release with
      both names, re-download/hash/doctor, live checkout smoke, cancel probe
      link, update site if needed. Never republish a shipped version in place
      (v1.2.4 was cut from frozen commit `5f6ecb3`); cut the next reviewed
      version from a frozen clean commit.
- [ ] **R1–R4** Timing/pause/hold matrix, signed busy + privacy logs (see audit
      §12 for exact cases), overlay/audio/accessibility/load, install lifecycle
      across macOS 13 Intel and current Apple silicon.
