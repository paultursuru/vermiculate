import Foundation

public enum VermiculateError: LocalizedError, Equatable {
    case unknownVersion(Int)

    public var errorDescription: String? {
        switch self {
        case .unknownVersion(let version):
            return "ces réglages utilisent la version \(version) du calcul, inconnue ici. Mets Vermiculate à jour pour les ouvrir."
        }
    }
}

/// Tout ce qu'il faut pour redessiner un motif à l'identique : les réglages et la graine complète.
public struct VermiculateRecipe: Codable, Equatable, Sendable {
    /// Version du calcul, à augmenter quand un même code ne donne plus le même dessin.
    public static let engineVersion = 3

    public var width: Double
    public var height: Double
    public var spacing: Double
    public var black: Double
    public var seed: UInt64
    public var bleed: Double
    public var tileable: Bool
    public var inverted: Bool
    /// Ton direct du PDF ; absent, le motif est en noir. Ne change pas le dessin.
    public var ink: SpotInk?
    /// Traits de coupe autour de la page du PDF.
    public var cropMarks: Bool
    /// Dégradé d'épaisseur, à partir de `black` ; absent, l'épaisseur est uniforme.
    public var gradient: ThicknessGradient?

    public init(width: Double, height: Double, spacing: Double, black: Double, seed: UInt64,
                bleed: Double = 0, tileable: Bool = false, inverted: Bool = false, ink: SpotInk? = nil,
                cropMarks: Bool = false, gradient: ThicknessGradient? = nil) {
        self.width = width
        self.height = height
        self.spacing = spacing
        self.black = black
        self.seed = seed
        self.bleed = bleed
        self.tileable = tileable
        self.inverted = inverted
        self.ink = ink
        self.cropMarks = cropMarks
        // Il casserait le raccord d'une tuile.
        self.gradient = tileable ? nil : gradient
    }

    public init(settings: VermiculateSettings, inverted: Bool = false, ink: SpotInk? = nil,
                cropMarks: Bool = false, gradient: ThicknessGradient? = nil) {
        // Les curseurs laissent parfois des décimales parasites : on arrondit pour lire la recette.
        func rounded(_ value: Double) -> Double { (value * 10_000).rounded() / 10_000 }
        self.init(width: rounded(settings.width), height: rounded(settings.height),
                  spacing: rounded(settings.spacing), black: rounded(settings.black), seed: settings.seed,
                  bleed: settings.tileable ? 0 : rounded(settings.bleed), tileable: settings.tileable,
                  inverted: inverted, ink: ink, cropMarks: cropMarks, gradient: gradient)
    }

    public var settings: VermiculateSettings {
        VermiculateSettings(width: width, height: height, spacing: spacing, black: black, seed: seed,
                            bleed: bleed, tileable: tileable)
    }

    // MARK: Texte

    private enum Key: String, CodingKey {
        case format, version, width, height, spacing, black, seed, bleed, tileable, inverted, ink, cropMarks, gradient
    }

    /// La graine est écrite en texte : un entier de 64 bits dépasse ce que lisent la plupart des outils JSON.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode("vermiculate-recipe", forKey: .format)
        try container.encode(Self.engineVersion, forKey: .version)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
        try container.encode(spacing, forKey: .spacing)
        try container.encode(black, forKey: .black)
        try container.encode(String(seed), forKey: .seed)
        try container.encode(bleed, forKey: .bleed)
        try container.encode(tileable, forKey: .tileable)
        try container.encode(inverted, forKey: .inverted)
        try container.encodeIfPresent(ink, forKey: .ink)
        try container.encode(cropMarks, forKey: .cropMarks)
        try container.encodeIfPresent(gradient, forKey: .gradient)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        if let format = try container.decodeIfPresent(String.self, forKey: .format), format != "vermiculate-recipe" {
            throw DecodingError.dataCorruptedError(forKey: .format, in: container, debugDescription: "Format inconnu")
        }
        let seed: UInt64
        if let text = try? container.decode(String.self, forKey: .seed) {
            guard let value = UInt64(text.trimmingCharacters(in: .whitespaces)) else {
                throw DecodingError.dataCorruptedError(forKey: .seed, in: container, debugDescription: "Graine invalide")
            }
            seed = value
        } else {
            seed = try container.decode(UInt64.self, forKey: .seed)
        }
        self.init(width: try container.decode(Double.self, forKey: .width),
                  height: try container.decode(Double.self, forKey: .height),
                  spacing: try container.decode(Double.self, forKey: .spacing),
                  black: try container.decode(Double.self, forKey: .black),
                  seed: seed,
                  bleed: try container.decodeIfPresent(Double.self, forKey: .bleed) ?? 0,
                  tileable: try container.decodeIfPresent(Bool.self, forKey: .tileable) ?? false,
                  inverted: try container.decodeIfPresent(Bool.self, forKey: .inverted) ?? false,
                  ink: try container.decodeIfPresent(SpotInk.self, forKey: .ink),
                  cropMarks: try container.decodeIfPresent(Bool.self, forKey: .cropMarks) ?? false,
                  gradient: try container.decodeIfPresent(ThicknessGradient.self, forKey: .gradient))
    }

    /// JSON lisible (`pretty`) ou sur une ligne, pour être glissé dans un fichier.
    public func json(pretty: Bool = true) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        let json = String(decoding: (try? encoder.encode(self)) ?? Data(), as: UTF8.self)
        return pretty ? json : Self.embeddable(json)
    }

    /// Le nom d'une encre est libre : dans un fichier, il ne doit ni fermer un commentaire SVG ni sortir de l'ASCII.
    /// Ces caractères n'apparaissent que dans des textes JSON, où `\\u` les remplace.
    private static func embeddable(_ json: String) -> String {
        var result = ""
        for unit in json.replacingOccurrences(of: "--", with: "-\\u002d").utf16 {
            result += unit < 128 ? String(UnicodeScalar(UInt8(unit))) : String(format: "\\u%04x", unit)
        }
        return result
    }

    /// Refuse une version plus récente que celle de l'app. Le simple décodage ne la vérifie pas,
    /// pour qu'un seul motif trop récent ne rende pas illisible tout l'historique.
    public init(json: String) throws {
        // La version est lue d'abord : un format plus récent peut avoir d'autres champs.
        struct Header: Decodable { let version: Int? }
        if let version = try JSONDecoder().decode(Header.self, from: Data(json.utf8)).version,
           !(1...Self.engineVersion).contains(version) {
            throw VermiculateError.unknownVersion(version)
        }
        self = try JSONDecoder().decode(VermiculateRecipe.self, from: Data(json.utf8))
    }
}
