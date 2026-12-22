import Foundation
import Testing
@testable import MayhemCore

@Test func patchRoutesAndCombos() throws {
    let db = try #require(GuideData.current)
    #expect(db.routes.count >= 170)
    #expect(db.combos.count > 100)
    #expect(Set(db.combos.map(\.id)).count == db.combos.count)
    #expect(db.combos.allSatisfy { b in
        (2...4).contains(b.ideal.count) && Set(b.ideal).count == b.ideal.count &&
            b.ideal.allSatisfy { Catalog.shared.augment($0) != nil }
    })
    #expect(db.routes.values.flatMap { $0 }.allSatisfy { !$0.traps.isEmpty && Set($0.traps).isDisjoint(with:$0.likes) })
    #expect(Set(db.routes.values.flatMap { $0.flatMap(\.types) }).count == 10)
    let cards = ["Shrink Engine","Phenomenal Evil","Infinite Recursion","Recursion"]
    let build = try #require(db.combos.first { $0.champions == ["Aurelion Sol"] && Set($0.ideal) == Set(cards) })
    var s = Session()
    s.teams.allies[0] = "Aurelion Sol"
    s.hand.picks = Array(cards.prefix(3))
    s.hand.offers = ["Recursion","Deft","Tank Engine"]
    let p = try #require(StrategyPlan.make(s,db.combos,.adaptive,build.id))
    #expect(p.odds.viable == 100)
    #expect(p.bonus("Recursion") > 0)
}

@Test func questShopping() throws {
    var s = Session()
    s.teams.allies[0] = "Lux"
    s.hand.picks = ["Wooglet's Witchcap"]
    s.shop.owned = [3089]
    #expect(Shopper.plans(s).active?.path.first?.id == 3157)
    s.shop.owned = [228002]
    #expect(Shopper.plans(s).active?.targets.contains { [3089,3157].contains($0.id) } == false)
    s.teams.allies[0] = "Darius"
    s.hand.picks = ["Ultra Hydra"]
    s.shop.owned = [3074,3748]
    #expect(Shopper.plans(s).active?.path.first?.id == 6698)
    s.hand.picks = []
    #expect(Shopper.plans(s).active?.targets.contains { $0.id == 6698 } == false)
}

@Test func mechanicalInteractionsAndTempo() {
    func rate(_ a:String,_ picks:[String],_ bag:[Int] = []) -> Option {
        var h = Round([a,"Deft","Tank Engine"])
        h.picks = picks
        var shop = Shop()
        shop.owned = bag
        return Coach.compare(.demo,h,shop:shop).options[0]
    }
    #expect(rate("Double Tap",["It's Critical"],[3153]).score > rate("Double Tap",["It's Critical"]).score)
    #expect(rate("Glass Cannon",["Goliath"]).score < rate("Glass Cannon",[]).score)
    #expect(rate("ADAPt",["escAPADe"]).score < rate("ADAPt",[]).score)
    #expect(rate("Dual Wield",["Tickle Monster"]).score > rate("Dual Wield",[]).score)
    #expect(rate("Eureka",["Witchful Thinking"]).score > rate("Eureka",[]).score)
    #expect(rate("Phenomenal Evil",["Deft","Tank Engine","Recursion"]).score < rate("Phenomenal Evil",[]).score)
}

@Test func learnsOnlySupportedPairs() {
    var book = StrategyBook()
    for picks in [[],["A"],["B"],["A","B"]] as [[String]] {
        for i in 0..<12 {
            var g = StrategyGame(champion:"Lux")
            g.picks = picks
            g.result = i < 6 || picks.count == 2 ? "Win" : "Loss"
            book.games.append(g)
        }
    }
    #expect(book.pair("A","B",champion:"Lux").bonus > 0)
    #expect(book.pair("B","A",champion:"Ashe").bonus == 0)
}

@Test func aatroxTrapsFollowBuild() throws {
    var s = Session()
    s.teams.allies[0] = "Aatrox"
    s.hand = Round(["Glass Cannon","Dual Wield","Archmage"])
    let tank = Coach.compare(s.teams,s.hand,route:"aatrox-c2")
    let drain = Coach.compare(s.teams,s.hand,route:"aatrox-c1")
    let big = Coach.compare(s.teams,Round(["Big Shot","Deft","Goliath"]),route:"aatrox-c2")
    #expect(big.options[0].reasons.contains { $0.contains("Tanky Aatrox trap") })
    #expect(tank.options[0].score < drain.options[0].score)
    #expect(tank.options[1].score > drain.options[1].score)
    #expect(drain.options[2].reasons.contains { $0.contains("Drain Aatrox trap") })
    #expect(RouteFit.rank(s.teams,["Goliath"],s.shop).first?.route.name == "Tanky Aatrox")
    #expect(RouteFit.rank(s.teams,["Goredrink"],s.shop).first?.route.name == "Drain Aatrox")
}

@Test func noGainWhenNothingBeatsWinner() {
    var context = Matchup(.demo,picks:[])!
    context.fit = RouteFit.rank(.demo,[],Shop()).first
    let best = Catalog.shared.augments.max { a,b in
        func score(_ card:Augment)->Int { context.rate(card).score }
        return score(a) < score(b)
    }!
    let hand = Round([best.name] + ["Deft","Goliath","Recursion"].filter { $0 != best.name }.prefix(2))
    let decision = Coach.compare(.demo,hand)
    #expect(decision.best == 0)
    #expect(decision.odds.compactMap { $0?.expectedGain } == [0,0,0])
    #expect(decision.roll == nil)
}

