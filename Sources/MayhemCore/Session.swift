import Foundation

public enum Mode: String, CaseIterable { case live = "Live", manual = "Manual", demo = "Demo" }

public struct Session {
    public private(set) var mode = Mode.live
    public var teams = Teams.empty
    public var hand = Round()
    public var shop = Shop()
    public private(set) var seconds: Double?
    public init() {}

    public mutating func switchTo(_ next: Mode) {
        self = Session()
        mode = next
        if next == .demo {
            teams = .demo
            shop = Shop(gold: 1125, owned: [1038,1001], enemy: [[1031],[1037],[3802],[1036],[1052]])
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
        shop = game.shop
    }
}

public struct MatchMonitor {
    private var absent = 0
    private var rollback: Double?
    public init() {}

    public mutating func failed(running: Bool) -> Bool {
        rollback = nil
        absent = running ? 0 : absent + 1
        return absent >= 2
    }

    public mutating func accept(_ game: Game, _ state: Session) -> Game? {
        absent = 0
        guard let last = state.seconds else { rollback = nil; return game }
        if game.seconds < last - 5 {
            guard let earlier = rollback, game.seconds > earlier else {
                rollback = game.seconds
                return nil
            }
            rollback = nil
            return game
        }
        rollback = nil
        // Champion forms and API row ordering can change during play. Keep the
        // established draft while still refreshing gold and both inventories.
        return game.preservingRoster(state.teams)
    }
}
