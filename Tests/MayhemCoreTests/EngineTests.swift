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

@Test func liveSessionResets() throws {
    var state = Session()
    let game = try Game.read(liveData())
    state.update(game)
    state.hand = Round(["Critical Rhythm","Magic Missile","Tank Engine"])
    state.hand.choose(1)
    state.update(game)
    #expect(state.hand.picks == ["Magic Missile"])
    state.update(Game(teams: game.teams, seconds: 1))
    #expect(state.hand.picks.isEmpty)
    state.update(nil)
    #expect(state.teams == .empty)
    state.switchTo(.demo)
    state.update(nil)
    #expect(state.teams == .demo)
    #expect(state.hand.offers[0] == "Critical Rhythm")
    state.switchTo(.live)
    #expect(state.teams == .empty)
    #expect(state.hand.seen.isEmpty)
}

@Test func oneBadFrameCannotSpendRolls() {
    var hand = Round(["Critical Rhythm","Magic Missile","Tank Engine"])
    hand.receive(["Bad read","Deft","Deft"])
    #expect(hand.spent.isEmpty)
    #expect(hand.offers[0] == "Critical Rhythm")
    hand.golden.insert(1)
    hand.receive(["Critical Rhythm","Eureka","Tank Engine"])
    #expect(hand.golden.isEmpty)
    #expect(hand.spent == [1])
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["MAYHEM_SAMPLE"] != nil)) func wikiSelectionScreen() throws {
    // Optional integration fixture. See README for the public image and invocation.
    guard let file = ProcessInfo.processInfo.environment["MAYHEM_SAMPLE"] else { return }
    let source = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: file) as CFURL, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    #expect(try Reader.scan(image) == ["Symphony of War", "Mystic Punch", "Sneakerhead"])
}

@Test func splitTitleAndStrayText() {
    let words = [Word("Critical Rhythm",0.25,0.45), Word("Courage of the",0.5,0.46),
                 Word("Colossus",0.5,0.435), Word("Tank Engine",0.75,0.45),
                 Word("Deft",0.93,0.14)]
    #expect(Reader.row(words) == ["Critical Rhythm","Courage of the Colossus","Tank Engine"])
}

@Test func onlyOneLetterMayBeLost() {
    let sides = [Word("Deft",0.25,0.45),Word("Tank Engine",0.75,0.45)]
    #expect(Reader.row(sides + [Word("Magic Missilx!",0.5,0.45)]) != nil)
    #expect(Reader.row(sides + [Word("Magic Missilxx",0.5,0.45)]) == nil)
}

@Test func manualAndLiveTeamsChangeThePlan() {
    var teams = Teams.demo
    let hand = Round(["Critical Rhythm", "Magic Missile", "Tank Engine"])
    let protected = Coach.compare(teams, hand)
    teams.allies = ["Jinx","Ashe","Lux","Xerath","Caitlyn"]
    teams.enemies = ["Ornn","Jhin","Syndra","Varus","Morgana"]
    let exposed = Coach.compare(teams, hand)
    #expect(exposed.plan != protected.plan)
    #expect(exposed.options[2].score > protected.options[2].score)
}

@Test func offlineStartupRecognition() throws {
    #expect(try Reader.prepare())
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["FROST_LIVE"] != nil))
func actualMatch() async throws {
    let game = try await LiveClient().fetch()
    #expect(game.teams.allies.count == 5)
    #expect(game.shop.gold != nil)
    #expect(game.shop.owned.count <= 6)
    var session = Session()
    session.update(game)
    #expect(Shopper.plans(session).active != nil)
}

@Test func autoTracking() {
    let cards = ["Critical Rhythm","Magic Missile","Tank Engine"]
    let changed = ["Critical Rhythm","Magic Missile","Scopier Weapons"]
    var tracker = Tracker()
    var hand = Round()
    tracker.observe(cards, at: 0, hand: &hand)
    tracker.observe(cards, at: 1, hand: &hand)
    #expect(hand.offers == cards)
    tracker.click(2, at: 1.1)
    tracker.observe(changed, at: 2, hand: &hand)
    tracker.observe(changed, at: 3, hand: &hand)
    #expect(hand.spent == [2])
    tracker.observe(nil, at: 4, hand: &hand)
    tracker.observe(nil, at: 5, hand: &hand)
    #expect(hand.picks.isEmpty)
    tracker.observe(changed, at: 6, hand: &hand)
    tracker.observe(changed, at: 7, hand: &hand)
    tracker.click(2, at: 7.2)
    tracker.observe(nil, at: 8, hand: &hand)
    #expect(hand.picks.isEmpty)
    tracker.observe(nil, at: 9, hand: &hand)
    #expect(hand.picks == ["Scopier Weapons"])
    #expect(hand.spent.isEmpty)
}

