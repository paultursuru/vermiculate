import XCTest
@testable import VermiculateCore

final class RecipeTests: XCTestCase {
    func testRoundTripKeepsTheFullSeed() throws {
        let recipe = VermiculateRecipe(width: 420, height: 594, spacing: 6.5, black: 0.55,
                                       seed: .max, bleed: 3, tileable: false, inverted: true)
        for pretty in [true, false] {
            XCTAssertEqual(try VermiculateRecipe(json: recipe.json(pretty: pretty)), recipe)
        }
        XCTAssertTrue(recipe.json().contains("\"18446744073709551615\""))
    }

    func testSeedAsNumberIsAccepted() throws {
        let json = #"{"width":100,"height":100,"spacing":6,"black":0.5,"seed":42}"#
        let recipe = try VermiculateRecipe(json: json)
        XCTAssertEqual(recipe.seed, 42)
        XCTAssertFalse(recipe.tileable)
    }

    func testInvalidRecipesAreRefused() {
        XCTAssertThrowsError(try VermiculateRecipe(json: "bonjour"))
        XCTAssertThrowsError(try VermiculateRecipe(json: #"{"width":1,"height":1,"spacing":6,"black":0.5,"seed":"abc"}"#))
        XCTAssertThrowsError(try VermiculateRecipe(json: #"{"format":"autre","width":1,"height":1,"spacing":6,"black":0.5,"seed":"1"}"#))
    }

    func testSettingsRoundingAndTileableBleed() {
        var settings = VermiculateSettings(width: 210, height: 297, spacing: 6, black: 0.55000000000000004,
                                           seed: 7, bleed: 5, tileable: true)
        XCTAssertEqual(VermiculateRecipe(settings: settings).bleed, 0)
        settings.tileable = false
        let recipe = VermiculateRecipe(settings: settings)
        XCTAssertEqual(recipe.bleed, 5)
        XCTAssertEqual(recipe.settings, settings)
    }

    func testSameRecipeGivesSameDrawing() {
        let recipe = VermiculateRecipe(width: 30, height: 30, spacing: 5, black: 0.5, seed: 12345)
        let a = Vermiculate.generate(recipe.settings), b = Vermiculate.generate(recipe.settings)
        XCTAssertEqual(a.svg, b.svg)
    }
}

final class EmbeddedRecipeTests: XCTestCase {
    func testRecipeIsEmbeddedInEveryFormat() throws {
        let recipe = VermiculateRecipe(width: 30, height: 30, spacing: 5, black: 0.5, seed: .max)
        let result = Vermiculate.generate(recipe.settings)
        let json = recipe.json(pretty: false)

        XCTAssertTrue(result.svg(whiteBackground: false, recipe: recipe).contains(json))
        XCTAssertFalse(result.svg.contains("vermiculate-recipe"))

        let pdf = try XCTUnwrap(result.pdfData(whiteBackground: false, recipe: recipe))
        XCTAssertTrue(String(decoding: pdf, as: UTF8.self).contains("18446744073709551615"))

        let png = try XCTUnwrap(result.pngData(dpi: 72, whiteBackground: false, recipe: recipe))
        XCTAssertTrue(String(decoding: png, as: UTF8.self).contains("18446744073709551615"))
    }
}