@Test func publicToolValidation() throws {
    let hero = try #require(Catalog.shared.champion("Aurelion Sol"))
    let patch = try #require(GuideData.current?.patch)
    let date = try #require(GuideData.current?.dataDate)
    let body = """
    {"result":{"structuredContent":{"patch":"\(patch)","dataDate":"\(date)","url":"https://arammayhem.com/combo/","combos":[{"championId":"AurelionSol","tier":"S+","augmentIds":["shrink_engine","recursion"],"url":"https://arammayhem.com/combo/example/"}]}}}
    """
    func parse(_ text:String) throws -> [Strategy] {
        try PublicGuides.combos(Data(("event: message\ndata: " + text + "\n\n").utf8),hero)
    }
    #expect(try parse(body).first?.ideal == ["Shrink Engine","Recursion"])
    #expect(try parse(body.replacingOccurrences(of:"recursion",with:"bad_id")).isEmpty)
    #expect(try parse(body.replacingOccurrences(of:"AurelionSol",with:"Lux")).isEmpty)
    #expect(throws:(any Error).self) { try parse(body.replacingOccurrences(of:patch,with:"22.01")) }
    #expect(throws:(any Error).self) { try parse(body.replacingOccurrences(of:date,with:"2020-01-01")) }
    #expect(try parse(body.replacingOccurrences(of:"arammayhem.com/combo/example",with:"example.org/combo/example")).isEmpty)
    let build = """
    {"result":{"structuredContent":{"patch":"\(patch)","dataDate":"\(date)","url":"https://arammayhem.com/build/aurelionsol/","championId":"AurelionSol","unchangedSince":{"core":"2026-08-30"},"builds":{"core":[{"items":[{"itemId":"6657"},{"itemId":"3116"},{"itemId":"6653"}],"winRate":"51.43%","pickRate":"11.67%"}]}}}}
    """
    let partial = try PublicGuides.read(hero,comboData:nil,buildData:Data(build.utf8))
    #expect(partial.rows.first?.win == 51.43)
    #expect(partial.unchangedSince == "2026-08-30")
    #expect(partial.combos.isEmpty)
    #expect(throws:(any Error).self) {
        try PublicGuides.read(hero,comboData:nil,buildData:Data(build.replacingOccurrences(of:"51.43%",with:"110%").utf8))
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["ARAMUSE_NETWORK_TEST"] == "1"))
func communityLiveSmoke() async throws {
    let hero = try #require(Catalog.shared.champion("Aurelion Sol"))
    let response = try await PublicGuides.fetch(hero)
    #expect(response.combos.contains { $0.ideal.contains("Shrink Engine") })
    #expect(!response.rows.isEmpty)
}

@Test func completedAndPartialAttempts() {
    var book = StrategyBook()
    for i in 0..<24 {
        var g = StrategyGame(champion:"Ashe")
        g.attempts = ["arrow"]
        g.result = i < 12 ? "Win" : "Loss"
        if i < 12 { g.completed = ["arrow"] }
        book.games.append(g)
    }
    #expect(book.adjustment("arrow","Ashe",completion:0) == -4)
    #expect(book.adjustment("arrow","Ashe",completion:100) == 4)
    #expect(book.adjustment("arrow","Ashe",completion:50) == 0)
}

@Test func alternativePathsAndInventory() throws {
    var s = Session()
    s.teams.allies[0] = "Aatrox"
    s.shop.owned = [6665]
    #expect(RouteFit.rank(s.teams,[],s.shop).first?.route.name == "Tanky Aatrox")
    s.shop.owned = [6333]
    #expect(RouteFit.rank(s.teams,[],s.shop).first?.route.name == "Drain Aatrox")
    s = Session()
    s.teams.allies[0] = "Ashe"
    s.hand = Round(["Eureka","Critical Rhythm","It's Critical"])
    let all = GuideData.merged(try Strategy.load())
    let p = try #require(StrategyPlan.make(s,all,.adaptive,"arrow"))
    #expect(!p.alternatives.isEmpty)
    #expect(p.alternatives.count <= 2)
    #expect(p.build.id == "arrow")
    #expect(!all.contains { $0.source == "ARAMMayhem.net 26.23" })
    #expect(GuideData.merged(all).count == all.count)
    #expect(Quest.next(["Ultra Hydra"],[226668]) == nil)
    #expect(Quest.next(["Ultra Hydra"],[3074,3748])?.contains(ShopItem.get(6698)!.name) == true)
}

@Test func automaticChampionLookup() {
    var s = Session()
    var monitor = MatchMonitor()
    func poll(_ seconds:Double, enabled:Bool = true) -> String? {
        let before = s
        guard let game = monitor.accept(Game(teams:.demo,seconds:seconds),s) else { return nil }
        s.update(game)
        return s.lookupChampion(after:before,enabled:enabled)?.id
    }
    #expect(poll(300) == "Jinx")
    #expect(poll(304) == nil)
    let ended = monitor.failed(running:true)
    #expect(!ended)
    #expect(poll(325) == nil)
    #expect(poll(2) == nil)
    #expect(poll(6) == "Jinx")
    #expect(poll(10) == nil)
    s.update(nil)
    #expect(poll(1,enabled:false) == nil)
    #expect(poll(5) == nil)
    s.update(nil)
    #expect(poll(1) == "Jinx")
    for mode in [Mode.manual,.demo] {
        s.switchTo(mode)
        #expect(s.lookupChampion(after:Session(),enabled:true) == nil)
    }
}
