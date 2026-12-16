import SwiftUI
import VermiculateCore

extension SeriesMode {
    var title: String {
        switch self {
        case .seeds: return "Plusieurs graines"
        case .black: return "Épaisseur, du clair au foncé"
        case .spacing: return "Densité, du serré au large"
        case .tiles: return "Tuiles répétables"
        }
    }

    var explanation: String {
        switch self {
        case .seeds: return "Mêmes réglages, un dessin différent par motif. Le premier est le motif actuel."
        case .black: return "Même dessin, de 35 % à 65 % de noir. Un seul calcul."
        case .spacing: return "Même graine, de la moitié au double de la densité actuelle (3 à 15 mm)."
        case .tiles: return "Motifs répétables de mêmes dimensions, sans fond perdu."
        }
    }
}

/// Une série de variations autour d'un motif, calculées l'une après l'autre.
@MainActor
final class SeriesModel: ObservableObject {
    struct Item: Identifiable {
        let id: Int
        let recipe: VermiculateRecipe
        let pattern: VermiculatePattern
        let thumbnail: NSImage
        var number: Int { id + 1 }
    }

    /// Au-delà, la mémoire des dessins gardés pour l'export devient excessive.
    private static let maximumCells = 60_000_000.0

    let base: VermiculateRecipe
    let options: ExportOptions

    @Published var mode = SeriesMode.seeds
    @Published var count = 12
    @Published private(set) var items: [Item] = []
    @Published private(set) var isGenerating = false
    @Published private(set) var isExporting = false
    @Published private(set) var progress = 0
    @Published private(set) var total = 0
    @Published var message: String?

    private var generation: Task<Void, Never>?

    init(base: VermiculateRecipe, options: ExportOptions) {
        self.base = base
        self.options = options
    }

    var isBusy: Bool { isGenerating || isExporting }

    /// Le dessin ne dépend pas de l'épaisseur : on le calcule avec 50 % et on règle le seuil ensuite.
    private static func drawing(_ recipe: VermiculateRecipe) -> VermiculateSettings {
        var settings = recipe.settings
        settings.black = 0.5
        return settings
    }

    func generate() {
        let recipes = Series.recipes(from: base, mode: mode, count: count)
        var simulated = [VermiculateSettings]()
        for recipe in recipes where !simulated.contains(Self.drawing(recipe)) { simulated.append(Self.drawing(recipe)) }
        guard simulated.allSatisfy({ Vermiculate.cellCount($0) <= 8_000_000 }),
              simulated.reduce(0, { $0 + Vermiculate.cellCount($1) }) <= Self.maximumCells else {
            message = "Série trop lourde pour cette densité : moins de motifs, ou un espacement plus grand."
            return
        }
        message = nil
        items = []
        progress = 0
        total = recipes.count
        isGenerating = true
        generation = Task {
            var previous: VermiculatePattern?
            for (index, recipe) in recipes.enumerated() {
                if Task.isCancelled { break }
                let wanted = Self.drawing(recipe)
                let reusable = previous?.settings == wanted ? previous : nil
                let (pattern, thumbnail) = await Task.detached(priority: .userInitiated) {
                    let pattern = reusable ?? Vermiculate.simulate(wanted)
                    let result = Vermiculate.render(pattern, black: recipe.black, inverted: recipe.inverted)
                    return (pattern, draw(result, detail: false, repeated: false, pixels: 420))
                }.value
                previous = pattern
                items.append(Item(id: index, recipe: recipe, pattern: pattern, thumbnail: thumbnail))
                progress = index + 1
            }
            isGenerating = false
        }
    }

    func cancel() {
        generation?.cancel()
    }

    /// Un fichier par motif dans un dossier choisi, avec la recette complète dans le nom et dans le fichier.
    func exportAll() {
        let chosen = items
        guard !chosen.isEmpty else { return }
        Task {
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.prompt = "Exporter ici"
            panel.message = "Dossier pour les \(chosen.count) fichiers de la série"
            guard await panel.begin() == .OK, let folder = panel.url else { return }
            await export(chosen, to: folder)
        }
    }

    func export(_ chosen: [Item], to folder: URL) async {
        isExporting = true
        progress = 0
        total = chosen.count
        message = nil
        defer { isExporting = false }
        let options = options
        for item in chosen {
            let name = item.recipe.fileStem(series: item.number) + "." + options.format.rawValue
            let url = folder.appendingPathComponent(name)
            do {
                try await Task.detached(priority: .userInitiated) {
                    let result = Vermiculate.render(item.pattern, black: item.recipe.black, inverted: item.recipe.inverted)
                    if let problem = Exporter.problem(with: result, options: options) { throw ExportError(problem) }
                    try Exporter.write(result, recipe: item.recipe, to: url, options: options)
                }.value
            } catch {
                message = "Arrêt à \(name) : \((error as? ExportError)?.text ?? error.localizedDescription)"
                return
            }
            progress += 1
        }
        message = "\(chosen.count) fichiers enregistrés dans « \(folder.lastPathComponent) »."
    }
}

struct ExportError: Error {
    let text: String
    init(_ text: String) { self.text = text }
}
