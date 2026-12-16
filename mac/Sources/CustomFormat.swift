import Foundation

/// Un format de papier enregistré sous un nom, en millimètres.
struct CustomFormat: Codable, Identifiable, Equatable, Sendable {
    var name: String
    var width: Double
    var height: Double

    var id: String { name }
}
