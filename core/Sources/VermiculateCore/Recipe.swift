import Foundation

/// Tout ce qu'il faut pour redessiner un motif à l'identique : les réglages et la graine complète.
public struct VermiculateRecipe: Codable, Equatable, Sendable {
    public var width: Double
    public var height: Double
    public var spacing: Double
    public var black: Double
    public var seed: UInt64
    public var bleed: Double
    public var tileable: Bool
    public var inverted: Bool

    public init(width: Double, height: Double, spacing: Double, black: Double, seed: UInt64,
                bleed: Double = 0, tileable: Bool = false, inverted: Bool = false) {
        self.width = width
        self.height = height
        self.spacing = spacing
        self.black = black
        self.seed = seed
        self.bleed = bleed
        self.tileable = tileable
        self.inverted = inverted
    }

    public init(settings: VermiculateSettings, inverted: Bool = false) {
        // Les curseurs laissent parfois des décimales parasites : on arrondit pour lire la recette.
        func rounded(_ value: Double) -> Double { (value * 10_000).rounded() / 10_000 }
        self.init(width: rounded(settings.width), height: rounded(settings.height),
                  spacing: rounded(settings.spacing), black: rounded(settings.black), seed: settings.seed,
                  bleed: settings.tileable ? 0 : rounded(settings.bleed), tileable: settings.tileable,
                  inverted: inverted)
    }

    public var settings: VermiculateSettings {
        VermiculateSettings(width: width, height: height, spacing: spacing, black: black, seed: seed,
                            bleed: bleed, tileable: tileable)
    }

    // MARK: Texte

    private enum Key: String, CodingKey {
        case format, version, width, height, spacing, black, seed, bleed, tileable, inverted
    }

    /// La graine est écrite en texte : un entier de 64 bits dépasse ce que lisent la plupart des outils JSON.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode("vermiculate-recipe", forKey: .format)
        try container.encode(1, forKey: .version)
        try container.encode(width, forKey: .width)
        try container.encode(height, forKey: .height)
        try container.encode(spacing, forKey: .spacing)
        try container.encode(black, forKey: .black)
        try container.encode(String(seed), forKey: .seed)
        try container.encode(bleed, forKey: .bleed)
        try container.encode(tileable, forKey: .tileable)
        try container.encode(inverted, forKey: .inverted)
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
                  inverted: try container.decodeIfPresent(Bool.self, forKey: .inverted) ?? false)
    }

    /// JSON lisible (`pretty`) ou sur une ligne, pour être glissé dans un fichier.
    public func json(pretty: Bool = true) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return String(decoding: (try? encoder.encode(self)) ?? Data(), as: UTF8.self)
    }

    public init(json: String) throws {
        self = try JSONDecoder().decode(VermiculateRecipe.self, from: Data(json.utf8))
    }
}
