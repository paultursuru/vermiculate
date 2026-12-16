import Foundation

public struct VermiculateSettings: Sendable, Equatable {
    /// Dimensions finales en mm.
    public var width: Double
    public var height: Double
    /// Densité : distance en mm d'un ver noir au suivant.
    public var spacing: Double
    /// Épaisseur : part de noir, de 0,35 à 0,65.
    public var black: Double
    public var seed: UInt64
    /// Débord en mm ajouté tout autour des dimensions finales.
    public var bleed: Double
    /// Tuile répétable : les bords opposés se raccordent. Ignore le débord.
    public var tileable: Bool

    /// Dimensions réellement dessinées, débord compris.
    var drawnBleed: Double { tileable ? 0 : bleed }
    var drawnWidth: Double { width + 2 * drawnBleed }
    var drawnHeight: Double { height + 2 * drawnBleed }

    public init(width: Double = 420, height: Double = 594, spacing: Double = 6,
                black: Double = 0.5, seed: UInt64 = .random(in: .min ... .max),
                bleed: Double = 0, tileable: Bool = false) {
        self.bleed = bleed
        self.tileable = tileable
        self.width = width
        self.height = height
        self.spacing = spacing
        self.black = black
        self.seed = seed
    }
}

public enum VermiculateSegment: Sendable {
    case line(CGPoint)
    case curve(CGPoint, CGPoint, CGPoint)
}

public struct VermiculateShape: Sendable {
    public let start: CGPoint
    public let segments: [VermiculateSegment]

    func offset(by d: Double) -> VermiculateShape {
        if d == 0 { return self }
        func moved(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + d, y: p.y + d) }
        return VermiculateShape(start: moved(start), segments: segments.map {
            switch $0 {
            case .line(let end): return .line(moved(end))
            case .curve(let c1, let c2, let end): return .curve(moved(c1), moved(c2), moved(end))
            }
        })
    }
}

public struct VermiculateResult: Sendable {
    /// Dimensions finales en mm, sans le débord.
    public let width: Double
    public let height: Double
    /// Les formes vont de -bleed à width + bleed.
    public let bleed: Double
    /// Formes fermées, à remplir en règle pair-impair.
    public let shapes: [VermiculateShape]
    public let pointCount: Int
    /// Espacement mesuré sur le motif, en mm.
    public let measuredSpacing: Double
    public var shapeCount: Int { shapes.count }

    public var svg: String { svg(whiteBackground: false) }

