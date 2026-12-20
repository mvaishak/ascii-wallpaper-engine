import AppKit
import SwiftUI

struct SettingsView: View {
    let controller: WallpaperController

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                AppearanceSettings(controller: controller)
                    .tabItem { Label("Appearance", systemImage: "text.below.photo") }
                PlaybackSettings(controller: controller)
                    .tabItem { Label("Playback", systemImage: "play.circle") }
                CustomSettings(controller: controller)
                    .tabItem { Label("Custom", systemImage: "curlybraces") }
            }
            if let notice = controller.notice {
                Label(notice, systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.quaternary.opacity(0.3))
            }
            HStack {
                Spacer()
                Button("Quit", action: { NSApp.terminate(nil) })
                    .keyboardShortcut("q")
            }
            .padding(10)
        }
        .frame(minWidth: 470, minHeight: 490)
    }
}
