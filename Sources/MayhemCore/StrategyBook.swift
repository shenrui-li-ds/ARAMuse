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
    public func adjustment(_ id:String,_ champion:String) -> Int {
        let known = games.filter { $0.champion == champion && $0.attempts.contains(id) && $0.result != nil }
        let wins = known.filter { $0.result == "Win" }.count
        return Int((Double(2*wins-known.count)*8 / Double(known.count+12)).rounded())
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
