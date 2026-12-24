import Foundation

/// Écrit un PDF objet par objet. Core Graphics ne sait ni créer une encre nommée ni régler la surimpression.
struct PDFFile {
    private var objects: [Data] = []

    /// Réserve un numéro d'objet, à remplir ensuite avec `set`.
    mutating func reserve() -> Int {
        objects.append(Data())
        return objects.count
    }

    mutating func set(_ number: Int, _ body: String) { objects[number - 1] = Data(body.utf8) }

    mutating func add(_ body: String) -> Int {
        let number = reserve()
        set(number, body)
        return number
    }

    mutating func add(stream content: Data) -> Int {
        let number = reserve()
        let packed = Self.deflated(content)
        let body = packed ?? content
        var data = Data("<< /Length \(body.count)\(packed == nil ? "" : " /Filter /FlateDecode") >>\nstream\n".utf8)
        data.append(body)
        data.append(Data("\nendstream".utf8))
        objects[number - 1] = data
        return number
    }

    func data(root: Int, info: Int) -> Data {
        var data = Data("%PDF-1.4\n%".utf8)
        data.append(contentsOf: [0xE2, 0xE3, 0xCF, 0xD3, 0x0A]) // annonce un fichier binaire
        var offsets = [Int]()
        for (index, object) in objects.enumerated() {
            offsets.append(data.count)
            data.append(Data("\(index + 1) 0 obj\n".utf8))
            data.append(object)
            data.append(Data("\nendobj\n".utf8))
        }
        let start = data.count
        var table = "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        for offset in offsets { table += String(format: "%010d 00000 n \n", offset) }
        table += "trailer\n<< /Size \(objects.count + 1) /Root \(root) 0 R /Info \(info) 0 R >>\nstartxref\n\(start)\n%%EOF\n"
        data.append(Data(table.utf8))
        return data
    }

    /// Nombre à 4 décimales au plus, sans exposant ni réglage régional.
    static func number(_ value: Double) -> String {
        let scaled = Int((value * 10_000).rounded())
        let whole = abs(scaled) / 10_000, rest = abs(scaled) % 10_000
        var text = (scaled < 0 ? "-" : "") + String(whole)
        if rest > 0 {
            var digits = String(rest)
            digits = "." + String(repeating: "0", count: 4 - digits.count) + digits
            while digits.hasSuffix("0") { digits.removeLast() }
            text += digits
        }
        return text
    }

    static func name(_ text: String) -> String {
        "/" + text.utf8.map { byte in
            let plain = (0x30...0x39).contains(byte) || (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
            return plain ? String(UnicodeScalar(byte)) : String(format: "#%02X", byte)
        }.joined()
    }

    /// Chaîne de texte ; `text` doit être en ASCII.
    static func string(_ text: String) -> String {
        var escaped = ""
        for character in text {
            if "()\\".contains(character) { escaped += "\\" }
            escaped.append(character)
        }
        return "(\(escaped))"
    }

    /// Foundation donne le flux compressé seul ; le PDF attend aussi l'en-tête et la somme de contrôle de zlib.
    private static func deflated(_ data: Data) -> Data? {
        guard let body = try? (data as NSData).compressed(using: .zlib) else { return nil }
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        var result = Data([0x78, 0x9C])
        result.append(body as Data)
        let checksum = (b << 16) | a
        result.append(contentsOf: [24, 16, 8, 0].map { UInt8((checksum >> $0) & 0xFF) })
        return result
    }
}
