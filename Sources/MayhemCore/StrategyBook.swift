import Foundation

public struct StrategyGame: Codable, Identifiable {
    public let id: UUID
    public let champion:String
    public var attempts = [String]()
    public var completed = [String]()
    public var abandoned = [String]()
    public var offers = [String]()
    public var picks = [String]()
    public var inventory = [Int]()
    public var inventoryChanges = [[Int]]()
    public var risks = [String:String]()
    public var result: String?
    public var kda: String?
    public var reached = [String:Int]()
    public var start:Double
    public init(champion:String,start:Double = 0) {
        self.champion = champion
        self.start = start
        self.id = UUID()
    }
}

public struct StrategyBook: Codable {
    public var games = [StrategyGame]()
    public init() {}
    public func adjustment(_ id:String,_ champion:String,completion:Int? = nil) -> Int {
        let known = games.filter { $0.champion == champion && $0.attempts.contains(id) &&
            ($0.result == "Win" || $0.result == "Loss") }
        func points(_ sample:[StrategyGame]) -> Double {
            let wins = sample.filter { $0.result == "Win" }.count
            return Double(2*wins-sample.count)*8 / Double(sample.count+12)
        }
        guard let completion else { return Int(points(known).rounded()) }
        let p = Double(max(0,min(100,completion))) / 100
        let hit = points(known.filter { $0.completed.contains(id) })
        let miss = points(known.filter { !$0.completed.contains(id) })
        return Int((hit*p + miss*(1-p)).rounded())
    }
    public mutating func observe(_ s:Session, start:Double, plan:StrategyPlan?, catalog:[Strategy],
                                 snapshot:Game? = nil, offers:[String] = []) {
        guard s.mode == .live, let clock = s.seconds else { return }
        let me = s.teams.allies[0]
        var g = games.last ?? StrategyGame(champion:me,start:start)
        if g.champion != me || abs(g.start-start)>45 { g = StrategyGame(champion:me,start:start) }
        if g.id == games.last?.id { games.removeLast() }
        for title in offers where !title.isEmpty && !g.offers.contains(title) { g.offers.append(title) }
        g.picks = s.hand.picks
        if g.inventory != s.shop.owned {
            g.inventory = s.shop.owned
            g.inventoryChanges.append(g.inventory)
        }
        if let snapshot {
            g.result = g.result ?? snapshot.outcome
            g.kda = snapshot.kda ?? g.kda
        }
        if let p = plan, p.pinned || p.progress > 0 {
            g.risks[p.build.id] = p.risk.rawValue
            if !g.attempts.contains(p.build.id) { g.attempts.append(p.build.id) }
        }
        g.completed = []
        g.abandoned = []
        for b in catalog where g.attempts.contains(b.id) {
            if b.viable(g.picks) {
                g.completed.append(b.id)
                if g.reached[b.id] == nil { g.reached[b.id] = Int(clock) }
            } else if !b.possible(g.picks) || b.id != plan?.build.id || plan?.status == "Pivot" {
                g.abandoned.append(b.id)
            }
        }
        games.append(g)
    }
}

public struct LearnedPair { public let label:String; public let bonus:Int }

public struct PairEvidence {
    public let both, smallest, bonus:Int
    public let lift:Double
    public var confidence:String { smallest < 5 ? "Insufficient" : smallest < 20 ? "Low" : smallest < 60 ? "Medium" : "High" }
}

extension StrategyBook {
    // Four same-champion cohorts. A shared prior limits noise in small cells.
    public func pair(_ a:String,_ b:String,champion:String) -> PairEvidence {
        var n = [0,0,0,0], wins = n
        for g in games where g.champion == champion && (g.result == "Win" || g.result == "Loss") {
            let i = (g.picks.contains(a) ? 1 : 0) + (g.picks.contains(b) ? 2 : 0)
            n[i] += 1
            if g.result == "Win" { wins[i] += 1 }
        }
        let minCount = n.min() ?? 0
        let prior = Double(1+wins.reduce(0,+))/Double(2+n.reduce(0,+))
        let rates = n.indices.map { (Double(wins[$0])+12*prior)/Double(n[$0]+12) }
        let lift = rates[3]-rates[2]-rates[1]+rates[0]
        let points = minCount < 5 ? 0 : min(8,max(-8,Int((lift*24).rounded())))
        return PairEvidence(both:n[3],smallest:minCount,bonus:points,lift:lift)
    }
    public func interactions(_ champion:String, picks:[String]) -> [String:LearnedPair] {
        guard !picks.isEmpty else { return [:] }
        let observed = games.filter { $0.champion == champion && $0.result != nil }
        guard observed.count >= 20 else { return [:] }
        var result = [String:LearnedPair]()
        for title in Set(observed.flatMap(\.picks)).subtracting(picks) {
            for pick in picks {
                let e = pair(title,pick,champion:champion)
                if e.smallest >= 5 {
                    let label = String(format:"%@ + %@ · %d together · %+.1f pp interaction · %@",title,pick,e.both,e.lift*100,e.confidence)
                    result[title] = LearnedPair(label:label,bonus:e.bonus)
                    break
                }
            }
        }
        return result
    }
}
