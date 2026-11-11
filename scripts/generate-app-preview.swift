#!/usr/bin/env swift
//
//  generate-app-preview.swift
//  Spellbreak — Mac App Store Preview Video (1920x1080, 30fps, 18.0s, H.264 High@4.0 + 48kHz 256kbps AAC)
//

import AppKit
import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import SwiftUI

let W = 1920
let H = 1080
let FPS: Int32 = 30
let DURATION_SEC = 18.0
let TOTAL_FRAMES = Int(DURATION_SEC * Double(FPS)) // 540 frames

let spellPink  = Color(red: 0.950, green: 0.400, blue: 0.800)
let spellCoral = Color(red: 1.000, green: 0.600, blue: 0.500)
let spellPeach = Color(red: 1.000, green: 0.700, blue: 0.500)
let spellGold  = Color(red: 1.000, green: 0.800, blue: 0.400)
let spellCream = Color(red: 0.984, green: 0.953, blue: 0.906)
let spellInk   = Color(red: 0.118, green: 0.090, blue: 0.078)

let auroraColors: [Color] = [
    Color(red: 1.00, green: 0.42, blue: 0.22),
    Color(red: 0.94, green: 0.31, blue: 0.61),
    Color(red: 0.68, green: 0.18, blue: 0.66),
    Color(red: 0.28, green: 0.09, blue: 0.48)
]

let emberColors: [Color] = [
    Color(red: 1.00, green: 0.75, blue: 0.25),
    Color(red: 1.00, green: 0.45, blue: 0.10),
    Color(red: 0.92, green: 0.25, blue: 0.18),
    Color(red: 0.50, green: 0.10, blue: 0.14)
]

let violetColors: [Color] = [
    Color(red: 0.42, green: 0.36, blue: 1.00),
    Color(red: 0.58, green: 0.18, blue: 0.98),
    Color(red: 0.30, green: 0.14, blue: 0.88),
    Color(red: 0.11, green: 0.07, blue: 0.42)
]

func smoothstep(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)
}

func lerpColor(_ a: Color, _ b: Color, _ t: Double) -> Color {
    let na = NSColor(a).usingColorSpace(.sRGB) ?? .magenta
    let nb = NSColor(b).usingColorSpace(.sRGB) ?? .purple
    let r = na.redComponent + (nb.redComponent - na.redComponent) * CGFloat(t)
    let g = na.greenComponent + (nb.greenComponent - na.greenComponent) * CGFloat(t)
    let bl = na.blueComponent + (nb.blueComponent - na.blueComponent) * CGFloat(t)
    return Color(red: Double(r), green: Double(g), blue: Double(bl))
}

