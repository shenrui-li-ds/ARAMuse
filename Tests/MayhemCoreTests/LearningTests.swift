import Foundation
import Testing
@testable import MayhemCore

@Test func combinedGrades() {
    var teams = Teams.demo
    teams.allies[0] = "Soraka"
    let advice = Coach.compare(teams,Round(["First-Aid Kit","Spirit Bomb","Steel Your Heart"]))
    let why = advice.options[0].reasons.joined()
    let grades = Rankings.grades["Soraka"]
    #expect(why.contains("METAsrc") == (grades?["meta"]?["First-Aid Kit"] != nil))
    #expect(why.contains("Mobalytics") == (grades?["mob"]?["First-Aid Kit"] != nil))
    #expect(advice.options[1].score > advice.options[2].score)
}

@Test func savedOfferHistory() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:url) }
    var log = OfferHistory()
    let row = ["Critical Rhythm","Magic Missile","Tank Engine"]
    let changed1 = log.record(row,champion:"Jinx",start:1000,round:1)
    #expect(changed1)
    let changed2 = !log.record(row,champion:"Jinx",start:1001,round:1)
    #expect(changed2)
    try log.save(url)
    var second = try OfferHistory.load(url)
    let changed3 = !second.record(row,champion:"Jinx",start:1002,round:1)
    #expect(changed3)
    let changed4 = second.record(["Critical Rhythm","Recursion",""],champion:"Jinx",start:1003,round:1)
    #expect(changed4)
    #expect(second.count == 4)
    let changed5 = second.record(row,champion:"Jinx",start:2000,round:1)
    #expect(changed5)
    #expect(second.count == 7)
}

@Test func weightedOdds() throws {
    let hand = Round(["Critical Rhythm","Magic Missile","Tank Engine"])
    var log = OfferHistory()
    let cold = try #require(Coach.compare(.demo,hand).odds[2])
    #expect(cold.confidence == "Low")
    for i in 1...60 {
        _ = log.record(["Recursion","Magic Missile","Tank Engine"],champion:"Jinx",start:Double(i*100),round:1)
        _ = log.record(["Recursion","Magic Missile","Scopier Weapons"],champion:"Jinx",start:Double(i*100+1),round:1)
    }
    let warm = try #require(Coach.compare(.demo,hand,history:log).odds[2])
    #expect(warm.improveRate != cold.improveRate)
    #expect(warm.bestRate <= warm.improveRate)
    #expect(warm.confidence != "Low")
    #expect(log.samples("Soraka",rarity:"Gold",round:1).total == 0)
}

@Test func confirmedOffersOnly() {
    var tracker = Tracker()
    var hand = Round()
    let row = ["Critical Rhythm","Magic Missile","Tank Engine"]
    tracker.observe(row,at:0,hand:&hand)
    #expect(tracker.confirmed == nil)
    tracker.observe(row,at:1,hand:&hand)
    #expect(tracker.confirmed == row)
    let partial = ["Critical Rhythm","Recursion",""]
    tracker.observe(partial,at:2,hand:&hand)
    #expect(tracker.confirmed == nil)
    tracker.observe(partial,at:3,hand:&hand)
    #expect(tracker.confirmed == partial)
    tracker.observe(nil,at:4,hand:&hand)
    #expect(tracker.confirmed == nil)
}
