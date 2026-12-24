import CoreGraphics
import XCTest
@testable import VermiculateCore

final class PDFTests: XCTestCase {
    private func recipe(_ ink: SpotInk? = nil) -> VermiculateRecipe {
        VermiculateRecipe(width: 40, height: 30, spacing: 5, black: 0.5, seed: 8, bleed: 3, ink: ink)
    }

    private func document(_ recipe: VermiculateRecipe, white: Bool = false) throws -> CGPDFDocument {
        let data = try XCTUnwrap(Vermiculate.generate(recipe.settings).pdfData(whiteBackground: white, recipe: recipe))
        return try XCTUnwrap(CGPDFDocument(CGDataProvider(data: data as CFData)!))
    }

    private func content(_ page: CGPDFPage) throws -> String {
        var stream: CGPDFStreamRef?
        XCTAssertTrue(CGPDFDictionaryGetStream(try XCTUnwrap(page.dictionary), "Contents", &stream))
        var format = CGPDFDataFormat.raw
        return String(decoding: try XCTUnwrap(CGPDFStreamCopyData(try XCTUnwrap(stream), &format)) as Data, as: UTF8.self)
    }

    private func resource(_ page: CGPDFPage, _ kind: String) -> CGPDFDictionaryRef? {
        var resources: CGPDFDictionaryRef?, result: CGPDFDictionaryRef?
        guard let dictionary = page.dictionary, CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources),
              let resources, CGPDFDictionaryGetDictionary(resources, kind, &result) else { return nil }
        return result
    }

    /// La page rendue par Core Graphics, en niveaux de rouge, vert et bleu.
    private func rendered(_ page: CGPDFPage, scale: Double = 4) -> (pixels: [UInt8], width: Int, height: Int) {
        let box = page.getBoxRect(.mediaBox)
        let width = Int(box.width * scale), height = Int(box.height * scale)
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        pixels.withUnsafeMutableBytes {
            let context = CGContext(data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.scaleBy(x: scale, y: scale)
            context.drawPDFPage(page)
        }
        return (pixels, width, height)
    }

    func testBlackStaysBlackOnlyWithOrWithoutWhite() throws {
        for white in [false, true] {
            let page = try XCTUnwrap(document(recipe(), white: white).page(at: 1))
            XCTAssertNil(resource(page, "ColorSpace"))
            let operators = try content(page).split(separator: "\n").filter { $0.hasSuffix(" g") || $0.contains(" rg") || $0.contains(" k") }
            XCTAssertEqual(operators, white ? ["1 g", "0 g"] : ["0 g"])
        }
    }

    func testSpotInkIsTheOnlyInk() throws {
        let page = try XCTUnwrap(document(recipe(SpotInk(name: "Doré à chaud (n° 2)", color: "#C09030")), white: true).page(at: 1))
        let spaces = try XCTUnwrap(resource(page, "ColorSpace"))
        XCTAssertEqual(CGPDFDictionaryGetCount(spaces), 1)
        var space: CGPDFArrayRef?, name: UnsafePointer<CChar>?
        XCTAssertTrue(CGPDFDictionaryGetArray(spaces, "Encre", &space))
        XCTAssertTrue(CGPDFArrayGetName(try XCTUnwrap(space), 1, &name))
        XCTAssertEqual(String(cString: try XCTUnwrap(name)), "Doré à chaud (n° 2)")
        let content = try content(page)
        XCTAssertFalse(content.split(separator: "\n").contains { $0.hasSuffix(" g") })
        XCTAssertTrue(content.contains("/Encre cs 0 scn"))
        XCTAssertTrue(content.contains("/Encre cs 1 scn"))
    }

    func testOverprintIsOptional() throws {
        for overprint in [false, true] {
            let page = try XCTUnwrap(document(recipe(SpotInk(name: "Vernis", color: "#808080", overprint: overprint))).page(at: 1))
            XCTAssertEqual(resource(page, "ExtGState") != nil, overprint)
            XCTAssertEqual(try content(page).contains("/Surimpression gs"), overprint)
        }
    }

    func testBoxesAndDrawingMatchThePNG() throws {
        let recipe = recipe(), points = 72 / 25.4
        let page = try XCTUnwrap(document(recipe).page(at: 1))
        XCTAssertEqual(page.getBoxRect(.mediaBox).width, 46 * points, accuracy: 0.001)
        XCTAssertEqual(page.getBoxRect(.trimBox).minX, 3 * points, accuracy: 0.001)
        XCTAssertEqual(page.getBoxRect(.trimBox).height, 30 * points, accuracy: 0.001)

        let (pdf, width, height) = rendered(page)
        var expected = [UInt8](repeating: 255, count: width * height)
        expected.withUnsafeMutableBytes {
            let context = CGContext(data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
            context.scaleBy(x: 4, y: 4)
            context.translateBy(x: 0, y: 36 * points)
            context.scaleBy(x: points, y: -points)
            context.translateBy(x: 3, y: 3)
            context.addPath(Vermiculate.generate(recipe.settings).cgPath)
            context.fillPath(using: .evenOdd)
        }
        let different = (0..<width * height).filter { (pdf[$0 * 4] < 128) != (expected[$0] < 128) }.count
        XCTAssertLessThan(Double(different) / Double(width * height), 0.002)
    }

    func testCropMarksStayOutsideTheBleedAndKeepTheBoxes() throws {
        let points = 72 / 25.4
        for bleed in [0.0, 3] {
            for ink in [nil, SpotInk(name: "Vernis", color: "#0000FF")] {
                var recipe = recipe(ink)
                recipe.bleed = bleed
                recipe.cropMarks = true
                let page = try XCTUnwrap(document(recipe, white: true).page(at: 1))
                let media = page.getBoxRect(.mediaBox), bled = page.getBoxRect(.bleedBox), trim = page.getBoxRect(.trimBox)
                XCTAssertEqual(trim.width, 40 * points, accuracy: 0.001)
                XCTAssertEqual(trim.height, 30 * points, accuracy: 0.001)
                XCTAssertEqual(bled.width, (40 + 2 * bleed) * points, accuracy: 0.001)
                XCTAssertEqual(trim.minX - bled.minX, bleed * points, accuracy: 0.001)
                XCTAssertEqual(bled.minX, CropMarks.margin * points, accuracy: 0.001)
                XCTAssertEqual(media.midX, trim.midX, accuracy: 0.001)

                // Hors du fond perdu, l'encre n'apparaît que dans le prolongement des bords de coupe.
                let scale = 4.0
                let (pixels, width, height) = rendered(page, scale: scale)
                var marked = 0
                for y in 0..<height {
                    for x in 0..<width where pixels[(y * width + x) * 4] < 200 {
                        let p = CGPoint(x: (Double(x) + 0.5) / scale, y: (Double(height - y) - 0.5) / scale)
                        if bled.insetBy(dx: -1, dy: -1).contains(p) { continue }
                        marked += 1
                        let distance = [abs(p.x - trim.minX), abs(p.x - trim.maxX), abs(p.y - trim.minY), abs(p.y - trim.maxY)].min()!
                        XCTAssertLessThan(distance, 0.5)
                    }
                }
                XCTAssertGreaterThan(marked, 8 * 10)
                XCTAssertEqual(try content(page).contains("/Reperes CS"), ink != nil)
            }
        }
    }

    func testCropMarksInAMultiPagePDFAndTheRecipe() throws {
        var recipe = recipe()
        XCTAssertFalse(recipe.cropMarks)
        recipe.cropMarks = true
        XCTAssertEqual(try VermiculateRecipe(json: recipe.json()), recipe)
        let result = Vermiculate.generate(recipe.settings)
        let data = try XCTUnwrap(VermiculateResult.pdfData(pages: [(result, recipe), (result, recipe)], whiteBackground: false))
        let document = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        for number in 1...2 {
            let page = try XCTUnwrap(document.page(at: number))
            XCTAssertEqual(try content(page).components(separatedBy: " l S").count - 1, 8)
            XCTAssertGreaterThan(page.getBoxRect(.mediaBox).width, page.getBoxRect(.bleedBox).width)
        }
    }

    func testInkNames() {
        for name in ["", "  ", "All", "none", "Black", "a\nb", String(repeating: "é", count: 60)] {
            XCTAssertNotNil(SpotInk(name: name, color: "#000000").problem, name)
        }
        XCTAssertNil(SpotInk(name: "PANTONE 185 C", color: "#E4002B").problem)
    }

    func testInkSurvivesTheRecipeAndTheSVGComment() throws {
        let recipe = recipe(SpotInk(name: #"Blanc --> "de" soutien é 🎨 \ ---"#, color: "#FFFFFF", overprint: true))
        for pretty in [true, false] {
            XCTAssertEqual(try VermiculateRecipe(json: recipe.json(pretty: pretty)), recipe)
        }
        let svg = Vermiculate.generate(recipe.settings).svg(whiteBackground: false, recipe: recipe)
        XCTAssertNoThrow(try XMLDocument(xmlString: svg))
        XCTAssertEqual(svg.components(separatedBy: "-->").count, 2)
        // Les anciens fichiers n'ont pas d'encre : le motif est noir.
        XCTAssertNil(try VermiculateRecipe(json: #"{"width":9,"height":9,"spacing":6,"black":0.5,"seed":"1"}"#).ink)
    }
}
