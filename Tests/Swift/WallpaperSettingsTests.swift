import Foundation
import Testing
@testable import AsciifyWallpaper

struct WallpaperSettingsTests {
    @Test func settingsRoundTrip() throws {
        let id = "local.asciify.tests.\(UUID())"
        let store = try #require(UserDefaults(suiteName: id))
        defer { store.removePersistentDomain(forName: id) }
        var settings = WallpaperSettings()
        settings.preset = "cascade"
        settings.fps = 60
        settings.renderResolution = .economy
        settings.displayMode = .selected
        settings.selectedDisplayIDs = ["external"]
        settings.pointerResponse = true
        settings.customJSON = #"{"preset":"swell","charset":"blocks"}"#
        settings.save(to: store)

        #expect(WallpaperSettings.load(from: store) == settings)
        #expect(settings.menuPreset == nil)
        settings.customJSON = nil
        #expect(settings.menuPreset == "cascade")
    }

    @Test func missingAndCorruptPreferencesFallBackToDefaults() throws {
        let id = "local.asciify.tests.\(UUID())"
        let store = try #require(UserDefaults(suiteName: id))
        defer { store.removePersistentDomain(forName: id) }
        #expect(WallpaperSettings.load(from: store) == WallpaperSettings())
        store.set(Data("broken".utf8), forKey: "wallpaperSettings.v1")
        #expect(WallpaperSettings.load(from: store) == WallpaperSettings())
    }

    @Test func legacyDisplayAndResolutionFlagsStillWork() throws {
        let json = """
        {
          "preset":"swell","speed":1,"cellSize":12,"opacity":1,"fps":24,
          "pointerResponse":false,"retina":true,"cpuFallback":false,"allDisplays":true,
          "paused":false,"enabled":true,"reducedMotion":false
        }
        """
        var settings = try JSONDecoder().decode(WallpaperSettings.self, from: Data(json.utf8))
        #expect(settings.targetMode == .all)
        #expect(settings.targetResolution == .retina)
        settings.displayMode = .primary
        settings.renderResolution = .economy
        #expect(settings.targetMode == .primary)
        #expect(settings.targetResolution == .economy)
    }
}
