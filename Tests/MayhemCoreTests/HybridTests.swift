import Testing
@testable import MayhemCore

@Test func hybridAugments() throws {
    var teams = Teams.demo
    teams.allies[0] = "Trundle"
    var hand = Round(["Mystic Punch","Heavy Hitter","Thread the Needle"])
    let initial = Coach.compare(teams,hand)
    let row = try #require(initial.options[0].stats)
    #expect(row.tier == 0 && row.popular > 0 && row.popular.isFinite)
    hand.picks = ["Tank Engine"]
    let live = Coach.compare(teams,hand,shop:Shop(owned:[3078,3084],enemy:[[3075,3143]]))
    for i in 0...2 { #expect(live.options[i].score > initial.options[i].score) }
    #expect(live.options[1].reasons.joined().contains("Tank Engine"))
    #expect(live.options[0].reasons.joined().contains("Trinity Force"))
}

@Test func modeledRolls() throws {
    var hand = Round(["Critical Rhythm","Magic Missile","Tank Engine"])
    hand.golden.insert(0)
    hand.spent.insert(1)
    let report = Coach.compare(.demo,hand)
    let odds = try #require(report.odds[0])
    #expect(odds.rarity == "Prismatic")
    #expect(odds.total == Catalog.shared.augments.filter { $0.rarity == "Prismatic" && !hand.seen.contains($0.name) }.count)
    #expect(odds.beatBest <= odds.improve && odds.improve <= odds.total)
    #expect(report.odds[1] == nil)
}

@Test func sixSlots() throws {
    var session = Session()
    session.switchTo(.demo)
    session.shop = Shop()
    let path = try #require(Shopper.plans(session).active?.targets)
    #expect(path.count == 6)
    session.shop.owned = path.prefix(3).map(\.id)
    let next = try #require(Shopper.plans(session).active?.path)
    #expect(next.count == 3)
    #expect(Set(next.map(\.id)).isDisjoint(with:session.shop.owned))
    session.shop.owned += next.map(\.id)
    #expect(Shopper.plans(session).active?.next == nil)
}
