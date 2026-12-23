import Foundation

public struct Option {
    public let stats: AugmentStats?
    public let score: Int
    public let reasons: [String]
    public var fit: String {
        switch score {
        case 78...: return "Excellent"
        case 65...: return "Strong"
        case 50...: return "Flexible"
        default: return "Situational"
        }
    }
}
public struct Comparison {
    public let odds: [RollOdds?]
    public let options: [Option]
    public let best, roll: Int?
    public let plan, alternative, rollText: String
}

struct Matchup {
    var strategy: StrategyPlan?
    var fit: RouteFit?
    var learned = [String:LearnedPair]()
    var level = 0
    let me: Champion
    let dive, poke, thick, noFront: Bool
    let plan, alternative: String
    let history: Set<String>

    let gear: [ShopItem]
    let enemyGear: [ShopItem]
    let picks: [String]
    init?(_ teams: Teams, picks: [String], shop: Shop = Shop()) {
        self.picks = picks
        gear = shop.owned.compactMap(ShopItem.get)
        enemyGear = shop.enemy.flatMap { $0 }.compactMap(ShopItem.get)
        let db = Catalog.shared
        guard let player = db.champion(teams.allies[0]) else { return nil }
        me = player
        let own = teams.allies.compactMap(db.champion)
        let foe = teams.enemies.compactMap(db.champion)
        let divers = foe.filter(\.dives)
        let tanks = foe.filter(\.front)
        let ranged = foe.filter { $0.range >= 550 || $0.tags.first == "Mage" }
        dive = divers.count >= 2
        thick = tanks.count >= 3
        poke = ranged.count >= 3
        noFront = own.count == 5 && !own.contains(where: \.front)
        history = Set(picks.compactMap { Self.family[$0] })
        let carry = own.first { $0.tags.first == "Marksman" }?.name ?? "your backline"
        let front = own.dropFirst().first(where: \.front)?.name ?? "your team"
        let back = foe.first { !$0.front && !$0.dives }?.name ?? "their backline"
        if own.count + foe.count < 10 {
            plan = "Add both teams to compare threats. The first ally is your champion."
            alternative = "Current fit uses the champions you’ve entered."
        } else if dive {
            plan = "Expect dives from \(divers[0].name) and \(divers[1].name). Save crowd control for their landing and keep \(carry) in peel range."
            alternative = "After the first dash, focus the isolated diver before chasing."
        } else if thick {
            plan = "Three or more frontliners. Kite \(tanks[0].name) back and focus one target. Favor sustained damage and penetration."
            alternative = "If their frontline splits, collapse on \(back) instead."
        } else if noFront {
            plan = "No clear frontline. Thin waves at range and check brush with safe abilities. Avoid trading in open space."
            alternative = "Punish \(back) only after a catch or a missed engage."
        } else if poke {
            let move = player.front ? "engage on" : "follow \(front) onto"
            plan = "Break the siege. Use the wave for cover and \(move) \(back) after a key spell misses."
            alternative = carry == player.name ? "If you can’t get in range, clear quickly and stay behind \(front)." :
                "If entry is denied, clear quickly and protect \(carry) from chip damage."
        } else {
            plan = "Fight front to back. Play near \(front) and keep \(carry) free to hit the closest threat."
            alternative = "Look for a side angle on \(back) once their control spells are down."
        }
    }

