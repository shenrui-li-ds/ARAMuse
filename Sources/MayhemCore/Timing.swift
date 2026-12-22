import Foundation

public struct Combat {
    public var level, allyAlive, enemyAlive, stacks, takedowns, deaths: Int?
    public var haste, health, respawn, enemyBack: Double?
    public var dead: Bool?
    public var ranks = [String:Int]()
    public init() {}
}

public struct TimingRule: Codable {
    public var spell:String?
    public var targetSeconds, baseSeconds, refundSeconds:Double?
    public var targetHaste, item, warnGold, reserve, anvilCost, anvilLevel, maxRolls, minLevel, startSeconds, endSeconds, minAllies, stackGoal:Int?
    public init() {}
    var valid:Bool {
        let integers = [targetHaste,item,warnGold,reserve,anvilCost,anvilLevel,maxRolls,minLevel,startSeconds,endSeconds,minAllies,stackGoal]
        return integers.compactMap{$0}.allSatisfy{ (0...100000).contains($0) }
            && (spell == nil || Tempo.keys.contains(spell!))
            && (item == nil || ShopItem.get(item!)?.buy == true)
            && (targetSeconds ?? 1) >= 0.1 && (baseSeconds ?? 1) > 0 && (baseSeconds ?? 1) <= 1000
            && (refundSeconds ?? 0) >= 0 && (anvilCost ?? 750) > 0
            && (maxRolls ?? 4) <= 12 && (startSeconds ?? 0) <= (endSeconds ?? 100000)
            && (targetHaste ?? 0) <= 2000
    }
}

public struct Cooldown {
    public let key:String
    public let base,seconds,effective:Double
    public let gap:Int?
}

public struct TimingReport {
    public var title = "Timing"
    public var reset = "Waiting for a live snapshot"
    public var anvil = "Set a haste or cooldown target"
    public var item = ""
    public var cost:Int?
    public var ready = false
    public var loss:Int?
    public var rolls = 0
    public var spells = [Cooldown]()
    public var details = [String]()
    public var alert = false
}

public enum Tempo {
    static let keys = ["Q","W","E","R"]
    private struct DataSet:Decodable {
        let version:String
        let spells:[String:[[Double]]]
        let haste:[Int:[Int]]
    }
    private static let data:DataSet? = {
        guard let url = Catalog.resources.url(forResource:"cooldowns",withExtension:"json"),
              let bytes = try? Data(contentsOf:url), let d = try? JSONDecoder().decode(DataSet.self,from:bytes),
              d.version == Catalog.shared.version else { return nil }
        return d
    }()
    static func itemHaste(_ id:Int,_ ult:Bool) -> Int {
        guard let values = data?.haste[id] else { return 0 }
        return values[0] + (ult ? values[1] : 0)
    }
    public static func spell(_ champion:String,_ key:String,_ rank:Int,_ haste:Double,_ picks:[String],_ bag:[Int],_ rule:TimingRule) -> Cooldown? {
        guard let i = keys.firstIndex(of:key), rank > 0, haste >= 0,
              let id = Catalog.shared.champion(champion)?.id, let list = data?.spells[id]?[i], list.indices.contains(rank-1),
              !(key == "R" && picks.contains("Back To Basics")) else { return nil }
        let focus = rule.spell == key
        if ["Yasuo","Yone"].contains(id) && key == "Q" && !(focus && rule.baseSeconds != nil) { return nil }
        let base = (focus ? rule.baseSeconds : nil) ?? list[rank-1]
        guard base > 0 else { return nil }
        let bread = ["Bread And Butter","Bread And Jam","Bread and Cheese","Ultimate Recursion"]
        var effective = haste
        if picks.contains(bread[i]) { effective += i == 3 ? 50 : 100 }
        if i == 3 { effective += Double(bag.reduce(0){ $0 + itemHaste($1,true) - itemHaste($1,false) }) }
        let scaled = base * (picks.contains("Purist - Caster") ? 0.9 : 1)
        let refund = focus ? (rule.refundSeconds ?? 0) : 0
        let seconds = max(0,scaled*100/(100+effective) - refund)
        var gap:Int?
        if focus, let target = rule.targetSeconds {
            gap = max(0,Int(ceil(100*scaled/(target+refund)-100-effective-0.000001)))
        }
        return Cooldown(key:key,base:base,seconds:seconds,effective:effective,gap:gap)
    }

