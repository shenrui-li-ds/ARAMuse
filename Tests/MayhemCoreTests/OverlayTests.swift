import Testing
@testable import MayhemCore

@Test func foldAndReopen() {
    var panel = OverlayLayout()
    var s = Session()
    s.switchTo(.demo)
    let offered = s
    s.hand.choose(1)
    panel.update(from: offered, to: s)
    #expect(!panel.team && !panel.cards)
    #expect(panel.height < 350)
    let picked = s
    s.hand.receive(["Magic Missile","Tank Engine","Recursion"])
    panel.update(from: picked, to: s)
    #expect(!panel.team && panel.cards)
    panel.team = true
    panel.update(from: s, to: s)
    #expect(panel.team)
    panel.cards = false
    panel.update(from: s, to: Session())
    #expect(panel.team && panel.cards)
}

@Test func liveRosterFoldsOnce() {
    var panel = OverlayLayout()
    var live = Session()
    live.update(Game(teams: .demo, seconds: 42))
    panel.update(from: Session(), to: live)
    #expect(panel.team && panel.pendingFold)
    panel.finishReading()
    #expect(!panel.team && panel.cards)
    panel.team = true
    panel.update(from: live, to: live)
    #expect(panel.team && !panel.pendingFold)
    panel.update(from: live, to: Session())
    #expect(panel.team && !panel.pendingFold)
}

@Test func allyProtection() {
    var s = Session()
    s.switchTo(.demo)
    s.teams.allies = ["Jinx","Lux","Ziggs","Caitlyn","Xerath"]
    #expect(Shopper.plans(s).active?.path.first?.id == 6673)
    s.teams.allies[4] = ""
    #expect(Shopper.plans(s).active?.path.first?.id != 6673)
}

@Test func compactFromEitherPartialLayout() {
    for (team,cards) in [(true,true),(true,false),(false,true)] {
        var layout = OverlayLayout()
        layout.team = team
        layout.cards = cards
        #expect(!layout.isCompact)
        layout.toggleCompact()
        #expect(layout.isCompact && !layout.team && !layout.cards)
        layout.toggleCompact()
        #expect(layout.team && layout.cards)
    }
}

@Test func compactCancelsQueuedFoldAndAllowsNewOffers() {
    var layout = OverlayLayout()
    var live = Session()
    live.update(Game(teams: .demo, seconds: 20))
    layout.update(from: Session(), to: live)
    layout.toggleCompact()
    #expect(!layout.pendingFold)
    layout.toggleCompact()
    layout.finishReading()
    #expect(layout.team && layout.cards)
    layout.toggleCompact()
    let before = live
    live.hand.receive(["Magic Missile","Tank Engine","Recursion"])
    layout.update(from: before, to: live)
    #expect(!layout.isCompact && !layout.team && layout.cards)
}
