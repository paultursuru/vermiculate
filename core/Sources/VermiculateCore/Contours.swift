import Foundation

struct Point: Equatable {
    var x: Double
    var y: Double
}

struct ContourLoop {
    var points: [Point]
    /// Pour un trou : l'indice du contour extérieur de la forme qu'il perce. Nul pour un contour extérieur.
    var owner: Int?
}

/// Marching squares : contours fermés de la zone positive, en coordonnées de grille.
/// La grille doit être bordée de valeurs négatives.
func contourLoops(_ grid: Grid) -> [ContourLoop] {
    let w = grid.width, h = grid.height
    // Une arête est identifiée par son nœud de départ et son orientation.
    var next = [Int: Int]()
    for j in 0..<(h - 1) {
        for i in 0..<(w - 1) {
            let n = j * w + i
            let corners = [grid.values[n], grid.values[n + 1], grid.values[n + w + 1], grid.values[n + w]]
            let inside = corners.map { $0 > 0 }
            if inside.allSatisfy({ $0 == inside[0] }) { continue }
            let edges = [n * 2, (n + 1) * 2 + 1, (n + w) * 2, n * 2 + 1]
            let centerInside = corners.reduce(0, +) > 0
            for k in 0..<4 where inside[k] && !inside[(k + 1) % 4] {
                // De la sortie k vers une entrée ; les cas en selle suivent la valeur au centre.
                let order = centerInside ? [1, 2, 3] : [3, 2, 1]
                for offset in order {
                    let m = (k + offset) % 4
                    if !inside[m] && inside[(m + 1) % 4] {
                        next[edges[k]] = edges[m]
                        break
                    }
                }
            }
        }
    }

    func crossing(_ edge: Int) -> Point {
        let n = edge / 2, vertical = edge % 2 == 1
        let a = Double(grid.values[n]), b = Double(grid.values[n + (vertical ? w : 1)])
        let t = a / (a - b)
        return Point(x: Double(n % w) + (vertical ? 0 : t), y: Double(n / w) + (vertical ? t : 0))
    }

    var loops = [ContourLoop]()
    // Le contour qui passe entre un nœud et son voisin de droite.
    var crossedBy = [Int: Int]()
    // Ordre trié pour que le même tirage donne le même fichier.
    for start in next.keys.sorted() where next[start] != nil {
        var loop = [Point]()
        var edge = start
        while let following = next.removeValue(forKey: edge) {
            loop.append(crossing(edge))
            if edge % 2 == 0 { crossedBy[edge / 2] = loops.count }
            edge = following
        }
        // Le départ est juste au-dessus du point le plus haut du contour : si ce nœud est noir, c'est un trou.
        // En allant à gauche dans ce noir, on tombe sur le bord de la même forme, ou sur un de ses trous.
        // Ce contour monte plus haut que celui-ci : il est donc déjà rangé.
        var owner: Int?
        var node = start / 2
        if grid.values[node] > 0 {
            while grid.values[node - 1] > 0 { node -= 1 }
            if let left = crossedBy[node - 1] { owner = loops[left].owner ?? left }
        }
        loops.append(ContourLoop(points: loop, owner: owner))
    }
    return loops
}

func signedArea(_ loop: [Point]) -> Double {
    var total = 0.0
    for i in loop.indices {
        let a = loop[i], b = loop[(i + 1) % loop.count]
        total += a.x * b.y - b.x * a.y
    }
    return total / 2
}

/// Ramer–Douglas–Peucker sur une boucle fermée. Les points de `fixed` sont toujours gardés,
/// ainsi que le point le plus éloigné entre deux d'entre eux, pour ne pas effacer une bosse très plate.
func simplified(_ loop: [Point], tolerance: Double, fixed: Set<Int> = []) -> [Point] {
    guard loop.count > 4 else { return loop }
    let first = loop[0]
    let far = loop.indices.max {
        hypot(loop[$0].x - first.x, loop[$0].y - first.y) < hypot(loop[$1].x - first.x, loop[$1].y - first.y)
    }!
    let points = loop + [first]
    var keep = [Bool](repeating: false, count: points.count)
    keep[0] = true; keep[far] = true; keep[points.count - 1] = true
    for index in fixed { keep[index] = true }
    let anchors = points.indices.filter { keep[$0] }
    var stack = Array(zip(anchors, anchors.dropFirst()))
    while let (a, b) = stack.popLast() {
        guard b > a + 1 else { continue }
        let p = points[a], dx = points[b].x - p.x, dy = points[b].y - p.y
        let length = dx * dx + dy * dy
        var worst = 0.0, index = a
        for i in (a + 1)..<b {
            let t = length > 0 ? min(max(((points[i].x - p.x) * dx + (points[i].y - p.y) * dy) / length, 0), 1) : 0
            let d = hypot(points[i].x - p.x - t * dx, points[i].y - p.y - t * dy)
            if d > worst { worst = d; index = i }
        }
        if worst > (fixed.contains(a) && fixed.contains(b % loop.count) ? 1e-9 : tolerance) {
            keep[index] = true
            stack.append((a, index)); stack.append((index, b))
        }
    }
    return points.indices.dropLast().filter { keep[$0] }.map { points[$0] }
}
