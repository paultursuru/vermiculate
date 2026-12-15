import XCTest
@testable import VermiculateCore

final class SeedHistoryTests: XCTestCase {
    private func recipe(_ seed: UInt64, black: Double = 0.5) -> VermiculateRecipe {
        VermiculateRecipe(width: 100, height: 100, spacing: 6, black: black, seed: seed)
    }

    func testRememberingTheSameSeedUpdatesItsSettings() {
        var history = SeedHistory()
        history.remember(recipe(1, black: 0.4))
        history.remember(recipe(1, black: 0.6))
        XCTAssertEqual(history.entries.count, 1)
        XCTAssertEqual(history.entries[0].recipe.black, 0.6)
    }

    func testFavouritesSurviveTheLimitAndSortFirst() {
        var history = SeedHistory()
        history.remember(recipe(0))
        history.toggleFavourite(recipe(0))
        for seed in 1...UInt64(SeedHistory.recentLimit + 10) {
            history.remember(recipe(seed), at: Date(timeIntervalSince1970: Double(seed)))
        }
        XCTAssertTrue(history.isFavourite(0))
        XCTAssertEqual(history.entries.filter { !$0.favourite }.count, SeedHistory.recentLimit)
        XCTAssertEqual(history.sorted.first?.recipe.seed, 0)
        // Le plus récent vient juste après les favoris.
        XCTAssertEqual(history.sorted[1].recipe.seed, UInt64(SeedHistory.recentLimit + 10))
    }

    func testToggleAddsAnUnknownSeedAndClearKeepsFavourites() {
        var history = SeedHistory()
        history.toggleFavourite(recipe(5))
        XCTAssertTrue(history.isFavourite(5))
        history.remember(recipe(6))
        history.clearRecent()
        XCTAssertEqual(history.entries.map(\.recipe.seed), [5])
        history.toggleFavourite(recipe(5))
        XCTAssertFalse(history.isFavourite(5))
        history.forget(5)
        XCTAssertTrue(history.entries.isEmpty)
    }

    func testSurvivesEncoding() throws {
        var history = SeedHistory()
        history.toggleFavourite(recipe(.max))
        let decoded = try JSONDecoder().decode(SeedHistory.self, from: JSONEncoder().encode(history))
        XCTAssertEqual(decoded, history)
    }
}
