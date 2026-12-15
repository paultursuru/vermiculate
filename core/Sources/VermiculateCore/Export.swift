import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension VermiculateResult {
    /// Les formes en mm, origine en haut à gauche de la page finale.
    public var cgPath: CGPath {
        let path = CGMutablePath()
        for shape in shapes {
            path.move(to: shape.start)
            for segment in shape.segments {
                switch segment {
                case .line(let end): path.addLine(to: end)
                case .curve(let c1, let c2, let end): path.addCurve(to: end, control1: c1, control2: c2)
                }
            }
            path.closeSubpath()
        }
        return path
    }

    /// Remplit un contexte de `size` unités avec la page, débord compris.
    private func draw(in context: CGContext, size: CGSize, whiteBackground: Bool) {
        if whiteBackground {
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(origin: .zero, size: size))
        }
        // Core Graphics a son origine en bas à gauche.
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: size.width / (width + 2 * bleed), y: -size.height / (height + 2 * bleed))
        context.translateBy(x: bleed, y: bleed)
        context.addPath(cgPath)
        context.setFillColor(gray: 0, alpha: 1)
        context.fillPath(using: .evenOdd)
    }

    /// PDF vectoriel, avec les cadres de coupe et de fond perdu.
    public func pdfData(whiteBackground: Bool, recipe: VermiculateRecipe? = nil) -> Data? {
        Self.pdfData(pages: [(self, recipe)], whiteBackground: whiteBackground)
    }

    /// Un PDF de plusieurs pages, une par motif et à sa taille réelle. Les recettes vont dans le sujet du document.
    public static func pdfData(pages: [(result: VermiculateResult, recipe: VermiculateRecipe?)],
                               whiteBackground: Bool) -> Data? {
        guard !pages.isEmpty else { return nil }
        let data = NSMutableData()
        var info: [CFString: Any] = [kCGPDFContextCreator: "Vermiculate"]
        let recipes = pages.compactMap(\.recipe).map { $0.json(pretty: false) }
        if !recipes.isEmpty { info[kCGPDFContextSubject] = recipes.count == 1 ? recipes[0] : "[" + recipes.joined(separator: ",") + "]" }
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: nil, info as CFDictionary) else { return nil }
        let points = 72 / 25.4
        for (result, _) in pages {
            var media = CGRect(x: 0, y: 0, width: (result.width + 2 * result.bleed) * points,
                               height: (result.height + 2 * result.bleed) * points)
            var trim = media.insetBy(dx: result.bleed * points, dy: result.bleed * points)
            let boxes = [
                kCGPDFContextMediaBox: Data(bytes: &media, count: MemoryLayout<CGRect>.size),
                kCGPDFContextBleedBox: Data(bytes: &media, count: MemoryLayout<CGRect>.size),
                kCGPDFContextTrimBox: Data(bytes: &trim, count: MemoryLayout<CGRect>.size),
            ]
            context.beginPDFPage(boxes as CFDictionary)
            result.draw(in: context, size: media.size, whiteBackground: whiteBackground)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    public func pixelSize(dpi: Double) -> (width: Int, height: Int) {
        (Int(((width + 2 * bleed) / 25.4 * dpi).rounded()), Int(((height + 2 * bleed) / 25.4 * dpi).rounded()))
    }

    /// PNG à la résolution demandée, inscrite dans le fichier.
    public func pngData(dpi: Double, whiteBackground: Bool, recipe: VermiculateRecipe? = nil) -> Data? {
        let size = pixelSize(dpi: dpi)
        let space = whiteBackground ? CGColorSpaceCreateDeviceGray() : CGColorSpace(name: CGColorSpace.sRGB)!
        let alpha = whiteBackground ? CGImageAlphaInfo.none : .premultipliedLast
        guard let context = CGContext(data: nil, width: size.width, height: size.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: alpha.rawValue) else { return nil }
        draw(in: context, size: CGSize(width: size.width, height: size.height), whiteBackground: whiteBackground)
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        var properties: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi]
        if let recipe {
            properties[kCGImagePropertyPNGDictionary] = [kCGImagePropertyPNGDescription: recipe.json(pretty: false)]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
