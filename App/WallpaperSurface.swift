import AppKit
import WebKit

@MainActor
final class WallpaperSurface: NSObject, WKNavigationDelegate {
    private static weak var dataStore: WKWebsiteDataStore?

    private let window: NSWindow
    private let contentView = NSView()
    private var webView: WKWebView?
    private var stillView: NSImageView?
    private var stillSize: NSSize?
    private let page: URL
    private var loaded = false
    private var presentation = false
    private var settings = WallpaperSettings()
    private var updateTask: Task<Void, Never>?
    private var lastRequest: WallpaperSettings?
    private var backingScale: Double
    private var lastBackingScale: Double?
    private var reloadAvailable = true
    private let onStatus: (String?) -> Void

    init(screen: NSScreen, page: URL, onStatus: @escaping (String?) -> Void) {
        self.page = page
        self.onStatus = onStatus
        backingScale = Double(screen.backingScaleFactor)
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                          backing: .buffered, defer: false, screen: nil)
        super.init()

        window.title = "Asciify Desktop"
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.isOpaque = true
        window.backgroundColor = NSColor(red: 0.067, green: 0.071, blue: 0.09, alpha: 1)
        window.contentView = contentView
        window.setFrame(screen.frame, display: false)
    }

    func resize(to screen: NSScreen) {
        backingScale = Double(screen.backingScaleFactor)
        if window.frame != screen.frame {
            window.setFrame(screen.frame, display: true)
        }
    }

    func apply(_ next: WallpaperSettings, visible: Bool, raiseWallpaper: Bool) {
        settings = next
        presentation = visible
        if !visible {
            window.orderOut(nil)
            scheduleUpdate()
            return
        }

        if (loaded || stillView != nil) && (raiseWallpaper || !window.isVisible) {
            window.orderFrontRegardless()
        }
        let request = sceneSettings
        if holdsStill, webView == nil, stillView != nil, request == lastRequest,
           backingScale == lastBackingScale, contentView.bounds.size == stillSize {
            return
        }
        if webView == nil { loadRenderer() }
        scheduleUpdate()
    }

    func sendPointer(_ point: NSPoint?) {
        guard let webView, loaded && presentation && !holdsStill && settings.pointerResponse else { return }
        if let point {
            let local = window.convertPoint(fromScreen: point)
            let y = window.frame.height - local.y
            guard local.x.isFinite, y.isFinite else { return }
            webView.evaluateJavaScript("window.wallpaper.move(\(local.x), \(y))", completionHandler: nil)
        } else {
            webView.evaluateJavaScript("window.wallpaper.move(null, null)", completionHandler: nil)
        }
    }

    func pulse() {
        guard let webView, loaded && presentation && !holdsStill else { return }
        webView.evaluateJavaScript("window.wallpaper.pulse()", completionHandler: nil)
    }

    func captureFrame() async throws -> NSImage {
        await updateTask?.value
        let request = sceneSettings
        let scale = backingScale
        let size = contentView.bounds.size
        guard presentation, lastRequest == request, lastBackingScale == scale,
              size.width > 0, size.height > 0 else {
            throw CaptureError.frameUnavailable
        }
        if holdsStill, stillSize == size, let image = stillView?.image { return image }
        guard let view = webView else { throw CaptureError.frameUnavailable }

        // Wait for the rendered scene to reach WebKit's compositor.
        try await Task.sleep(for: .milliseconds(300))
        let image = try await view.takeSnapshot(configuration: snapshotConfiguration(for: size))
        guard presentation, self.webView === view, sceneSettings == request,
              lastRequest == request, backingScale == scale, contentView.bounds.size == size else {
            throw CaptureError.frameUnavailable
        }
        return image
    }

    enum CaptureError: LocalizedError {
        case frameUnavailable

        var errorDescription: String? {
            "Wait for the wallpaper to finish drawing, then try again."
        }
    }

    func dispose() {
        updateTask?.cancel()
        releaseRenderer()
        window.close()
    }

    private var holdsStill: Bool {
        settings.paused || settings.reducedMotion || (settings.customJSON == nil && settings.speed == 0)
    }

    private func loadRenderer() {
        let configuration = WKWebViewConfiguration()
        let dataStore = Self.dataStore ?? WKWebsiteDataStore.nonPersistent()
        Self.dataStore = dataStore
        configuration.websiteDataStore = dataStore
        let view = WKWebView(frame: contentView.bounds, configuration: configuration)
        view.autoresizingMask = [.width, .height]
        contentView.addSubview(view, positioned: .below, relativeTo: stillView)
        webView = view
        loaded = false
        lastRequest = nil
        reloadAvailable = true
        view.navigationDelegate = self
        view.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    private func releaseRenderer() {
        webView?.navigationDelegate = nil
        webView?.stopLoading()
        webView?.removeFromSuperview()
        webView = nil
        loaded = false
    }

    private func scheduleUpdate() {
        guard loaded else { return }
        updateTask?.cancel()
        updateTask = Task { [weak self] in
            await self?.updatePage()
        }
    }

    private var sceneSettings: WallpaperSettings {
        // Display placement and pause are app state and do not change the scene.
        var request = settings
        request.paused = false
        request.renderResolution = settings.targetResolution
        request.retina = nil
        request.allDisplays = nil
        request.displayMode = nil
        request.selectedDisplayIDs = nil
        request.animateLockScreen = nil
        return request
    }

    private func updatePage() async {
        guard let webView, !Task.isCancelled else { return }
        let active = presentation && !holdsStill
        let request = sceneSettings
        let scale = backingScale
        do {
            if request == lastRequest && scale == lastBackingScale {
                _ = try await webView.callAsyncJavaScript(
                    "window.wallpaper.setActive(active)", arguments: ["active": active],
                    contentWorld: .page
                )
                await updateStillImage(using: webView)
                return
            }
            let data = try JSONEncoder().encode(request)
            let state = try JSONSerialization.jsonObject(with: data)
            let result = try await webView.callAsyncJavaScript(
                """
                window.wallpaper.setActive(active);
                return await window.wallpaper.apply(state, backingScale);
                """,
                arguments: ["state": state, "active": active, "backingScale": scale],
                contentWorld: .page
            )
            guard !Task.isCancelled, let result = result as? [String: Any] else { return }
            let rendered = result["rendered"] as? Bool == true
            if rendered {
                lastRequest = request
                lastBackingScale = scale
                reloadAvailable = true
                let issues = result["issues"] as? [String] ?? []
                onStatus(issues.isEmpty ? nil : issues.joined(separator: " "))
                await updateStillImage(using: webView)
            } else {
                lastRequest = nil
                onStatus("Asciify could not draw on this display. Try enabling Canvas fallback.")
            }
        } catch {
            if !Task.isCancelled {
                lastRequest = nil
                onStatus(error.localizedDescription)
            }
        }
    }

    private func updateStillImage(using view: WKWebView) async {
        guard !Task.isCancelled, presentation else { return }
        if holdsStill {
            // Give WebKit time to present a newly loaded scene before capturing it.
            do { try await Task.sleep(for: .milliseconds(300)) }
            catch { return }
            let bounds = view.bounds.size
            guard bounds.width > 0, bounds.height > 0 else { return }
            guard let image = try? await view.takeSnapshot(configuration: snapshotConfiguration(for: bounds)),
                  !Task.isCancelled, self.webView === view, holdsStill, presentation else { return }
            let imageView = NSImageView(frame: contentView.bounds)
            imageView.image = image
            imageView.imageScaling = .scaleAxesIndependently
            imageView.autoresizingMask = [.width, .height]
            contentView.addSubview(imageView)
            stillView?.removeFromSuperview()
            stillView = imageView
            stillSize = contentView.bounds.size
            releaseRenderer()
        } else if stillView != nil {
            // Keep the previous frame visible until the live renderer is ready.
            do { try await Task.sleep(for: .milliseconds(150)) }
            catch { return }
            stillView?.removeFromSuperview()
            stillView = nil
            stillSize = nil
        }
    }

    private func snapshotConfiguration(for size: NSSize) -> WKSnapshotConfiguration {
        let snapshot = WKSnapshotConfiguration()
        // The width is in points, so limit the backing bitmap on Retina displays.
        let maxPixels = settings.targetResolution == .economy ? 250_000.0 : 1_200_000.0
        let pixelWidth = (maxPixels * size.width / size.height).squareRoot()
        snapshot.snapshotWidth = NSNumber(value: min(size.width, pixelWidth / backingScale))
        return snapshot
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        if presentation { window.orderFrontRegardless() }
        scheduleUpdate()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        onStatus(error.localizedDescription)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        onStatus(error.localizedDescription)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loaded = false
        lastRequest = nil
        if reloadAvailable {
            reloadAvailable = false
            webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        } else {
            window.orderOut(nil)
            onStatus("WebKit stopped drawing the wallpaper. Turn the wallpaper off and back on to restart it.")
        }
    }
}
