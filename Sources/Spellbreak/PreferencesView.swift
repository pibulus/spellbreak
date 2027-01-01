//
//  PreferencesView.swift
//  Spellbreak
//
//  Settings interface for configuring break intervals,
//  duration, sounds, and other preferences.
//

import SwiftUI
import ServiceManagement
import AppKit

// MARK: - Suppress System Rectangular Focus Ring
/// Controls that render their own warm custom focus ring opt out of macOS's
/// default accent-colored rectangular box while keeping full keyboard & VoiceOver focus.
private struct NoDefaultFocusRing: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.focusEffectDisabled()
        } else {
            content
        }
    }
}

// MARK: - Frosted Card Background
private struct FrostedCard: ViewModifier {
    var cornerRadius: CGFloat = 24
    var fillOpacity: Double = 0.06
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    reduceTransparency
                        ? Color(red: 0.21, green: 0.18, blue: 0.28)
                        : Color.spellCream.opacity(fillOpacity)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.spellCream.opacity(reduceTransparency ? 0.18 : 0.09), lineWidth: 1)
                )
        )
    }
}

extension View {
    func frostedCard(cornerRadius: CGFloat = 24, fillOpacity: Double = 0.06) -> some View {
        modifier(FrostedCard(cornerRadius: cornerRadius, fillOpacity: fillOpacity))
    }
}

// MARK: - Preferences View
struct PreferencesView: View {
    static let selectTabNotification = Notification.Name("SpellbreakSelectPreferencesTab")

    // MARK: - UI Constants
    private enum UI {
        static let sidePadding: CGFloat = 32
        static let windowPaddingTop: CGFloat = 8
        static let windowPaddingBottom: CGFloat = 26
        static let sectionSpacing: CGFloat = 16
        static let tabBodyMinHeight: CGFloat = 420
        static let buttonSpacing: CGFloat = 18
        static let buttonHeight: CGFloat = 46
        static let cardPadding: CGFloat = 16
    }

    // MARK: - Core Settings
    @AppStorage("breakIntervalMin") private var breakIntervalMin: Double = 20
    @AppStorage("breakDurationSec") private var breakDurationSec: Double = 20
    @AppStorage("lockMode") private var lockMode: Bool = false
    @AppStorage("deferDuringFullscreen") private var deferDuringFullscreen: Bool = true
    @AppStorage("visualTheme") private var visualTheme: String = "aurora"
    @AppStorage("showBreakMessage") private var showBreakMessage: Bool = true
    @AppStorage("musicEnabled") private var musicEnabled: Bool = false
    @AppStorage("soundEffectsEnabled") private var soundEffectsEnabled: Bool = true

