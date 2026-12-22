import AppKit
import SwiftUI

struct SettingsView: View {
    let controller: WallpaperController
    private static let repository = URL(string: "https://github.com/mvaishak/mono")!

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
            VStack(alignment: .leading, spacing: 8) {
                if controller.settings.animateLockScreen == true, let status = controller.animatedLockScreen.status {
                    HStack {
                        lockScreenStatus(status)
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Made by mvaishak")
                        .foregroundStyle(.secondary)
                    Link("GitHub", destination: Self.repository)
                        .accessibilityLabel("View the Mono repository on GitHub")
                    Spacer()
                    Button("Quit", action: { NSApp.terminate(nil) })
                        .keyboardShortcut("q")
                }
                .font(.callout)
            }
            .padding(10)
        }
        .frame(minWidth: 470, minHeight: 490)
    }

    @ViewBuilder
    private func lockScreenStatus(_ status: AnimatedLockScreen.Status) -> some View {
        switch status {
        case .preparing:
            ProgressView()
                .controlSize(.small)
            Text("Preparing Lock Screen preview…")
        case .rendering(let progress, let hasPreview):
            VStack(alignment: .leading, spacing: 4) {
                if progress >= 1 {
                    Text("Finishing Lock Screen loop…")
                } else {
                    Text(hasPreview ? "Lock Screen preview ready · Rendering full loop"
                                    : "Rendering Lock Screen loop…")
                }
                ProgressView(value: progress)
                    .accessibilityLabel("Lock Screen loop progress")
            }
        case .ready:
            Label("Lock Screen loop ready", systemImage: "checkmark.circle")
        case .failed(let error):
            Label("Couldn’t update the Lock Screen", systemImage: "exclamationmark.circle")
                .help(error)
                .accessibilityHint(error)
        }
    }
}
