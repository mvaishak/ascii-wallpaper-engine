import Foundation

struct WallpaperSettings: Codable, Equatable {
    var preset = "shaderArcs"
    var finish: String?
    var palette: String?
    var charset: String?
    var renderStyle: String?
    var ink: String?
    var speed = 1.0
    var cellSize = 12.0
    var opacity = 1.0
    var fps = 12
    var pointerResponse = false
    var retina: Bool?
    var renderResolution: RenderResolution?
    var cpuFallback = false
    var allDisplays: Bool?
    var displayMode: WallpaperDisplay.Mode?
    var selectedDisplayIDs: Set<String>?
    var paused = false
    var enabled = true
    var customJSON: String?
    var reducedMotion = false
    var animateLockScreen: Bool?

    var targetResolution: RenderResolution {
        renderResolution ?? (retina == true ? .retina : .efficient)
    }

    var targetMode: WallpaperDisplay.Mode {
        displayMode ?? (allDisplays == true ? .all : .primary)
    }

    var menuPreset: String? {
        customJSON == nil ? preset : nil
    }

    func targetDisplayIDs(in displays: [WallpaperDisplay]) -> Set<String> {
        switch targetMode {
        case .primary: Set(displays.filter(\.isPrimary).map(\.id))
        case .selected: Set(displays.map(\.id)).intersection(selectedDisplayIDs ?? [])
        case .all: Set(displays.map(\.id))
        }
    }

    private static let storageKey = "wallpaperSettings.v1"

    static func load(from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: storageKey),
              let settings = try? JSONDecoder().decode(Self.self, from: data) else {
            return Self()
        }
        return settings
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}
