import Foundation

public struct ItemStats: Decodable, Equatable {
    public let games: Int
    public let win, pick: Double

    private struct Snapshot: Decodable {
        let version: String
        let champions: [String:[Int:ItemStats]]
    }
    static let table: [String:[Int:ItemStats]] = {
        guard let url = Catalog.resources.url(forResource:"mayhem-stats",withExtension:"json"),
              let data = try? Data(contentsOf:url),
              let snapshot = try? JSONDecoder().decode(Snapshot.self,from:data),
              snapshot.version == Catalog.shared.version else { return [:] }
        return snapshot.champions
    }()
    static func lookup(_ championID: String, _ item: Int) -> Self? {
        table[championID]?[item]
    }
    // Shrink small samples toward neutral. Completion rates are observational.
    public var bonus: Int {
        let weight = Double(games) / (Double(games) + 40)
        return Int(((min(20,pick*0.45) + max(-10,min(10,(win-50)*0.8))) * weight).rounded())
    }
}
