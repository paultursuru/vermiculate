import SwiftUI
import UniformTypeIdentifiers
import VermiculateCore

struct Preview: Sendable {
    let page: NSImage
    let detail: NSImage
}

enum FileFormat: String, CaseIterable, Identifiable, Sendable {
    case svg, pdf, png
    var id: String { rawValue }
    var type: UTType {
        switch self {
        case .svg: return .svg
        case .pdf: return .pdf
        case .png: return .png
        }
    }
}

enum PaperSize: String, CaseIterable, Identifiable {
    case a4 = "A4", a3 = "A3", a2 = "A2", a1 = "A1", custom = "Personnalisé"
    var id: String { rawValue }
    /// Largeur et hauteur en portrait, en mm.
    var millimetres: (Int, Int)? {
        switch self {
        case .a4: return (210, 297)
        case .a3: return (297, 420)
        case .a2: return (420, 594)
        case .a1: return (594, 841)
        case .custom: return nil
        }
    }
}

private let defaults = UserDefaults.standard

private func stored<T>(_ key: String, _ fallback: T) -> T {
    defaults.object(forKey: key) as? T ?? fallback
}

@MainActor
final class Model: ObservableObject {
    // Tous les réglages sont mémorisés, pas le tirage.
    @Published var width = stored("width", "420") { didSet { defaults.set(width, forKey: "width") } }
    @Published var height = stored("height", "594") { didSet { defaults.set(height, forKey: "height") } }
    @Published var spacing = stored("spacing", 6.0) { didSet { defaults.set(spacing, forKey: "spacing") } }
    @Published var black = stored("black", 0.5) { didSet { defaults.set(black, forKey: "black") } }
    @Published var tileable = stored("tileable", false) { didSet { defaults.set(tileable, forKey: "tileable") } }
    @Published var inverted = stored("inverted", false) { didSet { defaults.set(inverted, forKey: "inverted") } }
    @Published var bleed = stored("bleed", "0") { didSet { defaults.set(bleed, forKey: "bleed") } }
    @Published var whiteBackground = stored("whiteBackground", false) {
        didSet { defaults.set(whiteBackground, forKey: "whiteBackground") }
    }
    @Published var format = FileFormat(rawValue: stored("format", "svg")) ?? .svg {
        didSet { defaults.set(format.rawValue, forKey: "format") }
    }
    @Published var dpi = stored("dpi", 300) { didSet { defaults.set(dpi, forKey: "dpi") } }
    @Published var writeRecipeFile = stored("writeRecipeFile", false) {
        didSet { defaults.set(writeRecipeFile, forKey: "writeRecipeFile") }
    }
    @Published var showRepeat = false { didSet { refresh() } }
    @Published private(set) var history: SeedHistory = {
        guard let data = defaults.data(forKey: "seedHistory") else { return SeedHistory() }
        return (try? JSONDecoder().decode(SeedHistory.self, from: data)) ?? SeedHistory()
    }() {
        didSet { defaults.set(try? JSONEncoder().encode(history), forKey: "seedHistory") }
    }
    @Published private(set) var personalPresets: [Preset] = {
        guard let data = defaults.data(forKey: "personalPresets") else { return [] }
        return (try? JSONDecoder().decode([Preset].self, from: data)) ?? []
    }() {
        didSet { defaults.set(try? JSONEncoder().encode(personalPresets), forKey: "personalPresets") }
    }

    @Published private(set) var preview: Preview?
    @Published private(set) var isWorking = false
    @Published var message: String?

    @Published private(set) var seed = UInt64.random(in: .min ... .max)
    /// Texte du champ de graine, validé à la sortie du champ.
    @Published var seedText = ""
    init() {
        seedText = String(seed)
    }

    private var pattern: VermiculatePattern?
    private var result: VermiculateResult?
    private var rendered: Rendered?
    private var lastUpdate: Task<Void, Never>?

    private struct Rendered: Equatable {
        let black: Double
        let inverted: Bool
        let repeated: Bool
    }

