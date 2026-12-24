import Foundation

public struct VermiculateSettings: Sendable, Equatable {
    /// Dimensions finales en mm.
    public var width: Double
    public var height: Double
    /// Densité : distance en mm d'un ver noir au suivant.
    public var spacing: Double
    /// Épaisseur : part de noir, dans `Vermiculate.blackRange`.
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
    /// Un trou de la dernière forme pleine qui le précède dans la liste.
    var isHole = false

    func offset(by d: Double) -> VermiculateShape {
        if d == 0 { return self }
        func moved(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + d, y: p.y + d) }
        return VermiculateShape(start: moved(start), segments: segments.map {
            switch $0 {
            case .line(let end): return .line(moved(end))
            case .curve(let c1, let c2, let end): return .curve(moved(c1), moved(c2), moved(end))
            }
        }, isHole: isHole)
    }
}

public struct VermiculateResult: Sendable {
    /// Dimensions finales en mm, sans le débord.
    public let width: Double
    public let height: Double
    /// Les formes vont de -bleed à width + bleed.
    public let bleed: Double
    /// Contours fermés, à remplir en règle pair-impair : chaque forme pleine, suivie de ses trous.
    public let shapes: [VermiculateShape]
    public let pointCount: Int
    /// Espacement mesuré sur le motif, en mm.
    public let measuredSpacing: Double
    /// Tuile répétable : les fichiers vectoriels portent un cadre invisible à ses dimensions.
    var isTile = false
    public var shapeCount: Int { shapes.count }

    /// Les formes séparées les unes des autres, chacune avec ses trous.
    var pieces: [ArraySlice<VermiculateShape>] {
        let starts = shapes.indices.filter { $0 == 0 || !shapes[$0].isHole } + [shapes.count]
        return zip(starts, starts.dropFirst()).map { shapes[$0..<$1] }
    }

    public var svg: String { svg(whiteBackground: false) }

    /// `recipe` est glissée dans un commentaire, pour retrouver la graine depuis le fichier.
    public func svg(whiteBackground: Bool, recipe: VermiculateRecipe? = nil) -> String {
        func pair(_ p: CGPoint) -> String { "\(Vermiculate.number(p.x)) \(Vermiculate.number(p.y))" }
        // Un tracé par forme : un seul tracé pour toute la page est trop lourd à retoucher.
        var paths = ""
        for piece in exportPieces() {
            paths += "<path d=\""
            for shape in piece {
                paths += "M\(pair(shape.start))"
                for segment in shape.segments {
                    switch segment {
                    case .line(let end): paths += "L\(pair(end))"
                    case .curve(let c1, let c2, let end): paths += "C\(pair(c1)) \(pair(c2)) \(pair(end))"
                    }
                }
                paths += "Z"
            }
            paths += "\"/>\n"
        }
        let w = Vermiculate.number(width), h = Vermiculate.number(height)
        let background = whiteBackground
            ? "<rect x=\"\(Vermiculate.number(-bleed))\" y=\"\(Vermiculate.number(-bleed))\" width=\"\(Vermiculate.number(width + 2 * bleed))\" height=\"\(Vermiculate.number(height + 2 * bleed))\" fill=\"#fff\"/>\n"
            : ""
        // Illustrator prend comme pas de répétition le rectangle sans fond ni contour placé derrière tout le reste.
        let frame = isTile ? "<rect width=\"\(w)\" height=\"\(h)\" fill=\"none\" stroke=\"none\"/>\n" : ""
        let comment = recipe.map { "<!-- vermiculate-recipe \($0.json(pretty: false)) -->\n" } ?? ""
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        \(comment)<svg xmlns="http://www.w3.org/2000/svg" width="\(w)mm" height="\(h)mm" viewBox="0 0 \(w) \(h)">
        \(frame)\(background)<g id="Vermiculate" fill="#000" fill-rule="evenodd">
        \(paths)</g>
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
    /// Position en mm des colonnes et des lignes, si elles ne sont pas réparties également sur la page.
    var axes: (x: PageAxis, y: PageAxis)?
}

/// Les nœuds d'une dimension de la page : à pas fixe depuis le centre, plus un exactement sur chaque bord.
/// Le pas ne dépend donc pas de la longueur de la page.
struct PageAxis: Sendable {
    /// Coordonnées en pas de grille, 0 au centre de la page.
    let coordinates: [Double]
    let positions: [Double]

    init(length: Double, step: Double) {
        let half = length / 2 / step
        // Un nœud presque sur le bord ferait une cellule de largeur nulle.
        let last = max(Int((half - 1e-3).rounded(.down)), 0)
        coordinates = [-half] + (-last...last).map(Double.init) + [half]
        positions = [0] + (-last...last).map { length / 2 + Double($0) * step } + [length]
    }

