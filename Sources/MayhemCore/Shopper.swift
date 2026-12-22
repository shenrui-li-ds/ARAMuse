import Foundation
#if os(macOS)
import AppKit
#endif

public struct Shop: Equatable {
    public var gold: Int?
    public var owned: [Int]
    public var enemy: [[Int]]
    public init(gold: Int? = nil, owned: [Int] = [], enemy: [[Int]] = []) {
        self.gold = gold
        self.owned = owned
        self.enemy = enemy
    }
}

public struct ShopItem: Decodable, Identifiable {
    public let id, cost: Int
    public let name: String
    let buy: Bool
    let parts: [Int]
    let tags: [String]
    private let sprite: String
    private let x, y: Int

    static let items: [Int: Self] = {
        guard let url = Catalog.resources.url(forResource: "items", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Self].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }()
#if os(macOS)
    private static let pictures: [Int:CGImage] = {
        var sheets = [String:CGImage]()
        var icons = [Int:CGImage]()
        for item in items.values {
            if sheets[item.sprite] == nil,
               let url = Catalog.resources.url(forResource: item.sprite, withExtension: nil),
               let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                sheets[item.sprite] = CGImageSourceCreateImageAtIndex(source, 0, nil)
            }
            icons[item.id] = sheets[item.sprite]?.cropping(to: CGRect(x: item.x,y: item.y,width: 48,height: 48))
        }
        return icons
    }()
    public var icon: CGImage? { Self.pictures[id] }
#endif
    public static func get(_ id: Int) -> Self? { items[id] }
    static func canonical(_ id: Int, name: String?) -> Int {
        if id == 223084 { return 3084 }
        if items[id] != nil || name == nil { return id }
        return items.values.filter { $0.name == name }.map(\.id).min() ?? id
    }
}

public struct ShoppingPlan {
    public let championID: String
    let reasons: [Int:String]
    public func stats(_ item: ShopItem) -> ItemStats? { ItemStats.lookup(championID,item.id) }
    public func explanation(_ item: ShopItem) -> String { reasons[item.id] ?? reason }
    public let targets: [ShopItem]
    public var path: [ShopItem] { Array(targets.prefix(3)) }
    public let next: ShopItem?
    public let price: Int
    public let reason: String
    public let remaining: Int
}
public struct Plans {
    public let active: ShoppingPlan?
    public let previews: [ShoppingPlan?]
}

public enum Shopper {
    static let manaless: Set<String> = ["Akali","Katarina","Rumble","Kennen","Mordekaiser","Vladimir","Shen","Zed","Garen","Dr. Mundo","Zac","Sett","Briar","Yasuo","Yone","Tryndamere","Lee Sin","Riven","Rek'Sai","Renekton","Kled","Gnar","Ambessa","Aatrox","Shyvana","Viego","Rengar"]
    // Each recipe branch consumes matching components from the same multiset.
    // A completed subassembly never also claims its own ingredients.
    private struct Step {
        let item: ShopItem
        let cost: Int
        let used: Int
    }

    private static func recipe(_ id: Int, owned: inout [Int], steps: inout [Step]) -> Int {
        guard let item = ShopItem.get(id) else { return 0 }
        if let index = owned.firstIndex(of: id) {
            owned.remove(at: index)
            return item.cost
        }
        let start = owned.count
        var credit = 0
        for part in item.parts { credit += recipe(part, owned: &owned, steps: &steps) }
        if item.buy {
            steps.append(Step(item: item, cost: max(0,item.cost-credit), used: start-owned.count))
        }
        return credit
    }