    // MARK: - UI State
    @State private var selectedTab = 0
    @State private var hoveredElement: String? = nil
    @State private var testButtonPressed = false
    @State private var moonRotation: Double = 0
    @State private var titleOffset: CGFloat = 0
    @State private var launchAtLogin: Bool = false
    @State private var launchAtLoginStatus: SMAppService.Status = SMAppService.mainApp.status
    @State private var launchAtLoginError: String?
    @FocusState private var restoreFocused: Bool
    @FocusState private var focusedAboutLink: String?
    @EnvironmentObject var soundManager: SoundManager
    @EnvironmentObject var store: Store
    @EnvironmentObject var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(initialTab: Int = 0) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: UI.sectionSpacing) {
                // Signature header — sits cleanly below the hidden-title traffic lights
                HStack(spacing: 11) {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [
                                    Color.spellPink,
                                    Color.spellCoral
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .rotationEffect(.degrees(moonRotation))
                        .accessibilityHidden(true)
                        .onAppear {
                            guard !reduceMotion else { return }
                            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                                moonRotation = 8
                            }
                        }

                    Text("Spellbreak")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.spellCream)
                        .offset(y: titleOffset)
                        .onAppear {
                            guard !reduceMotion else { return }
                            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) {
                                titleOffset = -2
                            }
                        }

                    Spacer()
                }
                .padding(.horizontal, UI.sidePadding)
                .padding(.bottom, 6)

                // Tab selector
                HStack(spacing: 16) {
                    TabButton(
                        icon: "clock",
                        title: "Time",
                        isSelected: selectedTab == 0,
                        isHovered: hoveredElement == "timer-tab"
                    ) {
                        if selectedTab != 0 {
                            soundManager.playToggleOn()
                        }
                        selectedTab = 0
                    }
                    .onHover { hovering in
                        setHover("timer-tab", hovering)
                    }

                    TabButton(
                        icon: "waveform",
                        title: "Vibes",
                        isSelected: selectedTab == 1,
                        isHovered: hoveredElement == "vibes-tab"
                    ) {
                        if selectedTab != 1 {
                            soundManager.playToggleOn()
                        }
                        selectedTab = 1
                    }
                    .onHover { hovering in
                        setHover("vibes-tab", hovering)
                    }

                    TabButton(
                        icon: "info.circle",
                        title: "About",
                        isSelected: selectedTab == 2,
                        isHovered: hoveredElement == "about-tab"
                    ) {
                        if selectedTab != 2 {
                            soundManager.playToggleOn()
                        }
                        selectedTab = 2
                    }
                    .onHover { hovering in
                        setHover("about-tab", hovering)
                    }
                }
                .padding(.horizontal, UI.sidePadding)

                // Lower canvas: Time & Vibes share tabBodyMinHeight + Test Break;
                // About keeps its cat signature in every mode and adds the unlock row only when needed.
                if selectedTab == 2 && !needsUnlock {
                    aboutFullCanvas
                        .frame(minHeight: UI.tabBodyMinHeight + UI.buttonSpacing + UI.buttonHeight, alignment: .top)
                        .transition(.opacity)
                } else {
                    VStack(spacing: 0) {
                        ZStack(alignment: .top) {
                            if selectedTab == 0 {
                                timerContent
                                    .frame(maxWidth: .infinity, alignment: .top)
                                    .transition(.opacity)
                            } else if selectedTab == 1 {
                                vibesContent
                                    .frame(maxWidth: .infinity, alignment: .top)
                                    .transition(.opacity)
                            } else {
                                aboutFullCanvas
                                    .frame(maxWidth: .infinity, alignment: .top)
                                    .transition(.opacity)
                            }
                        }
                        .frame(minHeight: UI.tabBodyMinHeight, alignment: .top)

                        VStack(spacing: 10) {
                            HStack(spacing: 12) {
                                if selectedTab != 2 {
                                    if !appState.timerRunning && !appState.timerPaused {
                                        startTimerButton
                                    }
                                    testBreakButton
                                }
                                #if APP_STORE
                                if needsUnlock {
                                    unlockButton
                                }
                                #endif
                            }
                            #if APP_STORE
                            if needsUnlock {
                                unlockCaption
                            }
                            #endif
                        }
                        .padding(.top, UI.buttonSpacing)
                        .padding(.horizontal, UI.sidePadding)
                    }
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: selectedTab)
        }
        .padding(.top, UI.windowPaddingTop)
        .padding(.bottom, UI.windowPaddingBottom)
        .frame(width: 560)
        .background(
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.16, green: 0.14, blue: 0.22),
                        Color(red: 0.12, green: 0.10, blue: 0.16)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                if !reduceTransparency {
                    Color.spellCream.opacity(0.02)
                        .background(.ultraThinMaterial)
                        .opacity(0.3)
                }
            }
        )
        .onAppear {
            clampStoredTimingsIfNeeded()
            refreshLaunchAtLoginState()
            #if APP_STORE
            if store.trialProduct == nil || store.unlockProduct == nil {
                Task { await store.loadProducts() }
            }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLaunchAtLoginState()
        }
        .onReceive(NotificationCenter.default.publisher(for: Self.selectTabNotification)) { note in
            if let tab = note.userInfo?["tab"] as? Int, (0...2).contains(tab) {
                selectedTab = tab
            }
        }
    }

    private func setHover(_ key: String, _ hovering: Bool) {
        if hovering {
            hoveredElement = key
        } else if hoveredElement == key {
            hoveredElement = nil
        }
    }

    /// Finite, nearest-supported-option bindings shared by the displayed labels,
    /// slider and accessibility. Reading is normalized before any Int conversion or
    /// layout probe, so NaN/±infinity/1e100 in UserDefaults can never trap Settings.
    private var intervalBinding: Binding<Double> {
        Binding(
            get: { SpellbreakLimits.clampInterval(breakIntervalMin) },
            set: { breakIntervalMin = SpellbreakLimits.clampInterval($0) }
        )
    }

    private var durationBinding: Binding<Double> {
        Binding(
            get: { SpellbreakLimits.clampDuration(breakDurationSec) },
            set: { breakDurationSec = SpellbreakLimits.clampDuration($0) }
        )
    }

    private func clampStoredTimingsIfNeeded() {
        let clampedInterval = SpellbreakLimits.clampInterval(breakIntervalMin)
        if clampedInterval != breakIntervalMin {
            breakIntervalMin = clampedInterval
        }
        let clampedDuration = SpellbreakLimits.clampDuration(breakDurationSec)
        if clampedDuration != breakDurationSec {
            breakDurationSec = clampedDuration
        }
    }

    // MARK: - Test Break & Unlock
    private var testBreakButton: some View {
        Button(action: {
            testButtonPressed = true
            soundManager.playButtonPress()
            NotificationCenter.default.post(name: AppState.showTestBreakNotification, object: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                testButtonPressed = false
            }
        }) {
            HStack(spacing: 10) {
                Image(systemName: "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .accessibilityHidden(true)
                Text("Test Break")
                    .font(.system(size: 16.5, weight: .bold, design: .rounded))
            }
            .foregroundColor(.spellInk)
            .frame(maxWidth: .infinity)
            .frame(height: UI.buttonHeight)
            .background(
                LinearGradient(
                    colors: [
                        Color.spellPink,
                        Color.spellPeach,
                        Color(red: 1.0, green: 0.8, blue: 0.4)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .clipShape(Capsule())
            .scaleEffect(reduceMotion ? 1.0 : (testButtonPressed ? 0.98 : (hoveredElement == "test-button" ? 1.01 : 1.0)))
            .shadow(color: Color.spellInk.opacity(hoveredElement == "test-button" ? 0.40 : 0.22),
                    radius: hoveredElement == "test-button" ? 12 : 8,
                    x: 0, y: 4)
            .animation(.easeOut(duration: 0.15), value: hoveredElement == "test-button")
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            setHover("test-button", hovering)
        }
    }

    /// Shown beside Test Break only while the timer is off, so a successful preview
    /// is never mistaken for activation.
    private var startTimerButton: some View {
        let isHovered = hoveredElement == "start-button"
        return Button {
            soundManager.playButtonPress()
            appState.startTimer()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 15, weight: .bold))
                    .accessibilityHidden(true)
                Text("Start Timer")
                    .font(.system(size: 16.5, weight: .bold, design: .rounded))
            }
            .foregroundColor(.spellCream)
            .frame(maxWidth: .infinity)
            .frame(height: UI.buttonHeight)
            .background(Capsule().fill(Color.spellCream.opacity(isHovered ? 0.14 : 0.08)))
            .overlay(
                Capsule().stroke(
                    LinearGradient(colors: [Color.spellPink, Color.spellPeach], startPoint: .leading, endPoint: .trailing),
                    lineWidth: 2
                )
            )
            .scaleEffect(reduceMotion ? 1.0 : (isHovered ? 1.01 : 1.0))
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { setHover("start-button", $0) }
        .accessibilityHint("Starts the scheduled break timer")
    }

    /// Paying (and website) users never see any of this: the row is just Test Break
    private var needsUnlock: Bool {
        #if APP_STORE
        switch store.currentAccess {
        case .notStarted, .trial, .trialEnded, .unavailable:
            return true
        case .checking:
            // A hung/failed verification surfaces a retry + Restore row after the deadline.
            return store.verificationNeedsRetry
        case .unlocked:
            return false
        }
        #else
        return false
        #endif
    }

    #if APP_STORE
    /// Start the free week, or unlock once it's running or done. Each product is
    /// independently usable: a missing trial product never blocks a paid unlock, a
    /// pending approval is never re-requested, and loading/restore states are separate.
    private var unlockButton: some View {
        let isBusy = store.isPurchasing || store.isRestoring || store.isLoadingProducts
        let startingTrial = store.currentAccess == .notStarted
        let trialReady = startingTrial && store.trialProduct != nil && store.unlockProduct != nil
        let unlockReady = store.unlockProduct != nil
        let title: String
        let iconName: String

        if store.pendingApproval {
            title = "Check Purchase"
            iconName = "hourglass"
        } else if trialReady {
            title = "Try Free for 7 Days"
            iconName = "moon.stars"
        } else if unlockReady, let price = store.unlockProduct?.displayPrice {
            title = "Unlock · \(price)"
            iconName = "lock.open.fill"
        } else if store.isLoadingProducts && store.unlockProduct == nil && store.trialProduct == nil {
            title = "Connecting…"
            iconName = "arrow.clockwise"
        } else {
            title = "Retry App Store"
            iconName = "arrow.clockwise"
        }

        let isHovered = hoveredElement == "unlock-button"

        return Button {
            soundManager.playButtonPress()
            Task {
                if store.pendingApproval {
                    await store.restore()
                } else if trialReady {
                    await store.startTrial()
                } else if unlockReady {
                    await store.unlock()
                } else {
                    await store.refresh()
                    await store.loadProducts()
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: iconName)
                    .font(.system(size: 16, weight: .bold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 16.5, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(.spellCream)
            .frame(maxWidth: .infinity)
            .frame(height: UI.buttonHeight)
            .background(Capsule().fill(Color.spellCream.opacity(isHovered ? 0.14 : 0.08)))
            .overlay(
                Capsule().stroke(
                    LinearGradient(colors: [Color.spellPink, Color.spellPeach], startPoint: .leading, endPoint: .trailing),
                    lineWidth: 2
                )
            )
            .scaleEffect(reduceMotion ? 1.0 : (isHovered && !isBusy ? 1.01 : 1.0))
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .opacity(isBusy ? 0.55 : 1)
        .onHover { hovering in
            setHover("unlock-button", hovering)
        }
        .accessibilityLabel(title)
        .accessibilityHint(unlockTermsText.isEmpty ? title : unlockTermsText)
    }

    private var unlockCaption: some View {
        let isRestoreHovered = hoveredElement == "restore-purchase"
        return VStack(alignment: .leading, spacing: 6) {
            // Mandatory pre-trial terms stay visible in every state (Guideline 3.1.1):
            // duration, scheduled-only cutoff, what stays free, and the localized price.
            if !unlockTermsText.isEmpty {
                Text(unlockTermsText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.spellCream.opacity(0.74))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(unlockTermsText)
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let status = unlockStatusText {
                    Text(status)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Color.spellPeach)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("App Store status: \(status)")
                }
                Spacer(minLength: 8)
                Button("Restore Purchase") {
                    Task { await store.restore() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .underline(isRestoreHovered || restoreFocused)
                .foregroundColor(isRestoreHovered || restoreFocused ? .spellCream : .spellCoral)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isRestoreHovered ? Color.spellCream.opacity(0.08) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(Color.spellCoral.opacity(restoreFocused ? 0.85 : 0), lineWidth: 1.5)
                )
                .focused($restoreFocused)
                .modifier(NoDefaultFocusRing())
                .onHover { setHover("restore-purchase", $0) }
                .accessibilityHint("Restores a previous Spellbreak unlock from the App Store")
                .disabled(store.isRestoring)
            }
        }
        .padding(.horizontal, 4)
    }

    /// Recoverable status line, presented separately from the terms so an error,
    /// pending approval, or empty restore can never hide the price or cutoff.
    private var unlockStatusText: String? {
        if let problem = store.problem, !problem.isEmpty { return problem }
        if store.pendingApproval { return "Purchase awaiting approval." }
        if store.verificationNeedsRetry { return "App Store verification needs a retry." }
        return nil
    }

    /// Persistent terms text: always describes duration, scheduled-only cutoff,
    /// manual access, and the one-time price when known.
    private var unlockTermsText: String {
        let price = store.unlockProduct?.displayPrice
        let unlockPhrase = price.map { "\($0) once" } ?? "a one-time unlock"
        switch store.currentAccess {
        case .notStarted:
            return "Scheduled breaks free for 7 days, then \(unlockPhrase). After the week, scheduled breaks pause; Test Break and Break Now stay free."
        case .trial:
            let days = store.trialDaysLeft ?? 1
            return "Free trial: \(days) \(days == 1 ? "day" : "days") left of scheduled breaks. Then scheduled breaks pause until \(unlockPhrase); manual breaks stay free."
        case .trialEnded:
            return "The free week has ended. Scheduled breaks pause until \(unlockPhrase); Test Break and Break Now stay free."
        case .checking:
            return store.verificationNeedsRetry
                ? "Scheduled breaks stay paused while the App Store checkout is verified. Manual breaks stay free."
                : ""
        case .unavailable:
            return "Could not reach the App Store. Manual breaks stay free; Retry or Restore Purchase reconnects scheduled breaks."
        case .unlocked:
            return ""
        }
    }
    #endif

    // MARK: - Timer Tab Content
    private var timerContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Main timing card
            VStack(spacing: 26) {
                // Break interval
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Every")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.spellCream.opacity(0.9))
                        Spacer()
                        Text("\(Int(intervalBinding.wrappedValue))")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        Color.spellPink,
                                        Color.spellCoral
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        Text("minutes")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.spellCream.opacity(0.72))
                    }
                    .accessibilityHidden(true)

                    GradientSlider(
                        value: intervalBinding,
                        options: SpellbreakLimits.intervalOptions,
                        accessibilityLabel: "Break interval",
                        accessibilityValueFormatter: { "Every \(Int(SpellbreakLimits.clampInterval($0))) minutes" },
                        soundManager: soundManager
                    )
                }

                // Break duration
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("For")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.spellCream.opacity(0.9))
                        Spacer()
                        Text("\(Int(durationBinding.wrappedValue))")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        Color(red: 1.0, green: 0.7, blue: 0.4),
                                        Color(red: 1.0, green: 0.5, blue: 0.4)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        Text("seconds")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.spellCream.opacity(0.72))
                    }
                    .accessibilityHidden(true)

                    GradientSlider(
                        value: durationBinding,
                        options: SpellbreakLimits.durationOptions,
                        accessibilityLabel: "Break duration",
                        accessibilityValueFormatter: { "For \(Int(SpellbreakLimits.clampDuration($0))) seconds" },
                        soundManager: soundManager
                    )
                }
            }
            .padding(UI.cardPadding)
            .frostedCard(fillOpacity: hoveredElement == "timing-card" ? 0.10 : 0.06)
            .scaleEffect(reduceMotion ? 1.0 : (hoveredElement == "timing-card" ? 1.005 : 1.0))
            .animation(.easeOut(duration: 0.2), value: hoveredElement == "timing-card")
            .onHover { hovering in
                setHover("timing-card", hovering)
            }
            .padding(.horizontal, UI.sidePadding)

            VStack(spacing: 0) {
                ToggleRow(
                    title: "Lock mode",
                    subtitle: "Hide the hold-to-skip control",
                    isOn: lockMode,
                    soundManager: soundManager
                ) { lockMode = $0 }

                rowDivider

                ToggleRow(
                    title: "Pause while busy",
                    subtitle: "Waits out fullscreen apps, calls, and active typing",
                    isOn: deferDuringFullscreen,
                    soundManager: soundManager
                ) { deferDuringFullscreen = $0 }

                rowDivider

                ToggleRow(
                    title: "Autostart",
                    subtitle: launchAtLoginSubtitle,
                    isOn: launchAtLogin,
                    soundManager: soundManager
                ) { handleLaunchAtLoginToggle($0) }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, UI.cardPadding)
            .frostedCard(cornerRadius: 20)
            .padding(.horizontal, UI.sidePadding)

            if let launchAtLoginError {
                Text(launchAtLoginError)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color.spellPeach)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, UI.sidePadding + 4)
            }

            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    private var rowDivider: some View {
        Divider()
            .overlay(Color.spellCream.opacity(0.07))
    }

    // MARK: - Vibes Tab Content
    private var vibesContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Visual Theme")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.spellCream.opacity(0.9))
                    .padding(.horizontal, 4)

                HStack(spacing: 9) {
                    ThemeChip(
                        title: "Aurora",
                        subtitle: "Shifts with the hour",
                        colors: [
                            Color(red: 0.94, green: 0.58, blue: 0.37),
                            Color(red: 0.94, green: 0.31, blue: 0.61),
                            Color(red: 0.66, green: 0.30, blue: 0.98)
                        ],
                        isSelected: visualTheme == "aurora",
                        isHovered: hoveredElement == "theme-aurora"
                    ) {
                        visualTheme = "aurora"
                        soundManager.playToggleOn()
                    }
                    .onHover { hovering in
                        setHover("theme-aurora", hovering)
                    }

                    ThemeChip(
                        title: "Ember",
                        subtitle: "Warm dusk colours all day",
                        colors: [
                            Color(red: 1.00, green: 0.75, blue: 0.25),
                            Color(red: 1.00, green: 0.45, blue: 0.10),
                            Color(red: 0.92, green: 0.25, blue: 0.18)
                        ],
                        isSelected: visualTheme == "ember",
                        isHovered: hoveredElement == "theme-ember"
                    ) {
                        visualTheme = "ember"
                        soundManager.playToggleOn()
                    }
                    .onHover { hovering in
                        setHover("theme-ember", hovering)
                    }

                    ThemeChip(
                        title: "Violet",
                        subtitle: "Cool night colours all day",
                        colors: [
                            Color(red: 0.42, green: 0.36, blue: 1.00),
                            Color(red: 0.58, green: 0.18, blue: 0.98),
                            Color(red: 0.11, green: 0.07, blue: 0.42)
                        ],
                        isSelected: visualTheme == "violet",
                        isHovered: hoveredElement == "theme-violet"
                    ) {
                        visualTheme = "violet"
                        soundManager.playToggleOn()
                    }
                    .onHover { hovering in
                        setHover("theme-violet", hovering)
                    }

                    ThemeChip(
                        title: "Surprise",
                        subtitle: "Wild fluorescent palettes rolled each break",
                        colors: [
                            Color(red: 1.00, green: 0.12, blue: 0.62),
                            Color(red: 0.00, green: 0.94, blue: 0.86),
                            Color(red: 0.72, green: 1.00, blue: 0.16)
                        ],
                        isSelected: visualTheme == "random",
                        isHovered: hoveredElement == "theme-random"
                    ) {
                        visualTheme = "random"
                        soundManager.playToggleOn()
                    }
                    .onHover { hovering in
                        setHover("theme-random", hovering)
                    }
                }
            }
            .padding(UI.cardPadding)
            .frostedCard()
            .padding(.horizontal, UI.sidePadding)

            VStack(spacing: 0) {
                ToggleRow(
                    title: "Messages",
                    subtitle: "A line of words with each break",
                    isOn: showBreakMessage,
                    soundManager: soundManager
                ) { showBreakMessage = $0 }

                rowDivider

                ToggleRow(
                    title: "Ambient",
                    subtitle: "Optional sound bed; mixes with other audio",
                    isOn: musicEnabled,
                    soundManager: soundManager
                ) { musicEnabled = $0 }

                rowDivider

                ToggleRow(
                    title: "SFX",
                    subtitle: "Short chimes and control clicks",
                    isOn: soundEffectsEnabled,
                    soundManager: soundManager
                ) { soundEffectsEnabled = $0 }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, UI.cardPadding)
            .frostedCard(cornerRadius: 20)
            .padding(.horizontal, UI.sidePadding)

            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    // MARK: - About Tab Content
    private var aboutFullCanvas: some View {
        VStack(alignment: .leading, spacing: 0) {
            aboutCardsStack

            Spacer(minLength: 14)

            aboutSignature
                .padding(.bottom, 2)
        }
    }

    private var aboutCardsStack: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text("A soft cut in the screen trance.")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(.spellCream.opacity(0.95))

                    Spacer(minLength: 8)

                    Text("v\(appVersion)")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.spellPeach)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(Color.spellPink.opacity(0.14))
                                .overlay(
                                    Capsule()
                                        .stroke(Color.spellPink.opacity(0.28), lineWidth: 1)
                                )
                        )
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Dawn lands warm, 2am gets knowing, a full moon shows off a little. Every break brings a quiet line of its own, and notices softly when skips pile up.")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundColor(.spellCream.opacity(0.80))
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(3.5)

                    Text("No streaks, no red badges, nothing to feed. Everything stays on this Mac.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.spellCream.opacity(0.90))
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(3.5)
                }

                Divider()
                    .overlay(Color.spellCream.opacity(0.08))

                HStack(spacing: 14) {
                    aboutSpecBadge(icon: "lock.shield", label: "Local-first")
                    #if APP_STORE
                    aboutSpecBadge(icon: "eye.slash", label: "No tracking")
                    #else
                    aboutSpecBadge(icon: "wifi.slash", label: "Zero network")
                    #endif
                    aboutSpecBadge(icon: "display.2", label: "Every display")
                }
            }
            .padding(20)
            .frostedCard()
            .padding(.top, 4)
            .padding(.horizontal, UI.sidePadding)

            VStack(spacing: 0) {
                #if !APP_STORE
                aboutLink(title: "Website", detail: "spellbreak.app", icon: "globe", url: "https://spellbreak.app")
                rowDivider
                #endif
                aboutLink(title: "Privacy Policy", detail: "Zero tracking", icon: "hand.raised", url: "https://spellbreak.app/privacy")
                rowDivider
                aboutLink(title: "Support", detail: "Email", icon: "envelope", url: "mailto:pibulus@gmail.com?subject=Spellbreak%20Support")
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 14)
            .frostedCard(cornerRadius: 20)
            .padding(.horizontal, UI.sidePadding)
        }
    }

    private func aboutSpecBadge(icon: String, label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.spellCoral.opacity(0.85))
                .accessibilityHidden(true)
            Text(label)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.spellCream.opacity(0.68))
        }
    }

    private var aboutSignature: some View {
        let isPabloHovered = hoveredElement == "about-pablo"
        let isPabloFocused = focusedAboutLink == "about-pablo"
        let pabloLabel = (
            Text("made by pablo")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.spellCream.opacity(isPabloHovered || isPabloFocused ? 0.98 : 0.80))
            + Text(".")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundColor(.spellPink)
        )

        return VStack(spacing: 5) {
            Text("( - ω - ) zzz")
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .foregroundColor(.spellCream.opacity(0.56))
                .accessibilityHidden(true)

            Text("\(channelLabel) · v\(appVersion) (build \(appBuild))")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundColor(.spellCream.opacity(0.48))
                .accessibilityLabel("\(channelLabel) build \(appVersion), build \(appBuild)")

            #if !APP_STORE
            if let url = URL(string: "https://madebypablo.app") {
                Link(destination: url) {
                    pabloLabel
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(isPabloHovered || isPabloFocused ? Color.spellPink.opacity(0.14) : Color.clear)
                        )
                        .overlay(
                            Capsule()
                                .stroke(Color.spellCoral.opacity(isPabloFocused ? 0.85 : 0), lineWidth: 1.5)
                        )
                        .animation(.easeOut(duration: 0.14), value: isPabloHovered)
                }
                .buttonStyle(.plain)
                .focused($focusedAboutLink, equals: "about-pablo")
                .modifier(NoDefaultFocusRing())
                .onHover { hovering in
                    setHover("about-pablo", hovering)
                }
                .accessibilityLabel("Made by Pablo")
                .accessibilityHint("Opens madebypablo.app")
            }
            #else
            pabloLabel
                .accessibilityLabel("Made by Pablo.")
            #endif
        }
        .frame(maxWidth: .infinity)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.4"
    }

    private var appBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
    }

    /// Distribution channel shown in About so support can identify the installed lane.
    private var channelLabel: String {
        #if APP_STORE
        return "App Store"
        #else
        return "Direct"
        #endif
    }

    @ViewBuilder
    private func aboutLink(title: String, detail: String, icon: String, url: String) -> some View {
        let linkKey = "about-\(title)"
        let isHovered = hoveredElement == linkKey
        let isFocused = focusedAboutLink == linkKey
        if let destination = URL(string: url) {
            Link(destination: destination) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.spellCoral.opacity(isHovered || isFocused ? 1.0 : 0.88))
                        .frame(width: 18)
                        .accessibilityHidden(true)

                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.spellCream.opacity(isHovered || isFocused ? 0.98 : 0.86))

                    Spacer()

                    Text(detail)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.spellCream.opacity(isHovered || isFocused ? 0.68 : 0.42))

                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.spellCream.opacity(isHovered || isFocused ? 0.78 : 0.42))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 9)
                .padding(.horizontal, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isHovered || isFocused ? Color.spellCream.opacity(0.06) : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.spellCoral.opacity(isFocused ? 0.85 : 0), lineWidth: 1.5)
                )
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focused($focusedAboutLink, equals: linkKey)
            .modifier(NoDefaultFocusRing())
            .onHover { hovering in
                setHover(linkKey, hovering)
            }
        }
    }

    private var launchAtLoginSubtitle: String {
        switch launchAtLoginStatus {
        case .enabled:
            return "Starts at login"
        case .requiresApproval:
            return "Pending approval in Login Items"
        case .notFound:
            return "Installable build required"
        case .notRegistered:
            return "Launch at login"
        @unknown default:
            return "Launch at login"
        }
    }

    private func refreshLaunchAtLoginState() {
        launchAtLoginStatus = SMAppService.mainApp.status
        launchAtLogin = (launchAtLoginStatus == .enabled)
        launchAtLoginError = nil
    }

    private func handleLaunchAtLoginToggle(_ newValue: Bool) {
        if newValue && launchAtLoginStatus == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
            return
        }
        do {
            if newValue {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginStatus = SMAppService.mainApp.status
            launchAtLogin = (launchAtLoginStatus == .enabled)
            if launchAtLoginStatus == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
            launchAtLoginError = nil
        } catch {
            refreshLaunchAtLoginState()
            launchAtLoginError = "Login item status could not change right now."
        }
    }
}

