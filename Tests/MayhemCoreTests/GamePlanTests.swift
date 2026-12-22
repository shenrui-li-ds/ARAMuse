import Testing
@testable import MayhemCore

@Test func openingAndProgression() throws {
    var s = Session()
    s.switchTo(.demo)
    func guide() throws -> GamePlan {
        let strategy = StrategyPlan.make(s,try Strategy.load(),.adaptive,nil)
        return GamePlan(s, strategy, Coach.compare(s.teams,s.hand,strategy:strategy), Shopper.plans(s,strategy:strategy).active)
    }
    let offered = try guide()
    #expect(offered.style.contains("Crit"))
    #expect(offered.action.contains("Critical Rhythm"))
    #expect(offered.spike.contains("575"))
    s.hand.choose(0)
    let picked = try guide()
    #expect(picked.action.contains("It's Critical"))
    s.shop.gold = 1750
    #expect(try guide().spike.contains("ready"))
}

@Test func cooldownGamePlan() throws {
    var s = Session()
    s.switchTo(.demo)
    s.teams.allies[0] = "Miss Fortune"
    s.hand = Round()
    s.hand.picks = ["Magic Missile"]
    let p = StrategyPlan.make(s,try Strategy.load(),.adaptive,"rain")
    let report = Coach.compare(s.teams,s.hand)
    let guide = GamePlan(s,p,report,nil)
    #expect(guide.style.contains("DoT"))
    #expect(guide.action.contains("Vulnerability"))
    #expect(guide.spike.contains("E") && guide.spike.contains("5.0s"))
    #expect(GamePlan(s,p,report,nil,stale:true).spike.contains("Reconnecting"))
}

@Test func gamePlanWindows() {
    var s = Session()
    s.switchTo(.demo)
    s.shop.gold = 5000
    var rule = TimingRule()
    rule.minLevel = 13
    let shop = Shopper.plans(s).active
    let report = Coach.compare(s.teams,s.hand)
    #expect(GamePlan(s,nil,report,shop,rule:rule).spike.contains("Level 13"))
    rule.minLevel = nil
    rule.startSeconds = 395
    #expect(GamePlan(s,nil,report,shop,rule:rule).spike.contains("6:35"))
}
