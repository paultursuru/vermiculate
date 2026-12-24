import SwiftUI
import UniformTypeIdentifiers
import VermiculateCore

struct Preview: Sendable {
    let page: NSImage
    let detail: NSImage
    /// Ce que montre chaque image, en mm depuis le coin haut gauche de la page finale.
    let pageArea: CGRect
    let detailArea: CGRect
    /// Dimensions d'une tuile si l'aperçu la répète.
    let tile: CGSize?
}

/// Épaisseurs minimales à vérifier, en mm ; 0 pour ne pas vérifier.
struct ThinLimits: Equatable, Sendable {
    var black: Double
    var white: Double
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
    /// Dégradé d'épaisseur : absent, l'épaisseur est uniforme. `black` en est le départ.
    @Published var gradientShape = ThicknessGradient.Shape(rawValue: stored("gradientShape", "")) {
        didSet { defaults.set(gradientShape?.rawValue ?? "", forKey: "gradientShape") }
    }
    @Published var gradientEnd = stored("gradientEnd", 0.25) { didSet { defaults.set(gradientEnd, forKey: "gradientEnd") } }
    @Published var gradientAngle = stored("gradientAngle", -90.0) { didSet { defaults.set(gradientAngle, forKey: "gradientAngle") } }
    @Published var gradientX = stored("gradientX", 0.5) { didSet { defaults.set(gradientX, forKey: "gradientX") } }
    @Published var gradientY = stored("gradientY", 0.5) { didSet { defaults.set(gradientY, forKey: "gradientY") } }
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
    @Published var spotInk = stored("spotInk", false) { didSet { defaults.set(spotInk, forKey: "spotInk") } }
    @Published var inkName = stored("inkName", "Ton direct") { didSet { defaults.set(inkName, forKey: "inkName") } }
    @Published var inkColor = stored("inkColor", "#E4002B") { didSet { defaults.set(inkColor, forKey: "inkColor") } }
    @Published var inkOverprint = stored("inkOverprint", false) {
        didSet { defaults.set(inkOverprint, forKey: "inkOverprint") }
    }
    @Published var cropMarks = stored("cropMarks", false) { didSet { defaults.set(cropMarks, forKey: "cropMarks") } }
    /// Épaisseurs minimales en mm ; vide, pas de vérification. Elles ne changent pas le motif : la recette les ignore.
    @Published var minimumBlack = stored("minimumBlack", "") { didSet { defaults.set(minimumBlack, forKey: "minimumBlack") } }
    @Published var minimumWhite = stored("minimumWhite", "") { didSet { defaults.set(minimumWhite, forKey: "minimumWhite") } }
    /// Zones trop fines du motif affiché.
    @Published private(set) var thinSpots: [ThinSpot] = []
    @Published private(set) var checkedLimits: ThinLimits?
    @Published var showRepeat = false { didSet { refresh() } }
    @Published private(set) var personalFormats: [CustomFormat] = {
        guard let data = defaults.data(forKey: "personalFormats") else { return [] }
        return (try? JSONDecoder().decode([CustomFormat].self, from: data)) ?? []
    }() {
        didSet { defaults.set(try? JSONEncoder().encode(personalFormats), forKey: "personalFormats") }
    }
    @Published private(set) var history = HistoryFile.load() {
        didSet { HistoryFile.save(history) }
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
    /// Texte du champ du code du motif, validé à la sortie du champ.
    @Published var seedText = ""
    /// Vrai un instant après une copie, pour le dire sur le bouton.
    @Published private(set) var justCopied = false
    init() {
        seedText = String(seed)
        Task.detached(priority: .background) { DraggedFiles.removeOld() }
    }

    private var pattern: VermiculatePattern?
    private var result: VermiculateResult?
    private var rendered: Rendered?
    private var lastUpdate: Task<Void, Never>?

    private struct Rendered: Equatable {
        let black: Double
        let gradient: ThicknessGradient?
        let inverted: Bool
        let repeated: Bool
    }

    private static let maximumCells = 8_000_000.0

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

    /// Nom du format affiché : un format A, un format enregistré, ou « Personnalisé ».
    var formatName: String {
        get {
            if paperSize != .custom { return paperSize.rawValue }
            guard let w = number(width), let h = number(height) else { return PaperSize.custom.rawValue }
            return personalFormats.first {
                ($0.width == w && $0.height == h) || ($0.width == h && $0.height == w)
            }?.name ?? PaperSize.custom.rawValue
        }
        set {
            if let paper = PaperSize(rawValue: newValue) {
                paperSize = paper
            } else if let format = personalFormats.first(where: { $0.name == newValue }) {
                // L'orientation en cours est conservée, comme pour les formats A.
                let landscape = (number(width) ?? 0) > (number(height) ?? 0)
                let (short, long) = (min(format.width, format.height), max(format.width, format.height))
                width = Self.text(landscape ? long : short)
                height = Self.text(landscape ? short : long)
                refresh()
            }
        }
    }

    /// Enregistre les dimensions actuelles sous un nom ; un même nom remplace le format.
    func saveCurrentFormat() {
        guard let w = number(width), let h = number(height), (10...5000).contains(w), (10...5000).contains(h) else {
            message = "Dimensions : 10 à 5000 mm."
            return
        }
        guard let name = askName(title: "Enregistrer le format", message: "Nom du format (\(Self.text(w)) × \(Self.text(h)) mm) :",
                                 initial: "") else { return }
        let reserved = PaperSize.allCases.map(\.rawValue)
        guard !reserved.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            message = "« \(name) » est déjà un nom de format : choisis-en un autre."
            return
        }
        personalFormats.removeAll { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        personalFormats.append(CustomFormat(name: name, width: w, height: h))
    }

    var currentPersonalFormat: String? {
        personalFormats.contains { $0.name == formatName } ? formatName : nil
    }

    func renameCurrentFormat() {
        guard let old = currentPersonalFormat,
              let name = askName(title: "Renommer le format", message: "Nouveau nom :", initial: old),
              name != old, let index = personalFormats.firstIndex(where: { $0.name == old }) else { return }
        guard !(PaperSize.allCases.map(\.rawValue) + personalFormats.map(\.name))
            .contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            message = "Le nom « \(name) » existe déjà."
            return
        }
        personalFormats[index].name = name
    }