// MARK: - Tab Button
struct TabButton: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let isHovered: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
            }
            .foregroundColor(isSelected ? .spellInk : .spellCream.opacity(isHovered ? 0.88 : 0.72))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                Group {
                    if isSelected {
                        LinearGradient(
                            colors: [
                                Color.spellPink,
                                Color.spellPeach
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    } else {
                        Color.spellCream.opacity(isHovered ? 0.14 : 0.08)
                    }
                }
            )
            .clipShape(Capsule())
            .scaleEffect(reduceMotion ? 1.0 : (isHovered && !isSelected ? 1.02 : 1.0))
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) tab")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Toggle Row
/// Keyboard-focusable full-width row inside a shared card.
struct ToggleRow: View {
    let title: String
    let subtitle: String
    let isOn: Bool
    let soundManager: SoundManager
    let onChange: (Bool) -> Void

    @State private var isHovered = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func performToggle() {
        let newValue = !isOn
        onChange(newValue)
        if newValue {
            soundManager.playToggleOn()
        } else {
            soundManager.playToggleOff()
        }
    }

    var body: some View {
        Button(action: performToggle) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.spellCream.opacity(isOn ? 0.95 : 0.78))
                    Text(subtitle)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundColor(.spellCream.opacity(0.60))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 12)

                ZStack {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isOn
                                    ? [Color.spellPink, Color.spellCoral]
                                    : [Color.spellCream.opacity(0.16), Color.spellCream.opacity(0.10)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 60, height: 32)

                    Circle()
                        .fill(Color.spellCream)
                        .frame(width: 24, height: 24)
                        .offset(x: isOn ? 14 : -14)
                        .animation(reduceMotion ? .linear(duration: 0.1) : .spring(response: 0.3, dampingFraction: 0.7), value: isOn)
                }
                .scaleEffect(reduceMotion ? 1.0 : (isHovered ? 1.06 : 1.0))
                .animation(.easeOut(duration: 0.15), value: isHovered)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isHovered ? Color.spellCream.opacity(0.06) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.spellCoral.opacity(isFocused ? 0.75 : 0), lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .modifier(NoDefaultFocusRing())
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityHint(subtitle)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Gradient Slider
struct GradientSlider: View {
    @Binding var value: Double
    let options: [Double]
    let accessibilityLabel: String
    var accessibilityValueFormatter: (Double) -> String
    var soundManager: SoundManager? = nil
    @State private var isDragging = false
    @State private var isHovering = false
    @State private var lastSoundTime: Date = Date()
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                // Track
                Capsule()
                    .fill(Color.spellCream.opacity(0.11))
                    .frame(height: 8)

