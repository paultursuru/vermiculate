import Foundation
import VermiculateCore

/// Les choix de fichier qui ne font pas partie du dessin.
struct ExportOptions: Sendable {
    var format: FileFormat
    var whiteBackground: Bool
    var dpi: Double
    /// Écrit aussi les réglages et le code du motif dans un fichier .json à côté.
    var sidecar: Bool
}

enum Exporter {
    static let maximumPixels = 200_000_000

    /// Message d'erreur si le PNG est trop grand pour la mémoire.
    static func problem(with result: VermiculateResult, options: ExportOptions) -> String? {
        guard options.format == .png else { return nil }
        let size = result.pixelSize(dpi: options.dpi)
        return size.width * size.height <= maximumPixels ? nil : "PNG trop grand : choisis 150 dpi, ou le SVG ou le PDF."
    }

    static func data(_ result: VermiculateResult, recipe: VermiculateRecipe?, options: ExportOptions) -> Data? {
        switch options.format {
        case .svg: return Data(result.svg(whiteBackground: options.whiteBackground, recipe: recipe).utf8)
        case .pdf: return result.pdfData(whiteBackground: options.whiteBackground, recipe: recipe)
        case .png: return result.pngData(dpi: options.dpi, whiteBackground: options.whiteBackground, recipe: recipe)
        }
    }

    /// Écrit le fichier, et les réglages à côté si c'est demandé.
    static func write(_ result: VermiculateResult, recipe: VermiculateRecipe?, to url: URL,
                      options: ExportOptions) throws {
        guard let data = data(result, recipe: recipe, options: options) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
        if options.sidecar, let recipe {
            try Data(recipe.json().utf8).write(to: url.deletingPathExtension().appendingPathExtension("json"),
                                               options: .atomic)
        }
    }
}
