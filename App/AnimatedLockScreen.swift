import AppKit
import CryptoKit
import Observation

@MainActor
@Observable
final class AnimatedLockScreen {
    static let extensionID = "local.asciify.wallpaper.extension"
    static let choiceName = "Follow Mono"

    static var isAvailable: Bool {
        guard #available(macOS 26, *) else { return false }
        return Bundle.main.url(forResource: "ASCIILockScreen", withExtension: "appex", subdirectory: "../Extensions") != nil
            || FileManager.default.fileExists(atPath: Bundle.main.bundleURL
                .appending(path: "Contents/Extensions/ASCIILockScreen.appex").path)
    }

    enum Status {
        case preparing
        case rendering(progress: Double, hasPreview: Bool)
        case ready
        case failed(String)
    }

    private(set) var status: Status?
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
        if var clip = try? currentMetadata(), clip.filename == filename {
            if clip.name != Self.choiceName {
                clip.name = Self.choiceName
                do {
                    try JSONEncoder().encode(clip).write(to: metadata, options: .atomic)
                    try refreshExtension()
                } catch {
                    status = .failed(error.localizedDescription)
                    requestedScene = nil
                    return
                }
            }
            hasVideo = true
            status = .ready
            return
        }
        if (try? activateCachedClip(filename)) == true {
            hasVideo = true
            status = .ready
            return
        }

        status = .preparing
        task = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: .milliseconds(200))
                let recorder = LockScreenRecording(screen: screen)
                recording = recorder
                var hasPreview = false
                let video = try await recorder.record(page: page, request: data, fps: scene.fps) { preview in
                    let previewName = String(filename.dropLast(".mp4".count)) + "-preview.mp4"
                    try publish(preview, as: previewName)
                    hasPreview = true
                    hasVideo = true
                    status = .rendering(progress: 0, hasPreview: true)
                } onProgress: { progress in
                    status = .rendering(progress: progress, hasPreview: hasPreview)
                }
                try Task.checkCancellation()
                try publish(video, as: filename)
                recording = nil
                hasVideo = true
                status = .ready
            } catch {
                guard !Task.isCancelled else { return }
                recording = nil
                status = .failed(error.localizedDescription)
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
        var name: String
        let filename: String
        let duration: Double
        let fps: Double
        let resolution: CGSize
        var dateAdded: Date

        var isPreview: Bool { filename.hasSuffix("-preview.mp4") }
    }

    private func currentMetadata() throws -> Clip? {
        guard FileManager.default.fileExists(atPath: metadata.path) else { return nil }
        let clip = try JSONDecoder().decode(Clip.self, from: Data(contentsOf: metadata))
        guard clip.id == Self.choiceID, clip.filename.hasSuffix(".mp4"),
              clip.filename == (clip.filename as NSString).lastPathComponent else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return clip
    }

    private func publish(_ video: LockScreenRecording.Movie, as filename: String) throws {
        let files = FileManager.default
        let previous = try currentMetadata()
        preserveCachedClip(previous)
        let clip = Clip(id: Self.choiceID, name: Self.choiceName, filename: filename,
                        duration: video.duration, fps: video.frameRate, resolution: video.resolution,
                        dateAdded: Date())
        if previous == nil {
            // Publish the initial library entry as one directory so a scan cannot see
            // an incomplete choice and delete it while the app is deploying it.
            try files.createDirectory(at: videos, withIntermediateDirectories: true)
            let staging = videos.appending(path: ".\(UUID().uuidString)", directoryHint: .isDirectory)
            try files.createDirectory(at: staging, withIntermediateDirectories: false)
            defer { try? files.removeItem(at: staging) }
            try writeClip(video, clip: clip, in: staging)
            try files.moveItem(at: staging, to: entry)
        } else {
            try writeClip(video, clip: clip, in: entry)
        }
        try refreshExtension()
        pruneClips(keeping: clip.filename, previous: previous?.filename)
    }

    private func activateCachedClip(_ filename: String) throws -> Bool {
        let sidecar = cachedMetadata(for: filename, in: entry)
        guard let data = try? Data(contentsOf: sidecar),
              var clip = try? JSONDecoder().decode(Clip.self, from: data),
              clip.filename == filename, clip.id == Self.choiceID, !clip.isPreview,
              FileManager.default.fileExists(atPath: entry.appending(path: filename).path)
        else { return false }
        let previous = try currentMetadata()
        preserveCachedClip(previous)
        clip.name = Self.choiceName
        clip.dateAdded = Date()
        let updated = try JSONEncoder().encode(clip)
        try updated.write(to: metadata, options: .atomic)
        try? updated.write(to: sidecar, options: .atomic)
        try refreshExtension()
        pruneClips(keeping: filename, previous: previous?.filename)
        return true
    }

    private func refreshExtension() throws {
        let files = FileManager.default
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
    }

    private func pruneClips(keeping current: String, previous: String?) {
        let files = FileManager.default
        guard let urls = try? files.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil) else { return }
        let movies = urls.filter { $0.pathExtension == "mp4" }
        let completed = movies.compactMap { url -> Clip? in
            let sidecar = cachedMetadata(for: url.lastPathComponent, in: entry)
            guard let data = try? Data(contentsOf: sidecar),
                  let clip = try? JSONDecoder().decode(Clip.self, from: data), clip.filename == url.lastPathComponent
            else { return nil }
            return clip
        }
        let recent = Set(completed.sorted { $0.dateAdded > $1.dateAdded }.prefix(3).map(\.filename))
        for url in movies where url.lastPathComponent != current && url.lastPathComponent != previous
            && !recent.contains(url.lastPathComponent) {
            try? files.removeItem(at: url)
            try? files.removeItem(at: cachedMetadata(for: url.lastPathComponent, in: entry))
        }
    }

    private func cachedMetadata(for filename: String, in directory: URL) -> URL {
        directory.appending(path: filename + ".json", directoryHint: .notDirectory)
    }

    private func preserveCachedClip(_ clip: Clip?) {
        guard let clip, !clip.isPreview, let data = try? JSONEncoder().encode(clip) else { return }
        let sidecar = cachedMetadata(for: clip.filename, in: entry)
        if !FileManager.default.fileExists(atPath: sidecar.path) {
            try? data.write(to: sidecar, options: .atomic)
        }
    }

    private func writeClip(_ video: LockScreenRecording.Movie, clip: Clip, in directory: URL) throws {
        try video.data.write(to: directory.appending(path: clip.filename), options: .atomic)
        let data = try JSONEncoder().encode(clip)
        try data.write(to: directory.appending(path: "metadata.json"), options: .atomic)
        if !clip.isPreview {
            try? data.write(to: cachedMetadata(for: clip.filename, in: directory), options: .atomic)
        }
    }
}