                // Progress
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.spellPink,
                                Color.spellPeach
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, geometry.size.width * normalizedValue), height: 8)

                // Thumb
                Circle()
                    .fill(Color.spellCream)
                    .frame(width: 24, height: 24)
                    .overlay(
                        Circle()
                            .stroke(Color.spellCoral.opacity(isFocused ? 0.9 : 0), lineWidth: 2.5)
                    )
                    .scaleEffect(reduceMotion ? 1.0 : (isDragging ? 1.32 : (isHovering || isFocused ? 1.20 : 1.0)))
                    .shadow(color: Color.spellInk.opacity(isDragging ? 0.45 : 0.25),
                            radius: isDragging ? 8 : 4,
                            x: 0, y: 2)
                    .offset(x: geometry.size.width * normalizedValue - 12)
                    .animation(.easeOut(duration: 0.15), value: isDragging)
                    .animation(.easeOut(duration: 0.15), value: isHovering)
                    .onHover { hovering in
                        isHovering = hovering
                    }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .local)
                    .onChanged { drag in
                        if !isDragging {
                            isDragging = true
                            soundManager?.playSliderGrab()
                        }
                        updateValue(at: drag.location.x, width: geometry.size.width, animated: false)
                    }
                    .onEnded { _ in
                        isDragging = false
                        soundManager?.playSliderRelease()
                    }
            )
            .onTapGesture { location in
                updateValue(at: location.x, width: geometry.size.width, animated: !reduceMotion)
                soundManager?.playSliderGrab()
            }
        }
        .frame(height: 24)
        .focusable(true)
        .focused($isFocused)
        .modifier(NoDefaultFocusRing())
        .onMoveCommand { direction in
            switch direction {
            case .left, .down:
                adjustValue(.decrement)
            case .right, .up:
                adjustValue(.increment)
            @unknown default:
                break
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        // The formatter only ever receives a finite, supported option value.
        .accessibilityValue(accessibilityValueFormatter(safeValue))
        .accessibilityAdjustableAction { direction in
            adjustValue(direction)
        }
    }

    /// Finite, nearest-supported-option value. Corrupt raw values (NaN, ±infinity,
    /// 1e100, negative, off-grid) can never reach layout, Int casts or accessibility.
    private var safeValue: Double {
        guard let fallback = options.first else { return 0 }
        guard value.isFinite, value > 0 else { return fallback }
        return options.min { abs($0 - value) < abs($1 - value) } ?? fallback
    }

    private func updateValue(at x: CGFloat, width: CGFloat, animated: Bool) {
        guard width > 0, x.isFinite, !options.isEmpty else { return }
        let normalizedPosition = max(0, min(1, x / width))
        let indexFloat = normalizedPosition * Double(max(options.count - 1, 1))
        let nearestIndex = min(max(Int(round(indexFloat)), 0), options.count - 1)
        let newSnappedValue = options[nearestIndex]

        guard newSnappedValue != safeValue else { return }

        if animated {
            withAnimation(.easeOut(duration: 0.2)) {
                value = newSnappedValue
            }
        } else {
            value = newSnappedValue
        }

        let now = Date()
        if now.timeIntervalSince(lastSoundTime) > 0.08 {
            soundManager?.playSliderTick()
            lastSoundTime = now
        }
    }

    private func adjustValue(_ direction: AccessibilityAdjustmentDirection) {
        guard !options.isEmpty else { return }
        let currentIndex = options.firstIndex(of: safeValue) ?? closestIndex(to: safeValue)
        let nextIndex: Int

        switch direction {
        case .increment:
            nextIndex = min(currentIndex + 1, options.count - 1)
        case .decrement:
            nextIndex = max(currentIndex - 1, 0)
        @unknown default:
            return
        }

        guard options[nextIndex] != safeValue else { return }

        if reduceMotion {
            value = options[nextIndex]
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                value = options[nextIndex]
            }
        }
        soundManager?.playSliderTick()
    }

    private func closestIndex(to target: Double) -> Int {
        options.indices.min { first, second in
            abs(options[first] - target) < abs(options[second] - target)
        } ?? 0
    }

    private var normalizedValue: Double {
        guard options.count > 1 else { return 0 }
        let index = options.firstIndex(of: safeValue) ?? closestIndex(to: safeValue)
        return Double(index) / Double(options.count - 1)
    }
}