    private static let maximumCells = 8_000_000.0
    private static let maximumPixels = 200_000_000

    var paperSize: PaperSize {
        get {
            PaperSize.allCases.first {
                guard let (w, h) = $0.millimetres else { return false }
                return (width == "\(w)" && height == "\(h)") || (width == "\(h)" && height == "\(w)")
            } ?? .custom
        }
        set {
            guard let (w, h) = newValue.millimetres else { return }
            let landscape = (number(width) ?? 0) > (number(height) ?? 0)
            width = "\(landscape ? h : w)"
            height = "\(landscape ? w : h)"
            refresh()
        }
    }

    /// Le préréglage dont tous les réglages sont ceux d'en ce moment, s'il y en a un.
    var presetName: String? {
        (Preset.builtIn + personalPresets).first { preset in
            abs(preset.spacing - spacing) < 0.01 && abs(preset.black - black) < 0.005
                && preset.tileable == tileable && preset.inverted == inverted
                && preset.whiteBackground == whiteBackground && preset.format == format.rawValue
                && preset.dpi == dpi
                && (preset.paper == nil || preset.paper == paperSize.rawValue)
                && (preset.bleed == nil || tileable || preset.bleed == bleed)
        }?.name
    }

    /// Applique un style ; la graine reste celle du motif en cours.
    func applyPreset(named name: String) {
        guard let preset = (Preset.builtIn + personalPresets).first(where: { $0.name == name }) else { return }
        spacing = preset.spacing
        black = preset.black
        tileable = preset.tileable
        inverted = preset.inverted
        whiteBackground = preset.whiteBackground
        format = FileFormat(rawValue: preset.format) ?? .svg
        dpi = preset.dpi
        if let paper = preset.paper.flatMap(PaperSize.init(rawValue:)) { paperSize = paper }
        if let bleed = preset.bleed { self.bleed = bleed }
        refresh()
    }

    /// Le préréglage personnel qui correspond aux réglages, s'il y en a un.
    var currentPersonalPreset: String? {
        presetName.flatMap { name in personalPresets.contains { $0.name == name } ? name : nil }
    }

    /// Garde les réglages actuels sous un nom ; un même nom remplace le préréglage personnel.
    func saveCurrentAsPreset() {
        guard let name = askName(title: "Enregistrer le style", message: "Nom du préréglage :", initial: "") else { return }
        guard !Preset.builtIn.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            message = "« \(name) » est un préréglage fourni : choisis un autre nom."
            return
        }
        let preset = Preset(name: name, spacing: spacing, black: black, tileable: tileable, inverted: inverted,
                            whiteBackground: whiteBackground, format: format.rawValue, dpi: dpi,
                            paper: paperSize == .custom ? nil : paperSize.rawValue, bleed: bleed)
        personalPresets.removeAll { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        personalPresets.append(preset)
        objectWillChange.send()
    }

