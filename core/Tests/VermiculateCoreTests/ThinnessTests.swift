import CoreGraphics
import XCTest
@testable import VermiculateCore

final class ThinnessTests: XCTestCase {
    private func rectangle(_ x: Double, _ y: Double, _ width: Double, _ height: Double, hole: Bool = false) -> VermiculateShape {
        var corners = [CGPoint(x: x, y: y), CGPoint(x: x + width, y: y), CGPoint(x: x + width, y: y + height), CGPoint(x: x, y: y + height)]
        if hole { corners.reverse() }
        return VermiculateShape(start: corners[0], segments: (corners.dropFirst() + [corners[0]]).map { .line($0) })
    }

    private func result(_ shapes: [VermiculateShape], bleed: Double = 0) -> VermiculateResult {
        VermiculateResult(width: 40, height: 40, bleed: bleed, shapes: shapes, pointCount: 0, measuredSpacing: 6)
    }

    func testABandOfKnownWidth() throws {
        let band = result([rectangle(10, 10, 0.4, 20)])
        let spots = band.thinSpots(black: 0.5, white: 0)
        XCTAssertFalse(spots.isEmpty)
        XCTAssertTrue(spots.allSatisfy { $0.isBlack && abs($0.width - 0.4) < 1e-6 && abs($0.position.x - 10.2) < 1e-6 })
        XCTAssertEqual(band.thinSpots(black: 0.3, white: 5), [])
        XCTAssertEqual(band.thinSpots(black: 0, white: 0), [])
    }

    func testWhiteBetweenTwoShapesAndInsideAHole() {
        let gap = result([rectangle(10, 10, 5, 20), rectangle(15.3, 10, 5, 20)])
        XCTAssertTrue(gap.thinSpots(black: 0.5, white: 0.2).isEmpty)
        let spots = gap.thinSpots(black: 0.5, white: 0.4)
        XCTAssertFalse(spots.isEmpty)
        XCTAssertTrue(spots.allSatisfy { !$0.isBlack && abs($0.width - 0.3) < 1e-6 })

        let hole = result([rectangle(10, 10, 20, 20), rectangle(20, 12, 0.3, 16, hole: true)])
        XCTAssertEqual(Set(hole.thinSpots(black: 0.5, white: 0.5).map(\.isBlack)), [false])
    }

    func testThePageEdgeIsNotAContour() {
        // La forme continue au-delà de la page : 0,2 mm visibles ne font pas un trait de 0,2 mm.
        XCTAssertEqual(result([rectangle(0, 10, 0.2, 20)]).thinSpots(black: 0.5, white: 0.5), [])
        // Une zone fine dans le fond perdu sera coupée.
        XCTAssertEqual(result([rectangle(-2, 10, 0.2, 20)], bleed: 3).thinSpots(black: 0.5, white: 0.5), [])
    }

    func testATileContinuesOnTheOtherSide() {
        let tile = result([rectangle(0, 10, 0.2, 20), rectangle(39.9, 10, 0.1, 20)])
        XCTAssertEqual(tile.thinSpots(black: 0.5, white: 0).count, 0)
        let spots = tile.thinSpots(black: 0.5, white: 0, tileable: true)
        XCTAssertFalse(spots.isEmpty)
        XCTAssertTrue(spots.allSatisfy { abs($0.width - 0.3) < 1e-6 })
    }

    func testRealPatterns() {
        for inverted in [false, true] {
            let result = Vermiculate.generate(VermiculateSettings(width: 100, height: 100, spacing: 6, black: 0.4, seed: 2),
                                              inverted: inverted)
            // Avec 40 % de noir, les traits font environ 2,4 mm et les blancs 3,6 mm.
            XCTAssertTrue(result.thinSpots(black: 0.05, white: 0.05).isEmpty)
            let black = result.thinSpots(black: 2, white: 0).count, white = result.thinSpots(black: 0, white: 2).count
            XCTAssertGreaterThan(black, white)
        }
    }
}
