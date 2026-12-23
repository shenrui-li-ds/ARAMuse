import Foundation

enum Rankings {
    private struct Snapshot: Decodable {
        let version: String
        let grades: [String:[String:[String:String]]]
    }
    static let grades: [String:[String:[String:String]]] = {
        guard let url = Catalog.resources.url(forResource:"rankings",withExtension:"json"),
              let data = try? Data(contentsOf:url),
              let snapshot = try? JSONDecoder().decode(Snapshot.self,from:data),
              snapshot.version == Catalog.shared.version else { return [:] }
        return snapshot.grades
    }()
}

struct Samples {
    var weights = [String:Double]()
    var total = 0
    var replacements = 0
    var matched = 0
}

public struct OfferHistory: Codable {
    private struct Event: Codable {
        let champion, title, rarity: String
        let round: Int
        let replacement: Bool
    }
    private var events = [Event]()
    private var lastStart: Double?
    private var lastChampion = ""
    private var seen = Set<String>()
    private var lastRound = 0
    public var count: Int { events.count }
    public init() {}

    // Match start is estimated from the local game clock. Allow polling jitter on reconnect.
    public mutating func record(_ row:[String], champion:String, start:Double, round:Int) -> Bool {
        let titles = row.filter { !$0.isEmpty }
        guard Round.slotCounts.contains(row.count), titles.count >= row.count-1, Set(titles).count == titles.count,
              titles.allSatisfy({ Catalog.shared.augment($0) != nil }),
              Catalog.shared.champion(champion) != nil else { return false }
        if lastChampion != champion || abs((lastStart ?? start) - start) > 45 {
            lastChampion = champion
            lastStart = start
            lastRound = 0
            seen.removeAll()
        }
        let replacement = lastRound == round
        let before = count
        for title in titles where seen.insert(title).inserted {
            guard let a = Catalog.shared.augment(title) else { continue }
            events.append(Event(champion:champion,title:title,rarity:a.rarity,round:round,replacement:replacement))
        }
        if count != before { lastRound = round }
        return count != before
    }

    func samples(_ champion:String, rarity:String, round:Int) -> Samples {
        var sample = Samples()
        for event in events where event.champion == champion && event.rarity == rarity {
            let same = event.round == round
            sample.total += 1
            if event.replacement {
                sample.replacements += 1
                if same { sample.matched += 1 }
            }
            let weight = (same ? 1.0 : 0.25) * (event.replacement ? 1.0 : 0.4)
            sample.weights[event.title,default:0] += weight
        }
        return sample
    }
    public static func load(_ url:URL) throws -> Self {
        guard FileManager.default.fileExists(atPath:url.path) else { return Self() }
        return try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
    }
    public func save(_ url:URL) throws {
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(self).write(to:url,options:.atomic)
    }
}

extension OfferHistory {
    func opening(_ rarity:String,round:Int) -> Int {
        events.filter { !$0.replacement && $0.round == round && $0.rarity == rarity }.count
    }
}

extension Samples {
    func prior(_ c: Champion,_ title:String) -> Double {
        if weights[title] != nil || AugmentStats.table[c.id]?[title] != nil { return 1 }
        if Shopper.manaless.contains(c.name) && ["Mind to Matter","Overflow","Blue Barrier"].contains(title) { return 0.10 }
        return 0.8
    }
}
