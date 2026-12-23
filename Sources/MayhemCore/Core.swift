#if os(macOS)
import AppKit
#endif
import Foundation

public extension String {
    var key: String { lowercased().filter { $0.isLetter || $0.isNumber } }
}

public struct Champion: Decodable {
    public let name, id: String
    public let tags: [String]
    let range: Int
    fileprivate let sprite: String
    private let x, y: Int
#if os(macOS)
    public var portrait: CGImage? {
        Catalog.shared.sheets[sprite]?.cropping(to: CGRect(x: x, y: y, width: 48, height: 48))
    }
#endif
    var front: Bool { tags.contains("Tank") || (tags.first == "Fighter" && range < 300) }
    var dives: Bool { tags.first == "Assassin" || (tags.contains("Assassin") && range < 300) }
}

public struct Augment: Decodable {
    public let name, rarity: String
    public let tier: Int
    public let featured: [String]
}

public final class Catalog {
    public static let shared = Catalog()
    public let version: String
    public let champions: [Champion]
    public let augments: [Augment]
    private var byKey = [String: Champion]()
    private var titles = [String: Augment]()
#if os(macOS)
    fileprivate var sheets = [String: CGImage]()
#endif
    public static var resources: Bundle {
        if Bundle.main.url(forResource: "catalog", withExtension: "json") != nil { return .main }
        return .module
    }

    private struct Snapshot: Decodable {
        let version: String
        let champions: [Champion]
        let augments: [Augment]
    }
    private init() {
        guard let url = Self.resources.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            fatalError("Missing ARAMuse catalog. Rebuild the app bundle.")
        }
        version = snapshot.version
        champions = snapshot.champions
        augments = snapshot.augments
        for c in champions {
            byKey[c.name.key] = c
            byKey[c.id.key] = c
#if os(macOS)
            if sheets[c.sprite] == nil,
               let url = Self.resources.url(forResource: c.sprite, withExtension: nil),
               let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                sheets[c.sprite] = CGImageSourceCreateImageAtIndex(source, 0, nil)
            }
#endif
        }
        for a in augments { titles[a.name.key] = a }
    }
    public func champion(_ name: String) -> Champion? { byKey[name.key] }
    public func augment(_ name: String) -> Augment? { titles[name.key] }
}

public struct Teams: Equatable {
    public var allies: [String]
    public var enemies: [String]
    public static let empty = Teams(allies: Array(repeating: "", count: 5), enemies: Array(repeating: "", count: 5))
    public static let demo = Teams(allies: ["Jinx","Leona","Lux","Braum","Ziggs"],
                                  enemies: ["Ornn","Caitlyn","Xerath","Varus","Morgana"])
}

public struct Game {
    public private(set) var teams: Teams
    public let seconds: Double
    public private(set) var shop = Shop()
    public private(set) var outcome: String?
    public private(set) var combat = Combat()
    public private(set) var kda: String?
    private struct Score: Decodable { let kills, deaths, assists: Int? }
    private struct InventorySlot: Decodable {
        let itemID, slot: Int
        let displayName: String?
    }
    private struct Player: Decodable {
        let riotId, summonerName, championName, rawChampionName, team: String?
        struct Stats: Decodable { let abilityHaste,currentHealth,maxHealth:Double? }
        struct Skill: Decodable { let abilityLevel:Int? }
        let level:Int?
        let isDead:Bool?
        let respawnTimer:Double?
        let championStats:Stats?
        let abilities:[String:Skill]?
        let scores: Score?
        let currentGold: Double?
        let items: [InventorySlot]?
        var equipment: [Int] {
            (items ?? []).filter { (0..<6).contains($0.slot) && $0.itemID > 0 }
                .sorted { $0.slot < $1.slot }
                .map { ShopItem.canonical($0.itemID, name: $0.displayName) }
        }
    }
    private struct Payload: Decodable {
        let activePlayer: Player
        let allPlayers: [Player]
        struct Events: Decodable {
            struct Event: Decodable { let EventName, Result: String? }
            let Events: [Event]?
        }
        let events: Events?
        let gameData: Clock
        struct Clock: Decodable { let gameTime: Double; let gameMode: String? }
    }
    enum Issue: Error { case incomplete }

