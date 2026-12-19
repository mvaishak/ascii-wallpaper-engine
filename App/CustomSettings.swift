import SwiftUI

struct CustomSettings: View {
    let controller: WallpaperController
    @State private var draft: String
    @State private var error: String?

    init(controller: WallpaperController) {
        self.controller = controller
        _draft = State(initialValue: controller.settings.customJSON ?? """
            {
              "preset": "shaderTopo",
              "finish": "ascii",
              "palette": "cyanotype",
              "charset": "braille",
              "cellSize": 14,
              "speed": 0.75
            }
            """)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Asciify JSON settings")
                .font(.headline)
            Text("Paste JSON config from the Asciify gallery or set your own colors, glyphs and motion.")
                .foregroundStyle(.secondary)
            TextEditor(text: $draft)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.background, in: .rect(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7).strokeBorder(.separator)
                }
                .accessibilityLabel("Asciify JSON settings")
            if let error {
                Text(error).foregroundStyle(.red)
            }
            HStack {
                Link("Asciify Gallery", destination: URL(string: "https://asciify.org/backgrounds")!)
                Spacer()
                Button("Clear Custom Settings", action: clear)
                    .disabled(controller.settings.customJSON == nil)
                Button("Apply JSON", action: apply)
            }
        }
        .padding(20)
    }

    private func apply() {
        do {
            try controller.applyCustomJSON(draft)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func clear() {
        controller.settings.customJSON = nil
        error = nil
    }
}
