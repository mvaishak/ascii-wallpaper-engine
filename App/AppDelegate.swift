import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: WallpaperController?
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var appWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let controller = try WallpaperController()
            self.controller = controller
            if let button = status.button {
                button.image = WallpaperMark.menuImage()
                button.toolTip = "Open ASCII Wallpaper Engine"
                button.setAccessibilityLabel("Open ASCII Wallpaper Engine")
                button.target = self
                button.action = #selector(openWindow)
            }
            controller.reconcile()
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "ASCII Wallpaper Engine couldn’t open"
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller?.loginItem.refresh()
    }

    @objc private func openWindow() {
        guard let controller else { return }
        if appWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(controller: controller)))
            window.title = "ASCII Wallpaper Engine"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.collectionBehavior = [.moveToActiveSpace]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 510, height: 535))
            window.center()
            appWindow = window
        }
        guard let appWindow else { return }
        if appWindow.isMiniaturized { appWindow.deminiaturize(nil) }
        NSApp.activate()
        appWindow.makeKeyAndOrderFront(nil)
        appWindow.orderFrontRegardless()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller?.refreshDisplayLayout()
        openWindow()
        return true
    }
}
