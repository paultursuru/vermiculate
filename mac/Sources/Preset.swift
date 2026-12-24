import Foundation
import VermiculateCore

/// Un style : les réglages qui définissent l'allure d'un motif, sans le code du motif.
struct Preset: Codable, Identifiable, Equatable, Sendable {
    var name: String
    var spacing: Double
    var black: Double
    var tileable: Bool
    var inverted = false
    var whiteBackground = false
    var format = "svg"
    var dpi = 300
    /// Format de papier (`PaperSize.rawValue`) ; absent, le format courant est conservé.
    var paper: String?
    /// Fond perdu en mm ; absent, il est conservé.
    var bleed: String?
    /// Dégradé d'épaisseur à partir de `black` ; absent, l'épaisseur est uniforme.
    var gradient: ThicknessGradient?

    var id: String { name }

    static let builtIn: [Preset] = [
        Preset(name: "Fine", spacing: 3.5, black: 0.42, tileable: false),
        Preset(name: "Bold", spacing: 12, black: 0.58, tileable: false),
        Preset(name: "Labyrinth", spacing: 4.5, black: 0.5, tileable: false),
        Preset(name: "Quiet", spacing: 8, black: 0.38, tileable: false),
        Preset(name: "Tile", spacing: 6, black: 0.5, tileable: true),
        Preset(name: "A2 poster", spacing: 6, black: 0.5, tileable: false, format: "pdf",
               paper: PaperSize.a2.rawValue, bleed: "3"),
    ]
}
