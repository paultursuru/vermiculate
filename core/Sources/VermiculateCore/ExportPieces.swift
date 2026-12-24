import CoreGraphics

extension VermiculateResult {
    /// Illustrator n'affiche pas un contour trop long : à l'essai, 26 000 points passent, 37 000 non.
    static let largestPiece = 20_000
    /// Les morceaux d'une forme coupée se chevauchent, en mm, pour ne pas laisser de filet blanc entre eux.
    static let cutOverlap = 1.0

    /// Les formes à écrire dans un fichier vectoriel : les trop grosses sont coupées en morceaux.
    /// À remplir une par une, car les morceaux se chevauchent.
    func exportPieces(limit: Int = largestPiece) -> [ArraySlice<VermiculateShape>] {
        pieces.flatMap { Self.cut($0, limit: limit) }
    }

    static func pointCount(_ piece: ArraySlice<VermiculateShape>) -> Int {
        piece.reduce(0) { $0 + $1.segments.count }
    }

    /// Coupe en deux dans la longueur, jusqu'à ce que chaque morceau soit assez petit.
    private static func cut(_ piece: ArraySlice<VermiculateShape>, limit: Int) -> [ArraySlice<VermiculateShape>] {
        guard pointCount(piece) > limit, let solid = piece.first else { return [piece] }
        let box = solid.bounds
        // En dessous de quelques chevauchements, couper ne sert plus à rien.
        guard max(box.width, box.height) > 4 * cutOverlap else { return [piece] }
        let axis: Axis = box.width > box.height ? .x : .y
        let middle = axis == .x ? box.midX : box.midY
        return [HalfPlane(axis: axis, limit: middle + cutOverlap / 2, keepsBelow: true),
                HalfPlane(axis: axis, limit: middle - cutOverlap / 2, keepsBelow: false)]
            .flatMap { $0.clip(piece) }.flatMap { cut($0, limit: limit) }
    }

    static func path(_ shapes: ArraySlice<VermiculateShape>) -> CGPath {
        let path = CGMutablePath()
        for shape in shapes {
            path.move(to: shape.start)
            for segment in shape.segments {
                switch segment {
                case .line(let end): path.addLine(to: end)
                case .curve(let c1, let c2, let end): path.addCurve(to: end, control1: c1, control2: c2)
                }
            }
            path.closeSubpath()
        }
        return path
    }
}

private enum Axis {
    case x, y
    func along(_ p: CGPoint) -> Double { self == .x ? p.x : p.y }
    func across(_ p: CGPoint) -> Double { self == .x ? p.y : p.x }
}

/// Un segment avec son point de départ.
private struct Stroke {
    let from: CGPoint
    let segment: VermiculateSegment

    var end: CGPoint {
        switch segment {
        case .line(let end), .curve(_, _, let end): return end
        }
    }

    func values(_ of: (CGPoint) -> Double) -> [Double] {
        switch segment {
        case .line(let end): return [of(from), of(end)]
        case .curve(let c1, let c2, let end): return [of(from), of(c1), of(c2), of(end)]
        }
    }

    /// Où le segment passe d'un côté à l'autre de `limit`, de 0 à 1 et dans l'ordre.
    /// Un segment qui touche la limite sans la franchir n'est pas compté.
    func crossings(_ limit: Double, _ of: (CGPoint) -> Double) -> [Double] {
        let v = values(of)
        // La courbe reste entre ses points de contrôle.
        if v.allSatisfy({ $0 > limit }) || v.allSatisfy({ $0 <= limit }) { return [] }
        if v.count == 2 { return [(limit - v[0]) / (v[1] - v[0])] }
        func value(_ t: Double) -> Double {
            let u = 1 - t
            return u * u * u * v[0] + 3 * u * u * t * v[1] + 3 * u * t * t * v[2] + t * t * t * v[3]
        }
        // Entre deux extremums, la courbe ne franchit la limite qu'une fois.
        let a = v[3] - 3 * v[2] + 3 * v[1] - v[0], b = 2 * (v[2] - 2 * v[1] + v[0]), c = v[1] - v[0]
        var turns = [Double]()
        if abs(a) < 1e-12 {
            if abs(b) > 1e-12 { turns = [-c / b] }
        } else {
            let d = b * b - 4 * a * c
            if d > 0 { turns = [(-b - d.squareRoot()) / (2 * a), (-b + d.squareRoot()) / (2 * a)].sorted() }
        }
        let stops = [0] + turns.filter { $0 > 0 && $0 < 1 } + [1]
        var result = [Double]()
        for (start, stop) in zip(stops, stops.dropFirst()) {
            let above = (start == 0 ? v[0] : value(start)) > limit
            if above == ((stop == 1 ? v[3] : value(stop)) > limit) { continue }
            var low = start, high = stop
            for _ in 0..<50 {
                let middle = (low + high) / 2
                if (value(middle) > limit) == above { low = middle } else { high = middle }
            }
            result.append((low + high) / 2)
        }
        return result
    }