    // Empirical roll distribution includes no-haste offers. Stop at the target.
    static func chance(_ samples:[Int],_ n:Int,_ gap:Int) -> Double? {
        if gap <= 0 { return 1 }
        if n <= 0 { return 0 }
        guard !samples.isEmpty else { return nil }
        let outcomes = Dictionary(grouping:samples,by:{$0}).mapValues { Double($0.count)/Double(samples.count) }
        var dist = [0:1.0]
        for _ in 0..<n {
            var next = [Int:Double]()
            for (value,p) in dist {
                for (gain,q) in outcomes { next[min(gap,value+gain),default:0] += p*q }
            }
            dist = next
        }
        return dist[gap] ?? 0
    }

    static func guaranteed(_ candidates:[Int],bag:[Int],gold:Int,ult:Bool,needed:Int) -> String? {
        guard needed > 0 else { return nil }
        var ids = Set(candidates)
        func expand(_ id:Int) {
            for part in ShopItem.get(id)?.parts ?? [] where ids.insert(part).inserted { expand(part) }
        }
        for id in candidates { expand(id) }
        ids.insert(2022) // Glowing Mote can also be held separately.
        var best: (name:String, cost:Int)?
        for id in ids.sorted() {
            guard let purchase = Shopper.purchase(id,bag), purchase.cost <= gold,
                  let item = ShopItem.get(id), purchase.cost < (best?.cost ?? Int.max) else { continue }
            let gain = itemHaste(id,ult) - purchase.used.reduce(0){ $0 + itemHaste($1,ult) }
            if gain >= needed { best = (item.name,purchase.cost) }
        }
        return best.map { "\($0.name) · ≈\($0.cost)g" }
    }

