import SwiftUI

@main
struct VermiculateApp: App {
    var body: some Scene {
        Window("Vermiculate", id: "main") { ContentView() }
            // La fenêtre s'ouvre à la taille de la zone utile de l'écran (sous la barre des menus, hors Dock).
            .defaultSize(NSScreen.main?.visibleFrame.size ?? CGSize(width: 1400, height: 900))
            .commands {
                CommandGroup(replacing: .appInfo) {
                    Button("À propos de Vermiculate") { showAbout() }
                }
            }
    }
}

/// Fenêtre « À propos » standard, avec une courte présentation.
@MainActor private func showAbout() {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.paragraphSpacing = 6
    let text = NSAttributedString(
        string: "Générateur de motifs vermiculés pour l'impression.\n"
            + "Inspiré des pierres vermiculées des façades parisiennes et des motifs de Turing.",
        attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: style,
        ])
    // Version sans le numéro de build entre parenthèses.
    NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: text, .version: ""])
    NSApplication.shared.activate()
}
