import SwiftUI

struct PlaybackSettings: View {
    @Bindable var controller: WallpaperController
    @State private var settingLockScreen = false
    @State private var lockScreenError: String?

    var body: some View {
        Form {
            Section("Desktop") {
                LoginItemSettings(loginItem: controller.loginItem)
                Toggle("Live wallpaper", isOn: $controller.settings.enabled)
                Toggle("Pause animation", isOn: $controller.settings.paused)
                    .disabled(!controller.settings.enabled)
                Toggle("Respond to pointer", isOn: $controller.settings.pointerResponse)
                    .help("Move the pointer over the desktop to interact with the current preset.")
                Button("Send a Pulse", action: controller.pulse)
                    .disabled(!controller.settings.enabled || controller.settings.paused)
            }
            Section("Lock Screen") {
                if AnimatedLockScreen.isAvailable {
                    Toggle("Follow preset with animation", isOn: Binding(
                        get: { controller.settings.animateLockScreen == true },
                        set: { controller.settings.animateLockScreen = $0 }
                    ))
                    if controller.settings.animateLockScreen == true {
                        if let status = controller.animatedLockScreen.status {
                            Text(status)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        if controller.animatedLockScreen.hasVideo {
                            Button("Open macOS Wallpaper Settings", action: controller.animatedLockScreen.openSystemSettings)
                            Text("Choose “Follow ASCII Wallpaper Engine” and turn on “Show on all Spaces” once. The animation follows your preset without pointer effects.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Button("Set Still Wallpaper", action: setLockScreenWallpaper)
                    .disabled(!controller.settings.enabled || settingLockScreen)
                    .help("Use a still frame as the macOS wallpaper on all connected displays.")
                if let lockScreenError {
                    Text(lockScreenError)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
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

    private func setLockScreenWallpaper() {
        settingLockScreen = true
        lockScreenError = nil
        Task {
            defer { settingLockScreen = false }
            do {
                try await controller.setLockScreenWallpaper()
            } catch {
                lockScreenError = error.localizedDescription
            }
        }
    }
}
