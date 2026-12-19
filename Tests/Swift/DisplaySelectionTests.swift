import Testing
@testable import AsciifyWallpaper

struct DisplaySelectionTests {
    private let external = WallpaperDisplay(id: "external", name: "External", isPrimary: true)
    private let laptop = WallpaperDisplay(id: "laptop", name: "Built-In", isPrimary: false)
    private let laptopAlone = WallpaperDisplay(id: "laptop", name: "Built-In", isPrimary: true)

    @Test func mainDisplayFollowsTopologyChanges() {
        let settings = WallpaperSettings()
        #expect(settings.targetDisplayIDs(in: [external, laptop]) == ["external"])
        #expect(settings.targetDisplayIDs(in: [laptopAlone]) == ["laptop"])
    }

    @Test func allDisplaysFollowsDisconnectAndReconnect() {
        var settings = WallpaperSettings()
        settings.displayMode = .all
        #expect(settings.targetDisplayIDs(in: [external, laptop]) == ["external", "laptop"])
        #expect(settings.targetDisplayIDs(in: [laptopAlone]) == ["laptop"])
        #expect(settings.targetDisplayIDs(in: []) == [])
    }

    @Test func selectedDisplayIsRememberedAcrossDisconnect() {
        var settings = WallpaperSettings()
        settings.displayMode = .selected
        settings.selectedDisplayIDs = ["external"]
        #expect(settings.targetDisplayIDs(in: [external, laptop]) == ["external"])
        #expect(settings.targetDisplayIDs(in: [laptopAlone]) == [])
        #expect(settings.targetDisplayIDs(in: [external, laptop]) == ["external"])
        #expect(settings.selectedDisplayIDs == ["external"])
    }
}