    static func purchase(_ id:Int,_ bag:[Int], hydra:Bool = false) -> (cost:Int,used:[Int])? {
        guard compatible(id,with:bag,hydra:hydra), ShopItem.get(id)?.buy == true else { return nil }
        var leftovers = bag, steps = [Step]()
        _ = recipe(id,owned:&leftovers,steps:&steps)
        guard leftovers.count < 6, let step = steps.last else { return nil }
        var used = bag
        for item in leftovers { if let i = used.firstIndex(of:item) { used.remove(at:i) } }
        return (step.cost,used)
    }
    static func remaining(_ id: Int, owned: [Int]) -> Int {
        var bag = owned, steps = [Step]()
        let credit = recipe(id, owned: &bag, steps: &steps)
        return max(0, (ShopItem.get(id)?.cost ?? 0)-credit)
    }

    private static let groups: [Set<Int>] = [
        [3003,3040,3004,3042,3119,3121], [3033,3036,6694,3302,3071],
        [3135,3137,8010], [3053,3156,6673], [3074,3748,6631,6698],
        [3078,3100,6662,2510], [3006,3008,3009,3020,3047,3111,3158],
        [3084,223084], [3089,228002], [3157,228002], [3074,226668]
    ]
    private static func compatible(_ id: Int, with bag: [Int], hydra:Bool = false) -> Bool {
        if bag.contains(id) { return false }
        if ShopItem.get(id)?.tags.contains("Boots") == true &&
            bag.contains(where: { $0 != 1001 && ShopItem.get($0)?.tags.contains("Boots") == true }) { return false }
        for q in Quest.recipes.values where bag.contains(q.reward) && q.parts.contains(id) { return false }
        if hydra && [3074,6698,3748].contains(id) && !bag.contains(6631) { return true }
        return !groups.contains { $0.contains(id) && !$0.isDisjoint(with: bag) }
    }

    static let upgrades: [String:Int] = [
        "Upgrade Infinity Edge":3031, "Upgrade Stormsurge":4646, "Upgrade Collector":6676,
        "Upgrade Zhonya's":3157, "Upgrade Sundered Sky":6610, "Upgrade Ravenous Hydra":3074,
        "Upgrade Sword of Blossoming Dawn":124011, "Upgrade Death's Dance":6333,
        "Steel Your Heart":3084, "Wooglet's Witchcap":3089
    ]

    private enum Style {
        case marksman, mage, tank, fighter, assassin, support
        var base: [Int] {
            switch self {
            case .marksman: return [3032,3006,3031,3085,3036,3072,6673,3046]
            case .mage: return [6655,3020,4645,3089,3135,3157,3102,4629]
            case .tank: return [3084,3111,3068,6665,3075,3065,3083,2502]
            case .fighter: return [6610,3047,3071,3053,6333,3065,3161,6665]
            case .assassin: return [3142,3158,6696,6694,3814,6692,6676]
            case .support: return [6617,3158,3107,3504,6616,6621,2065,3222]
            }
        }
        static func resolve(_ c: Champion) -> Style {
            switch c.name {
            case "Katarina","Akali","Ekko","Fizz","Kassadin","LeBlanc","Evelynn","Nidalee",
                 "Gwen","Lillia","Mordekaiser","Rumble","Teemo","Diana","Sylas","Kennen","Gragas",
                 "Morgana","Elise","Singed","Shaco","Kayle","Galio","Azir","Karthus": return .mage
            case "Thresh","Taric","Rakan","Leona","Alistar","Blitzcrank": return .tank
            case "Pyke","Naafiri","Qiyana","Talon","Zed","Kha'Zix","Rengar": return .assassin
            case "Karma","Seraphine","Senna","Milio","Lulu","Sona","Soraka","Janna","Nami","Yuumi","Ivern": return .support
            case "Yasuo","Yone","Tryndamere","Nilah": return .marksman
            default:
                switch c.tags.first {
                case "Marksman": return .marksman
                case "Mage": return .mage
                case "Tank": return .tank
                case "Support": return .support
                case "Assassin": return .assassin
                default: return .fighter
                }
            }
        }
    }

