import Foundation
import Testing
@testable import MayhemCore

@Test func liveShoppingFields() throws {
    let json = """
    {"activePlayer":{"riotId":"t#1","currentGold":2433.5},
    "allPlayers":[{"team":"CHAOS","championName":"Zed","items":[{"itemID":3075,"slot":0}]},
    {"team":"ORDER","championName":"Jinx","riotId":"t#1","items":[{"itemID":1038,"slot":0},{"itemID":2003,"slot":1,"count":2},{"itemID":220013,"slot":6}]},
    {"team":"ORDER","championName":"Rell","items":[{"itemID":3084,"slot":0}]}],
    "gameData":{"gameTime":188,"gameMode":"KIWI"}}
    """
    let game = try Game.read(Data(json.utf8))
    #expect(game.shop.gold == 2433)
    #expect(game.shop.owned == [1038,2003])
    #expect(game.shop.enemy == [[3075]])
    var session = Session()
    session.update(game)
    #expect(session.shop == game.shop)
    session.hand.picks = ["Upgrade Infinity Edge"]
    let refresh = json.replacingOccurrences(of: "2433.5", with: "0")
        .replacingOccurrences(of: "1038", with: "3031")
        .replacingOccurrences(of: "3075", with: "3143")
    session.update(try Game.read(Data(refresh.utf8)))
    #expect(session.shop.gold == 0)
    #expect(session.shop.enemy == [[3143]])
    #expect(session.hand.picks == ["Upgrade Infinity Edge"])
    #expect(Shopper.plans(session).active?.path.contains { $0.id == 3031 } == false)
    session.update(nil)
    #expect(session.shop == Shop())
}

@Test func previewIsolationAndPick() throws {
    var session = Session()
    session.switchTo(.demo)
    session.teams.allies[0] = "Orianna"
    session.shop = Shop(gold: 3200)
    session.hand = Round(["Overflow","Jeweled Gauntlet","Magic Missile"])
    let before = Shopper.plans(session)
    #expect(before.previews.map { $0?.path.first?.id } == [3003,123430,6653])
    #expect(before.active?.path.first?.id != 3003)
    session.hand.choose(0)
    let after = Shopper.plans(session)
    #expect(after.active?.path.first?.id == 3003)
    #expect(after.previews.allSatisfy { $0 == nil })
    session.shop.owned = [3040]
    #expect(Shopper.plans(session).active?.path.contains(where: { $0.id == 3003 }) == false)
}

@Test func componentArithmeticAndCapacity() throws {
    #expect(Shopper.remaining(3031, owned: [1038]) == 2200)
    #expect(Shopper.remaining(3084, owned: [1011]) == 2100)
    #expect(Shopper.remaining(3084, owned: [1011,1011]) == 1200)
    #expect(Shopper.remaining(3003, owned: [3802,3070]) == 2900 - ShopItem.get(3802)!.cost - ShopItem.get(3070)!.cost)
    var session = Session()
    session.switchTo(.demo)
    session.hand.picks = ["Upgrade Infinity Edge"]
    session.shop = Shop(gold: 900, owned: [1038])
    let step = try #require(Shopper.plans(session).active?.next)
    #expect(step.id == 1037)
    session.shop.gold = 2200
    #expect(Shopper.plans(session).active?.next?.id == 3031)
    session.shop.owned = [1038,2003,2051,3006,3032,3072]
    #expect(Shopper.plans(session).active?.next?.id == 3031)
    session.shop.owned = [2003,2051,3006,3032,3072,3085]
    #expect(Shopper.plans(session).active?.next == nil)
}

@Test func enemyAdaptation() {
    var s = Session()
    s.switchTo(.demo)
    s.shop = Shop(gold: 3500)
    let base = Shopper.plans(s).active?.path.first?.id
    s.shop.enemy = [[3075,3143],[3110]]
    #expect(Shopper.plans(s).active?.path.first?.id == 3036)
    #expect(base != 3036)
    s.teams.allies[0] = "Orianna"
    s.shop.enemy = [[2504],[3065]]
    #expect(Shopper.plans(s).active?.path.first?.id == 3135)
}

@Test func shoppingCoverage() throws {
    var session = Session()
    session.switchTo(.demo)
    session.shop = Shop()
    for champion in Catalog.shared.champions {
        session.teams.allies[0] = champion.name
        let plans = Shopper.plans(session)
        for plan in [plans.active] + plans.previews {
            let p = try #require(plan)
            #expect(p.path.count == 3)
            #expect(p.next?.id == p.path.first?.id)
            #expect(p.price > 0)
        }
    }
    for item in ShopItem.items.values {
        #expect(item.icon != nil)
        #expect(item.parts.allSatisfy { ShopItem.get($0) != nil })
    }
}

@Test func demoPathsAndBudget() throws {
    var session = Session()
    session.switchTo(.demo)
    let plans = Shopper.plans(session)
    #expect(plans.previews.map { $0?.path.first?.id } == [3032,3161,3748])
    session.hand.choose(1)
    #expect(Shopper.plans(session).active?.path.first?.id == 3161)
    session.shop.gold = 0
    #expect(try #require(Shopper.plans(session).active).price > 0)
    session.shop.owned.append(3161)
    #expect(Shopper.plans(session).active?.path.first?.id != 3161)
}

@Test func trundleEvidence() throws {
    var s = Session()
    s.switchTo(.demo)
    s.teams.allies[0] = "Trundle"
    s.shop = Shop(gold: 200)
    s.hand = Round(["Escape Plan","Divine Intervention","Veil of Warding"])
    let plans = Shopper.plans(s)
    let trinity = try #require(ItemStats.lookup("Trundle", 3078))
    #expect(trinity.games == 15)
    #expect(abs(trinity.win - 66.67) < 0.01)
    #expect(abs(trinity.pick - 27.78) < 0.01)
    #expect(ItemStats.lookup("Unknown",3078) == nil)
    for plan in [plans.active] + plans.previews {
        let p = try #require(plan)
        #expect(!p.path.contains { $0.id == 6673 })
        for item in p.path {
            #expect(!p.explanation(item).isEmpty)
            #expect(p.stats(item) == ItemStats.lookup("Trundle", item.id))
        }
    }
    #expect(try #require(plans.active).path.contains { $0.id == 3078 })
    #expect(ItemStats(games:1,win:100,pick:1).bonus < trinity.bonus)
}

@Test func itemSnapshotCoverage() throws {
    for champion in Catalog.shared.champions {
        let rows = try #require(ItemStats.table[champion.id])
        #expect(rows.count > 5)
        #expect(rows.values.allSatisfy { $0.games > 0 && (0...100).contains($0.win) && (0...100).contains($0.pick) })
    }
    #expect(ItemStats.lookup("Jinx", 3032)?.games == 237)
    #expect(ItemStats.lookup("Jinx", 3161) == nil)
}
