import CoreGraphics
import XCTest
@testable import VermiculateCore

final class GradientTests: XCTestCase {
    /// Part de noir dans une zone de la page finale, en mm.
    private func black(_ result: VermiculateResult, in area: CGRect) -> Double {
        let bytes = pixels(result, area: area)
        return Double(bytes.filter { $0 < 128 }.count) / Double(bytes.count)
    }

    private func pixels(_ result: VermiculateResult, area: CGRect, scale: Double = 5) -> [UInt8] {
        let columns = Int(area.width * scale), rows = Int(area.height * scale)
        var bytes = [UInt8](repeating: 255, count: columns * rows)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8,
                                    bytesPerRow: columns, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            // Haut de la page en haut de l'image.
            context.translateBy(x: 0, y: Double(rows))
            context.scaleBy(x: scale, y: -scale)
            context.translateBy(x: -area.minX, y: -area.minY)
            context.setFillColor(gray: 0, alpha: 1)
            context.addPath(result.cgPath)
            context.fillPath(using: .evenOdd)
        }
        return bytes
    }

    func testEqualValuesGiveTheUniformDrawing() {
        let pattern = Vermiculate.simulate(VermiculateSettings(width: 60, height: 70, spacing: 6, seed: 42, bleed: 3))
        for black in [0.35, 0.43, 0.5, 0.65] {
            let uniform = Vermiculate.render(pattern, black: black).svg
            for shape in [ThicknessGradient.Shape.linear, .radial] {
                let gradient = ThicknessGradient(shape: shape, end: black, angle: 30, centerX: 0.2)
                XCTAssertEqual(Vermiculate.render(pattern, black: black, gradient: gradient).svg, uniform)
            }
        }
    }

    func testDirectionsAndCentre() {
        func values(_ gradient: ThicknessGradient, _ points: [(Double, Double)]) -> [Double] {
            let progress = gradient.progress(width: 100, height: 200)
            return points.map { progress($0.0, $0.1) }
        }
        func check(_ found: [Double], _ expected: [Double], line: UInt = #line) {
            for (a, b) in zip(found, expected) { XCTAssertEqual(a, b, accuracy: 1e-9, line: line) }
        }
        func linear(_ angle: Double) -> ThicknessGradient { ThicknessGradient(shape: .linear, end: 0.35, angle: angle) }
        check(values(linear(0), [(0, 50), (50, 0), (100, 0)]), [0, 0.5, 1])
        check(values(linear(90), [(0, 200), (0, 100), (0, 0)]), [0, 0.5, 1])
        check(values(linear(-90), [(0, 0), (0, 200)]), [0, 1])
        // En biais, les valeurs extrêmes sont atteintes dans les coins, et ne sont pas dépassées dans le fond perdu.
        check(values(linear(45), [(0, 200), (100, 0), (-5, 205), (105, -5)]), [0, 1, 0, 1])
        let radial = ThicknessGradient(shape: .radial, end: 0.35, centerX: 0, centerY: 0.25)
        check(values(radial, [(0, 50), (100, 200), (105, 205)]), [0, 1, 1])
    }

    func testBlackFollowsTheGradient() {
        let pattern = Vermiculate.simulate(VermiculateSettings(width: 200, height: 200, spacing: 4, seed: 3))
        let top = CGRect(x: 0, y: 0, width: 200, height: 40), bottom = CGRect(x: 0, y: 160, width: 200, height: 40)
        for inverted in [false, true] {
            let linear = Vermiculate.render(pattern, black: 0.35, gradient: .init(shape: .linear, end: 0.65), inverted: inverted)
            XCTAssertEqual(black(linear, in: top), 0.38, accuracy: 0.025)
            XCTAssertEqual(black(linear, in: bottom), 0.62, accuracy: 0.025)
        }
        let radial = Vermiculate.render(pattern, black: 0.65, gradient: .init(shape: .radial, end: 0.35))
        XCTAssertGreaterThan(black(radial, in: CGRect(x: 80, y: 80, width: 40, height: 40)), 0.57)
        XCTAssertLessThan(black(radial, in: CGRect(x: 0, y: 0, width: 40, height: 40)), 0.45)
    }

    func testBleedDoesNotMoveTheGradient() {
        var settings = VermiculateSettings(width: 60, height: 90, spacing: 6, seed: 42)
        let page = CGRect(x: 0, y: 0, width: 60, height: 90)
        let reference = Vermiculate.simulate(settings)
        settings.bleed = 20
        let bled = Vermiculate.simulate(settings)
        for gradient in [ThicknessGradient(shape: .linear, end: 0.35, angle: 30),
                         ThicknessGradient(shape: .radial, end: 0.35, centerX: 0.2, centerY: 0.8)] {
            let a = pixels(Vermiculate.render(reference, black: 0.65, gradient: gradient), area: page)
            let b = pixels(Vermiculate.render(bled, black: 0.65, gradient: gradient), area: page)
            let changed = zip(a, b).filter { ($0 < 128) != ($1 < 128) }.count
            XCTAssertLessThan(Double(changed) / Double(a.count), 0.005)
        }
    }

    func testATileIgnoresTheGradient() {
        let gradient = ThicknessGradient(shape: .linear, end: 0.35)
        let settings = VermiculateSettings(width: 40, height: 40, spacing: 5, seed: 1, tileable: true)
        XCTAssertEqual(Vermiculate.generate(settings, gradient: gradient).svg, Vermiculate.generate(settings).svg)
        XCTAssertNil(VermiculateRecipe(settings: settings, gradient: gradient).gradient)
    }

    func testRecipeSeriesAndNames() throws {
        let gradient = ThicknessGradient(shape: .radial, end: 0.35, angle: 45, centerX: 0.25, centerY: 0.1)
        let recipe = VermiculateRecipe(width: 100, height: 50, spacing: 6, black: 0.5, seed: 7, gradient: gradient)
        XCTAssertEqual(try VermiculateRecipe(json: recipe.json()), recipe)
        XCTAssertNil(try VermiculateRecipe(json: #"{"width":100,"height":50,"spacing":6,"black":0.5,"seed":"7"}"#).gradient)
        XCTAssertEqual(recipe.fileStem(), "vermiculate_100x50mm_6mm_50-35_7")
        XCTAssertEqual(recipe.blackText, "50 → 35 %")
        for (mode, kept) in [(SeriesMode.seeds, true), (.spacing, true), (.black, false), (.tiles, false)] {
            XCTAssertTrue(Series.recipes(from: recipe, mode: mode, count: 3).allSatisfy { ($0.gradient == gradient) == kept })
        }
    }
}