    public static func plans(_ s: Session, strategy: StrategyPlan? = nil, route:String? = nil) -> Plans {
        guard let me = Catalog.shared.champion(s.teams.allies[0]) else {
            return Plans(active: nil, previews: [nil,nil,nil])
        }
        let style = Style.resolve(me)
        let allies = s.teams.allies.compactMap(Catalog.shared.champion)
        let noFront = allies.count == 5 && !allies.contains(where: \.front)
        let enemies = s.teams.enemies.compactMap(Catalog.shared.champion)
        let builds = s.shop.enemy.map { $0.compactMap(ShopItem.get) }
        func stacks(_ tag: String) -> Bool {
            builds.flatMap { $0 }.filter { $0.cost >= 800 && $0.tags.contains(tag) }.count >= 2
        }
        let armor = stacks("Armor"), resist = stacks("SpellBlock")
        let magic = stacks("SpellDamage"), physical = stacks("Damage")
        let healing = stacks("LifeSteal") || enemies.contains { ["Soraka","Vladimir","Aatrox","Dr. Mundo","Briar","Warwick"].contains($0.name) }
        let health = stacks("Health") || enemies.filter(\.front).count >= 3
        let dive = enemies.filter(\.dives).count >= 2
        let ap = style == .mage || style == .support
        let noMana = Self.manaless.contains(me.name)
        func make(_ extra: String?) -> ShoppingPlan {
            let picks = s.hand.picks + (extra.map { [$0] } ?? [])
            let hydra = picks.contains("Ultra Hydra")
            let fit = RouteFit.rank(s.teams,picks,s.shop,pin:route,strategy:strategy).first
            var candidates = [Int:(Int,String)]()
            func add(_ id: Int,_ score: Int,_ reason: String) {
                guard let item = ShopItem.get(id), item.buy, item.cost > 0,
                      compatible(id,with:s.shop.owned,hydra:hydra), score > (candidates[id]?.0 ?? 0) else { return }
                if id == 6673 && style != .marksman { return }
                if id == 123430 && !picks.contains(where: { ["Jeweled Gauntlet","Vulnerability","Jeweled Bracelet"].contains($0) }) { return }
                if noMana && item.tags.contains("Mana") { return }
                if item.tags.contains("Boots") && me.name == "Cassiopeia" { return }
                if id == 3085 && me.range < 300 { return }
                candidates[id] = (score,reason)
            }
            for (i,id) in style.base.enumerated() { add(id,100-i*8,"\(me.name) core build") }
            // Only add well-observed finished items, never quest rewards or components.
            for (id,stat) in ItemStats.table[me.id] ?? [:] where stat.games >= 10 && stat.pick >= 10 {
                guard let item = ShopItem.get(id), id < 10000, item.cost >= 2200,
                      !item.tags.contains("Consumable"), !item.tags.contains("Boots") else { continue }
                add(id,94,"Common on " + me.name + " in Mayhem")
            }
            switch me.name {
            case "Trundle":
                add(3078,119,"Spellblade after Chomp")
                add(3065,104,"Amplify healing from Subjugate")
                add(3153,103,"Repeated attacks against high HP")
            case "Singed","Brand","Zyra","Teemo","Swain","Cassiopeia","Malzahar","Karthus","Mordekaiser","Rumble","Lillia":
                add(6653,118,"Sustained spell damage")
                add(3116,98,"Slow enemies with repeated spells")
            case "Vayne","Kalista","Kog'Maw","Varus","Kayle","Master Yi","Kai'Sa":
                add(3153,116,"Repeated on-hit damage")
                add(3124,99,"Stack on-hit effects")
            case "Jhin","Miss Fortune","Samira","Draven","Caitlyn":
                add(6676,115,"Burst and critical strikes")
                add(3031,99,"Critical damage")
            case "Ezreal","Smolder","Corki","Jayce":
                add(3004,112,"Mana for repeated casts")
                add(3078,105,"Weave attacks between casts")
            case "Malphite","Rammus": add(3075,111,"Armor scaling")
            default: break
            }
            if noMana && ap { add(3152,110,"Manaless spell damage") }
            if armor && style == .marksman { add(healing ? 3033 : 3036,151,"Enemy armor stacking") }
            if armor && style == .fighter { add(3071,151,"Shred enemy armor") }
            if armor && style == .assassin { add(6694,151,"Enemy armor stacking") }
            if resist && ap { add(style == .support ? 3137 : 3135,151,"Enemy magic resistance") }
            if healing { add(ap ? 3165 : style == .tank ? 3075 : style == .marksman ? 3033 : 6609,138,"Reduce enemy healing") }
            if health && style == .mage { add(6653,130,"Burn high-health enemies") }
            if health && style == .marksman { add(3153,130,"On-hit damage against high HP") }
            if noFront && (style == .marksman || style == .mage) {
                add(style == .marksman ? 6673 : 3157,145,"No allied frontline · Protect yourself")
            }
            if dive && style == .mage { add(3157,129,"Stasis against divers") }
            if dive && style == .marksman { add(6673,129,"Shield against burst") }
            if magic && !physical { add(style == .tank ? 2504 : ap ? 3102 : 3156,121,"Enemy magic damage items") }
            if physical && !magic { add(style == .tank ? 3143 : ap ? 3157 : 3047,121,"Enemy physical damage items") }

            for (index,pick) in picks.enumerated() {
                let priority = 165 + index
                func boost(_ id: Int, _ why: String) { add(id, priority, "\(pick) · \(why)") }
                if let item = upgrades[pick] { add(item,190+index,"\(pick) · Item synergy"); continue }
                switch pick {
                case "Overflow","Mind to Matter","Blue Barrier":
                    boost(style == .tank ? 3119 : ap ? 3003 : 3004,"Mana scaling")
                case "Magic Missile","Infernal Conduit","FireFox":
                    boost(ap || style == .tank ? 6653 : 3161,"Repeated spell hits")
                case "Phenomenal Evil","Archmage","Eureka","ADAPt","Witchful Thinking","Big Brain":
                    boost(3089,"Amplify ability power")
                case "Recursion","Infinite Recursion","Ultimate Recursion":
                    boost(ap ? 4645 : style == .tank ? 3083 : 3031,"Spend less on haste")
                case "Marksmage","Juiced","Ethereal Weapon","Mystic Punch","Light 'Em Up!":
                    boost(ap ? 3115 : 3124,"On-hit synergy")
                case "Upgrade Sheen": boost(ap ? 3100 : 3078,"Spellblade")
                case "Upgrade Immolate": boost(magic ? 6664 : 3068,"Immolate")
                case "Critical Healing","First-Aid Kit","All For You","Laser Heal","Our Healing":
                    boost(6617,"Healing and shielding")
                case "Heavy Hitter","Heavy Is The Crown": boost(3748,"Health scaling")
                case "From Downtown","Skilled Sniper": boost(ap ? 4628 : 3094,"Long-range pressure")
                case "escAPADe","Blunt Force": boost(3072,"Attack damage")
                default:
                    switch Matchup.family[pick] {
                    case "crit": boost(ap ? 123430 : 3031,"Critical strikes")
                    case "attack": boost(ap ? 3115 : pick == "Critical Rhythm" ? 3032 : 6672,"Repeated attacks")
                    case "reach": boost(3094,"Extended attack range")
                    case "bulk": boost(style == .tank || style == .fighter ? 3084 : ap ? 4633 : 3748,"Health scaling")
                    case "guard": boost(ap ? 3157 : style == .tank ? 6665 : style == .marksman ? 6673 : style == .fighter ? 3053 : 3814,"Survive burst")
                    case "magic": boost(4645,"Spell damage")
                    case "sustain": boost(style == .tank ? 3065 : ap ? 4633 : 3072,"Sustain")
                    case "shred": boost(ap ? 6653 : 3153,"Anti-frontline")
                    default: break
                    }
                }
            }
            if let p = strategy, p.build.possible(picks), p.status != "Pivot",
               p.active || p.build.viable(picks) || ((p.pinned || p.risk == .highRoll) && p.build.missing(picks).count < p.build.groups.count) {
                for (i,id) in p.build.items.enumerated() {
                    add(id,245-i*24,p.build.name + " · Strategy target")
                }
            }
            if let fit, fit.pinned || (!picks.isEmpty && fit.score > 0) {
                let strength = fit.pinned ? 203 : fit.score >= 11 ? 145 : 108
                for (i,id) in fit.route.items.enumerated() {
                    let boots = ShopItem.get(id)?.tags.contains("Boots") == true
                    add(id,strength-i*8-(boots ? 22 : 0),fit.route.name + " · " + fit.reasons.prefix(2).joined(separator:" + "))
                }
            }
            for card in picks {
                guard let quest = Quest.recipes[card], !s.shop.owned.contains(quest.reward) else { continue }
                for (i,id) in quest.parts.enumerated() {
                    add(id,480-i*50,card + " · Complete " + (ShopItem.get(quest.reward)?.name ?? "quest"))
                }
            }
            if picks.contains("Steel Your Heart") { add(3084,320,"Start Heartsteel stacking") }
            return plan(candidates,shop:s.shop,championID:me.id,hydra:hydra)
        }
        return Plans(active: make(nil), previews: s.hand.offers.map { $0.isEmpty ? nil : make($0) })
    }

