import Foundation

public struct GamePlan {
    public let style, action, spike: String

    private static func direction(_ strategy: StrategyPlan?,_ shop: ShoppingPlan?,_ hero: Champion) -> String {
        if let p = strategy, p.status != "Pivot" {
            switch p.build.id {
            case "rain","burn": return "DoT · Ability haste"
            case "arrow","requiem": return "AP · Ultimate haste"
            case "barrage","tickle","punch": return "On-hit · Attack speed"
            case "spellsword": return "AP · On-hit"
            case "critcast": return "Spell crit · AP"
            case "big","crit","tempo": return "Crit · Attack damage"
            case "medic","rescue": return "Heal & shield · Haste"
            case "shield","lock": return "Tank · CC & haste"
            case "giant","solo": return "Tank · Health scaling"
            case "storm","sniper","qcast","dash","assassin": return "Ability haste · " + (hero.tags.first == "Mage" ? "AP" : "Skill damage")
            default: break
            }
        }
        let ids = Set(shop?.path.map(\.id) ?? [])
        if !ids.isDisjoint(with:[6653,2503]) { return "DoT · AP" }
        if !ids.isDisjoint(with:[3124,3153,3115]) { return "On-hit · Attack speed" }
        if !ids.isDisjoint(with:[3031,3032,6676]) { return "Crit · Attack damage" }
        if ids.contains(3084) { return "Tank · Health scaling" }
        if ids.contains(6617) { return "Heal & shield · Haste" }
        if shop?.path.contains(where:{$0.tags.contains("SpellDamage")}) == true { return "AP · Spell damage" }
        switch hero.tags.first {
        case "Mage": return "AP · Ability haste"
        case "Tank": return "Health · Resistances"
        case "Support": return "Utility · Haste"
        case "Marksman": return "AD · Attack speed"
        case "Assassin": return "Burst · Penetration"
        default: return "AD · Durability"
        }
    }

    public init(_ s:Session,_ strategy:StrategyPlan?,_ report:Comparison,_ shop:ShoppingPlan?,
                stale:Bool = false,rule:TimingRule? = nil, catalog:[Strategy] = [],fit:RouteFit? = nil) {
        guard let hero = Catalog.shared.champion(s.teams.allies[0]) else {
            style = "Awaiting champion"
            action = "Connect to a match or select your champion."
            spike = "Build and timing advice will appear here."
            return
        }
        let hand = s.hand
        let quest = hand.picks.contains("Steel Your Heart")
        if quest { style = "Tank · Health scaling" }
        else if let fit, fit.pinned || (strategy?.active != true && strategy?.pinned != true) {
            style = fit.route.name + " · " + fit.route.style
        } else { style = Self.direction(strategy,shop,hero) }
        if let best = report.best {
            let title = hand.offers[best]
            let detail = report.roll.map { " · Reroll slot \($0+1) first" } ?? ""
            action = "Favor " + title + detail + (Quest.empower(title,fit).map { " · " + $0 } ?? "")
        } else if let fit,fit.pinned,hand.picks.count < 4,let target = fit.route.likes.first(where:{ !hand.seen.contains($0) }) {
            action = "Look for " + target
        } else if let p = strategy, p.status == "Pivot" {
            action = "Pivot · " + p.build.fallback
        } else if hand.picks.count >= 4 {
            action = strategy?.build.loop ?? "Build around " + hand.picks.joined(separator:" · ")
        } else if let p = strategy, let group = p.build.missing(hand.picks).first {
            action = "Look for " + group.prefix(2).joined(separator:" or ")
        } else if let p = strategy {
            if let extra = p.build.extras.first(where:{ !hand.seen.contains($0) }) {
                action = "Core ready · Add " + extra
            } else { action = p.build.loop ?? p.build.name }
        } else {
            let candidates = (fit?.route.likes ?? catalog.filter { !$0.experimental && $0.champions.contains(hero.name) }
                .flatMap { $0.groups.flatMap { $0 } }).filter { !hand.seen.contains($0) }
            let ranks = AugmentStats.table[hero.id] ?? [:]
            let top = Set(candidates.isEmpty ? Array(ranks.keys).filter { !hand.seen.contains($0) } : candidates)
                .sorted { a,b in
                    let x = ranks[a]?.popular ?? 0, y = ranks[b]?.popular ?? 0
                    return x == y ? a < b : x > y
                }
            action = top.isEmpty ? report.plan : "Look for " + top.prefix(2).joined(separator:" or ")
        }
        let timing = rule ?? strategy?.build.timing ?? TimingRule()
        let t = Tempo.evaluate(s,shop,timing,[],stale)
        if stale { spike = "Reconnecting · Waiting for current gold and stats" }
        else if let path = Quest.next(hand.picks,s.shop.owned) { spike = path }
        else if quest && s.shop.owned.contains(3084) { spike = "Stack Heartsteel · Aim for over 300 bonus health from procs." }
        else if !quest, let end = timing.endSeconds, let now = s.seconds, now > Double(end) {
            spike = String(format:"Timing window ended at %d:%02d",end/60,end%60)
        } else if !quest, let start = timing.startSeconds, (s.seconds ?? -1) < Double(start) {
            spike = String(format:"Timing window opens at %d:%02d",start/60,start%60)
        } else if !quest, timing.endSeconds != nil, s.seconds == nil {
            spike = "Waiting for the match clock"
        } else if !quest, let level = timing.minLevel, (s.combat.level ?? -1) < level {
            spike = "Level \(level) · Next strategy breakpoint"
        } else if !quest, let key = timing.spell, let target = timing.targetSeconds {
            let goal = String(format:"%@ target %.1fs",key,target)
            if let spell = t.spells.first(where:{$0.key == key}), let gap = spell.gap {
                spike = goal + String(format:" · Now %.1fs · ",spell.seconds) + (gap > 0 ? "+\(gap) AH needed" : "Ready")
            } else { spike = goal + " · Waiting for rank and haste" }
        } else if !quest, let target = timing.targetHaste, let haste = s.combat.haste {
            let gap = Int(ceil(Double(target)-haste))
            spike = "\(target) AH target · " + (gap > 0 ? "+\(gap) AH needed" : "Ready")
        } else if let cost = t.cost {
            if let gold = s.shop.gold {
                spike = t.item + (gold >= cost ? " ready · ≈\(cost)g" : " · ≈\(cost-gold)g to finish")
            } else { spike = t.item + " · ≈\(cost)g remaining" }
        } else { spike = shop?.reason ?? "Waiting for inventory" }
    }
}
