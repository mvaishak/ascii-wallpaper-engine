import AppKit
import CryptoKit
import Observation

@MainActor
@Observable
final class AnimatedLockScreen {
    static let extensionID = "local.asciify.wallpaper.extension"
    static let choiceName = "Follow ASCII Wallpaper Engine"

    static var isAvailable: Bool {
        guard #available(macOS 26, *) else { return false }
        return Bundle.main.url(forResource: "ASCIILockScreen", withExtension: "appex", subdirectory: "../Extensions") != nil
            || FileManager.default.fileExists(atPath: Bundle.main.bundleURL
                .appending(path: "Contents/Extensions/ASCIILockScreen.appex").path)
    }

    private(set) var status: String?
    private(set) var hasVideo = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var recording: LockScreenRecording?
    @ObservationIgnored private var requestedScene: Data?
    private let page: URL

    private static let choiceID = "F0CA3EDA-162D-40A6-83B3-7D5C91A79D4B"
    private var documents: URL {
        URL.homeDirectory.appending(path: "Library/Containers/\(Self.extensionID)/Data/Documents",
                                    directoryHint: .isDirectory)
    }
    private var videos: URL { documents.appending(path: "videos", directoryHint: .isDirectory) }
    private var entry: URL { videos.appending(path: Self.choiceID, directoryHint: .isDirectory) }
    private var metadata: URL { entry.appending(path: "metadata.json", directoryHint: .notDirectory) }

    init(page: URL) {
        self.page = page
        hasVideo = (try? currentMetadata()) != nil
    }

    func follow(_ settings: WallpaperSettings) {
        guard Self.isAvailable, settings.animateLockScreen == true else {
            stop()
            return
        }
        var scene = settings
        scene.animateLockScreen = nil
        scene.pointerResponse = false
        scene.paused = false
        scene.enabled = true
        scene.fps = max(1, min(scene.fps, 60))
        scene.renderResolution = settings.targetResolution
        scene.retina = nil
        scene.displayMode = nil
        scene.allDisplays = nil
        scene.selectedDisplayIDs = nil
        guard let screen = NSScreen.screens.max(by: {
            renderPixels(on: $0, at: scene.targetResolution) < renderPixels(on: $1, at: scene.targetResolution)
        }) else { return }
        let request = LockScreenRecording.Request(scene: scene, size: screen.frame.size,
                                                  backingScale: screen.backingScaleFactor)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(request), data != requestedScene else { return }

        stop()
        requestedScene = data
        let filename = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() + ".mp4"
        if (try? currentMetadata()?.filename) == filename {
            hasVideo = true
            status = "Lock Screen animation ready."
            return
        }

        status = "Preparing Lock Screen animation…"
        task = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: .milliseconds(500))
                let recorder = LockScreenRecording(screen: screen)
                recording = recorder
                let video = try await recorder.record(page: page, request: data, fps: scene.fps)
                try Task.checkCancellation()
                try publish(video, as: filename)
                recording = nil
                hasVideo = true
                status = "Lock Screen animation ready."
            } catch {
                guard !Task.isCancelled else { return }
                recording = nil
                status = error.localizedDescription
            }
        }
    }

    private func renderPixels(on screen: NSScreen, at resolution: RenderResolution) -> CGFloat {
        let scale = resolution == .retina ? screen.backingScaleFactor : 1
        return screen.frame.width * screen.frame.height * scale * scale
    }

    func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func stop() {
        task?.cancel()
        task = nil
        recording?.cancel()
        recording = nil
        requestedScene = nil
        status = nil
    }

    private struct Clip: Codable {
        let id: String
        let name: String
        let filename: String
        let duration: Double
        let fps: Double
        let resolution: CGSize
        let dateAdded: Date
    }

    private func currentMetadata() throws -> Clip? {
        guard FileManager.default.fileExists(atPath: metadata.path) else { return nil }
        return try JSONDecoder().decode(Clip.self, from: Data(contentsOf: metadata))
    }

    private func publish(_ video: LockScreenRecording.Movie, as filename: String) throws {
        let files = FileManager.default
        let previous = try currentMetadata()
        if previous == nil {
            // Publish the initial library entry as one directory so a scan cannot see
            // an incomplete choice and delete it while the app is deploying it.
            try files.createDirectory(at: videos, withIntermediateDirectories: true)
            let staging = videos.appending(path: ".\(UUID().uuidString)", directoryHint: .isDirectory)
            try files.createDirectory(at: staging, withIntermediateDirectories: false)
            defer { try? files.removeItem(at: staging) }
            try writeClip(video, filename: filename, in: staging)
            try files.moveItem(at: staging, to: entry)
        } else {
            try writeClip(video, filename: filename, in: entry)
        }

        let thumbnail = entry.appending(path: "thumbnail.jpg")
        if files.fileExists(atPath: thumbnail.path) { try? files.removeItem(at: thumbnail) }

        let prefs = ["userPaused": false, "alwaysPauseDesktop": true,
                     "pauseWhenOccluded": false, "desktopOccluded": false]
        try JSONEncoder().encode(prefs).write(to: documents.appending(path: "phosphene-prefs.json"), options: .atomic)
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for notification in ["libraryChanged", "prefsChanged"] {
            CFNotificationCenterPostNotification(center,
                CFNotificationName("\(Self.extensionID.dropLast(".extension".count)).\(notification)" as CFString),
                nil, nil, true)
        }

        let oldFilename = previous?.filename
        for url in try files.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil)
        where url.pathExtension == "mp4" && url.lastPathComponent != filename && url.lastPathComponent != oldFilename {
            try? files.removeItem(at: url)
        }
    }

    private func writeClip(_ video: LockScreenRecording.Movie, filename: String, in directory: URL) throws {
        try video.data.write(to: directory.appending(path: filename), options: .atomic)
        let item = Clip(id: Self.choiceID, name: Self.choiceName, filename: filename,
                        duration: video.duration, fps: video.frameRate,
                        resolution: video.resolution,
                        dateAdded: Date())
        let data = try JSONEncoder().encode(item)
        try data.write(to: directory.appending(path: "metadata.json"), options: .atomic)
    }
}
