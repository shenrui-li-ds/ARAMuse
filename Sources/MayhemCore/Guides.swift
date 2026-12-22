import Foundation

public struct GuideData: Decodable {
    public let version,patch,dataDate:String
    public let routes:[String:[BuildRoute]]
    let entries:[ComboEntry]
    public var combos:[Strategy] { entries.map { $0.strategy(patch, dataDate) } }
    public let guides:[String]
    let singles:[String:[String]]
    let aliases:[String:String]
    public static let current: GuideData? = {
        guard let url = Catalog.resources.url(forResource:"guides",withExtension:"json"),
              let bytes = try? Data(contentsOf:url),
              let data = try? JSONDecoder().decode(Self.self,from:bytes),
              data.version == Catalog.shared.version else { return nil }
        return data
    }()
    public static func merged(_ custom: [Strategy]) -> [Strategy] {
        let ids = Set(custom.map(\.id))
        return custom + (current?.combos ?? []).filter { !ids.contains($0.id) }
    }
}

struct ComboEntry: Decodable {
    let slug,hero:String
    let cards:[String]
    func strategy(_ patch:String,_ date:String, tier:String = "") -> Strategy {
        let credit = tier.isEmpty ? "Community" : "Editorial " + tier
        return Strategy(id:"combo-"+slug,name:cards.prefix(2).joined(separator:" + "),champions:[hero],
            groups:cards.map { [$0] },extras:[],avoid:[],items:[],
            fallback:"Keep the strongest compatible item path.",source:"https://arammayhem.com/combo/"+slug+"/",
            loop:"\(credit) · \(patch) · \(date) · \(cards.count) cards",timing:nil)
    }
}

public struct BuildRoute: Decodable, Identifiable {
    public let id,name,skill:String
    public let types,likes,traps:[String]
    public let items:[Int]
    public var style:String {
        types.isEmpty ? name : types.map { $0.replacingOccurrences(of:"ap-",with:"AP ") }.joined(separator:" / ")
    }
    public var source:String { "https://arampick.com/en/champions/" + id.components(separatedBy:"-c")[0] + "/" }
    public func warning(_ title:String) -> String {
        let why:String
        switch (name,title) {
        case ("Drain Aatrox","Dual Wield"): why = "Q edge hits do not use extra attack bolts"
        case ("Drain Aatrox","Archmage"): why = "Random refunds cannot reliably reset Q"
        case ("Tanky Aatrox","Big Shot"): why = "No crit investment to exploit the conversion"
        case (_,"Glass Cannon"): why = "Losing max health weakens the frontline"
        case (_,"Purist - Caster"): why = "Attack speed becomes haste"
        case (_,"Draw Your Sword"): why = "Shorter reach costs safe uptime"
        default: why = "Guide flags a poor fit for this path"
        }
        return name + " trap · " + why
    }
}

public struct RouteFit: Identifiable {
    public let route:BuildRoute
    public var id:String { route.id }
    public let score:Int
    public let reasons:[String]
    public let pinned:Bool
    public static func rank(_ teams:Teams,_ picks:[String],_ shop:Shop, pin:String? = nil, strategy:StrategyPlan? = nil) -> [Self] {
        let me = teams.allies[0]
        guard let routes = GuideData.current?.routes[me] else { return [] }
        let enemies = teams.enemies.compactMap(Catalog.shared.champion)
        let allies = teams.allies.dropFirst().compactMap(Catalog.shared.champion)
        let protected = allies.contains(where: \.front)
        let dive = enemies.filter(\.dives).count >= 2
        let frontline = enemies.filter(\.front).count >= 2
        let antiheal = shop.enemy.joined().contains { [3033,3076,3075,3123,3165,6609,3916].contains($0) }
        let core = strategy.flatMap { $0.status != "Pivot" && ($0.pinned || $0.active) ? $0.build.items : nil } ?? []
        return routes.map { r in
            var score = 0, why = [String]()
            func add(_ n:Int,_ reason:String) { score += n; why.append(reason) }
            let t = Set(r.types)
            for card in picks {
                if r.likes.contains(card) { add(15,card) }
                if r.traps.contains(card) { add(-20,"Conflict · " + card) }
            }
            for item in shop.owned where r.items.contains(item) && ShopItem.get(item)?.tags.contains("Boots") == false {
                add(11,ShopItem.get(item)?.name ?? "Inventory")
            }
            if !Set(core).isDisjoint(with:r.items.filter { ShopItem.get($0)?.tags.contains("Boots") == false }) { add(9,"Strategy items") }
            if frontline && t.contains("on-hit") { add(9,"Sustained hits into frontline") }
            if dive && !t.isDisjoint(with:["poke","lethality","battle-mage"]) { add(7,"Range or durability against dive") }
            if !dive && protected && !t.isDisjoint(with:["crit","ap-burst"]) { add(5,"Allied peel") }
            if !protected && allies.count == 4 && t.contains("tank") { add(12,"Solo frontline") }
            if protected && !t.isDisjoint(with:["ap-tank","bruiser"]) { add(5,"Follow up allied engage") }
            if t.contains("enchanter") && antiheal { add(5,"Favor shields into anti-heal") }
            if why.isEmpty { why.append("Champion guide") }
            return Self(route:r,score:score,reasons:why,pinned:r.id == pin)
        }.sorted {
            if $0.pinned != $1.pinned { return $0.pinned }
            return $0.score == $1.score ? $0.id < $1.id : $0.score > $1.score
        }
    }
}

public enum Quest {
    public static let recipes:[String:(reward:Int,parts:[Int])] = [
        "Wooglet's Witchcap":(228002,[3089,3157]),
        "Icathia's Fall":(223069,[3068,6664]),
        "Ultra Hydra":(226668,[3074,6698,3748])
    ]
    static let actions = ["Pursuit of Haste","Pursuit of Power","Multishot","From Downtown","Pressure Cooker","Bouncing Bees","Urf's Champion"]
    public static func next(_ picks:[String],_ bag:[Int]) -> String? {
        for pick in picks {
            guard let q = recipes[pick], !bag.contains(q.reward) else { continue }
            let missing = q.parts.filter { !bag.contains($0) }
            let names = missing.compactMap { ShopItem.get($0)?.name }
            return pick + " · " + (names.isEmpty ? "Check merge in shop" : names.joined(separator:" → "))
        }
        return nil
    }
    public static func empower(_ card:String, _ fit:RouteFit?) -> String? {
        guard let fit else { return nil }
        let skill = fit.route.skill
        switch card {
        case "Pursuit of Power","Pursuit of Haste","Multishot":
            return "Favor repeated champion hits · Try " + skill + " if reliable"
        case "Bread And Butter": return "Haste · Repeat Q"
        case "Bread And Jam": return "Haste · Repeat W"
        case "Bread and Cheese": return "Haste · Repeat E"
        case "One Hit Wonder": return "Use a burst spell you can afford to cast less often"
        case "Chain Reaction": return "Choose a knockback that can cause a collision"
        case "Tripleshot": return "Prefer a single-target projectile"
        case "Urf's Champion": return "Tag multiple enemies for takedowns · Check Spatula progress"
        case "Pressure Cooker": return "Keep burns ticking for quest progress"
        case "From Downtown": return "Prioritize long-range spell hits"
        case "Bouncing Bees": return "Line up bounces onto champions"
        default: return nil
        }
    }
}
