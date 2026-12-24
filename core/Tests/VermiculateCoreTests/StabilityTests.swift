import CoreGraphics
import XCTest
@testable import VermiculateCore

final class StabilityTests: XCTestCase {
    /// La zone centrale de `width` × `height` mm, en noir et blanc, à `scale` pixels par mm.
    private func pixels(_ result: VermiculateResult, width: Double, height: Double,
                        scale: Double = 10) -> [Bool] {
        let columns = Int(width * scale), rows = Int(height * scale)
        var bytes = [UInt8](repeating: 255, count: columns * rows)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8,
                                    bytesPerRow: columns, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: (width - result.width) / 2, y: (height - result.height) / 2)
            context.setFillColor(gray: 0, alpha: 1)
            context.addPath(result.cgPath)
            context.fillPath(using: .evenOdd)
        }
        return bytes.map { $0 < 128 }
    }

    private func difference(_ a: [Bool], _ b: [Bool]) -> Double {
        Double(zip(a, b).filter { $0 != $1 }.count) / Double(a.count)
    }

    /// Vrai si un bloc de 0,5 mm a entièrement changé : un trait ajouté ou disparu, qu'un pourcentage cacherait.
    private func hasLocalChange(_ a: [Bool], _ b: [Bool], columns: Int) -> Bool {
        let rows = a.count / columns, side = 5
        for y in stride(from: 0, through: rows - side, by: 3) {
            for x in stride(from: 0, through: columns - side, by: 3) {
                let changed = (0..<side * side).allSatisfy {
                    let n = (y + $0 / side) * columns + x + $0 % side
                    return a[n] != b[n]
                }
                if changed { return true }
            }
        }
        return false
    }

    /// Seuls les points simplifiés des contours bougent, dans leur tolérance : bien moins de 1 % des pixels.
    private let tolerance = 0.005

    func testBleedKeepsTheDrawingInThePage() {
        var settings = VermiculateSettings(width: 60, height: 70, spacing: 6, seed: 42)
        let reference = Vermiculate.simulate(settings)
        for bleed in [3.0, 10] {
            settings.bleed = bleed
            assertSameDrawing(reference, Vermiculate.simulate(settings), width: 60, height: 70)
        }
    }

    func testALargerPageKeepsTheCommonDrawingUpToTheEdge() {
        var settings = VermiculateSettings(width: 60, height: 70, spacing: 6, seed: 7)
        let reference = Vermiculate.simulate(settings)
        for (width, height) in [(70.0, 70.0), (63.7, 81.3)] {
            (settings.width, settings.height) = (width, height)
            assertSameDrawing(reference, Vermiculate.simulate(settings), width: 60, height: 70)
        }
    }

    private func assertSameDrawing(_ a: VermiculatePattern, _ b: VermiculatePattern, width: Double, height: Double,
                                   file: StaticString = #filePath, line: UInt = #line) {
        for (black, inverted) in [(0.5, false), (0.4, false), (0.62, true)] {
            let first = pixels(Vermiculate.render(a, black: black, inverted: inverted), width: width, height: height)
            let second = pixels(Vermiculate.render(b, black: black, inverted: inverted), width: width, height: height)
            XCTAssertLessThan(difference(first, second), tolerance, file: file, line: line)
            XCTAssertFalse(hasLocalChange(first, second, columns: Int(width * 10)), file: file, line: line)
        }
    }

    func testBlackAndSpacingStayCloseToTheRequest() {
        let pattern = Vermiculate.simulate(VermiculateSettings(width: 148, height: 148, spacing: 6, seed: 3))
        for black in [0.2, 0.25, 0.35, 0.42, 0.5, 0.65, 0.8] {
            let result = Vermiculate.render(pattern, black: black)
            let drawn = pixels(result, width: 148, height: 148, scale: 4)
            XCTAssertEqual(Double(drawn.filter { $0 }.count) / Double(drawn.count), black, accuracy: 0.02)
            XCTAssertEqual(result.measuredSpacing, 6, accuracy: 0.4)
        }
    }

    /// Les motifs enregistrés ne doivent pas bouger. Si une empreinte change, il faut augmenter `engineVersion`.
    func testSavedDrawingsAreUnchanged() {
        func fingerprint(_ settings: VermiculateSettings, inverted: Bool = false) -> String {
            // Les contours seuls, triés : leur rangement dans le fichier ne compte pas.
            let svg = Vermiculate.generate(settings, inverted: inverted).svg
            let contours = svg.components(separatedBy: " d=\"").dropFirst()
                .flatMap { $0.prefix { $0 != "\"" }.split(separator: "Z") }.sorted().joined(separator: "Z")
            return String(contours.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }, radix: 16)
        }
        XCTAssertEqual(fingerprint(.init(width: 60, height: 40, spacing: 6, black: 0.5, seed: 1)),
                       "3c8533e69a32dbdd")
        XCTAssertEqual(fingerprint(.init(width: 51.3, height: 47.7, spacing: 4.5, black: 0.4, seed: .max, bleed: 3)), "5153bed8140872d9")
        XCTAssertEqual(fingerprint(.init(width: 60, height: 40, spacing: 6, black: 0.5, seed: 1, tileable: true)),
                       "b68d8a38a04248d0")
    }
}

final class VersionTests: XCTestCase {
    func testUnknownVersionsAreRefusedEvenWithOtherFields() throws {
        XCTAssertThrowsError(try VermiculateRecipe(json: #"{"format":"vermiculate-recipe","version":99,"page":{}}"#)) {
            XCTAssertEqual($0 as? VermiculateError, .unknownVersion(99))
        }
        let recipe = VermiculateRecipe(width: 100, height: 100, spacing: 6, black: 0.5, seed: 42)
        XCTAssertTrue(recipe.json(pretty: false).contains(#""version":3"#))
        XCTAssertEqual(try VermiculateRecipe(json: recipe.json()), recipe)
    }
}
