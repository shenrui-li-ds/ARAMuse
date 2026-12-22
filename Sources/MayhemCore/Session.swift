import Foundation

public enum Mode: String, CaseIterable { case live = "Live", manual = "Manual", demo = "Demo" }

public struct Session {
    public private(set) var mode = Mode.live
    public var teams = Teams.empty
    public var hand = Round()
    public private(set) var seconds: Double?
    public init() {}

    public mutating func switchTo(_ next: Mode) {
        self = Session()
        mode = next
        if next == .demo {
            teams = .demo
            hand = Round(["Critical Rhythm","Magic Missile","Tank Engine"])
        }
    }

    public mutating func update(_ game: Game?) {
        guard mode == .live else { return }
        guard let game else {
            if seconds != nil { self = Session() }
            return
        }
        if let seconds, game.seconds < seconds - 5 || teams != game.teams {
            hand = Round()
        }
        seconds = game.seconds
        teams = game.teams
    }
}
