import CoreGraphics
import Foundation

/// Mise en page d'une planche contact : une grille de motifs de même proportion, avec une légende dessous.
/// Les coordonnées sont en points, origine en haut à gauche.
public struct ContactSheetLayout: Sendable {
    public struct Cell: Sendable, Equatable {
        public let page: Int
        public let image: CGRect
        public let caption: CGRect
    }

    public let pageSize: CGSize
    public let pageCount: Int
    public let cells: [Cell]

    /// - Parameters:
    ///   - aspect: hauteur sur largeur de chaque motif.
    ///   - pageHeight: absent, la planche tient sur une seule page aussi haute que nécessaire ;
    ///     présent, elle passe sur plusieurs pages si besoin.
    public init(count: Int, columns: Int, aspect: Double, pageWidth: Double, pageHeight: Double?,
                margin: Double = 28, gap: Double = 14, captionHeight: Double = 30) {
        let count = max(count, 0)
        let columns = min(max(columns, 1), max(count, 1))
        let cellWidth = (pageWidth - 2 * margin - gap * Double(columns - 1)) / Double(columns)
        var imageHeight = cellWidth * aspect
        if let pageHeight { imageHeight = min(imageHeight, pageHeight - 2 * margin - captionHeight) }
        let imageWidth = imageHeight / aspect
        let pitch = imageHeight + captionHeight + gap

        let rows = (count + columns - 1) / columns
        let rowsPerPage = pageHeight.map { max(1, Int(($0 - 2 * margin + gap) / pitch)) } ?? max(rows, 1)
        pageCount = max((rows + rowsPerPage - 1) / rowsPerPage, 1)
        pageSize = CGSize(width: pageWidth,
                          height: pageHeight ?? 2 * margin + Double(max(rows, 1)) * pitch - gap)
        cells = (0..<count).map { index in
            let row = index / columns, column = index % columns
            let x = margin + Double(column) * (cellWidth + gap)
            let y = margin + Double(row % rowsPerPage) * pitch
            return Cell(page: row / rowsPerPage,
                        image: CGRect(x: x + (cellWidth - imageWidth) / 2, y: y, width: imageWidth, height: imageHeight),
                        caption: CGRect(x: x, y: y + imageHeight + 4, width: cellWidth, height: captionHeight - 4))
        }
    }
}