    /// Position en mm d'un indice fractionnaire ; hors de la page, on reste sur le bord.
    func position(_ index: Double) -> Double {
        let i = Int(index.rounded(.down))
        if i < 0 { return positions[0] }
        if i >= positions.count - 1 { return positions[positions.count - 1] }
        return positions[i] + (index - Double(i)) * (positions[i + 1] - positions[i])
    }
}

public enum Vermiculate {
    static let samplesPerSpacing = 10.0
    /// Corrige la période obtenue par l'itération pour qu'elle corresponde à la demande.
    static let calibration: Float = 1.0
    /// Cellules simulées autour de la page pour que le bord de la simulation n'y change rien
    /// (mesuré : plus aucune différence à partir de 6 espacements).
    static let stableMargin = 6 * Int(samplesPerSpacing)

    /// Parts de noir possibles. Vers les extrêmes, les traits les plus fins se coupent.
    public static let blackRange = 0.2...0.8

    /// Seuils à 50, 45, 40… jusqu'à 20 % de noir, symétriques au-delà de 50 %.
    private static let levels = [0, 0.2636, 0.4773, 0.6770, 0.8905, 1.0744, 1.2166]

    /// Seuil fixe pour une part de noir. Il est mesuré sur de très grands motifs, et non sur la page :
    /// l'épaisseur des traits ne dépend ainsi ni du format ni du fond perdu.
    static func anchoredLevel(black: Double) -> Float {
        let distance = 0.5 - min(max(black, blackRange.lowerBound), blackRange.upperBound)
        let position = abs(distance) / 0.05
        let i = min(Int(position), levels.count - 2)
        let level = levels[i] + (position - Double(i)) * (levels[i + 1] - levels[i])
        return Float(distance < 0 ? -level : level)
    }

    /// Nombre de cellules à simuler, pour refuser les formats trop lourds.
    public static func cellCount(_ settings: VermiculateSettings) -> Double {
        let step = settings.spacing / samplesPerSpacing
        let extra = settings.tileable ? 1 : Double(2 * stableMargin) + 1
        return (settings.drawnWidth / step + extra) * (settings.drawnHeight / step + extra)
    }

    public static func generate(_ settings: VermiculateSettings, gradient: ThicknessGradient? = nil,
                                inverted: Bool = false) -> VermiculateResult {
        render(simulate(settings), black: settings.black, gradient: gradient, inverted: inverted)
    }

    public static func simulate(_ settings: VermiculateSettings) -> VermiculatePattern {
        settings.tileable ? simulateTile(settings) : simulatePage(settings)
    }

    /// Agrandir la page ou le fond perdu prolonge le dessin sans le changer.
    private static func simulatePage(_ settings: VermiculateSettings) -> VermiculatePattern {
        let step = settings.spacing / samplesPerSpacing
        let x = PageAxis(length: settings.drawnWidth, step: step)
        let y = PageAxis(length: settings.drawnHeight, step: step)
        func half(_ axis: PageAxis) -> Int { Int(axis.coordinates.last!.rounded(.up)) + stableMargin }
        let halfWidth = half(x), halfHeight = half(y)
        let field = Grid.anchoredTuring(halfWidth: halfWidth, halfHeight: halfHeight,
                                        wavelength: Float(samplesPerSpacing) * calibration, seed: settings.seed)

        // Sur les bords, qui tombent entre deux nœuds, la valeur est interpolée.
        func value(_ x: Double, _ y: Double) -> Float {
            let i = Int(x.rounded(.down)), j = Int(y.rounded(.down))
            let fx = Float(x - Double(i)), fy = Float(y - Double(j))
            let n = (j + halfHeight) * field.width + i + halfWidth
            let top = field.values[n] * (1 - fx) + field.values[n + 1] * fx
            let bottom = field.values[n + field.width] * (1 - fx) + field.values[n + field.width + 1] * fx
            return top * (1 - fy) + bottom * fy
        }
        let columns = x.coordinates.count, rows = y.coordinates.count
        var page = Grid(width: columns + 2, height: rows + 2,
                        values: [Float](repeating: -1, count: (columns + 2) * (rows + 2)))
        for j in 0..<rows {
            for i in 0..<columns {
                page.values[(j + 1) * page.width + i + 1] = value(x.coordinates[i], y.coordinates[j])
            }
        }
        return VermiculatePattern(settings: settings, page: page, columns: columns, rows: rows, axes: (x, y))
    }

