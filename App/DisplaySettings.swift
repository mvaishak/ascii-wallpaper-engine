import SwiftUI

struct DisplaySettings: View {
    let controller: WallpaperController

    var body: some View {
        Picker("Show wallpaper on", selection: Binding(
            get: { controller.settings.targetMode },
            set: controller.setDisplayMode
        )) {
            ForEach(WallpaperDisplay.Mode.allCases) { mode in
                Text(mode.title).tag(mode)
            }
        }

        if controller.settings.targetMode == .selected {
            ForEach(controller.displays) { display in
                Toggle(display.isPrimary ? "\(display.name) (Main)" : display.name, isOn: Binding(
                    get: { controller.settings.selectedDisplayIDs?.contains(display.id) == true },
                    set: { controller.setDisplay(display.id, selected: $0) }
                ))
            }
            if !controller.displays.contains(where: {
                controller.settings.selectedDisplayIDs?.contains($0.id) == true
            }) {
                Text("Select a connected display to show the wallpaper.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
