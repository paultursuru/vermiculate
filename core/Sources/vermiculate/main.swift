import Foundation
import VermiculateCore

var settings = VermiculateSettings()
var output: String?
var arguments = Array(CommandLine.arguments.dropFirst())

func usage() -> Never {
    print("usage: vermiculate [--width mm] [--height mm] [--spacing mm] [--black 0.35-0.65] [--seed n] [--out fichier.svg]")
    exit(1)
}

while !arguments.isEmpty {
    guard arguments.count >= 2 else { usage() }
    let option = arguments.removeFirst(), value = arguments.removeFirst()
    switch option {
    case "--width": settings.width = Double(value) ?? 0
    case "--height": settings.height = Double(value) ?? 0
    case "--spacing": settings.spacing = Double(value) ?? 0
    case "--black": settings.black = Double(value) ?? 0
    case "--seed": if let seed = UInt64(value) { settings.seed = seed } else { usage() }
    case "--out": output = value
    default: usage()
    }
}
guard settings.width > 0, settings.height > 0, settings.spacing > 0, settings.black > 0 else { usage() }

let start = Date()
let result = Vermiculate.generate(settings)
let seconds = Date().timeIntervalSince(start)
let file = output ?? "vermiculate-\(settings.seed).svg"
try result.svg.write(toFile: file, atomically: true, encoding: .utf8)
print(String(format: "%@ : %.1f s, %.1f Mo, %d formes, %d points, espacement mesuré %.2f mm (demandé %.2f)",
             file, seconds, Double(result.svg.utf8.count) / 1_000_000,
             result.shapeCount, result.pointCount, result.measuredSpacing, settings.spacing))
