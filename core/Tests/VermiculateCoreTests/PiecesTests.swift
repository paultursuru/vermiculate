import CoreGraphics
import XCTest
@testable import VermiculateCore

final class PiecesTests: XCTestCase {
    /// Un contour par bord, `#` pour le noir.
    private func owners(_ rows: [String]) -> [Int?] {
        let values = rows.joined().map { $0 == "#" ? Float(1) : -1 }
        return contourLoops(Grid(width: rows[0].count, height: rows.count, values: values)).map(\.owner)
    }

    func testHolesBelongToTheShapeAroundThem() {
        // Un anneau à deux trous, le premier contenant un îlot lui-même percé.
        XCTAssertEqual(owners(["...............",
                               ".#############.",
                               ".#.......#...#.",
                               ".#.#####.#...#.",
                               ".#.#...#.#...#.",
                               ".#.#####.#...#.",
                               ".#.......#...#.",
                               ".#############.",
                               "..............."]),
                       [nil, 0, 0, nil, 3])
    }

    /// Chaque morceau est une forme pleine suivie de trous, tous à l'intérieur d'elle.
    func testRealPatterns() {
        for (black, tileable, inverted) in [(0.35, false, false), (0.5, false, true), (0.5, true, false), (0.65, false, false)] {
            let result = Vermiculate.generate(.init(width: 90, height: 70, spacing: 4, black: black, seed: 5,
                                                    bleed: 3, tileable: tileable), inverted: inverted)
            func path(_ shape: VermiculateShape) -> CGPath {
                VermiculateResult(width: 90, height: 70, bleed: 3, shapes: [shape], pointCount: 0, measuredSpacing: 4).cgPath
            }
            XCTAssertEqual(result.pieces.flatMap { $0 }.count, result.shapes.count)
            XCTAssertGreaterThan(result.pieces.count, 1)
            for piece in result.pieces {
                XCTAssertFalse(piece.first!.isHole)
                let solid = path(piece.first!)
                for hole in piece.dropFirst() {
                    XCTAssertTrue(hole.isHole)
                    XCTAssertTrue(solid.contains(hole.start))
                }
            }
        }
    }

    func testOnePathPerPieceInTheSVGAndThePDF() throws {
        let result = Vermiculate.generate(.init(width: 60, height: 40, spacing: 5, black: 0.5, seed: 3))
        let group = try XCTUnwrap(try XMLDocument(xmlString: result.svg).rootElement()?.elements(forName: "g").first)
        XCTAssertEqual(group.attribute(forName: "id")?.stringValue, "Vermiculate")
        XCTAssertEqual(group.elements(forName: "path").count, result.exportPieces().count)
    }

    /// Couper les grosses formes ne change pas l'image, et chaque morceau est assez petit pour Illustrator.
    func testCuttingLargePiecesKeepsTheDrawing() {
        let limit = 150, scale = 8.0
        for seed in 1...12 {
            let (black, tileable) = [(0.4, false), (0.65, false), (0.5, true)][seed % 3]
            let result = Vermiculate.generate(.init(width: 80, height: 60, spacing: 4, black: black, seed: UInt64(seed), tileable: tileable))
            let cut = result.exportPieces(limit: limit)
            XCTAssertGreaterThan(cut.count, result.pieces.count)
            XCTAssertLessThanOrEqual(cut.map(VermiculateResult.pointCount).max()!, limit)

            let width = Int(80 * scale), height = Int(60 * scale)
            func rendered(_ paths: [CGPath]) -> [UInt8] {
                var pixels = [UInt8](repeating: 255, count: width * height)
                pixels.withUnsafeMutableBytes {
                    let context = CGContext(data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                            bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
                    context.scaleBy(x: scale, y: scale)
                    for path in paths {
                        context.addPath(path)
                        context.fillPath(using: .evenOdd)
                    }
                }
                return pixels
            }
            let whole = rendered([result.cgPath]), pieces = rendered(cut.map { VermiculateResult.path($0) })
            let different = zip(whole, pieces).filter { abs(Int($0) - Int($1)) > 64 }.count
            XCTAssertLessThan(Double(different) / Double(whole.count), 0.0005)
        }
    }

    /// Un trait qui sort d'un côté de la tuile rentre au même endroit de l'autre côté.
    func testTileEdgesMatch() {
        for seed in 1...20 {
            let size = 60.0
            let result = Vermiculate.generate(.init(width: size, height: size, spacing: 6, black: [0.4, 0.5, 0.6][seed % 3],
                                                    seed: UInt64(seed), tileable: true))
            // Les points où une courbe touche chaque bord : gauche, droite, haut, bas.
            var edges = [[Double]](repeating: [], count: 4)
            for shape in result.shapes {
                var from = shape.start
                for segment in shape.segments {
                    switch segment {
                    case .line(let end): from = end
                    case .curve(_, _, let end):
                        for p in [from, end] {
                            if p.x == 0 { edges[0].append(p.y) }
                            if p.x == size { edges[1].append(p.y) }
                            if p.y == 0 { edges[2].append(p.x) }
                            if p.y == size { edges[3].append(p.x) }
                        }
                        from = end
                    }
                }
            }
            for (a, b) in [(edges[0].sorted(), edges[1].sorted()), (edges[2].sorted(), edges[3].sorted())] {
                XCTAssertEqual(a.count, b.count, "graine \(seed)")
                for (x, y) in zip(a, b) { XCTAssertEqual(x, y, accuracy: 0.001, "graine \(seed)") }
            }
        }
    }

    /// Le cadre invisible du nuancier d'Illustrator : derrière tout le reste, aux dimensions de la tuile.
    func testOnlyTilesHaveAFrame() throws {
        for tileable in [false, true] {
            let result = Vermiculate.generate(.init(width: 40, height: 30, spacing: 5, black: 0.5, seed: 3, tileable: tileable))
            let root = try XCTUnwrap(try XMLDocument(xmlString: result.svg(whiteBackground: true)).rootElement())
            let first = try XCTUnwrap(root.children?.first as? XMLElement)
            XCTAssertEqual(first.attribute(forName: "fill")?.stringValue, tileable ? "none" : "#fff")
            if tileable {
                XCTAssertEqual(first.attribute(forName: "width")?.stringValue, "40")
                XCTAssertEqual(first.attribute(forName: "height")?.stringValue, "30")
            }
        }
    }
}
