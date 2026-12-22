import Foundation

extension Matchup {
    // Trigger and payoff groups work across champions, including untemplated pairs.
    func mechanics(_ title:String, add:(Int,String)->Void) {
        let picked = Set(picks)
        let speed:Set<String> = ["Deft","Tap Dancer","Get Excited!","Critical Rhythm","Symphony of War"]
        let onHit:Set<String> = ["Dual Wield","Tickle Monster","Typhoon","Mystic Punch","Marksmage","Light 'Em Up!","Ethereal Weapon","Firebrand"]
        let haste:Set<String> = ["Recursion","Infinite Recursion","Shrink Engine","Eureka","Archmage","Bread And Butter","Bread and Cheese","Bread And Jam"]
        let repeated:Set<String> = ["Phenomenal Evil","Infernal Conduit","Magic Missile","Pressure Cooker","Pursuit of Haste","Pursuit of Power"]
        let crit:Set<String> = ["It's Critical","Critical Rhythm","Upgrade Infinity Edge"]
        let health:Set<String> = ["Goliath","Heavy Hitter","Tank Engine","Steel Your Heart","Celestial Body"]
        func connects(_ a:Set<String>,_ b:Set<String>) -> Bool {
            (a.contains(title) && !picked.isDisjoint(with:b)) || (b.contains(title) && !picked.isDisjoint(with:a))
        }
        if connects(speed,onHit) { add(10,"More attacks trigger more on-hit effects") }
        if connects(["Tap Dancer"],["Get Excited!"]) { add(9,"Takedown movement speed feeds attack speed") }
        if connects(["Dual Wield"],["Tickle Monster"]) { add(12,"Extra bolts apply bonus on-hit damage") }
        if connects(["Witchful Thinking"],["Eureka"]) { add(10,"Bonus AP converts into haste") }
        if connects(["Archmage"],["Eureka"]) { add(8,"More casts give more chances for refunds") }
        if connects(["Nightstalking"],["Arcane Axiom"]) { add(9,"Takedowns give cover and refund ultimate cooldown") }
        if connects(["Protein Shake"],["Courage of the Colossus"]) { add(9,"Resistances increase your CC shield") }
        if connects(["Goliath"],["Tank Engine"]) { add(10,"Percent health multiplies takedown stacks") }
        if connects(["Titan's Resolve"],["Lonely Warrior"]) { add(8,"Resistances reward extended fights in melee") }
        if connects(crit,["Soul Siphon","Big Shot"]) { add(9,"Crit frequency amplifies payoff") }
        if connects(crit,["Double Tap"]) {
            let ready = gear.contains { $0.tags.contains("OnHit") || [3153,3124,6672,3115].contains($0.id) }
            add(ready ? 16 : 3,ready ? "Crit repeats owned on-hit effects" : "Double Tap needs on-hit items")
        }
        if connects(immobilize,immobilize) && me.front { add(9,"Shared immobilization trigger") }
        if connects(["Skilled Sniper"],["From Downtown","Eureka"]) { add(12,"More long-range hits and refunds") }
        if connects(haste,repeated) { add(10,"Faster casts feed repeated hits") }
        if connects(["All For You","First-Aid Kit"],["Empowered By The Faithful","Group Hug","Spirit Bomb","Sonic Boom"]) { add(10,"Stronger allied heal and shield triggers") }
        if connects(["Glass Cannon"],health) { add(-22,"Max health cut fights health scaling") }
        if connects(["ADAPt"],["escAPADe"]) { add(-26,"Opposing AD and AP conversions") }
        if connects(["Draw Your Sword"],["Skilled Sniper","From Downtown"]) { add(-19,"Melee range limits snipes") }
        if connects(["Big Shot"],speed) && (!picked.isDisjoint(with:onHit) || fit?.route.types.contains("on-hit") == true) {
            add(-16,"Speed conversion costs on-hit triggers")
        }
        if connects(["Purist - Caster"],speed.union(onHit)) && (me.tags.contains("Marksman") || fit?.route.types.contains("on-hit") == true) {
            add(-22,"Speed becomes haste instead of more attacks")
        }
        if connects(["Back To Basics"],["Ultimate Recursion","Ultimate Revolution","Final Form"]) { add(-40,"Ultimate disabled") }
        if connects(["Celestial Body"],["Glass Cannon","Jeweled Gauntlet","Big Shot","Blunt Force"]) && !me.front {
            add(-10,"Damage penalty on a carry")
        }
        if let fit {
            if fit.route.traps.contains(title) { add(fit.pinned || fit.score >= 10 ? -24 : -12, fit.route.warning(title)) }
            else if fit.route.likes.contains(title) { add(fit.pinned ? 12 : 6,fit.route.name + " · guide priority") }
        }
        if GuideData.current?.singles[me.name]?.contains(title) == true {
            add(2,"ARAMMayhem.com · Champion pairing")
        }
        let round = min(4,picks.count+1)
        if Quest.actions.contains(title) || ["Shrink Engine","Phenomenal Evil","Tank Engine","Steel Your Heart"].contains(title) {
            if round == 1 { add(5,"Early scaling window") }
            if round >= 3 || level >= 11 { add(round == 4 || level >= 15 ? -23 : -7,"Less time to stack") }
        }
        if let q = Quest.recipes[title] {
            let have = q.parts.filter { gear.map(\.id).contains($0) }.count
            if have > 0 { add(12*have,"Quest pieces already owned") }
            if (round == 4 || level >= 15) && have+1 < q.parts.count { add(-24,"Late quest needs multiple purchases") }
            if title == "Ultra Hydra" && (me.range >= 400 || me.tags.contains("Mage")) { add(-18,"Three Hydra commitment") }
        }
        if round >= 3 && dive && ["guard","bulk","sustain"].contains(Self.family[title] ?? "") { add(5,"Late fight survival") }
        if round == 4 && ["Donation","Combusting Interest","Goldrend"].contains(title) { add(-16,"Limited time to spend income") }
        if let support = learned[title] { add(support.bonus,support.label) }
    }
    private var immobilize:Set<String> { ["Cruelty","Courage of the Colossus","Slap Around"] }
}
