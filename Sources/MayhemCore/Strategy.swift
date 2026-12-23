import Foundation

public enum Risk: String, CaseIterable {
    case consistent = "Consistent", adaptive = "Adaptive", highRoll = "High Roll"
    public static let defaultMode = Risk.adaptive
}

public struct Strategy: Codable, Identifiable {
    public let id, name: String
    public let champions: [String]
    public let groups: [[String]]
    public let extras, avoid: [String]
    public let items: [Int]
    public let fallback, source: String
    public let loop: String?
    public let timing: TimingRule?
    public var experimental: Bool { id.hasPrefix("lab-") }
    public var ideal: [String] { groups.compactMap(\.first) + extras }
    public static var bundled: URL { Catalog.resources.url(forResource:"strategies",withExtension:"json")! }
    public static func load(_ file: URL? = nil) throws -> [Strategy] {
        let list = try JSONDecoder().decode([Strategy].self,from:Data(contentsOf:file ?? bundled))
            .filter { !($0.experimental && $0.source == "ARAMMayhem.net 26.23") }
        let cards = Set(Catalog.shared.augments.map(\.name))
        var ids = Set<String>()
        for s in list {
            let core = s.groups.flatMap { $0 }
            guard s.timing?.valid != false, !s.id.isEmpty, ids.insert(s.id).inserted, !s.name.isEmpty,
                  !s.champions.isEmpty, s.champions.allSatisfy({ Catalog.shared.champion($0)?.name == $0 }),
                  !s.groups.isEmpty, !s.groups.contains(where: \.isEmpty), Set(core).count == core.count,
                  s.ideal.count <= 4, Set(s.ideal).count == s.ideal.count,
                  Set(core + s.extras).isDisjoint(with:s.avoid), Set(core+s.extras+s.avoid).isSubset(of:cards),
                  s.items.allSatisfy({ ShopItem.get($0)?.buy == true }) else {
                throw NSError(domain:"ARAMuse",code:1,userInfo:[NSLocalizedDescriptionKey:"Invalid strategy " + s.id])
            }
        }
        return list
    }
    public func missing(_ picks:[String]) -> [[String]] {
        groups.filter { group in !group.contains(where:picks.contains) }
    }
    public func viable(_ picks:[String]) -> Bool {
        missing(picks).isEmpty && !avoid.contains(where:picks.contains)
    }
    public func possible(_ picks:[String]) -> Bool {
        missing(picks).count <= max(0,4-picks.count) && !avoid.contains(where:picks.contains)
    }
}

public struct StrategyPlan {
    public let build: Strategy
    public let picks: [String]
    public let risk: Risk
    public let pinned: Bool
    public let odds: Completion
    public let learned: Int
    public struct Alternative {
        public let build: Strategy
        public let odds: Completion
    }
    public var alternatives = [Alternative]()
    public var progress: Int { build.groups.count - build.missing(picks).count }
    public var active: Bool { build.viable(picks) || (progress > 0 && (pinned || risk == .highRoll || progress >= 2)) && odds.viable > 0 }
    public var status: String {
        if build.viable(picks) { return "Ready" }
        if !build.possible(picks) || odds.viable == 0 { return "Pivot" }
        return active ? "Pursue" : "Watch"
    }
    public func bonus(_ title:String) -> Int {
        guard status != "Pivot" else { return 0 }
        if build.avoid.contains(title) { return active || pinned ? -45 : 0 }
        let needed = build.missing(picks).contains { $0.contains(title) }
        let shared = alternatives.filter { $0.odds.viable > 0 && $0.build.missing(picks).contains { $0.contains(title) } }.count
        let overlap = pinned || risk == .consistent ? 0 : shared*3
        guard needed || build.extras.contains(title) else { return overlap }
        let completes = build.viable(picks + [title])
        if !needed { return active ? 10 : 0 }
        let base = risk == .consistent ? 0 : risk == .highRoll ? 29 : progress > 0 ? 14 : 3
        return max(0,base + overlap + (pinned ? 24 : 0) + (completes ? 22 : min(8,odds.viable/10)) + learned)
    }
    public static func make(_ s:Session,_ catalog:[Strategy],_ risk:Risk,_ pin:String?,
                            history:OfferHistory = OfferHistory(),book:StrategyBook = StrategyBook(),route:String? = nil) -> Self? {
        let me = s.teams.allies[0], picks = s.hand.picks
        let choices = catalog.filter { $0.champions.contains(me) }
        let focus = RouteFit.rank(s.teams,picks,s.shop,pin:route).first
        func priority(_ b:Strategy) -> Int {
            if b.id == pin { return 10000 }
            if (b.experimental && risk != .highRoll) || !b.possible(picks) { return -1 }
            let missing = b.missing(picks)
            let progress = b.groups.count - missing.count
            if missing.contains(where: { $0.allSatisfy { s.hand.seen.contains($0) && !s.hand.offers.contains($0) } }) { return -1 }
            let offered = missing.filter { $0.contains(where:s.hand.offers.contains) }.count
            guard progress > 0 || offered > 0 else { return -1 }
            let support = b.extras.filter(picks.contains).count
            let ready = missing.isEmpty ? 500 : 0
            let traps = missing.filter { group in group.allSatisfy { focus?.route.traps.contains($0) == true } }.count
            let inventory = b.items.filter(s.shop.owned.contains).count
            let fit = b.items.filter { focus?.route.items.contains($0) == true }.count
            let chase = risk == .highRoll && b.groups.count >= 3 ? 10 : 0
            let priority = ready + progress*50 + offered*15 - missing.count*3 + support*9
            return priority + inventory*6 + min(4,fit) + chase - traps*15 + book.adjustment(b.id,me)
        }
        var shortlist = [(Strategy,Int)]()
        for b in choices {
            let weight = priority(b)
            if weight >= 0 { shortlist.append((b,weight)) }
        }
        shortlist.sort { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 > $1.1 }
        var plans = [(Alternative,Int)]()
        for (b,weight) in shortlist.prefix(3) {
            let odds = b.simulate(s,history)
            let chance = risk == .highRoll ? odds.viable/20 : odds.viable/5
            let outlook = book.adjustment(b.id,me,completion:odds.viable) - book.adjustment(b.id,me)
            plans.append((Alternative(build:b,odds:odds),weight + chance + outlook - (odds.viable == 0 ? 100 : 0)))
        }
        plans.sort { $0.1 == $1.1 ? $0.0.build.id < $1.0.build.id : $0.1 > $1.1 }
        guard let main = plans.first?.0 else { return nil }
        let b = main.build
        return Self(build:b,picks:picks,risk:risk,pinned:b.id == pin,odds:main.odds,
                    learned:book.adjustment(b.id,me,completion:main.odds.viable),alternatives:plans.dropFirst().map { $0.0 })
    }
}

