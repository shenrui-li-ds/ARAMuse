import Vision
import Foundation

struct Word {
    let text: String
    let x, y: Double
    let confidence: Float
    init(_ text: String, _ x: Double, _ y: Double, _ confidence: Float = 1) {
        self.text = text
        self.x = x
        self.y = y
        self.confidence = confidence
    }
}

public enum Reader {
    private static let keys = Catalog.shared.augments.map { ($0.name.key, $0.name) }

    private static func title(_ word: Word) -> String? {
        guard word.confidence >= 0.55 else { return nil }
        let key = word.text.key
        if let a = Catalog.shared.augment(key) { return a.name }
        guard (7...42).contains(key.count) else { return nil }
        var matches = [String]()
        for (target, name) in keys where abs(target.count-key.count) <= 1 {
            var a = key[...], b = target[...]
            while let first = a.first, first == b.first { a.removeFirst(); b.removeFirst() }
            if a.dropFirst() == b || a == b.dropFirst() || a.dropFirst() == b.dropFirst() {
                matches.append(name)
            }
        }
        return matches.count == 1 ? matches.first : nil
    }

    static func row(_ words: [Word]) -> [String]? {
        let hits = words.compactMap { w in title(w).map { (w, $0) } }.sorted { $0.0.x < $1.0.x }
        var results = Set<[String]>()
        for (anchor, _) in hits {
            let row = hits.filter { abs($0.0.y-anchor.y) <= 0.038 }
            guard row.count == 3, Set(row.map(\.1)).count == 3 else { continue }
            let left = row[1].0.x-row[0].0.x, right = row[2].0.x-row[1].0.x
            guard min(left,right) > 0.085, abs(left-right) < 0.085 else { continue }
            results.insert(row.map(\.1))
        }
        return results.count == 1 ? results.first : nil
    }

    public static func scan(_ image: CGImage) throws -> [String]? {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.009
        try VNImageRequestHandler(cgImage: image).perform([request])
        let words = (request.results ?? []).compactMap { item -> Word? in
            guard let candidate = item.topCandidates(1).first else { return nil }
            let box = item.boundingBox
            return Word(candidate.string, box.midX, box.midY, candidate.confidence)
        }
        return row(words)
    }
}