@Test func clickBoundariesAndTimeout() {
    let row = CardRow(titles: ["Deft", "Tank Engine","Magic Missile"],
                      centers: [CGPoint(x: 0.3,y: 0.46), CGPoint(x: 0.5,y: 0.46), CGPoint(x: 0.7,y: 0.46)])
    #expect(row.slot(at: CGPoint(x: 0.5,y: 0.4), aspect: 1.78) == 1)
    #expect(row.slot(at: CGPoint(x: 0.5,y: 0.78), aspect: 1.78) == nil)
    var tracker = Tracker()
    var hand = Round()
    tracker.observe(row.titles, at: 0, hand: &hand)
    tracker.observe(row.titles, at: 1, hand: &hand)
    tracker.click(1, at: 1.2)
    tracker.observe(nil, at: 5, hand: &hand)
    tracker.observe(nil, at: 6, hand: &hand)
    #expect(hand.picks.isEmpty)
}

@Test func soloMayhem() throws {
    let payload = """
    {"activePlayer":{"riotId":"test#1"},"allPlayers":[{"riotId":"test#1","team":"ORDER","championName":"Jinx"}],"gameData":{"gameTime":42,"gameMode":"KIWI"}}
    """
    let game = try Game.read(Data(payload.utf8))
    #expect(game.teams.allies == ["Jinx","","","",""])
    #expect(game.teams.enemies == Teams.empty.enemies)
    #expect(Coach.compare(game.teams, Round(["Critical Rhythm","Magic Missile","Tank Engine"])).best == 0)
}

@Test func displayCropOnlyForFullscreenGame() {
    let display = CGRect(x: -2560, y: 0, width: 2560, height: 1440)
    #expect(DisplayCrop.band(game: display, display: display) == CGRect(x: 0, y: 302, width: 2560, height: 836))
    #expect(DisplayCrop.band(game: nil, display: display) == nil)
    #expect(DisplayCrop.band(game: display.offsetBy(dx: 2560, dy: 0), display: display) == nil)
    #expect(DisplayCrop.band(game: display.insetBy(dx: 200,dy: 200), display: display) == nil)
}

@Test func captureCountersDistinguishFramesFromCards() {
    var stats = CaptureStats()
    #expect(stats.frames == 0)
    stats.record(hasCards: false)
    #expect(stats.frames == 1 && stats.rows == 0)
    stats.record(hasCards: true)
    #expect(stats.frames == 2 && stats.rows == 1)
}

@Test func returnFromDesktopKeepsConfirmedOffers() {
    let cards = ["Nature is Healing","Recursion","Overflow"]
    var hand = Round(cards)
    var tracker = Tracker()
    tracker.observe(cards, at: 1, hand: &hand)
    #expect(tracker.visible)
    tracker.observe(nil, at: 2, hand: &hand)
    tracker.observe(nil, at: 3, hand: &hand)
    #expect(hand.offers == cards)
    #expect(hand.spent.isEmpty)
    #expect(hand.picks.isEmpty)
    tracker.observe(cards, at: 4, hand: &hand)
    #expect(tracker.visible)
}

@Test func deferredScanWaitsForGameAndRetries() {
    var scan = ScanRequest()
    scan.queue()
    #expect(!scan.shouldRead(gameReady: false))
    #expect(scan.pending)
    #expect(scan.shouldRead(gameReady: true))
    scan.processed(found: false)
    #expect(scan.pending)
    scan.processed(found: true)
    #expect(!scan.pending)
}

@Test func liveTitleStripPreservesSlotCoordinates() throws {
    let width = 2304, height = 752
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.black.setFill()
    NSRect(x: 0,y: 0,width: width,height: height).fill()
    let titles = ["Nature is Healing","Recursion","Overflow"]
    for (i, title) in titles.enumerated() {
        let attrs: [NSAttributedString.Key:Any] = [.font: NSFont.boldSystemFont(ofSize: 23), .foregroundColor: NSColor.white]
        title.draw(at: CGPoint(x: CGFloat(711 + i*441) - title.size(withAttributes: attrs).width/2, y: 480), withAttributes: attrs)
    }
    NSGraphicsContext.restoreGraphicsState()
    let result = try Reader.detectLive(bitmap.cgImage!, croppedDisplay: true)
    let row = try #require(result)
    #expect(row.titles == titles)
    #expect(abs(row.centers[1].y - 0.345) < 0.03)
    #expect(row.slot(at: CGPoint(x: 0.69,y: 0.34), aspect: 3.06) == 2)
}

@Test func obscuredMiddleDoesNotBlockThirdReroll() {
    let original = ["Blue Barrier", "Fruitify", "Twin Fire"]
    let partial = ["Blue Barrier", "", "Juiced"]
    var hand = Round(original)
    hand.spent = [0,1]
    var tracker = Tracker()
    tracker.observe(original, at: 0, hand: &hand)
    tracker.click(1, at: 0.1)
    tracker.observe(partial, at: 0.4, hand: &hand)
    #expect(hand.offers == original)
    tracker.observe(partial, at: 0.8, hand: &hand)
    #expect(hand.offers == ["Blue Barrier", "Fruitify", "Juiced"])
    #expect(hand.spent == [0,1,2])
    #expect(hand.picks.isEmpty)
    #expect(!tracker.visible)
    var empty = Round()
    tracker.observe(partial, at: 1, hand: &empty)
    #expect(empty.offers == ["","",""])
}

