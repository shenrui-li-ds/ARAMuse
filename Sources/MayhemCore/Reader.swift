import Foundation
#if os(macOS)
import Vision
import CoreText
#endif

public struct Word {
    let text: String
    let x, y: Double
    let confidence: Float
    public init(_ text: String, _ x: Double, _ y: Double, _ confidence: Float = 1) {
        self.text = text
        self.x = x
        self.y = y
        self.confidence = confidence
    }
}

public enum Reader {
    private static let keys = Catalog.shared.augments.map { ($0.name.key, $0.name) }

#if os(macOS)
    /// Initialize the OCR model while waiting for a game. No screen access.
    public static func prepare() throws -> Bool {
        guard let context = CGContext(data: nil, width: 1200, height: 640, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.setFillColor(gray: 0.04, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 640))
        let names = ["Magic Missile", "Tank Engine", "Critical Rhythm"]
        for (index, name) in names.enumerated() {
            let text = NSAttributedString(string: name, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica-Bold" as CFString, 28, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
            ])
            context.textPosition = CGPoint(x: 110 + 390*index, y: 320)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
        guard let image = context.makeImage() else { return false }
        return try scan(image) == names
    }
#endif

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

    public static func row(_ words: [Word]) -> [String]? { layout(words)?.titles }

    private static func layout(_ words: [Word]) -> CardRow? {
        var hits = words.compactMap { w in title(w).map { (w, $0) } }
        // Vision reports normalized coordinates from the bottom left. Some titles
        // wrap on narrow cards. Only merge aligned lines with an exact catalog hit.
        for top in words where top.confidence >= 0.55 {
            for bottom in words where bottom.confidence >= 0.55 &&
                abs(top.x - bottom.x) < 0.023 && (0.008...0.055).contains(top.y - bottom.y) {
                guard let full = Catalog.shared.augment(top.text + bottom.text) else { continue }
                let center = Word(full.name, (top.x+bottom.x)/2, (top.y+bottom.y)/2)
                hits.removeAll { abs($0.0.x-center.x) < 0.023 && abs($0.0.y-center.y) < 0.03 }
                hits.append((center, full.name))
            }
        }
        hits.sort { $0.0.x < $1.0.x }
        var results = [[String]: CardRow]()
        for (anchor, _) in hits {
            let row = hits.filter { abs($0.0.y-anchor.y) <= 0.038 }
            guard Round.slotCounts.contains(row.count), Set(row.map(\.1)).count == row.count else { continue }
            // Reject the offset triple left when either edge of a four-card row is hidden.
            let span = row[row.count-1].0.x - row[0].0.x
            let spacing = span / Double(row.count-1)
            let midpoint = row[0].0.x + span/2
            guard spacing > 0.085, abs(midpoint-0.5) < spacing*0.32,
                  row.indices.allSatisfy({ abs(row[$0].0.x - row[0].0.x - Double($0)*spacing) < spacing*0.22 }) else { continue }
            let names = row.map(\.1)
            results[names] = CardRow(titles: names, centers: row.map { CGPoint(x: $0.0.x, y: 1 - $0.0.y) })
        }
        return results.count == 1 ? results.values.first : nil
    }

#if os(macOS)
    public static func scan(_ image: CGImage) throws -> [String]? { try detect(image)?.titles }

    /// The title line in the Mac HUD is about 41% down the full game surface.
    /// Try the uncluttered strip first, then fall back to the original for other HUD scales.
    public static func detectLive(_ image: CGImage, croppedDisplay: Bool, previous: [String] = []) throws -> CardRow? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let y: CGFloat = croppedDisplay ? 0.345 : 0.41
        let radius: CGFloat = croppedDisplay ? 0.065 : 0.04
        let strip = CGRect(x: w*0.10, y: h*(y-radius), width: w*0.80, height: h*radius*2).integral
        guard let cropped = image.cropping(to: strip) else { return try detect(image) }
        let words = try recognize(cropped)
        if let row = layout(words) {
            return CardRow(titles: row.titles, centers: row.centers.map {
                CGPoint(x: (strip.minX + $0.x*strip.width)/w, y: (strip.minY + $0.y*strip.height)/h)
            })
        }
        if let full = try detect(image) { return full }
        guard let partial = partialTitles(words, previous: previous, width: 0.80) else { return nil }
        return CardRow(titles: partial, centers: [])
    }
#endif

    // Coordinates are relative to the centered title strip. Never infer
    // the covered title or reuse a row without a matching positional anchor.
    static func partialTitles(_ words: [Word], previous: [String], width:Double = 0.64) -> [String]? {
        guard Round.slotCounts.contains(previous.count), !previous.contains("") else { return nil }
        let middle = Double(previous.count-1)/2
        let anchors = previous.indices.map { 0.5 + (Double($0)-middle)*0.191/width }
        var slots = Array(repeating:"",count:previous.count)
        for word in words where word.confidence >= 0.75 && abs(word.y - 0.5) < 0.22 {
            guard let name = Catalog.shared.augment(word.text)?.name,
                  let i = anchors.firstIndex(where: { abs(word.x - $0) < 0.035/width }) else { continue }
            guard slots[i].isEmpty else { return nil }
            slots[i] = name
        }
        guard slots.contains(""), Set(slots).count == previous.count,
              slots.indices.contains(where: { slots[$0] == previous[$0] }) else { return nil }
        return slots
    }

#if os(macOS)
    public static func detect(_ image: CGImage) throws -> CardRow? {
        layout(try recognize(image))
    }

    private static func recognize(_ image: CGImage) throws -> [Word] {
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
        return words
    }
#endif
}

public struct CardRow {
    public let titles: [String]
    let centers: [CGPoint]
    public func slot(at point: CGPoint, aspect: CGFloat) -> Int? {
        guard Round.slotCounts.contains(centers.count) else { return nil }
        let spacing = (centers[centers.count-1].x - centers[0].x)/CGFloat(centers.count-1)
        return centers.firstIndex { center in
            abs(center.x-point.x) < spacing*0.45 && abs(center.y-point.y) < spacing*aspect*0.65
        }
    }
}

public enum DisplayCrop {
    /// Return a display-local crop. Reject different displays and desktop windows.
    public static func band(game: CGRect?, display: CGRect) -> CGRect? {
        guard let game, game == display, game.width >= 600, game.height >= 400 else { return nil }
        return CGRect(x: 0, y: floor(game.height * 0.21), width: game.width, height: ceil(game.height * 0.58))
    }
}
