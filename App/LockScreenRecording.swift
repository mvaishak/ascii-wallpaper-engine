import AppKit
import AVFoundation
import WebKit

@MainActor
final class LockScreenRecording: NSObject, WKNavigationDelegate {
    static let seconds = 12

    struct Request: Encodable {
        let formatVersion = 3
        let scene: WallpaperSettings
        let size: CGSize
        let backingScale: CGFloat
    }

    struct Movie {
        let data: Data
        let resolution: CGSize
        let duration: Double
        let frameRate: Double
    }

    private let webView: WKWebView
    private let window: NSWindow
    private var navigation: CheckedContinuation<Void, any Error>?

    init(screen: NSScreen) {
        let frame = screen.frame
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.inactiveSchedulingPolicy = .none
        // The recording window can be covered by the desktop. Use the app's
        // recording clock instead of the visibility-dependent WebKit animation clock.
        configuration.userContentController.addUserScript(WKUserScript(
            source: """
            const pending = new Map();
            const timeOrigin = performance.now();
            let now = timeOrigin;
            let sequence = 0;
            Object.defineProperty(performance, "now", { value: () => now });
            window.requestAnimationFrame = callback => {
                pending.set(++sequence, callback);
                return sequence;
            };
            window.cancelAnimationFrame = id => pending.delete(id);
            window.wallpaperRecordingClock = { tick(elapsed = 0) {
                now = timeOrigin + elapsed * 1000;
                for (const id of [...pending.keys()]) {
                    const callback = pending.get(id);
                    pending.delete(id);
                    if (callback) callback(now);
                }
            } };
            """,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        webView = WKWebView(frame: NSRect(origin: .zero, size: frame.size), configuration: configuration)
        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        super.init()
        webView.navigationDelegate = self
        window.contentView = webView
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.alphaValue = 0.01
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.setFrame(frame, display: false)
    }

    func record(page: URL, request: Data, fps: Int, onPreview: (Movie) throws -> Void,
                onProgress: (Double) -> Void) async throws -> Movie {
        defer { cancel() }
        let settings = try JSONSerialization.jsonObject(with: request)
        // Recording at a lower real-time rate gives WebKit time to capture every
        // Retina frame. Export those frames at the selected playback rate.
        let captureFPS = min(30, fps)
        let playbackRate = Double(fps) / Double(captureFPS)
        window.orderFrontRegardless()
        try await withCheckedThrowingContinuation { continuation in
            navigation = continuation
            webView.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        try Task.checkCancellation()
        _ = try await webView.callAsyncJavaScript(
            """
            const { scene, backingScale } = settings;
            const result = await window.wallpaper.apply(scene, backingScale);
            if (!result.rendered) throw new Error("The wallpaper renderer did not start.");
            window.wallpaper.setActive(true);
            window.wallpaperRecordingClock.tick();

            const canvas = document.querySelector("#wallpaper canvas");
            if (!canvas) throw new Error("The wallpaper canvas is unavailable.");
            const { width, height } = canvas;
            window.startWallpaperRecording = () => {
                const stream = canvas.captureStream(0);
                const [track] = stream.getVideoTracks();
                const recorder = new MediaRecorder(stream, {
                    mimeType: "video/mp4",
                    videoBitsPerSecond: Math.round(
                        Math.min(14_000_000, Math.max(750_000, width * height * captureFPS * 0.12))
                    )
                });
                const chunks = [];
                let failure;
                const stopped = new Promise(resolve => {
                    recorder.onstop = resolve;
                    recorder.onerror = event => { failure = event.error; resolve(); };
                });
                recorder.ondataavailable = event => chunks.push(event.data);
                window.wallpaperRecording = {
                    tick(elapsed) {
                        window.wallpaperRecordingClock.tick(elapsed);
                        track.requestFrame();
                    },
                    async finish() {
                        try {
                            if (recorder.state !== "inactive") recorder.stop();
                            await stopped;
                            if (failure) throw failure;
                            const reader = new FileReader();
                            const encoded = new Promise((resolve, reject) => {
                                reader.onload = () => resolve(reader.result.split(",")[1]);
                                reader.onerror = () => reject(reader.error);
                            });
                            reader.readAsDataURL(new Blob(chunks, { type: recorder.mimeType }));
                            return { data: await encoded, motionless: result.motionless };
                        } finally {
                            track.stop();
                        }
                    }
                };
                recorder.start();
            };
            """,
            arguments: ["settings": settings, "captureFPS": captureFPS],
            contentWorld: .page
        )

        let previewSeconds = 0.6
        if let preview = try? await capture(seconds: previewSeconds, captureFPS: captureFPS,
                                            playbackRate: playbackRate, sceneOffset: 0) {
            try Task.checkCancellation()
            try onPreview(preview)
        }
        try Task.checkCancellation()
        return try await capture(seconds: Double(Self.seconds), captureFPS: captureFPS,
                                 playbackRate: playbackRate, sceneOffset: previewSeconds, onProgress: onProgress)
    }

    private func capture(seconds: Double, captureFPS: Int, playbackRate: Double,
                         sceneOffset: Double, onProgress: (Double) -> Void = { _ in }) async throws -> Movie {
        _ = try await webView.evaluateJavaScript("window.startWallpaperRecording()")
        let clock = ContinuousClock()
        let interval = Duration.seconds(1 / Double(captureFPS))
        let start = clock.now
        let end = start + .seconds(seconds * playbackRate)
        var deadline = start
        var reportedStep = -1
        while deadline < end {
            try await clock.sleep(until: deadline)
            try Task.checkCancellation()
            let elapsed = start.duration(to: clock.now).components
            let renderedSeconds = (Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18) / playbackRate
            let sceneTime = sceneOffset + renderedSeconds
            _ = try await webView.evaluateJavaScript("window.wallpaperRecording.tick(\(sceneTime))")
            let step = min(19, Int(renderedSeconds / seconds * 20))
            if step != reportedStep {
                onProgress(Double(step) / 20)
                reportedStep = step
            }
            deadline = max(deadline + interval, clock.now)
        }
        onProgress(1)
        let result = try await webView.callAsyncJavaScript(
            "return await window.wallpaperRecording.finish();",
            arguments: [:],
            contentWorld: .page
        )
        try Task.checkCancellation()
        guard let output = result as? [String: Any],
              let encoded = output["data"] as? String, let data = Data(base64Encoded: encoded), data.count > 1_000 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try await validate(data, playbackRate: playbackRate, motionless: output["motionless"] as? Bool == true)
    }

    private func validate(_ data: Data, playbackRate: Double, motionless: Bool) async throws -> Movie {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: folder) }
        let source = folder.appending(path: "recording.mp4")
        try data.write(to: source, options: .atomic)
        let movie: URL
        if playbackRate > 1 {
            movie = folder.appending(path: "wallpaper.mp4")
            try await retime(source, to: movie, playbackRate: playbackRate)
        } else {
            movie = source
        }
        let asset = AVURLAsset(url: movie)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let resolution = try await track.load(.naturalSize)
        let duration = try await asset.load(.duration).seconds
        let frameRate = try await Double(track.load(.nominalFrameRate))
        guard resolution.width > 0, resolution.height > 0, duration.isFinite, duration > 0,
              motionless || frameRate >= 2 else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [
                NSLocalizedDescriptionKey: "The Lock Screen recording did not capture enough frames. The previous wallpaper is still available."
            ])
        }
        return Movie(data: playbackRate > 1 ? try Data(contentsOf: movie) : data,
                     resolution: resolution, duration: duration, frameRate: frameRate)
    }

    private func retime(_ source: URL, to output: URL, playbackRate: Double) async throws {
        let asset = AVURLAsset(url: source)
        let composition = AVMutableComposition()
        guard #available(macOS 15, *),
              let sourceTrack = try await asset.loadTracks(withMediaType: .video).first,
              let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw CocoaError(.fileReadCorruptFile) }

        let range = try await sourceTrack.load(.timeRange)
        try track.insertTimeRange(range, of: sourceTrack, at: .zero)
        let playbackDuration = CMTimeMultiplyByFloat64(range.duration, multiplier: 1 / playbackRate)
        track.scaleTimeRange(CMTimeRange(start: .zero, duration: range.duration), toDuration: playbackDuration)
        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try await export.export(to: output, as: .mp4)
    }

    func cancel() {
        navigation?.resume(throwing: CancellationError())
        navigation = nil
        webView.stopLoading()
        webView.loadHTMLString("", baseURL: nil)
        window.orderOut(nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        self.navigation?.resume()
        self.navigation = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        fail(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        fail(error)
    }

    private func fail(_ error: any Error) {
        navigation?.resume(throwing: error)
        navigation = nil
    }
}