    private static func plan(_ candidates: [Int:(Int,String)], shop: Shop, championID: String, hydra:Bool) -> ShoppingPlan {
        var ranked = [(item:ShopItem, score:Int, reason:String, steps:[Step])]()
        for (id,entry) in candidates {
            guard let item = ShopItem.get(id) else { continue }
            var bag = shop.owned, steps = [Step]()
            let credit = recipe(id, owned: &bag, steps: &steps)
            if shop.owned.count >= 6 && credit == 0 { continue }
            // Give partly built items a bounded preference over a fresh build.
            let evidence = ItemStats.lookup(championID,id)?.bonus ?? 0
            let reason = entry.1 + (credit > 0 ? " · Parts owned" : "")
            ranked.append((item,entry.0 + min(30,credit/60) + evidence,reason,steps))
        }
        ranked.sort { $0.score == $1.score ? $0.item.id < $1.item.id : $0.score > $1.score }
        var path = [ShopItem]()
        var projected = shop.owned
        for candidate in ranked where path.count < 6 {
            guard compatible(candidate.item.id, with:path.map(\.id),hydra:hydra) else { continue }
            var remaining = projected, steps = [Step]()
            _ = recipe(candidate.item.id, owned: &remaining, steps: &steps)
            guard remaining.count < 6 else { continue }
            projected = remaining + [candidate.item.id]
            path.append(candidate.item)
        }
        guard let best = ranked.first, let goal = best.steps.last else {
            let message = shop.owned.count >= 6 ? "Inventory full · No compatible upgrade" : "Core build complete"
            return ShoppingPlan(championID:championID,reasons:[:],targets: [],next:nil,price:0,reason:message,remaining:0)
        }
        let legal = best.steps.filter { shop.owned.count < 6 || $0.used > 0 }
        let budget = shop.gold ?? Int.max
        let affordable = legal.filter { $0.cost <= budget }
        let step = goal.cost <= budget ? goal : affordable.max { $0.item.cost < $1.item.cost }
            ?? legal.min { $0.cost < $1.cost } ?? goal
        let reasons = Dictionary(uniqueKeysWithValues: ranked.map { ($0.item.id,$0.reason) })
        return ShoppingPlan(championID:championID,reasons:reasons,targets:path,next:step.item,price:step.cost,reason:best.reason,remaining:goal.cost)
    }
}
