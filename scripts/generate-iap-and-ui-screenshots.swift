#!/usr/bin/env swift
//
//  generate-iap-and-ui-screenshots.swift
//  Spellbreak
//
//  Renders:
//    1. screenshots/iap-review/iap-01-trial-7day.png  (2880x1800, 24-bit RGB)
//    2. screenshots/iap-review/iap-02-unlock.png      (2880x1800, 24-bit RGB)
//    3. screenshots/raw/settings.png                  (560pt @ 2.5x Retina, unlocked Settings window)
//    4. screenshots/raw/menubar.png                   (1120x600pt @ 2x Retina, menu bar + countdown pill)
//

import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers
import Foundation

// MARK: - Spellbreak Palette (from Utilities.swift & PreferencesView.swift)
let spellPink  = Color(red: 0.950, green: 0.400, blue: 0.800)
let spellCoral = Color(red: 1.000, green: 0.600, blue: 0.500)
let spellPeach = Color(red: 1.000, green: 0.700, blue: 0.500)
let spellGold  = Color(red: 1.000, green: 0.800, blue: 0.400)
let spellCream = Color(red: 0.984, green: 0.953, blue: 0.906)
let spellInk   = Color(red: 0.118, green: 0.090, blue: 0.078)

let winTop     = Color(red: 0.160, green: 0.140, blue: 0.220)
let winBottom  = Color(red: 0.120, green: 0.100, blue: 0.160)

enum PurchaseScreenshotMode {
    case unlocked
    case beforeTrial
    case duringTrial
}

// MARK: - Preferences Window View (1:1 match with PreferencesView.swift)
struct PreferencesSnapshotView: View {
    let mode: PurchaseScreenshotMode

    private var needsUnlock: Bool {
        mode != .unlocked
    }

    var body: some View {
        VStack(spacing: 0) {
            // Transparent titlebar with Graphite traffic lights ([.titled, .closable])
            HStack(spacing: 8) {
                Circle()
                    .fill(spellCream.opacity(0.28))
                    .frame(width: 12, height: 12)
                Circle()
                    .fill(spellCream.opacity(0.11))
                    .frame(width: 12, height: 12)
                Circle()
                    .fill(spellCream.opacity(0.11))
                    .frame(width: 12, height: 12)
                Spacer()
            }
            .padding(.horizontal, 18)
            .frame(height: 28)

            VStack(spacing: 16) {
                // Header
                HStack(spacing: 11) {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [spellPink, spellCoral],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    Text("Spellbreak")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(spellCream)

                    Spacer()
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 6)

                // Tab bar
                HStack(spacing: 16) {
                    tabPill(icon: "clock", title: "Time", selected: true)
                    tabPill(icon: "waveform", title: "Vibes", selected: false)
                    tabPill(icon: "info.circle", title: "About", selected: false)
                }
                .padding(.horizontal, 32)

                // Timer content + bottom buttons
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Timing frosted card
                        VStack(spacing: 26) {
                            sliderSection(
                                prefix: "Every",
                                valueText: "20",
                                unit: "minutes",
                                valueColors: [spellPink, spellCoral],
                                progress: 1.0 / 8.0
                            )

                            sliderSection(
                                prefix: "For",
                                valueText: "20",
                                unit: "seconds",
                                valueColors: [
                                    Color(red: 1.0, green: 0.7, blue: 0.4),
                                    Color(red: 1.0, green: 0.5, blue: 0.4)
                                ],
                                progress: 2.0 / 7.0
                            )
                        }
                        .padding(16)
                        .background(frostedCardShape(radius: 24))
                        .padding(.horizontal, 32)

                        // Toggles frosted card
                        VStack(spacing: 0) {
                            toggleRow(
                                title: "Lock mode",
                                subtitle: "Hide the hold-to-skip control",
                                isOn: false
                            )
                            cardDivider
                            toggleRow(
                                title: "Pause while busy",
                                subtitle: "Waits out fullscreen apps, calls, and active typing",
                                isOn: true
                            )
                            cardDivider
                            toggleRow(
                                title: "Autostart",
                                subtitle: "Launch at login",
                                isOn: false
                            )
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 16)
                        .background(frostedCardShape(radius: 20))
                        .padding(.horizontal, 32)

                        Spacer(minLength: 0)
                    }
                    .padding(.top, 4)
                    .frame(minHeight: 420, alignment: .top)

                    // Action row + IAP caption
                    VStack(spacing: 10) {
                        HStack(spacing: 12) {
                            testBreakButton
                            if needsUnlock {
                                unlockActionButton
                            }
                        }
                        if needsUnlock {
                            unlockCaptionRow
                        }
                    }
                    .padding(.top, 18)
                    .padding(.horizontal, 32)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 26)
        }
        .frame(width: 560)
        .background(
            ZStack {
                LinearGradient(
                    colors: [winTop, winBottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
                spellCream.opacity(0.02)
            }
        )
    }

    private func frostedCardShape(radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(spellCream.opacity(0.06))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(spellCream.opacity(0.09), lineWidth: 1)
            )
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(spellCream.opacity(0.07))
            .frame(height: 1)
    }

