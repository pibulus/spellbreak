//
//  AuroraBackground.swift
//  Spellbreak
//
//  Animated gradient wave background with time-based color palettes.
//  Creates flowing organic effects using Canvas and TimelineView.
//

import SwiftUI

// MARK: - Aurora Palette
/// The colour a break wears. Aurora's signature move is time-awareness — it
/// dawns rose-gold, runs golden through the day, burns at sunset, and goes
/// violet at night. Ember and Violet pin that spectrum to one end so a break
/// can feel warm (or cool) at any hour, while Surprise runs free with wild,
/// fluorescent, unlikely multi-stop palettes rolled fresh on every break.
enum AuroraPalette: Equatable {
    struct RGBStop: Equatable {
        let r: Double
        let g: Double
        let b: Double

        var color: Color {
            Color(red: r, green: g, blue: b)
        }

        /// Rotates hue gently while keeping fluorescent saturation and luminance lush.
        func hueShifted(by delta: Double) -> RGBStop {
            let cmax = max(r, g, b)
            let cmin = min(r, g, b)
            let diff = cmax - cmin
            let v = cmax
            let s = cmax == 0 ? 0 : diff / cmax
            var h: Double = 0
            if diff > 0.0001 {
                if cmax == r {
                    h = ((g - b) / diff).truncatingRemainder(dividingBy: 6) / 6
                } else if cmax == g {
                    h = (((b - r) / diff) + 2) / 6
                } else {
                    h = (((r - g) / diff) + 4) / 6
                }
            }
            let wrappedH = AuroraPalette.wrapHue(h + delta)
            let sector = wrappedH * 6
            let i = Int(floor(sector)) % 6
            let f = sector - floor(sector)
            let p = v * (1 - s)
            let q = v * (1 - f * s)
            let t = v * (1 - (1 - f) * s)
            switch i {
            case 0: return RGBStop(r: v, g: t, b: p)
            case 1: return RGBStop(r: q, g: v, b: p)
            case 2: return RGBStop(r: p, g: v, b: t)
            case 3: return RGBStop(r: p, g: q, b: v)
            case 4: return RGBStop(r: t, g: p, b: v)
            default: return RGBStop(r: v, g: p, b: q)
            }
        }
    }

    case time
    case ember
    case violet
    case vivid([RGBStop])

    /// Keeps recent Surprise rolls from repeating back-to-back.
    private static var recentSurpriseIndices: [Int] = []