    static let family: [String:String] = {
        let groups = [
            "attack": "Deft|Critical Rhythm|Dual Wield|Tap Dancer|Symphony of War|Typhoon|Light 'Em Up!|Twin Fire|Firebrand|Double Tap|Fan The Hammer|Tripleshot|Multishot",
            "reach": "Scoped Weapons|Scopier Weapons|Scopiest Weapons",
            "magic": "Magic Missile|Phenomenal Evil|Witchful Thinking|Eureka|Infernal Conduit|Archmage|Big Brain|Skilled Sniper|Upgrade Stormsurge|Wooglet's Witchcap",
            "bulk": "Tank Engine|Steel Your Heart|Celestial Body|Goliath|Heavy Hitter|Mountain Soul|Slime Time|Upgrade Immolate|Protein Shake|Fortified|Courage of the Colossus",
            "guard": "Escape Plan|Blue Barrier|Can't Touch This|Veil of Warding|Upgrade Zhonya's|Dawnbringer's Resolve|Steadfaster Presence|Divine Intervention",
            "sustain": "Ocean Soul|Goredrink|Soul Siphon|Salvation|First-Aid Kit|Rejuvenation|Siphon",
            "crit": "It's Critical|Upgrade Infinity Edge|Vulnerability|Jeweled Gauntlet|Jeweled Bracelet",
            "shred": "Thread the Needle|Erosion|Giant Slayer|Take'em Down Down Down"
        ]
        var result: [String:String] = [:]
        for (family,names) in groups {
            for name in names.components(separatedBy: "|") { result[name] = family }
        }
        return result
    }()

    func rate(_ a: Augment) -> Option {
        let role = me.tags[0]
        var score = 53 - a.tier * 5
        var reasons = [String]()
        func add(_ bonus: Int, _ why: String) {
            score += bonus
            reasons.append(why + (bonus >= 0 ? " +" : " ") + String(bonus))
        }
        let stats = AugmentStats.table[me.id]?[a.name]
        if let stats {
            let weight = 12 - stats.tier * 5 + min(4,Int(stats.popular))
            add(weight,me.name + " tier and popularity")
        }
        for (source,label) in [("meta","METAsrc"),("mob","Mobalytics")] {
            if let tier = Rankings.grades[me.id]?[source]?[a.name] {
                add(tier == "S+" ? 5 : tier == "S" ? 4 : 2,label + " " + tier)
            }
        }
        let peers = a.featured.compactMap(Catalog.shared.champion)
        if a.featured.contains(me.name) {
            add(stats == nil ? 28 : 16, "Featured for \(me.name)")
        } else if peers.filter({ $0.tags.first == role }).count >= 2 {
            add(14, "Similar playstyle")
        } else if !peers.isEmpty && !peers.contains(where: { $0.tags.contains(role) }) {
            add(-7, "Weak role match")
        }
        let family = Self.family[a.name] ?? ""
        let marksman = role == "Marksman"
        if family == "attack" && marksman { add(10, "Sustained attacks") }
        if family == "magic" && role == "Mage" { add(10, "Spell damage") }
        if family == "bulk" && me.front { add(10, "Frontline durability") }
        if family == "bulk" && marksman { add(-14, "Trades damage for health") }
        if family == "magic" && marksman && !me.tags.contains("Mage") { add(-10, "Spell focus") }
        if family == "attack" && role == "Mage" && !me.tags.contains("Marksman") { add(-10, "Needs repeated autos") }
        if dive && ["bulk","guard"].contains(family) { add(11, "Survive dives") }
        if noFront && ["guard","reach","bulk"].contains(family) { add(8, "Limited peel") }
        if poke && ["reach","sustain"].contains(family) { add(12, "Into poke") }
        if thick && ["attack","shred"].contains(family) { add(12, "Into frontline") }
        if family == "reach" && marksman { add(9, "Safer autos") }
        if !family.isEmpty && (history.contains(family) ||
            (["attack","crit","reach"].contains(family) && !history.isDisjoint(with: ["attack","crit","reach"]))) {
            add(8, "Build synergy")
        }
        if let id = Shopper.upgrades[a.name], let owned = gear.first(where: { $0.id == id }) {
            add(24,"Already own " + owned.name)
        } else {
            let tag = ["attack":"AttackSpeed","magic":"SpellDamage","bulk":"Health","crit":"CriticalStrike","sustain":"LifeSteal"][family]
            if let item = gear.first(where: { item in
                if a.name == "Mystic Punch" { return item.tags.contains("OnHit") || item.id == 3078 }
                if ["Overflow","Mind to Matter","Blue Barrier"].contains(a.name) { return item.tags.contains("Mana") }
                return tag.map { item.tags.contains($0) } ?? false
            }) { add(7,"Fits " + item.name) }
        }
        if family == "shred" && enemyGear.filter({ $0.tags.contains("Armor") || $0.tags.contains("SpellBlock") }).count >= 2 {
            add(10,"Enemy resistance items")
        }
        if ["attack","shred"].contains(family) && enemyGear.filter({ $0.tags.contains("Health") }).count >= 2 {
            add(6,"Enemy health stacking")
        }
        let pairs = [["Tank Engine","Heavy Hitter"],["Goliath","Heavy Hitter"],["Steel Your Heart","Heavy Hitter"],
                     ["Phenomenal Evil","Archmage"],["Phenomenal Evil","Eureka"],["Overflow","Mind to Matter"],
                     ["Critical Rhythm","It's Critical"],["Mystic Punch","Ethereal Weapon"]]
        if let pick = picks.first(where: { p in p != a.name && pairs.contains { $0.contains(p) && $0.contains(a.name) } }) {
            add(10,"Combines with " + pick)
        }
        mechanics(a.name,add:add)
        if let p = strategy {
            let points = p.bonus(a.name)
            if points != 0 { add(points,p.build.name + " · " + p.risk.rawValue) }
        }
        if reasons.isEmpty { reasons.append("Overall tier only") }
        return Option(stats:stats, score: max(1,score), reasons: reasons)
    }
}

