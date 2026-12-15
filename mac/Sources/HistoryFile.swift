import Foundation
import VermiculateCore

/// L'historique des codes de motif, dans un fichier JSON lisible :
/// `~/Library/Application Support/Vermiculate/history.json`.
/// Il garde les réglages de chaque motif, ce qu'un simple fichier texte ne pourrait pas faire.
enum HistoryFile {
    static var url: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vermiculate", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("history.json")
    }

    static func load(defaults: UserDefaults = .standard) -> SeedHistory {
        if let data = try? Data(contentsOf: url), let history = try? decoder.decode(SeedHistory.self, from: data) {
            return history
        }
        // Reprise de l'ancien emplacement (préférences), une seule fois.
        if let data = defaults.data(forKey: "seedHistory"),
           let history = try? JSONDecoder().decode(SeedHistory.self, from: data) {
            save(history)
            defaults.removeObject(forKey: "seedHistory")
            return history
        }
        return SeedHistory()
    }

    static func save(_ history: SeedHistory) {
        guard let data = try? encoder.encode(history) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
