import CoreGraphics
import Foundation

extension VermiculateResult {
    /// PDF vectoriel, avec les cadres de coupe et de fond perdu. L'encre vient de la recette, noir sans elle.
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
        let media = CGRect(x: 0, y: 0, width: (width + 2 * bleed) * points, height: (height + 2 * bleed) * points)
        let trim = media.insetBy(dx: bleed * points, dy: bleed * points)

        var content = ""
        if whiteBackground {
            // En ton direct, le blanc est l'absence de cette encre : aucune autre n'apparaît dans le fichier.
            content += ink == nil ? "1 g\n" : "/Encre cs 0 scn\n"
            content += "\(n(media.minX)) \(n(media.minY)) \(n(media.width)) \(n(media.height)) re f\n"
        }
        // Le motif est en mm depuis le haut à gauche, le PDF en points depuis le bas à gauche.
        content += "q\n\(String(format: "%.8f", locale: nil, points)) 0 0 \(String(format: "%.8f", locale: nil, -points)) \(n(trim.minX)) \(n(trim.maxY)) cm\n"
        content += ink == nil ? "0 g\n" : "/Encre cs 1 scn\n"
        if ink?.overprint == true { content += "/Surimpression gs\n" }
        func pair(_ p: CGPoint) -> String { "\(n(p.x)) \(n(p.y))" }
        for shape in shapes {
            content += "\(pair(shape.start)) m\n"
            for segment in shape.segments {
                switch segment {
                case .line(let end): content += "\(pair(end)) l\n"
                case .curve(let c1, let c2, let end): content += "\(pair(c1)) \(pair(c2)) \(pair(end)) c\n"
                }
            }
            content += "h\n"
        }
        content += shapes.isEmpty ? "Q\n" : "f*\nQ\n"

        var resources = ""
        if let ink {
            resources += "/ColorSpace << /Encre \(Self.separation(PDFFile.name(ink.name), cmyk: ink.cmyk)) >>"
            if ink.overprint { resources += " /ExtGState << /Surimpression << /Type /ExtGState /OP true /op true /OPM 1 >> >>" }
        }
        func box(_ rect: CGRect) -> String { "[\(n(rect.minX)) \(n(rect.minY)) \(n(rect.maxX)) \(n(rect.maxY))]" }
        let stream = file.add(stream: Data(content.utf8))
        return file.add("<< /Type /Page /Parent \(parent) 0 R /MediaBox \(box(media)) /BleedBox \(box(media)) "
            + "/TrimBox \(box(trim)) /Resources << \(resources) >> /Contents \(stream) 0 R >>")
    }

    /// Une encre nommée, avec son équivalent quadri pour l'écran.
    private static func separation(_ name: String, cmyk: [Double]) -> String {
        "[/Separation \(name) /DeviceCMYK << /FunctionType 2 /Domain [0 1] /C0 [0 0 0 0] "
            + "/C1 [\(cmyk.map(PDFFile.number).joined(separator: " "))] /N 1 >>]"
    }
}