    /// Le segment avant et après `t`.
    func split(_ t: Double) -> (Stroke, Stroke) {
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
        switch segment {
        case .line(let end):
            let p = mix(from, end)
            return (Stroke(from: from, segment: .line(p)), Stroke(from: p, segment: .line(end)))
        case .curve(let c1, let c2, let end):
            let a = mix(from, c1), b = mix(c1, c2), c = mix(c2, end), d = mix(a, b), e = mix(b, c), p = mix(d, e)
            return (Stroke(from: from, segment: .curve(a, d, p)), Stroke(from: p, segment: .curve(e, c, end)))
        }
    }
}

private extension VermiculateShape {
    /// Les segments, avec celui qui ferme la forme s'il est sous-entendu.
    var strokes: [Stroke] {
        var from = start
        var strokes = segments.map { segment -> Stroke in
            let stroke = Stroke(from: from, segment: segment)
            from = stroke.end
            return stroke
        }
        if from != start { strokes.append(Stroke(from: from, segment: .line(start))) }
        return strokes
    }

    /// Le cadre des points de passage.
    var bounds: CGRect {
        var low = start, high = start
        for segment in segments {
            let p: CGPoint
            switch segment { case .line(let end), .curve(_, _, let end): p = end }
            low = CGPoint(x: min(low.x, p.x), y: min(low.y, p.y))
            high = CGPoint(x: max(high.x, p.x), y: max(high.y, p.y))
        }
        return CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    }

    func contains(_ p: CGPoint) -> Bool {
        var inside = false
        for stroke in strokes {
            for t in stroke.crossings(p.y, { $0.y }) where stroke.split(t).0.end.x > p.x { inside.toggle() }
        }
        return inside
    }
}

/// Un côté d'une droite horizontale ou verticale.
private struct HalfPlane {
    let axis: Axis
    let limit: Double
    let keepsBelow: Bool

    /// La partie de la forme (un contour extérieur, puis ses trous) de ce côté, en morceaux séparés.
    func clip(_ piece: ArraySlice<VermiculateShape>) -> [ArraySlice<VermiculateShape>] {
        var solids = [VermiculateShape](), holes = [VermiculateShape]()
        // Les bouts de contour gardés, qui vont tous de la droite à la droite.
        var chains = [[Stroke]]()
        for shape in piece {
            let parts = shape.strokes.flatMap(divided)
            guard let first = parts.indices.first(where: { parts[$0].kept != parts[($0 + parts.count - 1) % parts.count].kept }) else {
                if parts.first?.kept == true { if shape.isHole { holes.append(shape) } else { solids.append(shape) } }
                continue
            }
            var inChain = false
            for i in 0..<parts.count {
                let part = parts[(first + i) % parts.count]
                if part.kept {
                    if inChain { chains[chains.count - 1].append(part.stroke) } else { chains.append([part.stroke]) }
                }
                inChain = part.kept
            }
        }

        // Le long de la droite, les bouts se suivent deux par deux : du noir entre le premier et le deuxième, etc.
        struct End { let position: Double, chain: Int, isStart: Bool }
        let ends = chains.indices.flatMap { i in
            [End(position: axis.across(chains[i][0].from), chain: i, isStart: true),
             End(position: axis.across(chains[i].last!.end), chain: i, isStart: false)]
        }.sorted { $0.position < $1.position }
        var following = [Int](repeating: -1, count: chains.count)
        for k in stride(from: 0, to: ends.count - 1, by: 2) {
            let (a, b) = (ends[k], ends[k + 1])
            if a.isStart != b.isStart { following[a.isStart ? b.chain : a.chain] = a.isStart ? a.chain : b.chain }
        }
        var used = [Bool](repeating: false, count: chains.count)
        for i in chains.indices where !used[i] {
            var segments = [VermiculateSegment](), current = i
            while current >= 0, !used[current] {
                used[current] = true
                if !segments.isEmpty { segments.append(.line(chains[current][0].from)) }
                segments += chains[current].map(\.segment)
                current = following[current]
            }
            segments.append(.line(chains[i][0].from))
            solids.append(VermiculateShape(start: chains[i][0].from, segments: segments))
        }

        // Les trous intacts vont au morceau qui les entoure.
        var pieces = solids.map { [$0] }
        let boxes = solids.map(\.bounds)
        for hole in holes {
            let candidates = solids.indices.filter { boxes[$0].insetBy(dx: -0.1, dy: -0.1).contains(hole.start) }
            let owner = candidates.count == 1 ? candidates[0] : candidates.first { solids[$0].contains(hole.start) }
            if let owner { pieces[owner].append(hole) }
        }
        return pieces.map { $0[...] }
    }

    /// Le segment coupé là où il franchit la droite, avec le côté de chaque partie.
    private func divided(_ stroke: Stroke) -> [(stroke: Stroke, kept: Bool)] {
        var kept = (axis.along(stroke.from) <= limit) == keepsBelow
        var rest = stroke, done = 0.0
        var parts = [(stroke: Stroke, kept: Bool)]()
        for t in stroke.crossings(limit, axis.along) {
            let (before, after) = rest.split((t - done) / (1 - done))
            parts.append((before, kept))
            rest = after
            done = t
            kept.toggle()
        }
        parts.append((rest, kept))
        return parts
    }
}
