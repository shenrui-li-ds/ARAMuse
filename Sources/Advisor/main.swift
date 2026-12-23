import Foundation
import MayhemCore

// Each request is one JSON line on a private pipe. No server or open port.
struct Line: Decodable {
    let text: String
    let x, y: Double
}
struct Request: Decodable {
    var mode, risk, pin, route: String?
    var allies, enemies, offers, picks: [String]?
    var lines: [Line]?
    var click, choose: Int?
    var failed, running, online, pause, resetDemo: Bool?
}

final class Lookup: @unchecked Sendable {
    private let lock = NSLock()
    private var result: PublicGuides?
    func store(_ value: PublicGuides) {
        lock.lock()
        defer { lock.unlock() }
        result = value
    }
    func read() -> PublicGuides? {
        lock.lock()
        defer { lock.unlock() }
        return result
    }
}

final class Advisor {
    var state = Session()
    var monitor = MatchMonitor()
    var tracker = Tracker()
    var start = 0.0
    var stale = false
    var risk = Risk.adaptive
    var pin: String?
    var route: String?
    var history = OfferHistory()
    var book = StrategyBook()
    var directory: URL?
    var warning = ""
    var lookup = Lookup()
    var task: Task<Void,Never>?
    var strategies = (try? Strategy.load()) ?? []
    let db = Catalog.shared
    var offerFile: String { "offers-" + db.version + ".json" }
    var bookFile: String { "builds-" + db.version + ".json" }

    init() {
        guard let folder = ProcessInfo.processInfo.environment["ARAMUSE_DATA"] else { return }
        let root = URL(fileURLWithPath:folder,isDirectory:true)
        do {
            let files = FileManager.default
            try files.createDirectory(at:root,withIntermediateDirectories:true)
            let custom = root.appendingPathComponent("strategies.json")
            if !files.fileExists(atPath:custom.path) { try files.copyItem(at:Strategy.bundled,to:custom) }
            strategies = try Strategy.load(custom)
            history = try OfferHistory.load(root.appendingPathComponent(offerFile))
            let path = root.appendingPathComponent(bookFile)
            if files.fileExists(atPath:path.path) {
                book = try JSONDecoder().decode(StrategyBook.self,from:Data(contentsOf:path))
            }
            directory = root
        } catch { warning = "Check local strategies and history. Saving paused." }
    }

    func reset() {
        tracker = Tracker()
        stale = false
        task?.cancel()
        lookup = Lookup()
        pin = nil
        route = nil
    }

    func respond(_ bytes: Data) throws -> [String:Any] {
        let request = try JSONDecoder().decode(Request.self,from:bytes)
        if let mode = request.mode.flatMap(Mode.init(rawValue:)),
           mode != state.mode || (mode == .demo && request.resetDemo == true) {
            reset()
            monitor = MatchMonitor()
            state.switchTo(mode)
        }
        if let next = request.risk.flatMap(Risk.init(rawValue:)) { risk = next }
        if let id = request.pin { pin = id.isEmpty ? nil : id }
        if let id = request.route { route = id.isEmpty ? nil : id }
        var game: Game?
        if state.mode == .live {
            let object = try JSONSerialization.jsonObject(with:bytes) as? [String:Any]
            if let raw = object?["game"] as? [String:Any] {
                let snapshot = try Game.read(JSONSerialization.data(withJSONObject:raw))
                if let accepted = monitor.accept(snapshot,state) {
                    let previous = state
                    state.update(accepted)
                    game = accepted
                    stale = false
                    if let hero = state.lookupChampion(after:previous,enabled:true) {
                        reset()
                        start = Date().timeIntervalSince1970 - accepted.seconds
                        if request.online == true {
                            task = Task.detached { [lookup] in
                                if let info = try? await PublicGuides.fetch(hero) { lookup.store(info) }
                            }
                        }
                    }
                }
            } else if request.failed == true {
                stale = state.seconds != nil
                if monitor.failed(running:request.running == true) {
                    state.update(nil)
                    reset()
                }
            }
        } else if state.mode == .manual {
            func roster(_ names:[String]) -> [String] {
                (0..<5).map { i in names.indices.contains(i) ? db.champion(names[i])?.name ?? "" : "" }
            }
            if let allies = request.allies {
                if state.teams.allies.first != roster(allies).first { reset() }
                state.teams.allies = roster(allies)
            }
            if let enemies = request.enemies { state.teams.enemies = roster(enemies) }
        }
        if let picks = request.picks, picks.count <= 4, picks.allSatisfy({ db.augment($0) != nil }) {
            state.hand.picks = picks
        }
        if let offers = request.offers { state.hand.receive(offers) }
        if let index = request.choose {
            state.hand.choose(index)
            tracker = Tracker()
        }
        if request.pause == true { tracker = Tracker() }
        if state.mode == .live, state.seconds != nil, let lines = request.lines {
            let time = ProcessInfo.processInfo.systemUptime
            if let index = request.click, state.hand.offers.indices.contains(index) { tracker.click(index,at:time) }
            let words = lines.prefix(60).map { Word($0.text,$0.x,1-$0.y) }
            tracker.observe(Reader.row(words),at:time,hand:&state.hand)
            if let confirmed = tracker.confirmed, let hero = db.champion(state.teams.allies[0]),
               history.record(confirmed,champion:hero.id,start:start,round:state.hand.picks.count+1),
               let directory {
                do { try history.save(directory.appendingPathComponent(offerFile)) }
                catch { warning = "Could not save offers" }
            }
        }
        return report(game)
    }

