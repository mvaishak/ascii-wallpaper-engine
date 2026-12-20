import AppKit
import CryptoKit

@MainActor
enum LockScreenWallpaper {
    static func apply(_ image: NSImage, to screens: [NSScreen]) throws {
        let url = try save(image)
        let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
        ]
        var failures: [String] = []
        for screen in screens {
            do {
                try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: options)
            } catch {
                failures.append("\(screen.localizedName): \(error.localizedDescription)")
            }
        }
        if !failures.isEmpty {
            throw ApplyError(failures: failures)
        }
    }

    private struct ApplyError: LocalizedError {
        let failures: [String]

        var errorDescription: String? { failures.joined(separator: "\n") }
    }

    static func save(_ image: NSImage, in directory: URL = .applicationSupportDirectory
        .appending(path: "ASCII Wallpaper Engine/Lock Screen", directoryHint: .isDirectory)) throws -> URL {
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let data = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        // Each distinct image gets a stable URL. macOS caches wallpaper by path and can
        // keep older selections in other Spaces, so leave those files available.
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let url = directory.appending(path: "\(digest).png", directoryHint: .notDirectory)
        let files = FileManager.default
        if !files.fileExists(atPath: url.path) {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        }
        return url
    }
}
