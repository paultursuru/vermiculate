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
        XCTAssertEqual(group.elements(forName: "path").count, result.pieces.count)
    }
}
