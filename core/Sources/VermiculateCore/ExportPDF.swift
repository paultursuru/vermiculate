import CoreGraphics
import Foundation

/// Mesures des traits de coupe, en mm.
enum CropMarks {
    /// Écart avec le fond perdu, pour ne jamais imprimer dans la page.
    static let gap = 2.0
    static let length = 5.0
    /// Espace ajouté tout autour du fond perdu.
    static let margin = gap + length + 2

    /// Les huit traits, en mm depuis le coin haut gauche de la page finale.
    static func lines(width: Double, height: Double, bleed: Double) -> [(CGPoint, CGPoint)] {
        let near = bleed + gap, far = near + length
        var lines = [(CGPoint, CGPoint)]()
        for x in [0, width] {
            lines.append((CGPoint(x: x, y: -far), CGPoint(x: x, y: -near)))
            lines.append((CGPoint(x: x, y: height + near), CGPoint(x: x, y: height + far)))
        }
        for y in [0, height] {
            lines.append((CGPoint(x: -far, y: y), CGPoint(x: -near, y: y)))
            lines.append((CGPoint(x: width + near, y: y), CGPoint(x: width + far, y: y)))
        }
        return lines
    }
}

extension VermiculateResult {
    /// PDF vectoriel, avec les cadres de coupe et de fond perdu. L'encre et les traits de coupe viennent de la recette.
    public func pdfData(whiteBackground: Bool, recipe: VermiculateRecipe? = nil) -> Data? {
        Self.pdfData(pages: [(self, recipe)], whiteBackground: whiteBackground)
    }

    /// Un PDF de plusieurs pages, une par motif et à sa taille réelle. Les recettes vont dans le sujet du document.
    public static func pdfData(pages: [(result: VermiculateResult, recipe: VermiculateRecipe?)],
                               whiteBackground: Bool) -> Data? {
        guard !pages.isEmpty else { return nil }
        var file = PDFFile()
        let catalog = file.reserve(), tree = file.reserve()
        let kids = pages.map { result, recipe in
            result.addPage(to: &file, parent: tree, whiteBackground: whiteBackground, recipe: recipe)
        }
        file.set(catalog, "<< /Type /Catalog /Pages \(tree) 0 R >>")
        file.set(tree, "<< /Type /Pages /Count \(kids.count) /Kids [\(kids.map { "\($0) 0 R" }.joined(separator: " "))] >>")
        let recipes = pages.compactMap(\.recipe).map { $0.json(pretty: false) }
        let subject = recipes.isEmpty ? ""
            : " /Subject " + PDFFile.string(recipes.count == 1 ? recipes[0] : "[" + recipes.joined(separator: ",") + "]")
        let info = file.add("<< /Creator (Vermiculate) /Producer (Vermiculate)\(subject) >>")
        return file.data(root: catalog, info: info)
    }

    private func addPage(to file: inout PDFFile, parent: Int, whiteBackground: Bool, recipe: VermiculateRecipe?) -> Int {
        let n = PDFFile.number, points = 72 / 25.4
        let ink = recipe?.ink
        let cropMarks = recipe?.cropMarks ?? false
        let around = bleed + (cropMarks ? CropMarks.margin : 0)
        let media = CGRect(x: 0, y: 0, width: (width + 2 * around) * points, height: (height + 2 * around) * points)
        let trim = media.insetBy(dx: around * points, dy: around * points)
        let bled = trim.insetBy(dx: -bleed * points, dy: -bleed * points)

        var content = ""
        if isTile {
            // Le pas de répétition pour le nuancier d'Illustrator : un rectangle qui n'est pas peint, derrière le reste.
            content += "\(n(trim.minX)) \(n(trim.minY)) \(n(trim.width)) \(n(trim.height)) re n\n"
        }
        if whiteBackground {
            // En ton direct, le blanc est l'absence de cette encre : aucune autre n'apparaît dans le fichier.
            content += ink == nil ? "1 g\n" : "/Encre cs 0 scn\n"
            content += "\(n(bled.minX)) \(n(bled.minY)) \(n(bled.width)) \(n(bled.height)) re f\n"
        }
        // Le motif est en mm depuis le haut à gauche, le PDF en points depuis le bas à gauche.
        let toMillimetres = "\(String(format: "%.8f", locale: nil, points)) 0 0 \(String(format: "%.8f", locale: nil, -points)) \(n(trim.minX)) \(n(trim.maxY)) cm\n"
        content += "q\n" + toMillimetres
        content += ink == nil ? "0 g\n" : "/Encre cs 1 scn\n"
        if ink?.overprint == true { content += "/Surimpression gs\n" }
        func pair(_ p: CGPoint) -> String { "\(n(p.x)) \(n(p.y))" }
        for piece in exportPieces() {
            for shape in piece {
                content += "\(pair(shape.start)) m\n"
                for segment in shape.segments {
                    switch segment {
                    case .line(let end): content += "\(pair(end)) l\n"
                    case .curve(let c1, let c2, let end): content += "\(pair(c1)) \(pair(c2)) \(pair(end)) c\n"
                    }
                }
                content += "h\n"
            }
            content += "f*\n"
        }
        content += "Q\n"
        if cropMarks {
            // En ton direct, les traits sont sur toutes les plaques, pour les caler ; sinon en noir seul.
            content += "q\n" + toMillimetres + (ink == nil ? "0 G\n" : "/Reperes CS 1 SCN\n") + "\(n(0.25 / points)) w\n"
            for (start, end) in CropMarks.lines(width: width, height: height, bleed: bleed) {
                content += "\(pair(start)) m \(pair(end)) l S\n"
            }
            content += "Q\n"
        }

        var resources = ""
        if let ink {
            resources += "/ColorSpace << /Encre \(Self.separation(PDFFile.name(ink.name), cmyk: ink.cmyk))"
            if cropMarks { resources += " /Reperes \(Self.separation("/All", cmyk: [1, 1, 1, 1]))" }
            resources += " >>"
            if ink.overprint { resources += " /ExtGState << /Surimpression << /Type /ExtGState /OP true /op true /OPM 1 >> >>" }
        }
        func box(_ rect: CGRect) -> String { "[\(n(rect.minX)) \(n(rect.minY)) \(n(rect.maxX)) \(n(rect.maxY))]" }
        let stream = file.add(stream: Data(content.utf8))
        return file.add("<< /Type /Page /Parent \(parent) 0 R /MediaBox \(box(media)) /BleedBox \(box(bled)) "
            + "/TrimBox \(box(trim)) /Resources << \(resources) >> /Contents \(stream) 0 R >>")
    }

    /// Une encre nommée, avec son équivalent quadri pour l'écran.
    private static func separation(_ name: String, cmyk: [Double]) -> String {
        "[/Separation \(name) /DeviceCMYK << /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] "
            + "/C1 [\(cmyk.map(PDFFile.number).joined(separator: " "))] /N 1 >>]"
    }
}