struct AuroraWaveCanvas: View {
    let colors: [Color]
    let time: Double
    let phrase: String
    let countdownSec: Int
    let skipProgress: Double?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.055, green: 0.035, blue: 0.095),
                    Color(red: 0.090, green: 0.050, blue: 0.145),
                    Color(red: 0.045, green: 0.028, blue: 0.080)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            Canvas { context, size in
                for layer in 0..<4 {
                    let layerOffset = Double(layer) * 0.52
                    let speed = 0.22 + Double(layer) * 0.12
                    let opacity = 0.70 - Double(layer) * 0.12
                    let amp = size.height * (0.22 + Double(layer) * 0.045)
                    let freq = 1.15 + Double(layer) * 0.38

                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: size.height))
                    for x in stride(from: 0, through: size.width, by: 10) {
                        let rx = x / size.width
                        let w1 = sin((rx * freq + time * speed + layerOffset) * .pi * 2) * amp
                        let w2 = sin((rx * 3.4 + time * speed * 0.75) * .pi) * amp * 0.36
                        let y = size.height * 0.48 + w1 + w2
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                    path.addLine(to: CGPoint(x: size.width, y: size.height))
                    path.closeSubpath()

                    let grad = Gradient(stops: [
                        .init(color: colors[layer % 4].opacity(opacity), location: 0),
                        .init(color: colors[(layer + 1) % 4].opacity(opacity * 0.8), location: 0.45),
                        .init(color: colors[(layer + 2) % 4].opacity(opacity * 0.45), location: 0.8),
                        .init(color: colors[(layer + 3) % 4].opacity(opacity * 0.18), location: 1)
                    ])

                    context.drawLayer { lctx in
                        lctx.addFilter(.blur(radius: 14 + CGFloat(layer) * 10))
                        lctx.fill(
                            path,
                            with: .linearGradient(
                                grad,
                                startPoint: CGPoint(x: size.width * 0.25, y: 0),
                                endPoint: CGPoint(x: size.width * 0.75, y: size.height)
                            )
                        )
                    }
                }

                for ribbon in 0..<3 {
                    let off = Double(ribbon) * 0.31
                    let spd = 0.14 + Double(ribbon) * 0.06
                    let amp = size.height * (0.11 + Double(ribbon) * 0.03)
                    let base = size.height * (0.38 + Double(ribbon) * 0.09)
                    var path = Path()
                    var moved = false
                    for x in stride(from: 0, through: size.width, by: 12) {
                        let rx = x / size.width
                        let wv = sin((rx * 1.8 + time * spd + off) * .pi * 2) * amp
                        let pt = CGPoint(x: x, y: base + wv)
                        if moved { path.addLine(to: pt) } else { path.move(to: pt); moved = true }
                    }
                    context.drawLayer { lctx in
                        lctx.addFilter(.blur(radius: 6 + CGFloat(ribbon) * 3))
                        lctx.stroke(
                            path,
                            with: .color(spellCream.opacity(0.20 - Double(ribbon) * 0.04)),
                            lineWidth: 2.5
                        )
                    }
                }
            }

            // Center break phrase
            Text(phrase)
                .font(.system(size: 52, weight: .semibold, design: .rounded))
                .foregroundStyle(spellCream.opacity(0.96))
                .shadow(color: spellCream.opacity(0.28), radius: 22)
                .shadow(color: spellInk.opacity(0.50), radius: 8, x: 0, y: 3)

            // Bottom HUD controls (mute + hold-to-skip ring + remaining seconds)
            VStack {
                Spacer()
                ZStack {
                    HStack {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(spellCream.opacity(0.68))
                            .padding(12)
                            .background(Circle().fill(spellInk.opacity(0.26)))
                        Spacer()
                        Text("\(countdownSec)")
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(spellCream.opacity(0.72))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(spellInk.opacity(0.24)))
                    }
                    .padding(.horizontal, 36)

                    if let prog = skipProgress {
                        ZStack {
                            Circle()
                                .fill(spellInk.opacity(0.28))
                                .frame(width: 68, height: 68)
                            Circle()
                                .stroke(spellCream.opacity(0.24), lineWidth: 3.5)
                                .frame(width: 68, height: 68)
                            Circle()
                                .trim(from: 0, to: prog)
                                .stroke(spellCream.opacity(0.90), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .frame(width: 68, height: 68)
                            Text(prog > 0.04 ? "\(Int(prog * 100))" : "skip")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(spellCream.opacity(0.92))
                        }
                    }
                }
                .padding(.bottom, 34)
            }
        }
    }
}

