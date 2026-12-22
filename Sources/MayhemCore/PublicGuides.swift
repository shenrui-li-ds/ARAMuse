import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The public MCP endpoint is stateless. Decode only known data fields and
/// ignore prose, markup, prompts and server-provided links outside this site.
public struct PublicGuides {
    public struct Core {
        public let ids:[Int]
        public let win,pick:Double
    }
    public let hero,date,url:String
    public let unchangedSince:String?
    public let combos:[Strategy]
    public let rows:[Core]
    private struct Envelope:Decodable {
        struct Result:Decodable { let structuredContent:Payload }
        let result:Result
    }
    private struct Payload:Decodable {
        struct Combo:Decodable { let championId,tier,url:String; let augmentIds:[String] }
        struct Builds:Decodable {
            struct Row:Decodable {
                struct Item:Decodable { let itemId:String }
                let items:[Item]
                let winRate,pickRate:String
            }
            let core:[Row]?
        }
        let patch,dataDate,url:String
        let championId:String?
        struct Freshness:Decodable { let core:String? }
        let unchangedSince:Freshness?
        let combos:[Combo]?
        let builds:Builds?
    }
    enum Failure: Error { case unavailable, rateLimit }
    private static func payload(_ bytes:Data) throws -> Payload {
        guard bytes.count < 512_000, let text = String(data:bytes,encoding:.utf8) else { throw Failure.unavailable }
        let json = text.split(separator:"\n").first { $0.hasPrefix("data:") }.map { Data($0.dropFirst(5).utf8) } ?? bytes
        let p = try JSONDecoder().decode(Envelope.self,from:json).result.structuredContent
        guard let db = GuideData.current, p.patch == db.patch, p.dataDate >= db.dataDate,
              p.dataDate.range(of:#"^\d{4}-\d{2}-\d{2}$"#,options:.regularExpression) != nil else { throw Failure.unavailable }
        return p
    }
    static func combos(_ bytes:Data,_ hero:Champion) throws -> [Strategy] {
        let p = try payload(bytes)
        guard let db = GuideData.current, let combos = p.combos else { throw Failure.unavailable }
        var seen = Set<String>()
        return combos.prefix(30).compactMap { c -> Strategy? in
            let cards = c.augmentIds.compactMap { db.aliases[$0] }
            guard c.championId == hero.id, cards.count == c.augmentIds.count, (2...4).contains(cards.count),
                  Set(cards).count == cards.count,
                  c.url.range(of:#"^https://arammayhem\.com/combo/[a-z0-9-]+/$"#,options:.regularExpression) != nil,
                  let slug = c.url.split(separator:"/").last, seen.insert(c.url).inserted else { return nil }
            let tier = ["S+","S","A","B","C","D","F"].contains(c.tier) ? c.tier : ""
            return ComboEntry(slug:String(slug),hero:hero.name,cards:cards).strategy(p.patch,p.dataDate,tier:tier)
        }
    }
    private static func request(_ name:String,_ hero:Champion) async throws -> Data {
        var req = URLRequest(url:URL(string:"https://arammayhem.com/mcp")!,timeoutInterval:10)
        req.httpMethod = "POST"
        req.setValue("application/json",forHTTPHeaderField:"Content-Type")
        req.setValue("application/json, text/event-stream",forHTTPHeaderField:"Accept")
        req.setValue("2025-06-18",forHTTPHeaderField:"MCP-Protocol-Version")
        var args:[String:Any] = ["champion":hero.id,"locale":"en"]
        if name == "get_top_combos" { args["limit"] = 30 }
        req.httpBody = try JSONSerialization.data(withJSONObject:["jsonrpc":"2.0","id":1,"method":"tools/call",
            "params":["name":name,"arguments":args]])
        let session = URLSession(configuration:.ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data,response) = try await session.data(for:req)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 429 { throw Failure.rateLimit }
        guard status == 200, response.url == req.url else { throw Failure.unavailable }
        return data
    }
    static func read(_ hero:Champion,comboData:Data?,buildData:Data?) throws -> Self {
        let entries = comboData.flatMap { try? combos($0,hero) } ?? []
        var date = entries.isEmpty ? nil : comboData.flatMap { try? payload($0).dataDate }
        var unchanged:String?
        let url = "https://arammayhem.com/build/" + hero.id.lowercased() + "/"
        var rows = [Core]()
        if let buildData, let b = try? payload(buildData),
           b.championId == hero.id, b.url == url, date == nil || b.dataDate == date {
            date = b.dataDate
            if let since = b.unchangedSince?.core, since <= b.dataDate,
               since.range(of:#"^\d{4}-\d{2}-\d{2}$"#,options:.regularExpression) != nil {
                unchanged = since
            }
            for row in (b.builds?.core ?? []).prefix(3) {
                let ids = row.items.compactMap { Int($0.itemId) }
                guard ids.count == row.items.count, (1...6).contains(ids.count), Set(ids).count == ids.count,
                      ids.allSatisfy({ ShopItem.get($0)?.buy == true }),
                      let win = Double(row.winRate.dropLast()), let pick = Double(row.pickRate.dropLast()),
                      row.winRate.hasSuffix("%"),row.pickRate.hasSuffix("%"),
                      (0...100).contains(win),(0...100).contains(pick) else { continue }
                rows.append(Core(ids:ids,win:win,pick:pick))
            }
        }
        guard let date, !rows.isEmpty || !entries.isEmpty else { throw Failure.unavailable }
        return Self(hero:hero.name,date:date,url:url,unchangedSince:unchanged,combos:entries,rows:rows)
    }
    public static func fetch(_ hero:Champion) async throws -> Self {
        let data:Data?
        do { data = try await request("get_top_combos",hero) }
        catch Failure.rateLimit { throw Failure.rateLimit }
        catch { data = nil }
        try Task.checkCancellation()
        let builds = try? await request("get_champion_build",hero)
        return try read(hero,comboData:data,buildData:builds)
    }
}
