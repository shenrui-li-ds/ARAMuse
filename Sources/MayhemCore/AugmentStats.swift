import Foundation

public struct AugmentStats: Decodable {
    public let tier: Int
    public let popular: Double
    private struct Snapshot: Decodable {
        let version: String
        let champions: [String:[String:AugmentStats]]
    }
    static let table: [String:[String:AugmentStats]] = {
        guard let url = Catalog.resources.url(forResource:"augment-stats",withExtension:"json"),
              let data = try? Data(contentsOf:url),
              let snapshot = try? JSONDecoder().decode(Snapshot.self,from:data),
              snapshot.version == Catalog.shared.version else { return [:] }
        return snapshot.champions
    }()
}

public struct RollOdds {
    public let rarity: String
    public let total, improve, beatBest: Int
    public let improveRate, bestRate, expectedGain: Double
    public let samples, matching: Int
    public var confidence: String {
        matching >= 200 ? "High" : matching >= 30 ? "Medium" : "Low"
    }
    public func percent(_ rate: Double) -> String {
        String(format:"%.1f%%",100 * rate)
    }
}

struct OfferPool {
    let rarity: String
    let sample: Samples
    let entries: [(score:Int,weight:Double)]
    init(rarity:String, hand:Round, context:Matchup, history:OfferHistory) {
        self.rarity = rarity
        let local = history.samples(context.me.id,rarity:rarity,round:hand.picks.count+1)
        sample = local
        let seen = hand.seen
        let pool = Catalog.shared.augments.filter { $0.rarity == rarity && !seen.contains($0.name) }
        let prior = pool.map { local.prior(context.me,$0.name) }
        let mass = max(1,prior.reduce(0,+))
        entries = zip(pool,prior).map { a, weight in
            (context.rate(a).score, 50 * weight / mass + (local.weights[a.name] ?? 0))
        }
    }
    func odds(slot:Int,best:Int) -> RollOdds {
        let better = entries.filter { $0.score > slot }
        let winners = entries.filter { $0.score > best }
        let total = entries.reduce(0) { $0 + $1.weight }
        return RollOdds(rarity:rarity,total:entries.count,improve:better.count,beatBest:winners.count,
            improveRate:better.reduce(0) { $0 + $1.weight } / total,
            bestRate:winners.reduce(0) { $0 + $1.weight } / total,
            expectedGain:winners.reduce(0) { $0 + Double($1.score-best)*$1.weight } / total,
            samples:sample.total,matching:sample.matched)
    }
}
