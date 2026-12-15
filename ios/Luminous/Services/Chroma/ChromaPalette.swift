import Foundation

final class ChromaPalette: @unchecked Sendable {
    static let shared = ChromaPalette()

    struct Entry: Sendable {
        let color: ChromaPaletteColor
        let lab: ChromaOKLab
        let isNeutralFamily: Bool
    }

    let entries: [Entry]
    let colors: [ChromaPaletteColor]

    init(bundle: Bundle = .main) {
        let loaded = Self.loadPalette(bundle: bundle)
        self.colors = loaded
        let neutralFamilies: Set<String> = ["paperWhite", "mistGrey", "darkroom"]
        self.entries = loaded.compactMap { color in
            guard let lab = ChromaOKLab.fromHex(color.hex) else { return nil }
            return Entry(
                color: color,
                lab: lab,
                isNeutralFamily: neutralFamilies.contains(color.family)
            )
        }
    }

    func match(r: Int, g: Int, b: Int, neutralChromaThreshold: Double = 0.018) -> (ChromaPaletteColor, Double) {
        let lab = ChromaOKLab.fromSRGB(r: Double(r) / 255.0, g: Double(g) / 255.0, b: Double(b) / 255.0)
        return match(lab: lab, neutralChromaThreshold: neutralChromaThreshold)
    }

    func match(hex: String, neutralChromaThreshold: Double = 0.018) -> (ChromaPaletteColor, Double)? {
        guard let lab = ChromaOKLab.fromHex(hex) else { return nil }
        return match(lab: lab, neutralChromaThreshold: neutralChromaThreshold)
    }

    func match(lab: ChromaOKLab, neutralChromaThreshold: Double = 0.018) -> (ChromaPaletteColor, Double) {
        let isNeutral = lab.chroma < neutralChromaThreshold
        let pool: [Entry]
        if isNeutral {
            let neutrals = entries.filter(\.isNeutralFamily)
            pool = neutrals.isEmpty ? entries : neutrals
        } else {
            pool = entries
        }

        var best = pool[0]
        var bestDist = lab.distance(to: best.lab)
        for candidate in pool.dropFirst() {
            let d = lab.distance(to: candidate.lab)
            if d < bestDist - 1e-12 || (abs(d - bestDist) <= 1e-12 && candidate.color.id < best.color.id) {
                best = candidate
                bestDist = d
            }
        }
        return (best.color, bestDist)
    }

    private static func loadPalette(bundle: Bundle) -> [ChromaPaletteColor] {
        let candidateURLs: [URL?] = [
            bundle.url(forResource: "chroma_palette", withExtension: "json"),
            Bundle(for: ChromaPalette.self).url(forResource: "chroma_palette", withExtension: "json"),
        ]
        for url in candidateURLs.compactMap({ $0 }) {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([ChromaPaletteColor].self, from: data),
               !decoded.isEmpty {
                return decoded
            }
        }
        return [
            ChromaPaletteColor(id: "chroma_paper_white", hex: "#E8E3D8", nameZh: "相纸白", nameEn: "Paper White", family: "paperWhite", paletteVersion: 1),
            ChromaPaletteColor(id: "chroma_ink", hex: "#181A1B", nameZh: "墨色", nameEn: "Ink", family: "darkroom", paletteVersion: 1),
        ]
    }
}
