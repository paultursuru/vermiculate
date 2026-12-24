import SwiftUI
import UniformTypeIdentifiers
import VermiculateCore

extension SeriesMode {
    var title: String {
        switch self {
        case .seeds: return "Autres codes de motif"
        case .black: return "Épaisseur, du clair au foncé"
        case .spacing: return "Densité, du serré au large"
        case .tiles: return "Tuiles répétables"
        }
    }

    var explanation: String {
        switch self {
        case .seeds: return "Mêmes réglages, un dessin différent par motif. Le premier est le motif actuel."
        case .black: return "Même dessin, de 35 % à 65 % de noir, sans dégradé. Un seul calcul."
        case .spacing: return "Même code de motif, de la moitié au double de la densité actuelle (3 à 15 mm)."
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
    /// Colonnes de la grille, et de la planche contact exportée.
    @Published var columns = 4
    @Published var selection = Set<Int>()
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
        selection = []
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
                    let result = Vermiculate.render(pattern, black: recipe.black, gradient: recipe.gradient, inverted: recipe.inverted)
                    return (pattern, draw(result, detail: false, repeated: false, pixels: 420))
                }.value
                previous = pattern
                items.append(Item(id: index, recipe: recipe, pattern: pattern, thumbnail: thumbnail))
                progress = index + 1
            }
            isGenerating = false
        }
    }

    /// Les motifs sélectionnés, ou toute la série tant que rien n'est sélectionné.
    var chosen: [Item] {
        selection.isEmpty ? items : items.filter { selection.contains($0.id) }
    }

    func toggle(_ item: Item) {
        if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
    }

    func cancel() {
        generation?.cancel()
    }

    /// Un fichier par motif dans un dossier choisi, avec les réglages et le code complet dans le nom et dans le fichier.
    func exportFiles() {
        let chosen = chosen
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

    /// Planche contact : tous les motifs choisis sur une page, avec leurs réglages dessous.
    func saveSheet(png: Bool) {
        let chosen = chosen, columns = columns
        guard !chosen.isEmpty else { return }
        save(named: "vermiculate_planche_\(chosen.count)_motifs", type: png ? .png : .pdf) { url in
            let entries = try await self.entries(of: chosen)
            guard let data = await Task.detached(priority: .userInitiated, operation: {
                png ? ContactSheet.png(entries, columns: columns) : ContactSheet.pdf(entries, columns: columns)
            }).value else { throw ExportError("la planche est trop grande : moins de motifs ou de colonnes.") }
            try data.write(to: url, options: .atomic)
        }
    }

    /// Un seul PDF avec un motif par page, à sa taille réelle, fond perdu compris.
    func saveMultipagePDF() {
        let chosen = chosen, white = options.whiteBackground
        guard !chosen.isEmpty else { return }
        save(named: "vermiculate_serie_\(chosen.count)_motifs", type: .pdf) { url in
            let entries = try await self.entries(of: chosen)
            let recipes = chosen.map(\.recipe)
            guard let data = await Task.detached(priority: .userInitiated, operation: {
                VermiculateResult.pdfData(pages: zip(entries, recipes).map { ($0.result, $1) }, whiteBackground: white)
            }).value else { throw ExportError("impossible de créer le PDF.") }
            try data.write(to: url, options: .atomic)
        }
    }

    /// Les motifs à leur taille réelle, calculés l'un après l'autre, avec leur légende.
    private func entries(of chosen: [Item]) async throws -> [SheetEntry] {
        progress = 0
        total = chosen.count
        var entries = [SheetEntry]()
        for item in chosen {
            let recipe = item.recipe
            let result = await Task.detached(priority: .userInitiated) {
                Vermiculate.render(item.pattern, black: recipe.black, gradient: recipe.gradient, inverted: recipe.inverted)
            }.value
            let size = "\(recipe.width.formatted(.number.grouping(.never))) × \(recipe.height.formatted(.number.grouping(.never))) mm"
            let spacing = recipe.spacing.formatted(.number.precision(.fractionLength(0...1)))
            entries.append(SheetEntry(
                result: result,
                caption: "\(item.number) · \(size) · \(spacing) mm · \(recipe.blackText)"
                    + (recipe.tileable ? " · tuile" : "") + (recipe.inverted ? " · inversé" : ""),
                detail: "code \(recipe.seed)"))
            progress += 1
        }
        return entries
    }

    private func save(named name: String, type: UTType, write: @escaping (URL) async throws -> Void) {
        Task {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [type]
            panel.nameFieldStringValue = name + "." + (type.preferredFilenameExtension ?? "pdf")
            guard await panel.begin() == .OK, let url = panel.url else { return }
            isExporting = true
            message = nil
            defer { isExporting = false }
            do {
                try await write(url)
                message = "« \(url.lastPathComponent) » enregistré."
            } catch {
                message = "Échec : \((error as? ExportError)?.text ?? error.localizedDescription)"
            }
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
                    let result = Vermiculate.render(item.pattern, black: item.recipe.black, gradient: item.recipe.gradient,
                                                   inverted: item.recipe.inverted)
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
