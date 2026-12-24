import Foundation

/// Une épaisseur qui varie dans la page : de `black`, l'épaisseur du motif, à `end`.
public struct ThicknessGradient: Codable, Equatable, Sendable {
    public enum Shape: String, Codable, Sendable {
        /// D'un bord à l'autre de la page, selon `angle`.
        case linear
        /// Du centre choisi au coin de la page le plus éloigné.
        case radial
    }

    public var shape: Shape
    /// Part de noir à l'arrivée, dans `Vermiculate.blackRange`.
    public var end: Double
    /// Direction en degrés, comme dans Illustrator : 0 vers la droite, 90 vers le haut, -90 vers le bas.
    public var angle: Double
    /// Centre du dégradé radial, en fraction de la largeur et de la hauteur, depuis le coin haut gauche.
    public var centerX: Double
    public var centerY: Double

    public init(shape: Shape, end: Double, angle: Double = -90, centerX: Double = 0.5, centerY: Double = 0.5) {
        func rounded(_ value: Double) -> Double { (value * 10_000).rounded() / 10_000 }
        self.shape = shape
        self.end = rounded(end)
        self.angle = rounded(angle)
        self.centerX = rounded(centerX)
        self.centerY = rounded(centerY)
    }

    /// Avancement du dégradé, de 0 à 1, en un point donné en mm depuis le coin haut gauche de la page finale.
    /// Dans le fond perdu, il prolonge celui de la page sans dépasser ses deux valeurs.
    func progress(width: Double, height: Double) -> (_ x: Double, _ y: Double) -> Double {
        switch shape {
        case .linear:
            // L'axe y de la page descend.
            let dx = cos(angle * .pi / 180), dy = -sin(angle * .pi / 180)
            let length = width * abs(dx) + height * abs(dy)
            return { x, y in min(max(0.5 + ((x - width / 2) * dx + (y - height / 2) * dy) / length, 0), 1) }
        case .radial:
            let cx = centerX * width, cy = centerY * height
            let radius = hypot(max(cx, width - cx), max(cy, height - cy))
            return { x, y in min(hypot(x - cx, y - cy) / radius, 1) }
        }
    }
}
