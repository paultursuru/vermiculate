import CoreGraphics
import XCTest
@testable import VermiculateCore

final class ContactSheetTests: XCTestCase {
    func testOnePageGrowsToFitAllRows() {
        let layout = ContactSheetLayout(count: 12, columns: 4, aspect: 1.4, pageWidth: 842, pageHeight: nil)
        XCTAssertEqual(layout.pageCount, 1)
        XCTAssertEqual(layout.cells.count, 12)
        XCTAssertTrue(layout.cells.allSatisfy { $0.page == 0 })
        let last = layout.cells[11]
        XCTAssertLessThanOrEqual(last.caption.maxY, layout.pageSize.height)
        XCTAssertLessThanOrEqual(last.image.maxX, layout.pageSize.width)
        // 4 colonnes : la 5e cellule passe à la ligne suivante, alignée sur la première.
        XCTAssertEqual(layout.cells[4].image.minX, layout.cells[0].image.minX)
        XCTAssertGreaterThan(layout.cells[4].image.minY, layout.cells[0].image.maxY)
    }

    func testFixedPagesSplitIntoSeveralPagesWithoutOverflow() {
        let layout = ContactSheetLayout(count: 12, columns: 2, aspect: 1.414, pageWidth: 595, pageHeight: 842)
        XCTAssertGreaterThan(layout.pageCount, 1)
        XCTAssertEqual(Set(layout.cells.map(\.page)).count, layout.pageCount)
        for cell in layout.cells {
            XCTAssertLessThanOrEqual(cell.caption.maxY, 842)
            XCTAssertGreaterThanOrEqual(cell.image.minX, 0)
        }
    }

    func testVeryTallImagesAreShrunkToFitOnePage() {
        let layout = ContactSheetLayout(count: 2, columns: 1, aspect: 5, pageWidth: 595, pageHeight: 842)
        XCTAssertEqual(layout.pageCount, 2)
        let image = layout.cells[0].image
        XCTAssertLessThanOrEqual(image.height, 842)
        XCTAssertEqual(image.height / image.width, 5, accuracy: 1e-9)
    }

    func testMoreColumnsThanItemsAndEmptySheet() {
        XCTAssertEqual(ContactSheetLayout(count: 2, columns: 6, aspect: 1, pageWidth: 842, pageHeight: nil).cells.count, 2)
        let empty = ContactSheetLayout(count: 0, columns: 3, aspect: 1, pageWidth: 842, pageHeight: nil)
        XCTAssertEqual(empty.pageCount, 1)
        XCTAssertTrue(empty.cells.isEmpty)
    }

    func testMultiPagePDFHasOnePagePerPattern() throws {
        let results = [10.0, 20.0, 30.0].map { size in
            Vermiculate.generate(VermiculateSettings(width: size, height: size, spacing: 3, seed: 1, bleed: 2))
        }
        let data = try XCTUnwrap(VermiculateResult.pdfData(pages: results.map { ($0, nil) }, whiteBackground: false))
        let document = try XCTUnwrap(CGPDFDocument(CGDataProvider(data: data as CFData)!))
        XCTAssertEqual(document.numberOfPages, 3)
        // La page 2 mesure 20 mm + 2 × 2 mm de fond perdu.
        let box = try XCTUnwrap(document.page(at: 2)?.getBoxRect(.mediaBox))
        XCTAssertEqual(box.width, 24 * 72 / 25.4, accuracy: 0.01)
        XCTAssertNil(VermiculateResult.pdfData(pages: [], whiteBackground: false))
    }
}