struct DesktopCountdownStage: View {
    let secLeft: Int
    let pulseScale: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    Color(red: 0.090, green: 0.058, blue: 0.155),
                    Color(red: 0.145, green: 0.082, blue: 0.225),
                    Color(red: 0.072, green: 0.045, blue: 0.125)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [spellPink.opacity(0.22), spellCoral.opacity(0.10), .clear],
                center: .init(x: 0.45, y: 0.28),
                startRadius: 20,
                endRadius: 620
            )

            VStack(spacing: 0) {
                // macOS Menu Bar
                HStack(spacing: 20) {
                    Image(systemName: "apple.logo").font(.system(size: 15, weight: .semibold))
                    Text("Finder").font(.system(size: 14.5, weight: .bold))
                    Text("File").font(.system(size: 14.5)).opacity(0.8)
                    Text("Edit").font(.system(size: 14.5)).opacity(0.8)
                    Text("View").font(.system(size: 14.5)).opacity(0.8)
                    Spacer()
                    HStack(spacing: 16) {
                        HStack(spacing: 6) {
                            Image(systemName: "moon.stars.fill")
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(LinearGradient(colors: [spellPink, spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(spellCream.opacity(0.16)))

                        Image(systemName: "wifi").font(.system(size: 14)).opacity(0.85)
                        Text("Thu 9:41 PM").font(.system(size: 14, weight: .medium)).opacity(0.9)
                    }
                }
                .foregroundStyle(spellCream)
                .padding(.horizontal, 28)
                .frame(height: 36)
                .background(Color(red: 0.085, green: 0.062, blue: 0.132).opacity(0.94))

                HStack(alignment: .top) {
                    Spacer()
                    // Floating 15-second heads-up countdown pill
                    HStack(alignment: .firstTextBaseline, spacing: 13) {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(LinearGradient(colors: [spellPink, spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .scaleEffect(pulseScale)
                            .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 6 }

                        Text("Spell breaks in")
                            .font(.system(size: 21, weight: .medium, design: .serif))
                            .italic()
                            .foregroundStyle(spellCream.opacity(0.96))

                        Text("\(secLeft)s")
                            .font(.system(size: 31, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(LinearGradient(colors: [spellPink, spellPeach], startPoint: .top, endPoint: .bottom))
                            .frame(minWidth: 52, alignment: .trailing)
                    }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 18)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.078, green: 0.062, blue: 0.058).opacity(0.95))
                            .overlay(
                                Capsule().stroke(
                                    LinearGradient(colors: [spellPink.opacity(0.70), spellCoral.opacity(0.48)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    lineWidth: 2
                                )
                            )
                    )
                    .shadow(color: spellPink.opacity(0.36), radius: 24, x: 0, y: 4)
                    .padding(.top, 78)

                    Spacer()

                    // Menu Bar Popover
                    VStack(spacing: 0) {
                        VStack(spacing: 5) {
                            Text("0:0\(secLeft)")
                                .font(.system(size: 31, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(LinearGradient(colors: [spellPink, spellCoral, spellGold], startPoint: .leading, endPoint: .trailing))
                            Text("until break")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(spellCream.opacity(0.64))
                        }
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                        .background(LinearGradient(colors: [spellPink.opacity(0.14), spellPeach.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(spellPink.opacity(0.30), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(12)

                        VStack(spacing: 4) {
                            popItem("moon.stars.fill", "Break Now", accent: true, hint: nil)
                            popItem("pause.fill", "Pause", accent: false, hint: nil)
                            Rectangle().fill(spellCream.opacity(0.08)).frame(height: 1).padding(.vertical, 4)
                            popItem("gearshape", "Settings…", accent: false, hint: "⌘,")
                            Rectangle().fill(spellCream.opacity(0.08)).frame(height: 1).padding(.vertical, 4)
                            popItem("xmark", "Quit Spellbreak", accent: false, hint: "⌘Q")
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 12)
                    }
                    .frame(width: 262)
                    .background(LinearGradient(colors: [Color(red: 0.17, green: 0.14, blue: 0.23), Color(red: 0.12, green: 0.10, blue: 0.17)], startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(spellCream.opacity(0.15), lineWidth: 1))
                    .shadow(color: spellInk.opacity(0.65), radius: 28, x: 0, y: 14)
                    .padding(.top, 14)
                    .padding(.trailing, 150)
                }
                Spacer()
            }
        }
    }

    private func popItem(_ icon: String, _ title: String, accent: Bool, hint: String?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent ? AnyShapeStyle(LinearGradient(colors: [spellPink, spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(spellCream.opacity(0.65)))
                .frame(width: 20)
            Text(title)
                .font(.system(size: 15, weight: accent ? .semibold : .medium, design: .rounded))
                .foregroundStyle(accent ? spellCream : spellCream.opacity(0.88))
            Spacer()
            if let hint {
                Text(hint).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(spellCream.opacity(0.42))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(accent ? spellPink.opacity(0.13) : .clear))
    }
}

struct DesktopSettingsStage: View {
    let intervalProgress: CGFloat
    let intervalMinutes: Int

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.068, green: 0.045, blue: 0.115),
                    Color(red: 0.110, green: 0.065, blue: 0.180),
                    Color(red: 0.055, green: 0.036, blue: 0.092)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [spellPink.opacity(0.20), spellPeach.opacity(0.08), .clear],
                center: .init(x: 0.5, y: 0.25),
                startRadius: 20,
                endRadius: 600
            )

            VStack(spacing: 0) {
                HStack(spacing: 20) {
                    Image(systemName: "apple.logo").font(.system(size: 15, weight: .semibold))
                    Text("Spellbreak").font(.system(size: 14.5, weight: .bold))
                    Text("Window").font(.system(size: 14.5)).opacity(0.8)
                    Spacer()
                    HStack(spacing: 16) {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(LinearGradient(colors: [spellPink, spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "wifi").font(.system(size: 14)).opacity(0.85)
                        Text("Thu 9:41 PM").font(.system(size: 14, weight: .medium)).opacity(0.9)
                    }
                }
                .foregroundStyle(spellCream)
                .padding(.horizontal, 28)
                .frame(height: 36)
                .background(Color(red: 0.085, green: 0.062, blue: 0.132).opacity(0.92))

                Spacer()

                // Scaled crisp Settings Window
                VStack(spacing: 18) {
                    HStack(spacing: 8) {
                        Circle().fill(spellCream.opacity(0.28)).frame(width: 12, height: 12)
                        Circle().fill(spellCream.opacity(0.11)).frame(width: 12, height: 12)
                        Circle().fill(spellCream.opacity(0.11)).frame(width: 12, height: 12)
                        Spacer()
                    }
                    .padding(.top, 4)

                    HStack(spacing: 12) {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(LinearGradient(colors: [spellPink, spellCoral], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Text("Spellbreak")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(spellCream)
                        Spacer()
                    }

                    HStack(spacing: 16) {
                        tabPill("clock", "Time", selected: true)
                        tabPill("waveform", "Vibes", selected: false)
                        tabPill("info.circle", "About", selected: false)
                    }

                    // Sliders Card
                    VStack(spacing: 24) {
                        sliderRow("Every", "\(intervalMinutes)", "minutes", progress: intervalProgress, colors: [spellPink, spellCoral])
                        sliderRow("For", "20", "seconds", progress: 2.0 / 7.0, colors: [spellPeach, spellCoral])
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(spellCream.opacity(0.06)).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(spellCream.opacity(0.10), lineWidth: 1)))

                    // Toggles Card
                    VStack(spacing: 0) {
                        toggleLine("Lock mode", "Hide the hold-to-skip control", on: false)
                        Rectangle().fill(spellCream.opacity(0.07)).frame(height: 1)
                        toggleLine("Pause while busy", "Waits out fullscreen apps, calls, and active typing", on: true)
                        Rectangle().fill(spellCream.opacity(0.07)).frame(height: 1)
                        toggleLine("Autostart", "Launch at login", on: true)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(spellCream.opacity(0.06)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(spellCream.opacity(0.10), lineWidth: 1)))

                    HStack(spacing: 10) {
                        Image(systemName: "play.fill").font(.system(size: 16, weight: .bold))
                        Text("Test Break").font(.system(size: 18, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(spellInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(LinearGradient(colors: [spellPink, spellPeach, spellGold], startPoint: .leading, endPoint: .trailing))
                    .clipShape(Capsule())
                }
                .padding(.horizontal, 34)
                .padding(.vertical, 24)
                .frame(width: 620)
                .background(LinearGradient(colors: [Color(red: 0.16, green: 0.14, blue: 0.22), Color(red: 0.12, green: 0.10, blue: 0.16)], startPoint: .top, endPoint: .bottom))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(spellCream.opacity(0.16), lineWidth: 1))
                .shadow(color: spellInk.opacity(0.68), radius: 36, x: 0, y: 20)

                Spacer()
            }
        }
    }

    private func tabPill(_ icon: String, _ title: String, selected: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold))
            Text(title).font(.system(size: 18, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(selected ? spellInk : spellCream.opacity(0.72))
        .frame(maxWidth: .infinity)
        .frame(height: 46)
        .background(
            Group {
                if selected {
                    LinearGradient(colors: [spellPink, spellPeach], startPoint: .leading, endPoint: .trailing)
                } else {
                    spellCream.opacity(0.08)
                }
            }
        )
        .clipShape(Capsule())
    }

    private func sliderRow(_ label: String, _ val: String, _ unit: String, progress: CGFloat, colors: [Color]) -> some View {
        let trackW: CGFloat = 512
        let thumbX = trackW * progress
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(label).font(.system(size: 20, weight: .semibold)).foregroundStyle(spellCream.opacity(0.9))
                Spacer()
                Text(val).font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                Text(unit).font(.system(size: 20, weight: .medium)).foregroundStyle(spellCream.opacity(0.72))
            }
            ZStack(alignment: .leading) {
                Capsule().fill(spellCream.opacity(0.11)).frame(width: trackW, height: 8)
                Capsule().fill(LinearGradient(colors: [spellPink, spellPeach], startPoint: .leading, endPoint: .trailing)).frame(width: max(8, thumbX), height: 8)
                Circle().fill(spellCream).frame(width: 24, height: 24).shadow(color: spellInk.opacity(0.3), radius: 4, x: 0, y: 2).offset(x: thumbX - 12)
            }
            .frame(width: trackW, height: 24, alignment: .leading)
        }
    }

    private func toggleLine(_ title: String, _ sub: String, on: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(spellCream.opacity(on ? 0.95 : 0.78))
                Text(sub).font(.system(size: 13)).foregroundStyle(spellCream.opacity(0.60))
            }
            Spacer()
            ZStack {
                Capsule().fill(LinearGradient(colors: on ? [spellPink, spellCoral] : [spellCream.opacity(0.16), spellCream.opacity(0.10)], startPoint: .leading, endPoint: .trailing)).frame(width: 58, height: 30)
                Circle().fill(spellCream).frame(width: 22, height: 22).offset(x: on ? 13 : -13)
            }
        }
        .padding(.vertical, 10)
    }
}

struct SpellbreakPreviewFrame: View {
    let t: Double // 0.0 ... 18.0

    var body: some View {
        ZStack {
            if t < 4.5 {
                let sec = max(1, 3 - Int(t / 1.35))
                let pulse = 1.0 + 0.10 * CGFloat(sin(t * .pi * 2.5))
                DesktopCountdownStage(secLeft: sec, pulseScale: pulse)
            }

            if t >= 3.8 && t < 14.3 {
                let fadeIn = smoothstep(3.8, 4.5, t)
                let fadeOut = 1.0 - smoothstep(13.6, 14.3, t)
                let alpha = fadeIn * fadeOut

                let toEmber = smoothstep(9.2, 10.2, t)
                let toViolet = smoothstep(11.8, 12.6, t)

                let palette: [Color] = (0..<4).map { idx in
                    let c1 = lerpColor(auroraColors[idx], emberColors[idx], toEmber)
                    return lerpColor(c1, violetColors[idx], toViolet)
                }

                let phrase: String = {
                    if t < 9.7 { return "Air cooling" }
                    if t < 12.2 { return "Pulse softening" }
                    return "Depth silent"
                }()

                let cd = max(10, 20 - Int(max(0, t - 4.5)))
                let skipProg: Double? = (t >= 6.4 && t < 9.2)
                    ? min(0.46, max(0.0, (t - 6.8) * 0.24))
                    : 0.0

                AuroraWaveCanvas(
                    colors: palette,
                    time: 9.0 + t * 0.85,
                    phrase: phrase,
                    countdownSec: cd,
                    skipProgress: skipProg
                )
                .opacity(alpha)
            }

            if t >= 13.6 {
                let fadeIn = smoothstep(13.6, 14.3, t)
                let slideT = smoothstep(14.6, 16.4, t)
                let prog = CGFloat(0.125 + (0.375 - 0.125) * slideT)
                let mins: Int = {
                    if slideT < 0.35 { return 20 }
                    if slideT < 0.75 { return 25 }
                    return 30
                }()
                DesktopSettingsStage(intervalProgress: prog, intervalMinutes: mins)
                    .opacity(fadeIn)
            }
        }
        .frame(width: CGFloat(W), height: CGFloat(H))
    }
}

@MainActor
func renderVideo() throws {
    let outDir = URL(fileURLWithPath: "screenshots/app-preview")
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    let silentMov = outDir.appendingPathComponent("raw-silent.mov")
    let finalMov  = outDir.appendingPathComponent("Spellbreak-AppPreview-1920x1080.mov")
    try? FileManager.default.removeItem(at: silentMov)
    try? FileManager.default.removeItem(at: finalMov)

    let writer = try AVAssetWriter(outputURL: silentMov, fileType: .mov)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: W,
        AVVideoHeightKey: H,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 10_500_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoMaxKeyFrameIntervalKey: 30
        ]
    ]
    let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    writerInput.expectsMediaDataInRealTime = false

    let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
        kCVPixelBufferWidthKey as String: W,
        kCVPixelBufferHeightKey as String: H
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: writerInput, sourcePixelBufferAttributes: attrs)
    writer.add(writerInput)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    for frame in 0..<TOTAL_FRAMES {
        autoreleasepool {
            while !writerInput.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.002)
            }
            let t = Double(frame) / Double(FPS)
            let renderer = ImageRenderer(content: SpellbreakPreviewFrame(t: t))
            renderer.scale = 1.0
            renderer.isOpaque = true

            guard let cgImg = renderer.cgImage,
                  let pool = adaptor.pixelBufferPool else {
                fputs("Failed frame \(frame)\n", stderr)
                exit(1)
            }

            var pbOut: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOut)
            guard let pb = pbOut else { exit(1) }

            CVPixelBufferLockBaseAddress(pb, [])
            if let ctx = CGContext(
                data: CVPixelBufferGetBaseAddress(pb),
                width: W,
                height: H,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) {
                ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: W, height: H))
            }
            CVPixelBufferUnlockBaseAddress(pb, [])

            let pts = CMTime(value: CMTimeValue(frame), timescale: FPS)
            adaptor.append(pb, withPresentationTime: pts)
        }
    }

    writerInput.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()

    // Mux Spellbreak's real owned ambient_loop.m4a + break-start.mp3 at 3.9s into strict 48kHz 256kbps stereo AAC + H.264 High@4.0
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
    proc.arguments = [
        "-nostdin",
        "-loglevel", "error",
        "-y",
        "-i", silentMov.path,
        "-i", "Sources/Spellbreak/Resources/Sounds/ambient_loop.m4a",
        "-i", "Sources/Spellbreak/Resources/Sounds/break-start.mp3",
        "-filter_complex",
        "[1:a]atrim=0:18,afade=t=in:st=0:d=1.2,afade=t=out:st=16.2:d=1.8,volume=0.72[amb];[2:a]adelay=3900|3900,volume=0.85[chime];[amb][chime]amix=inputs=2:duration=first:dropout_transition=2,aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[aout]",
        "-map", "0:v:0",
        "-map", "[aout]",
        "-c:v", "libx264",
        "-profile:v", "high",
        "-level:v", "4.0",
        "-pix_fmt", "yuv420p",
        "-r", "30",
        "-b:v", "10M",
        "-maxrate", "12M",
        "-bufsize", "20M",
        "-c:a", "aac",
        "-b:a", "256k",
        "-ar", "48000",
        "-ac", "2",
        "-t", "18",
        "-movflags", "+faststart",
        finalMov.path
    ]
    try proc.run()
    proc.waitUntilExit()
    try? FileManager.default.removeItem(at: silentMov)
    guard proc.terminationStatus == 0 else {
        fputs("ffmpeg failed with code \(proc.terminationStatus)\n", stderr)
        exit(1)
    }
    print("✅ Wrote \(finalMov.path)")
}

MainActor.assumeIsolated {
    try! renderVideo()
}