    public static func read(_ data: Data) throws -> Self {
        let wire = try JSONDecoder().decode(Payload.self, from: data)
        let rows = wire.allPlayers
        let matches = rows.indices.filter { i in
            if let id = wire.activePlayer.riotId, !id.isEmpty, rows.contains(where: { $0.riotId != nil }) {
                return rows[i].riotId == id
            }
            guard let name = wire.activePlayer.summonerName, !name.isEmpty else { return false }
            return rows[i].summonerName == name
        }
        guard matches.count == 1, let me = matches.first, let side = rows[me].team,
              rows.allSatisfy({ $0.team == "ORDER" || $0.team == "CHAOS" }) else { throw Issue.incomplete }
        func name(_ i: Int) throws -> String {
            let db = Catalog.shared
            let raw = rows[i].rawChampionName?.components(separatedBy: "_").last ?? ""
            guard let c = db.champion(rows[i].championName ?? "") ?? db.champion(raw) else { throw Issue.incomplete }
            return c.name
        }
        let own = [me] + rows.indices.filter { $0 != me && rows[$0].team == side }
        let other = rows.indices.filter { rows[$0].team != side }
        guard own.count <= 5, other.count <= 5, wire.gameData.gameMode == "KIWI" || rows.count == 10 else { throw Issue.incomplete }
        func padded(_ indices: [Int]) throws -> [String] {
            try indices.map(name) + Array(repeating: "", count: 5 - indices.count)
        }
        var game = try Game(teams: Teams(allies: padded(own), enemies: padded(other)), seconds: wire.gameData.gameTime)
        game.shop = Shop(gold: wire.activePlayer.currentGold.flatMap { (0..<10_000_000).contains($0) ? Int($0) : nil },
                         owned: rows[me].equipment, enemy: other.map { rows[$0].equipment })
        if let e = wire.events?.Events?.last(where: { $0.EventName == "GameEnd" }), let result = e.Result {
            if result == "Win" { game.outcome = "Win" }
            if ["Lose","Loss"].contains(result) { game.outcome = "Loss" }
        }
        if let score = rows[me].scores, let k = score.kills, let d = score.deaths, let a = score.assists {
            game.kda = "\(k)/\(d)/\(a)"
        }
        let player = rows[me], active = wire.activePlayer
        var c = Combat()
        c.level = active.level ?? player.level
        c.haste = active.championStats?.abilityHaste
        c.ranks = active.abilities?.compactMapValues { $0.abilityLevel } ?? [:]
        c.dead = player.isDead
        c.respawn = player.respawnTimer
        if let hp = active.championStats?.currentHealth, let maxHP = active.championStats?.maxHealth, maxHP > 0 {
            c.health = hp/maxHP
        }
        if let score = player.scores, let k = score.kills, let a = score.assists { c.takedowns = k+a }
        c.deaths = player.scores?.deaths
        if !other.isEmpty && rows.allSatisfy({ $0.isDead != nil }) {
            c.allyAlive = own.filter { rows[$0].isDead == false }.count
            c.enemyAlive = other.filter { rows[$0].isDead == false }.count
            c.enemyBack = other.compactMap { rows[$0].isDead == true ? rows[$0].respawnTimer : nil }.min()
        }
        game.combat = c
        return game
    }
}

public struct Round {
    public static let slotCounts = 3...4
    public var offers: [String]
    public var spent = Set<Int>()
    public var golden = Set<Int>()
    public var picks = [String]()
    private var previous = Set<String>()
    public var seen: Set<String> { previous.union(offers).union(picks).subtracting([""]) }
    public init(_ offers: [String] = ["","",""]) { self.offers = offers }

    public mutating func receive(_ next: [String]) {
        guard Self.slotCounts.contains(next.count), Set(next).count == next.count, next.allSatisfy({ Catalog.shared.augment($0) != nil }) else { return }
        if next.count != offers.count {
            choose(nil)
            offers = next
            return
        }
        for i in offers.indices where !offers[i].isEmpty && next[i] != offers[i] {
            previous.insert(offers[i])
            spent.insert(i)
            golden.remove(i)
        }
        offers = next
    }
    public mutating func choose(_ index: Int?) {
        previous.formUnion(offers)
        if let index, offers.indices.contains(index), !offers[index].isEmpty { picks.append(offers[index]) }
        offers = ["","",""]
        spent.removeAll()
        golden.removeAll()
    }
}

extension Game {
    func preservingRoster(_ roster: Teams) -> Game {
        var snapshot = self
        snapshot.teams = roster
        return snapshot
    }
}
