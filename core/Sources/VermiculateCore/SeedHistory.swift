import Foundation
import VermiculateCore

/// Un motif revu ou gardé : sa recette complète, pour le rouvrir tel qu'il était.
public struct SeedEntry: Codable, Identifiable, Equatable, Sendable {
    public var recipe: VermiculateRecipe
    public var favourite = false
    public var date = Date()

    public var id: UInt64 { recipe.seed }

    public init(recipe: VermiculateRecipe, favourite: Bool = false, date: Date = Date()) {
        self.recipe = recipe
        self.favourite = favourite
        self.date = date
    }
}

/// Les motifs récents (une trentaine) et les favoris, qui ne s'effacent jamais tout seuls.
public struct SeedHistory: Codable, Equatable, Sendable {
    public static let recentLimit = 30

    public private(set) var entries: [SeedEntry] = []

    public init() {}

    /// Favoris d'abord, puis du plus récent au plus ancien.
    public var sorted: [SeedEntry] {
        entries.sorted { ($0.favourite ? 0 : 1, -$0.date.timeIntervalSince1970) < ($1.favourite ? 0 : 1, -$1.date.timeIntervalSince1970) }
    }

    public func isFavourite(_ seed: UInt64) -> Bool {
        entries.first { $0.recipe.seed == seed }?.favourite ?? false
    }

    /// Note le motif tel qu'il est ; un motif déjà connu garde son étoile.
    public mutating func remember(_ recipe: VermiculateRecipe, at date: Date = Date()) {
        if let index = entries.firstIndex(where: { $0.recipe.seed == recipe.seed }) {
            entries[index].recipe = recipe
            entries[index].date = date
        } else {
            entries.append(SeedEntry(recipe: recipe, date: date))
        }
        trim()
    }

    public mutating func toggleFavourite(_ recipe: VermiculateRecipe) {
        remember(recipe)
        if let index = entries.firstIndex(where: { $0.recipe.seed == recipe.seed }) {
            entries[index].favourite.toggle()
        }
        trim()
    }

    public mutating func forget(_ seed: UInt64) {
        entries.removeAll { $0.recipe.seed == seed }
    }

    public mutating func clearRecent() {
        entries.removeAll { !$0.favourite }
    }

    private mutating func trim() {
        let recent = entries.filter { !$0.favourite }.sorted { $0.date > $1.date }
        let dropped = Set(recent.dropFirst(Self.recentLimit).map(\.id))
        entries.removeAll { dropped.contains($0.id) }
    }
}
