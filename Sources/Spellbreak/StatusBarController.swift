//
//  StatusBarController.swift
//  Spellbreak
//
//  Manages the menu bar status item with both left-click popover and right-click context menu
//

import AppKit
import SwiftUI
import Combine

class StatusBarController: NSObject {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var contextMenu: NSMenu!
    weak var appState: AppState?
    private var cancellables = Set<AnyCancellable>()
    private var lastRenderedTooltip: String = ""
    private var lastRenderedDisabled: Bool?
    private var lastRenderedSymbolName: String = ""

    override init() {
        super.init()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let statusButton = statusItem.button {
            updateIcon(force: true)

            statusButton.action = #selector(handleClick)
            statusButton.sendAction(on: [.leftMouseUp, .rightMouseUp])
            statusButton.target = self
        }

        // Setup popover for left-click menu — pin darkAqua so macOS Light Mode
        // never turns the popover chrome white behind warm cream text
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)

        setupContextMenu()
    }

    deinit {
        cancellables.forEach { $0.cancel() }
    }

    func configure(with appState: AppState) {
        self.appState = appState

        let menuView = MenuViewSimple(onRequestClose: { [weak self] in
            self?.closePopover()
        })
            .environmentObject(appState)

        popover.contentViewController = NSHostingController(rootView: menuView)
        popover.contentSize = NSSize(width: 208, height: NSSize.zero.height)

        // @Published emits in willSet; hop to the main queue so the sink reads the
        // already-mutated state, and render from one combined snapshot so stop-at-zero
        // or an overdue busy hold never leaves a stale tooltip or spoken value.
        appState.$timerRunning.map { _ in () }
            .merge(
                with: appState.$timerPaused.map { _ in () },
                appState.$timeRemaining.map { _ in () },
                appState.$pauseTimeRemaining.map { _ in () },
                appState.$busyHoldReason.map { _ in () }
            )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.updateIcon()
            }
            .store(in: &cancellables)

        appState.$showingOverlay
            .removeDuplicates()
            .sink { [weak self] showing in
                if showing {
                    self?.closePopover()
                }
            }
            .store(in: &cancellables)
    }

    @objc private func handleClick() {
        guard let event = NSApp.currentEvent else { return }

        if event.type == .rightMouseUp {
            if popover.isShown {
                popover.performClose(nil)
            }
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func setupContextMenu() {
        contextMenu = NSMenu()
        contextMenu.autoenablesItems = false

        if appState?.timerRunning == true {
            let item = NSMenuItem(title: "\((appState?.timeRemaining ?? 0).mmss) until break", action: nil, keyEquivalent: "")
            item.isEnabled = false
            contextMenu.addItem(item)
            contextMenu.addItem(NSMenuItem.separator())
        } else if appState?.timerPaused == true {
            let item = NSMenuItem(title: "Resumes in \((appState?.pauseTimeRemaining ?? 0).mmss)", action: nil, keyEquivalent: "")
            item.isEnabled = false
            contextMenu.addItem(item)
            contextMenu.addItem(NSMenuItem.separator())
        }

        // Break Now
        let breakItem = NSMenuItem(title: "Break Now", action: #selector(triggerBreak), keyEquivalent: "")
        breakItem.target = self
        contextMenu.addItem(breakItem)

        // Pause requires holding in the popover (no instant right-click bypass);
        // Resume and Start remain one-click actions.
        if let appState, appState.timerRunning {
            let pauseItem: NSMenuItem
            if appState.isPauseLockedByLockMode {
                pauseItem = NSMenuItem(title: "Pause (locked)", action: nil, keyEquivalent: "")
                pauseItem.isEnabled = false
            } else if appState.isPauseExhausted {
                pauseItem = NSMenuItem(title: "Pause (break due)", action: nil, keyEquivalent: "")
                pauseItem.isEnabled = false
            } else {
                let holdSec = max(1, Int(appState.requiredPauseHoldDuration.rounded()))
                pauseItem = NSMenuItem(
                    title: "Pause (hold \(holdSec)s)…",
                    action: #selector(openPopoverFromMenu),
                    keyEquivalent: ""
                )
                pauseItem.target = self
            }
            contextMenu.addItem(pauseItem)
        } else {
            let timerTitle = appState?.timerPaused == true ? "Resume" : "Start"
            let timerItem = NSMenuItem(title: timerTitle, action: #selector(resumeTimerFromMenu), keyEquivalent: "")
            timerItem.target = self
            contextMenu.addItem(timerItem)
        }

        contextMenu.addItem(NSMenuItem.separator())

        // Settings…
        let prefsItem = NSMenuItem(title: "Settings…", action: #selector(showPreferences), keyEquivalent: ",")
        prefsItem.keyEquivalentModifierMask = [.command]
        prefsItem.target = self
        contextMenu.addItem(prefsItem)

        contextMenu.addItem(NSMenuItem.separator())

        // Quit Spellbreak
        let quitItem = NSMenuItem(title: "Quit Spellbreak", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        contextMenu.addItem(quitItem)
    }

    private func showContextMenu() {
        setupContextMenu()

        statusItem.menu = contextMenu
        statusItem.button?.performClick(nil)

        DispatchQueue.main.async { [weak self] in
            self?.statusItem.menu = nil
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }

        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover(relativeTo: button)
        }
    }

    private func showPopover(relativeTo button: NSStatusBarButton) {
        let buttonWidth = button.bounds.width
        let centerRect = NSRect(x: buttonWidth / 2, y: 0, width: 1, height: button.bounds.height)

        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: centerRect, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        popover.contentViewController?.view.window?.makeFirstResponder(nil)
    }

    func closePopover() {
        popover.performClose(nil)
    }

    @objc private func triggerBreak() {
        closePopover()
        appState?.triggerBreak()
    }

    @objc private func openPopoverFromMenu() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let button = self.statusItem.button, !self.popover.isShown else { return }
            self.statusItem.menu = nil
            self.showPopover(relativeTo: button)
        }
    }

    @objc private func resumeTimerFromMenu() {
        appState?.resumeTimer()
        updateIcon(force: true)
    }

    @objc private func showPreferences() {
        closePopover()
        appState?.showPreferences()
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    func updateIcon(force: Bool = false) {
        guard let button = statusItem.button else { return }
        let timerRunning = appState?.timerRunning == true
        let timerPaused = appState?.timerPaused == true
        let nextSymbolName = timerPaused ? "moon.zzz" : "moon.stars"

        if button.image == nil || nextSymbolName != lastRenderedSymbolName {
            let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
            let image = NSImage(systemSymbolName: nextSymbolName, accessibilityDescription: "Spellbreak")?
                .withSymbolConfiguration(config)
            image?.isTemplate = true
            button.image = image
            lastRenderedSymbolName = nextSymbolName
        }

        let nextDisabled = !timerRunning
        let nextTooltip = iconTooltipText
        guard force || nextDisabled != lastRenderedDisabled || nextTooltip != lastRenderedTooltip else {
            return
        }

        lastRenderedDisabled = nextDisabled
        lastRenderedTooltip = nextTooltip
        button.appearsDisabled = nextDisabled
        button.toolTip = nextTooltip
        button.setAccessibilityLabel("Spellbreak")
        button.setAccessibilityValue(iconAccessibilityValue)
    }

    private var iconTooltipText: String {
        guard let appState = appState else { return "Spellbreak" }

        if appState.timerRunning {
            if appState.timeRemaining <= 0, let reason = appState.busyHoldReason {
                return "Spellbreak: waiting out \(reason)"
            }
            return "Spellbreak: \(appState.timeRemaining.mmss) until break"
        } else if appState.timerPaused {
            return "Spellbreak: resumes in \(appState.pauseTimeRemaining.mmss)"
        } else {
            return "Spellbreak: timer off"
        }
    }

    private var iconAccessibilityValue: String {
        guard let appState = appState else { return "Timer off" }

        if appState.timerRunning {
            if appState.timeRemaining <= 0, let reason = appState.busyHoldReason {
                return "Waiting for \(reason) to finish"
            }
            return "\(appState.timeRemaining.spokenDuration) until break"
        } else if appState.timerPaused {
            return "Paused, resumes in \(appState.pauseTimeRemaining.spokenDuration)"
        } else {
            return "Timer off"
        }
    }
}