    func deleteCurrentFormat() {
        guard let name = currentPersonalFormat else { return }
        personalFormats.removeAll { $0.name == name }
    }

    private static func text(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...2)))
    }

    /// Le dégradé choisi, absent si l'épaisseur est uniforme ou si le motif est une tuile.
    var gradient: ThicknessGradient? {
        guard !tileable, let gradientShape else { return nil }
        return ThicknessGradient(shape: gradientShape, end: gradientEnd, angle: gradientAngle,
                                 centerX: gradientX, centerY: gradientY)
    }

    private static func allowedBlack(_ value: Double) -> Double {
        min(max(value, Vermiculate.blackRange.lowerBound), Vermiculate.blackRange.upperBound)
    }

    /// Reprend un dégradé enregistré ; absent, l'épaisseur redevient uniforme.
    private func setGradient(_ gradient: ThicknessGradient?) {
        gradientShape = gradient?.shape
        guard let gradient else { return }
        gradientEnd = Self.allowedBlack(gradient.end)
        gradientAngle = min(max(gradient.angle, -180), 180)
        gradientX = min(max(gradient.centerX, 0), 1)
        gradientY = min(max(gradient.centerY, 0), 1)
    }

    /// Le préréglage dont tous les réglages sont ceux d'en ce moment, s'il y en a un.
    var presetName: String? {
        (Preset.builtIn + personalPresets).first { preset in
            abs(preset.spacing - spacing) < 0.01 && abs(preset.black - black) < 0.005
                && preset.gradient == gradient && preset.tileable == tileable && preset.inverted == inverted
                && preset.whiteBackground == whiteBackground && preset.format == format.rawValue
                && preset.dpi == dpi
                && (preset.paper == nil || preset.paper == paperSize.rawValue)
                && (preset.bleed == nil || tileable || preset.bleed == bleed)
        }?.name
    }

    /// Applique un style ; le code du motif reste celui du motif en cours.
    func applyPreset(named name: String) {
        guard let preset = (Preset.builtIn + personalPresets).first(where: { $0.name == name }) else { return }
        spacing = preset.spacing
        black = preset.black
        setGradient(preset.gradient)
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
                            paper: paperSize == .custom ? nil : paperSize.rawValue, bleed: bleed, gradient: gradient)
        personalPresets.removeAll { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        personalPresets.append(preset)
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

    /// Change de code, après avoir noté le motif qu'on quitte avec ses réglages d'alors.
    private func setSeed(_ value: UInt64, remembering: Bool = true) {
        if remembering { remember() }
        seed = value
        seedText = String(value)
        Task { await update() }
    }

    /// Applique le code tapé ; un texte invalide rétablit le code courant.
    func applySeedText() {
        let text = seedText.trimmingCharacters(in: .whitespaces)
        guard text != String(seed) else { return }
        if let value = UInt64(text) {
            setSeed(value)
        } else {
            seedText = String(seed)
            message = "Code du motif : un entier de 0 à \(UInt64.max)."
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

    /// Les épaisseurs saisies, absentes si le texte est refusé.
    private var thinLimits: ThinLimits? {
        func limit(_ text: String) -> Double? {
            let text = text.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return 0 }
            return number(text).flatMap { (0...5).contains($0) ? $0 : nil }
        }
        guard let black = limit(minimumBlack), let white = limit(minimumWhite) else { return nil }
        return ThinLimits(black: black, white: white)
    }

    /// Résultat de la vérification. Ce n'est pas `message`, qui bloque l'export.
    var thinWarning: (text: String, isProblem: Bool)? {
        guard let limits = thinLimits else { return ("Épaisseur minimale : 0 à 5 mm.", true) }
        guard limits == checkedLimits, limits.black > 0 || limits.white > 0 else { return nil }
        let lines = [(true, limits.black, "noir"), (false, limits.white, "blanc")].compactMap { isBlack, limit, name -> String? in
            let spots = thinSpots.filter { $0.isBlack == isBlack }
            guard let thinnest = spots.first else { return nil }
            func millimetres(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2))) + "\u{A0}mm" }
            let least = thinnest.width < 0.01 ? "moins de 0,01\u{A0}mm" : millimetres(thinnest.width)
            return "\(spots.count) zone\(spots.count > 1 ? "s" : "") en \(name) sous \(millimetres(limit)), la plus fine : \(least)."
        }
        if lines.isEmpty { return ("Rien de plus fin dans la page.", false) }
        return (lines.joined(separator: "\n") + " L'export reste possible.", true)
    }

    /// Le ton direct choisi, absent si le motif est en noir.
    var ink: SpotInk? {
        spotInk ? SpotInk(name: inkName, color: inkColor, overprint: inkOverprint) : nil
    }

    /// Les réglages qui, avec le code du motif, redessinent le même motif.
    var recipe: VermiculateRecipe? {
        guard ink?.problem == nil else { return nil }
        return settings.map { VermiculateRecipe(settings: $0, inverted: inverted, ink: ink, cropMarks: cropMarks,
                                                 gradient: gradient) }
    }

    func copyCode() {
        copy(String(seed))
    }

    /// Écrit les réglages et le code du motif dans un fichier .json choisi.
    func saveSettingsFile() {
        guard let recipe else {
            message = ink?.problem ?? "Dimensions : 10 à 5000 mm. Fond perdu : 0 à 50 mm."
            return
        }
        Task {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = recipe.fileStem() + ".json"
            guard await panel.begin() == .OK, let url = panel.url else { return }
            do {
                try Data(recipe.json().utf8).write(to: url, options: .atomic)
            } catch {
                message = "Impossible d'écrire le fichier : \(error.localizedDescription)"
            }
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// Lit des réglages enregistrés (ou un simple code) dans le presse-papiers.
    func pasteRecipe() {
        let text = (NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = UInt64(text) {
            setSeed(value)
            return
        }
        do {
            apply(try VermiculateRecipe(json: text))
        } catch let error as VermiculateError {
            message = "Presse-papiers : \(error.localizedDescription)"
        } catch {
            message = "Le presse-papiers ne contient ni réglages enregistrés ni code de motif."
        }
    }

    /// Rouvre un motif depuis un fichier de réglages (.json) ou un SVG exporté par Vermiculate.
    func openRecipeFile() {
        Task {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.json, .svg]
            panel.allowsMultipleSelection = false
            panel.message = "Choisis un fichier de réglages (.json) ou un SVG exporté par Vermiculate"
            guard await panel.begin() == .OK, let url = panel.url,
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return }
            var json = text
            if url.pathExtension.lowercased() == "svg" {
                guard let start = text.range(of: "<!-- vermiculate-recipe "),
                      let end = text.range(of: " -->", range: start.upperBound..<text.endIndex) else {
                    message = "Ce SVG ne contient pas de réglages Vermiculate."
                    return
                }
                json = String(text[start.upperBound..<end.lowerBound])
            }
            do {
                apply(try VermiculateRecipe(json: json))
            } catch let error as VermiculateError {
                message = "« \(url.lastPathComponent) » : \(error.localizedDescription)"
            } catch {
                message = "« \(url.lastPathComponent) » n'est pas un fichier de réglages Vermiculate."
            }
        }
    }

    /// Reprend tous les réglages enregistrés, code du motif compris.
    func apply(_ recipe: VermiculateRecipe) {
        remember()
        func text(_ value: Double) -> String { value.formatted(.number.grouping(.never).precision(.fractionLength(0...2))) }
        width = text(recipe.width)
        height = text(recipe.height)
        spacing = min(max(recipe.spacing, 3), 15)
        black = Self.allowedBlack(recipe.black)
        setGradient(recipe.gradient)
        tileable = recipe.tileable
        inverted = recipe.inverted
        bleed = text(recipe.bleed)
        cropMarks = recipe.cropMarks
        spotInk = recipe.ink != nil
        if let ink = recipe.ink {
            inkName = ink.name
            inkColor = ink.color
            inkOverprint = ink.overprint
        }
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
        guard message == nil, let recipe else { return nil }
        return recipe.fileStem() + "." + format.rawValue
    }

    var exportOptions: ExportOptions {
        ExportOptions(format: format, whiteBackground: whiteBackground, dpi: Double(dpi), sidecar: writeRecipeFile)
    }

    func write(to url: URL) async {
        await update()
        guard message == nil, let result else { return }
        let options = exportOptions
        let recipe = recipe
        if let problem = Exporter.problem(with: result, options: options) {
            message = problem
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            try await Task.detached {
                try Exporter.write(result, recipe: recipe, to: url, options: options)
            }.value
            remember()
        } catch {
            message = "Impossible d'écrire le fichier : \(error.localizedDescription)"
        }
    }

    /// Le motif affiché, absent s'il ne correspond pas encore aux réglages ou si l'export est refusé.
    var currentExport: PatternExport? {
        guard !isWorking, message == nil, let recipe, var wanted = settings, let result else { return nil }
        wanted.black = 0.5
        guard pattern?.settings == wanted, rendered?.black == black, rendered?.gradient == gradient, rendered?.inverted == inverted,
              Exporter.problem(with: result, options: exportOptions) == nil else { return nil }
        return PatternExport(result: result, recipe: recipe, options: exportOptions)
    }

    /// Place le motif en PDF dans le presse-papiers.
    func copyPattern() {
        Task {
            await update()
            guard message == nil, let recipe, let result else { return }
            let export = PatternExport(result: result, recipe: recipe, options: exportOptions)
            isWorking = true
            let data = await Task.detached(priority: .userInitiated) { export.pdfForClipboard() }.value
            isWorking = false
            guard let data else {
                message = "Impossible de copier le motif."
                return
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setData(data, forType: .pdf)
            remember()
            justCopied = true
            try? await Task.sleep(for: .seconds(2))
            justCopied = false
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
        message = ink?.problem
        wanted.black = 0.5 // l'épaisseur ne fait pas partie du dessin
        let target = Rendered(black: black, gradient: gradient, inverted: inverted, repeated: tileable && showRepeat)
        let reusable = pattern?.settings == wanted ? pattern : nil
        if reusable != nil && target == rendered {
            await checkThinness()
            return
        }

        isWorking = true
        defer { isWorking = false }
        let drawing = wanted
        let (newPattern, newResult, newPreview) = await Task.detached(priority: .userInitiated) {
            let pattern = reusable ?? Vermiculate.simulate(drawing)
            let result = Vermiculate.render(pattern, black: target.black, gradient: target.gradient, inverted: target.inverted)
            return (pattern, result, Preview(page: draw(result, detail: false, repeated: target.repeated),
                                             detail: draw(result, detail: true, repeated: target.repeated),
                                             pageArea: drawnArea(result, detail: false, repeated: target.repeated),
                                             detailArea: drawnArea(result, detail: true, repeated: target.repeated),
                                             tile: target.repeated ? CGSize(width: result.width, height: result.height) : nil))
        }.value
        pattern = newPattern
        result = newResult
        preview = newPreview
        rendered = target
        checkedLimits = nil
        thinSpots = []
        await checkThinness()
    }

    /// Mesure le motif affiché, si les épaisseurs saisies ne l'ont pas déjà été.
    private func checkThinness() async {
        guard let result, let limits = thinLimits, limits != checkedLimits else { return }
        isWorking = true
        defer { isWorking = false }
        let tileable = tileable
        thinSpots = await Task.detached(priority: .userInitiated) {
            result.thinSpots(black: limits.black, white: limits.white, tileable: tileable)
        }.value
        checkedLimits = limits
    }
}

/// La partie du motif visible dans un aperçu, en mm : la page débord compris, ou un carré de 100 mm au centre.
func drawnArea(_ result: VermiculateResult, detail: Bool, repeated: Bool) -> CGRect {
    let copies = repeated ? 2.0 : 1
    let page = CGRect(x: -result.bleed, y: -result.bleed,
                      width: (result.width + 2 * result.bleed) * copies,
                      height: (result.height + 2 * result.bleed) * copies)
    let side = min(100, page.width, page.height)
    return detail ? CGRect(x: page.midX - side / 2, y: page.midY - side / 2, width: side, height: side) : page
}

/// Image d'aperçu : la page (débord compris), ou un carré de 100 mm au centre.
/// `repeated` assemble 2 × 2 tuiles pour montrer le raccord ; `pixels` est le grand côté de l'image.
func draw(_ result: VermiculateResult, detail: Bool, repeated: Bool, pixels: Double = 1400) -> NSImage {
    let copies = repeated ? 2 : 1
    let area = drawnArea(result, detail: detail, repeated: repeated)
    let scale = pixels / max(area.width, area.height)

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
