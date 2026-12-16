import AppKit
import ImageIO
import UniformTypeIdentifiers
import VermiculateCore

/// Un motif de la planche : son dessin et sa légende.
struct SheetEntry: Sendable {
    let result: VermiculateResult
    let caption: String
    let detail: String
}

/// Dessine une planche contact en vectoriel (PDF) ou en image (PNG).
enum ContactSheet {
    /// A4 en points : portrait jusqu'à 3 colonnes, paysage au-delà.
    static func pageSize(columns: Int) -> CGSize {
        columns <= 3 ? CGSize(width: 595.28, height: 841.89) : CGSize(width: 841.89, height: 595.28)
    }

    private static func layout(_ entries: [SheetEntry], columns: Int, paged: Bool) -> ContactSheetLayout {
        let page = pageSize(columns: columns)
        let first = entries[0].result
        let aspect = (first.height + 2 * first.bleed) / (first.width + 2 * first.bleed)
        return ContactSheetLayout(count: entries.count, columns: columns, aspect: aspect,
                                  pageWidth: page.width, pageHeight: paged ? page.height : nil)
    }

    /// PDF vectoriel, sur autant de pages A4 que nécessaire.
    static func pdf(_ entries: [SheetEntry], columns: Int) -> Data? {
        guard !entries.isEmpty else { return nil }
        let layout = layout(entries, columns: columns, paged: true)
        let data = NSMutableData()
        var media = CGRect(origin: .zero, size: layout.pageSize)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &media,
                                      [kCGPDFContextCreator: "Vermiculate"] as CFDictionary) else { return nil }
        for page in 0..<layout.pageCount {
            context.beginPDFPage(nil)
            draw(entries, layout: layout, page: page, in: context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    /// Une seule image, aussi haute que nécessaire, à 300 dpi.
    static func png(_ entries: [SheetEntry], columns: Int) -> Data? {
        guard !entries.isEmpty else { return nil }
        let layout = layout(entries, columns: columns, paged: false)
        let scale = 300.0 / 72
        let width = Int((layout.pageSize.width * scale).rounded()), height = Int((layout.pageSize.height * scale).rounded())
        guard width * height <= 200_000_000,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: scale, y: scale)
        draw(entries, layout: layout, page: 0, in: context)
        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image,
                                   [kCGImagePropertyDPIWidth: 300, kCGImagePropertyDPIHeight: 300] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// Dessine une page ; le contexte a son origine en bas à gauche, la mise en page en haut à gauche.
    private static func draw(_ entries: [SheetEntry], layout: ContactSheetLayout, page: Int, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(origin: .zero, size: layout.pageSize))
        context.translateBy(x: 0, y: layout.pageSize.height)
        context.scaleBy(x: 1, y: -1)

        let graphics = NSGraphicsContext(cgContext: context, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        defer { NSGraphicsContext.restoreGraphicsState() }

        let title: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 7.5, weight: .medium),
                                                    .foregroundColor: NSColor.black]
        let detail: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 6, weight: .regular),
                                                     .foregroundColor: NSColor.darkGray]
        for (index, cell) in layout.cells.enumerated() where cell.page == page {
            let entry = entries[index]
            let result = entry.result
            context.saveGState()
            context.clip(to: cell.image)
            context.translateBy(x: cell.image.minX, y: cell.image.minY)
            context.scaleBy(x: cell.image.width / (result.width + 2 * result.bleed),
                            y: cell.image.height / (result.height + 2 * result.bleed))
            context.translateBy(x: result.bleed, y: result.bleed)
            context.addPath(result.cgPath)
            context.setFillColor(gray: 0, alpha: 1)
            context.fillPath(using: .evenOdd)
            context.restoreGState()

            context.setStrokeColor(gray: 0.6, alpha: 1)
            context.setLineWidth(0.5)
            context.stroke(cell.image)
            entry.caption.draw(in: CGRect(x: cell.caption.minX, y: cell.caption.minY, width: cell.caption.width, height: 10),
                               withAttributes: title)
            entry.detail.draw(in: CGRect(x: cell.caption.minX, y: cell.caption.minY + 10, width: cell.caption.width, height: 10),
                              withAttributes: detail)
        }
    }
}