    public static func evaluate(_ s:Session,_ plan:ShoppingPlan?,_ timing:TimingRule?,_ samples:[Int],_ stale:Bool) -> TimingReport {
        var out = TimingReport()
        guard !stale else { out.title = "Timing paused · Reconnecting"; return out }
        let c = s.combat, picks = s.hand.picks, bag = s.shop.owned
        let rule = timing ?? TimingRule()
        let gold = s.shop.gold
        let quest = picks.contains("Steel Your Heart") && !bag.contains(3084)
        if let me = Catalog.shared.champion(s.teams.allies[0]), let haste = c.haste {
            out.spells = keys.compactMap { spell(me.id,$0,c.ranks[$0] ?? 0,haste,picks,bag,rule) }
        }
        let focus = out.spells.first { $0.key == rule.spell }
        var gap = focus?.gap
        if let ah = c.haste, let target = rule.targetHaste {
            gap = max(gap ?? 0,Int(ceil(Double(target)-ah)))
        }
        let blocked = rule.targetSeconds != nil && focus == nil
        if blocked { gap = nil; out.details.append("Target spell unavailable or unranked") }
        let inWindow = (rule.minLevel == nil || (c.level ?? -1) >= rule.minLevel!) &&
            (rule.startSeconds == nil || (s.seconds ?? -1) >= Double(rule.startSeconds!)) &&
            (rule.endSeconds == nil || (s.seconds ?? .infinity) <= Double(rule.endSeconds!))
        if !inWindow { out.details.append("Outside configured level or time window") }
        let shoppingQuest = Quest.next(picks,bag) != nil
        let goal = shoppingQuest ? plan?.path.first?.id : quest ? 3084 : (inWindow ? rule.item : nil)
        let target = [goal,plan?.path.first?.id].compactMap{$0}.first { Shopper.purchase($0,bag,hydra:picks.contains("Ultra Hydra")) != nil }
        var itemGain = 0
        if let id = target, let item = ShopItem.get(id), let purchase = Shopper.purchase(id,bag,hydra:picks.contains("Ultra Hydra")) {
            out.item = item.name
            out.cost = purchase.cost
            let ult = rule.spell == "R" && rule.targetHaste == nil
            itemGain = itemHaste(id,ult) - purchase.used.reduce(0){ $0 + itemHaste($1,ult) }
            out.details.append("\(item.name) · ≈\(purchase.cost)g remaining · \(itemGain) net haste")
            if let gold, inWindow || quest {
                let left = purchase.cost-gold
                out.ready = left <= 0
                if left <= (rule.warnGold ?? 250) {
                    out.alert = true
                    out.title = item.name + (out.ready ? " · Affordable" : " · ≈\(left)g short")
                }
            }
        } else if quest { out.details.append("Heartsteel needs an open slot or matching part") }
        if bag.contains(3084) && picks.contains("Steel Your Heart") {
            out.details.append("Heartsteel equipped · Stack on different champions. Check quest progress in League.")
        }
        let shrink = picks.contains("Shrink Engine")
        out.loss = shrink ? c.stacks.map { c.dead == true ? 0 : 8 * Int(ceil(Double($0)*0.65)) } : 0
        if shrink {
            if let stacks = c.stacks {
                out.details.append("Shrink Engine · \(stacks) stacks · Up to \(out.loss ?? 0) AH at risk")
            } else { out.details.append("Shrink Engine stacks unknown · Enter current count") }
        }
        let price = rule.anvilCost ?? 750, reserve = rule.reserve ?? 0
        let level = rule.anvilLevel ?? 9
        let unlocked = (c.level ?? 0) >= level
        let budget = max(0,(gold ?? 0)-reserve)
        out.rolls = unlocked && inWindow ? min(rule.maxRolls ?? 4,budget/price) : 0
        out.details.append("Anvils · Level \(level) · \(price)g each · Reserve \(reserve)g · Budget \(out.rolls)")
        var reasonToShop = out.ready
        if let needed = gap {
            out.details.append(needed == 0 ? "Haste target reached" : "Need \(needed) more haste")
            if !out.alert && inWindow && (needed <= 20 || out.rolls > 0) {
                out.alert = true
                out.title = needed == 0 ? "Haste target reached" : "Breakpoint · +\(needed) AH needed"
            }
            if !inWindow { out.anvil = "Wait for the configured window" }
            else if let loss = out.loss {
                var post = needed + loss
                if let haste = c.haste {
                    let after = max(0,haste - Double(loss))
                    var missing = rule.targetHaste.map { max(0,Int(ceil(Double($0)-after))) } ?? 0
                    if let key = rule.spell, let spell = spell(s.teams.allies[0],key,c.ranks[key] ?? 0,after,picks,bag,rule) {
                        missing = max(missing,spell.gap ?? 0)
                    }
                    post = missing
                }
                out.details.append("Gap at next shop ≈\(post) AH")
                let candidates = [target].compactMap{$0} + (plan?.targets.map(\.id) ?? [])
                let sure = guaranteed(candidates,bag:bag,gold:gold ?? 0,ult:rule.spell == "R" && rule.targetHaste == nil,needed:post)
                if quest { out.anvil = "Prioritize Heartsteel before random stats" }
                else if post == 0 { out.anvil = "Target met · Save gold for items" }
                else if let sure {
                    out.anvil = "Reach target with " + sure
                    reasonToShop = true
                    if !out.ready { out.alert = true; out.title = sure }
                }
                else if !unlocked { out.anvil = "Wait for level \(level) and verify shop access" }
                else if gold == nil { out.anvil = "Waiting for gold" }
                else if out.rolls == 0 { out.anvil = "Save for an item or another roll" }
                else if samples.count < 10 {
                    out.anvil = "Prefer items · Need \(10-samples.count) more anvil samples for odds"
                } else {
                    let rates = (1...out.rolls).map { chance(samples,$0,post) ?? 0 }
                    let count = rates.firstIndex { $0 >= 0.75 }.map{$0+1} ?? out.rolls
                    let p = rates[count-1]
                    let cheaperItem = itemGain >= post && (out.cost ?? Int.max) <= price*count
                    let roll = !cheaperItem && p >= 0.5 && (itemGain <= 0 || !out.ready)
                    out.anvil = roll ? "Try up to \(count) · Stop when the gap closes" : "Prefer the item path over random haste"
                    reasonToShop = reasonToShop || roll
                    out.details.append(String(format:"%d rolls · %dg · ≈%.0f%% to close gap (%d samples)",count,count*price,p*100,samples.count))
                }
            } else { out.anvil = "Confirm stacks before budgeting a reset" }
        }
        if c.dead == true {
            out.reset = "Shop now if available" + (c.respawn.map { " · \(Int(ceil(max(0,$0))))s to respawn" } ?? "")
        } else if !reasonToShop { out.reset = "Hold · No immediate purchase spike" }
        else if shrink && (out.loss == nil || (out.loss ?? 0) > 0 || (c.stacks ?? 0) < (rule.stackGoal ?? 0)) {
            out.reset = "Hold · Protect Shrink Engine stacks"
        } else if c.dead == false, let allies = c.allyAlive, let enemies = c.enemyAlive, let hp = c.health {
            if allies-1 < max(enemies,rule.minAllies ?? 2) || (c.enemyBack ?? 99) <= 10 {
                out.reset = "Hold · Team needs you or enemies returning"
            } else if hp > 0.35 { out.reset = "Hold · Healthy enough to stay" }
            else { out.reset = "Reset window · Check wave, tower and bounty first" }
        } else { out.reset = "Hold · Team or health data incomplete" }
        return out
    }
}
