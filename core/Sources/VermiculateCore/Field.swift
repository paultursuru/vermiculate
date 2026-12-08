import Foundation

/// Générateur pseudo-aléatoire reproductible (SplitMix64).
struct SeededRandom {
    var state: UInt64
    mutating func next() -> Float {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Float(z >> 40) / Float(1 << 24)
    }
}

struct Grid: Sendable {
    let width: Int
    let height: Int
    var values: [Float]

    /// Flou gaussien séparable, bords en miroir, ou raccordés pour une tuile répétable.
    func blurred(sigma: Float, wrapping: Bool) -> Grid {
        let radius = Int((sigma * 3).rounded(.up))
        var kernel = (-radius...radius).map { exp(-Float($0 * $0) / (2 * sigma * sigma)) }
        let sum = kernel.reduce(0, +)
        kernel = kernel.map { $0 / sum }
        let horizontal = convolved(kernel, wrapping: wrapping, lines: height, length: width, lineStride: width, step: 1)
        return horizontal.convolved(kernel, wrapping: wrapping, lines: width, length: height, lineStride: 1, step: width)
    }

    private func convolved(_ kernel: [Float], wrapping: Bool, lines: Int, length: Int, lineStride: Int, step: Int) -> Grid {
        let radius = kernel.count / 2
        var output = [Float](repeating: 0, count: values.count)
        let chunks = 16
        output.withUnsafeMutableBufferPointer { out in
            values.withUnsafeBufferPointer { input in
                kernel.withUnsafeBufferPointer { k in
                    let out = out
                    DispatchQueue.concurrentPerform(iterations: chunks) { chunk in
                        var line = [Float](repeating: 0, count: length + 2 * radius)
                        for l in (lines * chunk / chunks)..<(lines * (chunk + 1) / chunks) {
                            let start = l * lineStride
                            for i in 0..<line.count {
                                var j = i - radius
                                if wrapping {
                                    j = (j % length + length) % length
                                } else {
                                    if j < 0 { j = -j - 1 }
                                    if j >= length { j = 2 * length - j - 1 }
                                }
                                line[i] = input[start + min(max(j, 0), length - 1) * step]
                            }
                            for i in 0..<length {
                                var total: Float = 0
                                for n in 0..<k.count { total += k[n] * line[i + n] }
                                out[start + i * step] = total
                            }
                        }
                    }
                }
            }
        }
        return Grid(width: width, height: height, values: output)
    }

    /// Valeur sous laquelle se trouve la fraction `q` des cellules (par histogramme).
    func quantile(_ q: Float) -> Float {
        let low = values.min()!, high = values.max()!
        let bins = 4096
        let scale = Float(bins - 1) / max(high - low, 1e-9)
        var histogram = [Int](repeating: 0, count: bins)
        for v in values { histogram[Int((v - low) * scale)] += 1 }
        let target = Int(q * Float(values.count))
        var seen = 0
        for (i, count) in histogram.enumerated() {
            if seen + count >= target {
                let inside = Float(target - seen) / Float(max(count, 1))
                return low + (Float(i) + inside) / scale
            }
            seen += count
        }
        return high
    }

    /// Motif de Turing : on répète flou, différence de flous et seuillage doux sur du bruit.
    /// Le résultat est positif là où c'est noir.
    static func turing(width: Int, height: Int, wavelength: Float, black: Float,
                       seed: UInt64, wrapping: Bool = false, maxIterations: Int = 60) -> Grid {
        var random = SeededRandom(state: seed)
        var state = Grid(width: width, height: height,
                         values: (0..<width * height).map { _ in random.next() * 2 - 1 })
        let sigma = wavelength / 5.72
        var field = state
        var previous = [Bool](repeating: false, count: width * height)

        for _ in 0..<maxIterations {
            let narrow = state.blurred(sigma: sigma, wrapping: wrapping)
            let wide = state.blurred(sigma: sigma * 1.6, wrapping: wrapping)
            for i in field.values.indices { field.values[i] = narrow.values[i] - wide.values[i] }
            let level = field.quantile(1 - black)
            var energy: Float = 0
            for i in field.values.indices {
                field.values[i] -= level
                energy += field.values[i] * field.values[i]
            }
            let gain = 2 / max((energy / Float(field.values.count)).squareRoot(), 1e-9)
            var changed = 0
            for i in field.values.indices {
                field.values[i] *= gain / 2
                state.values[i] = tanh(field.values[i] * 2)
                let isBlack = field.values[i] > 0
                if isBlack != previous[i] { changed += 1; previous[i] = isBlack }
            }
            if changed < width * height / 1000 { break }
        }
        return field
    }
}
