import Foundation
import ChiselKit

// per-format zopfli iterations, stored under "formatIterations" as chisel_app writes them: "pdf=150,50;png=35"
enum FormatIterationsSetting {
    nonisolated static let key = "formatIterations"

    // the rows Chisel.exe shows, by chisel's format names
    nonisolated static let formats = ["png", "pdf", "zip", "gzip"]

    nonisolated static func parse(_ text: String) -> [String: FormatIterations] {
        var formats: [String: FormatIterations] = [:]
        for entry in text.split(separator: ";") {
            let parts = entry.split(separator: "=", maxSplits: 1)
            guard parts.count == 2, !parts[0].isEmpty else { continue }
            let counts = parts[1].split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
            guard let iterations = UInt32(counts[0]) else { continue }
            let large = counts.count > 1 ? UInt32(counts[1]) : 0
            guard let large, iterations != 0 || large != 0 else { continue }
            formats[String(parts[0])] = FormatIterations(iterations: iterations, iterationsLarge: large)
        }
        return formats
    }

    nonisolated static func text(_ formats: [String: FormatIterations]) -> String {
        formats.filter { $0.value.iterations != 0 || $0.value.iterationsLarge != 0 }
            .sorted { $0.key < $1.key }
            .map { format, own in "\(format)=\(own.iterations)" + (own.iterationsLarge != 0 ? ",\(own.iterationsLarge)" : "") }
            .joined(separator: ";")
    }

    // what chisel uses where a format has no count of its own, as FormatIterations::over does
    nonisolated static func effective(_ own: FormatIterations, iterations: Int, iterationsLarge: Int) -> (iterations: Int, iterationsLarge: Int) {
        let ownIterations = Int(own.iterations)
        let third = ownIterations == 0 ? iterationsLarge : max(1, ownIterations / 3)
        return (ownIterations != 0 ? ownIterations : iterations, own.iterationsLarge != 0 ? Int(own.iterationsLarge) : third)
    }
}
