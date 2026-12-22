import Foundation

public struct AugmentStats: Decodable {
    public let tier: Int
    public let popular: Double
    private struct Snapshot: Decodable {
        let version: String
        let champions: [String:[String:AugmentStats]]
    }
    static let table: [String:[String:AugmentStats]] = {
        guard let url = Catalog.resources.url(forResource:"augment-stats",withExtension:"json"),
              let data = try? Data(contentsOf:url),
              let snapshot = try? JSONDecoder().decode(Snapshot.self,from:data),
              snapshot.version == Catalog.shared.version else { return [:] }
        return snapshot.champions
    }()
}

public struct RollOdds {
    public let rarity: String
    public let total, improve, beatBest: Int
    public func percent(_ count: Int) -> String {
        String(format:"%.1f%%",100 * Double(count) / Double(total))
    }
}
