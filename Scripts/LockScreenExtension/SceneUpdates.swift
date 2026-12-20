import Darwin
import Foundation
import os

/// Reopens the movie after the app publishes a new revision of the same wallpaper choice.
enum SceneUpdates {
    private static let entry = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Documents/videos/F0CA3EDA-162D-40A6-83B3-7D5C91A79D4B", directoryHint: .isDirectory)
    private static let lastPublished = OSAllocatedUnfairLock<Data?>(initialState: nil)
    @MainActor private static var watcher: (any DispatchSourceFileSystemObject)?

    @MainActor
    static func watch() {
        guard watcher == nil else { return }
        let descriptor = open(entry.path, O_EVTONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .main
        )
        source.setEventHandler(handler: refresh)
        source.setCancelHandler { close(descriptor) }
        watcher = source
        source.resume()
    }

    static func refresh() {
        let library = VideoLibrary.shared
        let movie: URL? = lastPublished.withLock { previous in
            guard let data = try? Data(contentsOf: entry.appending(path: "metadata.json")),
                  data != previous else { return nil }
            library.scan()
            guard let video = library.entries.first else { return nil }
            previous = data
            return library.videoURL(for: video)
        }
        guard let movie else { return }
        WallpaperState.shared.forEachRenderer { $0.switchVideo(to: movie) }
        extensionLog("[Extension] Using ASCII scene \(movie.lastPathComponent)")
    }
}