// MARK: - Theme Chip
/// Compact 4-across theme picker card: color dots + name, gradient ring when selected.
struct ThemeChip: View {
    let title: String
    let subtitle: String
    let colors: [Color]
    let isSelected: Bool
    let isHovered: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                HStack(spacing: -8) {
                    ForEach(0..<colors.count, id: \.self) { i in
                        Circle()
                            .fill(colors[i])
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle()
                                    .stroke(Color.spellInk.opacity(0.28), lineWidth: 1)
                            )
                            .zIndex(Double(colors.count - i))
                    }
                }
                .accessibilityHidden(true)

                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.spellCream.opacity(isSelected ? 0.95 : 0.78))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.spellCream.opacity(isSelected ? 0.12 : (isHovered ? 0.08 : 0.04)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: isSelected ? colors : [Color.spellCream.opacity(0.11)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                lineWidth: isSelected ? 2 : 1
                            )
                    )
            )
            .scaleEffect(reduceMotion ? 1.0 : (isHovered && !isSelected ? 1.02 : 1.0))
            .animation(.easeOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.plain)
        .help(subtitle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) theme")
        .accessibilityHint(subtitle)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: "Select") { action() }
    }
}

// MARK: - Preview
struct PreferencesView_Previews: PreviewProvider {
    static var previews: some View {
        PreferencesView()
    }
}
