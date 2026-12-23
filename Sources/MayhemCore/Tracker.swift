import Foundation

public struct Tracker {
    public init() {}
    public private(set) var visible = false
    public private(set) var confirmed: [String]?
    private var last: [String]?
    private var candidate: (slot: Int, time: Double)?
    private var missing = 0
    public mutating func click(_ index: Int, at time: Double) {
        guard visible, missing == 0 else { return }
        candidate = (index,time)
    }
    public mutating func observe(_ row: [String]?, at time: Double, hand: inout Round) {
        confirmed = nil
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
        if row.contains("") {
            candidate = nil
            visible = false
            guard row.count == hand.offers.count, row == last, !hand.offers.contains(""),
                  row.filter({ !$0.isEmpty }).count == row.count-1,
                  row.indices.contains(where: { row[$0] == hand.offers[$0] }) else { return }
            var updated = hand.offers
            for slot in row.indices where !row[slot].isEmpty && !hand.spent.contains(slot) {
                updated[slot] = row[slot]
            }
            hand.receive(updated)
            if hand.offers == updated { confirmed = row.enumerated().map { updated[$0.offset] == $0.element ? $0.element : "" } }
            return
        }
        // Queued augment rounds can replace all cards without a blank frame.
        // Require the same entirely new row twice. A single-slot reroll cancels the click.
        let replaced = !hand.offers.contains("") && Set(row).isDisjoint(with: hand.offers)
        if replaced, let pick = candidate, time - pick.time < 3, visible || row == last {
            if row != last { visible = false; return }
            hand.choose(pick.slot)
            candidate = nil
        } else if row != last || time - (candidate?.time ?? time) > 1 {
            candidate = nil
        }
        guard row == last || row == hand.offers else { visible = false; return }
        if row != hand.offers {
            if Set(row).isDisjoint(with: hand.offers) { hand.choose(nil) }
            hand.receive(row)
        }
        if row == last && row == hand.offers { confirmed = row }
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

/// Count attempts in actual frames, never in time spent on the desktop.
public struct ScanRequest {
    public init() {}
    private var remaining = 0
    public var pending: Bool { remaining > 0 }
    public func shouldRead(gameReady: Bool) -> Bool { pending && gameReady }
    public mutating func queue() { remaining = 8 }
    public mutating func processed(found: Bool) {
        remaining = found ? 0 : max(0, remaining - 1)
    }
}
