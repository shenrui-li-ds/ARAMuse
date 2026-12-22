import Foundation
import Testing
@testable import MayhemCore

@Test func cooldownTargets() throws {
    let rule = try JSONDecoder().decode(TimingRule.self,from:Data(#"{"spell":"R","targetSeconds":20}"#.utf8))
    let cd = try #require(Tempo.spell("Ashe","R",3,100,["Ultimate Recursion"],[3118],rule))
    #expect(abs(cd.seconds - 60/2.7) < 0.01)
    #expect(cd.gap == 30)
    #expect(Tempo.spell("Ashe","R",0,100,[],[],rule) == nil)
    #expect(Tempo.spell("Ashe","R",3,100,["Back To Basics"],[],rule) == nil)
    #expect(Tempo.spell("Ashe","Q",3,100,[],[],rule) == nil)
    #expect(Tempo.spell("Miss Fortune","E",5,0,["Bread and Cheese"],[],TimingRule())?.seconds == 7)
}

@Test func anvilDistribution() {
    #expect(Tempo.chance([],2,20) == nil)
    #expect(Tempo.chance([0,10],2,20) == 0.25)
    #expect(Tempo.chance([0,10],2,10) == 0.75)
    #expect(Tempo.chance([10],0,10) == 0)
    #expect(Tempo.chance([10],1,0) == 1)
}

@Test func timingFeed() throws {
    let json = """
    {"activePlayer":{"riotId":"t#1","currentGold":2100,"level":11,"championStats":{"abilityHaste":115,"currentHealth":650,"maxHealth":2000},"abilities":{"R":{"abilityLevel":2}}},
    "allPlayers":[{"team":"ORDER","championName":"Ashe","riotId":"t#1","isDead":false,"items":[{"itemID":1011,"slot":0}]},
    {"team":"ORDER","championName":"Lux","isDead":true,"respawnTimer":18},
    {"team":"CHAOS","championName":"Jinx","isDead":false}],
    "gameData":{"gameTime":362,"gameMode":"KIWI"}}
    """
    var s = Session()
    s.update(try Game.read(Data(json.utf8)))
    #expect(s.combat.ranks["R"] == 2)
    #expect(s.combat.allyAlive == 1)
    #expect(s.combat.haste == 115)
    s.hand.picks = ["Steel Your Heart"]
    let plan = Tempo.evaluate(s,nil,nil,[],false)
    #expect(plan.cost == 2100)
    #expect(plan.ready)
    #expect(plan.reset.contains("Hold"))
    #expect(!Tempo.evaluate(s,nil,nil,[],true).ready)
    s.hand.picks = ["Shrink Engine"]
    s.combat.stacks = 10
    #expect(Tempo.evaluate(s,nil,nil,[],false).loss == 56)
    s.combat.level = 8
    #expect(Tempo.evaluate(s,nil,nil,[],false).rolls == 0)
}

@Test func deterministicHasteBeforeGambling() {
    var s = Session()
    s.switchTo(.demo)
    s.shop = Shop(gold:2000)
    var rule = TimingRule()
    rule.targetHaste = 45
    let samples = Array(repeating:15,count:10)
    let buy = Tempo.evaluate(s,nil,rule,samples,false)
    #expect(buy.anvil.contains("Glowing Mote"))
    rule.targetHaste = 65
    let gamble = Tempo.evaluate(s,nil,rule,samples,false)
    #expect(gamble.anvil.contains("Try up to 2"))
    rule.reserve = 750
    #expect(Tempo.evaluate(s,nil,rule,samples,false).rolls == 1)
    s.combat.dead = false
    s.hand.picks = ["Shrink Engine"]
    #expect(Tempo.evaluate(s,nil,rule,samples,false).anvil.contains("Confirm stacks"))
    s.combat.stacks = 2
    s.combat.haste = 99
    #expect(Tempo.evaluate(s,nil,rule,samples,false).anvil.contains("Target met"))
    #expect(Tempo.itemHaste(3118,true) == 35)
}

@Test func cooldownCoverageAndValidation() throws {
    for champion in Catalog.shared.champions {
        #expect(["Q","W","E","R"].contains { Tempo.spell(champion.name,$0,1,0,[],[],TimingRule()) != nil })
    }
    var rule = TimingRule()
    rule.anvilCost = 0
    #expect(!rule.valid)
    rule.anvilCost = 750
    rule.targetSeconds = 0
    #expect(!rule.valid)
    #expect(try Strategy.load().first { $0.id == "rain" }?.timing?.spell == "E")
}

@Test func resetWindow() {
    var s = Session()
    s.switchTo(.demo)
    s.hand.picks = ["Steel Your Heart"]
    s.shop = Shop(gold:3000)
    s.combat.dead = false
    s.combat.health = 0.18
    s.combat.allyAlive = 5
    s.combat.enemyAlive = 2
    #expect(Tempo.evaluate(s,nil,nil,[],false).reset.contains("Reset window"))
    s.combat.enemyBack = 6
    #expect(Tempo.evaluate(s,nil,nil,[],false).reset.contains("Hold"))
    s.combat.dead = true
    #expect(Tempo.evaluate(s,nil,nil,[],false).reset.contains("Shop now"))
}
