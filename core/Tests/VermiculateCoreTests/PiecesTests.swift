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
        for (black, tileable) in [(0.4, false), (0.65, false), (0.5, true)] {
            let result = Vermiculate.generate(.init(width: 80, height: 60, spacing: 4, black: black, seed: 2, tileable: tileable))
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
}