public enum Coach {
    public static func compare(_ teams: Teams, _ hand: Round, shop: Shop = Shop(), history: OfferHistory = OfferHistory(), strategy: StrategyPlan? = nil, route:String? = nil, level:Int? = nil, learned:[String:LearnedPair] = [:]) -> Comparison {
        let db = Catalog.shared
        var context = Matchup(teams, picks: hand.picks, shop:shop)
        context?.strategy = strategy
        context?.fit = RouteFit.rank(teams,hand.picks,shop,pin:route,strategy:strategy).first
        context?.level = level ?? 0
        context?.learned = learned
        let options = hand.offers.map { title -> Option in
            guard let a = db.augment(title), let context else { return Option(stats:nil, score: 0, reasons: []) }
            return context.rate(a)
        }
        let complete = Round.slotCounts.contains(options.count) && options.allSatisfy { $0.score > 0 } && Set(hand.offers).count == options.count
        let winner = complete ? options.indices.max { options[$0].score < options[$1].score } : nil
        var odds = [RollOdds?](repeating:nil,count:options.count)
        var roll: Int?
        var text = "Fill all slots to compare."
        if let winner, let context {
            var gain = 0.0
            var cache = [String:OfferPool]()
            text = "Keep your options. No clear reroll edge."
            for i in options.indices where !hand.spent.contains(i) {
                guard let offer = db.augment(hand.offers[i]) else { continue }
                let rarity = hand.golden.contains(i) ? (offer.rarity == "Silver" ? "Gold" : "Prismatic") : offer.rarity
                let pool = cache[rarity] ?? OfferPool(rarity:rarity,hand:hand,context:context,history:history)
                cache[rarity] = pool
                guard !pool.entries.isEmpty else { continue }
                let model = pool.odds(slot:options[i].score,best:options[winner].score)
                odds[i] = model
                // Each slot has its own reroll. Preserve the winner and prefer the
                // greatest expected gain over it, breaking ties by weaker fallback.
                let delta = model.expectedGain
                if i != winner && delta > 0 && (delta > gain || (delta == gain && options[i].score < options[roll ?? winner].score)) {
                    gain = delta
                    roll = i
                    text = "Roll #\(i+1) · \(model.percent(model.bestRate)) to beat best. Keep #\(winner+1)."
                }
            }
        }
        return Comparison(odds:odds, options: options, best: winner, roll: roll,
                          plan: context?.plan ?? "Connect to a match or enter your champion first.",
                          alternative: context?.alternative ?? "Press ⌃⌥S when the cards appear. Use ⌃⌥F to hide or show this panel.", rollText: text)
    }
}