    /// Une tuile n'a pas de bords : ses dimensions sont un nombre entier de pas, et le champ est périodique.
    private static func simulateTile(_ settings: VermiculateSettings) -> VermiculatePattern {
        let step = settings.spacing / samplesPerSpacing
        func cells(_ length: Double) -> Int { Int(max((length / step).rounded(), samplesPerSpacing)) }
        let periodX = cells(settings.drawnWidth), periodY = cells(settings.drawnHeight)
        let field = Grid.tileTuring(width: periodX, height: periodY,
                                    wavelength: Float(samplesPerSpacing) * calibration, seed: settings.seed)

        // Le dernier nœud recopie le premier ; un anneau blanc ferme les formes au bord.
        let columns = periodX + 1, rows = periodY + 1
        var page = Grid(width: columns + 2, height: rows + 2,
                        values: [Float](repeating: -1, count: (columns + 2) * (rows + 2)))
        for j in 0..<rows {
            for i in 0..<columns {
                page.values[(j + 1) * page.width + i + 1] = field.values[(j % periodY) * periodX + i % periodX]
            }
        }
        return VermiculatePattern(settings: settings, page: page, columns: columns, rows: rows)
    }

    /// `gradient` fait varier l'épaisseur depuis `black`. Une tuile l'ignore : ses bords ne se raccorderaient plus.
    public static func render(_ pattern: VermiculatePattern, black: Double, gradient: ThicknessGradient? = nil,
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
        let level = settings.tileable ? inner.quantile(1 - Float(min(max(black, blackRange.lowerBound), blackRange.upperBound)))
            : anchoredLevel(black: black)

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

        if let gradient, let axes = pattern.axes {
            // Les positions partent du fond perdu ; le dégradé, de la page finale.
            let progress = gradient.progress(width: settings.width, height: settings.height)
            for j in 0..<rows {
                let y = axes.y.positions[j] - bleed
                for i in 0..<columns {
                    let share = black + (gradient.end - black) * progress(axes.x.positions[i] - bleed, y)
                    page.values[(j + 1) * page.width + i + 1] -= anchoredLevel(black: share)
                }
            }
        } else {
            for j in 0..<rows {
                for i in 0..<columns { page.values[(j + 1) * page.width + i + 1] -= level }
            }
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
        // Les contours gardés, rangés sous l'indice de leur forme pleine.
        var pieces = [Int: [VermiculateShape]]()
        var points = 0
        let loops = contourLoops(page)
        for (index, loop) in loops.enumerated() {
            // Dans une tuile, les écarts d'arrondi sont calés sur le bord, pour un raccord exact.
            let snap = settings.tileable ? 1e-6 : 0
            func onPage(_ value: Double, _ length: Double) -> Double {
                value >= length - snap ? length : value <= snap ? 0 : value
            }
            let inMillimetres = loop.points.map { point in
                if let axes = pattern.axes {
                    return Point(x: axes.x.position(point.x - 1), y: axes.y.position(point.y - 1))
                }
                return Point(x: onPage((point.x - 1) * stepX, w), y: onPage((point.y - 1) * stepY, h))
            }
            // Un petit morceau au bord est la suite d'une forme d'en face dans une tuile,
            // ou d'une forme qui continue dans le fond perdu.
            let cut = inMillimetres.contains { $0.x <= 0 || $0.y <= 0 || $0.x >= w || $0.y >= h }
            if !cut && abs(signedArea(inMillimetres)) < minimumArea { continue }
            // Dans une tuile, le point où un trait quitte le bord doit rester le même des deux côtés du raccord.
            var crossings = Set<Int>()
            if settings.tileable && cut {
                func alongEdge(_ a: Point, _ b: Point) -> Bool {
                    (a.x <= 0 && b.x <= 0) || (a.y <= 0 && b.y <= 0) || (a.x >= w && b.x >= w) || (a.y >= h && b.y >= h)
                }
                let count = inMillimetres.count
                for i in inMillimetres.indices {
                    let p = inMillimetres[i], next = inMillimetres[(i + 1) % count], last = inMillimetres[(i + count - 1) % count]
                    if alongEdge(p, p), !alongEdge(p, next) || !alongEdge(p, last) { crossings.insert(i) }
                }
            }
            let reduced = simplified(inMillimetres, tolerance: min(settings.spacing * 0.012, 0.1), fixed: crossings)
            if reduced.count < 3 { continue }
            var shape = bezierShape(reduced, width: w, height: h, borderTangent: settings.tileable ? tangent : nil)
            shape.isHole = loop.owner != nil
            pieces[loop.owner ?? index, default: []].append(shape.offset(by: -bleed))
            points += reduced.count
        }

        let shapes = loops.indices.flatMap { pieces[$0] ?? [] }
        return VermiculateResult(width: settings.width, height: settings.height, bleed: bleed, shapes: shapes, pointCount: points, measuredSpacing: measured,
                                 isTile: settings.tileable)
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
