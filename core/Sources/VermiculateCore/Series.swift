import Foundation

/// Ce qui change d'un motif à l'autre dans une série.
public enum SeriesMode: String, CaseIterable, Identifiable, Sendable {
    /// Mêmes réglages, une graine différente par motif.
    case seeds
    /// Même graine, de peu à beaucoup de noir, sans dégradé.
    case black
    /// Même graine, du serré au large.
    case spacing
    /// Des tuiles répétables de mêmes dimensions, une graine différente par tuile.
    case tiles

    public var id: String { rawValue }
}

public enum Series {
    /// Plus étroit que `Vermiculate.blackRange` : les traits y restent entiers.
    public static let blackRange = 0.35...0.65
    public static let spacingRange = 3.0...15.0

    /// Les recettes d'une série autour du motif de départ, qui reste le premier de la liste
    /// (sauf en mode `black` ou `spacing`, où le réglage varie dès le premier). Le résultat ne dépend que
    /// de ses arguments : la même série se refait à l'identique.
    public static func recipes(from base: VermiculateRecipe, mode: SeriesMode, count: Int) -> [VermiculateRecipe] {
        let count = max(count, 1)
        var recipes = [VermiculateRecipe]()
        for index in 0..<count {
            var recipe = base
            let fraction = count > 1 ? Double(index) / Double(count - 1) : 0.5
            switch mode {
            case .seeds:
                recipe.seed = seed(after: base.seed, index: index)
            case .tiles:
                recipe.seed = seed(after: base.seed, index: index)
                recipe.tileable = true
                recipe.bleed = 0
                recipe.gradient = nil
            case .black:
                recipe.gradient = nil
                recipe.black = rounded(blackRange.lowerBound + (blackRange.upperBound - blackRange.lowerBound) * fraction, to: 0.01)
            case .spacing:
                // Autour de l'espacement de départ : de moitié moins à deux fois plus, dans les limites de l'app.
                let low = max(spacingRange.lowerBound, base.spacing / 2)
                let high = min(spacingRange.upperBound, base.spacing * 2)
                recipe.spacing = rounded(low + (max(high, low) - low) * fraction, to: 0.1)
            }
            recipes.append(recipe)
        }
        return recipes
    }

    /// Graine du motif `index` : la graine de départ pour 0, puis une suite reproductible.
    static func seed(after seed: UInt64, index: Int) -> UInt64 {
        guard index > 0 else { return seed }
        var z = seed &+ UInt64(index) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    private static func rounded(_ value: Double, to step: Double) -> Double {
        ((value / step).rounded() * step * 1000).rounded() / 1000
    }
}

extension VermiculateRecipe {
    /// Le noir en pour cent, ou les deux valeurs du dégradé.
    private func percents(_ separator: String) -> String {
        ([black] + (gradient.map { [$0.end] } ?? [])).map { "\(Int(($0 * 100).rounded()))" }.joined(separator: separator)
    }

    /// Le noir, à lire dans une légende : « 50 % » ou « 50 → 35 % ».
    public var blackText: String { percents(" → ") + " %" }

    /// Nom de fichier sans extension : dimensions, espacement, noir et graine complète,
    /// précédés du rang dans la série.
    public func fileStem(series index: Int? = nil) -> String {
        func number(_ value: Double) -> String { String(format: "%g", value) }
        let rank = index.map { String(format: "serie_%02d_", $0) } ?? ""
        return "vermiculate_\(rank)\(number(width))x\(number(height))mm_\(number(spacing))mm_\(percents("-"))_\(seed)"
            + (tileable ? "_tuile" : "") + (inverted ? "_inverse" : "")
    }
}
