import SwiftUI

struct PlaybackSettings: View {
    @Bindable var controller: WallpaperController

    var body: some View {
        Form {
            Section("Desktop") {
                LoginItemSettings(loginItem: controller.loginItem)
                Toggle("Live wallpaper", isOn: $controller.settings.enabled)
                Toggle("Pause animation", isOn: $controller.settings.paused)
                    .disabled(!controller.settings.enabled)
                Toggle("Respond to pointer", isOn: $controller.settings.pointerResponse)
                    .help("Move the pointer over the desktop to interact with the current preset.")
            }
            Section("Displays") {
                DisplaySettings(controller: controller)
            }
            Section("Performance") {
                Picker("Frame limit", selection: $controller.settings.fps) {
                    Text("12 FPS").tag(12)
                    Text("24 FPS").tag(24)
                    Text("30 FPS").tag(30)
                    Text("60 FPS").tag(60)
                }
                Picker("Render resolution", selection: Binding(
                    get: { controller.settings.targetResolution },
                    set: { controller.settings.renderResolution = $0 }
                )) {
                    ForEach(RenderResolution.allCases) { resolution in
                        Text(resolution.title).tag(resolution)
                    }
                }
                Toggle("Allow CPU canvas fallback", isOn: $controller.settings.cpuFallback)
            }
            Text("Low Power Mode uses Economy resolution at your selected frame limit. macOS Reduce Motion holds a still frame.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}