@Test func partialTitleAnchors() {
    let old = ["Blue Barrier","Fruitify","Twin Fire"]
    let sides = [Word("Blue Barrier",0.2,0.5),Word("Juiced",0.8,0.51)]
    #expect(Reader.partialTitles(sides,previous:old) == ["Blue Barrier","","Juiced"])
    #expect(Reader.partialTitles(sides,previous:[]) == nil)
    #expect(Reader.partialTitles(sides,previous:["Deft","Fruitify","Twin Fire"]) == nil)
    #expect(Reader.partialTitles(sides + [Word("Deft",0.8,0.5)],previous:old) == nil)
}

@Test func liveContinuity() {
    var monitor = MatchMonitor()
    var state = Session()
    state.update(Game(teams:.demo,seconds:600))
    state.hand.picks = ["Magic Missile"]
    for _ in 0..<10 { #expect(!monitorFailure(&monitor,true)) }
    #expect(!monitorFailure(&monitor,false))
    #expect(!monitorFailure(&monitor,true))
    var changed = Teams.demo
    changed.enemies.swapAt(0,1)
    let reordered = monitor.accept(Game(teams:changed,seconds:610),state)
    #expect(reordered?.teams == .demo)
    let glitch = monitor.accept(Game(teams:changed,seconds:2),state)
    #expect(glitch == nil)
    let recovered = monitor.accept(Game(teams:.demo,seconds:615),state)
    state.update(recovered)
    #expect(state.hand.picks == ["Magic Missile"])
    let first = monitor.accept(Game(teams:changed,seconds:1),state)
    #expect(first == nil)
    let next = monitor.accept(Game(teams:changed,seconds:5),state)
    #expect(next?.teams == changed)
    #expect(!monitorFailure(&monitor,false))
    #expect(monitorFailure(&monitor,false))
}
private func monitorFailure(_ monitor: inout MatchMonitor,_ running:Bool) -> Bool {
    monitor.failed(running:running)
}

private let fourTitles = ["Nightstalking","With Haste","Arcane Axiom","BEES!!!"]

@Test func fourCardRound() throws {
    let words = fourTitles.enumerated().map { Word($0.element,0.213 + 0.191 * Double($0.offset),0.59) }
    #expect(Reader.row(words) == fourTitles)
    #expect(Reader.row(Array(words.dropLast())) == nil)
    #expect(Reader.row(Array(words.dropFirst())) == nil)
    var hand = Round()
    var tracker = Tracker()
    tracker.observe(fourTitles,at:0,hand:&hand)
    tracker.observe(fourTitles,at:0.5,hand:&hand)
    #expect(hand.offers == fourTitles)
    let report = Coach.compare(.demo,hand)
    #expect(report.options.count == 4)
    #expect(report.odds.compactMap { $0 }.count == 4)
    var s = Session()
    s.teams = .demo
    s.hand = hand
    #expect(Shopper.plans(s).previews.count == 4)
    var log = OfferHistory()
    let learned = log.record(fourTitles,champion:"Jinx",start:10,round:1)
    #expect(learned && log.count == 4)
    let changed = Array(fourTitles.prefix(3)) + ["Critical Rhythm"]
    tracker.observe(changed,at:1,hand:&hand)
    tracker.observe(changed,at:1.5,hand:&hand)
    #expect(hand.spent == [3])
    #expect(Coach.compare(.demo,hand).best == 3)
    tracker.click(3,at:1.6)
    tracker.observe(nil,at:2,hand:&hand)
    tracker.observe(nil,at:2.4,hand:&hand)
    #expect(hand.picks == ["Critical Rhythm"])
    #expect(hand.offers == ["","",""] && hand.spent.isEmpty)
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["FOUR_CARD_SAMPLE"] != nil))
func fourCardScreenshot() throws {
    let path = try #require(ProcessInfo.processInfo.environment["FOUR_CARD_SAMPLE"])
    let source = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath:path) as CFURL,nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(source,0,nil))
    #expect(try Reader.scan(image) == fourTitles)
    for cropped in [false,true] {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let area = CGRect(x:0,y:0.21*h,width:w,height:0.58*h)
        let frame = try #require(cropped ? image.cropping(to:area) : image)
        let row = try #require(try Reader.detectLive(frame,croppedDisplay:cropped))
        #expect(row.titles == fourTitles)
        let aspect = w / CGFloat(frame.height)
        #expect(row.slot(at:CGPoint(x:0.787,y:cropped ? 0.345 : 0.41),aspect:aspect) == 3)
        #expect(row.slot(at:CGPoint(x:0.787,y:cropped ? 0.855 : 0.705),aspect:aspect) == nil)
    }
}
