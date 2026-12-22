import Foundation

public struct Tracker {
    public init() {}
    public private(set) var visible = false
    private var last: [String]?
    private var candidate: (slot: Int, time: Double)?
    private var missing = 0
    public mutating func click(_ index: Int, at time: Double) {
        guard visible, missing == 0 else { return }
        candidate = (index,time)
    }
    public mutating func observe(_ row: [String]?, at time: Double, hand: inout Round) {
        defer { last = row }
        guard let row else {
            missing += 1
            if missing >= 2 {
                if let pick = candidate, visible, time - pick.time < 3 {
                    hand.choose(pick.slot)
                }
                candidate = nil
                visible = false
            }
            return
        }
        missing = 0
        if row != last || time - (candidate?.time ?? time) > 1 {
            candidate = nil
        }
        guard row == last else { visible = false; return }
        if row != hand.offers {
            if Set(row).isDisjoint(with: hand.offers) { hand.choose(nil) }
            hand.receive(row)
        }
        visible = true
    }
}

public struct CaptureStats {
    public private(set) var frames = 0
    public private(set) var rows = 0
    public init() {}
    public mutating func record(hasCards: Bool) {
        frames += 1
        if hasCards { rows += 1 }
    }
}
