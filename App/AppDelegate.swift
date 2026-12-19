import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var controller: WallpaperController?
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var settingsWindow: NSWindow?
    private var enabledItem: NSMenuItem?
    private var pauseItem: NSMenuItem?
    private var pulseItem: NSMenuItem?
    private var loginItem: NSMenuItem?
    private var presetItems: [String: NSMenuItem] = [:]
    private var checkedPreset: String?
    private var menuNeedsRefresh = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let controller = try WallpaperController()
            self.controller = controller
            controller.onChange = { [weak self] in self?.updateMenu() }
            controller.loginItem.onChange = { [weak self] in self?.updateMenu() }
            makeMenu(controller.catalog)
            updateMenu()
            controller.reconcile()
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "ASCII Wallpaper Engine couldn’t open"
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    private func makeMenu(_ catalog: Catalog) {
        status.button?.image = WallpaperMark.menuImage()
        status.button?.toolTip = "ASCII Wallpaper Engine"
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        let login = item("Open at Login", #selector(toggleLogin))
        loginItem = login
        menu.addItem(login)
        menu.addItem(.separator())

        let enabled = item("Turn Wallpaper Off", #selector(toggleEnabled))
        let pause = item("Pause Animation", #selector(togglePause))
        let pulse = item("Send a Pulse", #selector(pulse))
        enabledItem = enabled
        pauseItem = pause
        pulseItem = pulse
        menu.addItem(enabled)
        menu.addItem(pause)
        menu.addItem(pulse)

        let presets = NSMenu(title: "Asciify Presets")
        presets.autoenablesItems = false
        for (id, name) in [("shaders", "Shaders"), ("atmospheric", "Atmospheric"),
                           ("editorial", "Editorial"), ("simulation", "Simulation")] {
            presets.addItem(.sectionHeader(title: name))
            for preset in catalog.presets where preset.group == id {
                let choice = item(preset.name, #selector(selectPreset(_:)))
                choice.representedObject = preset.id
                presets.addItem(choice)
                presetItems[preset.id] = choice
            }
        }
        let browse = NSMenuItem(title: "Asciify Presets", action: nil, keyEquivalent: "")
        browse.submenu = presets
        menu.addItem(browse)
        menu.addItem(.separator())
        menu.addItem(item("Quit ASCII Wallpaper Engine", #selector(quit), key: "q"))
        status.menu = menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func updateMenu() {
        guard let controller else { return }
        guard !controller.menuIsTracking else {
            menuNeedsRefresh = true
            return
        }
        menuNeedsRefresh = false
        let settings = controller.settings
        enabledItem?.title = settings.enabled ? "Turn Wallpaper Off" : "Turn Wallpaper On"
        pauseItem?.title = settings.paused ? "Resume Animation" : "Pause Animation"
        pauseItem?.isEnabled = settings.enabled
        pulseItem?.isEnabled = settings.enabled && !settings.paused
        let login = controller.loginItem
        loginItem?.state = login.status == .requiresApproval ? .mixed : (login.isRequested ? .on : .off)
        if checkedPreset != settings.menuPreset {
            if let checkedPreset { presetItems[checkedPreset]?.state = .off }
            checkedPreset = settings.menuPreset
            if let checkedPreset { presetItems[checkedPreset]?.state = .on }
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        controller?.menuIsTracking = true
    }

    func menuDidClose(_ menu: NSMenu) {
        controller?.menuIsTracking = false
        if menuNeedsRefresh {
            Task { [weak self] in self?.updateMenu() }
        }
    }

    @objc private func toggleLogin() {
        guard let state = controller?.loginItem else { return }
        state.refresh()
        state.setEnabled(!state.isRequested)
        if let error = state.errorMessage {
            let alert = NSAlert()
            alert.messageText = "Couldn’t change Open at Login"
            alert.informativeText = error
            alert.runModal()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller?.loginItem.refresh()
    }

    @objc private func openSettings() {
        guard let controller else { return }
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(controller: controller)))
            window.title = "ASCII Wallpaper Engine"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 510, height: 535))
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func selectPreset(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        controller?.usePreset(id)
    }

    @objc private func toggleEnabled() { controller?.settings.enabled.toggle() }
    @objc private func togglePause() { controller?.settings.paused.toggle() }
    @objc private func pulse() { controller?.pulse() }
    @objc private func quit() { NSApp.terminate(nil) }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller?.refreshDisplayLayout()
        openSettings()
        return true
    }
}