public struct Completion: Equatable {
    public let viable, ideal: Int
    public func label(_ value:Int) -> String { value == 0 ? "0 observed" : "≈" + String(value) + "%" }
}

extension Strategy {
    // Reproducible random stream to prevent fluctuating advice on identical frames.
    public func simulate(_ s:Session,_ history:OfferHistory) -> Completion {
        let hand = s.hand, taken = hand.picks
        guard possible(taken), let c = Catalog.shared.champion(s.teams.allies[0]) else { return Completion(viable:0,ideal:0) }
        let tiers = ["Silver","Gold","Prismatic"]
        var seed: UInt64 = 712356
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 32) / 4294967296
        }
        var pools = [[(String,Double)]](), frequencies = [[Double]]()
        for r in 1...4 {
            var counts = [Double]()
            for tier in tiers {
                let sample = history.samples(c.id,rarity:tier,round:r)
                counts.append(Double(history.opening(tier,round:r)) + 12)
                let cards = Catalog.shared.augments.filter { $0.rarity == tier && !hand.seen.contains($0.name) }
                let prior = cards.map { sample.prior(c,$0.name) }
                let mass = max(1,prior.reduce(0,+))
                var sum = 0.0
                pools.append(zip(cards,prior).map { card,w in
                    sum += 50*w/mass + (sample.weights[card.name] ?? 0)
                    return (card.name,sum)
                })
            }
            frequencies.append(counts)
        }
        let trials = 800
        var hits = 0, perfect = 0
        let target = ideal
        let first = taken.count
        guard first < 4 else { return Completion(viable:viable(taken) ? 100:0,ideal:target.allSatisfy(taken.contains) ? 100:0) }
        let current = hand.offers.map { Catalog.shared.augment($0)?.rarity }.map { t in tiers.firstIndex(of:t ?? "") }
        for _ in 0..<trials {
            var seen = Set<String>(), picks = taken
            for r in first..<4 {
                let weights = frequencies[r], x = random()*weights.reduce(0,+)
                let tier = x < weights[0] ? 0 : x < weights[0]+weights[1] ? 1 : 2
                func draw(_ t:Int) -> String {
                    let p = pools[r*3+t]
                    guard let limit = p.last?.1 else { return "" }
                    for _ in 0..<20 {
                        let y = random()*limit
                        var lo = 0, hi = p.count
                        while lo < hi {
                            let mid = (lo+hi)/2
                            if p[mid].1 > y { hi = mid } else { lo = mid+1 }
                        }
                        if seen.insert(p[lo].0).inserted { return p[lo].0 }
                    }
                    return ""
                }
                let needed = missing(picks)
                func value(_ card:String) -> Int {
                    if card.isEmpty || avoid.contains(card) { return -1 }
                    if let g = needed.first(where:{$0.contains(card)}) { return g.first == card ? 3 : 2 }
                    return extras.contains(card) ? 1 : 0
                }
                let live = r == first && current.contains(where:{$0 != nil})
                let count = live ? current.count : 3
                var row = (0..<count).map { live && current[$0] != nil ? hand.offers[$0] : draw(tier) }
                let hold = row.indices.max { value(row[$0]) < value(row[$1]) }!
                for i in row.indices where !(live && hand.spent.contains(i)) {
                    if i == hold && value(row[i]) > 0 { continue }
                    let base = live ? current[i] ?? tier : tier
                    row[i] = draw(live && hand.golden.contains(i) ? min(2,base+1) : base)
                }
                let pick = row.max { value($0) < value($1) }!
                picks.append(pick)
                if !possible(picks) { break }
            }
            if viable(picks) {
                hits += 1
                if target.allSatisfy(picks.contains) { perfect += 1 }
            }
        }
        func pct(_ n:Int) -> Int { n == 0 ? 0 : n == trials ? 100 : min(99,max(1,Int((Double(n)*100/Double(trials)).rounded()))) }
        return Completion(viable:pct(hits),ideal:pct(perfect))
    }
}