    /// Twelve hand-tuned fluorescent, lush, unlikely 4-stop palettes that live
    /// deliberately outside Aurora, Ember, and Violet's regular territory.
    private static let surpriseFamilies: [[RGBStop]] = [
        // 1. Acid Lime & Ultraviolet
        [
            RGBStop(r: 0.78, g: 1.00, b: 0.14),
            RGBStop(r: 0.12, g: 1.00, b: 0.61),
            RGBStop(r: 0.48, g: 0.17, b: 1.00),
            RGBStop(r: 0.10, g: 0.05, b: 0.36)
        ],
        // 2. Laser Magenta & Electric Cyan
        [
            RGBStop(r: 1.00, g: 0.10, b: 0.61),
            RGBStop(r: 0.00, g: 0.96, b: 0.88),
            RGBStop(r: 0.15, g: 0.33, b: 1.00),
            RGBStop(r: 0.05, g: 0.09, b: 0.33)
        ],
        // 3. Bioluminescent Lagoon
        [
            RGBStop(r: 0.18, g: 1.00, b: 0.80),
            RGBStop(r: 0.00, g: 0.85, b: 1.00),
            RGBStop(r: 0.72, g: 1.00, b: 0.18),
            RGBStop(r: 0.02, g: 0.23, b: 0.29)
        ],
        // 4. Hyper-Tangerine & Electric Cobalt
        [
            RGBStop(r: 1.00, g: 0.38, b: 0.16),
            RGBStop(r: 1.00, g: 0.18, b: 0.59),
            RGBStop(r: 0.11, g: 0.32, b: 1.00),
            RGBStop(r: 0.05, g: 0.09, b: 0.34)
        ],
        // 5. Chartreuse & Hot Hibiscus
        [
            RGBStop(r: 0.89, g: 1.00, b: 0.16),
            RGBStop(r: 1.00, g: 0.09, b: 0.47),
            RGBStop(r: 0.71, g: 0.14, b: 1.00),
            RGBStop(r: 0.18, g: 0.04, b: 0.25)
        ],
        // 6. Fluoro Mint & Laser Bubblegum
        [
            RGBStop(r: 0.21, g: 1.00, b: 0.67),
            RGBStop(r: 0.12, g: 0.78, b: 1.00),
            RGBStop(r: 1.00, g: 0.28, b: 0.78),
            RGBStop(r: 0.14, g: 0.08, b: 0.35)
        ],
        // 7. Electric Emerald & Mandarin
        [
            RGBStop(r: 0.00, g: 0.96, b: 0.50),
            RGBStop(r: 0.63, g: 1.00, b: 0.12),
            RGBStop(r: 1.00, g: 0.33, b: 0.11),
            RGBStop(r: 0.03, g: 0.22, b: 0.17)
        ],
        // 8. Cobalt Light Room & Acid Lemon
        [
            RGBStop(r: 0.12, g: 0.28, b: 1.00),
            RGBStop(r: 0.06, g: 0.90, b: 1.00),
            RGBStop(r: 0.97, g: 1.00, b: 0.19),
            RGBStop(r: 0.04, g: 0.07, b: 0.28)
        ],
        // 9. Neon Watermelon & Electric Jade
        [
            RGBStop(r: 1.00, g: 0.18, b: 0.41),
            RGBStop(r: 1.00, g: 0.55, b: 0.20),
            RGBStop(r: 0.06, g: 0.95, b: 0.65),
            RGBStop(r: 0.03, g: 0.22, b: 0.22)
        ],
        // 10. Chrome Aqua & Laser Orchid
        [
            RGBStop(r: 0.18, g: 1.00, b: 0.94),
            RGBStop(r: 0.79, g: 0.28, b: 1.00),
            RGBStop(r: 1.00, g: 0.12, b: 0.61),
            RGBStop(r: 0.11, g: 0.04, b: 0.29)
        ],
        // 11. Fluoro Marigold & Peacock Teal
        [
            RGBStop(r: 1.00, g: 0.85, b: 0.10),
            RGBStop(r: 1.00, g: 0.25, b: 0.18),
            RGBStop(r: 0.00, g: 0.87, b: 0.72),
            RGBStop(r: 0.03, g: 0.20, b: 0.25)
        ],
        // 12. Psychedelic Lime & Fluoro Fuchsia
        [
            RGBStop(r: 0.66, g: 1.00, b: 0.08),
            RGBStop(r: 0.00, g: 0.89, b: 0.78),
            RGBStop(r: 1.00, g: 0.08, b: 0.74),
            RGBStop(r: 0.14, g: 0.03, b: 0.23)
        ]
    ]

    /// Resolves a stored `visualTheme` setting into one concrete palette for a break
    /// (shared across primary display and every mirror window).
    static func resolve(theme: String) -> AuroraPalette {
        switch theme {
        case "ember": return .ember
        case "violet": return .violet
        case "random": return rollSurprise()
        default: return .time
        }
    }

    /// Rolls a vivid, non-repeating Surprise palette with subtle organic hue drift.
    static func rollSurprise() -> AuroraPalette {
        let allIndices = Array(surpriseFamilies.indices)
        let freshPool = allIndices.filter { !recentSurpriseIndices.contains($0) }
        let chosenIndex = (freshPool.isEmpty ? allIndices : freshPool).randomElement() ?? 0

        recentSurpriseIndices.append(chosenIndex)
        if recentSurpriseIndices.count > 5 {
            recentSurpriseIndices.removeFirst(recentSurpriseIndices.count - 5)
        }

        let hueDrift = Double.random(in: -0.025...0.025)
        return .vivid(surpriseFamilies[chosenIndex].map { $0.hueShifted(by: hueDrift) })
    }

    var isVivid: Bool {
        if case .vivid = self { return true }
        return false
    }

    private static func wrapHue(_ h: Double) -> Double {
        let mod = h.truncatingRemainder(dividingBy: 1.0)
        return mod < 0 ? mod + 1.0 : mod
    }

