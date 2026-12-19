enum RenderResolution: String, Codable, CaseIterable, Identifiable {
    case economy, efficient, standard, retina

    var id: Self { self }

    var title: String {
        switch self {
        case .economy: "Economy"
        case .efficient: "Efficient"
        case .standard: "Standard"
        case .retina: "Retina"
        }
    }
}
