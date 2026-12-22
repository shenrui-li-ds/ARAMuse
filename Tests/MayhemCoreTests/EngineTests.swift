import Testing
import Foundation
import AppKit
@testable import MayhemCore

let db = Catalog.shared

@Test func coverage() throws {
    #expect(db.champions.count >= 170)
    #expect(db.augments.count >= 245)
    #expect(db.champion("kai sa")?.name == "Kai'Sa")
    #expect(db.champion("FiddleSticks") != nil)
    #expect(db.champion("Invalid") == nil)
    #expect(db.augment("Steel Your Heart")?.rarity == "Gold")
    #expect(db.augment("Deft")?.featured.contains("Jinx") == true)
    #expect(Set(db.augments.map(\.name)).count == db.augments.count)
    #expect(db.champions.allSatisfy { $0.portrait != nil })
}

func liveData(active: String = "local#7", count: Int = 10) throws -> Data {
    let rows = (Teams.demo.enemies + Teams.demo.allies).prefix(count).enumerated().map { i, name in
        ["riotId": i == 5 ? "local#7" : "p#\(i)", "championName": name,
         "team": i < 5 ? "ORDER" : "CHAOS", "summonerName": "duplicate"]
    }
    return try JSONSerialization.data(withJSONObject: [
        "activePlayer": ["riotId": active, "summonerName": "duplicate"],
        "allPlayers": rows, "gameData": ["gameTime": 62.5]
    ])
}

@Test func localPlayerAndSide() throws {
    let game = try Game.read(liveData())
    #expect(game.teams == Teams.demo)
    #expect(game.seconds == 62.5)
    #expect(throws: (any Error).self) { try Game.read(liveData(active: "nope")) }
    #expect(throws: (any Error).self) { try Game.read(liveData(count: 9)) }
}

@Test func matchRowInScreenOrder() {
    var words = [Word("Steel Your Heart", 0.76, 0.41), Word("Magic Missi1e", 0.51, 0.40),
                 Word("Scopier Weapons", 0.24, 0.40), Word("Deft", 0.08, 0.8)]
    #expect(Reader.row(words) == ["Scopier Weapons", "Magic Missile", "Steel Your Heart"])
    words.removeFirst()
    #expect(Reader.row(words) == nil)
    #expect(Reader.row(words + [Word("DEFT", 0.74, 0.4, 0.1)]) == nil)
    #expect(Reader.row(words + [Word("Deft", 0.74, 0.4), Word("Recursion", 0.74, 0.4)]) == nil)
    #expect(Reader.row([Word("Deft",0.3,0.4), Word("Deft",0.5,0.4), Word("Deft",0.7,0.4)]) == nil)
}

@Test func realVisionPipeline() throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1600, pixelsHigh: 900,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.black.setFill()
    NSRect(x: 0, y: 0, width: 1600, height: 900).fill()
    let titles = ["Magic Missile", "Tank Engine", "Critical Rhythm"]
    for (i, title) in titles.enumerated() {
        let attrs: [NSAttributedString.Key:Any] = [.font: NSFont.boldSystemFont(ofSize: 32), .foregroundColor: NSColor.white]
        let width = title.size(withAttributes: attrs).width
        title.draw(at: CGPoint(x: 380 + CGFloat(i)*420 - width/2, y: 450), withAttributes: attrs)
    }
    NSGraphicsContext.restoreGraphicsState()
    #expect(try Reader.scan(bitmap.cgImage!) == titles)
}

@Test func compareChampionAndComposition() throws {
    let offers = ["Critical Rhythm", "Magic Missile", "Tank Engine"]
    var teams = Teams.demo
    let first = Coach.compare(teams, Round(offers))
    #expect(first.best == 0)
    teams.allies[0] = "Brand"
    #expect(Coach.compare(teams, Round(offers)).best == 1)
    teams.allies[0] = "Dr. Mundo"
    #expect(Coach.compare(teams, Round(offers)).best == 2)
    teams = Teams.demo
    teams.enemies = ["Zed","Talon","Kha'Zix","Akali","Fizz"]
    teams.allies = ["Jinx","Lux","Ashe","Ezreal","Jhin"]
    let dive = Coach.compare(teams, Round(offers))
    #expect(dive.plan != first.plan)
    #expect(dive.options[2].score != first.options[2].score)
    var later = Round(offers)
    later.picks = ["Deft"]
    #expect(Coach.compare(teams, later).options[0].score > dive.options[0].score)
}

@Test func rerollState() {
    var hand = Round(["Critical Rhythm", "Magic Missile", "Tank Engine"])
    let advice = Coach.compare(.demo, hand)
    #expect(advice.roll != nil)
    #expect(advice.roll != advice.best)
    hand.receive(["Critical Rhythm", "Phenomenal Evil", "Steel Your Heart"])
    #expect(hand.spent == [1,2])
    #expect(hand.seen.contains("Magic Missile"))
    #expect(Coach.compare(.demo, hand).roll == nil)
    hand.choose(0)
    #expect(hand.picks == ["Critical Rhythm"])
    #expect(hand.spent.isEmpty)
    #expect(hand.offers == ["","",""])
    #expect(hand.seen.contains("Steel Your Heart"))
    #expect(Coach.compare(.demo, hand).best == nil)
}