    var glowColor: Color {
        switch self {
        case .ember:
            return Color(red: 1.0, green: 0.62, blue: 0.4)
        case .violet:
            return Color(red: 0.48, green: 0.30, blue: 1.0)
        case .time:
            return Color(red: 0.98, green: 0.46, blue: 0.78)
        case let .vivid(stops):
            return (stops.first ?? RGBStop(r: 1.0, g: 0.15, b: 0.62)).color
        }
    }

    var particleColors: [Color] {
        switch self {
        case .ember:
            return [
                Color(red: 1.0, green: 0.75, blue: 0.45),
                Color(red: 1.0, green: 0.45, blue: 0.20)
            ]
        case .violet:
            return [
                Color(red: 0.60, green: 0.50, blue: 1.0),
                Color(red: 0.42, green: 0.36, blue: 1.0)
            ]
        case .time:
            return [
                Color(red: 0.99, green: 0.96, blue: 0.92),
                Color(red: 1.0, green: 0.6, blue: 0.4)
            ]
        case let .vivid(stops):
            let first = (stops.first ?? RGBStop(r: 1.0, g: 0.15, b: 0.62)).color
            let second = (stops.count > 1 ? stops[1] : RGBStop(r: 0.0, g: 0.95, b: 0.88)).color
            return [first, second]
        }
    }
}

// MARK: - Aurora Background
/// Animated gradient background with flowing wave effect.
/// Renders a serene static aurora when Reduce Motion is enabled.
struct AuroraBackground: View {
    var palette: AuroraPalette = .time
    var frameInterval: TimeInterval = 1.0 / 30.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var timeColors: [Color] {
        let hour = Calendar.current.component(.hour, from: Date())

        switch hour {
        case 5..<10: // Dawn - rich rose gold
            return [
                Color(red: 1.0, green: 0.55, blue: 0.4),   // Rose gold
                Color(red: 0.95, green: 0.4, blue: 0.62),  // Deep rose
                Color(red: 0.72, green: 0.35, blue: 0.9),  // Violet
                Color(red: 0.4, green: 0.18, blue: 0.55)   // Deep plum
            ]
        case 10..<17: // Day - vibrant energy
            return [
                Color(red: 1.0, green: 0.62, blue: 0.15),  // Rich gold
                Color(red: 0.96, green: 0.44, blue: 0.32), // Coral
                Color(red: 0.88, green: 0.27, blue: 0.62), // Magenta
                Color(red: 0.36, green: 0.16, blue: 0.68)  // Royal purple
            ]
        case 17..<21: // Evening - sunset vibes
            return [
                Color(red: 1.0, green: 0.42, blue: 0.22),  // Sunset orange
                Color(red: 0.94, green: 0.31, blue: 0.61), // Hot magenta-pink
                Color(red: 0.68, green: 0.18, blue: 0.66), // Deep magenta
                Color(red: 0.28, green: 0.09, blue: 0.48)  // Twilight purple
            ]
        default: // Night - jewel tones
            return [
                Color(red: 0.66, green: 0.30, blue: 0.98), // Electric purple
                Color(red: 0.94, green: 0.31, blue: 0.61), // Hot magenta-pink
                Color(red: 0.94, green: 0.58, blue: 0.37), // Coral glow
                Color(red: 0.30, green: 0.12, blue: 0.55)  // Deep violet
            ]
        }
    }

    private var emberColors: [Color] {
        [
            Color(red: 1.00, green: 0.75, blue: 0.25),  // Amber
            Color(red: 1.00, green: 0.45, blue: 0.10),  // Orange
            Color(red: 0.92, green: 0.25, blue: 0.18),  // Coral red
            Color(red: 0.50, green: 0.10, blue: 0.14)   // Deep wine
        ]
    }

    private var violetColors: [Color] {
        [
            Color(red: 0.42, green: 0.36, blue: 1.00),  // Blue-violet
            Color(red: 0.58, green: 0.18, blue: 0.98),  // Violet
            Color(red: 0.30, green: 0.14, blue: 0.88),  // Deep purple
            Color(red: 0.11, green: 0.07, blue: 0.42)   // Indigo
        ]
    }

    private var paletteColors: [Color] {
        switch palette {
        case .ember: return emberColors
        case .violet: return violetColors
        case .time: return timeColors
        case let .vivid(stops):
            return stops.map(\.color)
        }
    }

