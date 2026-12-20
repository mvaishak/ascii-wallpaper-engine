import AppKit
import Observation

@MainActor
@Observable
final class WallpaperController {
    let catalog: Catalog
    let loginItem = LoginItem()
    let animatedLockScreen: AnimatedLockScreen
    var settings = WallpaperSettings.load() {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            scheduleReconcile()
        }
    }
    private(set) var notice: String?
    private(set) var displays: [WallpaperDisplay] = []
    @ObservationIgnored private var surfaces: [CGDirectDisplayID: WallpaperSurface] = [:]
    @ObservationIgnored private var displayNotices: [CGDirectDisplayID: String] = [:]
    @ObservationIgnored private var reconcileTask: Task<Void, Never>?
    @ObservationIgnored private var displayRefreshTask: Task<Void, Never>?
    @ObservationIgnored private var screensSleeping = false
    @ObservationIgnored private var systemSleeping = false
    @ObservationIgnored private var sessionInactive = false
    @ObservationIgnored private var globalPointerMonitor: Any?
    @ObservationIgnored private var localPointerMonitor: Any?
    @ObservationIgnored private var pointerDisplay: CGDirectDisplayID?
    @ObservationIgnored private var pointerFrames: [CGDirectDisplayID: NSRect] = [:]
    @ObservationIgnored private var lastPointerTime: TimeInterval = 0
    @ObservationIgnored private var pointerFPS = 12
    private let page: URL

    init() throws {
        catalog = try Catalog.load()
        guard let page = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") else {
            throw CocoaError(.fileNoSuchFile)
        }
        self.page = page
        animatedLockScreen = AnimatedLockScreen(page: page)
        watchSystemEvents()
    }

    func usePreset(_ id: String) {
        settings.customJSON = nil
        settings.preset = id
    }

    func applyCustomJSON(_ string: String) throws {
        guard string.utf8.count <= 16_384,
              let object = try JSONSerialization.jsonObject(with: Data(string.utf8)) as? [String: Any],
              let id = object["preset"] as? String,
              catalog.presets.contains(where: { $0.id == id }) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [
                NSLocalizedDescriptionKey: "Enter an Asciify JSON object with a preset from the catalog."
            ])
        }
        settings.customJSON = string
    }

    func setDisplayMode(_ mode: WallpaperDisplay.Mode) {
        var next = settings
        next.displayMode = mode
        next.allDisplays = nil
        if mode == .selected && next.selectedDisplayIDs == nil {
            next.selectedDisplayIDs = Set(displays.filter(\.isPrimary).map(\.id))
        }
        settings = next
    }

    func setDisplay(_ id: String, selected: Bool) {
        var selection = settings.selectedDisplayIDs ?? []
        if selected {
            selection.insert(id)
        } else {
            selection.remove(id)
        }
        settings.selectedDisplayIDs = selection
    }

    func reconcile(raiseWallpaper: Bool = false) {
        let suspended = screensSleeping || systemSleeping || sessionInactive
        var effective = settings
        effective.reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            effective.renderResolution = .economy
        }
        if !suspended { animatedLockScreen.follow(effective) }

        // NSScreen.main follows the key window, which can move across displays.
        // The first screen is the system's primary display.
        let connected = NSScreen.screens.enumerated().compactMap { index, screen in
            displayID(screen).map { id in
                (id: id, screen: screen, display: WallpaperDisplay(id: id, screen: screen, isPrimary: index == 0))
            }
        }
        displays = connected.map(\.display)
        let selected = settings.targetDisplayIDs(in: displays)
        let targets = connected.filter { selected.contains($0.display.id) }
        let targetIDs = Set(targets.map(\.id))
        for id in Array(surfaces.keys) where !settings.enabled || !targetIDs.contains(id) {
            surfaces.removeValue(forKey: id)?.dispose()
            updateNotice(nil, for: id)
        }
        pointerFrames = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0.screen.visibleFrame) })
        configurePointerMonitoring(
            enabled: effective.enabled && !targets.isEmpty && effective.pointerResponse && !effective.paused
                && !effective.reducedMotion && (effective.speed > 0 || effective.customJSON != nil) && !suspended,
            fps: effective.fps
        )
        guard settings.enabled else { return }

        for (id, screen, _) in targets {
            if surfaces[id] == nil && !suspended {
                surfaces[id] = WallpaperSurface(screen: screen, page: page) { [weak self] message in
                    self?.updateNotice(message, for: id)
                }
            }
            surfaces[id]?.resize(to: screen)
            surfaces[id]?.apply(effective, visible: !suspended, raiseWallpaper: raiseWallpaper)
        }
    }

    func refreshDisplayLayout() {
        reconcile(raiseWallpaper: true)
        displayRefreshTask?.cancel()
        displayRefreshTask = Task { [weak self] in
            do {
                // WindowServer and other desktop apps can reorder their windows
                // after AppKit first announces the change.
                try await Task.sleep(for: .milliseconds(350))
                self?.reconcile(raiseWallpaper: true)
                try await Task.sleep(for: .seconds(1))
                self?.reconcile(raiseWallpaper: true)
            } catch {
                return
            }
        }
    }

    func pulse() {
        for surface in surfaces.values { surface.pulse() }
    }

    func setLockScreenWallpaper() async throws {
        reconcile()
        guard settings.enabled,
              let sourceID = NSScreen.screens.compactMap(displayID).first(where: { surfaces[$0] != nil }),
              let surface = surfaces[sourceID] else {
            throw WallpaperSurface.CaptureError.frameUnavailable
        }
        let image = try await surface.captureFrame()
        let screens = NSScreen.screens
        guard settings.enabled, surfaces[sourceID] === surface, !screens.isEmpty else {
            throw WallpaperSurface.CaptureError.frameUnavailable
        }
        try LockScreenWallpaper.apply(image, to: screens)
    }

    private func configurePointerMonitoring(enabled: Bool, fps: Int) {
        pointerFPS = min(fps, 30)
        if enabled {
            if globalPointerMonitor == nil {
                globalPointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) {
                    [weak self] _ in MainActor.assumeIsolated { self?.forwardPointer() }
                }
            }
            if localPointerMonitor == nil {
                localPointerMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) {
                    [weak self] event in
                    MainActor.assumeIsolated { self?.forwardPointer() }
                    return event
                }
            }
        } else {
            if let globalPointerMonitor { NSEvent.removeMonitor(globalPointerMonitor) }
            if let localPointerMonitor { NSEvent.removeMonitor(localPointerMonitor) }
            globalPointerMonitor = nil
            localPointerMonitor = nil
            pointerDisplay = nil
        }
    }

    private func forwardPointer() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastPointerTime >= 1 / Double(pointerFPS) else { return }
        lastPointerTime = now
        let point = NSEvent.mouseLocation
        let display = pointerFrames.first { $0.value.contains(point) }?.key
        if let old = pointerDisplay, old != display {
            surfaces[old]?.sendPointer(nil)
        }
        if let display { surfaces[display]?.sendPointer(point) }
        pointerDisplay = display
    }

    private func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private func updateNotice(_ message: String?, for id: CGDirectDisplayID) {
        displayNotices[id] = message
        notice = displayNotices.sorted { $0.key < $1.key }.first?.value
    }

    private func scheduleReconcile() {
        reconcileTask?.cancel()
        reconcileTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(125)) }
            catch { return }
            self?.reconcile()
        }
    }

    private func watchSystemEvents() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(systemChanged(_:)), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemChanged(_:)), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemChanged(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemChanged(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemChanged(_:)), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemChanged(_:)), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(systemChanged(_:)), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(systemChanged(_:)), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) {
            [weak self] _ in Task { @MainActor in self?.reconcile() }
        }
    }

    @objc private func systemChanged(_ notification: Notification) {
        switch notification.name {
        case NSWorkspace.screensDidSleepNotification: screensSleeping = true
        case NSWorkspace.screensDidWakeNotification: screensSleeping = false
        case NSWorkspace.willSleepNotification: systemSleeping = true
        case NSWorkspace.didWakeNotification: systemSleeping = false
        case NSWorkspace.sessionDidResignActiveNotification: sessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionInactive = false
        default: break
        }
        switch notification.name {
        case NSApplication.didChangeScreenParametersNotification,
             NSWorkspace.screensDidWakeNotification,
             NSWorkspace.didWakeNotification,
             NSWorkspace.sessionDidBecomeActiveNotification:
            refreshDisplayLayout()
        default:
            reconcile()
        }
    }
}
