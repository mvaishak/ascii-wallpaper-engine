import SwiftUI

struct AppearanceSettings: View {
    @Bindable var controller: WallpaperController

    private let groups = [
        ("shaders", "Shaders"), ("atmospheric", "Atmospheric"),
        ("editorial", "Editorial"), ("simulation", "Simulation")
    ]

    var body: some View {
        Form {
            Section("Background") {
                Picker("Preset", selection: Binding(
                    get: { controller.settings.menuPreset ?? controller.settings.preset },
                    set: controller.usePreset
                )) {
                    ForEach(groups, id: \.0) { id, name in
                        Section(name) {
                            ForEach(controller.catalog.presets.filter { $0.group == id }) { preset in
                                Text(preset.name).tag(preset.id)
                            }
                        }
                    }
                }
                if let preset = controller.catalog.presets.first(where: { $0.id == controller.settings.preset }) {
                    Text(preset.description)
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
                picker("Finish", items: controller.catalog.finishes, selection: $controller.settings.finish)
                picker("Render style", items: controller.catalog.renderStyles, selection: $controller.settings.renderStyle)
                picker("Characters", items: controller.catalog.charsets, selection: $controller.settings.charset)
                picker("Palette", items: controller.catalog.palettes, selection: $controller.settings.palette)
                TextField("Ink", text: Binding(
                    get: { controller.settings.ink ?? "" },
                    set: { controller.settings.ink = $0.isEmpty ? nil : $0 }
                ), prompt: Text("#a4efff"))
                .disabled(controller.settings.palette != nil)
                .help("Enter a CSS color. Leave blank to use the preset’s ink.")
            }
            Section("Motion and density") {
                slider("Speed", value: $controller.settings.speed, range: 0...5, step: 0.05, unit: "×")
                slider("Character size", value: $controller.settings.cellSize, range: 6...28, step: 1, unit: " px")
                slider("Opacity", value: $controller.settings.opacity, range: 0...1, step: 0.05, unit: "%")
            }
        }
        .formStyle(.grouped)
        .disabled(controller.settings.customJSON != nil)
        .safeAreaInset(edge: .top, spacing: 0) {
            if controller.settings.customJSON != nil {
                Text("Custom JSON is active. Clear it in the Custom tab to use these controls.")
                    .font(.callout)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
    }

    private func picker(_ label: String, items: [Catalog.Choice], selection: Binding<String?>) -> some View {
        Picker(label, selection: selection) {
            Text("Preset default").tag(nil as String?)
            Divider()
            ForEach(items) { item in
                Text(item.name).tag(Optional(item.id))
            }
        }
    }

    private func slider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>,
                        step: Double, unit: String) -> some View {
        let formatted = unit == "%"
            ? value.wrappedValue.formatted(.percent.precision(.fractionLength(0)))
            : value.wrappedValue.formatted(.number.precision(.fractionLength(0...2))) + unit
        return LabeledContent {
            Slider(value: value, in: range, step: step) { Text(label) }
                .accessibilityValue(Text(formatted))
            Text(formatted)
                .monospacedDigit()
                .frame(minWidth: 45, alignment: .trailing)
                .accessibilityHidden(true)
        } label: {
            Text(label)
        }
    }
}
