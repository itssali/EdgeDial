import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let engine = GestureEngine()
    private var settingsWindow: NSWindow?
    private var guideWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.registerDefaults()
        _ = Updates.shared   // starts the updater and its daily check

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        refreshIcon()

        let monitor = MultitouchMonitor.shared
        monitor.onFrame = { [engine] touches, pad, time in
            engine.process(touches, pad: pad, time: time)
        }
        monitor.start()
        monitor.watchForDeviceChanges()

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [engine] _ in
            engine.cancel()
        }
        // The trackpad stream usually dies across sleep, so reopen it on wake.
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MultitouchMonitor.shared.restartSoon()
        }

        if !UserDefaults.standard.bool(forKey: Key.guideShown) {
            UserDefaults.standard.set(true, forKey: Key.guideShown)
            openGuide()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.cancel()
        MultitouchMonitor.shared.stop()
    }

    // MARK: - Menu bar

    private func refreshIcon() {
        statusItem.button?.image = MenuBarIcon.image
        statusItem.button?.appearsDisabled = !Prefs.enabled
    }

    /// The menu is rebuilt each time it opens so the tick mark is always current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if Updates.shared.updateWaiting {
            let update = NSMenuItem(title: "Update Available…", action: #selector(checkForUpdates), keyEquivalent: "")
            update.target = self
            menu.addItem(update)
            menu.addItem(.separator())
        }
        let toggle = NSMenuItem(title: "Edge Gestures", action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        toggle.state = Prefs.enabled ? .on : .off
        menu.addItem(toggle)
        if !MultitouchMonitor.shared.isAvailable || MultitouchMonitor.shared.deviceCount == 0 {
            let warning = NSMenuItem(title: "No trackpad found", action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        let guide = NSMenuItem(title: "Welcome Guide…", action: #selector(openGuide), keyEquivalent: "")
        guide.target = self
        menu.addItem(guide)
        let updates = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        updates.target = self
        menu.addItem(updates)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit EdgeDial", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func checkForUpdates() {
        Updates.shared.check()
    }

    @objc private func toggleEnabled() {
        UserDefaults.standard.set(!Prefs.enabled, forKey: Key.enabled)
        if !Prefs.enabled { engine.cancel() }
        refreshIcon()
    }

    // MARK: - Settings window

    @objc private func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            window.title = "EdgeDial"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        PadModel.shared.live = true
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Welcome guide

    @objc private func openGuide() {
        // Built fresh each time so it always starts on the first page.
        guideWindow?.close()
        PadModel.shared.triedEdges = []
        let view = OnboardingView(onFinish: { [weak self] in self?.guideWindow?.close() })
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Welcome to EdgeDial"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        guideWindow = window
        PadModel.shared.live = true
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// The trackpad picture only needs feeding while Settings or the guide is open.
    func windowWillClose(_ notification: Notification) {
        let closing = notification.object as? NSWindow
        let otherStillOpen = [settingsWindow, guideWindow].contains { window in
            window != nil && window !== closing && window?.isVisible == true
        }
        PadModel.shared.live = otherStillOpen
        if !otherStillOpen { PadModel.shared.fingers = [] }
        if closing === guideWindow { guideWindow = nil }
        refreshIcon()
    }
}

// Only one copy may run: two would both react to the same slide.
let bundleID = Bundle.main.bundleIdentifier ?? "info.alinasser.EdgeDial"
if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).count > 1 {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
