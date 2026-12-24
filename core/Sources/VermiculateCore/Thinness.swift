import CoreGraphics
import Foundation

/// Un endroit où un trait noir, ou un blanc entre deux traits, est plus fin que demandé.
public struct ThinSpot: Equatable, Sendable {
    /// En mm depuis le coin haut gauche de la page finale.
    public let position: CGPoint
    /// Épaisseur mesurée, en mm.
    public let width: Double
    public let isBlack: Bool
}

extension VermiculateResult {
    /// Les zones de la page finale plus fines que `black` ou `white` mm (0 : non vérifié), de la plus fine à la
    /// plus large. Chaque zone est donnée une fois, à son point le plus fin ; une longue zone en compte plusieurs.
    ///
    /// La mesure se fait sur les contours, donc à la précision du tracé : depuis chaque point, tout droit
    /// jusqu'au bord d'en face. Le bord de la page n'est pas un contour : un trait qu'il coupe n'est pas signalé.
    public func thinSpots(black: Double, white: Double, tileable: Bool = false) -> [ThinSpot] {
        let largest = max(black, white)
        guard largest > 0 else { return [] }
        // Assez fin pour suivre les courbes, sans exploser sur un A1 quand le seuil est minuscule.
        let step = max(largest / 3, measuredSpacing / 40)
        var samples = contourSamples(step: step)
        if !tileable {
            // Un copeau posé sur le bord vient de la coupe, pas du motif.
            let edge = CGRect(x: 0, y: 0, width: width, height: height).insetBy(dx: 0.05 - bleed, dy: 0.05 - bleed)
            samples.removeAll { !edge.contains($0.point) }
        }
        if tileable {
            // Le trait continue sur la tuile voisine : on recopie ce qui est juste de l'autre côté.
            let reach = largest + step
            for (length, axis) in [(width, \CGPoint.x), (height, \CGPoint.y)] {
                for sample in samples {
                    var copy = sample
                    if sample.point[keyPath: axis] < reach {
                        copy.point[keyPath: axis] += length
                    } else if sample.point[keyPath: axis] > length - reach {
                        copy.point[keyPath: axis] -= length
                    } else { continue }
                    samples.append(copy)
                }
            }
        }
        guard !samples.isEmpty else { return [] }

        // Les points rangés par case : seules les 9 cases autour d'un point sont à regarder.
        let cell = largest + step
        let left = samples.map(\.point.x).min()!, top = samples.map(\.point.y).min()!
        let columns = Int((samples.map(\.point.x).max()! - left) / cell) + 1
        let rows = Int((samples.map(\.point.y).max()! - top) / cell) + 1
        func column(_ s: ContourSample) -> Int { Int((s.point.x - left) / cell) }
        func row(_ s: ContourSample) -> Int { Int((s.point.y - top) / cell) }
        var starts = [Int](repeating: 0, count: columns * rows + 1)
        for s in samples { starts[row(s) * columns + column(s) + 1] += 1 }
        for i in 1..<starts.count { starts[i] += starts[i - 1] }
        var next = starts, sorted = samples
        for s in samples {
            let n = row(s) * columns + column(s)
            sorted[next[n]] = s
            next[n] += 1
        }

        var found = [ThinSpot]()
        for p in sorted where p.point.x >= 0 && p.point.y >= 0 && p.point.x <= width && p.point.y <= height {
            var nearestBlack = black, nearestWhite = white
            let i = column(p), j = row(p)
            for y in max(j - 1, 0)...min(j + 1, rows - 1) {
                let line = y * columns
                for n in starts[line + max(i - 1, 0)]..<starts[line + min(i + 1, columns - 1) + 1] {
                    let q = sorted[n]
                    // Seulement un bord qui fait face, dans l'axe.
                    guard p.normal.x * q.normal.x + p.normal.y * q.normal.y < -0.5 else { continue }
                    let dx = q.point.x - p.point.x, dy = q.point.y - p.point.y
                    guard abs(dx * p.normal.y - dy * p.normal.x) <= step * 0.75 else { continue }
                    let along = dx * p.normal.x + dy * p.normal.y // positif vers le noir
                    if along > 1e-6 { nearestBlack = min(nearestBlack, along) }
                    if along < -1e-6 { nearestWhite = min(nearestWhite, -along) }
                }
            }
            for (nearest, limit, isBlack) in [(nearestBlack, black, true), (nearestWhite, white, false)] where nearest < limit {
                let half = isBlack ? nearest / 2 : -nearest / 2
                found.append(ThinSpot(position: CGPoint(x: min(max(p.point.x + p.normal.x * half, 0), width),
                                                        y: min(max(p.point.y + p.normal.y * half, 0), height)),
                                      width: nearest, isBlack: isBlack))
            }
        }
        return Self.grouped(found, radius: max(measuredSpacing / 2, largest))
    }

