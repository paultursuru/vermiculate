import CoreGraphics
import Foundation

/// Une encre en ton direct pour le motif : elle n'existe que dans le PDF.
public struct SpotInk: Codable, Equatable, Sendable {
    /// Nom lu par l'imprimeur, par exemple « Blanc de soutien ».
    public var name: String
    /// Couleur d'aperçu, `#RRGGBB`. Elle ne change pas l'encre.
    public var color: String
    /// L'encre s'ajoute à ce qu'elle recouvre au lieu de le remplacer.
    public var overprint: Bool

    public init(name: String, color: String, overprint: Bool = false) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.color = color
        self.overprint = overprint
    }

    /// Ces noms désignent les encres quadri, ou toutes les encres, ou aucune.
    private static let reserved = ["all", "none", "cyan", "magenta", "yellow", "black"]

    /// Ce qui empêche d'utiliser ce nom, s'il y a lieu.
    public var problem: String? {
        if name.isEmpty { return "Ton direct : donne un nom à l'encre." }
        if name.utf8.count > 100 { return "Ton direct : le nom de l'encre est trop long." }
        if name.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) {
            return "Ton direct : le nom de l'encre contient un caractère invisible."
        }
        if Self.reserved.contains(name.lowercased()) {
            return "Ton direct : « \(name) » est réservé par le format PDF, choisis un autre nom."
        }
        return nil
    }

    /// Rouge, vert et bleu de 0 à 1 ; noir si la couleur est illisible.
    public var rgb: [Double] {
        let digits = color.hasPrefix("#") ? String(color.dropFirst()) : color
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return [0, 0, 0] }
        return [16, 8, 0].map { Double((value >> $0) & 0xFF) / 255 }
    }

    /// La même couleur en quadri, pour les logiciels qui n'ont pas l'encre.
    var cmyk: [Double] {
        let color = CGColor(srgbRed: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1)
        guard let space = CGColorSpace(name: CGColorSpace.genericCMYK),
              let converted = color.converted(to: space, intent: .relativeColorimetric, options: nil),
              let parts = converted.components, parts.count >= 4 else { return [0, 0, 0, 1] }
        return parts.prefix(4).map { min(max(Double($0), 0), 1) }
    }
}