    func renameCurrentPreset() {
        guard let old = currentPersonalPreset,
              let name = askName(title: "Renommer le préréglage", message: "Nouveau nom :", initial: old),
              name != old, let index = personalPresets.firstIndex(where: { $0.name == old }) else { return }
        guard !(Preset.builtIn + personalPresets).contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            message = "Le nom « \(name) » existe déjà."
            return
        }
        personalPresets[index].name = name
    }

    func deleteCurrentPreset() {
        guard let name = currentPersonalPreset else { return }
        personalPresets.removeAll { $0.name == name }
    }

    private func askName(title: String, message: String, initial: String) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Enregistrer")
        alert.addButton(withTitle: "Annuler")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = initial
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    func swapOrientation() {
        (width, height) = (height, width)
        refresh()
    }

    private func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }

    private var settings: VermiculateSettings? {
        guard let w = number(width), let h = number(height),
              (10...5000).contains(w), (10...5000).contains(h) else { return nil }
        let margin = tileable ? 0 : number(bleed) ?? -1
        guard (0...50).contains(margin) else { return nil }
        return VermiculateSettings(width: w, height: h, spacing: spacing, black: black, seed: seed,
                                 bleed: margin, tileable: tileable)
    }

    func random() {
        setSeed(.random(in: .min ... .max))
    }

    /// Change de graine, après avoir noté le motif qu'on quitte avec ses réglages d'alors.
    private func setSeed(_ value: UInt64, remembering: Bool = true) {
        if remembering { remember() }
        seed = value
        seedText = String(value)
        Task { await update() }
    }

    /// Applique la graine tapée ; un texte invalide rétablit la graine courante.
    func applySeedText() {
        let text = seedText.trimmingCharacters(in: .whitespaces)
        guard text != String(seed) else { return }
        if let value = UInt64(text) {
            setSeed(value)
        } else {
            seedText = String(seed)
            message = "Graine : un entier de 0 à \(UInt64.max)."
        }
    }

    /// Garde le motif courant dans l'historique, avec les réglages d'en ce moment.
    func remember() {
        guard let recipe else { return }
        history.remember(recipe)
    }

    var isFavourite: Bool { history.isFavourite(seed) }

    func toggleFavourite() {
        guard let recipe else { return }
        history.toggleFavourite(recipe)
    }

    func restore(_ entry: SeedEntry) {
        apply(entry.recipe)
    }

    func toggleFavourite(_ entry: SeedEntry) {
        history.toggleFavourite(entry.recipe)
    }

    func forget(_ entry: SeedEntry) {
        history.forget(entry.id)
    }

    func clearRecent() {
        history.clearRecent()
    }

    /// Les réglages qui, avec la graine, redessinent le même motif.
    var recipe: VermiculateRecipe? {
        settings.map { VermiculateRecipe(settings: $0, inverted: inverted) }
    }

    func copySeed() {
        copy(String(seed))
    }

    func copyRecipe() {
        guard let recipe else {
            message = "Dimensions : 10 à 5000 mm. Fond perdu : 0 à 50 mm."
            return
        }
        copy(recipe.json())
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Lit une recette (ou une simple graine) dans le presse-papiers.
    func pasteRecipe() {
        let text = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = UInt64(text) {
            setSeed(value)
        } else if let recipe = try? VermiculateRecipe(json: text) {
            apply(recipe)
        } else {
            message = "Le presse-papiers ne contient ni recette ni graine."
        }
    }

    /// Reprend tous les réglages d'une recette, graine comprise.
    func apply(_ recipe: VermiculateRecipe) {
        remember()
        func text(_ value: Double) -> String { value.formatted(.number.grouping(.never).precision(.fractionLength(0...2))) }
        width = text(recipe.width)
        height = text(recipe.height)
        spacing = min(max(recipe.spacing, 3), 15)
        black = min(max(recipe.black, 0.35), 0.65)
        tileable = recipe.tileable
        inverted = recipe.inverted
        bleed = text(recipe.bleed)
        setSeed(recipe.seed, remembering: false)
    }

    func refresh() {
        Task { await update() }
    }

    /// Demande où enregistrer, puis écrit le fichier.
    func save() {
        Task {
            await update()
            guard let name = fileName else { return }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [format.type]
            panel.nameFieldStringValue = name
            guard await panel.begin() == .OK, let url = panel.url else { return }
            await write(to: url)
        }
    }

    /// Nom proposé, absent si les réglages sont refusés.
    var fileName: String? {
        guard message == nil, let settings = pattern?.settings, let rendered else { return nil }
        let base = String(format: "vermiculate_%gx%gmm_%gmm_%d_%04d", settings.width, settings.height,
                          settings.spacing, Int((rendered.black * 100).rounded()), Int(settings.seed % 10000))
        return base + (settings.tileable ? "_tuile" : "") + "." + format.rawValue
    }

    func write(to url: URL) async {
        await update()
        guard message == nil, let result else { return }
        let format = format, white = whiteBackground, dpi = Double(dpi)
        let recipe = recipe, sidecar = writeRecipeFile
        if format == .png {
            let size = result.pixelSize(dpi: dpi)
            guard size.width * size.height <= Self.maximumPixels else {
                message = "PNG trop grand : choisis 150 dpi, ou le SVG ou le PDF."
                return
            }
        }
        isWorking = true
        defer { isWorking = false }
        do {
            try await Task.detached {
                let data: Data?
                switch format {
                case .svg: data = Data(result.svg(whiteBackground: white, recipe: recipe).utf8)
                case .pdf: data = result.pdfData(whiteBackground: white, recipe: recipe)
                case .png: data = result.pngData(dpi: dpi, whiteBackground: white, recipe: recipe)
                }
                guard let data else { throw CocoaError(.fileWriteUnknown) }
                try data.write(to: url, options: .atomic)
                if sidecar, let recipe {
                    try Data(recipe.json().utf8).write(to: url.deletingPathExtension().appendingPathExtension("json"),
                                                       options: .atomic)
                }
            }.value
            remember()
        } catch {
            message = "Impossible d'écrire le fichier : \(error.localizedDescription)"
        }
    }

    /// Les calculs se suivent : Save attend celui qui est déjà en cours.
    private func update() async {
        let previous = lastUpdate
        let next = Task {
            await previous?.value
            await compute()
        }
        lastUpdate = next
        await next.value
    }

    /// Recalcule seulement ce qui a changé : le dessin, ou les contours.
    private func compute() async {
        guard var wanted = settings else {
            message = "Dimensions : 10 à 5000 mm. Fond perdu : 0 à 50 mm."
            return
        }
        guard Vermiculate.cellCount(wanted) <= Self.maximumCells else {
            message = "Format trop grand pour cette densité : augmente l'espacement."
            return
        }
        message = nil
        wanted.black = 0.5 // l'épaisseur ne fait pas partie du dessin
        let target = Rendered(black: black, inverted: inverted, repeated: tileable && showRepeat)
        let reusable = pattern?.settings == wanted ? pattern : nil
        if reusable != nil && target == rendered { return }

        isWorking = true
        defer { isWorking = false }
        let drawing = wanted
        let (newPattern, newResult, newPreview) = await Task.detached(priority: .userInitiated) {
            let pattern = reusable ?? Vermiculate.simulate(drawing)
            let result = Vermiculate.render(pattern, black: target.black, inverted: target.inverted)
            return (pattern, result, Preview(page: draw(result, detail: false, repeated: target.repeated),
                                             detail: draw(result, detail: true, repeated: target.repeated)))
        }.value
        pattern = newPattern
        result = newResult
        preview = newPreview
        rendered = target
    }
}