    /// Garde le point le plus fin de chaque voisinage.
    private static func grouped(_ spots: [ThinSpot], radius: Double) -> [ThinSpot] {
        struct Cell: Hashable { let x: Int, y: Int, isBlack: Bool }
        var kept = [Cell: [ThinSpot]](), result = [ThinSpot]()
        let ordered = spots.sorted { ($0.width, $0.position.x, $0.position.y) < ($1.width, $1.position.x, $1.position.y) }
        for spot in ordered {
            let x = Int((spot.position.x / radius).rounded(.down)), y = Int((spot.position.y / radius).rounded(.down))
            let near = (-1...1).contains { a in
                (-1...1).contains { b in
                    (kept[Cell(x: x + a, y: y + b, isBlack: spot.isBlack)] ?? []).contains {
                        hypot($0.position.x - spot.position.x, $0.position.y - spot.position.y) < radius
                    }
                }
            }
            if near { continue }
            kept[Cell(x: x, y: y, isBlack: spot.isBlack), default: []].append(spot)
            result.append(spot)
        }
        return result
    }

    private struct ContourSample {
        var point: CGPoint
        /// Direction du noir, de longueur 1.
        var normal: CGPoint
    }

    /// Des points répartis sur les contours, sauf le long du bord de la page.
    private func contourSamples(step: Double) -> [ContourSample] {
        let low = -bleed + 1e-6, right = width + bleed - 1e-6, bottom = height + bleed - 1e-6
        func alongBorder(_ a: CGPoint, _ b: CGPoint) -> Bool {
            (a.x <= low && b.x <= low) || (a.y <= low && b.y <= low)
                || (a.x >= right && b.x >= right) || (a.y >= bottom && b.y >= bottom)
        }
        var samples = [ContourSample]()
        var area = 0.0
        for shape in shapes {
            var from = shape.start
            // Une forme tracée avec des segments droits peut compter sur la fermeture implicite.
            for segment in shape.segments + [.line(shape.start)] {
                let c1: CGPoint, c2: CGPoint, end: CGPoint
                switch segment {
                case .line(let to):
                    end = to
                    c1 = CGPoint(x: from.x + (to.x - from.x) / 3, y: from.y + (to.y - from.y) / 3)
                    c2 = CGPoint(x: from.x + (to.x - from.x) * 2 / 3, y: from.y + (to.y - from.y) * 2 / 3)
                case .curve(let a, let b, let to): (c1, c2, end) = (a, b, to)
                }
                area += from.x * end.y - end.x * from.y
                let start = from
                from = end
                let length = hypot(end.x - start.x, end.y - start.y)
                if length < 1e-9 || alongBorder(start, end) { continue }
                let count = Int((length / step).rounded(.up))
                for i in 0..<count {
                    let t = (Double(i) + 0.5) / Double(count), u = 1 - t
                    func at(_ axis: KeyPath<CGPoint, CGFloat>) -> (value: Double, slope: Double) {
                        let a = start[keyPath: axis], b = c1[keyPath: axis], c = c2[keyPath: axis], d = end[keyPath: axis]
                        let inner = 3 * u * u * t * b + 3 * u * t * t * c
                        let slopes = u * u * (b - a) + 2 * u * t * (c - b) + t * t * (d - c)
                        return (u * u * u * a + inner + t * t * t * d, slopes)
                    }
                    let x = at(\.x), y = at(\.y), norm = hypot(x.slope, y.slope)
                    if norm < 1e-12 { continue }
                    samples.append(ContourSample(point: CGPoint(x: x.value, y: y.value),
                                                 normal: CGPoint(x: -y.slope / norm, y: x.slope / norm)))
                }
            }
        }
        // Les trous tournent à l'inverse des formes : le noir est toujours du même côté du tracé.
        if area < 0 {
            for i in samples.indices { samples[i].normal = CGPoint(x: -samples[i].normal.x, y: -samples[i].normal.y) }
        }
        return samples
    }
}
