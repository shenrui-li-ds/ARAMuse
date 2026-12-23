public struct OverlayLayout: Equatable {
    public var team = true
    public var cards = true
    public private(set) var pendingFold = false
    private var extraCard = false
    public var height: Double { 348 + (team ? 280 : 0) + (cards ? (extraCard ? 720 : 590) : 0) }
    public init() {}

    public mutating func update(from old: Session, to new: Session) {
        if old.mode != new.mode || (new.mode == .live &&
            (old.teams != new.teams || (new.seconds ?? 0) < (old.seconds ?? 0) - 5)) {
            self = Self()
            pendingFold = new.mode == .live && new.seconds != nil
        }
        extraCard = new.hand.offers.count == 4
        if new.hand.offers.allSatisfy(\.isEmpty) && new.hand.picks.count > old.hand.picks.count {
            team = false
            cards = false
            pendingFold = false
        } else if old.hand.offers != new.hand.offers && new.hand.offers.contains(where: { !$0.isEmpty }) {
            cards = true
        }
    }

    public var isCompact: Bool { !team && !cards }

    public mutating func toggleCompact() {
        let expand = isCompact
        pendingFold = false
        team = expand
        cards = expand
    }

    public mutating func toggleTeam() {
        pendingFold = false
        team.toggle()
    }

    public mutating func finishReading() {
        if pendingFold { team = false }
        pendingFold = false
    }
}
