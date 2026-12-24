import AppKit
import SwiftUI
import VermiculateCore

/// Le motif affiché, prêt à sortir de l'app sans passer par « Enregistrer ».
struct PatternExport: Sendable {
    let result: VermiculateResult
    let recipe: VermiculateRecipe
    let options: ExportOptions

    /// Un vrai fichier plutôt qu'une promesse de fichier : c'est ce qu'Illustrator et InDesign savent recevoir.
    /// Chaque glisser a son dossier, pour ne jamais modifier un fichier déjà lié dans une maquette.
    func writeDraggedFile() throws -> URL {
        let folder = DraggedFiles.folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(recipe.fileStem()).appendingPathExtension(options.format.rawValue)
        var options = options
        options.sidecar = false
        try Exporter.write(result, recipe: recipe, to: url, options: options)
        return url
    }

    /// Toujours en PDF, à la taille de la page : dans une maquette, les traits de coupe gêneraient.
    func pdfForClipboard() -> Data? {
        var recipe = recipe
        recipe.cropMarks = false
        return result.pdfData(whiteBackground: options.whiteBackground, recipe: recipe)
    }
}

/// Les fichiers créés par un glisser. InDesign garde un lien vers eux : ils restent 30 jours.
enum DraggedFiles {
    static let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("com.paultursuru.vermiculate/Motifs glissés", isDirectory: true)

    static func removeOld() {
        let limit = Date.now.addingTimeInterval(-30 * 24 * 3600)
        let folders = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for url in folders {
            guard let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate, created < limit else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }
}

/// Posé sur l'aperçu : il permet de glisser le motif vers une autre app, et de le copier avec ⌘C.
struct PatternDragArea: NSViewRepresentable {
    /// Absent si le motif n'est pas prêt ou si les réglages sont refusés.
    let export: () -> PatternExport?
    let canCopy: () -> Bool
    let copy: () -> Void
    /// Le motif a été déposé quelque part.
    let dropped: () -> Void
    let thumbnail: NSImage

    func makeNSView(context: Context) -> DragView { DragView() }

    func updateNSView(_ view: DragView, context: Context) {
        view.export = export
        view.dropped = dropped
        view.thumbnail = thumbnail
        view.copier.action = copy
        view.copier.isAvailable = canCopy
    }

    final class DragView: NSView, NSDraggingSource {
        var export: () -> PatternExport? = { nil }
        var dropped: () -> Void = {}
        var thumbnail = NSImage()
        let copier = CopyResponder()
        private var pressed: NSPoint?
        private var provider: DraggedFileProvider?

        override var acceptsFirstResponder: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let window, window !== newWindow { copier.remove(from: window) }
            super.viewWillMove(toWindow: newWindow)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { copier.insert(after: window) }
        }

        override func mouseDown(with event: NSEvent) {
            // Quitte le champ en cours de saisie : sa valeur est appliquée, et ⌘C copie le motif.
            window?.makeFirstResponder(self)
            pressed = event.locationInWindow
        }

        override func mouseUp(with event: NSEvent) { pressed = nil }

        override func mouseDragged(with event: NSEvent) {
            guard let start = pressed,
                  hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4,
                  let export = export() else { return }
            pressed = nil
            let provider = DraggedFileProvider(export: export)
            self.provider = provider
            let pasteboardItem = NSPasteboardItem()
            pasteboardItem.setDataProvider(provider, forTypes: [.fileURL])
            let item = NSDraggingItem(pasteboardWriter: pasteboardItem)
            let scale = 140 / max(thumbnail.size.width, thumbnail.size.height, 1)
            let size = NSSize(width: thumbnail.size.width * scale, height: thumbnail.size.height * scale)
            let point = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(NSRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                         width: size.width, height: size.height), contents: thumbnail)
            beginDraggingSession(with: [item], event: event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession,
                             sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? .copy : []
        }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            if !operation.isEmpty { dropped() }
        }
    }
}

/// Écrit le fichier seulement quand une app le demande : un grand motif prend du temps.
private final class DraggedFileProvider: NSObject, NSPasteboardItemDataProvider {
    private let export: PatternExport
    private var url: URL?

    init(export: PatternExport) { self.export = export }

    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem,
                    provideDataForType type: NSPasteboard.PasteboardType) {
        if url == nil { url = try? export.writeDraggedFile() }
        if let url { item.setString(url.absoluteString, forType: type) }
    }
}

/// Reçoit « Copier » en dernier, après le champ de texte actif : ⌘C y garde son comportement normal.
final class CopyResponder: NSResponder, NSUserInterfaceValidations {
    var action: () -> Void = {}
    var isAvailable: () -> Bool = { false }
    private weak var window: NSWindow?

    func insert(after window: NSWindow) {
        guard window.nextResponder !== self else { return }
        nextResponder = window.nextResponder
        window.nextResponder = self
        self.window = window
    }

    func remove(from window: NSWindow) {
        if window.nextResponder === self { window.nextResponder = nextResponder }
        nextResponder = nil
    }

    @objc func copy(_ sender: Any?) { action() }

    func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        // Pas derrière la fenêtre des séries.
        item.action == #selector(copy(_:)) && window?.attachedSheet == nil && isAvailable()
    }
}