    func report(_ game:Game?) -> [String:Any] {
        let me = state.teams.allies[0]
        let info = lookup.read()
        let extra = (info?.combos ?? []).filter { b in !strategies.contains { $0.id == b.id } }
        let catalog = GuideData.merged(strategies + extra).filter { $0.champions.contains(me) }
        let samples = state.mode == .live ? history : OfferHistory()
        let results = state.mode == .live ? book : StrategyBook()
        let plan = StrategyPlan.make(state,catalog,risk,pin,history:samples,book:results,route:route)
        let paths = RouteFit.rank(state.teams,state.hand.picks,state.shop,pin:route,strategy:plan)
        let advice = Coach.compare(state.teams,state.hand,shop:state.shop,history:samples,strategy:plan,
            route:route,level:state.combat.level,learned:results.interactions(me,picks:state.hand.picks))
        let shop = Shopper.plans(state,strategy:plan,route:route)
        let rule = plan.flatMap { $0.active || $0.pinned ? $0.build.timing : nil }
        let guide = GamePlan(state,plan,advice,shop.active,stale:stale,rule:rule,catalog:catalog,fit:paths.first)
        let tempo = Tempo.evaluate(state,shop.active,rule,[],stale)
        let cooldowns = tempo.spells.map { spell in
            spell.key + String(format:"   %.2fs · %.0f effective haste",spell.seconds,spell.effective)
        }
        if state.mode == .live, state.seconds != nil, game != nil || tracker.confirmed != nil {
            let old = try? JSONEncoder().encode(book)
            book.observe(state,start:start,plan:plan,catalog:catalog,snapshot:game,offers:tracker.confirmed ?? [])
            if let directory {
                do {
                    let data = try JSONEncoder().encode(book)
                    if data != old { try data.write(to:directory.appendingPathComponent(bookFile),options:.atomic) }
                } catch { warning = "Could not save match history" }
            }
        }
        func items(_ p:ShoppingPlan?) -> String {
            guard let p else { return "" }
            return p.targets.map { item in
                let stats = p.stats(item).map { String(format:"  %.1f%% win · %.1f%% pick",$0.win,$0.pick) } ?? ""
                return item.name + stats + " — " + p.explanation(item)
            }.joined(separator:"\n")
        }
        func shopping(_ plan:ShoppingPlan?) -> [String:Any] {
            guard let plan else { return [:] }
            let targets = plan.targets.map { item -> [String:Any] in
                let stats = plan.stats(item)
                let rates = stats.map { String(format:"%.1f%% win · %.1f%% pick · %d games",$0.win,$0.pick,$0.games) }
                return ["id":item.id, "reason":plan.explanation(item), "rates":rates ?? "No rates in snapshot",
                        "small":stats.map { $0.games < 30 } ?? false]
            }
            return ["path":plan.path.map(\.id), "next":plan.next?.id ?? 0, "price":plan.price,
                    "remaining":plan.remaining, "reason":plan.reason, "targets":targets,
                    "rates":targets.first?["rates"] as? String ?? ""]
        }
        var output:[String:Any] = ["allies":state.teams.allies,"enemies":state.teams.enemies,
            "offers":state.hand.offers,"picks":state.hand.picks,"gold":state.shop.gold ?? -1,
            "live":state.seconds != nil,"stale":stale,"warning":warning,"visible":tracker.visible,
            "best":advice.best ?? -1,"roll":advice.rollText,"style":guide.style,
            "action":guide.action,"spike":guide.spike,"why":items(shop.active),"tactics":advice.plan,
            "timing":([tempo.title,tempo.reset,tempo.anvil]+cooldowns+tempo.details).joined(separator:"\n"),
            "online":info?.date ?? "", "route":route ?? "", "pin":pin ?? ""]
        output["shopping"] = shopping(shop.active)
        output["bag"] = state.shop.owned
        output["haste"] = state.combat.haste.map { String(format:"%.0f AH", $0) } ?? ""
        output["reroll"] = advice.roll ?? -1
        output["buy"] = shop.active.map { ($0.next?.name ?? $0.reason) + " · ≈\($0.price)g" } ?? ""
        output["build"] = shop.active?.path.map(\.name).joined(separator:" → ") ?? ""
        output["plan"] = plan.map { "\($0.build.name) · \($0.status) · \($0.odds.label($0.odds.viable))" } ?? ""
        output["paths"] = paths.map { ["id":$0.id,"name":$0.route.name] }
        output["strategies"] = catalog.map { ["id":$0.id,"name":$0.name] }
        output["cards"] = advice.options.indices.map { i -> [String:Any] in
            let odds = advice.odds[i].map { $0.percent($0.bestRate) + " to beat best · " + $0.confidence } ?? ""
            let option = advice.options[i]
            let oddsLabel = advice.odds[i].map { "≈" + $0.percent($0.improveRate) + " · " + $0.confidence } ?? ""
            return ["score":option.score,"odds":odds,"preview":shop.previews[i]?.path.map(\.name).joined(separator:" → ") ?? "",
                    "shopping":shopping(shop.previews[i]), "fit":option.fit, "improvement":oddsLabel,
                    "spent":state.hand.spent.contains(i), "tier":option.stats?.tier ?? -1,
                    "rarity":db.augment(state.hand.offers[i])?.rarity ?? "",
                    "why":option.reasons.joined(separator:"\n") + "\n\n" + items(shop.previews[i])]
        }
        return output
    }
}

let advisor = Advisor()
while let line = readLine() {
    do {
        let response = try advisor.respond(Data(line.utf8))
        let bytes = try JSONSerialization.data(withJSONObject:response)
        try FileHandle.standardOutput.write(contentsOf:bytes + Data([10]))
    } catch {
        try? FileHandle.standardOutput.write(contentsOf:Data("{\"error\":\"Incomplete game data\"}\n".utf8))
    }
}
