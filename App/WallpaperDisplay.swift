import AppKit

struct WallpaperDisplay: Identifiable, Equatable {
    enum Mode: String, Codable, CaseIterable, Identifiable {
        case primary, selected, all

        var id: Self { self }

        var title: String {
            switch self {
            case .primary: "Main Display"
            case .selected: "Selected Displays"
            case .all: "All Displays"
            }
        }
    }

    let id: String
    let name: String
    let isPrimary: Bool

}

extension WallpaperDisplay {
    init(id: CGDirectDisplayID, screen: NSScreen, isPrimary: Bool) {
        if let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() {
            self.id = CFUUIDCreateString(nil, uuid) as String
        } else {
            self.id = String(id)
        }
        name = screen.localizedName
        self.isPrimary = isPrimary
    }
}
