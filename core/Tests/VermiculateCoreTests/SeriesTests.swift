import XCTest
@testable import VermiculateCore

final class SeriesTests: XCTestCase {
    private let base = VermiculateRecipe(width: 420, height: 594, spacing: 6, black: 0.5, seed: 99, bleed: 3)

    func testSeedsKeepTheSettingsAndTheFirstSeed() {
        let recipes = Series.recipes(from: base, mode: .seeds, count: 12)
        XCTAssertEqual(recipes.count, 12)
        XCTAssertEqual(recipes[0], base)
        XCTAssertEqual(Set(recipes.map(\.seed)).count, 12)
        XCTAssertTrue(recipes.allSatisfy { $0.spacing == 6 && $0.black == 0.5 && $0.bleed == 3 })
        XCTAssertEqual(recipes, Series.recipes(from: base, mode: .seeds, count: 12))
    }

    func testBlackGoesFromLightToDarkWithOneSeed() {
        let recipes = Series.recipes(from: base, mode: .black, count: 7)
        XCTAssertEqual(recipes.first?.black, 0.35)
        XCTAssertEqual(recipes.last?.black, 0.65)
        XCTAssertEqual(recipes.map(\.black), recipes.map(\.black).sorted())
        XCTAssertEqual(Set(recipes.map(\.seed)), [99])
    }

    func testSpacingStaysInTheLimits() {
        let recipes = Series.recipes(from: base, mode: .spacing, count: 5)
        XCTAssertEqual(recipes.first?.spacing, 3)
        XCTAssertEqual(recipes.last?.spacing, 12)
        let wide = Series.recipes(from: VermiculateRecipe(width: 100, height: 100, spacing: 14, black: 0.5, seed: 1),
                                  mode: .spacing, count: 3)
        XCTAssertTrue(wide.allSatisfy { Series.spacingRange.contains($0.spacing) })
    }

    func testTilesAreAllTileableWithoutBleed() {
        let recipes = Series.recipes(from: base, mode: .tiles, count: 4)
        XCTAssertTrue(recipes.allSatisfy { $0.tileable && $0.bleed == 0 && $0.width == 420 })
        XCTAssertEqual(Set(recipes.map(\.seed)).count, 4)
    }

    func testASingleOrEmptySeriesIsValid() {
        XCTAssertEqual(Series.recipes(from: base, mode: .seeds, count: 0).count, 1)
        XCTAssertEqual(Series.recipes(from: base, mode: .black, count: 1).first?.black, 0.5)
    }

    func testFileStemsAreUniqueAndKeepTheFullSeed() {
        let recipes = Series.recipes(from: base, mode: .seeds, count: 12)
        let stems = recipes.enumerated().map { $1.fileStem(series: $0 + 1) }
        XCTAssertEqual(Set(stems).count, 12)
        XCTAssertEqual(stems[0], "vermiculate_serie_01_420x594mm_6mm_50_99")
        XCTAssertEqual(VermiculateRecipe(width: 100, height: 50.5, spacing: 4.5, black: 0.42, seed: 7,
                                         tileable: true, inverted: true).fileStem(),
                       "vermiculate_100x50.5mm_4.5mm_42_7_tuile_inverse")
    }
}