/// Image d'aperçu : la page (débord compris), ou un carré de 100 mm au centre.
/// `repeated` assemble 2 × 2 tuiles pour montrer le raccord.
private func draw(_ result: VermiculateResult, detail: Bool, repeated: Bool) -> NSImage {
    let copies = repeated ? 2 : 1
    let page = CGRect(x: -result.bleed, y: -result.bleed,
                      width: (result.width + 2 * result.bleed) * Double(copies),
                      height: (result.height + 2 * result.bleed) * Double(copies))
    let side = min(100, page.width, page.height)
    let area = detail ? CGRect(x: page.midX - side / 2, y: page.midY - side / 2, width: side, height: side) : page
    let scale = 1400 / max(area.width, area.height)

    let size = CGSize(width: (area.width * scale).rounded(), height: (area.height * scale).rounded())
    let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                            bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(origin: .zero, size: size))
    // Le SVG a son origine en haut à gauche, Core Graphics en bas.
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: -area.minX, y: -area.minY)
    context.setFillColor(gray: 0, alpha: 1)
    let path = result.cgPath
    for row in 0..<copies {
        for column in 0..<copies {
            context.saveGState()
            context.translateBy(x: result.width * Double(column), y: result.height * Double(row))
            context.addPath(path)
            context.fillPath(using: .evenOdd)
            context.restoreGState()
        }
    }
    return NSImage(cgImage: context.makeImage()!, size: size)
}
