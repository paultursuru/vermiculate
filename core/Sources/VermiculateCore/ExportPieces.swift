import CoreGraphics

extension VermiculateResult {
    /// Illustrator n'affiche pas un contour trop long : à l'essai, 26 000 points passent, 37 000 non.
    static let largestPiece = 20_000
    /// Les morceaux d'une forme coupée se chevauchent, en mm, pour ne pas laisser de filet blanc entre eux.
    static let cutOverlap = 1.0

    /// Les formes à écrire dans un fichier vectoriel : les trop grosses sont coupées en morceaux.
    /// À remplir une par une, car les morceaux se chevauchent.
    func exportPieces(limit: Int = largestPiece) -> [ArraySlice<VermiculateShape>] {
        pieces.flatMap { piece in
            Self.pointCount(piece) <= limit ? [piece] : Self.cut(Self.path(piece), limit: limit).map { Self.shapes($0)[...] }
        }
    }

    static func pointCount(_ piece: ArraySlice<VermiculateShape>) -> Int {
        piece.reduce(0) { $0 + $1.segments.count }
    }

    /// Coupe en deux dans la longueur, jusqu'à ce que chaque morceau soit assez petit.
    private static func cut(_ path: CGPath, limit: Int) -> [CGPath] {
        let box = path.boundingBoxOfPath
        // En dessous de quelques chevauchements, couper ne sert plus à rien.
        guard pointCount(shapes(path)[...]) > limit, max(box.width, box.height) > 4 * cutOverlap else { return [path] }
        let around = box.insetBy(dx: -1, dy: -1), half = cutOverlap / 2
        var first = around, second = around
        if box.width > box.height {
            first.size.width = box.midX + half - around.minX
            second.origin.x = box.midX - half
            second.size.width = around.maxX - second.minX
        } else {
            first.size.height = box.midY + half - around.minY
            second.origin.y = box.midY - half
            second.size.height = around.maxY - second.minY
        }
        return [first, second].flatMap { side in
            path.intersection(CGPath(rect: side, transform: nil), using: .evenOdd)
                .componentsSeparated(using: .evenOdd).flatMap { cut($0, limit: limit) }
        }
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

    private static func shapes(_ path: CGPath) -> [VermiculateShape] {
        var shapes = [VermiculateShape](), start = CGPoint.zero, segments = [VermiculateSegment]()
        func close() {
            if !segments.isEmpty { shapes.append(VermiculateShape(start: start, segments: segments)) }
            segments = []
        }
        path.applyWithBlock { element in
            let p = element.pointee.points
            switch element.pointee.type {
            case .moveToPoint: close(); start = p[0]
            case .addLineToPoint: segments.append(.line(p[0]))
            case .addQuadCurveToPoint:
                let from: CGPoint
                switch segments.last {
                case .line(let end), .curve(_, _, let end): from = end
                case nil: from = start
                }
                func third(_ a: CGPoint) -> CGPoint { CGPoint(x: a.x + (p[0].x - a.x) * 2 / 3, y: a.y + (p[0].y - a.y) * 2 / 3) }
                segments.append(.curve(third(from), third(p[1]), p[1]))
            case .addCurveToPoint: segments.append(.curve(p[0], p[1], p[2]))
            case .closeSubpath: close()
            @unknown default: break
            }
        }
        close()
        return shapes
    }
}
