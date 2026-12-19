import Foundation

struct Catalog: Decodable {
    struct Choice: Decodable, Identifiable {
        let id: String
        let name: String
    }

    struct Preset: Decodable, Identifiable {
        let id: String
        let name: String
        let description: String
        let group: String
    }

    let presets: [Preset]
    let finishes: [Choice]
    let palettes: [Choice]
    let charsets: [Choice]
    let renderStyles: [Choice]

    static func load() throws -> Self {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}
