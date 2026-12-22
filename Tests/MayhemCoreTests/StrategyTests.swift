import Foundation
import Testing
@testable import MayhemCore

@Test func catalogAndRisk() throws {
    let all = try Strategy.load()
    #expect(GuideData.merged(all).count >= 150)
    #expect(Risk.defaultMode == .adaptive)
    let rain = try #require(all.first { $0.id == "rain" })
    #expect(rain.champions.contains("Miss Fortune"))
    #expect(rain.viable(["Vulnerability","Magic Missile"]))
    #expect(!rain.viable(["Magic Missile"]))
    #expect(!rain.possible(["Critical Rhythm","Deft","Tap Dancer"]))
    let ash = try #require(all.first { $0.id == "arrow" })
    #expect(!ash.possible(["Back To Basics"]))
    #expect(!ash.viable(["Eureka","Infinite Recursion"]))
    #expect(ash.viable(["Archmage","Eureka"]))
    var s = Session()
    s.teams.allies[0] = "Miss Fortune"
    s.hand = Round(["Vulnerability","Tank Engine","Recursion"])
    let normal = StrategyPlan.make(s,all,.adaptive,nil)
    let risky = StrategyPlan.make(s,all,.highRoll,"rain")
    #expect(risky?.bonus("Vulnerability") ?? 0 > normal?.bonus("Vulnerability") ?? 0)
    #expect(Shopper.plans(s,strategy:risky).previews[0]?.path.first?.id == 2503)
    #expect(Shopper.plans(s,strategy:normal).active?.path.first?.id != 2503)
}

@Test func strategySimulation() throws {
    let rain = try #require(Strategy.load().first { $0.id == "rain" })
    var s = Session()
    s.teams.allies[0] = "Miss Fortune"
    let a = rain.simulate(s,OfferHistory())
    #expect(a == rain.simulate(s,OfferHistory()))
    #expect(a.ideal <= a.viable)
    s.hand.picks = ["Deft","Magic Missile","Recursion"]
    s.hand = { var h = Round(["Vulnerability","Tank Engine","Critical Rhythm"]); h.picks = s.hand.picks; return h }()
    #expect(rain.simulate(s,OfferHistory()).viable == 100)
    s.hand.choose(1)
    #expect(rain.simulate(s,OfferHistory()).viable == 0)
}

@Test func learningOutcomes() throws {
    var book = StrategyBook()
    book.games = (0..<10).map { _ in StrategyGame(champion:"Ashe") }
    for i in book.games.indices { book.games[i].attempts = ["arrow"]; book.games[i].result = i < 8 ? "Win" : nil }
    #expect(book.adjustment("arrow","Ashe") > 0)
    #expect(book.adjustment("arrow","Lux") == 0)
    #expect(try JSONDecoder().decode(StrategyBook.self,from:JSONEncoder().encode(book)).games.count == 10)
}

@Test func gameResultAndPivot() throws {
    let data = """
    {"activePlayer":{"riotId":"test"},
    "allPlayers":[{"team":"ORDER","championName":"Miss Fortune","riotId":"test","scores":{"kills":6,"deaths":2,"assists":10}}],
    "gameData":{"gameTime":210,"gameMode":"KIWI"},
    "events":{"Events":[{"EventName":"GameEnd","Result":"Lose"}]}}
    """
    let g = try Game.read(Data(data.utf8))
    let catalog = try Strategy.load()
    var s = Session()
    var b = StrategyBook()
    s.update(g)
    s.hand.picks = ["Magic Missile"]
    let p = StrategyPlan.make(s,catalog,.highRoll,"rain")
    b.observe(s,start:1000,plan:p,catalog:catalog,offers:["Magic Missile","Deft","Tank Engine"])
    s.hand.picks.append("Vulnerability")
    b.observe(s,start:1001,plan:p,catalog:catalog,snapshot:g)
    #expect(b.games.count == 1)
    let record = try #require(b.games.last)
    #expect(record.completed == ["rain"])
    #expect(record.result == "Loss")
    #expect(record.kda == "6/2/10")
    #expect(record.offers.count == 3)
    s.switchTo(.demo)
    b.observe(s,start:2000,plan:nil,catalog:catalog)
    #expect(b.games.count == 1)
}

@Test func strategyChangesRanking() throws {
    var s = Session()
    s.teams.allies[0] = "Ashe"
    s.hand = Round(["Eureka","Archmage","Scopiest Weapons"])
    s.hand.picks = ["Infinite Recursion","Shrink Engine"]
    let p = StrategyPlan.make(s,try Strategy.load(),.highRoll,"arrow")
    let report = Coach.compare(s.teams,s.hand,strategy:p)
    #expect(report.best == 1)
    #expect(Shopper.plans(s,strategy:p).previews[1]?.path.first?.id == 3118)
}

@Test func validationAndEligibility() throws {
    let all = try Strategy.load()
    let curated = Set(all.filter { !$0.experimental }.flatMap(\.champions))
    #expect(Catalog.shared.champions.allSatisfy { curated.contains($0.name) })
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:url) }
    let invalid = try String(contentsOf:Strategy.bundled,encoding:.utf8).replacingOccurrences(of:"Vulnerability",with:"Not a Card")
    try invalid.write(to:url,atomically:true,encoding:.utf8)
    #expect(throws:(any Error).self) { try Strategy.load(url) }
    var s = Session()
    s.teams.allies[0] = "Ashe"
    s.hand = Round(["Archmage","Eureka","Scopiest Weapons"])
    let arrow = try #require(all.first { $0.id == "arrow" })
    s.hand.picks = ["Deft","Tap Dancer","Infinite Recursion"]
    #expect(arrow.simulate(s,OfferHistory()).viable == 100)
    s.hand.receive(["Ultimate Revolution","Eureka","Scopiest Weapons"])
    #expect(arrow.simulate(s,OfferHistory()).viable == 0)
    #expect(StrategyPlan.make(s,all,.highRoll,"arrow")?.status == "Pivot")
}