    var body: some View {
        Group {
            if reduceMotion {
                auroraCanvas(at: 42.0)
            } else {
                TimelineView(.animation(minimumInterval: frameInterval)) { timeline in
                    auroraCanvas(at: timeline.date.timeIntervalSinceReferenceDate * 0.3)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func auroraCanvas(at time: Double) -> some View {
        let colors = paletteColors
        return Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            for layer in 0..<4 {
                let layerOffset = Double(layer) * 0.5
                let speed = 0.2 + Double(layer) * 0.15
                let opacity = 0.68 - Double(layer) * 0.12

                let waveAmplitude = size.height * (0.25 + Double(layer) * 0.05)
                let waveFrequency = 1.2 + Double(layer) * 0.4

                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))

                for x in stride(from: 0, through: size.width, by: 6) {
                    let relativeX = x / size.width

                    let wave1 = sin((relativeX * waveFrequency + time * speed + layerOffset) * .pi * 2) * waveAmplitude
                    let wave2 = sin((relativeX * 3.7 + time * speed * 0.8) * .pi) * waveAmplitude * 0.4
                    let wave3 = cos((relativeX * 5.3 + time * speed * 0.4) * .pi) * waveAmplitude * 0.2

                    let y = size.height * 0.5 + wave1 + wave2 + wave3
                    path.addLine(to: CGPoint(x: x, y: y))
                }

                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()

                let gradient = Gradient(stops: [
                    .init(color: colors[layer % 4].opacity(opacity), location: 0),
                    .init(color: colors[(layer + 1) % 4].opacity(opacity * 0.8), location: 0.4),
                    .init(color: colors[(layer + 2) % 4].opacity(opacity * 0.5), location: 0.7),
                    .init(color: colors[(layer + 3) % 4].opacity(opacity * 0.2), location: 1)
                ])

                // Fold outer blur radius directly into the layer blur so OverlayWindow
                // needs only one Metal offscreen pass instead of two full-screen blurs.
                context.drawLayer { layerContext in
                    layerContext.addFilter(.blur(radius: 18 + CGFloat(layer) * 14))
                    layerContext.fill(
                        path,
                        with: .linearGradient(
                            gradient,
                            startPoint: CGPoint(x: size.width * 0.3, y: 0),
                            endPoint: CGPoint(x: size.width * 0.7, y: size.height)
                        )
                    )
                }
            }

            drawLightRibbons(context: context, size: size, time: time, colors: colors)
        }
        .drawingGroup()
    }

    private func drawLightRibbons(context: GraphicsContext, size: CGSize, time: Double, colors: [Color]) {
        for ribbon in 0..<3 {
            let offset = Double(ribbon) * 0.28
            let speed = 0.12 + Double(ribbon) * 0.06
            let amplitude = size.height * (0.12 + Double(ribbon) * 0.035)
            let baseline = size.height * (0.36 + Double(ribbon) * 0.09)

            var path = Path()
            var didMove = false

            for x in stride(from: 0, through: size.width, by: 8) {
                let relativeX = x / size.width
                let wave = sin((relativeX * 1.8 + time * speed + offset) * .pi * 2) * amplitude
                let shimmer = cos((relativeX * 4.6 + time * speed * 0.6) * .pi * 2) * amplitude * 0.22
                let point = CGPoint(x: x, y: baseline + wave + shimmer)

                if didMove {
                    path.addLine(to: point)
                } else {
                    path.move(to: point)
                    didMove = true
                }
            }

            let gradient = Gradient(stops: [
                .init(color: Color.clear, location: 0),
                .init(color: colors[(ribbon + 1) % colors.count].opacity(0.42), location: 0.28),
                .init(color: Color.spellCream.opacity(0.20), location: 0.5),
                .init(color: colors[(ribbon + 2) % colors.count].opacity(0.36), location: 0.72),
                .init(color: Color.clear, location: 1)
            ])

            context.drawLayer { layerContext in
                layerContext.addFilter(.blur(radius: 10 + CGFloat(ribbon) * 3))
                layerContext.stroke(
                    path,
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: 0, y: baseline),
                        endPoint: CGPoint(x: size.width, y: baseline)
                    ),
                    style: StrokeStyle(lineWidth: 22 - CGFloat(ribbon) * 4, lineCap: .round, lineJoin: .round)
                )
            }
        }
    }
}