    private func tabPill(icon: String, title: String, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
            Text(title)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(selected ? spellInk : spellCream.opacity(0.72))
        .frame(maxWidth: .infinity)
        .frame(height: 48)
        .background(
            Group {
                if selected {
                    LinearGradient(
                        colors: [spellPink, spellPeach],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                } else {
                    spellCream.opacity(0.08)
                }
            }
        )
        .clipShape(Capsule())
    }

    private func sliderSection(
        prefix: String,
        valueText: String,
        unit: String,
        valueColors: [Color],
        progress: CGFloat
    ) -> some View {
        // Inner width: 560 - 64 (sidePadding) - 32 (cardPadding) = 464pt
        let trackWidth: CGFloat = 464
        let thumbX = trackWidth * progress

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(prefix)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(spellCream.opacity(0.90))
                Spacer()
                Text(valueText)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        LinearGradient(
                            colors: valueColors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                Text(unit)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(spellCream.opacity(0.72))
            }

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(spellCream.opacity(0.11))
                    .frame(width: trackWidth, height: 8)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [spellPink, spellPeach],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(8, thumbX), height: 8)

                Circle()
                    .fill(spellCream)
                    .frame(width: 24, height: 24)
                    .shadow(color: spellInk.opacity(0.28), radius: 4, x: 0, y: 2)
                    .offset(x: thumbX - 12)
            }
            .frame(width: trackWidth, height: 24, alignment: .leading)
        }
    }

    private func toggleRow(title: String, subtitle: String, isOn: Bool) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(spellCream.opacity(isOn ? 0.95 : 0.78))
                Text(subtitle)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(spellCream.opacity(0.60))
            }

            Spacer(minLength: 12)

            ZStack {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: isOn
                                ? [spellPink, spellCoral]
                                : [spellCream.opacity(0.16), spellCream.opacity(0.10)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 60, height: 32)

                Circle()
                    .fill(spellCream)
                    .frame(width: 24, height: 24)
                    .offset(x: isOn ? 14 : -14)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private var testBreakButton: some View {
        HStack(spacing: 10) {
            Image(systemName: "play.fill")
                .font(.system(size: 15, weight: .bold))
            Text("Test Break")
                .font(.system(size: 16.5, weight: .bold, design: .rounded))
        }
        .foregroundStyle(spellInk)
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .background(
            LinearGradient(
                colors: [spellPink, spellPeach, spellGold],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
        .clipShape(Capsule())
        .shadow(color: spellInk.opacity(0.24), radius: 8, x: 0, y: 4)
    }

    private var unlockActionButton: some View {
        let iconName = (mode == .beforeTrial) ? "moon.stars" : "lock.open.fill"
        let title = (mode == .beforeTrial) ? "Try Free for 7 Days" : "Unlock · A$14.99"

        return HStack(spacing: 9) {
            Image(systemName: iconName)
                .font(.system(size: 15.5, weight: .bold))
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(spellCream)
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .background(Capsule().fill(spellCream.opacity(0.08)))
        .overlay(
            Capsule().stroke(
                LinearGradient(
                    colors: [spellPink, spellPeach],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                lineWidth: 2
            )
        )
    }

    private var unlockCaptionRow: some View {
        let captionText: String = {
            switch mode {
            case .beforeTrial:
                return "Scheduled breaks are free for 7 days, then A$14.99 once to keep them. Test Break always works."
            case .duringTrial:
                return "Free trial: 5 days left. Scheduled breaks pause afterward until unlocked."
            case .unlocked:
                return ""
            }
        }()

        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(captionText)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(spellCream.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text("Restore Purchase")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(spellCoral)
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Full 1440x900pt (@2x -> 2880x1800px) IAP Review Scene
struct IAPReviewSceneView: View {
    let mode: PurchaseScreenshotMode

    var body: some View {
        ZStack {
            // Deep twilight aurora desktop backdrop (matches Spellbreak cards, zero pure black)
            LinearGradient(
                colors: [
                    Color(red: 0.068, green: 0.045, blue: 0.115),
                    Color(red: 0.105, green: 0.062, blue: 0.175),
                    Color(red: 0.055, green: 0.036, blue: 0.092)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    spellPink.opacity(0.18),
                    Color(red: 0.56, green: 0.25, blue: 0.88).opacity(0.10),
                    Color.clear
                ],
                center: .init(x: 0.50, y: 0.24),
                startRadius: 20,
                endRadius: 560
            )

            VStack(spacing: 0) {
                // macOS Menu Bar
                HStack(spacing: 16) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Spellbreak")
                        .font(.system(size: 13, weight: .bold))
                    Text("Window")
                        .font(.system(size: 13, weight: .regular))
                        .opacity(0.82)
                    Spacer()
                    HStack(spacing: 14) {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [spellPink, spellPeach],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        Image(systemName: "wifi")
                            .font(.system(size: 12.5, weight: .medium))
                            .opacity(0.85)
                        Text("Thu 9:41 PM")
                            .font(.system(size: 12.5, weight: .medium))
                            .opacity(0.90)
                    }
                }
                .foregroundStyle(spellCream)
                .padding(.horizontal, 22)
                .frame(height: 30)
                .background(Color(red: 0.095, green: 0.072, blue: 0.145).opacity(0.88))

                Spacer()

                PreferencesSnapshotView(mode: mode)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(spellCream.opacity(0.16), lineWidth: 1)
                    )
                    .shadow(color: spellInk.opacity(0.65), radius: 36, x: 0, y: 20)

                Spacer()
            }
        }
        .frame(width: 1440, height: 900)
    }
}

// MARK: - Menu Bar + Countdown Scene for screenshots/raw/menubar.png (1120x600pt @ 2x)
struct MenuBarRawCaptureView: View {
    var body: some View {
        ZStack(alignment: .top) {
            // Subtle night aurora desktop wallpaper
            LinearGradient(
                colors: [
                    Color(red: 0.105, green: 0.068, blue: 0.175),
                    Color(red: 0.155, green: 0.088, blue: 0.235),
                    Color(red: 0.082, green: 0.052, blue: 0.138)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [
                    spellPink.opacity(0.22),
                    spellCoral.opacity(0.10),
                    Color.clear
                ],
                center: .init(x: 0.42, y: 0.28),
                startRadius: 16,
                endRadius: 460
            )

            VStack(spacing: 0) {
                // macOS top menu bar
                HStack(spacing: 18) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Finder")
                        .font(.system(size: 13.5, weight: .bold))
                    Text("File")
                        .font(.system(size: 13.5, weight: .regular))
                        .opacity(0.80)
                    Text("Edit")
                        .font(.system(size: 13.5, weight: .regular))
                        .opacity(0.80)
                    Text("View")
                        .font(.system(size: 13.5, weight: .regular))
                        .opacity(0.80)

                    Spacer()

                    HStack(spacing: 14) {
                        // Active highlighted Spellbreak status item
                        HStack(spacing: 5) {
                            Image(systemName: "moon.stars.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [spellPink, spellCoral],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(spellCream.opacity(0.16))
                        )

                        Image(systemName: "wifi")
                            .font(.system(size: 13, weight: .medium))
                            .opacity(0.85)
                        Image(systemName: "battery.100")
                            .font(.system(size: 13, weight: .medium))
                            .opacity(0.85)
                        Text("Thu 9:41 PM")
                            .font(.system(size: 13, weight: .medium))
                            .opacity(0.90)
                    }
                }
                .foregroundStyle(spellCream)
                .padding(.horizontal, 24)
                .frame(height: 32)
                .background(Color(red: 0.088, green: 0.066, blue: 0.135).opacity(0.92))

                // Desktop area below menu bar: floating 15s heads-up pill + open MenuViewSimple popover
                HStack(alignment: .top, spacing: 0) {
                    Spacer()

                    // Floating BreakCountdownView pill (1:1 match with BreakCountdownWindow.swift)
                    VStack(spacing: 14) {
                        HStack(alignment: .firstTextBaseline, spacing: 11) {
                            Image(systemName: "moon.stars.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [spellPink, spellCoral],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 5 }

                            Text("Spell breaks in")
                                .font(.system(size: 17, weight: .medium, design: .serif))
                                .italic()
                                .foregroundStyle(spellCream.opacity(0.95))

                            Text("12s")
                                .font(.system(size: 25, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [spellPink, spellPeach],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                        }
                        .padding(.horizontal, 26)
                        .padding(.vertical, 15)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.078, green: 0.062, blue: 0.058).opacity(0.94))
                                .overlay(
                                    Capsule().stroke(
                                        LinearGradient(
                                            colors: [spellPink.opacity(0.65), spellCoral.opacity(0.45)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        lineWidth: 1.5
                                    )
                                )
                        )
                        .shadow(color: spellPink.opacity(0.32), radius: 18, x: 0, y: 3)
                        .shadow(color: spellInk.opacity(0.65), radius: 12, x: 0, y: 5)
                    }
                    .padding(.top, 42)

                    Spacer()

                    // Open MenuViewSimple popover under moon.stars status item
                    MenuPopoverSnapshot()
                        .padding(.top, 10)
                        .padding(.trailing, 118)
                }

                Spacer()
            }
        }
        .frame(width: 1120, height: 600)
    }
}

struct MenuPopoverSnapshot: View {
    var body: some View {
        VStack(spacing: 0) {
            // Timer status card
            VStack(spacing: 4) {
                Text("0:12")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        LinearGradient(
                            colors: [
                                spellPink,
                                spellCoral,
                                Color(red: 1.0, green: 0.78, blue: 0.44)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 32)

                Text("until break")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(spellCream.opacity(0.62))
            }
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background(
                LinearGradient(
                    colors: [spellPink.opacity(0.12), spellPeach.opacity(0.06)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [spellPink.opacity(0.28), spellPeach.opacity(0.18)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 6)

            VStack(spacing: 2) {
                menuItem(icon: "moon.stars.fill", title: "Break Now", accent: true, shortcut: nil, hovered: true)
                menuItem(icon: "pause.fill", title: "Pause", accent: false, shortcut: nil, hovered: false)
                popoverDivider
                menuItem(icon: "gearshape", title: "Settings…", accent: false, shortcut: "⌘,", hovered: false)
                popoverDivider
                menuItem(icon: "xmark", title: "Quit Spellbreak", accent: false, shortcut: "⌘Q", hovered: false)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 9)
        }
        .frame(width: 226)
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
                spellCream.opacity(0.02)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(spellCream.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: spellInk.opacity(0.65), radius: 24, x: 0, y: 12)
    }

    private var popoverDivider: some View {
        Rectangle()
            .fill(spellCream.opacity(0.08))
            .frame(height: 1)
            .padding(.vertical, 4)
    }

    private func menuItem(icon: String, title: String, accent: Bool, shortcut: String?, hovered: Bool) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(
                    accent
                        ? LinearGradient(colors: [spellPink, spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [spellCream.opacity(0.62)], startPoint: .top, endPoint: .bottom)
                )
                .frame(width: 18)

            Text(title)
                .font(.system(size: 13.5, weight: accent ? .semibold : .medium, design: .rounded))
                .foregroundStyle(accent ? spellCream : spellCream.opacity(0.86))
                .lineLimit(1)

            Spacer(minLength: 4)

            if let shortcut {
                Text(shortcut)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(spellCream.opacity(0.40))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hovered ? spellPink.opacity(0.12) : Color.clear)
        )
    }
}

// MARK: - Strict 24-bit Opaque RGB PNG Writer (strips eXIf / tEXt / zTXt / iTXt / tIME)
func stripAncillaryPNGChunks(_ data: Data) -> Data {
    let sig = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    guard data.count > 8, data.prefix(8) == sig else { return data }
    let dropTypes: Set<String> = ["eXIf", "tEXt", "zTXt", "iTXt", "tIME", "pHYs"]
    var out = Data(sig)
    var pos = 8
    while pos + 8 <= data.count {
        let len = data.subdata(in: pos..<(pos + 4)).withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
        let chunkTotal = 12 + Int(len)
        guard pos + chunkTotal <= data.count else { break }
        let ctype = String(data: data.subdata(in: (pos + 4)..<(pos + 8)), encoding: .ascii) ?? ""
        if !dropTypes.contains(ctype) {
            out.append(data.subdata(in: pos..<(pos + chunkTotal)))
        }
        pos += chunkTotal
    }
    return out
}

@MainActor
func renderOpaquePNG<V: View>(_ view: V, scale: CGFloat, to relativePath: String) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    renderer.isOpaque = true

    guard let cgImage = renderer.cgImage else {
        fputs("❌ Failed to render CGImage for \(relativePath)\n", stderr)
        exit(1)
    }

    let pxW = cgImage.width
    let pxH = cgImage.height

    guard let rgbSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(
              data: nil,
              width: pxW,
              height: pxH,
              bitsPerComponent: 8,
              bytesPerRow: pxW * 4,
              space: rgbSpace,
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          )
    else {
        fputs("❌ Failed to allocate RGB context for \(relativePath)\n", stderr)
        exit(1)
    }

    ctx.interpolationQuality = .high
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: pxW, height: pxH))

    guard let opaqueCG = ctx.makeImage() else {
        fputs("❌ Failed to make opaque CGImage for \(relativePath)\n", stderr)
        exit(1)
    }

    let mutableData = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(
        mutableData,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        fputs("❌ Failed to create PNG destination for \(relativePath)\n", stderr)
        exit(1)
    }

    let props: [CFString: Any] = [
        kCGImagePropertyHasAlpha: false
    ]
    CGImageDestinationAddImage(dest, opaqueCG, props as CFDictionary)
    guard CGImageDestinationFinalize(dest) else {
        fputs("❌ Failed to finalize PNG for \(relativePath)\n", stderr)
        exit(1)
    }

    let cleanPNG = stripAncillaryPNGChunks(mutableData as Data)
    let rootURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let outURL = rootURL.appendingPathComponent(relativePath)
    try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

    do {
        try cleanPNG.write(to: outURL)
        print("✅ \(relativePath) (\(pxW)x\(pxH), \(cleanPNG.count / 1024) KB, hasAlpha=false)")
    } catch {
        fputs("❌ Write failed for \(relativePath): \(error)\n", stderr)
        exit(1)
    }
}

@MainActor
func main() {
    renderOpaquePNG(
        IAPReviewSceneView(mode: .beforeTrial),
        scale: 2.0,
        to: "screenshots/iap-review/iap-01-trial-7day.png"
    )
    renderOpaquePNG(
        IAPReviewSceneView(mode: .duringTrial),
        scale: 2.0,
        to: "screenshots/iap-review/iap-02-unlock.png"
    )
    renderOpaquePNG(
        PreferencesSnapshotView(mode: .unlocked),
        scale: 2.5,
        to: "screenshots/raw/settings.png"
    )
    renderOpaquePNG(
        MenuBarRawCaptureView(),
        scale: 2.0,
        to: "screenshots/raw/menubar.png"
    )
}

MainActor.assumeIsolated {
    main()
}