    /// `recipe` est glissée dans un commentaire, pour retrouver la graine depuis le fichier.
    public func svg(whiteBackground: Bool, recipe: VermiculateRecipe? = nil) -> String {
        func pair(_ p: CGPoint) -> String { "\(Vermiculate.number(p.x)) \(Vermiculate.number(p.y))" }
        var path = ""
        for shape in shapes {
            path += "M\(pair(shape.start))"
            for segment in shape.segments {
                switch segment {
                case .line(let end): path += "L\(pair(end))"
                case .curve(let c1, let c2, let end): path += "C\(pair(c1)) \(pair(c2)) \(pair(end))"
                }
            }
            path += "Z"
        }
        let w = Vermiculate.number(width), h = Vermiculate.number(height)
        let background = whiteBackground
            ? "<rect x=\"\(Vermiculate.number(-bleed))\" y=\"\(Vermiculate.number(-bleed))\" width=\"\(Vermiculate.number(width + 2 * bleed))\" height=\"\(Vermiculate.number(height + 2 * bleed))\" fill=\"#fff\"/>\n"
            : ""
        let comment = recipe.map { "<!-- vermiculate-recipe \($0.json(pretty: false)) -->\n" } ?? ""
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        \(comment)<svg xmlns="http://www.w3.org/2000/svg" width="\(w)mm" height="\(h)mm" viewBox="0 0 \(w) \(h)">
        \(background)<path fill="#000" fill-rule="evenodd" d="\(path)"/>
        </svg>

        """
    }
}

/// Le dessin calculé une fois ; changer l'épaisseur ne refait que les contours.
public struct VermiculatePattern: Sendable {
    public let settings: VermiculateSettings
    let page: Grid
    let columns: Int
    let rows: Int
}

public enum Vermiculate {
    static let samplesPerSpacing = 10.0
    /// Corrige la période obtenue par l'itération pour qu'elle corresponde à la demande.
    static let calibration: Float = 1.0

    /// Nombre de cellules à simuler, pour refuser les formats trop lourds.
    public static func cellCount(_ settings: VermiculateSettings) -> Double {
        let step = settings.spacing / samplesPerSpacing
        let extra = 4 * samplesPerSpacing + 1
        return (settings.drawnWidth / step + extra) * (settings.drawnHeight / step + extra)
    }

    public static func generate(_ settings: VermiculateSettings, inverted: Bool = false) -> VermiculateResult {
        render(simulate(settings), black: settings.black, inverted: inverted)
    }

    public static func simulate(_ settings: VermiculateSettings) -> VermiculatePattern {
        let w = settings.drawnWidth, h = settings.drawnHeight
        let step = settings.spacing / samplesPerSpacing
        let tileable = settings.tileable
        // Une tuile compte un nombre entier de pas ; son dernier nœud recopie le premier.
        func nodes(_ length: Double) -> Int {
            let cells = tileable ? max((length / step).rounded(), samplesPerSpacing) : (length / step).rounded(.up)
            return Int(cells) + 1
        }
        let columns = nodes(w), rows = nodes(h)

        // On simule plus grand que la page, pour que les bords n'orientent pas le motif.
        // Une tuile n'a pas de bords : pas de marge, et le dernier nœud n'est pas simulé.
        let margin = tileable ? 0 : Int(samplesPerSpacing * 2)
        let periodX = columns - 1, periodY = rows - 1
        let field = Grid.turing(width: tileable ? periodX : columns + 2 * margin,
                                height: tileable ? periodY : rows + 2 * margin,
                                wavelength: Float(samplesPerSpacing) * calibration,
                                black: 0.5,
                                seed: settings.seed, wrapping: tileable)

        // Recadrage à la page, avec un anneau blanc qui ferme les formes au bord.
        var page = Grid(width: columns + 2, height: rows + 2,
                        values: [Float](repeating: -1, count: (columns + 2) * (rows + 2)))
        for j in 0..<rows {
            for i in 0..<columns {
                let x = tileable ? i % periodX : i + margin
                let y = tileable ? j % periodY : j + margin
                page.values[(j + 1) * page.width + i + 1] = field.values[y * field.width + x]
            }
        }

        return VermiculatePattern(settings: settings, page: page, columns: columns, rows: rows)
    }

    public static func render(_ pattern: VermiculatePattern, black: Double,
                              inverted: Bool = false) -> VermiculateResult {
        let settings = pattern.settings
        let w = settings.drawnWidth, h = settings.drawnHeight
        let bleed = settings.drawnBleed
        let columns = pattern.columns, rows = pattern.rows
        let stepX = w / Double(columns - 1), stepY = h / Double(rows - 1)
        var page = pattern.page

        // Épaisseur : on déplace seulement le seuil du motif fini, qui garde le même dessin.
        var inner = Grid(width: columns, height: rows, values: [])
        for j in 0..<rows {
            let start = (j + 1) * page.width + 1
            inner.values += page.values[start..<start + columns]
        }
        // Inversion : le blanc devient noir ; l'anneau extérieur reste négatif.
        if inverted {
            inner.values = inner.values.map { -$0 }
            for j in 0..<rows {
                for i in 0..<columns { page.values[(j + 1) * page.width + i + 1] *= -1 }
            }
        }
        let level = inner.quantile(1 - Float(min(max(black, 0.35), 0.65)))

        // Distance moyenne entre deux transitions sur une ligne = période × π / 4
        // pour des bandes orientées au hasard.
        var transitions = 0
        for j in 0..<rows {
            for i in 1..<columns {
                let n = (j + 1) * page.width + i + 1
                if (page.values[n] > 0) != (page.values[n - 1] > 0) { transitions += 1 }
            }
        }
        let measured = 4 / Double.pi * (Double(rows) * w) / Double(max(transitions, 1))

        for j in 0..<rows {
            for i in 0..<columns { page.values[(j + 1) * page.width + i + 1] -= level }
        }

        let minimumArea = pow(0.2 * settings.spacing, 2)

        // Tuile : la tangente au bord vient du champ périodique, identique de chaque côté.
        let periodX = columns - 1, periodY = rows - 1
        func value(_ i: Int, _ j: Int) -> Double {
            let x = (i % periodX + periodX) % periodX, y = (j % periodY + periodY) % periodY
            return Double(page.values[(y + 1) * page.width + x + 1])
        }
        func tangent(_ p: Point) -> Point {
            let gx = p.x / stepX, gy = p.y / stepY
            let i = Int(gx.rounded(.down)), j = Int(gy.rounded(.down))
            let fx = gx - Double(i), fy = gy - Double(j)
            var dx = 0.0, dy = 0.0
            for (a, b, weight) in [(i, j, (1 - fx) * (1 - fy)), (i + 1, j, fx * (1 - fy)),
                                   (i, j + 1, (1 - fx) * fy), (i + 1, j + 1, fx * fy)] {
                dx += weight * (value(a + 1, b) - value(a - 1, b)) / stepX
                dy += weight * (value(a, b + 1) - value(a, b - 1)) / stepY
            }
            return Point(x: -dy, y: dx)
        }
        var shapes = [VermiculateShape]()
        var points = 0
        for loop in contourLoops(page) {
            // Dans une tuile, les écarts d'arrondi sont calés sur le bord, pour un raccord exact.
            let snap = settings.tileable ? 1e-6 : 0
            func onPage(_ value: Double, _ length: Double) -> Double {
                value >= length - snap ? length : value <= snap ? 0 : value
            }
            let inMillimetres = loop.map {
                Point(x: onPage(($0.x - 1) * stepX, w), y: onPage(($0.y - 1) * stepY, h))
            }
            // Dans une tuile, un petit morceau au bord est la suite d'une forme d'en face.
            let cut = settings.tileable && inMillimetres.contains { $0.x <= 0 || $0.y <= 0 || $0.x >= w || $0.y >= h }
            if !cut && abs(signedArea(inMillimetres)) < minimumArea { continue }
            let reduced = simplified(inMillimetres, tolerance: min(settings.spacing * 0.012, 0.1))
            if reduced.count < 3 { continue }
            let shape = bezierShape(reduced, width: w, height: h, borderTangent: settings.tileable ? tangent : nil)
            shapes.append(shape.offset(by: -bleed))
            points += reduced.count
        }

        return VermiculateResult(width: settings.width, height: settings.height, bleed: bleed, shapes: shapes, pointCount: points, measuredSpacing: measured)
    }

    static func number(_ value: Double) -> String {
        let hundredths = Int((value * 100).rounded())
        let sign = hundredths < 0 ? "-" : ""
        let n = abs(hundredths)
        if n % 100 == 0 { return "\(sign)\(n / 100)" }
        if n % 10 == 0 { return "\(sign)\(n / 100).\(n % 100 / 10)" }
        return "\(sign)\(n / 100).\(n % 100 / 10)\(n % 10)"
    }

    /// Courbes de Bézier passant par les points ; les bords de page restent droits.
    static func bezierShape(_ p: [Point], width: Double, height: Double,
                            borderTangent: ((Point) -> Point)? = nil) -> VermiculateShape {
        let count = p.count
        func onBorder(_ a: Point) -> Bool { a.x <= 0 || a.y <= 0 || a.x >= width || a.y >= height }
        func alongBorder(_ a: Point, _ b: Point) -> Bool {
            (a.x <= 0 && b.x <= 0) || (a.y <= 0 && b.y <= 0) ||
            (a.x >= width && b.x >= width) || (a.y >= height && b.y >= height)
        }
        func clamped(_ a: Point) -> CGPoint {
            CGPoint(x: min(max(a.x, 0), width), y: min(max(a.y, 0), height))
        }
        /// Poignée depuis `from` vers `to`, tangente à la courbe sauf sur un bord.
        func handle(_ from: Int, _ to: Int, _ behind: Int) -> Point {
            let a = p[from], b = p[to], c = p[behind]
            let length = hypot(b.x - a.x, b.y - a.y) / 3
            var dx = b.x - c.x, dy = b.y - c.y
            if onBorder(a) {
                dx = b.x - a.x; dy = b.y - a.y
                if let borderTangent {
                    let t = borderTangent(a)
                    let direction: Double = t.x * dx + t.y * dy < 0 ? -1 : 1
                    dx = t.x * direction; dy = t.y * direction
                }
            }
            let norm = hypot(dx, dy)
            guard norm > 0 else { return a }
            return Point(x: a.x + dx / norm * length, y: a.y + dy / norm * length)
        }

        var segments = [VermiculateSegment]()
        segments.reserveCapacity(count)
        for i in 0..<count {
            let next = (i + 1) % count
            if alongBorder(p[i], p[next]) {
                segments.append(.line(clamped(p[next])))
            } else {
                let c1 = handle(i, next, (i + count - 1) % count)
                let c2 = handle(next, i, (i + 2) % count)
                segments.append(.curve(clamped(c1), clamped(c2), clamped(p[next])))
            }
        }
        return VermiculateShape(start: clamped(p[0]), segments: segments)
    }
}
